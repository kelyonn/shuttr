import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuttr/core/platform/phone_turn.dart';
import 'package:shuttr/features/camera/body/camera_body.dart';

void main() {
  test('a photo from an upright phone is left alone', () {
    expect(photoTurnDegrees(0, front: false), 0);
    expect(photoTurnDegrees(0, front: true), 0);
  });

  test('top of the phone to the left: rear photo turns left', () {
    // The scene's sky is along the phone's right edge, so on the right of
    // the picture; a quarter turn counter-clockwise puts it on top.
    expect(photoTurnDegrees(1, front: false), 270);
    expect(photoTurnDegrees(-1, front: false), 90);
  });

  test('the front camera looks the other way', () {
    expect(photoTurnDegrees(1, front: true), 90);
    expect(photoTurnDegrees(-1, front: true), 270);
  });

  test('reads what the phone sends', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
          const EventChannel('shuttr/turn'),
          MockStreamHandler.inline(
            onListen: (_, events) => events.success([3, 0, true]),
          ),
        );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(phoneTurnProvider, (_, _) {});
    final turns = await container.read(phoneTurnProvider.future);
    expect(turns.held, -1);
    expect(turns.autoRotate, isTrue);
    expect(turns.unfollowed, -1);
    expect(turns.screen, DeviceOrientation.portraitUp);
  });

  test('nothing is left to turn once the screen has followed', () {
    for (final (held, screen) in [
      (0, DeviceOrientation.portraitUp),
      (1, DeviceOrientation.landscapeLeft),
      (2, DeviceOrientation.portraitDown),
      (-1, DeviceOrientation.landscapeRight),
    ]) {
      expect(PhoneTurns(held: held, screen: screen).unfollowed, 0);
    }
  });

  test('the camera faces the user, and stays put when it cannot tell', () {
    int turn(int held, {bool sideways = false, int before = 0}) =>
        cameraTurn(held: held, sideways: sideways, before: before);
    expect(turn(0), 0);
    expect(turn(1), 1);
    expect(turn(-1), -1);
    expect(turn(2, before: -1), -1);
    // The screen itself is on its side: something has to face the user.
    expect(turn(0, sideways: true), 1);
    expect(turn(0, sideways: true, before: -1), -1);
    expect(turn(-1, sideways: true), -1);
  });
}
