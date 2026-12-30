import 'package:shuttr/features/looks/date_stamp.dart';

/// Pre-launch switch: every camera is free and nothing is gated. `isFree`
/// on each spec is kept as the intended launch tier, so re-enabling the
/// paywall later is flipping this to false (D-040).
const kAllLooksFree = true;

/// What the live viewfinder looks like in "authentic" viewfinder mode.
/// `lcd`: a small low-res colour LCD (digicams, phones). `optical`: a
/// through-the-window finder with frame lines (film cameras). `clean`: the
/// plain graded preview, never pixelated or dimmed (Digi '03, D-046).
enum ViewfinderKind { lcd, optical, clean }

/// The kind of shutter/advance a camera has; drives its haptics (and its
/// sounds, if they come back: tool/sounds/gen_sounds.py).
enum SoundSet { digicam, disposable, instant, film, phone }

/// What the picture was caught on: decides the shape of the noise and how it
/// sits across the tones.
enum Medium { sensor, film }

/// A camera "look" as data, not code: one shared render pipeline (look.frag)
/// consumes any [LookSpec].
class LookSpec {
  const new({
    required this.id,
    required this.version,
    required this.displayName,
    required this.isFree,
    required this.aspectWidth,
    required this.aspectHeight,
    required this.outputLongEdge,
    required this.jpegQuality,
    this.lutAsset,
    this.frameAsset,
    this.dateStampDefaultOn = false,
    this.dateStampStyle = DateStampStyle.dateBack,
    this.flashStrength = 0,
    this.flashRadius = 0.6,
    this.flashWarmth = 0,
    this.flashAmbientDrop = 0,
    this.exposure = 0,
    this.previewExposure = 0,
    this.contrast = 1,
    this.blackLift = 0,
    this.highlightClip = 1,
    this.hdrUndo = 0,
    this.lutStrength = 1,
    this.saturation = 1,
    this.awbBias = 0,
    this.bloomThreshold = 0.8,
    this.bloomStrength = 0,
    this.halationStrength = 0,
    this.fringe = 0,
    this.glow = 0,
    this.vignette = 0,
    this.chromaticAberration = 0,
    this.softness = 0,
    this.edgeSoftness = 0,
    this.medium = Medium.sensor,
    this.grainAmount = 0,
    this.grainSize = 1,
    this.chromaNoise = 0,
    this.nightNoise = 1,
    this.sharpenAmount = 0,
    this.developDenoise = 0.9,
    this.lightLeakStrength = 0,
    this.lightLeakChance = 0.35,
    this.dustAmount = 0,
    this.redEyeChance = 0,
    this.developSeconds = 0,
    this.viewfinder = ViewfinderKind.optical,
    this.soundSet = SoundSet.film,
  });

  factory fromJson(Map<String, dynamic> json) {
    double n(String key, double fallback) =>
        (json[key] as num?)?.toDouble() ?? fallback;
    return LookSpec(
      id: json['id'] as String,
      version: json['version'] as int,
      displayName: json['displayName'] as String,
      isFree: json['isFree'] as bool,
      aspectWidth: (json['aspectWidth'] as num).toDouble(),
      aspectHeight: (json['aspectHeight'] as num).toDouble(),
      outputLongEdge: json['outputLongEdge'] as int,
      jpegQuality: json['jpegQuality'] as int,
      lutAsset: json['lutAsset'] as String?,
      frameAsset: json['frameAsset'] as String?,
      dateStampDefaultOn: json['dateStampDefaultOn'] as bool? ?? false,
      dateStampStyle:
          DateStampStyle.values.asNameMap()[json['dateStampStyle']] ??
          DateStampStyle.dateBack,
      flashStrength: n('flashStrength', 0),
      flashRadius: n('flashRadius', 0.6),
      flashWarmth: n('flashWarmth', 0),
      flashAmbientDrop: n('flashAmbientDrop', 0),
      exposure: n('exposure', 0),
      previewExposure: n('previewExposure', 0),
      contrast: n('contrast', 1),
      blackLift: n('blackLift', 0),
      highlightClip: n('highlightClip', 1),
      hdrUndo: n('hdrUndo', 0),
      lutStrength: n('lutStrength', 1),
      saturation: n('saturation', 1),
      awbBias: n('awbBias', 0),
      bloomThreshold: n('bloomThreshold', 0.8),
      bloomStrength: n('bloomStrength', 0),
      halationStrength: n('halationStrength', 0),
      fringe: n('fringe', 0),
      glow: n('glow', 0),
      vignette: n('vignette', 0),
      chromaticAberration: n('chromaticAberration', 0),
      softness: n('softness', 0),
      edgeSoftness: n('edgeSoftness', 0),
      medium: Medium.values.asNameMap()[json['medium']] ?? Medium.sensor,
      grainAmount: n('grainAmount', 0),
      grainSize: n('grainSize', 1),
      chromaNoise: n('chromaNoise', 0),
      nightNoise: n('nightNoise', 1),
      sharpenAmount: n('sharpenAmount', 0),
      developDenoise: n('developDenoise', 0.9),
      lightLeakStrength: n('lightLeakStrength', 0),
      lightLeakChance: n('lightLeakChance', 0.35),
      dustAmount: n('dustAmount', 0),
      redEyeChance: n('redEyeChance', 0),
      developSeconds: json['developSeconds'] as int? ?? 0,
      viewfinder:
          ViewfinderKind.values.asNameMap()[json['viewfinder']] ??
          ViewfinderKind.optical,
      soundSet: SoundSet.values.asNameMap()[json['soundSet']] ?? SoundSet.film,
    );
  }

