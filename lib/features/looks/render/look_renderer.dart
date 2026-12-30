import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:shuttr/core/platform/codec_channel.dart';
import 'package:shuttr/features/looks/date_stamp.dart';
import 'package:shuttr/features/looks/happy_accidents.dart';
import 'package:shuttr/features/looks/look_spec.dart';
import 'package:shuttr/features/looks/render/asset_image_cache.dart';
import 'package:shuttr/features/looks/render/develop.dart';
import 'package:shuttr/features/looks/render/face_finder.dart';
import 'package:shuttr/features/looks/render/frame_composite.dart';
import 'package:shuttr/features/looks/render/noise_texture.dart';
import 'package:shuttr/features/looks/render/shader_uniforms.dart';

class RenderResult {
  const new({required this.outputPath, required this.renderMs});
  final String outputPath;
  final int renderMs;
}

/// Renders a captured/imported photo through a [LookSpec].
///
/// Pipeline (docs/ARCHITECTURE.md "Photo pipeline"):
/// native decode (downsampled) → develop (per-shot levels + tint, applied
/// in the crop pass) → crop to aspect → two cheap blur passes
/// (small blur for sharpen/softness, a bright/heavy blur approximating
/// bloom) → the look.frag uber-shader → frame + date stamp composited on a
/// Canvas (docs/LOOKS.md stage 10) → native JPEG encode.
class LookRenderer {
  new({required this._codec, this._faceFinder});

  /// The real device pipeline: native codec + on-device face detection.
  factory device() {
    final codec = MethodChannelCodec();
    return LookRenderer(
      codec: codec,
      faceFinder: MlKitFaceFinder(codec: codec),
    );
  }

  final CodecChannel _codec;
  final FaceFinder? _faceFinder;

  static ui.FragmentProgram? _lookProgramCache;

  /// Whether the camera says its flash fired for [path] (EXIF); null if
  /// unknown.
  Future<bool?> readFlashFired(String path) => _codec.readFlashFired(path);

  /// Marks a just-taken photo as turned [degrees] clockwise.
  Future<void> turnPhoto(String path, int degrees) =>
      _codec.turnPhoto(path, degrees);

  Future<RenderResult> render({
    required String sourcePath,
    required LookSpec spec,
    required String outPath,
    bool flashFired = false,
    double? seed,
    DateStampSettings? dateStamp,
    DateTime? captureDate,
    bool mirror = false,
    bool happyAccidents = false,
    bool develop = true,
  }) async {
    final stopwatch = Stopwatch()..start();
    final effectiveSeed = seed ?? math.Random().nextDouble() * 1000;
    final accidents = happyAccidents
        ? accidentsFor(effectiveSeed, flashFired: flashFired)
        : Accidents.none;
    final look = applyAccidents(spec, accidents);
    final flash = flashFired && !accidents.flashMisfired;

    final decoded = await _codec.decodeForRender(
      sourcePath,
      look.outputLongEdge,
    );
    final source = await _imageFromRgba(
      decoded.rgba,
      decoded.width,
      decoded.height,
    );

    // Formats are specified landscape (4:3, 3:2); a photo shot upright
    // keeps its orientation, like turning the real camera on its side.
    final portrait = source.height > source.width;
    final correction = develop
        ? DevelopCorrection.measure(
            await _thumbnail(source),
            awbBias: look.awbBias,
          )
        : DevelopCorrection.identity;
    final cropped = _cropToAspect(
      source,
      portrait ? 1 / look.aspectRatio : look.aspectRatio,
      mirror: mirror,
      correction: correction,
    );
    source.dispose();

    // Blur widths are for a 2272 px frame; scale them so a look is the same
    // at any output size.
    final scale = math.max(cropped.width, cropped.height) / 2272;
    final blurSmall = _blur(cropped, sigma: 1.25 * scale);
    // Light that spills comes from real highlights only, so everything below
    // the threshold is cut before the blur.
    final bloom = _blur(
      cropped,
      sigma: 20 * scale,
      downscale: 4,
      brightPass: look.bloomThreshold,
    );
    final mid = _blur(cropped, sigma: 9 * scale, downscale: 4);
    final wide = _blur(cropped, sigma: 110 * scale, downscale: 16);

    final lut = await AssetImageCache.load(
      look.lutAsset ?? 'assets/luts/identity.png',
    );
    final leak = LeakPlacement.forShot(look, effectiveSeed);
    final leakImage = await AssetImageCache.load(
      leak.strength > 0 ? leak.asset : 'assets/textures/leak_00.png',
    );
    final noise = await NoiseTexture.forMedium(look.medium);

    // Faces only matter for flash: the hotspot lands on the face, and some
    // cameras give red-eye. Skipped entirely for non-flash shots.
    FaceHint? face;
    var redEye = false;
    if (flash && look.flashStrength > 0 && _faceFinder != null) {
      face = await _faceFinder.find(cropped);
      // Charming when it's an accident, annoying when it isn't.
      redEye =
          happyAccidents &&
          face != null &&
          math.Random(effectiveSeed.round() + 31).nextDouble() <
              look.redEyeChance;
    }

    final graded = await _applyLookShader(
      image: cropped,
      blurSmall: blurSmall,
      bloom: bloom,
      mid: mid,
      wide: wide,
      noise: noise,
      lut: lut,
      leakImage: leakImage,
      leak: leak,
      face: face,
      redEye: redEye,
      spec: look,
      flashFired: flash,
      seed: effectiveSeed,
      denoise: develop ? look.developDenoise : 0,
      noiseGain: _noiseGain(look, correction, flash: flash),
    );

    for (final image in [cropped, blurSmall, bloom, mid, wide]) {
      image.dispose();
    }

    final composed = await _compositeOverlays(
      graded,
      spec: look,
      dateStamp: dateStamp,
      captureDate: captureDate ?? DateTime.now(),
    );
    if (!identical(composed, graded)) {
      graded.dispose();
    }

    final byteData = await composed.toByteData();
    final width = composed.width;
    final height = composed.height;
    composed.dispose();

    if (byteData == null) {
      throw StateError('Failed to read rendered image bytes');
    }
    final rgba = byteData.buffer.asUint8List();

    await _codec.encodeJpeg(
      rgba: rgba,
      width: width,
      height: height,
      quality: look.jpegQuality,
      outPath: outPath,
    );

    stopwatch.stop();
    return RenderResult(
      outputPath: outPath,
      renderMs: stopwatch.elapsedMilliseconds,
    );
  }

