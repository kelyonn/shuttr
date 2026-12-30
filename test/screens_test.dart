// Every screen, on a small and a normal phone, both ways up. A layout that
// overflows throws in tests, so pumping cleanly is the assertion.
//
// To look at them instead of just checking them:
//   SCREENS_DIR=/tmp/screens [SCREENS_PHOTOS=~/photos] \
//     flutter test test/screens_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuttr/app/app.dart';
import 'package:shuttr/app/router.dart';
import 'package:shuttr/app/theme.dart';
import 'package:shuttr/core/storage/photo_meta.dart';
import 'package:shuttr/core/storage/photo_store.dart';
import 'package:shuttr/core/ui/shuttr_ui.dart';
import 'package:shuttr/core/ui/turn.dart';
import 'package:shuttr/features/camera/body/camera_body.dart';
import 'package:shuttr/features/camera/body/camera_card.dart';
import 'package:shuttr/features/camera/body/camera_dash.dart';
import 'package:shuttr/features/camera/camera_screen.dart';
import 'package:shuttr/features/dump/dump_screen.dart';
import 'package:shuttr/features/gallery/photo_viewer_screen.dart';
import 'package:shuttr/features/import/import_screen.dart';
import 'package:shuttr/features/looks/look_registry.dart';
import 'package:shuttr/features/settings/settings_repository.dart';
import 'package:shuttr/features/video/video_looks.dart';
import 'package:shuttr/features/video/video_roll_screen.dart';

/// How the pretend phone is held.
int _held = 0;

final String? _out = Platform.environment['SCREENS_DIR'];

const Map<String, Size> _sizes = {
  'small_upright': Size(360, 640),
  'small_sideways': Size(640, 360),
  'phone_upright': Size(412, 915),
  'phone_sideways': Size(915, 412),
};

