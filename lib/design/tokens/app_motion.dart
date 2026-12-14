import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

/// Durations, curves and press feedback for all animation in the app.
@immutable
class AppMotion {
  const AppMotion({
    required this.quick,
    required this.standard,
    required this.emphasized,
    required this.exit,
    required this.standardCurve,
    required this.enterCurve,
    required this.exitCurve,
    required this.springCurve,
    required this.emphasizedCurve,
    required this.handoffCurve,
    required this.pressScaleSmall,
    required this.pressScaleLarge,
    required this.dragLiftScale,
    required this.popoverEnterScale,
    required this.popScale,
    required this.popTilt,
    required this.toastDisplay,
    required this.completionLinger,
    required this.flagLinger,
    required this.progressTurn,
  });

  /// Hover and pressed feedback.
  final Duration quick;

  /// Content transitions.
  final Duration standard;

  /// State changes that should be noticed, e.g. completing a task.
  final Duration emphasized;

  /// Leaving elements; shorter than entrances so the UI feels responsive.
  final Duration exit;

  final Curve standardCurve;

  /// Decelerating curve for elements that appear.
  final Curve enterCurve;

  /// Accelerating curve for elements that leave.
  final Curve exitCurve;

  /// Slight overshoot that imitates the spring feel of Apple controls.
  final Curve springCurve;

  /// Quick start and a long, soft landing: for movements that should feel
  /// immediate without stopping abruptly (a strike-through, a dragged card
  /// shrinking to the pointer or unfolding into its place).
  final Curve emphasizedCurve;

  /// The last part of a movement, for one element fading into another as it
  /// arrives (a dropped card into its row).
  final Curve handoffCurve;

  /// Scale of small controls (check circles, icon buttons) while pressed.
  final double pressScaleSmall;

  /// Scale of large surfaces (tiles) while pressed.
  final double pressScaleLarge;

  /// Scale of the floating copy of a dragged item, so it reads as lifted.
  final double dragLiftScale;

  /// Start scale of menus and popovers as they appear.
  final double popoverEnterScale;

  /// Peak scale of an icon popping as its toggle turns on, such as a flag
  /// set by a double tap, away from any button.
  final double popScale;

  /// How far, in radians, a popping icon tilts to and fro, as a flag waves.
  final double popTilt;

  /// How long a toast stays visible. Not an animation, so reduced motion
  /// keeps it.
  final Duration toastDisplay;

  /// How long a just-checked (or unchecked) task stays where it was before
  /// moving to its section, so the strike-through can be seen and a
  /// mis-click undone in place. Not an animation, so reduced motion keeps it.
  final Duration completionLinger;

  /// How long a just-flagged (or unflagged) task stays where it was before
  /// it glides to its place among the flagged or the other tasks, so the
  /// flag is seen turning on where the user looked. Not an animation, so
  /// reduced motion keeps it.
  final Duration flagLinger;

  /// One turn of a busy indicator, the only animation that loops. Zero
  /// means it stands still, which the busy state's icon still shows.
  final Duration progressTurn;

  static const standardMotion = AppMotion(
    quick: Duration(milliseconds: 120),
    standard: Duration(milliseconds: 220),
    emphasized: Duration(milliseconds: 320),
    exit: Duration(milliseconds: 140),
    standardCurve: Cubic(0.25, 0.1, 0.25, 1.0),
    enterCurve: Cubic(0.0, 0.0, 0.2, 1.0),
    exitCurve: Cubic(0.4, 0.0, 1.0, 1.0),
    springCurve: Cubic(0.34, 1.56, 0.64, 1.0),
    emphasizedCurve: Cubic(0.2, 0.0, 0.0, 1.0),
    handoffCurve: Interval(0.8, 1.0, curve: Curves.easeOut),
    pressScaleSmall: 0.88,
    pressScaleLarge: 0.97,
    dragLiftScale: 1.03,
    popoverEnterScale: 0.96,
    popScale: 1.45,
    popTilt: 0.22,
    toastDisplay: Duration(seconds: 5),
    completionLinger: Duration(milliseconds: 800),
    flagLinger: Duration(milliseconds: 500),
    progressTurn: Duration(milliseconds: 1100),
  );

  /// Used when the platform asks for reduced motion: state changes still
  /// happen, but instantly and without scaling.
  static const reduced = AppMotion(
    quick: Duration.zero,
    standard: Duration.zero,
    emphasized: Duration.zero,
    exit: Duration.zero,
    standardCurve: Curves.linear,
    enterCurve: Curves.linear,
    exitCurve: Curves.linear,
    springCurve: Curves.linear,
    emphasizedCurve: Curves.linear,
    handoffCurve: Curves.linear,
    pressScaleSmall: 1,
    pressScaleLarge: 1,
    dragLiftScale: 1,
    popoverEnterScale: 1,
    popScale: 1,
    popTilt: 0,
    toastDisplay: Duration(seconds: 5),
    completionLinger: Duration(milliseconds: 800),
    flagLinger: Duration(milliseconds: 500),
    progressTurn: Duration.zero,
  );
}
