import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kMinFlingVelocity;
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import 'app_directional_drag.dart';

/// Lets a floating panel be pushed off toward the end edge with a finger,
/// the way it came in.
///
/// Let go past [AppMetrics.swipeDismissFraction] of its width, or flung, the
/// panel calls [onDismissed] and stays where the finger left it, for the
/// caller's exit animation to carry on from there; otherwise it springs
/// back. Give it a new key each time the panel opens, so it starts in place.
class AppSwipeDismiss extends StatefulWidget {
  const AppSwipeDismiss({
    super.key,
    required this.onDismissed,
    required this.child,
  });

  final VoidCallback onDismissed;
  final Widget child;

  @override
  State<AppSwipeDismiss> createState() => _AppSwipeDismissState();
}

class _AppSwipeDismissState extends State<AppSwipeDismiss>
    with SingleTickerProviderStateMixin {
  /// Logical pixels toward the end edge.
  late final AnimationController _offset;
  double _width = 1;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _offset = AnimationController.unbounded(vsync: this);
  }

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  double _toEnd(double physical) =>
      Directionality.of(context) == TextDirection.rtl ? -physical : physical;

  void _onDragUpdate(DragUpdateDetails details) {
    _offset.value = math.max(
      0,
      _offset.value + _toEnd(details.primaryDelta ?? 0),
    );
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = _toEnd(details.primaryVelocity ?? 0);
    final fraction = context.tokens.metrics.swipeDismissFraction;
    final dismiss = velocity.abs() > kMinFlingVelocity
        ? velocity > 0
        : _offset.value > _width * fraction;
    if (dismiss) {
      _dismissed = true;
      widget.onDismissed();
      return;
    }
    final motion = context.tokens.motion;
    unawaited(
      _offset.animateTo(
        0,
        duration: motion.standard,
        curve: motion.springCurve,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return AppDirectionalDrag(
      enabled: context.tokens.isTouchPlatform && !_dismissed,
      accepts: (toEnd) => toEnd > 0 || _offset.value > 0,
      onStart: (_) => _offset.stop(),
      onUpdate: _onDragUpdate,
      onEnd: _onDragEnd,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _width = constraints.maxWidth;
          return AnimatedBuilder(
            animation: _offset,
            builder: (context, child) => Transform.translate(
              offset: Offset(rtl ? -_offset.value : _offset.value, 0),
              child: child,
            ),
            child: widget.child,
          );
        },
      ),
    );
  }
}
