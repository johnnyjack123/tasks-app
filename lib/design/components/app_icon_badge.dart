import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';

enum AppBadgeSize { small, medium }

/// Coloured circle with a white glyph, used as a list or smart-list icon.
///
/// Decorative: the adjacent label carries the meaning, so it is hidden from
/// assistive technology.
class AppIconBadge extends StatelessWidget {
  const AppIconBadge({
    super.key,
    required this.icon,
    required this.accent,
    this.size = AppBadgeSize.small,
    this.inverted = false,
    this.square = false,
  });

  final IconData icon;
  final AppAccent accent;
  final AppBadgeSize size;

  /// Swaps fill and glyph colours, for badges placed on an [AppAccent.fill]
  /// background such as a selected tile.
  final bool inverted;

  /// A rounded square instead of a circle, for the rows of a settings page,
  /// where circles are list icons.
  final bool square;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final metrics = tokens.metrics;
    final diameter = size == AppBadgeSize.small
        ? metrics.badgeSmall
        : metrics.badgeMedium;
    final glyph = size == AppBadgeSize.small
        ? metrics.glyphSmall
        : metrics.glyphMedium;

    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: tokens.motion.quick,
        curve: tokens.motion.standardCurve,
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: square ? BoxShape.rectangle : BoxShape.circle,
          borderRadius: square ? BorderRadius.circular(tokens.radii.sm) : null,
          color: inverted ? accent.onFill : accent.fill,
        ),
        child: Icon(
          icon,
          size: glyph,
          color: inverted ? accent.fill : accent.onFill,
        ),
      ),
    );
  }
}
