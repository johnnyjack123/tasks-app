import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../l10n/app_localizations.dart';

/// Window operations a custom title bar needs.
abstract interface class WindowControls {
  ValueListenable<bool> get maximized;
  void minimize();
  void toggleMaximize();
  void close();

  /// Hands the current pointer drag to the OS, which moves the window
  /// (including Aero Snap).
  void startDragging();
}

/// Tells descendants that the app draws its own title bar, and how to
/// control the window. Absent where the OS draws the frame (and in tests).
class WindowChrome extends InheritedWidget {
  const WindowChrome({super.key, required this.controls, required super.child});

  final WindowControls controls;

  static WindowControls? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WindowChrome>()?.controls;

  @override
  bool updateShouldNotify(WindowChrome oldWidget) =>
      controls != oldWidget.controls;
}

/// Space the caption buttons cover in the top-right corner; zero without
/// a custom title bar.
Size captionInset(BuildContext context) {
  if (WindowChrome.maybeOf(context) == null) return Size.zero;
  final tokens = context.tokens;
  final fraction =
      context
          .dependOnInheritedWidgetOfExactType<CaptionClearance>()
          ?.fraction ??
      1;
  return Size(
    AppWindowCaptionButtons.widthOf(tokens) * fraction,
    tokens.metrics.captionHeight * fraction,
  );
}

/// Scales [captionInset] below it: 0 for a pane that does not reach the
/// window's top-right corner, values in between while a neighbouring panel
/// slides in, so toolbar buttons glide instead of jumping.
class CaptionClearance extends InheritedWidget {
  const CaptionClearance({
    super.key,
    required this.fraction,
    required super.child,
  });

  final double fraction;

  @override
  bool updateShouldNotify(CaptionClearance oldWidget) =>
      fraction != oldWidget.fraction;
}

/// Empty title-bar background: dragging moves the window, a double click
/// maximizes it.
///
/// Place it behind interactive children (first in a [Stack]); a double-tap
/// recognizer above buttons would delay every click on them.
class WindowDragArea extends StatelessWidget {
  const WindowDragArea({super.key});

  @override
  Widget build(BuildContext context) {
    final controls = WindowChrome.maybeOf(context);
    if (controls == null) return const SizedBox.expand();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) => controls.startDragging(),
      onDoubleTap: controls.toggleMaximize,
      child: const SizedBox.expand(),
    );
  }
}

/// The caption buttons wired to [WindowChrome]; nothing without one.
class WindowCaptionButtons extends StatelessWidget {
  const WindowCaptionButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final controls = WindowChrome.maybeOf(context);
    if (controls == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: controls.maximized,
      builder: (context, maximized, _) => AppWindowCaptionButtons(
        maximized: maximized,
        onMinimize: controls.minimize,
        onToggleMaximize: controls.toggleMaximize,
        onClose: controls.close,
        minimizeLabel: l10n.minimizeWindow,
        maximizeLabel: l10n.maximizeWindow,
        restoreLabel: l10n.restoreWindow,
        closeLabel: l10n.closeWindow,
      ),
    );
  }
}
