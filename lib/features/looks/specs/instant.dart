import 'package:shuttr/features/looks/look_spec.dart';

/// Instant: an instant film print in its white frame.
///
/// Low contrast, creamy whites, soft teal blacks, powdery blues, plastic optics
/// and very fine grain, inside a frame with the thick bottom border.
const instantLook = LookSpec(
  id: 'instant',
  version: 12,
  displayName: 'Instant',
  isFree: false,
  aspectWidth: 4,
  aspectHeight: 3,
  outputLongEdge: 2400,
  jpegQuality: 93,
  lutAsset: 'assets/luts/instant.png',
  frameAsset: 'assets/frames/instant.png',
  flashStrength: 0.7,
  flashRadius: 0.62,
  flashWarmth: 0.05,
  flashAmbientDrop: 1.2,
  exposure: 0.32,
  highlightClip: 0.72,
  hdrUndo: 0.35,
  awbBias: 0.3,
  bloomThreshold: 0.72,
  bloomStrength: 0.2,
  glow: 0.02,
  vignette: 0.24,
  chromaticAberration: 1.2,
  softness: 0.75,
  edgeSoftness: 0.25,
  medium: Medium.film,
  grainAmount: 2.6,
  grainSize: 1.1,
  chromaNoise: 0.6,
  nightNoise: 1.3,
  dustAmount: 0.08,
  developSeconds: 12,
  soundSet: SoundSet.instant,
);