  // Identity
  final String id;
  final int version;
  final String displayName;
  final bool isFree;

  // Geometry / output
  final double aspectWidth;
  final double aspectHeight;
  final int outputLongEdge;
  final int jpegQuality;
  final String? lutAsset;
  final String? frameAsset;
  final bool dateStampDefaultOn;
  final DateStampStyle dateStampStyle;

  // Flash
  /// Stops of light added to what the flash reaches.
  final double flashStrength;

  /// How far the flash carries, as a fraction of the shorter edge.
  final double flashRadius;

  /// -1 (cool xenon) to +1 (warm). Tints only what the flash lights.
  final double flashWarmth;

  /// Stops the room behind falls by when the flash fires.
  final double flashAmbientDrop;

  // Tone
  /// Stops.
  final double exposure;

  /// Extra stops added to the live viewfinder only, so a camera's screen can
  /// read brighter than the picture it will save.
  final double previewExposure;

  /// 1 = none. Photo looks carry their contrast in the LUT; the video
  /// previews use this.
  final double contrast;

  /// Raises the shadow floor.
  final double blackLift;

  /// Where highlights start to roll off. 1 = a sensor that simply fills up;
  /// lower = the soft shoulder of film.
  final double highlightClip;

  /// 0-1. Takes back the phone's region-by-region tone mapping, so skies blow
  /// out and shadows sink the way a single exposure would.
  final double hdrUndo;

  // Colour
  final double lutStrength;

  /// 1 = none.
  final double saturation;

  /// 0-1. Keeps some of the scene's colour cast: a cheap camera's auto white
  /// balance never fully corrected tungsten or shade.
  final double awbBias;

  // Light that spills
  /// Only what is brighter than this spills.
  final double bloomThreshold;
  final double bloomStrength;

  /// Red-orange glow around lights, from light bouncing off film's backing.
  final double halationStrength;

  /// Violet line on dark edges against a blown sky: small sensor, cheap glass.
  final double fringe;

  /// Veiling glare over the whole frame.
  final double glow;

  // Lens
  /// 0-1, how far the corners fall off.
  final double vignette;

  /// Red/blue shift at the corner, in px at 2272 wide.
  final double chromaticAberration;

  /// 0-1 in the middle of the frame.
  final double softness;

  /// 0-1, added towards the corners.
  final double edgeSoftness;

  // Sensor or film
  final Medium medium;

  /// Standard deviation of the brightness noise, in 8-bit levels.
  final double grainAmount;

  /// 1 = as fine as one pixel at 2272 wide.
  final double grainSize;

  /// Standard deviation of the colour noise, in 8-bit levels.
  final double chromaNoise;

  /// How much both kinds of noise grow in a dark scene (auto ISO). 1 = not.
  final double nightNoise;

  /// The camera's own sharpening: thin halos on real edges.
  final double sharpenAmount;

  /// 0-1. How much of the phone's own colour noise is cleared first.
  final double developDenoise;

  // Overlays
  final double lightLeakStrength;

  /// Probability (0-1) that a shot gets a leak at all; which one comes from
  /// the stored seed, so a re-develop is stable.
  final double lightLeakChance;

  /// Dust specks on the scan, 0-1.
  final double dustAmount;

  // Camera character (beyond the image pipeline)
  /// Chance (0-1) that a flash shot with a face gets red-eye, when Happy
  /// Accidents is on.
  final double redEyeChance;

  /// Instant prints fade up from blank over this many seconds.
  final int developSeconds;
  final ViewfinderKind viewfinder;
  final SoundSet soundSet;

  /// The stamp this camera puts on by itself, or null if it doesn't. A
  /// digicam writes the full year; a date back only has room for two digits.
  DateStampSettings? get defaultDateStamp => dateStampDefaultOn
      ? DateStampSettings(
          enabled: true,
          format: dateStampStyle == DateStampStyle.digital
              ? DateStampFormat.fullYear
              : DateStampFormat.yyMmDd,
        )
      : null;

  double get aspectRatio => aspectWidth / aspectHeight;

  /// Whether keeping a shot from this look needs the unlock right now.
  /// Use this for gating/UI, not [isFree] (which is the launch tier).
  bool get isLocked => !kAllLooksFree && !isFree;

