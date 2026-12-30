import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:shuttr/core/storage/shot.dart';
import 'package:shuttr/features/camera/shot_saver.dart';
import 'package:shuttr/features/looks/date_stamp.dart';
import 'package:shuttr/features/looks/look_spec.dart';

/// Turns a shutter press into a photo: takes it (optionally behind a
/// screen-flash sequence via `beforeCapture`/`afterCapture`) and hands the
/// original to the [ShotSaver], which develops and saves it by itself. By the
/// time this returns the photo is safe and the camera is free for the next
/// one (RULES.md rule 2).
class CaptureService {
  new({ShotSaver? saver}) : _saver = saver ?? ShotSaver.instance;

  final ShotSaver _saver;

  Future<Shot> capture({
    required CameraController controller,
    required LookSpec spec,
    bool softFlash = false,
    bool mirror = false,
    bool happyAccidents = false,
    bool developed = true,
    int turnDegrees = 0,
    DateStampSettings? dateStampOverride,
    Future<void> Function()? beforeCapture,
    Future<void> Function()? afterCapture,
  }) async {
    if (beforeCapture != null) await beforeCapture();
    final light = switch (controller.value.flashMode) {
      _ when softFlash => ShotLight.screen,
      FlashMode.always || FlashMode.torch => ShotLight.on,
      FlashMode.auto => ShotLight.auto,
      FlashMode.off => ShotLight.off,
    };
    final XFile captured;
    try {
      captured = await controller.takePicture();
    } finally {
      if (afterCapture != null) await afterCapture();
    }

    final now = DateTime.now();
    final id = now.microsecondsSinceEpoch.toString();
    final path = await _saver.pathFor(id);
    await _move(File(captured.path), path);
    final shot = Shot(
      id: id,
      path: path,
      lookId: spec.id,
      capturedAt: now,
      seed: math.Random().nextDouble() * 1000,
      // A Settings override (S17) applies to every look; otherwise each look
      // decides its own default (docs/LOOKS.md).
      dateStamp: dateStampOverride ?? spec.defaultDateStamp,
      light: light,
      mirror: mirror,
      accidents: happyAccidents,
      turnDegrees: turnDegrees,
      developed: developed,
    );
    await _saver.add(shot);
    return shot;
  }

  /// Moving is instant; copying is only for when the two folders are on
  /// different storage.
  static Future<void> _move(File from, String to) async {
    try {
      await from.rename(to);
    } on FileSystemException {
      await from.copy(to);
      await from.delete();
    }
  }
}
