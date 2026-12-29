import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/app_haptics.dart';
import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import '../tokens/app_icons.dart';
import 'app_pressable.dart';

/// Borderless square button with a single icon, for toolbars.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.active = false,
    this.activeAccent,
    this.busy = false,
    this.danger = false,
    this.pops = false,
  });

  final IconData icon;

  /// Required: the button has no visible text.
  final String semanticLabel;
  final VoidCallback? onPressed;

  /// Turns the icon while work is under way, e.g. a sync.
  final bool busy;

  /// Shows the icon in the danger colour, for a problem that needs the
  /// user. Pair it with a warning icon so it does not rely on colour alone.
  final bool danger;

  /// Toggled-on state, shown by the accent colour. Callers should also swap
  /// to a filled icon so the state does not rely on colour alone.
  final bool active;

  /// Colour roles for the active state; defaults to the app accent.
  final AppAccent? activeAccent;

  /// Whether the icon pops as [active] turns on, and dips as it turns off,
  /// for a toggle that is also set from elsewhere, e.g. a flag set by a
  /// double tap on its row, which the user should see take effect.
  final bool pops;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final motion = tokens.motion;
    final radius = BorderRadius.circular(tokens.radii.sm);
    final size = tokens.metrics.controlHeight;

    return AppPressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      selected: active,
      focusRingRadius: radius,
      builder: (context, state) {
        final background = state.pressed
            ? colors.fillPressed
            : state.hovered
            ? colors.fillHover
            : null;
        final activeColor = activeAccent?.control ?? colors.accentText;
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
                color: background,
                borderRadius: radius,
              ),
              child: _Spin(
                turning: busy,
                child: _Pop(
                  on: active,
                  enabled: pops,
                  child: Icon(
                    icon,
                    size: tokens.metrics.iconSize,
                    color: danger
                        ? colors.textDanger
                        : active
                        ? activeColor
                        : colors.textSecondary,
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

/// Turns [child] steadily while [turning], and eases back upright when it
/// stops, so the icon never freezes at an angle.
class _Spin extends StatefulWidget {
  const _Spin({required this.turning, required this.child});

  final bool turning;
  final Widget child;

  @override
  State<_Spin> createState() => _SpinState();
}

class _SpinState extends State<_Spin> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(_Spin oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  void _update() {
    final turn = context.tokens.motion.progressTurn;
    if (widget.turning && turn > Duration.zero) {
      _controller.duration = turn;
      if (!_controller.isAnimating) unawaited(_controller.repeat());
    } else if (_controller.isAnimating || _controller.value != 0) {
      // Finish the current turn instead of snapping back.
      final rest = turn * (1 - _controller.value);
      unawaited(
        _controller.animateTo(1, duration: rest).then((_) {
          if (mounted) _controller.value = 0;
        }),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: _controller, child: widget.child);
}

/// Swells [child] past its size as [on] turns true and lets it settle with
/// a wave ([AppMotion.popScale], [AppMotion.popTilt]); a short dip as it
/// turns false. Only changes play, not the first build.
class _Pop extends StatefulWidget {
  const _Pop({required this.on, required this.enabled, required this.child});

  final bool on;
  final bool enabled;
  final Widget child;

  @override
  State<_Pop> createState() => _PopState();
}

class _PopState extends State<_Pop> with SingleTickerProviderStateMixin {
  /// Made on the first change: most buttons never pop.
  AnimationController? _controller;

  @override
  void didUpdateWidget(_Pop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || oldWidget.on == widget.on) return;
    final motion = context.tokens.motion;
    // Long enough to read, short enough to be over before a flagged task
    // moves on (AppMotion.flagLinger).
    final controller = _controller ??= AnimationController(vsync: this);
    controller.duration = widget.on ? motion.emphasized * 1.5 : motion.standard;
    unawaited(controller.forward(from: 0));
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (!widget.enabled || controller == null) return widget.child;
    final motion = context.tokens.motion;
    final peak = motion.popScale;
    final double depth;
    final Animatable<double> scale;
    final Animatable<double> tilt;
    if (widget.on) {
      Animatable<double> step(double from, double to, Curve curve) =>
          Tween(begin: from, end: to).chain(CurveTween(curve: curve));
      final under = 1 - (peak - 1) * 0.2;
      scale = TweenSequence([
        TweenSequenceItem(tween: step(1, peak, motion.enterCurve), weight: 35),
        TweenSequenceItem(
          tween: step(peak, under, motion.standardCurve),
          weight: 30,
        ),
        TweenSequenceItem(tween: step(under, 1, motion.enterCurve), weight: 35),
      ]);
      final lean = motion.popTilt;
      tilt = TweenSequence([
        TweenSequenceItem(
          tween: step(0, -lean, motion.standardCurve),
          weight: 25,
        ),
        TweenSequenceItem(
          tween: step(-lean, lean * 0.6, motion.standardCurve),
          weight: 30,
        ),
        TweenSequenceItem(
          tween: step(lean * 0.6, 0, motion.standardCurve),
          weight: 45,
        ),
      ]);
      depth = 0;
    } else {
      depth = (peak - 1) * 0.45;
      scale = ConstantTween(1);
      tilt = ConstantTween(0);
    }
    return AnimatedBuilder(
      animation: controller,
      child: widget.child,
      builder: (context, child) {
        final t = controller.value;
        // The dip: down and back up, with no overshoot.
        final dip = depth * math.sin(math.pi * t);
        return Transform.rotate(
          angle: tilt.transform(t),
          // Swinging from the foot, as a flag from its pole.
          alignment: Alignment.bottomCenter,
          child: Transform.scale(scale: scale.transform(t) - dip, child: child),
        );
      },
    );
  }
}

/// Borderless button with an icon and a text label, e.g. "Liste hinzufügen".
class AppLabelButton extends StatelessWidget {
  const AppLabelButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final radius = BorderRadius.circular(tokens.radii.sm);

    return AppPressable(
      onPressed: onPressed,
      focusRingRadius: radius,
      builder: (context, state) {
        final background = state.pressed
            ? colors.fillPressed
            : state.hovered
            ? colors.fillHover
            : null;
        return Opacity(
          opacity: state.enabled ? 1 : colors.disabledOpacity,
          child: AnimatedContainer(
            duration: tokens.motion.quick,
            curve: tokens.motion.standardCurve,
            height: tokens.metrics.controlHeight,
            padding: EdgeInsets.symmetric(horizontal: spacing.sm),
            decoration: BoxDecoration(color: background, borderRadius: radius),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: tokens.metrics.iconSize,
                  color: colors.textSecondary,
                ),
                SizedBox(width: spacing.xs),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.body.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

enum AppButtonVariant {
  /// Accent-coloured text; for secondary actions such as "Rückgängig".
  plain,

  /// Accent background; for the primary action of a panel.
  filled,

  /// Danger-coloured text; for deleting.
  destructive,
}

/// Text button with an optional icon.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.plain,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final radius = BorderRadius.circular(tokens.radii.sm);
    final filled = variant == AppButtonVariant.filled;
    final foreground = switch (variant) {
      AppButtonVariant.plain => colors.accentText,
      AppButtonVariant.filled => colors.accent.onFill,
      AppButtonVariant.destructive => colors.textDanger,
    };

    return AppPressable(
      onPressed: onPressed,
      focusRingRadius: radius,
      builder: (context, state) {
        final overlay = state.pressed
            ? colors.fillPressed
            : state.hovered
            ? colors.fillHover
            : null;
        return Opacity(
          opacity: state.enabled ? 1 : colors.disabledOpacity,
          child: AnimatedContainer(
            duration: tokens.motion.quick,
            curve: tokens.motion.standardCurve,
            height: tokens.metrics.controlHeight,
            padding: EdgeInsets.symmetric(horizontal: spacing.md),
            decoration: BoxDecoration(
              color: filled ? colors.accent.fill : overlay,
              borderRadius: radius,
            ),
            foregroundDecoration: filled && overlay != null
                ? BoxDecoration(color: overlay, borderRadius: radius)
                : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: tokens.metrics.iconSize, color: foreground),
                  SizedBox(width: spacing.xs),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.bodyEmphasis.copyWith(
                      color: foreground,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Pill-shaped option, e.g. the date shortcuts "Heute" and "Morgen".
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final radius = BorderRadius.circular(tokens.radii.pill);
    final foreground = selected ? colors.accent.onFill : colors.textPrimary;

    return AppPressable(
      onPressed: onPressed,
      selected: selected,
      focusRingRadius: radius,
      builder: (context, state) {
        final background = selected
            ? colors.accent.fill
            : state.pressed
            ? colors.fillPressed
            : state.hovered
            ? colors.fillSelected
            : colors.fillField;
        return Opacity(
          opacity: state.enabled ? 1 : colors.disabledOpacity,
          child: AnimatedContainer(
            duration: tokens.motion.quick,
            curve: tokens.motion.standardCurve,
            height: tokens.metrics.controlHeight,
            padding: EdgeInsets.symmetric(horizontal: spacing.md),
            decoration: BoxDecoration(color: background, borderRadius: radius),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: tokens.metrics.iconSize, color: foreground),
                  SizedBox(width: spacing.xs),
                ],
                Text(
                  label,
                  style:
                      (selected
                              ? tokens.typography.bodyEmphasis
                              : tokens.typography.body)
                          .copyWith(color: foreground),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// On/off switch; Cupertino's switch with the theme's accent.
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.tokens.colors;
    return Semantics(
      label: semanticLabel,
      child: CupertinoSwitch(
        value: value,
        onChanged: onChanged,
        activeTrackColor: colors.accent.fill,
        focusColor: colors.focusRing,
      ),
    );
  }
}

/// Chevron that expands or collapses nested content, rotating as it does.
class AppDisclosure extends StatelessWidget {
  const AppDisclosure({
    super.key,
    required this.expanded,
    required this.onPressed,
    required this.semanticLabel,
    this.hitPadding,
  });

  final bool expanded;
  final VoidCallback onPressed;
  final String semanticLabel;

  /// See [AppPressable.hitPadding].
  final EdgeInsetsGeometry? hitPadding;

  /// Width the chevron occupies, so rows without one can keep the same gutter.
  static double widthOf(AppThemeData tokens) =>
      tokens.metrics.disclosureSize + tokens.spacing.xs;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AppPressable(
      onPressed: onPressed,
      expanded: expanded,
      semanticLabel: semanticLabel,
      hitPadding: hitPadding,
      focusRingRadius: BorderRadius.circular(tokens.radii.xs),
      builder: (context, state) => SizedBox(
        width: AppDisclosure.widthOf(tokens),
        height: tokens.metrics.checkSize,
        child: AnimatedRotation(
          turns: expanded ? 0.25 : 0,
          duration: tokens.motion.quick,
          curve: tokens.motion.standardCurve,
          child: Icon(
            AppIcons.chevronRight,
            size: tokens.metrics.disclosureSize,
            color: state.hovered
                ? tokens.colors.textPrimary
                : tokens.colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// The round button that floats over a phone's list for its main action,
/// such as adding a task: big, in the accent colour, raised above the rows.
class AppFloatingButton extends StatelessWidget {
  const AppFloatingButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.accent,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;

  /// Colour roles; defaults to the app accent, e.g. the list's colour.
  final AppAccent? accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final motion = tokens.motion;
    final metrics = tokens.metrics;
    final accent = this.accent ?? tokens.colors.accent;
    final shape = BorderRadius.circular(tokens.radii.pill);
    final onPressed = this.onPressed;

    return AppPressable(
      onPressed: onPressed == null
          ? null
          : () {
              unawaited(AppHaptics.press());
              onPressed();
            },
      semanticLabel: semanticLabel,
      focusRingRadius: shape,
      builder: (context, state) => AnimatedScale(
        scale: state.pressed ? motion.pressScaleLarge : 1,
        duration: motion.quick,
        curve: motion.standardCurve,
        child: Container(
          width: metrics.fabSize,
          height: metrics.fabSize,
          decoration: BoxDecoration(
            color: accent.fill,
            borderRadius: shape,
            boxShadow: tokens.elevation.overlay.shadows,
          ),
          foregroundDecoration: state.pressed || state.hovered
              ? BoxDecoration(
                  color: state.pressed
                      ? tokens.colors.fillPressed
                      : tokens.colors.fillHover,
                  borderRadius: shape,
                )
              : null,
          child: Icon(icon, size: metrics.fabGlyph, color: accent.onFill),
        ),
      ),
    );
  }
}
