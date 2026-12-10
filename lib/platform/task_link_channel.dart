import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Tasks opened from outside the app on Android: a row of the home-screen
/// widget or a location reminder (MainActivity.kt). Time reminders come
/// through the notifications plugin instead.
abstract final class AndroidTaskLinks {
  static const _channel = MethodChannel('todo_app/links');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Calls [open] for each task opened while the app runs, and returns the
  /// task the app was started for, if any.
  static Future<String?> listen(void Function(String taskId) open) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open' && call.arguments is String) {
        open(call.arguments as String);
      }
    });
    return _channel.invokeMethod<String>('initial');
  }
}
