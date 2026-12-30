import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shuttr/core/platform/codec_channel.dart';
import 'package:shuttr/features/looks/look_registry.dart';
import 'package:shuttr/features/looks/look_spec.dart';
import 'package:shuttr/features/looks/render/look_renderer.dart';
import 'package:shuttr/features/looks/specs/identity.dart';

import '../support/fake_codec_channel.dart';

/// A flat grey "photo" of the given level.
class _FlatCodec extends FakeCodecChannel {
  new(this.v);
  final int v;

  @override
  Future<DecodedImage> decodeForRender(String path, int maxLongEdge) async {
    const w = 64;
    const h = 48;
    final rgba = Uint8List(w * h * 4)..fillRange(0, w * h * 4, v);
    for (var i = 3; i < rgba.length; i += 4) {
      rgba[i] = 255;
    }
    return DecodedImage(rgba: rgba, width: w, height: h);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  setUp(() => tempDir = Directory.systemTemp.createTempSync('look_character'));
  tearDown(() => tempDir.deleteSync(recursive: true));

  test('de-HDR blows a bright region and sinks a dark one', () async {
    Future<int> lumaOf(int v, double hdr) async {
      final codec = _FlatCodec(v);
      await LookRenderer(codec: codec).render(
        sourcePath: 'fake.jpg',
        spec: identityLook.copyWith(hdrUndo: hdr),
        outPath: '${tempDir.path}/hdr.jpg',
        seed: 1,
        develop: false,
      );
      final px = codec.encodedRgba.single;
      return px[(24 * 64 + 32) * 4];
    }

    // develop: false means no wide blur is bound, so the stage reads the
    // small blur; a flat patch is unaffected by which blur it is.
    expect(await lumaOf(200, 1), greaterThan(await lumaOf(200, 0)));
    expect(await lumaOf(40, 1), lessThan(await lumaOf(40, 0)));
  });

  test(
    'film highlights roll off instead of clipping, shadows stay open',
    () async {
      Future<int> out(int v) async {
        final codec = _FlatCodec(v);
        await LookRenderer(codec: codec).render(
          sourcePath: 'fake.jpg',
          spec: identityLook.copyWith(highlightClip: 0.7),
          outPath: '${tempDir.path}/clip.jpg',
          seed: 1,
          develop: false,
        );
        return codec.encodedRgba.single[(24 * 64 + 32) * 4];
      }

      // Still telling a bright cloud from the sun next to it, short of white.
      expect(await out(255), lessThan(250));
      expect(await out(255), greaterThan(await out(235)));
      expect(await out(20), closeTo(20, 3));
    },
  );

  test('night noise: the same camera is noisier in the dark', () async {
    Future<double> grit(int v) async {
      final codec = _FlatCodec(v);
      await LookRenderer(codec: codec).render(
        sourcePath: 'fake.jpg',
        spec: identityLook.copyWith(grainAmount: 3, nightNoise: 2),
        outPath: '${tempDir.path}/noise.jpg',
        seed: 1,
      );
      return _spread(codec.encodedRgba.single);
    }

    expect(await grit(20), greaterThan(await grit(120) * 1.2));
  });

  test('every camera stays as quiet as the real thing', () async {
    // Real 1999-2008 compacts measured 1.3 to 2 levels of luma noise, fast
    // film scans 3 to 7. Above that it reads as an effect, not a camera.
    for (final look in _unframed) {
      final codec = _FlatCodec(120);
      await LookRenderer(codec: codec).render(
        sourcePath: 'fake.jpg',
        spec: look.copyWith(lightLeakChance: 0, dustAmount: 0),
        outPath: '${tempDir.path}/quiet.jpg',
        seed: 1,
      );
      final noise = _spread(codec.encodedRgba.single);
      final film = look.medium == Medium.film;
      expect(noise, greaterThan(0.6), reason: look.id);
      expect(noise, lessThan(film ? 9 : 4), reason: look.id);
    }
  });

  test('flash is metered: it never whites out a normal face', () async {
    for (final look in _unframed) {
      final codec = _FlatCodec(150);
      await LookRenderer(codec: codec).render(
        sourcePath: 'fake.jpg',
        spec: look.copyWith(lightLeakChance: 0, dustAmount: 0),
        outPath: '${tempDir.path}/flash.jpg',
        seed: 1,
        flashFired: true,
      );
      final px = codec.encodedRgba.single;
      const centre = (24 * 64 + 32) * 4;
      expect(px[centre + 1], lessThan(248), reason: look.id);
      expect(px[centre + 1], greaterThan(px[1]), reason: look.id);
    }
  });
}

/// Cameras whose picture fills the file (the instant print has a border).
final Iterable<LookSpec> _unframed = looks.where((l) => l.frameAsset == null);

/// Pixel-to-pixel spread of the middle of a flat 64-wide frame, in levels.
double _spread(Uint8List px) {
  final v = <double>[];
  for (var y = 14; y < 34; y++) {
    for (var x = 20; x < 44; x++) {
      final i = (y * 64 + x) * 4;
      v.add(0.299 * px[i] + 0.587 * px[i + 1] + 0.114 * px[i + 2]);
    }
  }
  final mean = v.reduce((a, b) => a + b) / v.length;
  final sq = v.map((x) => (x - mean) * (x - mean)).reduce((a, b) => a + b);
  return math.sqrt(sq / v.length);
}
