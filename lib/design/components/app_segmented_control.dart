import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_pressable.dart';

/// Choice between a few mutually exclusive options, in the style of a
/// sliding segmented control.
///
/// Built from [AppPressable] rather than Cupertino's control, which offers
/// no visible focus and ignores Space and Enter.
class AppSegmentedControl<T extends Object> extends StatelessWidget {
  const AppSegmentedControl({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;

  /// Option values with their labels, in display order.
  final Map<T, String> options;

  /// Null disables the control.
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final inset = tokens.spacing.xxs;
    final radius = tokens.radii.sm;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.colors.fillField,
        borderRadius: BorderRadius.circular(radius + inset),
      ),
      child: Padding(
        padding: EdgeInsets.all(inset),
        // Equal segments that fill the width when there is a width to fill
        // (settings), shrink-wrapped otherwise (gallery, toolbars).
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bounded = constraints.hasBoundedWidth;
            return Row(
              mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
              children: [
                for (final MapEntry(key: option, value: label)
                    in options.entries)
                  if (bounded)
                    Expanded(child: _segment(option, label, radius))
                  else
                    _segment(option, label, radius),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _segment(T option, String label, double radius) {
    final onChanged = this.onChanged;
    return _Segment(
      label: label,
      selected: option == value,
      radius: BorderRadius.circular(radius),
      onPressed: onChanged == null ? null : () => onChanged(option),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.radius,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final BorderRadius radius;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final motion = tokens.motion;
    final spacing = tokens.spacing;

    return AppPressable(
      onPressed: onPressed,
      selected: selected,
      semanticLabel: label,
      focusRingRadius: radius,
      enlargeHitTarget: false,
      builder: (context, state) {
        // The selected segment is a raised "thumb", the others are flat
        // and only react to the pointer.
        final decoration = selected
            ? tokens.elevation.raised.decoration(
                color: colors.surfaceRaised,
                radius: radius,
                hairline: tokens.metrics.hairline,
              )
            : BoxDecoration(
                borderRadius: radius,
                color: state.pressed
                    ? colors.fillPressed
                    : state.hovered
                    ? colors.fillHover
                    : null,
              );
        return AnimatedContainer(
          duration: motion.quick,
          curve: motion.standardCurve,
          height: tokens.metrics.controlHeight - 2 * spacing.xxs,
          padding: EdgeInsets.symmetric(horizontal: spacing.sm),
          alignment: Alignment.center,
          decoration: decoration,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                (selected
                        ? tokens.typography.bodyEmphasis
                        : tokens.typography.body)
                    .copyWith(
                      color: state.enabled
                          ? colors.textPrimary
                          : colors.textSecondary,
                    ),
          ),
        );
      },
    );
  }
}
