import 'package:shuttr/features/looks/look_spec.dart';

/// Disposable: single-use film camera with a built-in flash.
///
/// Fast colour negative through a one-piece plastic lens and a cheap scan: warm
/// and punchy, green in the shadows, blacks that never quite close, soft
/// corners, round grain, now and then a light leak.
const disposableLook = LookSpec(
  id: 'disposable',
  version: 8,
  displayName: 'Disposable',
  isFree: true,
  aspectWidth: 3,
  aspectHeight: 2,
  outputLongEdge: 2700,
  jpegQuality: 92,
  lutAsset: 'assets/luts/disposable.png',
  flashStrength: 0.8,
  flashWarmth: 0.12,
  flashAmbientDrop: 1.3,
  exposure: 0.1,
  highlightClip: 0.82,
  hdrUndo: 0.24,
  awbBias: 0.35,
  bloomThreshold: 0.78,
  bloomStrength: 0.14,
  halationStrength: 0.22,
  glow: 0.012,
  vignette: 0.34,
  chromaticAberration: 2.6,
  softness: 0.55,
  edgeSoftness: 0.45,
  medium: Medium.film,
  grainAmount: 6.2,
  grainSize: 1.35,
  chromaNoise: 1.1,
  nightNoise: 1.5,
  lightLeakStrength: 0.4,
  lightLeakChance: 0.25,
  dustAmount: 0.3,
  redEyeChance: 0.2,
  soundSet: SoundSet.disposable,
);
