// Manual visual check on real photographs, not an assertion test. Develops
// every JPEG in PHOTO_DIR through the looks at full output size, on the real
// renderer, with a real JPEG round trip, so a look can be judged next to the
// untouched photo.
//
//   PHOTO_DIR=~/photos SHEET_DIR=/tmp/out [LOOKS=digi03,instant] [FLASH=1] \
//     flutter test test/looks/photo_sheet_test.dart
//
// Skipped unless both folders are set. Files named *_flash.jpg are developed
// as if the flash had fired.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shuttr/core/platform/codec_channel.dart';
import 'package:shuttr/features/looks/look_registry.dart';
import 'package:shuttr/features/looks/look_spec.dart';
import 'package:shuttr/features/looks/render/face_finder.dart';
import 'package:shuttr/features/looks/render/look_renderer.dart';
import 'package:shuttr/features/looks/render/shader_uniforms.dart';
import 'package:shuttr/features/looks/specs/identity.dart';

/// Decodes and encodes real files, in place of the phone's native codec.
class _FileCodec implements CodecChannel {
  @override
  Future<DecodedImage> decodeForRender(String path, int maxLongEdge) async {
    final bytes = File(path).readAsBytesSync();
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) {
        final long = w > h ? w : h;
        if (long <= maxLongEdge) return const ui.TargetImageSize();
        return w >= h
            ? ui.TargetImageSize(width: maxLongEdge)
            : ui.TargetImageSize(height: maxLongEdge);
      },
    );
    final frame = (await codec.getNextFrame()).image;
    final data = (await frame.toByteData())!;
    return DecodedImage(
      rgba: data.buffer.asUint8List(),
      width: frame.width,
      height: frame.height,
    );
  }

  @override
  Future<void> encodeJpeg({
    required Uint8List rgba,
    required int width,
    required int height,
    required int quality,
    required String outPath,
  }) async {
    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgba.buffer,
      bytesOffset: rgba.offsetInBytes,
      numChannels: 4,
    );
    File(outPath).writeAsBytesSync(
      img.encodeJpg(image, quality: quality, chroma: img.JpegChroma.yuv420),
    );
  }

  @override
  Future<DateTime?> readCaptureDate(String path) async => null;

  @override
  Future<bool?> readFlashFired(String path) async => null;

  @override
  Future<void> writeCaptureDate(String path, DateTime date) async {}

  @override
  Future<void> turnPhoto(String path, int degrees) async {}
}

/// Face position from a `<photo>.face.json` next to the photo, if there is one
/// (`{"box":[l,t,r,b]}` in 0-1), standing in for on-device face detection.
class _SidecarFaces implements FaceFinder {
  new(this.path);
  final String path;

  @override
  Future<FaceHint?> find(ui.Image frame) async {
    final f = File('$path.face.json');
    if (!f.existsSync()) return null;
    final box = ((jsonDecode(f.readAsStringSync()) as Map)['box'] as List)
        .cast<num>();
    return faceHintFrom(
      box: Rect.fromLTRB(
        box[0] * frame.width.toDouble(),
        box[1] * frame.height.toDouble(),
        box[2] * frame.width.toDouble(),
        box[3] * frame.height.toDouble(),
      ),
      leftEye: null,
      rightEye: null,
      width: frame.width.toDouble(),
      height: frame.height.toDouble(),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final env = Platform.environment;
  final photos = env['PHOTO_DIR'];
  final out = env['SHEET_DIR'];

  test(
    'develop real photos',
    () async {
      Directory(out!).createSync(recursive: true);
      final wanted = env['LOOKS']?.split(',');
      final all = <LookSpec>[...looks, ...archivedLooks, identityLook];
      final chosen = wanted == null
          ? looks
          : [for (final id in wanted) all.firstWhere((l) => l.id == id)];
      final files =
          Directory(photos!)
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.jpg'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      for (final file in files) {
        final name = file.uri.pathSegments.last.replaceAll('.jpg', '');
        for (final look in chosen) {
          final result =
              await LookRenderer(
                codec: _FileCodec(),
                faceFinder: _SidecarFaces(file.path),
              ).render(
                sourcePath: file.path,
                spec: look,
                outPath: '$out/${name}__${look.id}.jpg',
                seed: double.parse(env['SEED'] ?? '7'),
                flashFired: env['FLASH'] != null || name.endsWith('_flash'),
                dateStamp: look.defaultDateStamp,
                captureDate: DateTime(2026, 12, 30, 21, 14),
                happyAccidents: env['ACCIDENTS'] != null,
                develop: look.id != identityLook.id,
              );
          // A progress line for a manual tool.
          // ignore: avoid_print
          print('$name ${look.id} ${result.renderMs} ms');
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 20)),
    skip: photos == null || out == null
        ? 'set PHOTO_DIR and SHEET_DIR to run'
        : false,
  );
}
