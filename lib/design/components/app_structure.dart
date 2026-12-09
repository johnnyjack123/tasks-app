import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_icons.dart';
import 'app_buttons.dart' show AppDisclosure;
import 'app_pressable.dart';

/// Small label above a group of sidebar items.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      header: true,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spacing.sm,
          tokens.spacing.lg,
          tokens.spacing.sm,
          tokens.spacing.xs,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokens.typography.captionEmphasis.copyWith(
            color: tokens.colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Header of a group that can be folded away, such as the completed tasks
/// at the end of a list: chevron, label and the number of items. The whole
/// row toggles the group.
class AppCollapsibleHeader extends StatelessWidget {
  const AppCollapsibleHeader({
    super.key,
    required this.label,
    required this.count,
    required this.expanded,
    required this.onToggle,
    required this.semanticLabel,
  });

  final String label;
  final int count;
  final bool expanded;
  final VoidCallback onToggle;

  /// Spoken instead of label and count, e.g. "3 completed tasks".
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final motion = tokens.motion;
    final radius = BorderRadius.circular(tokens.radii.md);
    final style = tokens.typography.headline.copyWith(
      color: colors.textSecondary,
    );

    return AppPressable(
      onPressed: onToggle,
      expanded: expanded,
      semanticLabel: semanticLabel,
      enlargeHitTarget: false,
      focusRingRadius: radius,
      builder: (context, state) => AnimatedContainer(
        duration: motion.quick,
        curve: motion.standardCurve,
        decoration: BoxDecoration(
          color: state.pressed
              ? colors.fillPressed
              : state.hovered
              ? colors.fillHover
              : null,
          borderRadius: radius,
        ),
        padding: EdgeInsetsDirectional.only(
          top: spacing.sm,
          bottom: spacing.sm,
          end: spacing.sm,
        ),
        child: Row(
          children: [
            SizedBox(
              // Same column as the rows' disclosure chevrons.
              width: AppDisclosure.widthOf(tokens),
              child: AnimatedRotation(
                turns: expanded ? 0.25 : 0,
                duration: motion.quick,
                curve: motion.standardCurve,
                child: Icon(
                  AppIcons.chevronRight,
                  size: tokens.metrics.disclosureSize,
                  color: state.hovered
                      ? colors.textPrimary
                      : colors.textSecondary,
                ),
              ),
            ),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            SizedBox(width: spacing.sm),
            Text(
              '$count',
              style: style.copyWith(
                fontFeatures: tokens.typography.metric.fontFeatures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal hairline between rows.
class AppDivider extends StatelessWidget {
  const AppDivider({super.key, this.indent = 0});

  /// Leading inset, so the line can start where the row text starts.
  final double indent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsetsDirectional.only(start: indent),
      child: SizedBox(
        height: tokens.metrics.hairline,
        width: double.infinity,
        child: ColoredBox(color: tokens.colors.separator),
      ),
    );
  }
}

/// Vertical hairline, e.g. between sidebar and content.
class AppVerticalDivider extends StatelessWidget {
  const AppVerticalDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      width: tokens.metrics.hairline,
      height: double.infinity,
      child: ColoredBox(color: tokens.colors.separator),
    );
  }
}

/// Centered icon, title and message for views without content.
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
  });

  final IconData icon;
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final message = this.message;

    return Padding(
      padding: EdgeInsets.all(spacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Icon(
              icon,
              size: tokens.metrics.emptyStateIconSize,
              color: colors.textPlaceholder,
            ),
          ),
          SizedBox(height: spacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: tokens.typography.headline.copyWith(
              color: colors.textSecondary,
            ),
          ),
          if (message != null) ...[
            SizedBox(height: spacing.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: tokens.typography.callout.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
