import 'dart:async';

import 'package:flutter/gestures.dart' show kMinFlingVelocity;
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_directional_drag.dart';

/// Two pages, one in front of the other, the way a phone moves between a
/// list and what is in it.
///
/// [front] slides in from the end edge over [back], which drifts a little
/// the same way and dims. A sideways swipe anywhere turns the page with the
/// finger: toward the end goes back, toward the start forward again. Rows
/// that open with a swipe toward the start keep theirs (see
/// [AppDirectionalDrag]).
///
/// Only the page shown is in the focus order and the semantics tree.
class AppPageTurn extends StatefulWidget {
  const AppPageTurn({
    super.key,
    required this.back,
    required this.front,
    required this.showFront,
    required this.onShowFrontChanged,
    this.canTurnForward = true,
    this.onSettled,
  });

  final Widget back;
  final Widget front;
  final bool showFront;

  /// Reports a swipe that turned the page; the caller passes the new
  /// [showFront] back.
  final ValueChanged<bool> onShowFrontChanged;

  /// Whether a swipe anywhere on [back] brings [front] back. Off where the
  /// front page depends on what was swiped, e.g. a task's details, which a
  /// row brings in through [maybeOf].
  final bool canTurnForward;

  /// Called when the page came to rest, with whether [front] is shown: a
  /// page out of view is still built and laid out, so a caller can let go
  /// of what it no longer shows.
  final ValueChanged<bool>? onSettled;

  /// The nearest page turn around [context], for a widget on its back page
  /// to turn it forward with its own drag.
  static AppPageTurnDrag? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<_AppPageTurnState>();

  @override
  State<AppPageTurn> createState() => _AppPageTurnState();
}

/// Turns an [AppPageTurn] with a drag that started outside it, e.g. a row
/// swiped toward the start that brings in its details page.
abstract interface class AppPageTurnDrag {
  /// Starts turning toward the front page; call before showing it, so the
  /// page follows the finger instead of turning by itself.
  void startForward();
  void update(DragUpdateDetails details);
  void end(DragEndDetails details);
}

class _AppPageTurnState extends State<AppPageTurn>
    with SingleTickerProviderStateMixin
    implements AppPageTurnDrag {
  /// 0 with [AppPageTurn.back] shown, 1 with [AppPageTurn.front].
  late final AnimationController _progress;
  late bool _target;
  double _width = 1;

  @override
  void initState() {
    super.initState();
    _target = widget.showFront;
    _progress = AnimationController(
      vsync: this,
      value: widget.showFront ? 1 : 0,
    )..addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status.isAnimating) return;
    widget.onSettled?.call(status == AnimationStatus.completed);
  }

  @override
  void didUpdateWidget(AppPageTurn oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A swipe already heads for the page it reported.
    if (widget.showFront == _target) return;
    _target = widget.showFront;
    final motion = context.tokens.motion;
    unawaited(
      _progress.animateTo(
        _target ? 1 : 0,
        duration: motion.emphasized,
        curve: motion.emphasizedCurve,
      ),
    );
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  bool _accepts(double toEnd) => toEnd > 0
      ? _progress.value > 0
      : widget.canTurnForward && _progress.value < 1;

  void _onDragStart(DragStartDetails details) => _progress.stop();

  @override
  void startForward() {
    _progress.stop();
    _target = true;
  }

  @override
  void update(DragUpdateDetails details) => _onDragUpdate(details);

  @override
  void end(DragEndDetails details) => _onDragEnd(details);

  void _onDragUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0;
    final toEnd = Directionality.of(context) == TextDirection.rtl
        ? -delta
        : delta;
    _progress.value -= toEnd / _width;
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final toEnd = Directionality.of(context) == TextDirection.rtl
        ? -velocity
        : velocity;
    final front = toEnd.abs() > kMinFlingVelocity
        ? toEnd < 0
        : _progress.value > 0.5;
    final motion = context.tokens.motion;
    // The finger already moved the page; the rest eases out from its speed.
    unawaited(
      _progress.animateTo(
        front ? 1 : 0,
        duration: motion.standard,
        curve: motion.enterCurve,
      ),
    );
    if (front != _target) {
      _target = front;
      widget.onShowFrontChanged(front);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final metrics = tokens.metrics;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final edge = tokens.elevation.overlay;

    return AppDirectionalDrag(
      accepts: _accepts,
      onStart: _onDragStart,
      onUpdate: _onDragUpdate,
      onEnd: _onDragEnd,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _width = constraints.maxWidth;
          return AnimatedBuilder(
            animation: _progress,
            builder: (context, _) {
              final t = _progress.value;
              final backShown = t < 1;
              final frontShown = t > 0;
              final turning = backShown && frontShown;
              final sign = rtl ? -1.0 : 1.0;
              return Stack(
                fit: StackFit.expand,
                children: [
                  _Page(
                    shown: backShown,
                    interactive: t == 0,
                    offset: -sign * t * metrics.pageTurnParallax * _width,
                    // Always a Stack, so the page keeps its state when the
                    // dimming comes and goes.
                    child: Stack(
                      fit: StackFit.passthrough,
                      children: [
                        widget.back,
                        if (turning)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: ColoredBox(
                                color: colors.scrim.withValues(
                                  alpha: colors.scrim.a * t,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  _Page(
                    shown: frontShown,
                    interactive: t == 1,
                    offset: sign * (1 - t) * _width,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.canvas,
                        boxShadow: turning ? edge.shadows : null,
                        border: turning && edge.border != null
                            ? BorderDirectional(
                                start: BorderSide(
                                  color: edge.border!,
                                  width: metrics.hairline,
                                ),
                              )
                            : null,
                      ),
                      child: widget.front,
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// One page of [AppPageTurn]: kept in the tree when hidden, so its state
/// survives, but not painted, focused, read out or ticking.
class _Page extends StatelessWidget {
  const _Page({
    required this.shown,
    required this.interactive,
    required this.offset,
    required this.child,
  });

  final bool shown;

  /// Settled in view; a page on its way does not take taps.
  final bool interactive;
  final double offset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Offstage(
      offstage: !shown,
      child: TickerMode(
        enabled: shown,
        child: ExcludeFocus(
          excluding: !shown,
          child: IgnorePointer(
            ignoring: !interactive,
            // Its own layer, so turning moves the page instead of painting
            // it anew on every frame.
            child: Transform.translate(
              offset: Offset(offset, 0),
              child: RepaintBoundary(child: child),
            ),
          ),
        ),
      ),
    );
  }
}
