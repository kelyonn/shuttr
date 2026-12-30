import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Quarter turns counter-clockwise the phone is held that the screen has not
/// followed: 0 normally, 1 or -1 when auto-rotate is off and the phone is
/// sideways (TurnPlugin.kt).
final phoneTurnProvider = StreamProvider<int>((ref) {
  return const EventChannel('shuttr/turn')
      .receiveBroadcastStream()
      .map((event) => event as int)
      // No sensor, or not Android: the screen is all there is to go by.
      .handleError((Object _) {});
});

/// Degrees clockwise a just-taken photo needs so it is upright, given the
/// phone's unfollowed [turn]. The camera only knows how the screen is turned.
/// The front camera looks the other way, so it needs the opposite turn.
int photoTurnDegrees(int turn, {required bool front}) =>
    ((front ? turn : -turn) * 90) % 360;
