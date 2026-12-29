import 'dart:async';

import 'package:flutter/widgets.dart';

import '../theme/app_haptics.dart';
import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import 'app_pressable.dart';

/// Round completion toggle in the style of Apple Reminders.
///
/// Checked is shown by a filled inner dot, not only by colour, so the state
/// survives colour blindness and greyscale.
class AppCheckCircle extends StatelessWidget {
  const AppCheckCircle({
    super.key,
    required this.checked,
    required this.onChanged,
    required this.accent,
    required this.semanticLabel,
    this.hitPadding,
  });

  final bool checked;

  /// See [AppPressable.hitPadding].
  final EdgeInsetsGeometry? hitPadding;

  /// Null disables the control.
  final ValueChanged<bool>? onChanged;
  final AppAccent accent;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final metrics = tokens.metrics;
    final motion = tokens.motion;
    final size = metrics.checkSize;
    final onChanged = this.onChanged;

    return AppPressable(
      onPressed: onChanged == null
          ? null
          : () {
              unawaited(AppHaptics.press());
              onChanged(!checked);
            },
      semanticLabel: semanticLabel,
      checked: checked,
      hitPadding: hitPadding,
      focusRingRadius: BorderRadius.circular(size),
      builder: (context, state) {
        final emphasized = checked || state.hovered || state.focused;
        return Opacity(
          opacity: state.enabled ? 1 : colors.disabledOpacity,
          child: AnimatedScale(
            scale: state.pressed ? motion.pressScaleSmall : 1,
            duration: motion.quick,
            curve: motion.standardCurve,
            child: AnimatedContainer(
              duration: motion.quick,
              curve: motion.standardCurve,
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: state.hovered && !checked ? accent.tint : null,
                border: Border.all(
                  color: emphasized ? accent.control : colors.borderStrong,
                  width: metrics.checkRingWidth,
                ),
              ),
              child: Center(
                child: AnimatedScale(
                  scale: checked ? 1 : 0,
                  duration: checked ? motion.emphasized : motion.exit,
                  curve: checked ? motion.springCurve : motion.exitCurve,
                  child: Container(
                    width: size * metrics.checkDotFraction,
                    height: size * metrics.checkDotFraction,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.control,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
