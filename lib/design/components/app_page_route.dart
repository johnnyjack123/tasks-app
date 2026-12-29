import 'dart:async';

import 'package:flutter/gestures.dart' show kMinFlingVelocity;
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../tokens/app_motion.dart';
import 'app_directional_drag.dart';

/// Opens [builder] as a page of its own over the current one; see
/// [AppPageRoute].
Future<T?> pushAppPage<T>(BuildContext context, WidgetBuilder builder) {
  return Navigator.of(
    context,
  ).push(AppPageRoute<T>(builder: builder, motion: context.tokens.motion));
}

/// A full page that slides in from the end edge over the one before, as
/// [AppPageTurn] turns its pages: the page behind dims, and drifts aside
/// when it is a page of this kind too. With touch a swipe toward the end
/// anywhere on the page takes it back with the finger.
///
/// The page paints its own background.
class AppPageRoute<T> extends PageRoute<T> {
  AppPageRoute({required this.builder, required this.motion, super.settings});

  final WidgetBuilder builder;
  final AppMotion motion;

  /// True while a swipe moves the page, and until it has settled: the
  /// transition then follows the finger instead of a curve.
  bool _swiping = false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => motion.emphasized;

  @override
  Duration get reverseTransitionDuration => motion.standard;

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) =>
      nextRoute is AppPageRoute;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _BackSwipe(route: this, child: builder(context));
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _PageTransition(
      route: this,
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }

  double _width = 1;

  void _swipeStart() {
    _swiping = true;
    navigator!.didStartUserGesture();
    controller!.stop();
  }

  void _swipeUpdate(double toEnd) {
    controller!.value -= toEnd / _width;
  }

  void _swipeEnd(double velocityToEnd) {
    final controller = this.controller!;
    final back = velocityToEnd.abs() > kMinFlingVelocity
        ? velocityToEnd > 0
        : controller.value < 0.5;
    if (back) {
      // Popping starts the reverse animation; the rest of the way eases
      // out from where the finger let go.
      navigator!.pop();
      unawaited(
        controller.animateBack(
          0,
          duration: motion.standard * controller.value,
          curve: motion.enterCurve,
        ),
      );
    } else {
      unawaited(
        controller.animateTo(
          1,
          duration: motion.standard * (1 - controller.value),
          curve: motion.enterCurve,
        ),
      );
    }
    void settled(AnimationStatus status) {
      if (status.isAnimating) return;
      controller.removeStatusListener(settled);
      _swiping = false;
      // The route may be gone with its navigator by now.
      navigator?.didStopUserGesture();
    }

    if (controller.isAnimating) {
      controller.addStatusListener(settled);
    } else {
      settled(controller.status);
    }
  }
}

class _BackSwipe extends StatelessWidget {
  const _BackSwipe({required this.route, required this.child});

  final AppPageRoute<dynamic> route;
  final Widget child;

  double _toEnd(BuildContext context, double delta) =>
      Directionality.of(context) == TextDirection.rtl ? -delta : delta;

  @override
  Widget build(BuildContext context) {
    return AppDirectionalDrag(
      enabled: context.tokens.isTouchPlatform,
      accepts: (toEnd) => toEnd > 0 && route.isCurrent && !route.isFirst,
      onStart: (_) => route._swipeStart(),
      onUpdate: (details) =>
          route._swipeUpdate(_toEnd(context, details.primaryDelta ?? 0)),
      onEnd: (details) =>
          route._swipeEnd(_toEnd(context, details.primaryVelocity ?? 0)),
      child: child,
    );
  }
}

class _PageTransition extends StatefulWidget {
  const _PageTransition({
    required this.route,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final AppPageRoute<dynamic> route;
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  @override
  State<_PageTransition> createState() => _PageTransitionState();
}

class _PageTransitionState extends State<_PageTransition> {
  late CurvedAnimation _incoming;
  late CurvedAnimation _covered;

  @override
  void initState() {
    super.initState();
    _curve();
  }

  void _curve() {
    final motion = widget.route.motion;
    _incoming = CurvedAnimation(
      parent: widget.animation,
      curve: motion.emphasizedCurve,
      reverseCurve: motion.exitCurve,
    );
    _covered = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: motion.emphasizedCurve,
      reverseCurve: motion.exitCurve,
    );
  }

  @override
  void didUpdateWidget(_PageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation ||
        oldWidget.secondaryAnimation != widget.secondaryAnimation) {
      _incoming.dispose();
      _covered.dispose();
      _curve();
    }
  }

  @override
  void dispose() {
    _incoming.dispose();
    _covered.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final edge = tokens.elevation.overlay;
    final parallax = tokens.metrics.pageTurnParallax;
    final sign = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        widget.route._width = width;
        return AnimatedBuilder(
          animation: Listenable.merge([widget.animation, _covered]),
          builder: (context, child) {
            // A finger moves the page as it moves; curves are for the rest.
            final t = widget.route._swiping
                ? widget.animation.value
                : _incoming.value;
            final covered = _covered.value;
            final moving = t < 1;
            final offset =
                sign * ((1 - t) * width - covered * parallax * width);
            return Stack(
              fit: StackFit.expand,
              children: [
                if (moving)
                  IgnorePointer(
                    child: ColoredBox(
                      color: colors.scrim.withValues(alpha: colors.scrim.a * t),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(offset, 0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      boxShadow: moving ? edge.shadows : null,
                    ),
                    child: child,
                  ),
                ),
              ],
            );
          },
          child: widget.child,
        );
      },
    );
  }
}
