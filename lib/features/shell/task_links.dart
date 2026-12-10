import 'package:flutter/foundation.dart';

/// Requests from outside the window to show a task, e.g. a clicked
/// reminder. Holds the request until the shell takes it, since a
/// notification can open the app before its first frame.
class TaskLinks extends ChangeNotifier {
  String? _pending;

  void open(String taskId) {
    _pending = taskId;
    notifyListeners();
  }

  /// The task to show, once.
  String? take() {
    final taskId = _pending;
    _pending = null;
    return taskId;
  }
}
