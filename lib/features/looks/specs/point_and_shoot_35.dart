import 'package:shuttr/features/looks/look_spec.dart';

/// Point & Shoot 35: a good 35mm compact, colour negative, proper lab scan.
///
/// Warm flattering skin, olive greens, highlights that roll off instead of
/// clipping, a red-orange glow around lights, fine round grain.
const pointAndShoot35Look = LookSpec(
  id: 'point_and_shoot_35',
  version: 8,
  displayName: 'Point & Shoot 35',
  isFree: false,
  aspectWidth: 3,
  aspectHeight: 2,
  outputLongEdge: 3000,
  jpegQuality: 93,
  lutAsset: 'assets/luts/point_and_shoot_35.png',
  flashStrength: 0.65,
  flashRadius: 0.65,
  flashWarmth: -0.05,
  flashAmbientDrop: 0.9,
  exposure: 0.3,
  highlightClip: 0.76,
  hdrUndo: 0.38,
  awbBias: 0.2,
  bloomStrength: 0.16,
  halationStrength: 0.55,
  glow: 0.006,
  vignette: 0.16,
  chromaticAberration: 0.8,
  softness: 0.35,
  edgeSoftness: 0.2,
  medium: Medium.film,
  grainAmount: 4.4,
  grainSize: 1.15,
  chromaNoise: 0.8,
  nightNoise: 1.4,
  sharpenAmount: 0.25,
  dustAmount: 0.04,
  redEyeChance: 0.15,
);
