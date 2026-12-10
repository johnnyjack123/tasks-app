import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';

/// Interaction state handed to an [AppPressable] builder.
@immutable
class AppInteraction {
  const AppInteraction({
    this.hovered = false,
    this.pressed = false,
    this.focused = false,
    this.enabled = true,
    this.selected = false,
  });

  final bool hovered;
  final bool pressed;

  /// Keyboard focus that should be shown (focus-visible), not mere focus.
  final bool focused;
  final bool enabled;
  final bool selected;
}

/// Forces interaction flags on every [AppPressable] below it.
///
/// Used by the design gallery and golden tests to render hover, pressed and
/// focus states without a pointer or keyboard.
class AppInteractionOverride extends InheritedWidget {
  const AppInteractionOverride({
    super.key,
    this.hovered = false,
    this.pressed = false,
    this.focused = false,
    required super.child,
  });

  final bool hovered;
  final bool pressed;
  final bool focused;

  static AppInteractionOverride? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppInteractionOverride>();

  @override
  bool updateShouldNotify(AppInteractionOverride oldWidget) =>
      hovered != oldWidget.hovered ||
      pressed != oldWidget.pressed ||
      focused != oldWidget.focused;
}

/// Draws the theme's focus ring around [child] when [visible].
class AppFocusRing extends StatelessWidget {
  const AppFocusRing({
    super.key,
    required this.visible,
    required this.borderRadius,
    required this.child,
  });

  final bool visible;
  final BorderRadius borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return CustomPaint(
      foregroundPainter: visible
          ? _FocusRingPainter(
              color: tokens.colors.focusRing,
              width: tokens.metrics.focusRingWidth,
              gap: tokens.metrics.focusRingGap,
              borderRadius: borderRadius,
            )
          : null,
      child: child,
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  _FocusRingPainter({
    required this.color,
    required this.width,
    required this.gap,
    required this.borderRadius,
  });

  final Color color;
  final double width;
  final double gap;
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final inflate = gap + width / 2;
    final rect = (Offset.zero & size).inflate(inflate);
    final radius = borderRadius
        .add(BorderRadius.circular(inflate))
        .resolve(TextDirection.ltr);
    canvas.drawRRect(
      radius.toRRect(rect),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }

  @override
  bool shouldRepaint(_FocusRingPainter old) =>
      old.color != color ||
      old.width != width ||
      old.gap != gap ||
      old.borderRadius != borderRadius;
}

/// Base for every interactive element.
///
/// Tracks hover, pressed and keyboard-focus state, activates on tap, Enter and
/// Space, draws the focus ring, and enlarges the hit target on touch platforms.
/// The visual is entirely up to [builder].
class AppPressable extends StatefulWidget {
  const AppPressable({
    super.key,
    required this.builder,
    required this.onPressed,
    required this.focusRingRadius,
    this.semanticLabel,
    this.selected = false,
    this.checked,
    this.expanded,
    this.focusNode,
    this.autofocus = false,
    this.enlargeHitTarget = true,
    this.hitPadding,
    this.showFocusRing = true,
  });

  final Widget Function(BuildContext context, AppInteraction interaction)
  builder;

  /// Null disables the element.
  final VoidCallback? onPressed;

  /// Must match the visual shape so the focus ring hugs it.
  final BorderRadius focusRingRadius;

  /// Replaces the child semantics; required when the visual has no text.
  final String? semanticLabel;
  final bool selected;

  /// Non-null turns the element into a checkbox for assistive technology.
  final bool? checked;

  /// Non-null exposes an expandable element (e.g. a disclosure chevron).
  final bool? expanded;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Large elements (tiles, rows) are already big enough and can opt out.
  final bool enlargeHitTarget;

  /// Space around the visual that takes taps too, outside the focus ring.
  /// Replaces [enlargeHitTarget]: a row gives a small control the room
  /// beside it, which it lays out anyway, instead of a centred square that
  /// would push its neighbours away.
  final EdgeInsetsGeometry? hitPadding;

  /// Elements that show focus through their own highlight (menu items)
  /// turn the ring off.
  final bool showFocusRing;

  @override
  State<AppPressable> createState() => _AppPressableState();
}

class _AppPressableState extends State<AppPressable> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _enabled => widget.onPressed != null;

  late final Map<Type, Action<Intent>> _actions = {
    ActivateIntent: CallbackAction<ActivateIntent>(
      onInvoke: (_) => _activate(),
    ),
    ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
      onInvoke: (_) => _activate(),
    ),
  };

  Object? _activate() {
    widget.onPressed?.call();
    return null;
  }

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  void didUpdateWidget(AppPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled) {
      _hovered = false;
      _pressed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final forced = AppInteractionOverride.maybeOf(context);
    final interaction = AppInteraction(
      hovered: _enabled && (_hovered || (forced?.hovered ?? false)),
      pressed: _enabled && (_pressed || (forced?.pressed ?? false)),
      focused: _enabled && (_focused || (forced?.focused ?? false)),
      enabled: _enabled,
      selected: widget.selected,
    );

    Widget child = AppFocusRing(
      visible: interaction.focused && widget.showFocusRing,
      borderRadius: widget.focusRingRadius,
      child: widget.builder(context, interaction),
    );

    if (widget.hitPadding case final padding?) {
      child = Padding(padding: padding, child: child);
    } else if (widget.enlargeHitTarget && tokens.isTouchPlatform) {
      final min = tokens.metrics.minTouchTarget;
      child = ConstrainedBox(
        constraints: BoxConstraints(minWidth: min, minHeight: min),
        child: Center(widthFactor: 1, heightFactor: 1, child: child),
      );
    }

    return Semantics(
      container: true,
      button: widget.checked == null,
      checked: widget.checked,
      expanded: widget.expanded,
      enabled: _enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      excludeSemantics: widget.semanticLabel != null,
      onTap: widget.onPressed,
      child: FocusableActionDetector(
        enabled: _enabled,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        actions: _actions,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: _enabled ? (_) => _setPressed(true) : null,
          onTapUp: _enabled ? (_) => _setPressed(false) : null,
          onTapCancel: _enabled ? () => _setPressed(false) : null,
          onTap: widget.onPressed,
          child: child,
        ),
      ),
    );
  }
}
