import 'package:shuttr/features/looks/date_stamp.dart';

/// What the camera's light was doing when a shot was taken.
enum ShotLight {
  off,

  /// The phone decided; the photo itself says whether it fired.
  auto,
  on,

  /// The screen lit up for a selfie: always real light.
  screen,
}

/// A photo that has been taken but not yet developed. Its original and this
/// record are on disk from the moment of the press, so closing the app, or
/// the phone dying, never loses it (`ShotSaver`).
class Shot {
  const new({
    required this.id,
    required this.path,
    required this.lookId,
    required this.capturedAt,
    required this.seed,
    this.dateStamp,
    this.light = ShotLight.off,
    this.mirror = false,
    this.accidents = false,
    this.turnDegrees = 0,
    this.developed = true,
    this.tries = 0,
  });

  factory fromJson(Map<String, dynamic> j, {required String path}) => Shot(
    id: j['id'] as String,
    path: path,
    lookId: j['lookId'] as String,
    capturedAt: DateTime.parse(j['capturedAt'] as String),
    seed: (j['seed'] as num).toDouble(),
    dateStamp: j['dateStamp'] == null
        ? null
        : DateStampSettings.fromJson(j['dateStamp'] as Map<String, dynamic>),
    light: ShotLight.values.asNameMap()[j['light']] ?? ShotLight.off,
    mirror: j['mirror'] as bool? ?? false,
    accidents: j['accidents'] as bool? ?? false,
    turnDegrees: j['turnDegrees'] as int? ?? 0,
    developed: j['developed'] as bool? ?? true,
    tries: j['tries'] as int? ?? 0,
  );

  /// Kept by the finished photo, so it is the same photo all the way through.
  final String id;

  /// The original, as the phone took it.
  final String path;
  final String lookId;
  final DateTime capturedAt;
  final double seed;
  final DateStampSettings? dateStamp;
  final ShotLight light;
  final bool mirror;
  final bool accidents;

  /// Clockwise degrees the original still needs to be upright.
  final int turnDegrees;

  /// False for a frame on a roll that isn't finished (Roll mode).
  final bool developed;

  /// How often developing it has failed.
  final int tries;

  Shot copyWith({int? turnDegrees, int? tries}) => Shot(
    id: id,
    path: path,
    lookId: lookId,
    capturedAt: capturedAt,
    seed: seed,
    dateStamp: dateStamp,
    light: light,
    mirror: mirror,
    accidents: accidents,
    turnDegrees: turnDegrees ?? this.turnDegrees,
    developed: developed,
    tries: tries ?? this.tries,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'lookId': lookId,
    'capturedAt': capturedAt.toIso8601String(),
    'seed': seed,
    if (dateStamp != null) 'dateStamp': dateStamp!.toJson(),
    'light': light.name,
    'mirror': mirror,
    'accidents': accidents,
    'turnDegrees': turnDegrees,
    'developed': developed,
    'tries': tries,
  };
}
