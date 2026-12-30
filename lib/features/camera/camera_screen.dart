import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:go_router/go_router.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shuttr/app/router.dart';
import 'package:shuttr/app/screen_turn.dart';
import 'package:shuttr/app/theme.dart';
import 'package:shuttr/core/platform/phone_turn.dart';
import 'package:shuttr/core/storage/roll_count.dart';
import 'package:shuttr/core/storage/shot.dart';
import 'package:shuttr/core/ui/shuttr_route.dart';
import 'package:shuttr/core/ui/shuttr_ui.dart';
import 'package:shuttr/core/ui/turn.dart';
import 'package:shuttr/features/camera/body/camera_body.dart';
import 'package:shuttr/features/camera/body/camera_card.dart';
import 'package:shuttr/features/camera/body/camera_dash.dart';
import 'package:shuttr/features/camera/camera_controller_provider.dart';
import 'package:shuttr/features/camera/camera_permission_view.dart';
import 'package:shuttr/features/camera/capture_service.dart';
import 'package:shuttr/features/camera/character/camera_haptics.dart';
import 'package:shuttr/features/camera/coach_marks.dart';
import 'package:shuttr/features/camera/screen_flash_overlay.dart';
import 'package:shuttr/features/camera/shot_saver.dart';
import 'package:shuttr/features/camera/viewfinder_gestures.dart';
import 'package:shuttr/features/gallery/photo_viewer_screen.dart';
import 'package:shuttr/features/looks/look_registry.dart';
import 'package:shuttr/features/looks/look_spec.dart';
import 'package:shuttr/features/looks/render/asset_image_cache.dart';
import 'package:shuttr/features/looks/render/shader_uniforms.dart';
import 'package:shuttr/features/paywall/entitlement_repository.dart';
import 'package:shuttr/features/settings/settings_repository.dart';
import 'package:shuttr/features/video/video_looks.dart';
import 'package:shuttr/features/video/video_review_screen.dart';

