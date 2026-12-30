import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Pages turn with the phone (never upside down), and respect the phone's own
/// auto-rotate switch.
Future<void> freeScreen() => SystemChrome.setPreferredOrientations(const [
  DeviceOrientation.portraitUp,
  DeviceOrientation.landscapeLeft,
  DeviceOrientation.landscapeRight,
]);

/// The camera's screen stays put and turns what is on it instead, so the
/// picture never blinks, jumps or restarts when the phone is turned. Only
/// where the phone tells us how it is held (TurnPlugin.kt).
Future<void> holdScreen() async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
  ]);
}

/// Pages opened from a camera held sideways start sideways, before the screen
/// itself has turned: this many quarter turns clockwise. 0 otherwise.
final ValueNotifier<int> pagesTurn = ValueNotifier(0);