  Map<String, dynamic> toJson() => {
    'id': id,
    'version': version,
    'displayName': displayName,
    'isFree': isFree,
    'aspectWidth': aspectWidth,
    'aspectHeight': aspectHeight,
    'outputLongEdge': outputLongEdge,
    'jpegQuality': jpegQuality,
    if (lutAsset != null) 'lutAsset': lutAsset,
    if (frameAsset != null) 'frameAsset': frameAsset,
    'dateStampDefaultOn': dateStampDefaultOn,
    'dateStampStyle': dateStampStyle.name,
    'flashStrength': flashStrength,
    'flashRadius': flashRadius,
    'flashWarmth': flashWarmth,
    'flashAmbientDrop': flashAmbientDrop,
    'exposure': exposure,
    'previewExposure': previewExposure,
    'contrast': contrast,
    'blackLift': blackLift,
    'highlightClip': highlightClip,
    'hdrUndo': hdrUndo,
    'lutStrength': lutStrength,
    'saturation': saturation,
    'awbBias': awbBias,
    'bloomThreshold': bloomThreshold,
    'bloomStrength': bloomStrength,
    'halationStrength': halationStrength,
    'fringe': fringe,
    'glow': glow,
    'vignette': vignette,
    'chromaticAberration': chromaticAberration,
    'softness': softness,
    'edgeSoftness': edgeSoftness,
    'medium': medium.name,
    'grainAmount': grainAmount,
    'grainSize': grainSize,
    'chromaNoise': chromaNoise,
    'nightNoise': nightNoise,
    'sharpenAmount': sharpenAmount,
    'developDenoise': developDenoise,
    'lightLeakStrength': lightLeakStrength,
    'lightLeakChance': lightLeakChance,
    'dustAmount': dustAmount,
    'redEyeChance': redEyeChance,
    'developSeconds': developSeconds,
    'viewfinder': viewfinder.name,
    'soundSet': soundSet.name,
  };

  LookSpec copyWith({
    int? outputLongEdge,
    double? flashStrength,
    double? flashRadius,
    double? flashWarmth,
    double? flashAmbientDrop,
    double? exposure,
    double? previewExposure,
    double? contrast,
    double? blackLift,
    double? highlightClip,
    double? hdrUndo,
    double? lutStrength,
    double? saturation,
    double? awbBias,
    double? bloomThreshold,
    double? bloomStrength,
    double? halationStrength,
    double? fringe,
    double? glow,
    double? vignette,
    double? chromaticAberration,
    double? softness,
    double? edgeSoftness,
    Medium? medium,
    double? grainAmount,
    double? grainSize,
    double? chromaNoise,
    double? nightNoise,
    double? sharpenAmount,
    double? developDenoise,
    double? lightLeakStrength,
    double? lightLeakChance,
    double? dustAmount,
    double? redEyeChance,
  }) {
    return LookSpec(
      id: id,
      version: version,
      displayName: displayName,
      isFree: isFree,
      aspectWidth: aspectWidth,
      aspectHeight: aspectHeight,
      outputLongEdge: outputLongEdge ?? this.outputLongEdge,
      jpegQuality: jpegQuality,
      lutAsset: lutAsset,
      frameAsset: frameAsset,
      dateStampDefaultOn: dateStampDefaultOn,
      dateStampStyle: dateStampStyle,
      flashStrength: flashStrength ?? this.flashStrength,
      flashRadius: flashRadius ?? this.flashRadius,
      flashWarmth: flashWarmth ?? this.flashWarmth,
      flashAmbientDrop: flashAmbientDrop ?? this.flashAmbientDrop,
      exposure: exposure ?? this.exposure,
      previewExposure: previewExposure ?? this.previewExposure,
      contrast: contrast ?? this.contrast,
      blackLift: blackLift ?? this.blackLift,
      highlightClip: highlightClip ?? this.highlightClip,
      hdrUndo: hdrUndo ?? this.hdrUndo,
      lutStrength: lutStrength ?? this.lutStrength,
      saturation: saturation ?? this.saturation,
      awbBias: awbBias ?? this.awbBias,
      bloomThreshold: bloomThreshold ?? this.bloomThreshold,
      bloomStrength: bloomStrength ?? this.bloomStrength,
      halationStrength: halationStrength ?? this.halationStrength,
      fringe: fringe ?? this.fringe,
      glow: glow ?? this.glow,
      vignette: vignette ?? this.vignette,
      chromaticAberration: chromaticAberration ?? this.chromaticAberration,
      softness: softness ?? this.softness,
      edgeSoftness: edgeSoftness ?? this.edgeSoftness,
      medium: medium ?? this.medium,
      grainAmount: grainAmount ?? this.grainAmount,
      grainSize: grainSize ?? this.grainSize,
      chromaNoise: chromaNoise ?? this.chromaNoise,
      nightNoise: nightNoise ?? this.nightNoise,
      sharpenAmount: sharpenAmount ?? this.sharpenAmount,
      developDenoise: developDenoise ?? this.developDenoise,
      lightLeakStrength: lightLeakStrength ?? this.lightLeakStrength,
      lightLeakChance: lightLeakChance ?? this.lightLeakChance,
      dustAmount: dustAmount ?? this.dustAmount,
      redEyeChance: redEyeChance ?? this.redEyeChance,
      developSeconds: developSeconds,
      viewfinder: viewfinder,
      soundSet: soundSet,
    );
  }
}
