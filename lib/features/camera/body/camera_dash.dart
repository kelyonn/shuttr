import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shuttr/app/theme.dart';
import 'package:shuttr/core/ui/shuttr_ui.dart';
import 'package:shuttr/core/ui/turn.dart';
import 'package:shuttr/features/camera/body/camera_strip.dart';
import 'package:shuttr/features/looks/look_registry.dart';
import 'package:shuttr/features/looks/look_spec.dart';

/// The big-name / italic-sub pair shown for a camera on the dashboard and
/// review screen (DIGI + '03). Cosmetic only, so it lives with the UI
/// rather than in [LookSpec].
({String name, String sub}) cameraMark(LookSpec look) {
  return switch (look.id) {
    'digi03' => (name: 'DIGI', sub: "'03"),
    'disposable' => (name: 'DISPOSABLE', sub: ''),
    'instant' => (name: 'INSTANT', sub: ''),
    'point_and_shoot_35' => (name: 'P&S', sub: '35'),
    'mono_400' => (name: 'MONO', sub: '400'),
    'cine_800' => (name: 'CINE', sub: '800T'),
    'video_vhs' => (name: 'VHS', sub: ''),
    'video_hi8' => (name: 'HI8', sub: ''),
    'video_minidv' => (name: 'MINIDV', sub: ''),
    'video_digi03' => (name: 'DIGI', sub: "'03"),
    'video_super8' => (name: 'SUPER', sub: '8'),
    'video_flip' => (name: 'FLIP', sub: 'cam'),
    'video_webcam' => (name: 'WEBCAM', sub: "'06"),
    _ => (name: look.displayName.toUpperCase(), sub: ''),
  };
}

/// The camera's name as it fits under its drawing.
String shortCameraName(LookSpec look) {
  final mark = cameraMark(look);
  return look.id.startsWith('video_') || mark.sub.isEmpty
      ? '${mark.name}${mark.sub.isEmpty ? '' : ' ${mark.sub.toUpperCase()}'}'
      : '${mark.name} ${mark.sub}';
}

/// `CAMERA / 01` (or `VIDEO / 01`) — the camera's position in its picker.
String cameraKicker(LookSpec look, {List<LookSpec>? list}) {
  final all = list ?? looks;
  final n = all.indexWhere((l) => l.id == look.id) + 1;
  final kind = look.id.startsWith('video_') ? 'VIDEO' : 'CAMERA';
  return '$kind / ${n.toString().padLeft(2, '0')}';
}

/// The paper half of the camera: which camera, the row of cameras, the
/// shutter with the gallery and lens on either side, and the small settings.
///
/// Everything you press while shooting keeps its place on the phone however
/// it is held, and turns where it stands. Only the cameras are laid out again,
/// as a list, when the phone is on its side.
class CameraDash extends StatelessWidget {
  const new({
    required this.spec,
    required this.photoCount,
    required this.flashLabel,
    required this.flashOn,
    required this.lensLabel,
    required this.busy,
    required this.onSelectLook,
    required this.onShutter,
    required this.onGallery,
    required this.onFlash,
    required this.onLens,
    required this.onSettings,
    this.onInfo,
    this.onHold,
    this.shutterLabel,
    this.footLocked = false,
    this.lookList,
    this.video = false,
    this.recording = false,
    this.onMode,
    this.onCycle,
    this.timerLabel = 'OFF',
    this.onTimer,
    this.latestPhotoPath,
    this.latestMirrored = false,
    this.saving = 0,
    super.key,
  });

  /// Swipe the camera name left/right: next (+1) or previous (-1) camera.
  final ValueChanged<int>? onCycle;

  /// Self-timer state (`OFF` / `3S`); null [onTimer] hides the cell.
  final String timerLabel;
  final VoidCallback? onTimer;

  /// The last photo taken, shown on the gallery key the moment it is shot.
  final String? latestPhotoPath;

