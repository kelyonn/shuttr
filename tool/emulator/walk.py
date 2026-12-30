"""Walks the installed app on an emulator and photographs every screen.

    python3 tool/emulator/walk.py OUT_DIR PHOTOS_DIR

Portrait and landscape, by turning the (virtual) phone itself, so the camera,
the layout and the saved photo all see the same rotation. Finds buttons by
their accessibility label, so it also checks that they have one. Every step is
allowed to fail: a missing button is written to walk.log and the walk goes on.
"""

import re
import subprocess
import sys
import time
import traceback
import xml.etree.ElementTree as ET
from pathlib import Path

PKG = 'dev.shuttr.shuttr'
OUT = Path(sys.argv[1])
PHOTOS = Path(sys.argv[2])
OUT.mkdir(parents=True, exist_ok=True)
LOG = open(OUT / 'walk.log', 'w')
START = time.time()
# Past this the walk stops where it is and hands over what it has.
BUDGET = 20 * 60


class OutOfTime(Exception):
    pass


def log(*a):
    line = f'[{time.time() - START:6.1f}] ' + ' '.join(map(str, a))
    print(line, flush=True)
    LOG.write(line + '\n')
    LOG.flush()


def adb(*a, timeout=60, binary=False):
    try:
        r = subprocess.run(['adb', *a], capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        log('timeout', a)
        return b'' if binary else ''
    return r.stdout if binary else r.stdout.decode(errors='replace') + r.stderr.decode(errors='replace')


def sh(cmd, **k):
    return adb('shell', cmd, **k)


def nodes():
    for _ in range(3):
        began = time.time()
        if began - START > BUDGET:
            raise OutOfTime
        said = sh('uiautomator dump /sdcard/ui.xml', timeout=20)
        if time.time() - began > 8:
            log('slow look at the screen:', round(time.time() - began), 's', said.strip()[:80])
        x = adb('exec-out', 'cat', '/sdcard/ui.xml')
        try:
            root = ET.fromstring(x[x.index('<?xml'):])
        except (ValueError, ET.ParseError):
            time.sleep(1)
            continue
        out = []
        for n in root.iter('node'):
            label = (n.get('content-desc') or '') + ' ' + (n.get('text') or '')
            b = list(map(int, re.findall(r'-?\d+', n.get('bounds') or '')))
            if label.strip() and len(b) == 4:
                out.append((label.strip(), b))
        return out
    return []


def find(pattern, tries=4):
    for i in range(tries):
        hits = [n for n in nodes() if re.search(pattern, n[0])]
        if hits:
            # The smallest match is the button, not the page around it.
            return min(hits, key=lambda n: (n[1][2] - n[1][0]) * (n[1][3] - n[1][1]))
        time.sleep(1)
    return None


def tap(pattern, tries=4, wait=1.5, quiet=False):
    n = find(pattern, tries)
    if n is None:
        if not quiet:
            log('NOT FOUND', pattern, '| on screen:', [x[0][:40] for x in nodes()][:14])
        return False
    x, y = (n[1][0] + n[1][2]) // 2, (n[1][1] + n[1][3]) // 2
    sh(f'input tap {x} {y}')
    log('tap', repr(n[0][:50]), x, y)
    time.sleep(wait)
    return True


def shot(name):
    (OUT / f'{name}.png').write_bytes(adb('exec-out', 'screencap', '-p', binary=True))
    log('shot', name)


def rotation():
    m = re.search(r'mCurrentRotation=ROTATION_(\d+)', sh('dumpsys window displays'))
    return int(m.group(1)) if m else None


def turn(times=1):
    for _ in range(times):
        adb('emu', 'rotate')
    time.sleep(4)
    log('turned; screen rotation is', rotation())


def both(name):
    """The screen as it is, then with the phone on its side, then back."""
    shot(f'{name}_portrait')
    turn()
    shot(f'{name}_landscape')
    turn(3)


def back():
    sh('input keyevent KEYCODE_BACK')
    time.sleep(2)


def shoot():
    return tap(r'^SHOOT|^Take', wait=2)


def centre(n):
    return (n[1][0] + n[1][2]) // 2, (n[1][1] + n[1][3]) // 2


def film(name, act, seconds=7):
    """Records the screen while [act] happens, to look at what moves."""
    rec = subprocess.Popen(['adb', 'shell', 'screenrecord', '--time-limit', str(seconds),
                            '--bit-rate', '12000000', '/sdcard/film.mp4'])
    time.sleep(1.5)
    act()
    try:
        rec.wait(timeout=seconds + 20)
    except subprocess.TimeoutExpired:
        rec.kill()
    time.sleep(1)
    adb('pull', '/sdcard/film.mp4', str(OUT / f'{name}.mp4'))
    log('film', name)


def in_phone_gallery():
    said = sh("content query --uri content://media/external/images/media --projection _display_name:datetaken "
              "--where \"relative_path LIKE '%Shuttr%'\"")
    return [l for l in said.splitlines() if l.startswith('Row:')]


def kept():
    n = sh(f'ls /data/data/{PKG}/app_flutter/photos').split()
    left = sh(f'ls /data/data/{PKG}/app_flutter/shots').split()
    return len([x for x in n if x.endswith('.jpg')]), len([x for x in left if x.endswith('.jpg')])


def until_saved(want, seconds=90):
    """Waits for [want] photos to be kept with none waiting."""
    began = time.time()
    while time.time() - began < seconds:
        now = kept()
        if now[1] == 0 and now[0] >= want:
            break
        time.sleep(1.5)
    now = kept()
    log(f'{now[0]} photos kept (wanted {want}), {now[1]} waiting, '
        f'{len(in_phone_gallery())} in the phone gallery, after {time.time() - began:.0f} s')
    return now[0]


def pull(tag):
    adb('root')
    time.sleep(2)
    adb('wait-for-device')
    d = OUT / f'files_{tag}'
    d.mkdir(exist_ok=True)
    listing = sh(f'find /data/data/{PKG}/app_flutter /data/data/{PKG}/files -name "*.jpg" -o -name "*.mp4"')
    log('files kept:', len(listing.split()))
    for p in listing.split():
        if p.endswith(('.jpg', '.mp4')):
            adb('pull', p, str(d / '__'.join(p.split('/')[-2:])))


def main():
    sh('settings put system accelerometer_rotation 1')
    sh('settings put system screen_off_timeout 1800000')
    sh('settings put global window_animation_scale 0')
    sh('mkdir -p /sdcard/Pictures/walk')
    for p in sorted(PHOTOS.glob('*.jpg')):
        adb('push', str(p), f'/sdcard/Pictures/walk/{p.name}')
    sh('content call --uri content://media --method scan_volume --arg external_primary')
    adb('logcat', '-c')

    sh(f'monkey -p {PKG} -c android.intent.category.LAUNCHER 1')
    time.sleep(12)
    both('01_welcome')
    tap(r'^NEXT')
    both('02_how')
    tap(r'^NEXT')
    both('03_access')
    tap(r'^ALLOW ACCESS', wait=3)
    tap(r'(?i)while using the app', wait=3)
    tap(r'(?i)^allow', tries=1, quiet=True)
    time.sleep(5)
    both('04_tips')
    tap(r'^GOT IT')
    both('05_camera')

    # The first version kept its cameras behind a button.
    if tap(r'^Open cameras', tries=1, quiet=True):
        both('06_cameras')
        tap(r'^Close cameras', tries=1, quiet=True)

    adb('root')
    time.sleep(3)
    adb('wait-for-device')

    # One, and the photo behind the last-photo key.
    shoot()
    shot('07_shot_portrait')
    total = until_saved(1)
    tap(r'^Gallery', wait=3)
    both('08_last_photo')
    back()

    # Many: taps as fast as they come, then the shutter held down.
    key = find(r'^SHOOT')
    if key:
        x, y = centre(key)
        film('07_five_taps', lambda: sh('; '.join([f'input tap {x} {y}'] * 5)), 8)
        total = until_saved(total + 5)
        shot('07_after_five')
        film('07_held', lambda: sh(f'input swipe {x} {y} {x} {y} 3500'), 8)
        shot('07_after_holding')
        time.sleep(2)
        n = kept()
        total = until_saved(sum(n))

        # Straight to the home screen, and the app stopped halfway.
        sh('; '.join([f'input tap {x} {y}'] * 3) + '; input keyevent KEYCODE_HOME')
        time.sleep(1)
        log('at home:', kept())
        time.sleep(25)
        log('at home, later:', kept())
        sh(f'am force-stop {PKG}')
        log('stopped:', kept())
        sh(f'monkey -p {PKG} -c android.intent.category.LAUNCHER 1')
        time.sleep(8)
        total = until_saved(total + 3)
        for row in in_phone_gallery()[-3:]:
            log('  ', row)

    # Turning: the picture and the shutter stay where they are.
    sh('settings put global window_animation_scale 1')
    film('09_turn', turn)
    if shoot():
        shot('09_shot_sideways')
        total = until_saved(total + 1)
    # The pages do turn. In and out of one with the phone on its side.
    def there_and_back():
        n = find(r'^Gallery', tries=1)
        if n:
            sh('input tap {} {}'.format(*centre(n)))
            time.sleep(3.5)
            back()
    film('09_page_sideways', there_and_back, 12)
    tap(r'^Gallery', wait=3)
    shot('08_photo_shot_sideways')
    back()
    film('09_turn_back', lambda: turn(3), 14)

    # Auto-rotate off, phone on its side: the photo must still be upright.
    sh('settings put system accelerometer_rotation 0')
    turn()
    shot('09_autorotate_off_screen')
    shoot()
    total = until_saved(total + 1)
    turn(3)
    tap(r'^Gallery', wait=3)
    shot('09_autorotate_off_photo')
    back()
    sh('settings put system accelerometer_rotation 1')
    sh('settings put global window_animation_scale 0')
    time.sleep(2)

    tap(r'^Gallery', wait=3)
    tap(r'^All photos', wait=3)
    if tap(r'^IMPORT', wait=5):
        shot('10_picker')
        picks = [n for n in nodes() if re.search(r'(?i)photo taken', n[0])][:6]
        for label, b in picks:
            sh(f'input tap {(b[0] + b[2]) // 2} {(b[1] + b[3]) // 2}')
            time.sleep(0.6)
        tap(r'(?i)^(add|done|select)\b.*', wait=5)
        both('11_import')
        tap(r'^DEVELOP(?! WITH)', wait=2)
        shot('11_importing')
        for _ in range(40):
            if find(r'^VIEW GALLERY', tries=1):
                break
            time.sleep(3)
        shot('12_imported')
        tap(r'^VIEW GALLERY', wait=3)
    both('13_gallery')
    photo = find(r'^[^,\n]+, \d+ [A-Z][A-Za-z]{2}\b')
    if photo:
        b = photo[1]
        sh(f'input tap {(b[0] + b[2]) // 2} {(b[1] + b[3]) // 2}')
        time.sleep(3)
        both('14_viewer')
        if tap(r'^TRY ANOTHER CAMERA|^ANOTHER CAMERA', wait=3):
            both('15_another_camera')
            sh('input keyevent KEYCODE_BACK')
            time.sleep(1)
        sh('input keyevent KEYCODE_BACK')
        time.sleep(2)
    tap(r'^SELECT', wait=2)
    shot('16_select_portrait')
    tap(r'^CANCEL')
    back()
    back()

    tap(r'^SETTINGS|^Settings', wait=3)
    both('17_settings')
    back()

    # A few in another camera, and a selfie.
    if tap(r'^Disposable', wait=3):
        both('20_disposable')
        total = kept()[0]
        shoot()
        shoot()
        total = until_saved(total + 2)
        tap(r'^Gallery', wait=3)
        shot('20_disposable_photo')
        back()
        tap(r"^Digi '03", wait=3)

    tap(r'^Lens', wait=5)
    both('19_front')
    if shoot():
        until_saved(total + 1)
        tap(r'^Gallery', wait=3)
        shot('19_front_photo')
        back()
    tap(r'^Lens', wait=5)

    if tap(r'^VIDEO\b', wait=3):
        tap(r'(?i)while using the app', tries=2, quiet=True, wait=3)
        time.sleep(3)
        both('18_video')
        # Filmed upright, then with the phone on its side.
        for way in ('upright', 'sideways'):
            if way == 'sideways':
                turn()
            if tap(r'^REC', wait=5):
                shot(f'18_video_recording_{way}')
                tap(r'^STOP|^REC', wait=2)
                for _ in range(40):
                    if find(r'^BACK TO CAMERA', tries=1):
                        break
                    time.sleep(2)
                time.sleep(2)
                shot(f'18_video_done_{way}')
                tap(r'^BACK TO CAMERA', wait=3)
            if way == 'sideways':
                turn(3)


def finish():
    pull('end')
    (OUT / 'logcat.txt').write_text(adb('logcat', '-d', timeout=120))
    errors = [l for l in (OUT / 'logcat.txt').read_text().splitlines()
              if re.search(r'E flutter|FATAL EXCEPTION|EXCEPTION CAUGHT|OVERFLOWED|overflowed', l)]
    log('flutter errors:', len(errors))
    for e in errors[:30]:
        log('  ', e[:300])


if __name__ == '__main__':
    try:
        main()
    except OutOfTime:
        log('OUT OF TIME')
        shot('99_where_it_stopped')
    except Exception:
        log('STOPPED', traceback.format_exc())
        log(adb('devices'))
    finish()
