import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_pressable.dart';

/// One navigation row in the sidebar: leading icon, label, optional count.
class AppSidebarItem extends StatelessWidget {
  const AppSidebarItem({
    super.key,
    required this.leading,
    required this.label,
    required this.onPressed,
    this.trailing,
    this.selected = false,
    this.dropHighlighted = false,
  });

  final Widget leading;
  final String label;

  /// Short text at the end of the row, typically an open-task count.
  final String? trailing;
  final VoidCallback? onPressed;
  final bool selected;

  /// A dragged item hovers over this row and would land in it.
  final bool dropHighlighted;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final radius = BorderRadius.circular(tokens.radii.md);

    return AppPressable(
      onPressed: onPressed,
      selected: selected,
      focusRingRadius: radius,
      enlargeHitTarget: false,
      builder: (context, state) {
        final background = dropHighlighted
            ? colors.accent.tint
            : state.pressed
            ? colors.fillPressed
            : selected
            ? colors.fillSelected
            : state.hovered
            ? colors.fillHover
            : null;
        return Opacity(
          opacity: state.enabled ? 1 : colors.disabledOpacity,
          child: AnimatedContainer(
            duration: tokens.motion.quick,
            curve: tokens.motion.standardCurve,
            constraints: BoxConstraints(
              minHeight: tokens.isTouchPlatform
                  ? tokens.metrics.minTouchTarget
                  : tokens.metrics.sidebarItemHeight,
            ),
            padding: EdgeInsets.symmetric(horizontal: spacing.sm),
            decoration: BoxDecoration(color: background, borderRadius: radius),
            // In the foreground so the border takes no layout space.
            foregroundDecoration: dropHighlighted
                ? BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: colors.accent.control,
                      width: tokens.metrics.dropIndicatorThickness,
                    ),
                  )
                : null,
            child: Row(
              children: [
                leading,
                SizedBox(width: spacing.sm),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        (selected
                                ? tokens.typography.bodyEmphasis
                                : tokens.typography.body)
                            .copyWith(color: colors.textPrimary),
                  ),
                ),
                if (trailing case final trailing?) ...[
                  SizedBox(width: spacing.sm),
                  Text(
                    trailing,
                    style: tokens.typography.body.copyWith(
                      color: colors.textSecondary,
                      fontFeatures: tokens.typography.metric.fontFeatures,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
