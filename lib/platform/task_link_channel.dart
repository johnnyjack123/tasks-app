import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Tasks opened or ticked off from outside the app, where the platform's own
/// code passes that on. On Android a row of the home-screen widget or a
/// location reminder (MainActivity.kt), while time reminders come through the
/// notifications plugin; on Linux every reminder (my_application.cc).
abstract final class TaskLinkChannel {
  static const _channel = MethodChannel('todo_app/links');

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.linux);

  /// Calls [open] and [complete] for each task opened or ticked off while the
  /// app runs, and returns the task the app was started to open, if any.
  static Future<String?> listen({
    required void Function(String taskId) open,
    required void Function(String taskId) complete,
  }) async {
    _channel.setMethodCallHandler((call) async {
      final taskId = call.arguments;
      if (taskId is! String) return;
      switch (call.method) {
        case 'open':
          open(taskId);
        case 'complete':
          complete(taskId);
      }
    });
    return _channel.invokeMethod<String>('initial');
  }
}
