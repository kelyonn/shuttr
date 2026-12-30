import 'package:shuttr/features/looks/look_spec.dart';

/// Cine 800T: cinema negative balanced for lamplight, used for stills.
///
/// Cool in daylight, close to neutral under bulbs, teal shadows, and the strong
/// red halo that lights get when the film's backing layer is gone.
const cine800Look = LookSpec(
  id: 'cine_800',
  version: 9,
  displayName: 'Cine 800T',
  isFree: false,
  aspectWidth: 3,
  aspectHeight: 2,
  outputLongEdge: 3000,
  jpegQuality: 93,
  lutAsset: 'assets/luts/cine_800.png',
  flashStrength: 0.6,
  flashWarmth: -0.1,
  flashAmbientDrop: 0.8,
  exposure: 0.14,
  highlightClip: 0.74,
  hdrUndo: 0.15,
  awbBias: 0.1,
  bloomThreshold: 0.7,
  bloomStrength: 0.12,
  halationStrength: 0.95,
  glow: 0.008,
  vignette: 0.2,
  chromaticAberration: 0.6,
  softness: 0.4,
  edgeSoftness: 0.15,
  medium: Medium.film,
  grainAmount: 5,
  grainSize: 1.3,
  chromaNoise: 1.2,
  nightNoise: 1.4,
  sharpenAmount: 0.15,
  dustAmount: 0.1,
);