/// S13/S14/S16: the real camera screen. Owns app-lifecycle wiring
/// (pause/resume the camera when backgrounded), the current look for the
/// live preview shader and mode dial, the body colour theme, and the shutter
/// (screen flash, mirror selfie). Photos save themselves (`ShotSaver`), so the
/// shutter is always ready for the next one.
class CameraScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends ConsumerState<CameraScreen>
    with WidgetsBindingObserver {
  // Digi '03 is the hero free look and first entry in the registry, so
  // it's the sensible default; the mode dial changes this.
  LookSpec _selectedLook = looks.first;
  final _captureService = CaptureService();
  final _screenFlash = ScreenFlashController();

  final ShotSaver _saver = ShotSaver.instance;

  /// Goes up with every photo: each one blinks the finder, like the shutter
  /// passing in front of it on a real camera.
  int _blinks = 0;

  /// A photo is being taken right now. A press in that moment is not lost: it
  /// becomes one of the next photos.
  bool get _taking => _shot != null;
  Completer<void>? _shot;
  int _owed = 0;

  /// The shutter is held down.
  bool _held = false;

  /// Which way things on the camera face (see [cameraTurn]).
  final ValueNotifier<int> _facing = ValueNotifier(0);

  /// A line over the picture, for a moment.
  String? _note;
  Timer? _noteTimer;

  bool _frontScreenFlashOn = false;
  int? _countdown;
  bool _busy = false;

  // Video mode (camcorder looks).
  bool _video = false;
  LookSpec _videoLook = videoPreviewLooks.first;
  bool _recording = false;
  DateTime? _recStart;
  Timer? _recTimer;
  Duration _recElapsed = Duration.zero;

  /// Clockwise degrees the clip needs to be upright.
  int _recTurn = 0;
  bool _torch = false;
  static const _maxClip = Duration(minutes: 3);

  LookSpec get _activeLook => _video ? _videoLook : _selectedLook;

  /// A clip that was still rolling when the app lost the camera; it's
  /// finished and offered for review when the app comes back.
  String? _rescuedClip;
  DateTime? _rescuedStart;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(holdScreen());
    _saver.rollFinished.addListener(_onRollFinished);
    unawaited(_saver.wake());
    final prefs = ref.read(sharedPreferencesProvider);
    final photoId = prefs.getString('lastLook');
    final videoId = prefs.getString('lastVideoLook');
    _selectedLook = looks.firstWhere(
      (l) => l.id == photoId,
      orElse: () => looks.first,
    );
    _videoLook = videoPreviewLooks.firstWhere(
      (l) => l.id == videoId,
      orElse: () => videoPreviewLooks.first,
    );
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_finishClip()),
    );
  }

  void _pickLook(LookSpec look) {
    final prefs = ref.read(sharedPreferencesProvider);
    setState(() {
      if (look.id.startsWith('video_')) {
        _videoLook = look;
        unawaited(prefs.setString('lastVideoLook', look.id));
      } else {
        _selectedLook = look;
        unawaited(prefs.setString('lastLook', look.id));
      }
    });
  }

  void _snack(String message) {
    if (!mounted) return;
    setState(() => _note = message);
    _noteTimer?.cancel();
    _noteTimer = Timer(const Duration(milliseconds: 3200), () {
      if (mounted) setState(() => _note = null);
    });
  }

  void _onRollFinished() {
    final n = _saver.rollFinished.value;
    if (n > 0) _snack('Roll finished. $n photos developed.');
  }

  @override
  void dispose() {
    _leaving?.cancel();
    _noteTimer?.cancel();
    _freeing?.cancel();
    _facing.dispose();
    _saver.rollFinished.removeListener(_onRollFinished);
    WidgetsBinding.instance.removeObserver(this);
    _recTimer?.cancel();
    _screenFlash.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
        // Turning the phone takes the focus away for a moment, and so does
        // pulling down the shade. Closing the camera for that would blink the
        // picture to black at every turn, so only let go if it lasts. A clip
        // keeps running until the app is really left.
        if (_recording) return;
        _leaving ??= Timer(const Duration(milliseconds: 1500), _letGo);
      case AppLifecycleState.paused:
        _held = false;
        _saver.awake = false;
        _letGo();
      case AppLifecycleState.resumed:
        // Anything that couldn't be saved while away.
        unawaited(_saver.wake());
        _leaving?.cancel();
        _leaving = null;
        unawaited(
          ref
              .read(cameraControllerProvider.notifier)
              .resume()
              .then((_) => _reviewRescuedClip()),
        );
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        break;
    }
  }

  /// The camera reads which way up the screen is as it turns, and on a slow
  /// phone it can read too early and draw the picture one turn behind. When
  /// the screen has settled and the camera still disagrees, start it afresh,
  /// once for each turn.
  void _straighten() {
    final screen = ref.read(phoneTurnProvider).value?.screen;
    final value = ref.read(cameraControllerProvider).value?.controller.value;
    if (screen == null || value == null) return;
    if (_straightened || _recording || _busy || _taking || _away) return;
    if (value.deviceOrientation == screen) return;
    _straightened = true;
    unawaited(ref.read(cameraControllerProvider.notifier).restart());
  }

  bool _straightened = false;

  Timer? _leaving;

  /// Hands the camera back to the phone.
  void _letGo() {
    _leaving?.cancel();
    _leaving = null;
    if (!mounted) return;
    // Releasing the camera ends any recording; finish it properly so the
    // footage isn't lost, and offer it for review on return.
    if (_recording) unawaited(_rescueRecording());
    if (_torch) setState(() => _torch = false);
    _owed = 0;
    unawaited(
      ref.read(cameraControllerProvider.notifier).pause(after: _shot?.future),
    );
  }

  Future<void> _rescueRecording() async {
    final controller = ref.read(cameraControllerProvider).value?.controller;
    _recTimer?.cancel();
    final start = _recStart;
    setState(() => _recording = false);
    if (controller == null) return;
    try {
      final file = await controller.stopVideoRecording();
      _rescuedClip = file.path;
      _rescuedStart = start;
    } on Object {
      // Nothing usable was written.
    }
  }

  Future<void> _reviewRescuedClip() async {
    final path = _rescuedClip;
    if (path == null || !mounted) return;
    _rescuedClip = null;
    await _reviewClip(path, _rescuedStart);
  }

  Future<void> _reviewClip(String path, DateTime? startedAt) async {
    final start = startedAt ?? DateTime.now();
    // Written down until it is saved, so closing the app while it develops
    // doesn't lose it.
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setStringList(_unfinishedClip, [
      path,
      _videoLook.id,
      start.toIso8601String(),
      '$_recTurn',
    ]);
    if (!mounted) return;
    await _open(
      () => Navigator.of(context).push<void>(
        ShuttrRoute(
          builder: (_) => VideoReviewScreen(
            sourcePath: path,
            look: videoLookForPreview(_videoLook),
            startedAt: start,
            turnDegrees: _recTurn,
          ),
        ),
      ),
    );
    await prefs.remove(_unfinishedClip);
  }

  static const _unfinishedClip = 'unfinishedClip';

  /// A clip that was still developing when the app was closed.
  Future<void> _finishClip() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final left = prefs.getStringList(_unfinishedClip);
    if (left == null) return;
    if (left.length != 4 || !File(left[0]).existsSync()) {
      await prefs.remove(_unfinishedClip);
      return;
    }
    _videoLook = videoPreviewLooks.firstWhere(
      (l) => l.id == left[1],
      orElse: () => _videoLook,
    );
    _recTurn = int.tryParse(left[3]) ?? 0;
    await _reviewClip(left[0], DateTime.tryParse(left[2]));
  }

  /// Another page is on top of the camera.
  bool _away = false;
  Timer? _freeing;

  /// Opens another page over the camera. Pages turn with the phone's screen;
  /// the camera doesn't. So a page opened with the phone on its side is drawn
  /// sideways straight away, and the screen catches up behind it.
  Future<void> _open(Future<void> Function() push) async {
    if (_away) return;
    _away = true;
    final turns = ref.read(phoneTurnProvider).value;
    if (!isSideways(context) && (turns?.autoRotate ?? false)) {
      pagesTurn.value = _facing.value;
    }
    _freeing?.cancel();
    _freeing = Timer(shuttrRouteIn + const Duration(milliseconds: 60), () {
      unawaited(freeScreen());
      // If the screen never does turn, don't leave pages on their side.
      _freeing = Timer(const Duration(seconds: 3), () => pagesTurn.value = 0);
    });
    try {
      await push();
    } finally {
      _freeing?.cancel();
      // Only once the page has faded out.
      await Future<void>.delayed(
        shuttrRouteOut + const Duration(milliseconds: 40),
      );
      if (mounted) {
        await holdScreen();
        pagesTurn.value = 0;
        _away = false;
        _straighten();
      }
    }
  }

  bool _cancelCountdown = false;

  /// Returns false if the shutter was tapped again to cancel.
  Future<bool> _runCountdown(int seconds) async {
    _cancelCountdown = false;
    for (var i = seconds; i > 0; i--) {
      if (!mounted || _cancelCountdown) break;
      setState(() => _countdown = i);
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    final ok = mounted && !_cancelCountdown;
    if (mounted) setState(() => _countdown = null);
    return ok;
  }

  Future<void> _setVideoMode(bool video) async {
    if (video == _video || _recording) return;
    setState(() {
      _video = video;
      _torch = false;
    });
    if (video) _snack('Clips develop into the look after you stop.');
    await ref
        .read(cameraControllerProvider.notifier)
        .setVideoMode(video: video);
  }

  /// REC / STOP. Recording is plain (the preview shows a cheap version of
  /// the look); the full camcorder look develops afterwards.
  Future<void> _toggleRecording() async {
    final camState = ref.read(cameraControllerProvider).value;
    if (camState == null) return;
    final controller = camState.controller;

    if (!_recording) {
      try {
        await controller.startVideoRecording();
      } on Object {
        _snack("Couldn't start recording. Try again.");
        return;
      }
      unawaited(HapticFeedback.mediumImpact());
      // A clip has one way up: however the phone is held as it starts.
      _recTurn = photoTurnDegrees(
        ref.read(phoneTurnProvider).value?.unfollowed ?? 0,
        front: camState.lensDirection == CameraLensDirection.front,
      );
      setState(() {
        _recording = true;
        _recStart = DateTime.now();
        _recElapsed = Duration.zero;
      });
      _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        final start = _recStart;
        if (!mounted || start == null) return;
        setState(() => _recElapsed = DateTime.now().difference(start));
        if (_recElapsed >= _maxClip) unawaited(_toggleRecording());
      });
      return;
    }

    _recTimer?.cancel();
    // Busy until the clip is on disk: nothing may touch the camera before.
    setState(() {
      _recording = false;
      _busy = true;
    });
    final XFile file;
    try {
      file = await controller.stopVideoRecording();
    } on Object {
      _snack("That clip couldn't be saved.");
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    unawaited(HapticFeedback.mediumImpact());
    if (!mounted) return;
    await _reviewClip(file.path, _recStart);
  }

  Future<void> _handleShutter() async {
    if (_video) return await _toggleRecording();
    if (_countdown != null) {
      _cancelCountdown = true;
      return;
    }
    if (_taking) {
      // Tapped faster than the camera can take them: it catches up.
      if (_owed < 9) _owed++;
      return;
    }
    if (_busy || _away) return;
    if (_selectedLook.isLocked && !ref.read(hasUnlockProvider)) {
      // Every camera can be looked through; keeping its photos needs the
      // unlock (RULES.md rule 3), and every photo is kept.
      return await _open(() => context.push<void>(AppRoutes.paywall));
    }
    if (ref.read(settingsProvider).mirrorCount) {
      setState(() => _busy = true);
      final go = await _runCountdown(3);
      if (!mounted) return;
      setState(() => _busy = false);
      if (!go) return;
    }
    _owed = 0;
    while (await _takePhoto() && mounted && _owed > 0) {
      _owed--;
    }
  }

  /// The shutter held down: one photo after another until it is let go.
  Future<void> _handleHold(bool down) async {
    _held = down;
    if (!down || _taking || _busy || _away) return;
    // With the self-timer on, or a camera that can't be kept, a long press is
    // just a press.
    if (ref.read(settingsProvider).mirrorCount ||
        (_selectedLook.isLocked && !ref.read(hasUnlockProvider))) {
      _held = false;
      return await _handleShutter();
    }
    for (var n = 0; n < _burst && _held && mounted; n++) {
      if (!await _takePhoto()) break;
    }
  }

  /// The most photos one press can take, in case something leans on it.
  static const _burst = 30;

  /// Takes one photo. It is on disk when this returns; developing and saving
  /// go on behind it. Returns false if there was none.
  Future<bool> _takePhoto() async {
    final camState = ref.read(cameraControllerProvider).value;
    if (camState == null || _taking) return false;
    final shot = _shot = Completer<void>();
    try {
      final isFront = camState.lensDirection == CameraLensDirection.front;
      final useScreenFlash = isFront && _frontScreenFlashOn;
      final settings = ref.read(settingsProvider);
      final look = _selectedLook;
      await _captureService.capture(
        controller: camState.controller,
        spec: look,
        softFlash: useScreenFlash,
        mirror: isFront && settings.mirrorFrontPhotos,
        happyAccidents: settings.happyAccidents,
        developed: !settings.rollMode,
        turnDegrees: photoTurnDegrees(
          ref.read(phoneTurnProvider).value?.unfollowed ?? 0,
          front: isFront,
        ),
        dateStampOverride: settings.dateStampOverride,
        beforeCapture: () async {
          if (useScreenFlash) await _screenFlash.engage();
          CameraHaptics.shutter();
          if (mounted) setState(() => _blinks++);
        },
        afterCapture: useScreenFlash ? _screenFlash.disengage : null,
      );
      if (!_held) CameraHaptics.advance(look.soundSet);
      if (!mounted) return false;
      unawaited(useFrameNumber(ref, nextFrameNumber(ref)));
      setState(() {});
      return true;
    } on FileSystemException {
      _snack("Couldn't save that photo. The phone may be full.");
      return false;
    } on Object {
      _snack("Couldn't take that photo. Try again.");
      return false;
    } finally {
      _shot = null;
      shot.complete();
      if (mounted) _straighten();
    }
  }

  /// The last photo, with all the others behind it.
  Future<void> _openPhotos() async {
    final none =
        (ref.read(photosProvider).value?.isEmpty ?? true) &&
        _saver.waiting.value.isEmpty;
    // Nothing to look at yet, or a roll that is still a secret: the gallery
    // says so, and is where photos are imported and rolls developed.
    final gallery = none || ref.read(settingsProvider).rollMode;
    await _open(
      () => gallery
          ? context.push<void>(AppRoutes.gallery)
          : Navigator.of(context).push<void>(
              ShuttrRoute(builder: (_) => const PhotoViewerScreen.latest()),
            ),
    );
    await _askForAccess();
    await _askForReview();
  }

  /// Older phones ask before anything goes in their own gallery. If that was
  /// refused at the start, ask once more now that there is something to save.
  Future<void> _askForAccess() async {
    final photos = ref.read(photosProvider).value ?? const [];
    if (_askedAccess || photos.every((p) => p.meta.exported)) return;
    _askedAccess = true;
    if (await Gal.requestAccess()) await _saver.wake();
  }

  bool _askedAccess = false;

  /// Asks for a store review once, on the way back from looking at photos,
  /// never in the middle of shooting.
  Future<void> _askForReview() async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getBool('reviewAsked') ?? false) return;
    if ((ref.read(photosProvider).value?.length ?? 0) < 5) return;
    await prefs.setBool('reviewAsked', true);
    final review = InAppReview.instance;
    if (await review.isAvailable()) await review.requestReview();
  }

  @override
  Widget build(BuildContext context) {
    final cameraState = ref.watch(cameraControllerProvider);
    final sideways = isSideways(context);
    final turn = cameraTurn(
      held: ref.watch(phoneTurnProvider).value?.held ?? 0,
      sideways: sideways,
      before: _facing.value,
    );
    if (turn != _facing.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _facing.value = turn;
      });
    }
    ref.listen(phoneTurnProvider.select((turns) => turns.value?.screen), (
      _,
      _,
    ) {
      _straightened = false;
      _straighten();
    });
    final settings = ref.watch(settingsProvider);
    final paper = settings.bodyTheme.paperColor;
    final camState = cameraState.value;
    final isFront = camState?.lensDirection == CameraLensDirection.front;

    final String flashLabel;
    final bool flashOn;
    if (camState == null) {
      flashLabel = 'OFF';
      flashOn = false;
    } else if (_video) {
      flashLabel = _torch ? 'LIGHT' : 'OFF';
      flashOn = _torch;
    } else if (isFront) {
      flashLabel = _frontScreenFlashOn ? 'ON' : 'OFF';
      flashOn = _frontScreenFlashOn;
    } else {
      flashLabel = switch (camState.flashMode) {
        FlashMode.off => 'OFF',
        FlashMode.auto => 'AUTO',
        FlashMode.always || FlashMode.torch => 'ON',
      };
      flashOn = camState.flashMode != FlashMode.off;
    }

    final exposed =
        (ref.watch(exposuresOnRollProvider).value ?? 0) +
        _saver.waiting.value.where((s) => !s.developed).length;
    final recSeconds = (_recElapsed.inSeconds % 60).toString().padLeft(2, '0');
    final recClock = '${_recElapsed.inMinutes}:$recSeconds';
    final frameNo = _video
        ? (_recording ? '● REC $recClock' : 'STBY')
        : settings.rollMode
        ? 'EXP ${(exposed + 1).clamp(1, rollLength).toString().padLeft(2, '0')}'
              '/$rollLength'
        : 'NO.${nextFrameNumber(ref).toString().padLeft(3, '0')}';
    final previewMode =
        _video ||
            !settings.authenticViewfinder ||
            _selectedLook.viewfinder == ViewfinderKind.clean
        ? PreviewMode.look
        : (_selectedLook.viewfinder == ViewfinderKind.lcd
              ? PreviewMode.lcd
              : PreviewMode.optical);
    final lensLabel = isFront ? 'FRONT' : 'REAR';

    // The same rule the capture uses: your setting, or the camera's own.
    final stamp = settings.dateStampOverride ?? _activeLook.defaultDateStamp;

    final photo = cameraState.when(
      data: (data) => ValueListenableBuilder<CameraValue>(
        valueListenable: data.controller,
        builder: (context, value, _) {
          final o = value.deviceOrientation;
          final drawnSideways =
              o == DeviceOrientation.landscapeLeft ||
              o == DeviceOrientation.landscapeRight;
          return ViewfinderGestures(
            key: ObjectKey(data.controller),
            controller: data.controller,
            child: CameraFrame(
              // The shape the photo will have, always upright on the phone,
              // like the sensor behind it.
              aspect: 1 / _activeLook.aspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Coming back from a page that turned the screen, the camera
                  // needs a moment to follow. Until then the finder is dark
                  // rather than wrong.
                  AnimatedOpacity(
                    opacity: drawnSideways == sideways ? 1 : 0,
                    duration: Duration(
                      milliseconds: drawnSideways == sideways ? 200 : 0,
                    ),
                    child: RotatedBox(
                      quarterTurns: sideways ? turn : 0,
                      child: _ShaderCameraPreview(
                        camState: data,
                        spec: _activeLook,
                        mode: previewMode,
                      ),
                    ),
                  ),
                  if ((stamp?.enabled ?? false) &&
                      !_video &&
                      previewMode != PreviewMode.optical)
                    TurnFade(
                      builder: (_, _) => LiveStamp(
                        settings: stamp!,
                        style: _activeLook.dateStampStyle,
                      ),
                    ),
                  _ShutterBlink(count: _blinks),
                  if (_countdown != null)
                    Center(
                      child: Turned(
                        child: Text(
                          '$_countdown',
                          style: Typo.display.copyWith(
                            fontSize: 140,
                            color: Palette.cream,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
      loading: () =>
          const Center(child: CircularProgressIndicator(color: Palette.cream)),
      error: (error, _) => isCameraPermissionError(error)
          ? TurnFade(
              builder: (_, _) => CameraPermissionView(
                onRetry: () => ref.invalidate(cameraControllerProvider),
              ),
            )
          : TurnFade(
              builder: (_, _) => _CameraError(
                error: error,
                onRetry: () => ref.invalidate(cameraControllerProvider),
              ),
            ),
    );
    final plate = FilmPlate(
      frameLabel: frameNo,
      rightLabel: flashOn ? '$lensLabel · FLASH' : lensLabel,
      photo: Stack(
        fit: StackFit.expand,
        children: [
          photo,
          TurnFade(builder: (_, _) => _FinderNote(_note)),
        ],
      ),
    );

    final photos = ref.watch(photosProvider).value ?? const [];
    Widget dash(List<Shot> shots) => CameraDash(
      spec: _activeLook,
      lookList: _video ? videoPreviewLooks : null,
      video: _video,
      recording: _recording,
      onMode: (v) => unawaited(_setVideoMode(v)),
      photoCount: photos.length,
      flashLabel: flashLabel,
      flashOn: flashOn,
      lensLabel: lensLabel,
      busy: (_busy && _countdown == null) || camState == null,
      shutterLabel: _countdown != null ? 'CANCEL' : null,
      footLocked: _recording || _busy,
      onSelectLook: _pickLook,
      onShutter: _handleShutter,
      onHold: (down) => unawaited(_handleHold(down)),
      saving: shots.length,
      latestPhotoPath: shots.firstOrNull?.path ?? photos.firstOrNull?.photoPath,
      latestMirrored: shots.firstOrNull?.mirror ?? false,
      timerLabel: settings.mirrorCount ? '3S' : 'OFF',
      onTimer: () {
        if (_recording || _busy || _video) return;
        unawaited(
          ref
              .read(settingsProvider.notifier)
              .setMirrorCount(!settings.mirrorCount),
        );
      },
      onCycle: (dir) {
        if (_recording || _busy) return;
        final list = _video ? videoPreviewLooks : looks;
        final i = list.indexWhere((l) => l.id == _activeLook.id);
        _pickLook(list[(i + dir) % list.length]);
        unawaited(HapticFeedback.selectionClick());
      },
      onGallery: () {
        if (_recording || _busy) return;
        unawaited(_openPhotos());
      },
      onFlash: () {
        if (_busy) return;
        if (_video) {
          setState(() => _torch = !_torch);
          unawaited(
            ref.read(cameraControllerProvider.notifier).setTorch(on: _torch),
          );
        } else if (isFront) {
          setState(() => _frontScreenFlashOn = !_frontScreenFlashOn);
        } else {
          unawaited(
            ref.read(cameraControllerProvider.notifier).cycleFlashMode(),
          );
        }
      },
      onLens: () {
        if (_recording || _busy) return;
        unawaited(ref.read(cameraControllerProvider.notifier).switchLens());
      },
      onSettings: () {
        if (_recording || _busy) return;
        unawaited(_open(() => context.push<void>(AppRoutes.settings)));
      },
      onInfo: (look) async {
        final use = await showCameraCard(
          context,
          look,
          facing: isSideways(context) ? null : _facing,
        );
        if (use && mounted) _pickLook(look);
      },
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overStage,
      child: PopScope(
        // Back never quits mid-recording.
        canPop: !_recording,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _snack('Stop recording first.');
        },
        child: Scaffold(
          backgroundColor: Palette.stage,
          body: CameraBody(
            turn: turn,
            paper: paper,
            plate: plate,
            panel: ValueListenableBuilder<List<Shot>>(
              valueListenable: _saver.waiting,
              // A roll's frames stay a secret until it is developed.
              builder: (context, waiting, _) =>
                  dash([...waiting.where((s) => s.developed)]),
            ),
            over: [
              ScreenFlashOverlay(controller: _screenFlash),
              TurnFade(builder: (_, _) => const CoachMarks()),
            ],
          ),
        ),
      ),
    );
  }
}

/// One quick dark blink over the picture each time [count] goes up.
class _ShutterBlink extends StatelessWidget {
  const new({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        key: ValueKey(count),
        tween: Tween(begin: 1, end: 0),
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeIn,
        builder: (_, dark, _) =>
            ColoredBox(color: Palette.stage.withValues(alpha: dark)),
      ),
    );
  }
}

/// A line of news over the bottom of the picture, facing the user.
class _FinderNote extends StatelessWidget {
  const new(this.text);

  final String? text;

  @override
  Widget build(BuildContext context) {
    final line = text;
    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: line == null
              ? const SizedBox.shrink()
              : Container(
                  key: ValueKey(line),
                  margin: const EdgeInsets.all(20),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  color: Palette.cream,
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      line,
                      textAlign: TextAlign.center,
                      style: Typo.body,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Centres [child] in the plate at exactly [aspect] (width / height), as
/// large as fits, with the dark plate showing around it. No stretching, no
/// zoom-to-fill: the viewfinder is the frame the photo will have.
class CameraFrame extends StatelessWidget {
  const new({required this.aspect, required this.child, super.key});

  final double aspect;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0x33F3EBDD)),
          ),
          child: ClipRect(child: child),
        ),
      ),
    );
  }
}