  /// That photo is still as the front camera saw it: show it mirrored.
  final bool latestMirrored;

  /// How many photos are still being developed and saved.
  final int saving;
  final LookSpec spec;
  final int photoCount;
  final String flashLabel;
  final bool flashOn;
  final String lensLabel;
  final bool busy;
  final ValueChanged<LookSpec> onSelectLook;
  final VoidCallback onShutter;

  /// Held down (true) and let go (false): keep shooting in between.
  final ValueChanged<bool>? onHold;
  final VoidCallback onGallery;
  final VoidCallback onFlash;
  final VoidCallback onLens;
  final VoidCallback onSettings;

  /// Overrides the shutter's label (e.g. CANCEL during the self-timer).
  final String? shutterLabel;

  /// Disables everything but the shutter and the light (mid-recording or
  /// mid-capture).
  final bool footLocked;

  /// Opens a camera's card (tap the name, or hold a camera).
  final ValueChanged<LookSpec>? onInfo;

  /// The cameras in the row; defaults to the photo cameras.
  final List<LookSpec>? lookList;

  /// Video mode: the shutter is REC/STOP.
  final bool video;
  final bool recording;

  /// Switches photo ⇄ video; null hides the switch.
  final ValueChanged<bool>? onMode;

  @override
  Widget build(BuildContext context) {
    // Small phones: give the picture the room, not the panel.
    final tight = MediaQuery.sizeOf(context).longestSide < 740;
    final list = lookList ?? looks;
    Widget? modes({bool fill = false}) => onMode == null
        ? null
        : _ModeSwitch(
            video: video,
            enabled: !recording && !busy,
            onMode: onMode!,
            fill: fill,
          );
    final side = tight ? 56.0 : 64.0;

    // Upright. It also sets how deep the panel is, so the picture is the same
    // size and in the same place whichever way the phone is held.
    final upright = SizedBox(
      height: tight ? 116 : 128,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _NamePlate(
            spec: spec,
            onInfo: onInfo,
            onCycle: onCycle,
            size: tight ? 36 : 44,
            trailing: modes(),
          ),
          Expanded(
            child: DecoratedBox(
              decoration: topRule,
              child: CameraStrip(
                cameras: list,
                selectedId: spec.id,
                onPick: onSelectLook,
                onInfo: onInfo,
                enabled: !recording,
              ),
            ),
          ),
        ],
      ),
    );
    final turned = PhoneTurn.of(context) != 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            IgnorePointer(
              ignoring: turned,
              child: ExcludeSemantics(
                excluding: turned,
                child: AnimatedOpacity(
                  opacity: turned ? 0 : 1,
                  duration: turnTime,
                  curve: turned
                      ? const Interval(0, 0.4)
                      : const Interval(0.35, 1),
                  child: upright,
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !turned,
                child: TurnFade(
                  builder: (context, turns) => turns == 0
                      ? const SizedBox.expand()
                      : _SidePicker(
                          cameras: list,
                          spec: spec,
                          onSelectLook: onSelectLook,
                          onInfo: onInfo,
                          onCycle: onCycle,
                          enabled: !recording,
                          modes: modes(fill: true),
                        ),
                ),
              ),
            ),
          ],
        ),
        DecoratedBox(
          decoration: topRule,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: tight ? 8 : 12,
            ),
            child: Row(
              children: [
                _GalleryKey(
                  size: side,
                  path: latestPhotoPath,
                  mirrored: latestMirrored,
                  count: photoCount,
                  saving: saving,
                  onTap: footLocked ? null : onGallery,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ShutterKey(
                    onPressed: busy && !recording ? null : onShutter,
                    onHold: video ? null : onHold,
                    label:
                        shutterLabel ??
                        (video ? (recording ? 'STOP' : 'REC') : 'SHOOT'),
                    live: recording,
                    height: side,
                  ),
                ),
                const SizedBox(width: 10),
                _SideKey(
                  size: side,
                  semanticLabel: 'Lens $lensLabel, tap to switch',
                  onTap: footLocked ? null : onLens,
                  child: const Turned(child: Icon(Icons.cameraswitch_outlined)),
                ),
              ],
            ),
          ),
        ),
        _Foot(
          flashLabel: flashLabel,
          flashOn: flashOn,
          video: video,
          onFlash: onFlash,
          onSettings: onSettings,
          locked: footLocked,
          timerLabel: timerLabel,
          onTimer: video ? null : onTimer,
        ),
      ],
    );
  }
}

