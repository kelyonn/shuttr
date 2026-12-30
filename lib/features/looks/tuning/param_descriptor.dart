import 'package:shuttr/features/looks/look_spec.dart';

/// One tunable slider on the tuning screen: reads a [LookSpec] field and
/// writes it back via [LookSpec.copyWith]. Adding a new tunable param is
/// one entry in [tuningParams].
class ParamDescriptor {
  const new({
    required this.label,
    required this.get,
    required this.apply,
    required this.min,
    required this.max,
  });

  final String label;
  final double Function(LookSpec spec) get;
  final LookSpec Function(LookSpec spec, double value) apply;
  final double min;
  final double max;
}

final tuningParams = <ParamDescriptor>[
  ParamDescriptor(
    label: 'Flash strength',
    get: (s) => s.flashStrength,
    apply: (s, v) => s.copyWith(flashStrength: v),
    min: 0,
    max: 2,
  ),
  ParamDescriptor(
    label: 'Flash radius',
    get: (s) => s.flashRadius,
    apply: (s, v) => s.copyWith(flashRadius: v),
    min: 0.1,
    max: 1.5,
  ),
  ParamDescriptor(
    label: 'Flash warmth',
    get: (s) => s.flashWarmth,
    apply: (s, v) => s.copyWith(flashWarmth: v),
    min: -1,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Flash ambient drop',
    get: (s) => s.flashAmbientDrop,
    apply: (s, v) => s.copyWith(flashAmbientDrop: v),
    min: 0,
    max: 3,
  ),
  ParamDescriptor(
    label: 'Exposure',
    get: (s) => s.exposure,
    apply: (s, v) => s.copyWith(exposure: v),
    min: -2,
    max: 2,
  ),
  ParamDescriptor(
    label: 'Preview exposure',
    get: (s) => s.previewExposure,
    apply: (s, v) => s.copyWith(previewExposure: v),
    min: -1,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Contrast',
    get: (s) => s.contrast,
    apply: (s, v) => s.copyWith(contrast: v),
    min: 0.5,
    max: 1.5,
  ),
  ParamDescriptor(
    label: 'Black lift',
    get: (s) => s.blackLift,
    apply: (s, v) => s.copyWith(blackLift: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Highlight clip',
    get: (s) => s.highlightClip,
    apply: (s, v) => s.copyWith(highlightClip: v),
    min: 0.4,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Hdr undo',
    get: (s) => s.hdrUndo,
    apply: (s, v) => s.copyWith(hdrUndo: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Lut strength',
    get: (s) => s.lutStrength,
    apply: (s, v) => s.copyWith(lutStrength: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Saturation',
    get: (s) => s.saturation,
    apply: (s, v) => s.copyWith(saturation: v),
    min: 0,
    max: 2,
  ),
  ParamDescriptor(
    label: 'Awb bias',
    get: (s) => s.awbBias,
    apply: (s, v) => s.copyWith(awbBias: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Bloom threshold',
    get: (s) => s.bloomThreshold,
    apply: (s, v) => s.copyWith(bloomThreshold: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Bloom strength',
    get: (s) => s.bloomStrength,
    apply: (s, v) => s.copyWith(bloomStrength: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Halation strength',
    get: (s) => s.halationStrength,
    apply: (s, v) => s.copyWith(halationStrength: v),
    min: 0,
    max: 1.5,
  ),
  ParamDescriptor(
    label: 'Fringe',
    get: (s) => s.fringe,
    apply: (s, v) => s.copyWith(fringe: v),
    min: 0,
    max: 2,
  ),
  ParamDescriptor(
    label: 'Glow',
    get: (s) => s.glow,
    apply: (s, v) => s.copyWith(glow: v),
    min: 0,
    max: 0.2,
  ),
  ParamDescriptor(
    label: 'Vignette',
    get: (s) => s.vignette,
    apply: (s, v) => s.copyWith(vignette: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Chromatic aberration',
    get: (s) => s.chromaticAberration,
    apply: (s, v) => s.copyWith(chromaticAberration: v),
    min: 0,
    max: 8,
  ),
  ParamDescriptor(
    label: 'Softness',
    get: (s) => s.softness,
    apply: (s, v) => s.copyWith(softness: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Edge softness',
    get: (s) => s.edgeSoftness,
    apply: (s, v) => s.copyWith(edgeSoftness: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Grain amount',
    get: (s) => s.grainAmount,
    apply: (s, v) => s.copyWith(grainAmount: v),
    min: 0,
    max: 16,
  ),
  ParamDescriptor(
    label: 'Grain size',
    get: (s) => s.grainSize,
    apply: (s, v) => s.copyWith(grainSize: v),
    min: 0.5,
    max: 4,
  ),
  ParamDescriptor(
    label: 'Chroma noise',
    get: (s) => s.chromaNoise,
    apply: (s, v) => s.copyWith(chromaNoise: v),
    min: 0,
    max: 8,
  ),
  ParamDescriptor(
    label: 'Night noise',
    get: (s) => s.nightNoise,
    apply: (s, v) => s.copyWith(nightNoise: v),
    min: 1,
    max: 4,
  ),
  ParamDescriptor(
    label: 'Sharpen amount',
    get: (s) => s.sharpenAmount,
    apply: (s, v) => s.copyWith(sharpenAmount: v),
    min: 0,
    max: 2,
  ),
  ParamDescriptor(
    label: 'Develop denoise',
    get: (s) => s.developDenoise,
    apply: (s, v) => s.copyWith(developDenoise: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Light leak strength',
    get: (s) => s.lightLeakStrength,
    apply: (s, v) => s.copyWith(lightLeakStrength: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Light leak chance',
    get: (s) => s.lightLeakChance,
    apply: (s, v) => s.copyWith(lightLeakChance: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Dust amount',
    get: (s) => s.dustAmount,
    apply: (s, v) => s.copyWith(dustAmount: v),
    min: 0,
    max: 1,
  ),
  ParamDescriptor(
    label: 'Red eye chance',
    get: (s) => s.redEyeChance,
    apply: (s, v) => s.copyWith(redEyeChance: v),
    min: 0,
    max: 1,
  ),
];
