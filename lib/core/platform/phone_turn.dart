import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How the phone is held and how the app's screen is turned (TurnPlugin.kt).
class PhoneTurns {
  const new({this.held = 0, this.screen, this.autoRotate = false});

  /// Quarter turns counter-clockwise the phone is held: 0 upright, 1 with its
  /// top to the left, -1 with its top to the right, 2 upside down. Known the
  /// moment the phone is turned.
  final int held;

  /// Which way up the app is drawn; null if the phone doesn't say.
  final DeviceOrientation? screen;

  /// The phone's own auto-rotate switch.
  final bool autoRotate;

  /// Quarter turns the phone is held that the screen has not followed.
  int get unfollowed {
    final shown = switch (screen) {
      DeviceOrientation.landscapeLeft => 1,
      DeviceOrientation.portraitDown => 2,
      DeviceOrientation.landscapeRight => 3,
      DeviceOrientation.portraitUp || null => 0,
    };
    final left = (held - shown + 4) % 4;
    return left == 3 ? -1 : left;
  }
}

final phoneTurnProvider = StreamProvider<PhoneTurns>((ref) {
  return const EventChannel('shuttr/turn')
      .receiveBroadcastStream()
      .map((event) {
        final [held as int, screen as int, auto as bool] =
            event as List<Object?>;
        return PhoneTurns(
          held: held == 3 ? -1 : held,
          screen: DeviceOrientation.values[screen],
          autoRotate: auto,
        );
      })
      // No sensor, or not Android: the screen is all there is to go by.
      .handleError((Object _) {});
});

/// Degrees clockwise a just-taken photo needs so it is upright, given the
/// phone's unfollowed [turn]. The camera only knows how the screen is turned.
/// The front camera looks the other way, so it needs the opposite turn.
int photoTurnDegrees(int turn, {required bool front}) =>
    ((front ? turn : -turn) * 90) % 360;
