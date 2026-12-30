import 'package:shuttr/features/looks/date_stamp.dart';
import 'package:shuttr/features/looks/look_spec.dart';

/// Digi '03: a 4 MP CCD compact.
///
/// Set against files from about fifty real 1999-2008 compacts: a clean picture
/// with fine colour noise (not grit), thin sharpening halos, skies that run out
/// to white, a violet line on edges against them, and a cool flash that burns
/// the subject and loses the room.
const digi03Look = LookSpec(
  id: 'digi03',
  version: 10,
  displayName: "Digi '03",
  isFree: true,
  aspectWidth: 4,
  aspectHeight: 3,
  outputLongEdge: 2592,
  jpegQuality: 93,
  lutAsset: 'assets/luts/digi03.png',
  dateStampDefaultOn: true,
  dateStampStyle: DateStampStyle.digital,
  flashStrength: 0.75,
  flashRadius: 0.62,
  flashWarmth: -0.35,
  flashAmbientDrop: 1.1,
  exposure: 0.12,
  hdrUndo: 0.22,
  awbBias: 0.25,
  bloomStrength: 0.12,
  fringe: 0.7,
  glow: 0.006,
  vignette: 0.16,
  chromaticAberration: 1.4,
  softness: 0.45,
  edgeSoftness: 0.3,
  grainAmount: 1.9,
  chromaNoise: 2.2,
  nightNoise: 2.2,
  sharpenAmount: 0.75,
  redEyeChance: 0.25,
  viewfinder: ViewfinderKind.clean,
  soundSet: SoundSet.digicam,
);