  /// A real camera turns its ISO up in the dark, and its noise with it. The
  /// flash brings enough light that it hardly needs to.
  static double _noiseGain(
    LookSpec look,
    DevelopCorrection scene, {
    required bool flash,
  }) {
    final dark = ((0.36 - scene.brightness) / 0.24).clamp(0.0, 1.0);
    return 1 + (look.nightNoise - 1) * dark * (flash ? 0.4 : 1);
  }

  /// A 64 px-long-edge copy of [src] as RGBA bytes, for per-shot stats.
  Future<Uint8List> _thumbnail(ui.Image src) async {
    final scale = 64 / math.max(src.width, src.height);
    final w = math.max(1, (src.width * scale).round());
    final h = math.max(1, (src.height * scale).round());
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      src,
      ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final small = recorder.endRecording().toImageSync(w, h);
    final data = await small.toByteData();
    small.dispose();
    return data!.buffer.asUint8List();
  }

  Future<ui.Image> _imageFromRgba(Uint8List rgba, int width, int height) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  ui.Image _cropToAspect(
    ui.Image src,
    double aspectRatio, {
    bool mirror = false,
    DevelopCorrection correction = DevelopCorrection.identity,
  }) {
    final srcW = src.width.toDouble();
    final srcH = src.height.toDouble();
    final srcAspect = srcW / srcH;

    var cropW = srcW;
    var cropH = srcH;
    if (srcAspect > aspectRatio) {
      cropW = srcH * aspectRatio;
    } else {
      cropH = srcW / aspectRatio;
    }
    final left = (srcW - cropW) / 2;
    final top = (srcH - cropH) / 2;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    // "Mirror front photos" (Settings, S17): save the selfie the way it
    // looked in the viewfinder rather than how others see it.
    if (mirror) {
      canvas
        ..translate(cropW, 0)
        ..scale(-1, 1);
    }
    final srcRect = ui.Rect.fromLTWH(left, top, cropW, cropH);
    final dstRect = ui.Rect.fromLTWH(0, 0, cropW, cropH);
    final paint = ui.Paint();
    if (!correction.isIdentity) {
      paint.colorFilter = ui.ColorFilter.matrix(correction.colorMatrix);
    }
    canvas.drawImageRect(src, srcRect, dstRect, paint);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(cropW.round(), cropH.round());
    picture.dispose();
    return image;
  }