/// Runs the camera preview through `shaders/preview.frag` — cheap
/// LUT+tone+vignette approximation of the selected look, per
/// docs/ARCHITECTURE.md "Preview light, render heavy". The full look.frag
/// pipeline only ever runs on the captured still.
class _ShaderCameraPreview extends StatefulWidget {
  const new({required this.camState, required this.spec, required this.mode});

  final CameraControllerState camState;
  final LookSpec spec;
  final PreviewMode mode;

  @override
  State<_ShaderCameraPreview> createState() => _ShaderCameraPreviewState();
}

class _ShaderCameraPreviewState extends State<_ShaderCameraPreview> {
  ui.FragmentProgram? _program;
  ui.Image? _lut;
  String? _lutSpecId;
  ui.FragmentShader? _shader;
  Size? _boundPhysicalSize;
  String? _boundSpecId;
  PreviewMode? _boundMode;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAssets());
  }

  @override
  void didUpdateWidget(covariant _ShaderCameraPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The mode dial (S16) can change the look between builds — reload its
    // LUT so the preview doesn't keep grading with the previous look's.
    if (oldWidget.spec.id != widget.spec.id) {
      unawaited(_loadAssets());
    }
  }

  Future<void> _loadAssets() async {
    final specId = widget.spec.id;
    final program =
        _program ?? await ui.FragmentProgram.fromAsset('shaders/preview.frag');
    final lut = await AssetImageCache.load(
      widget.spec.lutAsset ?? 'assets/luts/identity.png',
    );
    if (!mounted) return;
    setState(() {
      _program = program;
      _lut = lut;
      _lutSpecId = specId;
    });
  }

  /// (Re)binds the shader when the rendered preview's physical pixel size
  /// changes (rotation, first layout) or the selected look changes.
  /// `uSize` in preview.frag divides `FlutterFragCoord()`, which is in
  /// physical pixels, so this must be the preview's on-screen size times
  /// the device pixel ratio — needs confirming on-device that the vignette
  /// centres correctly (no way to visually verify a fragment shader from
  /// this session).
  void _bindShaderFor(Size physicalSize) {
    final program = _program;
    final lut = _lut;
    if (program == null || lut == null || _lutSpecId != widget.spec.id) {
      return;
    }
    if (_shader != null &&
        _boundPhysicalSize == physicalSize &&
        _boundSpecId == widget.spec.id &&
        _boundMode == widget.mode) {
      return;
    }

    _shader?.dispose();
    final shader = program.fragmentShader();
    bindPreviewUniforms(
      shader,
      spec: widget.spec,
      width: physicalSize.width,
      height: physicalSize.height,
      mode: widget.mode,
    );
    // Sampler 0 (uImage) is deliberately left unbound: ImageFilter.shader
    // auto-fills it with the filtered child's live rendered content — the
    // confirmed S4 spike finding
    // (integration_test/preview_shader_fps_spike_test.dart).
    shader.setImageSampler(1, lut);
    _shader = shader;
    _boundPhysicalSize = physicalSize;
    _boundSpecId = widget.spec.id;
    _boundMode = widget.mode;
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.camState.controller;
    final previewAspect = controller.value.aspectRatio;
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return ValueListenableBuilder<CameraValue>(
      valueListenable: controller,
      builder: (context, value, _) => LayoutBuilder(
        builder: (context, constraints) {
          final mediaSize = constraints.biggest;

          // CameraPreview shows the sensor's landscape frame upright for the
          // phone's current orientation: landscape aspect when the phone is
          // sideways, the inverse when upright.
          final orientation = value.deviceOrientation;
          final sideways =
              orientation == DeviceOrientation.landscapeLeft ||
              orientation == DeviceOrientation.landscapeRight;
          final displayAspect = sideways ? previewAspect : 1 / previewAspect;

          // The size CameraPreview settles on inside mediaSize (contain),
          // then scaled up to cover the plate with no letterbox.
          final fittedSize = mediaSize.aspectRatio > displayAspect
              ? Size(mediaSize.height * displayAspect, mediaSize.height)
              : Size(mediaSize.width, mediaSize.width / displayAspect);
          _bindShaderFor(fittedSize * dpr);

          final scale = math.max(
            mediaSize.width / fittedSize.width,
            mediaSize.height / fittedSize.height,
          );

          final cameraPreview = CameraPreview(controller);
          final shader = _shader;
          final filtered = shader == null
              ? cameraPreview
              : ImageFiltered(
                  imageFilter: ui.ImageFilter.shader(shader),
                  child: cameraPreview,
                );

          return ClipRect(
            child: Transform.scale(
              scale: scale,
              child: Center(child: filtered),
            ),
          );
        },
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  const new({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography, color: Palette.cream, size: 48),
            const SizedBox(height: 16),
            const Text(
              "Couldn't start the camera. Another app may be using it.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Palette.cream),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: onRetry,
              child: const Text(
                'TRY AGAIN',
                style: TextStyle(color: Palette.cream),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
