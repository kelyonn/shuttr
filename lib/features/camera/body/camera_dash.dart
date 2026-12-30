import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shuttr/app/theme.dart';
import 'package:shuttr/core/ui/shuttr_ui.dart';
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

/// The paper half of the camera screen: which camera, the row of cameras, the
/// shutter with the gallery and lens on either side, and the small settings.
/// Upright it is as tall as it needs; sideways it fills the panel, with the
/// shutter under your right thumb.
class CameraDash extends StatelessWidget {
  const new({
    required this.spec,
    required this.rollCount,
    required this.flashLabel,
    required this.flashOn,
    required this.lensLabel,
    required this.busy,
    required this.onSelectLook,
    required this.onShutter,
    required this.onRoll,
    required this.onFlash,
    required this.onLens,
    required this.onIndex,
    this.onInfo,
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
    super.key,
  });

  /// Swipe the camera name left/right: next (+1) or previous (-1) camera.
  final ValueChanged<int>? onCycle;

  /// Self-timer state (`OFF` / `3S`); null [onTimer] hides the cell.
  final String timerLabel;
  final VoidCallback? onTimer;

  /// Newest kept photo, shown as the gallery thumbnail.
  final String? latestPhotoPath;
  final LookSpec spec;
  final int rollCount;
  final String flashLabel;
  final bool flashOn;
  final String lensLabel;
  final bool busy;
  final ValueChanged<LookSpec> onSelectLook;
  final VoidCallback onShutter;
  final VoidCallback onRoll;
  final VoidCallback onFlash;
  final VoidCallback onLens;
  final VoidCallback onIndex;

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
    final sideways = isSideways(context);
    // Small phones: give the picture the room, not the panel.
    final tight = MediaQuery.sizeOf(context).longestSide < 740;

    final name = _NamePlate(
      spec: spec,
      onInfo: onInfo,
      onCycle: onCycle,
      size: sideways || tight ? 36 : 44,
      trailing: onMode == null
          ? null
          : _ModeSwitch(
              video: video,
              enabled: !recording && !busy,
              onMode: onMode!,
            ),
    );
    final cameras = CameraStrip(
      cameras: lookList ?? looks,
      selectedId: spec.id,
      onPick: onSelectLook,
      onInfo: onInfo,
      enabled: !recording,
      height: tight ? 54 : 62,
      grid: sideways,
    );
    final side = tight || sideways ? 56.0 : 64.0;
    final shutter = Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: tight ? 8 : 12),
      child: Row(
        children: [
          _GalleryKey(
            size: side,
            path: latestPhotoPath,
            count: rollCount,
            onTap: footLocked ? null : onRoll,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ShutterKey(
              onPressed: busy && !recording ? null : onShutter,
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
    );
    final foot = _Foot(
      flashLabel: flashLabel,
      flashOn: flashOn,
      video: video,
      onFlash: onFlash,
      onIndex: onIndex,
      locked: footLocked,
      timerLabel: timerLabel,
      onTimer: video ? null : onTimer,
    );

    if (sideways) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          name,
          Expanded(
            child: DecoratedBox(
              decoration: topRule,
              child: SingleChildScrollView(child: cameras),
            ),
          ),
          DecoratedBox(decoration: topRule, child: shutter),
          foot,
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        name,
        DecoratedBox(decoration: topRule, child: cameras),
        shutter,
        foot,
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
  });

  final LookSpec spec;
  final ValueChanged<LookSpec>? onInfo;
  final ValueChanged<int>? onCycle;
  final double size;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final mark = cameraMark(spec);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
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
                          if (onInfo != null) ...[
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

class _ShutterKey extends StatefulWidget {
  const new({
    required this.onPressed,
    required this.label,
    required this.live,
    required this.height,
  });

  final VoidCallback? onPressed;
  final String label;

  /// Recording: the key stays red.
  final bool live;
  final double height;

  @override
  State<_ShutterKey> createState() => _ShutterKeyState();
}

class _ShutterKeyState extends State<_ShutterKey> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final fill = _down || widget.live ? Palette.press : Palette.ink;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onPressed,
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
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      child: Text(
                        widget.label,
                        key: ValueKey(widget.label),
                        style: Typo.name.copyWith(
                          fontSize: 24,
                          height: 1.1,
                          letterSpacing: 2.4,
                          color: Palette.paper,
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

/// Your last photo, and the way into the gallery.
class _GalleryKey extends StatelessWidget {
  const new({
    required this.size,
    required this.path,
    required this.count,
    required this.onTap,
  });

  final double size;
  final String? path;
  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const empty = Icon(Icons.photo_library_outlined);
    final file = path;
    return _SideKey(
      size: size,
      semanticLabel: 'Gallery, $count ${count == 1 ? 'photo' : 'photos'}',
      onTap: onTap,
      child: Turned(
        child: file == null
            ? empty
            : Padding(
                padding: const EdgeInsets.all(3),
                child: Image.file(
                  File(file),
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  cacheWidth: 240,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => empty,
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
    required this.onIndex,
    required this.locked,
    required this.timerLabel,
    required this.onTimer,
  });

  final String flashLabel;
  final bool flashOn;
  final bool video;
  final VoidCallback onFlash;
  final VoidCallback onIndex;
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
              child: Turned(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        Icon(icon, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          text,
                          style: Typo.labelBold.copyWith(
                            fontSize: 12,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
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
            locked ? null : onIndex,
            semantics: 'Settings',
          ),
        ],
      ),
    );
  }
}

/// PHOTO | VIDEO, two cells big enough for a thumb.
class _ModeSwitch extends StatelessWidget {
  const new({required this.video, required this.enabled, required this.onMode});

  final bool video;
  final bool enabled;
  final ValueChanged<bool> onMode;

  @override
  Widget build(BuildContext context) {
    Widget cell(String label, {required bool on, required bool value}) {
      return TapCell(
        onTap: enabled && !on ? () => onMode(value) : null,
        on: on,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        semanticLabel: label,
        child: ExcludeSemantics(
          child: Turned(
            child: Text(label, style: Typo.label.copyWith(letterSpacing: 1.2)),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(border: Border.all(color: Palette.ink)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          cell('PHOTO', on: !video, value: false),
          cell('VIDEO', on: video, value: true),
        ],
      ),
    );
  }
}
