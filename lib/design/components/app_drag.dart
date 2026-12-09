import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_colors.dart';
import 'app_surface.dart';

/// Line with a ring at its start that marks where a dragged item will land,
/// as in macOS lists.
class AppDropIndicator extends StatelessWidget {
  const AppDropIndicator({super.key, this.indent = 0});

  /// Leading inset, so the line shows the nesting level of the drop.
  final double indent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = tokens.colors.accent.control;
    final thickness = tokens.metrics.dropIndicatorThickness;
    final dot = tokens.metrics.dropIndicatorDot;

    return IgnorePointer(
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: indent),
        child: SizedBox(
          height: dot,
          child: Row(
            children: [
              Container(
                width: dot,
                height: dot,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: thickness),
                ),
              ),
              Expanded(
                child: Container(height: thickness, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Space that opens between rows where a dragged item would land, holding a
/// placeholder of the item's height, so the list shows the result of the
/// drop before it happens.
///
/// Opening and closing take the same time, so when one gap closes while the
/// next one opens the rows in between keep their place.
class AppDropGap extends StatelessWidget {
  const AppDropGap({
    super.key,
    required this.open,
    required this.height,
    this.indent = 0,
    this.accent,
    this.animate = true,
  });

  final bool open;

  /// Height of the open gap, usually that of the dragged row.
  final double height;

  /// Leading inset of the placeholder, so it shows the nesting level the
  /// item would get; changes animate.
  final double indent;

  /// Colour roles of the placeholder; the theme accent if null.
  final AppAccent? accent;

  /// False opens or closes the gap at once: at a drop, where the dropped row
  /// takes the gap's place and an animated close would push the rows below
  /// down for a moment.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final motion = tokens.motion;
    final accent = this.accent ?? tokens.colors.accent;

    final placeholder = AnimatedPadding(
      duration: motion.standard,
      curve: motion.standardCurve,
      padding: EdgeInsetsDirectional.only(
        start: indent,
        top: tokens.spacing.xxs,
        bottom: tokens.spacing.xxs,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: accent.tint,
          borderRadius: BorderRadius.circular(tokens.radii.md),
          border: Border.all(
            color: accent.control,
            width: tokens.metrics.hairline,
          ),
        ),
      ),
    );

    return ExcludeSemantics(
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: open ? 1 : 0),
          duration: animate ? motion.standard : Duration.zero,
          curve: motion.standardCurve,
          builder: (context, t, child) => t == 0
              ? const SizedBox(width: double.infinity)
              : ClipRect(
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    heightFactor: t,
                    child: Opacity(opacity: t, child: child),
                  ),
                ),
          child: SizedBox(
            width: double.infinity,
            height: height,
            child: placeholder,
          ),
        ),
      ),
    );
  }
}

/// Floating copy of a dragged item.
///
/// With an [origin] it starts as a card over the item's own place and
/// shrinks into a compact card at the pointer; without one it lifts in place
/// with a spring.
class AppDragFeedback extends StatefulWidget {
  const AppDragFeedback({
    super.key,
    required this.width,
    required this.child,
    this.origin,
    this.surfaceKey,
    this.rises = false,
  });

  /// Maximum width; a [child] that sizes itself to its content may stay
  /// narrower.
  final double width;
  final Widget child;

  /// Where the dragged item sat, relative to the feedback's top-left corner.
  /// Read once, when the feedback appears, since the drag only knows the
  /// pointer position by then.
  final ValueGetter<Rect?>? origin;

  /// Key of the card itself, so the caller can find where it is when the
  /// drag ends (see [AppDragFlight]).
  final Key? surfaceKey;

  /// Whether the card's bottom edge, rather than its top, sits on the
  /// feedback's top-left corner, so it stays above a finger whatever its
  /// height.
  final bool rises;

  @override
  State<AppDragFeedback> createState() => _AppDragFeedbackState();
}