void main() {
  late Directory docs;
  late List<StoredPhoto> photos;

  setUpAll(() async {
    if (_out != null) await _loadFonts();
    docs = Directory.systemTemp.createTempSync('screens');
    final sources = _photoFiles(docs);
    for (final d in ['photos', 'originals', 'meta']) {
      Directory('${docs.path}/$d').createSync();
    }
    for (var i = 0; i < sources.length; i++) {
      final meta = PhotoMeta(
        id: '${1000 + i}',
        lookId: looks[i % looks.length].id,
        lookVersion: 1,
        capturedAt: DateTime(2026, 12, 30 - i, 18, 42),
        source: PhotoSource.capture,
        seed: 1,
      );
      sources[i].copySync('${docs.path}/photos/${meta.id}.jpg');
      File('${docs.path}/meta/${meta.id}.json')
          .writeAsStringSync(jsonEncode(meta.toJson()));
    }
    photos = await PhotoStore(documentsDirectory: () async => docs).listAll();
  });

  tearDownAll(() => docs.deleteSync(recursive: true));

  setUp(() {
    _held = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockStreamHandler(
        const EventChannel('shuttr/turn'),
        MockStreamHandler.inline(
          onListen: (_, events) => events.success([_held, 0, true]),
        ),
      )
      ..setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/camera'),
        (call) async => call.method == 'availableCameras' ? <Object?>[] : null,
      )
      ..setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => docs.path,
      );
  });

  Future<ProviderContainer> start(
    WidgetTester tester,
    Size size, {
    Map<String, Object> prefs = const {},
    Widget? home,
  }) async {
    tester.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2
      ..padding = FakeViewPadding(
        top: 48,
        bottom: 48,
        left: size.width > size.height ? 60 : 0,
      );
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'onboarded': true,
      'coachMarksSeen': true,
      ...prefs,
    });
    final store = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        // A fresh tree each time, so no sheet stays open from the last one.
        key: UniqueKey(),
        container: container,
        child: home == null
            ? const ShuttrApp()
            : MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: shuttrTheme(),
                home: home,
              ),
      ),
    );
    await _settle(tester);
    return container;
  }

  Widget camera(
    String? photo, {
    bool video = false,
    int turn = 0,
    int saving = 0,
  }) {
    final look = video ? videoPreviewLooks.first : looks.first;
    return Scaffold(
      body: Builder(
        builder: (context) => CameraBody(
          paper: Palette.paper,
          turn: isSideways(context) ? 1 : turn,
          plate: FilmPlate(
            frameLabel: video ? '● REC 0:07' : 'NO.018',
            rightLabel: 'REAR · FLASH',
            photo: CameraFrame(
              aspect: 1 / look.aspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (photo != null)
                    TurnFade(
                      builder: (_, _) =>
                          Image.file(File(photo), fit: BoxFit.cover),
                    ),
                  TurnFade(
                    builder: (_, _) => LiveStamp(
                      settings:
                          look.defaultDateStamp ??
                          looks.first.defaultDateStamp!,
                      style: look.dateStampStyle,
                    ),
                  ),
                ],
              ),
            ),
          ),
          panel: CameraDash(
            spec: look,
            lookList: video ? videoPreviewLooks : null,
            video: video,
            recording: video,
            photoCount: 8,
            flashLabel: 'ON',
            flashOn: true,
            lensLabel: 'REAR',
            busy: false,
            latestPhotoPath: photo,
            saving: saving,
            onMode: (_) {},
            onTimer: () {},
            onInfo: (_) {},
            onSelectLook: (_) {},
            onShutter: () {},
            onHold: (_) {},
            onGallery: () {},
            onFlash: () {},
            onLens: () {},
            onSettings: () {},
          ),
        ),
      ),
    );
  }

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    Future<void> check(WidgetTester tester, String screen) async {
      expect(tester.takeException(), isNull, reason: '$screen $name');
      await _save(tester, '${screen}_$name');
    }

    testWidgets('welcome pages fit: $name', (tester) async {
      await start(tester, size, prefs: {'onboarded': false});
      await check(tester, '01_welcome');
      await tester.tap(find.text('NEXT'));
      await _settle(tester);
      await check(tester, '02_how');
      await tester.tap(find.text('NEXT'));
      await _settle(tester);
      await check(tester, '03_access');
    });

    testWidgets('camera fits, with tips and with no camera: $name', (
      tester,
    ) async {
      await start(tester, size, prefs: {'coachMarksSeen': false});
      await check(tester, '04_tips');
      await tester.ensureVisible(find.text('GOT IT'));
      await tester.tap(find.text('GOT IT'));
      await _settle(tester);
      expect(find.text('SHOOT'), findsOneWidget);
      await check(tester, '05_no_camera');
    });

    testWidgets('camera fits: $name', (tester) async {
      await start(tester, size, home: camera(photos.first.photoPath));
      await check(tester, '05_camera');
      await start(
        tester,
        size,
        home: camera(photos.first.photoPath, video: true),
      );
      await check(tester, '06_video');
    });

    testWidgets('camera card fits: $name', (tester) async {
      await start(
        tester,
        size,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showCameraCard(context, looks.first),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await _settle(tester);
      await check(tester, '07_card');
    });

    // The camera's screen stays upright; the phone is what turns.
    if (size.height > size.width) {
      for (final turn in [1, -1]) {
        testWidgets('camera fits turned $turn: $name', (tester) async {
          await start(
            tester,
            size,
            home: camera(photos.first.photoPath, turn: turn, saving: 3),
          );
          await check(tester, '08_turned$turn');
          await start(
            tester,
            size,
            home: camera(photos.first.photoPath, turn: turn, video: true),
          );
          await check(tester, '08_turned_video$turn');
        });

        testWidgets('the whole camera turns $turn: $name', (tester) async {
          _held = turn;
          await start(tester, size, prefs: {'coachMarksSeen': false});
          await check(tester, '04_tips_turned$turn');
          await tester.ensureVisible(find.text('GOT IT'));
          await tester.tap(find.text('GOT IT'));
          await _settle(tester);
          await check(tester, '05_no_camera_turned$turn');
          await tester.tap(
            find.bySemanticsLabel(RegExp('^About')).hitTestable(),
          );
          await _settle(tester);
          await check(tester, '07_card_turned$turn');
        });
      }
    }

    testWidgets('gallery and settings fit: $name', (tester) async {
      final container = await start(tester, size);
      final router = container.read(routerProvider);
      await tester.runAsync(() async {
        router.push<void>(AppRoutes.gallery).ignore();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      // Each file it reads needs its own turn of the real event loop.
      for (var i = 0; i < 80; i++) {
        if (find.textContaining('PHOTOS').evaluate().isNotEmpty) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 4)),
        );
        await tester.pump();
      }
      await _settle(tester);
      expect(find.textContaining('PHOTOS'), findsOneWidget);
      await check(tester, '09_gallery');
      await tester.tap(find.text('SELECT'));
      await _settle(tester);
      await check(tester, '10_select');
      router
        ..go(AppRoutes.camera)
        ..push<void>(AppRoutes.settings).ignore();
      await _settle(tester);
      await check(tester, '11_settings');
      await tester.tap(find.text('DATE STAMP'));
      await _settle(tester);
      await check(tester, '12_stamp');
    });

    testWidgets('viewer, import, collage, videos fit: $name', (tester) async {
      final paths = [for (final p in photos.take(4)) p.photoPath];
      await start(
        tester,
        size,
        home: PhotoViewerScreen(photos: photos, initialIndex: 1),
      );
      await check(tester, '13_viewer');
      await tester.tap(find.text('ANOTHER CAMERA'));
      await _settle(tester);
      await check(tester, '14_another_camera');
      await start(tester, size, home: ImportScreen(paths: paths));
      await check(tester, '15_import');
      await start(tester, size, home: DumpScreen(photoPaths: paths));
      await check(tester, '16_collage');
      await start(tester, size, home: const VideoRollScreen());
      await check(tester, '17_videos');
    });
  }
}

