import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shuttr/core/storage/photo_store.dart';
import 'package:shuttr/core/storage/shot.dart';
import 'package:shuttr/features/camera/shot_saver.dart';
import 'package:shuttr/features/looks/date_stamp.dart';
import 'package:shuttr/features/looks/look_registry.dart';
import 'package:shuttr/features/looks/look_spec.dart';
import 'package:shuttr/features/looks/render/look_renderer.dart';

import '../support/fake_codec_channel.dart';

/// Writes a file instead of developing one; fails or waits when told to.
class _FakeRenderer implements LookRenderer {
  final List<String> rendered = [];
  final List<bool> flashes = [];
  final List<int> turns = [];
  bool? flashInFile;
  int failures = 0;
  int running = 0;
  int mostAtOnce = 0;
  Completer<void>? gate;

  @override
  Future<bool?> readFlashFired(String path) async => flashInFile;

  @override
  Future<void> turnPhoto(String path, int degrees) async => turns.add(degrees);

  @override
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
    running++;
    if (running > mostAtOnce) mostAtOnce = running;
    try {
      await gate?.future;
      await Future<void>.delayed(const Duration(milliseconds: 1));
      if (failures > 0) {
        failures--;
        throw StateError('no');
      }
      flashes.add(flashFired);
      rendered.add(sourcePath.split('/').last);
      await File(outPath).writeAsString('developed');
      return RenderResult(outputPath: outPath, renderMs: 1);
    } finally {
      running--;
    }
  }
}

void main() {
  late Directory dir;
  late _FakeRenderer renderer;
  late PhotoStore store;
  late List<String> phoneGallery;
  var galleryOpen = true;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('shots');
    renderer = _FakeRenderer();
    phoneGallery = [];
    galleryOpen = true;
    store = PhotoStore(
      codec: FakeCodecChannel(),
      documentsDirectory: () async => dir,
      saveToGallery: (path, {album}) async {
        if (!galleryOpen) throw const FileSystemException('refused');
        phoneGallery.add(path.split('/').last);
      },
    );
  });

  tearDown(() => dir.deleteSync(recursive: true));

  ShotSaver saver() => ShotSaver(
    renderer: renderer,
    store: store,
    documentsDirectory: () async => dir,
    temporaryDirectory: () async => dir,
  );

  Future<Shot> shoot(
    ShotSaver to,
    int n, {
    ShotLight light = ShotLight.off,
    bool developed = true,
    int turnDegrees = 0,
  }) async {
    final path = await to.pathFor('$n');
    File(path).writeAsStringSync('original');
    final shot = Shot(
      id: '$n',
      path: path,
      lookId: looks.first.id,
      capturedAt: DateTime(2026, 12, 31, 2, 0, n),
      seed: 1,
      light: light,
      developed: developed,
      turnDegrees: turnDegrees,
    );
    await to.add(shot);
    return shot;
  }

  List<String> left() => [
    for (final f in Directory('${dir.path}/shots').listSync())
      f.path.split('/').last,
  ]..sort();

  test('ten in a row are all saved, one at a time, in order', () async {
    final s = saver();
    renderer.gate = Completer();
    for (var i = 0; i < 10; i++) {
      await shoot(s, i);
    }
    // Every one was taken and is safe before any has been developed.
    expect(s.waiting.value, hasLength(10));
    expect(left(), hasLength(20));
    renderer.gate!.complete();
    await s.drain();
    expect(s.waiting.value, isEmpty);
    expect(renderer.mostAtOnce, 1);
    expect(renderer.rendered, [for (var i = 0; i < 10; i++) '$i.jpg']);
    expect(phoneGallery, [for (var i = 0; i < 10; i++) '$i.jpg']);
    final photos = await store.listAll();
    expect(
      [for (final p in photos) p.meta.id],
      [for (var i = 9; i >= 0; i--) '$i'],
    );
    expect(photos.every((p) => p.meta.exported), isTrue);
    expect(left(), isEmpty);
  });

  test('the app closing halfway loses nothing', () async {
    final first = saver();
    renderer.gate = Completer(); // Never finishes: the app was closed.
    await shoot(first, 1);
    await shoot(first, 2);
    renderer = _FakeRenderer();
    final next = saver();
    await next.wake();
    await next.drain();
    expect([for (final p in await store.listAll()) p.meta.id], ['2', '1']);
    expect(left(), isEmpty);
  });

  test('a photo that will not develop is kept as it was taken', () async {
    final s = saver();
    renderer.failures = 3;
    await shoot(s, 1, turnDegrees: 90);
    await shoot(s, 2);
    await s.drain();
    final photos = await store.listAll();
    expect(photos, hasLength(2));
    expect(File(photos.last.photoPath).readAsStringSync(), 'original');
    expect(File(photos.first.photoPath).readAsStringSync(), 'developed');
    // Trying again never turns it twice.
    expect(renderer.turns, [90]);
  });

  test('a failure in the background does not count against it', () async {
    final s = saver()..awake = false;
    renderer.failures = 1;
    await shoot(s, 1);
    await s.drain();
    expect(s.waiting.value.single.tries, 0);
    await s.wake();
    await s.drain();
    expect(
      File((await store.listAll()).single.photoPath).readAsStringSync(),
      'developed',
    );
  });

  test('refused by the phone gallery: kept, and put there later', () async {
    galleryOpen = false;
    final s = saver();
    await shoot(s, 1);
    await s.drain();
    expect((await store.listAll()).single.meta.exported, isFalse);
    galleryOpen = true;
    await s.wake();
    expect((await store.listAll()).single.meta.exported, isTrue);
    expect(phoneGallery, ['1.jpg']);
    await s.wake();
    expect(phoneGallery, hasLength(1));
  });

  test('only a flash that really fired is styled as one', () async {
    for (final (light, inFile, fired) in [
      (ShotLight.off, true, false),
      (ShotLight.auto, false, false),
      (ShotLight.auto, true, true),
      (ShotLight.auto, null, false),
      (ShotLight.on, null, true),
      (ShotLight.screen, false, true),
    ]) {
      renderer
        ..flashInFile = inFile
        ..flashes.clear();
      final s = saver();
      await shoot(s, 1, light: light);
      await s.drain();
      expect(renderer.flashes, [fired], reason: '$light $inFile');
    }
  });

  test('a roll stays secret until its last frame', () async {
    final s = saver();
    for (var i = 0; i < rollLength - 1; i++) {
      await shoot(s, i, developed: false);
    }
    await s.drain();
    expect(await store.listAll(), isEmpty);
    expect(phoneGallery, isEmpty);
    await shoot(s, rollLength - 1, developed: false);
    await s.drain();
    expect(s.rollFinished.value, rollLength);
    expect(await store.listAll(), hasLength(rollLength));
    expect(phoneGallery, hasLength(rollLength));
  });

  test('a shot survives being written down', () {
    final shot = Shot(
      id: '7',
      path: '/x/7.jpg',
      lookId: 'digi03',
      capturedAt: DateTime(2026, 12, 31, 2),
      seed: 3.5,
      dateStamp: looks.first.defaultDateStamp,
      light: ShotLight.screen,
      mirror: true,
      accidents: true,
      turnDegrees: 270,
      developed: false,
      tries: 2,
    );
    final json = jsonEncode(shot.toJson());
    final back = Shot.fromJson(
      jsonDecode(json) as Map<String, dynamic>,
      path: shot.path,
    );
    expect(jsonEncode(back.toJson()), json);
  });
}
