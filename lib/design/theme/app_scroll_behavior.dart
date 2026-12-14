import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoScrollBehavior;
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
/// events, sent the page flying out once more before it came back; a
/// short page, such as the settings, met its end on every swipe and
/// rocked to and fro.
class DesktopBouncingScrollPhysics extends BouncingScrollPhysics {
  const DesktopBouncingScrollPhysics({super.parent})
    : super(decelerationRate: ScrollDecelerationRate.fast);

  @override
  DesktopBouncingScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      DesktopBouncingScrollPhysics(parent: buildParent(ancestor));

  /// Pulling a whole view's height past the end shows about a seventh of
  /// a view of empty space (a phone shows a third).
  @override
  double frictionFactor(double overscrollFraction) =>
      0.2 * math.pow(1 - overscrollFraction, 4);

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final outward =
        (position.pixels > position.maxScrollExtent && velocity > 0) ||
        (position.pixels < position.minScrollExtent && velocity < 0);
    return super.createBallisticSimulation(position, outward ? 0 : velocity);
  }
}