class _AppDragFeedbackState extends State<AppDragFeedback>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  late final Rect? _origin = widget.origin?.call();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    final motion = context.tokens.motion;
    _controller
      ..duration = _origin == null ? motion.emphasized : motion.standard
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final motion = tokens.motion;
    final spacing = tokens.spacing;
    final padding = EdgeInsets.symmetric(
      horizontal: spacing.md,
      vertical: spacing.sm,
    );

    Widget card(Widget content) {
      final surface = AppSurface(
        key: widget.surfaceKey,
        level: AppSurfaceLevel.overlay,
        borderRadius: BorderRadius.circular(tokens.radii.md),
        padding: padding,
        child: content,
      );
      return widget.rises
          ? FractionalTranslation(
              translation: const Offset(0, -1),
              child: surface,
            )
          : surface;
    }

    final origin = _origin;
    if (origin == null) {
      return AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Transform.scale(
          scale: lerpDouble(
            1,
            motion.dragLiftScale,
            motion.springCurve.transform(_controller.value),
          ),
          child: child,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.width),
          child: card(widget.child),
        ),
      );
    }

    final contentOrigin = Size(
      math.max(0, origin.width - padding.horizontal),
      math.max(0, origin.height - padding.vertical),
    );
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = motion.emphasizedCurve.transform(_controller.value);
        // A rising card is lifted by its own height, which starts as the
        // row's height.
        final start = widget.rises ? origin.bottomLeft : origin.topLeft;
        return Transform.translate(
          offset: start * (1 - t),
          child: card(
            _SizeLerp(
              from: contentOrigin,
              t: t,
              maxWidth: widget.width - padding.horizontal,
              child: child,
            ),
          ),
        );
      },
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: 1,
        heightFactor: 1,
        child: widget.child,
      ),
    );
  }
}

/// Sizes itself between [from] and its child's natural size (at most
/// [maxWidth] wide), at [t] from 0 to 1, and lays the child out at that
/// size.
class _SizeLerp extends SingleChildRenderObjectWidget {
  const _SizeLerp({
    required this.from,
    required this.t,
    required this.maxWidth,
    super.child,
  });

  final Size from;
  final double t;
  final double maxWidth;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeLerp(from: from, t: t, maxWidth: maxWidth);

  @override
  void updateRenderObject(BuildContext context, _RenderSizeLerp renderObject) {
    renderObject
      ..from = from
      ..t = t
      ..maxWidth = maxWidth;
  }
}

class _RenderSizeLerp extends RenderProxyBox {
  _RenderSizeLerp({
    required this._from,
    required this._t,
    required this._maxWidth,
  });

  Size _from;
  set from(Size value) {
    if (value == _from) return;
    _from = value;
    markNeedsLayout();
  }

  double _t;
  set t(double value) {
    if (value == _t) return;
    _t = value;
    markNeedsLayout();
  }

  double _maxWidth;
  set maxWidth(double value) {
    if (value == _maxWidth) return;
    _maxWidth = value;
    markNeedsLayout();
  }

  Size _sizeFor(BoxConstraints constraints) {
    final natural =
        child?.getDryLayout(BoxConstraints(maxWidth: _maxWidth)) ?? Size.zero;
    return constraints.constrain(Size.lerp(_from, natural, _t)!);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => _sizeFor(constraints);

  @override
  void performLayout() {
    size = _sizeFor(constraints);
    child?.layout(BoxConstraints.tight(size));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // Mid-way the child may be laid out tighter than it would like.
    layer = context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      super.paint,
      oldLayer: layer as ClipRectLayer?,
    );
  }
}

/// The end of a drag: a card flies from where the feedback was dropped
/// ([from], global) to the dropped item's place ([to], read every frame so
/// it follows a list that is still settling), unfolds to the item's size and
/// fades out as the item fades in (see [AppMotion.handoffCurve]).
///
/// Meant for an [OverlayEntry], driven by [animation] from 0 to 1.
class AppDragFlight extends StatelessWidget {
  const AppDragFlight({
    super.key,
    required this.animation,
    required this.from,
    required this.to,
    required this.child,
  });

  final Animation<double> animation;
  final Rect from;

