import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Tokens of the Liquid Glass material ([AppMaterial.glass]).
@immutable
class AppGlass {
  const AppGlass({
    required this.blurSigma,
    required this.saturation,
    required this.tint,
    required this.sheen,
    required this.highlight,
    required this.edge,
    required this.refraction,
    required this.refractionBand,
    required this.dispersion,
    required this.lensBand,
    required this.lensRefraction,
  });

  /// Gaussian blur of the backdrop. Kept moderate: a heavier blur would wash
  /// out the edge refraction that makes the material read as glass.
  final double blurSigma;

  /// Saturation boost of the backdrop (1 = unchanged); glass looks livelier
  /// than a plain blur.
  final double saturation;

  /// Fill over the blurred backdrop that keeps text legible.
  final Color tint;

  /// Soft light falling in from the top edge.
  final Color sheen;

  /// Specular rim along the light-facing (top-left) edge.
  final Color highlight;

  /// Faint outline on the shaded edge, separating glass from a similar
  /// backdrop.
  final Color edge;

  /// How far (logical pixels) the backdrop is displaced at the very edge, as
  /// if bent by the rounded rim of a lens.
  final double refraction;

  /// Width of the rim over which the refraction fades out towards the
  /// centre.
  final double refractionBand;

  /// How much more blue bends than red at the rim, as a fraction of
  /// [lensRefraction]: the faint colour fringe of real glass.
  final double dispersion;

  /// [refractionBand] and [refraction] for the shader rim (Impeller). It
  /// bends every pixel smoothly, so it can take a wider, stronger rim than
  /// the stepped imitation elsewhere, which would show its rings.
  final double lensBand;
  final double lensRefraction;

  static AppGlass of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  static const light = AppGlass(
    blurSigma: 8,
    saturation: 1.8,
    tint: Color(0x80FAFAFC),
    sheen: Color(0x40FFFFFF),
    highlight: Color(0xF2FFFFFF),
    edge: Color(0x24000000),
    refraction: 10,
    refractionBand: 12,
    dispersion: 0.12,
    lensBand: 20,
    lensRefraction: 18,
  );

  static const dark = AppGlass(
    blurSigma: 8,
    saturation: 1.5,
    tint: Color(0x8C222225),
    sheen: Color(0x06FFFFFF),
    highlight: Color(0x66FFFFFF),
    edge: Color(0x33FFFFFF),
    refraction: 10,
    refractionBand: 12,
    dispersion: 0.12,
    lensBand: 20,
    lensRefraction: 18,
  );
}
