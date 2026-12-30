import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuttr/features/camera/body/camera_dash.dart';
import 'package:shuttr/features/looks/look_registry.dart';
import 'package:shuttr/features/looks/look_spec.dart';

void main() {
  void screen(WidgetTester tester, Size size) {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Widget dash({
    ValueChanged<LookSpec>? onSelect,
    ValueChanged<LookSpec>? onInfo,
    bool locked = false,
    VoidCallback? onGallery,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: CameraDash(
            spec: looks.first,
            photoCount: 8,
            flashLabel: 'OFF',
            flashOn: false,
            lensLabel: 'REAR',
            busy: false,
            footLocked: locked,
            onInfo: onInfo,
            onSelectLook: onSelect ?? (_) {},
            onShutter: () {},
            onGallery: onGallery ?? () {},
            onFlash: () {},
            onLens: () {},
            onSettings: () {},
          ),
        ),
      ),
    );
  }

  for (final (name, size) in [
    ('upright', const Size(400, 800)),
    ('sideways', const Size(800, 400)),
  ]) {
    testWidgets('every camera is one tap away, $name', (tester) async {
      screen(tester, size);
      LookSpec? picked;
      await tester.pumpWidget(dash(onSelect: (l) => picked = l));

      for (final look in looks) {
        expect(find.text(shortCameraName(look)), findsOneWidget);
      }
      expect(find.byIcon(Icons.lock), findsNothing);
      expect(find.text('SHOOT'), findsOneWidget);

      await tester.tap(find.text('INSTANT'));
      expect(picked?.id, 'instant');
    });
  }

  testWidgets('holding a camera opens its card', (tester) async {
    screen(tester, const Size(400, 800));
    LookSpec? asked;
    await tester.pumpWidget(dash(onInfo: (l) => asked = l));
    await tester.longPress(find.text('DISPOSABLE'));
    expect(asked?.id, 'disposable');
  });

  testWidgets('the gallery is locked while a shot is being taken', (
    tester,
  ) async {
    screen(tester, const Size(400, 800));
    var opened = 0;
    await tester.pumpWidget(dash(locked: true, onGallery: () => opened++));
    await tester.tap(find.bySemanticsLabel(RegExp('^Gallery')));
    expect(opened, 0);
  });
}
