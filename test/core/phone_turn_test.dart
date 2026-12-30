import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuttr/core/platform/phone_turn.dart';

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
            onListen: (_, events) => events.success([-1, 0]),
          ),
        );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(phoneTurnProvider, (_, _) {});
    final turns = await container.read(phoneTurnProvider.future);
    expect(turns.unfollowed, -1);
    expect(turns.screen, DeviceOrientation.portraitUp);
  });
}