  /// Global rectangle of the item's place; null keeps the card where it was
  /// dropped, e.g. before the item has been laid out.
  final ValueGetter<Rect?> to;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final motion = tokens.motion;
    final spacing = tokens.spacing;
    final content = Align(
      alignment: AlignmentDirectional.centerStart,
      child: child,
    );
    return AnimatedBuilder(
      animation: animation,
      child: content,
      builder: (context, content) {
        final t = motion.emphasizedCurve.transform(animation.value);
        final rect = Rect.lerp(from, to() ?? from, t)!;
        return Positioned.fromRect(
          rect: rect,
          child: IgnorePointer(
            child: Opacity(
              opacity: 1 - motion.handoffCurve.transform(animation.value),
              child: AppSurface(
                level: AppSurfaceLevel.overlay,
                borderRadius: BorderRadius.circular(tokens.radii.md),
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.md,
                  vertical: spacing.sm,
                ),
                child: content!,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A drag source that starts on press-and-move with a mouse and on a long
/// press with touch, where a plain swipe has to keep scrolling.
///
/// With touch, a long press released without moving calls [onHeld] with the
/// press position instead of counting as a drag: the place for a context
/// menu, as on iOS, since touch has no right-click.
class AppDraggable<T extends Object> extends StatefulWidget {
  const AppDraggable({
    super.key,
    required this.data,
    required this.feedback,
    required this.child,
    this.dragAnchorStrategy = childDragAnchorStrategy,
    this.maxSimultaneousDrags,
    this.onDragStarted,
    this.onDragUpdate,
    this.onDragEnd,
    this.onHeld,
  });

  final T data;
  final Widget feedback;
  final Widget child;
  final DragAnchorStrategy dragAnchorStrategy;
  final int? maxSimultaneousDrags;
  final VoidCallback? onDragStarted;
  final DragUpdateCallback? onDragUpdate;

  /// Called for every drag, a hold included, after [onHeld].
  final DragEndCallback? onDragEnd;
  final ValueChanged<Offset>? onHeld;

  @override
  State<AppDraggable<T>> createState() => _AppDraggableState<T>();
}

class _AppDraggableState<T extends Object> extends State<AppDraggable<T>> {
  Offset? _pressedAt;
  var _moved = false;

  Offset _anchor(
    Draggable<Object> draggable,
    BuildContext context,
    Offset position,
  ) {
    _pressedAt = position;
    _moved = false;
    return widget.dragAnchorStrategy(draggable, context, position);
  }

  void _update(DragUpdateDetails details) {
    final pressedAt = _pressedAt;
    if (pressedAt != null &&
        (details.globalPosition - pressedAt).distance > kTouchSlop) {
      _moved = true;
    }
    widget.onDragUpdate?.call(details);
  }

  void _end(DraggableDetails details) {
    final pressedAt = _pressedAt;
    if (!_moved && !details.wasAccepted && pressedAt != null) {
      widget.onHeld?.call(pressedAt);
    }
    _pressedAt = null;
    widget.onDragEnd?.call(details);
  }

  @override
  Widget build(BuildContext context) {
    if (context.tokens.isTouchPlatform) {
      return LongPressDraggable<T>(
        data: widget.data,
        feedback: widget.feedback,
        dragAnchorStrategy: _anchor,
        maxSimultaneousDrags: widget.maxSimultaneousDrags,
        onDragStarted: widget.onDragStarted,
        onDragUpdate: _update,
        onDragEnd: _end,
        child: widget.child,
      );
    }
    return Draggable<T>(
      data: widget.data,
      feedback: widget.feedback,
      dragAnchorStrategy: widget.dragAnchorStrategy,
      maxSimultaneousDrags: widget.maxSimultaneousDrags,
      onDragStarted: widget.onDragStarted,
      onDragUpdate: widget.onDragUpdate,
      onDragEnd: widget.onDragEnd,
      child: widget.child,
    );
  }
}

/// Scrolls [controller] while a drag hovers near the top or bottom edge of
/// [child], faster the closer the pointer is to the edge.
///
/// Only pointers that went down inside [child] are seen, which is the case
/// for items dragged within the same list.
class AppDragAutoScroll extends StatefulWidget {
  const AppDragAutoScroll({
    super.key,
    required this.controller,
    required this.active,
    required this.child,
  });

  final ScrollController controller;

  /// True while an item from this list is being dragged.
  final bool active;
  final Widget child;

  @override
  State<AppDragAutoScroll> createState() => _AppDragAutoScrollState();
}

class _AppDragAutoScrollState extends State<AppDragAutoScroll>
    with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  double _velocity = 0;

  @override
  void didUpdateWidget(AppDragAutoScroll oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) _stop();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  void _onMove(PointerMoveEvent event) {
    if (!widget.active) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final metrics = context.tokens.metrics;
    final edge = metrics.autoScrollEdge;
    final local = box.globalToLocal(event.position);
    final y = local.dy;
    final height = box.size.height;

    if (local.dx < 0 || local.dx > box.size.width) {
      // The pointer left sideways, e.g. towards the sidebar.
      _velocity = 0;
    } else if (y < edge) {
      _velocity =
          -metrics.autoScrollMaxSpeed * (1 - (y / edge).clamp(0.0, 1.0));
    } else if (y > height - edge) {
      _velocity =
          metrics.autoScrollMaxSpeed *
          (1 - ((height - y) / edge).clamp(0.0, 1.0));
    } else {
      _velocity = 0;
    }
    if (_velocity == 0) return;
    final ticker = _ticker ??= createTicker(_tick);
    if (!ticker.isActive) ticker.start();
  }

  void _tick(Duration _) {
    if (_velocity == 0 || !widget.controller.hasClients) {
      _stop();
      return;
    }
    final position = widget.controller.position;
    final target = (position.pixels + _velocity).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) {
      // At the end of the content: stop ticking until the pointer moves.
      _stop();
      return;
    }
    widget.controller.jumpTo(target);
  }

  void _stop() {
    _velocity = 0;
    if (_ticker?.isActive ?? false) _ticker!.stop();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerMove: _onMove,
      onPointerUp: (_) => _stop(),
      onPointerCancel: (_) => _stop(),
      child: widget.child,
    );
  }
}
