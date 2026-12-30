import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How the phone and the app's screen are turned, once they have settled
/// (TurnPlugin.kt).
class PhoneTurns {
  const new({this.unfollowed = 0, this.screen});

  /// Quarter turns counter-clockwise the phone is held that the screen has not
  /// followed: 0 normally, 1 or -1 when auto-rotate is off and the phone is
  /// sideways.
  final int unfollowed;

  /// Which way up the app is drawn; null if the phone doesn't say.
  final DeviceOrientation? screen;
}

final phoneTurnProvider = StreamProvider<PhoneTurns>((ref) {
  return const EventChannel('shuttr/turn')
      .receiveBroadcastStream()
      .map((event) {
        final [turn as int, screen as int] = event as List<Object?>;
        return PhoneTurns(
          unfollowed: turn,
          screen: DeviceOrientation.values[screen],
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
