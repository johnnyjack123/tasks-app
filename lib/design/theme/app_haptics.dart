import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Haptic feedback by what happened, not by how it feels on one platform.
///
/// Flutter's names say little about strength on Android, where
/// `heavyImpact` is a light tick and `selectionClick` barely felt. The
/// engine maps them to `View.performHapticFeedback`, which Android tunes per
/// device, as follows: `vibrate` → `LONG_PRESS` (a heavy click),
/// `mediumImpact` → `KEYBOARD_TAP` (a click), `heavyImpact` →
/// `CONTEXT_CLICK` (a tick), `selectionClick` → `CLOCK_TICK` (a texture
/// tick). On iOS the names mean what they say, and `vibrate` is a long buzz.
///
/// Desktops have no haptics, and their embedders answer the call as not
/// implemented, which would surface as an error: nothing is sent there.
abstract final class AppHaptics {
  /// A state set with a gesture rather than a button, such as a double tap
  /// flagging a task: the strongest feedback, since nothing else confirms
  /// the gesture where the finger is.
  static Future<void> toggle() =>
      _send(android: HapticFeedback.vibrate, iOS: HapticFeedback.mediumImpact);

  /// A long press that took hold of an item, as Android gives for its own
  /// long presses.
  static Future<void> hold() =>
      _send(android: HapticFeedback.vibrate, iOS: HapticFeedback.heavyImpact);

  /// An item snapping into a place: a dragged one over a new drop slot, or
  /// let go there.
  static Future<void> snap() => _send(
    android: HapticFeedback.mediumImpact,
    iOS: HapticFeedback.lightImpact,
  );

  /// A press that starts something, such as the button that adds a task, or
  /// a box ticked off.
  static Future<void> press() => _send(
    android: HapticFeedback.mediumImpact,
    iOS: HapticFeedback.mediumImpact,
  );

  /// One step of a wheel or a value passing a mark, felt for every step.
  static Future<void> tick() => _send(
    android: HapticFeedback.heavyImpact,
    iOS: HapticFeedback.selectionClick,
  );

  static Future<void> _send({
    required Future<void> Function() android,
    required Future<void> Function() iOS,
  }) => switch (defaultTargetPlatform) {
    TargetPlatform.android => android(),
    TargetPlatform.iOS => iOS(),
    _ => Future.value(),
  };
}
