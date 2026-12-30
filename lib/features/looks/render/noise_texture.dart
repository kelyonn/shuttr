import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:shuttr/features/looks/look_spec.dart';

/// Tiling noise for look.frag, made once per app start instead of shipped as
/// an image. Red is brightness noise, green and blue are colour noise, each
/// with a standard deviation of 0.15 around 0.5.
///
/// The shapes come from measuring flat patches in files from about fifty real
/// 1999-2008 compacts: brightness noise nearly pixel-sized, colour noise in
/// soft blotches several pixels wide. Film grain is rounder, clumpier and
/// almost colourless.
abstract final class NoiseTexture {
  static const size = 512;
  static final Map<Medium, Future<ui.Image>> _cache = {};

  static Future<ui.Image> forMedium(Medium medium) =>
      _cache.putIfAbsent(medium, () => _build(medium));

  static Future<ui.Image> _build(Medium medium) {
    final rng = math.Random(medium.index + 2003);
    final film = medium == Medium.film;
    final luma = film
        ? _mix(_bandPass(rng, 0.95, 3.2), _bandPass(rng, 2.2, 6), 0.45)
        : _blur(_white(rng), 0.62);
    Float64List colour() => film
        ? _blur(_white(rng), 1.3)
        : _mix(_blur(_white(rng), 0.9), _blur(_white(rng), 3.2), 0.75);
    final cb = colour();
    final cr = colour();

    final rgba = Uint8List(size * size * 4);
    int level(double v) => (127.5 + v * 0.15 * 255).round().clamp(0, 255);
    for (var i = 0; i < size * size; i++) {
      rgba[i * 4] = level(luma[i]);
      rgba[i * 4 + 1] = level(cb[i]);
      rgba[i * 4 + 2] = level(cr[i]);
      rgba[i * 4 + 3] = 255;
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      size,
      size,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }

  static Float64List _white(math.Random rng) {
    final out = Float64List(size * size);
    for (var i = 0; i < out.length; i += 2) {
      // Box-Muller: two normal values from two uniform ones.
      final r = math.sqrt(-2 * math.log(1 - rng.nextDouble()));
      final a = 2 * math.pi * rng.nextDouble();
      out[i] = r * math.cos(a);
      out[i + 1] = r * math.sin(a);
    }
    return out;
  }

  /// Gaussian blur that wraps at the edges (so the tile repeats without a
  /// seam), scaled back to a standard deviation of 1.
  static Float64List _blur(Float64List src, double sigma) {
    final radius = math.max(1, (sigma * 3).ceil());
    final kernel = [
      for (var i = -radius; i <= radius; i++)
        math.exp(-i * i / (2 * sigma * sigma)),
    ];
    const mask = size - 1;
    final tmp = Float64List(src.length);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        var v = 0.0;
        for (var k = 0; k < kernel.length; k++) {
          v += kernel[k] * src[y * size + ((x + k - radius) & mask)];
        }
        tmp[y * size + x] = v;
      }
    }
    final out = Float64List(src.length);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        var v = 0.0;
        for (var k = 0; k < kernel.length; k++) {
          v += kernel[k] * tmp[((y + k - radius) & mask) * size + x];
        }
        out[y * size + x] = v;
      }
    }
    return _normalised(out);
  }

  static Float64List _bandPass(math.Random rng, double fine, double coarse) {
    final base = _white(rng);
    final a = _blur(base, fine);
    final b = _blur(base, coarse);
    for (var i = 0; i < a.length; i++) {
      a[i] -= b[i] * 0.55;
    }
    return _normalised(a);
  }

  static Float64List _mix(Float64List a, Float64List b, double amount) {
    for (var i = 0; i < a.length; i++) {
      a[i] += b[i] * amount;
    }
    return _normalised(a);
  }

  static Float64List _normalised(Float64List v) {
    var sum = 0.0;
    var squares = 0.0;
    for (final x in v) {
      sum += x;
      squares += x * x;
    }
    final mean = sum / v.length;
    final sd = math.sqrt(squares / v.length - mean * mean);
    for (var i = 0; i < v.length; i++) {
      v[i] = (v[i] - mean) / sd;
    }
    return v;
  }
}