/// The name and the cameras with the phone on its side: a narrow column
/// between the picture and the shutter.
class _SidePicker extends StatelessWidget {
  const new({
    required this.cameras,
    required this.spec,
    required this.onSelectLook,
    required this.onInfo,
    required this.onCycle,
    required this.enabled,
    required this.modes,
  });

  final List<LookSpec> cameras;
  final LookSpec spec;
  final ValueChanged<LookSpec> onSelectLook;
  final ValueChanged<LookSpec>? onInfo;
  final ValueChanged<int>? onCycle;
  final bool enabled;
  final Widget? modes;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _NamePlate(
          spec: spec,
          onInfo: onInfo,
          onCycle: onCycle,
          size: 32,
          about: false,
          trailing: null,
        ),
        if (modes != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: modes,
          ),
        Expanded(
          child: DecoratedBox(
            decoration: topRule,
            child: CameraStrip(
              cameras: cameras,
              selectedId: spec.id,
              onPick: onSelectLook,
              onInfo: onInfo,
              enabled: enabled,
              list: true,
            ),
          ),
        ),
      ],
    );
  }
}

/// DIGI '03 · ABOUT. Tap for the camera's card, swipe for the next camera.
class _NamePlate extends StatelessWidget {
  const new({
    required this.spec,
    required this.onInfo,
    required this.onCycle,
    required this.size,
    required this.trailing,
    this.about = true,
  });

  final LookSpec spec;
  final ValueChanged<LookSpec>? onInfo;
  final ValueChanged<int>? onCycle;
  final double size;

