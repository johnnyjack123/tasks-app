import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// A horizontal drag that only starts in the directions [accepts] allows.
///
/// Nested horizontal drags normally go to the innermost one, whatever the
/// direction. With this, a closed row that only opens toward the start lets
/// a swipe toward the end through to the page behind it, which turns back.
class AppDirectionalDrag extends StatelessWidget {
  const AppDirectionalDrag({
    super.key,
    required this.accepts,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
    this.enabled = true,
    required this.child,
  });

  /// Whether a drag may start that has moved [toEnd] logical pixels toward
  /// the end edge (negative: toward the start), reading direction applied.
  final bool Function(double toEnd) accepts;
  final GestureDragStartCallback onStart;
  final GestureDragUpdateCallback onUpdate;
  final GestureDragEndCallback onEnd;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // Disabled, it still builds the detector: dropping it would rebuild the
    // child's subtree and lose its state.
    return RawGestureDetector(
      gestures: {
        if (enabled)
          _DirectionalDragRecognizer:
              GestureRecognizerFactoryWithHandlers<_DirectionalDragRecognizer>(
                () => _DirectionalDragRecognizer(debugOwner: this),
                (recognizer) => recognizer
                  ..accepts = ((dx) => accepts(rtl ? -dx : dx))
                  ..onStart = onStart
                  ..onUpdate = onUpdate
                  ..onEnd = onEnd,
              ),
      },
      child: child,
    );
  }
}

class _DirectionalDragRecognizer extends HorizontalDragGestureRecognizer {
  _DirectionalDragRecognizer({super.debugOwner});

  late bool Function(double dx) accepts;
  Offset? _down;
  Offset? _latest;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _down = _latest = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) _latest = event.position;
    super.handleEvent(event);
  }

  // Declining here, past the slop, leaves the pointer to the other drags in
  // the arena: the first to accept wins.
  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    if (!super.hasSufficientGlobalDistanceToAccept(
      pointerDeviceKind,
      deviceTouchSlop,
    )) {
      return false;
    }
    final down = _down;
    final latest = _latest;
    return down == null || latest == null || accepts(latest.dx - down.dx);
  }
}
