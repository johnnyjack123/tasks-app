import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

import 'window_chrome.dart';

/// The real window on Windows: hidden system title bar and caption buttons
/// drawn by the app.
class DesktopWindow with WindowListener implements WindowControls {
  DesktopWindow._();

  final ValueNotifier<bool> _maximized = ValueNotifier(false);

  /// Sets up the window before the first frame; null where the app keeps the
  /// system frame (other platforms).
  static Future<DesktopWindow?> initialize({
    required String title,
    required Size size,
    required Size minimumSize,
  }) async {
    if (!Platform.isWindows) return null;
    await windowManager.ensureInitialized();

    final window = DesktopWindow._();
    windowManager.addListener(window);
    await windowManager.waitUntilReadyToShow(
      WindowOptions(
        title: title,
        size: size,
        minimumSize: minimumSize,
        center: true,
        titleBarStyle: TitleBarStyle.hidden,
      ),
      () async {
        await windowManager.show();
        await windowManager.focus();
      },
    );
    window._maximized.value = await windowManager.isMaximized();
    return window;
  }

  @override
  ValueListenable<bool> get maximized => _maximized;

  @override
  void minimize() => windowManager.minimize();

  @override
  void toggleMaximize() =>
      _maximized.value ? windowManager.unmaximize() : windowManager.maximize();

  @override
  void close() => windowManager.close();

  @override
  void startDragging() => windowManager.startDragging();

  @override
  void onWindowMaximize() => _maximized.value = true;

  @override
  void onWindowUnmaximize() => _maximized.value = false;

  @override
  void onWindowRestore() async =>
      _maximized.value = await windowManager.isMaximized();
}
