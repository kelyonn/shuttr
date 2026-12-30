import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shuttr/core/storage/photo_store.dart';
import 'package:shuttr/core/storage/shot.dart';
import 'package:shuttr/features/looks/look_registry.dart';
import 'package:shuttr/features/looks/render/look_renderer.dart';

/// Roll mode: like a real film camera, you shoot a whole roll without
/// seeing anything, then it develops all at once.
const rollLength = 27;

/// Saves every photo by itself, so you can keep shooting.
///
/// The press only writes the original to `shots/` and moves on. Developing
/// and saving happen behind it, one photo at a time (a burst can't blow the
/// memory budget on a budget phone), oldest first. Whatever was still waiting
/// when the app closed is picked up the next time it opens.
class ShotSaver {
  new({
    LookRenderer? renderer,
    PhotoStore? store,
    Future<Directory> Function()? documentsDirectory,
    Future<Directory> Function()? temporaryDirectory,
  }) : _renderer = renderer ?? LookRenderer.device(),
       _store = store ?? PhotoStore(),
       _documentsDirectory =
           documentsDirectory ?? getApplicationDocumentsDirectory,
       _temporaryDirectory = temporaryDirectory ?? getTemporaryDirectory;

  /// The one the app uses: saving outlives whichever screen started it.
  static final ShotSaver instance = ShotSaver();

  /// After this many failures the photo is kept as it was taken, without the
  /// look, rather than not at all.
  static const _maxTries = 3;

  final LookRenderer _renderer;
  final PhotoStore _store;
  final Future<Directory> Function() _documentsDirectory;
  final Future<Directory> Function() _temporaryDirectory;

  final ValueNotifier<List<Shot>> _waiting = ValueNotifier(const []);

  /// Photos taken but not yet saved, newest first.
  ValueListenable<List<Shot>> get waiting => _waiting;

  /// Set to the number of frames when a full roll has just been developed.
  final ValueNotifier<int> rollFinished = ValueNotifier(0);

  /// False while the app is in the background, where a phone may refuse the
  /// graphics work. A failure there doesn't count against the photo.
  bool awake = true;

  Future<void>? _working;

  Future<Directory> _dir() async {
    final dir = Directory('${(await _documentsDirectory()).path}/shots');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// Where the original of shot [id] goes.
  Future<String> pathFor(String id) async => '${(await _dir()).path}/$id.jpg';

  Future<void> _write(Shot shot) =>
      File('${File(shot.path).parent.path}/${shot.id}.json')
          .writeAsString(jsonEncode(shot.toJson()), flush: true);

  /// Takes over a photo whose original is already at [Shot.path]. It is safe
  /// once this returns.
  Future<void> add(Shot shot) async {
    await _write(shot);
    _waiting.value = [shot, ..._waiting.value];
    _start();
  }

  /// Carries on with anything an earlier session left, and with anything
  /// that failed while the app was away.
  Future<void> wake() async {
    awake = true;
    _stuck.clear();
    final known = {for (final s in _waiting.value) s.id};
    final found = <Shot>[];
    await for (final file in (await _dir()).list()) {
      if (file is! File || !file.path.endsWith('.json')) continue;
      final path = file.path.replaceFirst(RegExp(r'json$'), 'jpg');
      try {
        final shot = Shot.fromJson(
          jsonDecode(await file.readAsString()) as Map<String, dynamic>,
          path: path,
        );
        if (known.contains(shot.id)) continue;
        if (File(path).existsSync()) {
          found.add(shot);
        } else {
          await file.delete();
        }
      } on Object catch (error) {
        debugPrint('Unreadable shot ${file.path}: $error');
      }
    }
    if (found.isNotEmpty) {
      _waiting.value = [..._waiting.value, ...found]
        ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
    }
    _start();
    await _store.exportMissing();
  }

  /// Completes when nothing is waiting any more (or it can't go on for now).
  Future<void> drain() => _working ?? Future.value();

  void _start() => _working ??= _work().whenComplete(() => _working = null);

  /// Photos that wouldn't save however often it was tried. They wait for the
  /// next [wake], out of the way of the rest.
  final _stuck = <String>{};

  Future<void> _work() async {
    while (true) {
      final shot = _waiting.value.reversed
          .where((s) => !_stuck.contains(s.id))
          .firstOrNull;
      if (shot == null) return;
      try {
        await _develop(shot);
        _replace(shot, null);
      } on Object catch (error) {
        debugPrint('Shot ${shot.id} not saved yet: $error');
        if (!awake) return;
        if (!File(shot.path).existsSync()) {
          _replace(shot, null);
          continue;
        }
        // Not [shot] itself: it may have been turned upright by now.
        final now = _waiting.value.firstWhere((s) => s.id == shot.id);
        final failed = now.copyWith(tries: now.tries + 1);
        if (failed.tries > _maxTries) _stuck.add(shot.id);
        _replace(shot, failed);
        try {
          await _write(failed);
        } on Object {
          _stuck.add(shot.id);
        }
      }
    }
  }

  void _replace(Shot old, Shot? now) => _waiting.value = [
    for (final s in _waiting.value)
      if (s.id != old.id) s else ?now,
  ];

  Future<void> _develop(Shot shot) async {
    var current = shot;
    if (shot.turnDegrees != 0) {
      await _renderer.turnPhoto(shot.path, shot.turnDegrees);
      current = shot.copyWith(turnDegrees: 0);
      _replace(shot, current);
      await _write(current);
    }
    // Only style a flash the phone really fired: on AUTO in daylight it
    // doesn't, and the photo's own record says so. With no record, ON counts
    // as fired and AUTO doesn't.
    final flash = switch (shot.light) {
      ShotLight.off => false,
      ShotLight.screen => true,
      ShotLight.on || ShotLight.auto =>
        await _renderer.readFlashFired(shot.path) ?? shot.light == ShotLight.on,
    };
    final spec = lookById(shot.lookId);
    final plain = shot.tries >= _maxTries;
    final out =
        '${(await _temporaryDirectory()).path}/shuttr_rendered_${shot.id}.jpg';
    if (!plain) {
      await _renderer.render(
        sourcePath: shot.path,
        spec: spec,
        outPath: out,
        flashFired: flash,
        seed: shot.seed,
        dateStamp: shot.dateStamp,
        captureDate: shot.capturedAt,
        mirror: shot.mirror,
        happyAccidents: shot.accidents,
      );
    }
    await _store.save(
      id: shot.id,
      originalCapturePath: shot.path,
      renderedPath: plain ? shot.path : out,
      spec: spec,
      seed: shot.seed,
      dateStamp: shot.dateStamp,
      flashFired: flash,
      accidents: shot.accidents,
      capturedAt: shot.capturedAt,
      developed: shot.developed,
    );
    for (final path in [
      out,
      '${File(shot.path).parent.path}/${shot.id}.json',
      shot.path,
    ]) {
      final file = File(path);
      if (file.existsSync()) await file.delete();
    }
    if (!shot.developed) await _finishRoll(shot);
  }

  /// The last frame of a roll develops the whole thing.
  Future<void> _finishRoll(Shot last) async {
    final more = _waiting.value.any((s) => !s.developed && s.id != last.id);
    if (more || await _store.exposuresOnRoll() < rollLength) return;
    rollFinished.value = 0;
    rollFinished.value = await _store.developRoll();
  }
}