/// Lets real file reads and image decodes finish, then the animations.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Real photos when asked for, otherwise plain ones of both shapes.
List<File> _photoFiles(Directory dir) {
  final from = Platform.environment['SCREENS_PHOTOS'];
  if (from != null) {
    final files = Directory(from).listSync().whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return files;
  }
  return [
    for (var i = 0; i < 7; i++)
      File('${dir.path}/p$i.jpg')..writeAsBytesSync(
        img.encodeJpg(
          img.fill(
            img.Image(width: i.isEven ? 40 : 30, height: i.isEven ? 30 : 40),
            color: img.ColorRgb8(120, 90 + i * 15, 80),
          ),
        ),
      ),
  ];
}

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(File(f).readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  }

  final root = Platform.environment['FLUTTER_ROOT'];
  await load('Anton', ['assets/fonts/Anton-Regular.ttf']);
  await load('IBMPlexMono', [
    'assets/fonts/IBMPlexMono-Regular.ttf',
    'assets/fonts/IBMPlexMono-Medium.ttf',
    'assets/fonts/IBMPlexMono-SemiBold.ttf',
  ]);
  await load('CormorantGaramond', [
    'assets/fonts/CormorantGaramond-Italic.ttf',
  ]);
  if (root != null) {
    await load('MaterialIcons', [
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
  }
}

Future<void> _save(WidgetTester tester, String name) async {
  final dir = _out;
  if (dir == null) return;
  var object = tester.renderObject(find.byType(MaterialApp));
  while (!object.isRepaintBoundary) {
    object = object.parent!;
  }
  // The only way to photograph a widget test.
  // ignore: invalid_use_of_protected_member
  final layer = object.layer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(dir).createSync(recursive: true);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}