  /// Says that the name can be pressed, where there is room to.
  final bool about;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final mark = cameraMark(spec);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: about ? 16 : 10, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onInfo == null ? null : () => onInfo!(spec),
              onHorizontalDragEnd: onCycle == null
                  ? null
                  : (d) {
                      final v = d.primaryVelocity ?? 0;
                      if (v.abs() > 120) onCycle!(v < 0 ? 1 : -1);
                    },
              child: Semantics(
                button: onInfo != null,
                label: 'About ${spec.displayName}',
                child: ExcludeSemantics(
                  child: SizedBox(
                    height: size,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            mark.name,
                            style: Typo.display.copyWith(
                              fontSize: size,
                              height: 1,
                            ),
                          ),
                          if (mark.sub.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              mark.sub,
                              style: Typo.sub.copyWith(fontSize: size * 0.6),
                            ),
                          ],
                          if (about && onInfo != null) ...[
                            const SizedBox(width: 10),
                            const Text('ABOUT ›', style: Typo.micro),
                          ],
                          if (spec.isLocked) ...[
                            const SizedBox(width: 10),
                            const StatusTag('PREVIEW ONLY', solid: true),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}

/// Tap for one photo, hold to keep shooting.
class _ShutterKey extends StatefulWidget {
  const new({
    required this.onPressed,
    required this.onHold,
    required this.label,
    required this.live,
    required this.height,
  });

  final VoidCallback? onPressed;
  final ValueChanged<bool>? onHold;
  final String label;

  /// Recording: the key stays red.
  final bool live;
  final double height;

  @override
  State<_ShutterKey> createState() => _ShutterKeyState();
}

class _ShutterKeyState extends State<_ShutterKey> {
  bool _down = false;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final hold = enabled ? widget.onHold : null;
    final fill = _down || widget.live ? Palette.press : Palette.ink;
    final style = Typo.name.copyWith(
      fontSize: 24,
      height: 1.1,
      letterSpacing: 2.4,
      color: Palette.paper,
    );
    // On its side the word has only the key's height to fit in.
    final word = TextPainter(
      text: TextSpan(text: widget.label, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final fits = math.min<double>(1, (widget.height - 18) / word.width);
    word.dispose();
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        onTapDown: enabled ? (_) => _press(true) : null,
        onTapCancel: () => _press(false),
        onTapUp: (_) => _press(false),
        onTap: widget.onPressed,
        onLongPressStart: hold == null
            ? null
            : (_) {
                _press(true);
                hold(true);
              },
        onLongPressEnd: hold == null
            ? null
            : (_) {
                _press(false);
                hold(false);
              },
        onLongPressCancel: hold == null ? null : () => hold(false),
        // Presses in like a real key: a small squash, colour easing to red.
        child: AnimatedScale(
          scale: _down ? 0.96 : 1,
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut,
          child: AnimatedOpacity(
            opacity: enabled ? 1 : 0.5,
            duration: const Duration(milliseconds: 160),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOut,
              height: widget.height,
              color: fill,
              padding: const EdgeInsets.all(4),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Palette.paper.withValues(alpha: 0.5),
                  ),
                ),
                child: ExcludeSemantics(
                  child: Turned(
                    child: AnimatedScale(
                      scale: PhoneTurn.of(context) == 0 ? 1 : fits,
                      duration: turnTime,
                      curve: Curves.easeInOutCubic,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 160),
                        child: Text(
                          widget.label,
                          key: ValueKey(widget.label),
                          style: style,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A square key beside the shutter.
class _SideKey extends StatelessWidget {
  const new({
    required this.size,
    required this.child,
    required this.onTap,
    required this.semanticLabel,
  });

  final double size;
  final Widget child;
  final VoidCallback? onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: onTap == null ? 0.4 : 1,
      duration: const Duration(milliseconds: 160),
      child: SizedBox(
        width: size,
        height: size,
        child: TapCell(
          onTap: onTap,
          height: size,
          alignment: Alignment.center,
          border: Border.all(color: Palette.ink),
          semanticLabel: semanticLabel,
          child: child,
        ),
      ),
    );
  }
}

/// Your last photo, and the way to all of them. A new one drops in the moment
/// it is shot; the count on it is how many are still being saved.
class _GalleryKey extends StatelessWidget {
  const new({
    required this.size,
    required this.path,
    required this.mirrored,
    required this.count,
    required this.saving,
    required this.onTap,
  });

  final double size;
  final String? path;
  final bool mirrored;
  final int count;
  final int saving;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const empty = Icon(Icons.photo_library_outlined);
    final file = path;
    final photos = '$count ${count == 1 ? 'photo' : 'photos'}';
    return _SideKey(
      size: size,
      semanticLabel: saving == 0
          ? 'Gallery, $photos'
          : 'Gallery, $photos, saving $saving',
      onTap: onTap,
      child: Turned(
        child: file == null
            ? empty
            : Padding(
                padding: const EdgeInsets.all(3),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(
                            begin: 1.25,
                            end: 1,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      layoutBuilder: (current, previous) => ClipRect(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [...previous, ?current],
                        ),
                      ),
                      child: Transform.flip(
                        key: ValueKey(file),
                        flipX: mirrored,
                        child: Image.file(
                          File(file),
                          fit: BoxFit.cover,
                          cacheWidth: 240,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => empty,
                        ),
                      ),
                    ),
                    if (saving > 0)
                      Align(
                        alignment: Alignment.topRight,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 20),
                          height: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          color: Palette.press,
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              '$saving',
                              style: Typo.micro.copyWith(
                                letterSpacing: 0,
                                fontWeight: FontWeight.w600,
                                color: Palette.cream,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// FLASH / TIMER / SETTINGS.
class _Foot extends StatelessWidget {
  const new({
    required this.flashLabel,
    required this.flashOn,
    required this.video,
    required this.onFlash,
    required this.onSettings,
    required this.locked,
    required this.timerLabel,
    required this.onTimer,
  });

  final String flashLabel;
  final bool flashOn;
  final bool video;
  final VoidCallback onFlash;
  final VoidCallback onSettings;
  final bool locked;
  final String timerLabel;
  final VoidCallback? onTimer;

  @override
  Widget build(BuildContext context) {
    Widget cell(
      IconData icon,
      String text,
      VoidCallback? onTap, {
      required String semantics,
      bool on = false,
      bool first = false,
    }) {
      return Expanded(
        child: TapCell(
          onTap: onTap,
          on: on,
          height: 48,
          alignment: Alignment.center,
          border: first
              ? null
              : const Border(left: BorderSide(color: Palette.ink)),
          semanticLabel: semantics,
          child: ExcludeSemantics(
            child: Opacity(
              opacity: onTap == null ? 0.4 : 1,
              child: TurnFade(
                spin: true,
                builder: (context, turns) {
                  final style = Typo.labelBold.copyWith(
                    fontSize: 12,
                    letterSpacing: 0.7,
                  );
                  if (turns == 0) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          children: [
                            Icon(icon, size: 18),
                            const SizedBox(width: 6),
                            Text(text, style: style),
                          ],
                        ),
                      ),
                    );
                  }
                  return SizedBox(
                    width: 42,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 18),
                        const SizedBox(height: 5),
                        for (final word in text.split(' '))
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              word,
                              style: style.copyWith(
                                fontSize: 10,
                                letterSpacing: 0,
                                height: 1.2,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
    }

    final light = video ? 'LIGHT' : 'FLASH';
    return Container(
      decoration: topRule,
      child: Row(
        children: [
          cell(
            video
                ? Icons.highlight_outlined
                : flashOn
                ? Icons.flash_on
                : Icons.flash_off,
            flashLabel == 'AUTO' ? 'AUTO' : '$light ${flashOn ? 'ON' : 'OFF'}',
            onFlash,
            on: flashOn,
            first: true,
            semantics: '${video ? 'Light' : 'Flash'} $flashLabel',
          ),
          if (onTimer != null)
            cell(
              Icons.timer_outlined,
              timerLabel == 'OFF' ? 'TIMER OFF' : timerLabel,
              locked ? null : onTimer,
              on: timerLabel != 'OFF',
              semantics: 'Self-timer $timerLabel',
            ),
          cell(
            Icons.tune,
            'SETTINGS',
            locked ? null : onSettings,
            semantics: 'Settings',
          ),
        ],
      ),
    );
  }
}

/// PHOTO | VIDEO, two cells big enough for a thumb.
class _ModeSwitch extends StatelessWidget {
  const new({
    required this.video,
    required this.enabled,
    required this.onMode,
    this.fill = false,
  });

  /// Share all the width there is.
  final bool fill;
  final bool video;
  final bool enabled;
  final ValueChanged<bool> onMode;

  @override
  Widget build(BuildContext context) {
    Widget cell(String label, {required bool on, required bool value}) {
      final cell = TapCell(
        onTap: enabled && !on ? () => onMode(value) : null,
        on: on,
        height: 40,
        padding: EdgeInsets.symmetric(horizontal: fill ? 0 : 10),
        alignment: Alignment.center,
        semanticLabel: label,
        child: ExcludeSemantics(
          child: Text(
            label,
            style: Typo.label.copyWith(letterSpacing: fill ? 0.4 : 1.2),
          ),
        ),
      );
      return fill ? Expanded(child: cell) : cell;
    }

    return DecoratedBox(
      decoration: BoxDecoration(border: Border.all(color: Palette.ink)),
      child: Row(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        children: [
          cell('PHOTO', on: !video, value: false),
          cell('VIDEO', on: video, value: true),
        ],
      ),
    );
  }
}
