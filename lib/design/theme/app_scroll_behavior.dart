import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoScrollBehavior;
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// Scrolling as on iOS on every platform: content runs past its ends and
/// springs back. Phones keep iOS's rubber band as it is; desktops get
/// [DesktopBouncingScrollPhysics].
class AppScrollBehavior extends CupertinoScrollBehavior {
  const AppScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      switch (getPlatform(context)) {
        TargetPlatform.android ||
        TargetPlatform.iOS ||
        TargetPlatform.fuchsia => super.getScrollPhysics(context),
        TargetPlatform.windows ||
        TargetPlatform.linux ||
        TargetPlatform.macOS => const DesktopBouncingScrollPhysics(),
      };
}

/// The rubber band for a touchpad: stiffer than a phone's, and a page let
/// go past its end springs straight back.
///
/// Two fingers on a touchpad move the page as far as they travel, so with
/// a phone's band a short page was dragged most of the way off the window.
/// And the speed at which they leave the pad, measured from its last few
/// events, sent the page flying out once more before it came back.
///
/// A touchpad also moves in large steps: Windows reports two fingers
/// every 14 ms or so, 30 to 60 pixels apart in a swipe, where a finger on
/// a phone moves a few. [BouncingScrollPhysics] brakes a step only by how
/// far the page is already out, so a step taken at the end went past it
/// almost whole, and the page jumped out at each swipe. Here a step is
/// braked as the many small ones a finger would take ([applyPhysicsToUserOffset]).
///
/// Speed is what tells a short page from a long one: a long list is
/// mostly reached at its end slowly, while a page such as the settings
/// meets its end on nearly every swipe, at full speed and again and again.
/// So a slow pull past an end and its release stay as they are, and only
/// speed is tamed there: a fling lands with a small bump
/// ([landingVelocity]), and a swipe let go past the end snaps back before
/// the next comes ([flickVelocity]), so swipes no longer pile up.
class DesktopBouncingScrollPhysics extends BouncingScrollPhysics {
  const DesktopBouncingScrollPhysics({super.parent})
    : super(decelerationRate: ScrollDecelerationRate.fast);

  /// The most speed a fling carries past an end, in logical pixels per
  /// second: a bump of about 8 pixels. iOS hands over up to 5000, which
  /// swung a page about 100 pixels past its end.
  static const double landingVelocity = 400;

  /// The outward speed, in logical pixels per second, above which a page
  /// let go past its end was swiped rather than pulled, and returns on the
  /// quicker [_snapBack].
  static const double flickVelocity = 800;

  /// Back in about 0.2 s, against about 0.6 s for the band's own spring:
  /// quick enough that the next swipe does not find the page still out.
  static final SpringDescription _snapBack = SpringDescription.withDampingRatio(
    mass: 0.3,
    stiffness: 200,
  );

  @override
  DesktopBouncingScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      DesktopBouncingScrollPhysics(parent: buildParent(ancestor));

  /// Pulling a whole view's height past the end shows about a seventh of
  /// a view of empty space (a phone shows a third).
  @override
  double frictionFactor(double overscrollFraction) =>
      0.2 * math.pow(1 - overscrollFraction, 4);

  /// The rubber band for a step of any size, as if taken in steps of a
  /// pixel: the part up to the end moves the page as far, the rest is
  /// braked by [frictionFactor] as the page goes further out. Steps back
  /// in are left to [BouncingScrollPhysics].
  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    // A positive offset moves the page towards its start.
    final towardsEnd = offset < 0;
    final room = towardsEnd
        ? position.maxScrollExtent - position.pixels
        : position.pixels - position.minScrollExtent;
    final beyond = offset.abs() - math.max(room, 0);
    if (beyond <= 0) return super.applyPhysicsToUserOffset(position, offset);

    final dimension = position.viewportDimension;
    var out = math.max(-room, 0.0);
    final from = out;
    for (var left = beyond; left > 0; left -= 1) {
      out += math.min(left, 1) * frictionFactor(out / dimension);
    }
    return offset.sign * (math.max(room, 0) + out - from);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final tolerance = toleranceFor(position);
    final past = position.pixels > position.maxScrollExtent;
    final before = position.pixels < position.minScrollExtent;
    if (past || before) {
      final outward = (past && velocity > 0) || (before && velocity < 0);
      if (outward && velocity.abs() > flickVelocity) {
        return ScrollSpringSimulation(
          _snapBack,
          position.pixels,
          past ? position.maxScrollExtent : position.minScrollExtent,
          0,
          tolerance: tolerance,
        );
      }
      return super.createBallisticSimulation(position, outward ? 0 : velocity);
    }
    if (velocity.abs() < tolerance.velocity) return null;
    return _LandingSimulation(
      position: position.pixels,
      velocity: velocity,
      leadingExtent: position.minScrollExtent,
      trailingExtent: position.maxScrollExtent,
      spring: spring,
      tolerance: tolerance,
    );
  }
}

/// A fling as [BouncingScrollSimulation] runs it, with the same friction,
/// except that at an end it hands the spring at most
/// [DesktopBouncingScrollPhysics.landingVelocity].
class _LandingSimulation extends Simulation {
  _LandingSimulation({
    required double position,
    required double velocity,
    required double leadingExtent,
    required double trailingExtent,
    required SpringDescription spring,
    super.tolerance,
  }) : _friction = FrictionSimulation(
         // As BouncingScrollSimulation, for ScrollDecelerationRate.fast.
         0.135,
         position,
         velocity,
         constantDeceleration: 1400,
       ) {
    final end = _friction.finalX;
    final edge = velocity > 0 && end > trailingExtent
        ? trailingExtent
        : velocity < 0 && end < leadingExtent
        ? leadingExtent
        : null;
    if (edge == null) return;
    _landingTime = _friction.timeAtX(edge);
    const cap = DesktopBouncingScrollPhysics.landingVelocity;
    _landing = ScrollSpringSimulation(
      spring,
      edge,
      edge,
      _friction.dx(_landingTime).clamp(-cap, cap),
    );
  }

  final FrictionSimulation _friction;
  double _landingTime = double.infinity;
  Simulation? _landing;

  Simulation _at(double time) =>
      (time > _landingTime ? _landing! : _friction)..tolerance = tolerance;

  double _local(double time) =>
      time > _landingTime ? time - _landingTime : time;

  @override
  double x(double time) => _at(time).x(_local(time));

  @override
  double dx(double time) => _at(time).dx(_local(time));

  @override
  bool isDone(double time) => _at(time).isDone(_local(time));
}
