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
}
