import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Files dragged in from the file manager, as the pointer moves over the
/// window. [position] is in logical pixels of the window.
sealed class FileDragEvent {
  const FileDragEvent();
}

class FileDragMove extends FileDragEvent {
  const FileDragMove(this.position);
  final Offset position;
}

class FileDragLeave extends FileDragEvent {
  const FileDragLeave();
}

class FileDrop extends FileDragEvent {
  const FileDrop(this.position, this.paths);
  final Offset position;
  final List<String> paths;
}

/// Native file drag and drop; the Windows runner implements it
/// (windows/runner/file_drag.cpp). Elsewhere [supported] is false.
class FileDrag {
  FileDrag._();

  static const _channel = MethodChannel('todo_app/file_drag');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static final _listeners = <ValueChanged<FileDragEvent>>[];

  /// Reports files dragged over the window until [removeListener].
  static void addListener(ValueChanged<FileDragEvent> listener) {
    if (_listeners.isEmpty) {
      _channel.setMethodCallHandler(_handle);
      unawaited(_channel.invokeMethod<void>('setEnabled', true));
    }
    _listeners.add(listener);
  }

  static void removeListener(ValueChanged<FileDragEvent> listener) {
    _listeners.remove(listener);
    if (_listeners.isEmpty) {
      unawaited(_channel.invokeMethod<void>('setEnabled', false));
      _channel.setMethodCallHandler(null);
    }
  }

  static Future<void> _handle(MethodCall call) async {
    final args = (call.arguments as Map?)?.cast<String, Object?>() ?? {};
    final position = Offset(
      (args['x'] as num?)?.toDouble() ?? 0,
      (args['y'] as num?)?.toDouble() ?? 0,
    );
    final event = switch (call.method) {
      'enter' || 'over' => FileDragMove(position),
      'drop' => FileDrop(
        position,
        (args['paths'] as List? ?? const []).cast<String>(),
      ),
      _ => const FileDragLeave(),
    };
    for (final listener in List.of(_listeners)) {
      listener(event);
    }
  }

  /// Drags the local files [paths] out of the window, e.g. into Explorer.
  /// Call while the mouse button is down; returns whether they were
  /// dropped somewhere.
  static Future<bool> start(List<String> paths) async =>
      await _channel.invokeMethod<bool>('startDrag', {'paths': paths}) ?? false;
}