  ui.Image _blur(
    ui.Image src, {
    required double sigma,
    int downscale = 1,
    double? brightPass,
  }) {
    final w = (src.width / downscale).round().clamp(1, src.width);
    final h = (src.height / downscale).round().clamp(1, src.height);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    // Clamped at the edges: anything else blurs in black from outside the
    // frame and darkens the borders.
    final paint = ui.Paint()
      ..filterQuality = ui.FilterQuality.medium
      ..imageFilter = ui.ImageFilter.blur(
        sigmaX: sigma / downscale,
        sigmaY: sigma / downscale,
        tileMode: ui.TileMode.clamp,
      );
    if (brightPass != null && brightPass < 1) {
      // Keep only what's above the threshold, rescaled back to 0-1. The
      // matrix offset column is in 0-255 units.
      final gain = 1 / (1 - brightPass);
      final offset = -brightPass * gain * 255;
      paint.colorFilter = ui.ColorFilter.matrix(<double>[
        gain, 0, 0, 0, offset, //
        0, gain, 0, 0, offset,
        0, 0, gain, 0, offset,
        0, 0, 0, 1, 0,
      ]);
    }
    canvas.drawImageRect(
      src,
      ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      paint,
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(w, h);
    picture.dispose();
    return image;
  }

  /// Composites the look's frame asset (if any) and date stamp (if enabled)
  /// onto [image]. Returns [image] itself, untouched, when neither applies
  /// — the common case (free looks, no date stamp by default) skips the
  /// extra canvas pass entirely.
  Future<ui.Image> _compositeOverlays(
    ui.Image image, {
    required LookSpec spec,
    required DateStampSettings? dateStamp,
    required DateTime captureDate,
  }) async {
    final needsDateStamp = dateStamp != null && dateStamp.enabled;
    final frameAsset = spec.frameAsset;
    if (frameAsset == null && !needsDateStamp) return image;

    final photoW = image.width.toDouble();
    final photoH = image.height.toDouble();

    ui.Image? frame;
    var canvasSize = ui.Size(photoW, photoH);
    var windowRect = ui.Rect.fromLTWH(0, 0, photoW, photoH);
    if (frameAsset != null) {
      frame = await AssetImageCache.load(frameAsset);
      canvasSize = frameCanvasSize(photoWidth: photoW, photoHeight: photoH);
      windowRect = frameWindowRect(photoWidth: photoW, photoHeight: photoH);
    }

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    if (frame != null) {
      canvas.drawImageRect(
        frame,
        ui.Rect.fromLTWH(0, 0, frame.width.toDouble(), frame.height.toDouble()),
        ui.Rect.fromLTWH(0, 0, canvasSize.width, canvasSize.height),
        ui.Paint(),
      );
    }
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(0, 0, photoW, photoH),
      windowRect,
      ui.Paint(),
    );

    if (needsDateStamp) {
      paintDateStamp(
        canvas,
        windowRect,
        captureDate,
        dateStamp,
        style: spec.dateStampStyle,
      );
    }

    final picture = recorder.endRecording();
    final result = picture.toImageSync(
      canvasSize.width.round(),
      canvasSize.height.round(),
    );
    picture.dispose();
    return result;
  }

  Future<ui.FragmentProgram> _loadLookProgram() {
    final cached = _lookProgramCache;
    if (cached != null) return Future.value(cached);
    return ui.FragmentProgram.fromAsset('shaders/look.frag').then((program) {
      _lookProgramCache = program;
      return program;
    });
  }

  Future<ui.Image> _applyLookShader({
    required ui.Image image,
    required ui.Image blurSmall,
    required ui.Image bloom,
    required ui.Image mid,
    required ui.Image wide,
    required ui.Image noise,
    required ui.Image lut,
    required ui.Image leakImage,
    required LeakPlacement leak,
    required FaceHint? face,
    required bool redEye,
    required LookSpec spec,
    required bool flashFired,
    required double seed,
    required double denoise,
    required double noiseGain,
  }) async {
    final program = await _loadLookProgram();
    final shader = program.fragmentShader();

    bindLookUniforms(
      shader,
      spec: spec,
      width: image.width.toDouble(),
      height: image.height.toDouble(),
      flashFired: flashFired,
      seed: seed,
      leak: leak,
      face: face,
      redEye: redEye,
      denoise: denoise,
      noiseGain: noiseGain,
    );
    bindLookSamplers(
      shader,
      image: image,
      blurSmall: blurSmall,
      bloom: bloom,
      lut: lut,
      leak: leakImage,
      mid: mid,
      wide: wide,
      noise: noise,
    );

    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      ui.Paint()..shader = shader,
    );
    final picture = recorder.endRecording();
    final result = picture.toImageSync(image.width, image.height);
    picture.dispose();
    shader.dispose();
    return result;
  }
}
