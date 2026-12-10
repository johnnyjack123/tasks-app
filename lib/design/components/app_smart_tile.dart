import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import 'app_icon_badge.dart';
import 'app_pressable.dart';

/// Card with icon, count and label, like the smart lists in Apple Reminders.
class AppSmartTile extends StatelessWidget {
  const AppSmartTile({
    super.key,
    required this.icon,
    required this.label,
    required this.count,
    required this.accent,
    required this.onPressed,
    this.selected = false,
    this.dropHighlighted = false,
  });

  final IconData icon;
  final String label;
  final int count;
  final AppAccent accent;
  final VoidCallback? onPressed;
  final bool selected;

  /// A dragged item hovers over this tile and would be dropped on it.
  final bool dropHighlighted;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final typography = tokens.typography;
    final spacing = tokens.spacing;
    final motion = tokens.motion;
    final radius = BorderRadius.circular(tokens.radii.lg);

    final foreground = selected ? accent.onFill : colors.textPrimary;
    final labelColor = selected ? accent.onFill : colors.textSecondary;

    return AppPressable(
      onPressed: onPressed,
      selected: selected,
      focusRingRadius: radius,
      enlargeHitTarget: false,
      builder: (context, state) {
        final overlay = state.pressed
            ? colors.fillPressed
            : state.hovered
            ? colors.fillHover
            : null;
        return Opacity(
          opacity: state.enabled ? 1 : colors.disabledOpacity,
          child: AnimatedScale(
            scale: state.pressed ? motion.pressScaleLarge : 1,
            duration: motion.quick,
            curve: motion.standardCurve,
            child: AnimatedContainer(
              duration: motion.quick,
              curve: motion.standardCurve,
              decoration: tokens.elevation.raised.decoration(
                color: selected ? accent.fill : colors.surfaceRaised,
                radius: radius,
                hairline: tokens.metrics.hairline,
              ),
              foregroundDecoration: dropHighlighted
                  ? BoxDecoration(
                      color: accent.tint,
                      borderRadius: radius,
                      border: Border.all(
                        color: accent.control,
                        width: tokens.metrics.dropIndicatorThickness,
                      ),
                    )
                  : overlay == null
                  ? null
                  : BoxDecoration(color: overlay, borderRadius: radius),
              padding: EdgeInsets.fromLTRB(
                spacing.md,
                spacing.md,
                spacing.md,
                spacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      AppIconBadge(
                        icon: icon,
                        accent: accent,
                        size: AppBadgeSize.medium,
                        inverted: selected,
                      ),
                      SizedBox(width: spacing.sm),
                      // Large counts in a narrow tile shrink instead of
                      // pushing the row past the tile's edge.
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: Text(
                            '$count',
                            style: typography.metric.copyWith(
                              color: foreground,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: spacing.sm),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: typography.bodyEmphasis.copyWith(color: labelColor),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
