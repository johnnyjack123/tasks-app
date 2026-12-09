import 'package:flutter/painting.dart';
import 'package:flutter/foundation.dart';

import 'app_colors.dart';

/// How surfaces separate from what is behind them.
enum AppSeparation {
  /// Soft shadows in light mode, hairlines in dark mode (shadows are
  /// invisible on dark backgrounds).
  shadow,

  /// Hairline outlines only, in both modes.
  hairline,
}

/// The visual treatment of one elevation level.
@immutable
class AppSurfaceStyle {
  const AppSurfaceStyle({this.shadows = const [], this.border});

  final List<BoxShadow> shadows;
  final Color? border;

  /// A decoration that applies this level to a surface of [color].
  BoxDecoration decoration({
    required Color color,
    required BorderRadius radius,
    required double hairline,
  }) {
    final border = this.border;
    return BoxDecoration(
      color: color,
      borderRadius: radius,
      boxShadow: shadows,
      border: border == null
          ? null
          : Border.all(color: border, width: hairline),
    );
  }
}

/// Elevation levels of a theme.
@immutable
class AppElevation {
  const AppElevation({required this.raised, required this.overlay});

  /// Cards and tiles.
  final AppSurfaceStyle raised;

  /// Popovers and menus.
  final AppSurfaceStyle overlay;

  factory AppElevation.resolve(AppSeparation separation, AppColors colors) {
    final isDark = colors.brightness == Brightness.dark;
    if (separation == AppSeparation.hairline) {
      return AppElevation(
        raised: AppSurfaceStyle(border: colors.separator),
        overlay: AppSurfaceStyle(border: colors.borderStrong),
      );
    }
    if (isDark) {
      return AppElevation(
        raised: AppSurfaceStyle(border: colors.fillSelected),
        overlay: AppSurfaceStyle(
          border: colors.fillPressed,
          shadows: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: 0.5),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
      );
    }
    return AppElevation(
      raised: AppSurfaceStyle(
        shadows: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.06),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      overlay: AppSurfaceStyle(
        border: colors.fillHover,
        shadows: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.06),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
    );
  }
}
