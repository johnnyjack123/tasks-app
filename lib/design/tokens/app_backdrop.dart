import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Tokens of the Mica-style window backdrop ([AppWindowBackdrop.system]).
///
/// The values are those of Windows 11's Mica material, so the app sits next
/// to native windows without standing out.
@immutable
class AppBackdrop {
  const AppBackdrop({required this.tint, required this.tintOpacity});

  /// The wallpaper takes its lightness from this colour and is then veiled
  /// by it at [tintOpacity]; it is also the plain fill shown while the
  /// window is inactive or the wallpaper is unavailable.
  final Color tint;

  final double tintOpacity;

  /// Blur of the wallpaper as a fraction of its width; resolution
  /// independent, so a downscaled wallpaper can be blurred once up front.
  static const double blurFraction = 0.04;

  static const light = AppBackdrop(tint: Color(0xFFF3F3F3), tintOpacity: 0.5);
  static const dark = AppBackdrop(tint: Color(0xFF202020), tintOpacity: 0.8);

  static AppBackdrop of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}
