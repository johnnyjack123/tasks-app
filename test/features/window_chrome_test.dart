import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/tasks/ui/task_row.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/shell/sidebar.dart';
import 'package:todo_app/platform/window_chrome.dart';

import '../helpers/test_app.dart';

class FakeWindowControls implements WindowControls {
  final calls = <String>[];
  final _maximized = ValueNotifier(false);

  @override
  ValueListenable<bool> get maximized => _maximized;

  @override
  void minimize() => calls.add('minimize');

  @override
  void toggleMaximize() {
    calls.add('toggleMaximize');
    _maximized.value = !_maximized.value;
  }

  @override
  void close() => calls.add('close');

  @override
  void startDragging() => calls.add('startDragging');
}

void main() {
  const size = Size(1100, 720);

  testWidgets('caption buttons control the window', (tester) async {
    await loadAppFonts();
    final window = FakeWindowControls();
    await pumpTestApp(tester, windowControls: window);

    await tester.tap(find.bySemanticsLabel('Minimieren'));
    await tester.tap(find.bySemanticsLabel('Maximieren'));
    await tester.pumpAndSettle();
    // The middle button turns into "restore" once the window is maximized.
    expect(find.bySemanticsLabel('Maximieren'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Verkleinern'));
    await tester.tap(find.bySemanticsLabel('Schließen'));
    expect(window.calls, [
      'minimize',
      'toggleMaximize',
      'toggleMaximize',
      'close',
    ]);
  });

  testWidgets('toolbar and sidebar top move the window; double click '
      'maximizes', (tester) async {
    await loadAppFonts();
    final window = FakeWindowControls();
    await pumpTestApp(tester, windowControls: window);
    final tokens = AppThemeData.resolve(
      brightness: Brightness.light,
      platform: TargetPlatform.windows,
      config: const AppThemeConfig(),
      reduceMotion: false,
    );

    // Empty toolbar space in the content pane.
    await tester.dragFrom(const Offset(600, 20), const Offset(80, 40));
    expect(window.calls, ['startDragging']);

    // The strip above the search field.
    final sidebar = tester.getRect(find.byType(Sidebar));
    await tester.dragFrom(
      sidebar.topCenter + Offset(0, tokens.metrics.captionHeight / 2),
      const Offset(0, 40),
    );
    expect(window.calls, ['startDragging', 'startDragging']);

    await tester.tapAt(const Offset(600, 20));
    await tester.pump(kDoubleTapMinTime);
    await tester.tapAt(const Offset(600, 20));
    await tester.pumpAndSettle();
    expect(window.calls.last, 'toggleMaximize');
  });

  testWidgets('toolbar buttons and the details header keep clear of the '
      'caption buttons', (tester) async {
    await loadAppFonts();
    await pumpTestApp(tester, windowControls: FakeWindowControls());
    final caption = tester.getRect(find.byType(AppWindowCaptionButtons));
    expect(caption.right, size.width);
    expect(caption.top, 0);

    // A docked details panel moves its header below the buttons.
    await tapSidebar(tester, 'Einkaufen');
    final info = tester.getRect(find.bySemanticsLabel('Listeninfo …'));
    expect(info.right, lessThanOrEqualTo(caption.left));

    // The empty middle of the row selects it; the title would be edited.
    await tester.tapAt(
      tester
          .getRect(
            find.ancestor(
              of: find.text('Hafermilch'),
              matching: find.byType(TaskRow),
            ),
          )
          .center,
    );
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    final close = tester.getRect(find.bySemanticsLabel('Details schließen'));
    expect(close.top, greaterThanOrEqualTo(caption.bottom));
    // Window buttons are a desktop matter; a phone's row tap would edit.
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('without window controls nothing is reserved', (tester) async {
    await loadAppFonts();
    await pumpTestApp(tester);
    expect(find.byType(AppWindowCaptionButtons), findsNothing);
    await tapSidebar(tester, 'Einkaufen');
    final info = tester.getRect(find.bySemanticsLabel('Listeninfo …'));
    expect(size.width - info.right, lessThan(40));
  });
}
