import 'package:flutter/services.dart';

/// The app turns with the phone (never upside down), and respects the phone's
/// own auto-rotate switch.
Future<void> freeScreen() => SystemChrome.setPreferredOrientations(const [
  DeviceOrientation.portraitUp,
  DeviceOrientation.landscapeLeft,
  DeviceOrientation.landscapeRight,
]);

/// Holds the screen at [now], for as long as a clip is recording.
Future<void> holdScreen(DeviceOrientation now) =>
    SystemChrome.setPreferredOrientations([now]);
