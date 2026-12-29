import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show CalendarDatePicker;
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/shell/sidebar.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/features/tasks/ui/task_drag.dart';
import 'package:todo_app/features/tasks/ui/task_inspector.dart';
import 'package:todo_app/features/tasks/ui/task_row.dart';

import '../helpers/test_app.dart';

void main() {
  final desktop = TargetPlatformVariant.only(TargetPlatform.windows);

  Finder row(String title) =>
      find.ancestor(of: find.text(title), matching: find.byType(TaskRow));

  /// Clicks the empty middle of a row: selects it without editing the title.
  Future<void> selectRow(WidgetTester tester, String title) async {
    await tester.tapAt(tester.getRect(row(title)).center);
    await tester.pumpAndSettle();
  }

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool control = false,
    bool shift = false,
  }) async {
    if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  /// Drags with the mouse from the centre of [from] to the global [to].
  Future<void> drag(WidgetTester tester, Finder from, Offset to) async {
    final gesture = await tester.startGesture(
      tester.getCenter(from),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, -8));
    await tester.pump();
    await gesture.moveTo(to);
    await tester.pump();
    await gesture.moveTo(to + const Offset(0, 1));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
  }

  List<String> order(TaskStore store, String listId, {String? parentId}) => [
    for (final t in store.childrenOf(
      listId,
      parentId: parentId,
      includeCompleted: false,
    ))
      t.id,
  ];

  /// Lets the undo toast time out, so no timer is pending at the end.
  Future<void> dismissToast(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  /// Records the haptic feedback asked for, by Flutter's type names
  /// (`HapticFeedbackType.mediumImpact`; null for a plain vibration).
  List<String?> recordHaptics(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String?>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        calls.add(call.arguments as String?);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    return calls;
  }

  testWidgets('a flagged task stays in place a moment, then glides to the '
      'top; flagged back within that moment it does not move', (tester) async {
    final store = await pumpTestApp(tester);
    await tapSidebar(tester, 'Einkaufen');
    double top(String title) => tester.getRect(row(title)).top;
    final before = top('Tomaten');

    store.toggleFlag('t12');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // Flagged, and still where it was.
    expect(store.taskById('t12')!.flagged, isTrue);
    expect(top('Tomaten'), before);

    final milk = top('Hafermilch');
    final below = top('Basilikum');
    final step = top('Kaffeebohnen') - milk;
    await tester.pump(const Duration(milliseconds: 250));
    // The card takes off once the list has laid out the new place.
    await tester.pump();
    // On its way, carried by a card, frame by frame: the rows it passes
    // move down by one row and never back, the card only rises, and the
    // rows below its old place stay where they are.
    expect(find.byType(AppDragFlight), findsOneWidget);
    double card() => tester
        .getRect(
          find.descendant(
            of: find.byType(AppDragFlight),
            matching: find.byType(AppSurface),
          ),
        )
        .top;
    var lastMilk = top('Hafermilch');
    var lastCard = card();
    while (find.byType(AppDragFlight).evaluate().isNotEmpty) {
      expect(top('Hafermilch'), greaterThanOrEqualTo(lastMilk));
      expect(top('Basilikum'), moreOrLessEquals(below, epsilon: 0.5));
      expect(card(), lessThanOrEqualTo(lastCard + 0.01));
      lastMilk = top('Hafermilch');
      lastCard = card();
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(top('Tomaten'), lessThan(top('Hafermilch')));
    expect(top('Hafermilch'), moreOrLessEquals(milk + step, epsilon: 0.5));
    expect(top('Basilikum'), below);

    // Unflagged and flagged again before it moves: it stays at the top.
    final first = top('Tomaten');
    store.toggleFlag('t12');
    await tester.pump(const Duration(milliseconds: 200));
    store.toggleFlag('t12');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(AppDragFlight), findsNothing);
    expect(top('Tomaten'), first);
  }, variant: desktop);

  group('keyboard', () {
    testWidgets('arrows select, Space completes, Delete removes with undo', (
      tester,
    ) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      await selectRow(tester, 'Hafermilch');

      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.space);
      expect(store.taskById('t11')!.isCompleted, isTrue);

      await press(tester, LogicalKeyboardKey.delete);
      expect(store.taskById('t11'), isNull);
      expect(find.text('„Kaffeebohnen“ gelöscht'), findsOneWidget);

      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(store.taskById('t11'), isNotNull);
    }, variant: desktop);

    testWidgets('Tab nests under the previous task, Shift+Tab undoes it', (
      tester,
    ) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      await selectRow(tester, 'Kaffeebohnen');

      await press(tester, LogicalKeyboardKey.tab);
      expect(store.taskById('t11')!.parentId, 't10');

      await press(tester, LogicalKeyboardKey.tab, shift: true);
      expect(store.taskById('t11')!.parentId, isNull);
    }, variant: desktop);

    testWidgets('Ctrl+Up moves the selected task', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      await selectRow(tester, 'Tomaten');

      await press(tester, LogicalKeyboardKey.arrowUp, control: true);
      expect(order(store, 'list-einkauf'), ['t10', 't12', 't11', 't13']);
    }, variant: desktop);
  });

  testWidgets(
    'details panel edits date and flag and follows the selection',
    (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      await selectRow(tester, 'Hafermilch');
      await press(tester, LogicalKeyboardKey.keyI, control: true);

      final inspector = find.byType(TaskInspector);
      expect(inspector, findsOneWidget);
      await tester.tap(
        find.descendant(of: inspector, matching: find.text('Morgen')),
      );
      await tester.pumpAndSettle();
      expect(store.taskById('t10')!.dueDate, DateTime(2026, 12, 9));

      // The flag's switch; the one above it gives the due date a time.
      await tester.tap(
        find
            .descendant(of: inspector, matching: find.byType(CupertinoSwitch))
            .last,
      );
      await tester.pumpAndSettle();
      expect(store.taskById('t10')!.flagged, isTrue);

      await selectRow(tester, 'Tomaten');
      expect(
        find.descendant(
          of: inspector,
          matching: find.byWidgetPredicate(
            (w) => w is EditableText && w.controller.text == 'Tomaten',
          ),
        ),
        findsOneWidget,
      );

      await tester.tap(find.bySemanticsLabel('Details schließen'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskInspector), findsNothing);
    },
    variant: desktop,
  );

  testWidgets('a click on a title edits it in place, the cursor in it', (
    tester,
  ) async {
    final store = await pumpTestApp(tester);
    await tapSidebar(tester, 'Einkaufen');
    await tester.tap(find.text('Tomaten'));
    await tester.pumpAndSettle();
    final editor = find.descendant(
      of: find.byType(TaskRow),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(editor).focusNode.hasFocus, isTrue);
    await tester.enterText(editor, 'Kirschtomaten');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(store.taskById('t12')!.title, 'Kirschtomaten');
    expect(editor, findsNothing);
  }, variant: desktop);

  testWidgets('context menu deletes a task', (tester) async {
    final store = await pumpTestApp(tester);
    await tapSidebar(tester, 'Einkaufen');
    await tester.tap(
      row('Tomaten'),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Aufgabe löschen'));
    await tester.pumpAndSettle();
    expect(store.taskById('t12'), isNull);
    await dismissToast(tester);
  }, variant: desktop);

  testWidgets('the + button adds a task at the top from a dialog, with the '
      'calendar and the times below their buttons', (tester) async {
    final store = await pumpTestApp(tester);
    await tapSidebar(tester, 'Einkaufen');

    await tester.tap(find.bySemanticsLabel('Neue Aufgabe').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'Zwiebeln');

    final dateButton = find.bySemanticsLabel('Datum festlegen');
    await tester.tap(dateButton);
    await tester.pumpAndSettle();
    final calendar = find.byType(AppCalendar).last;
    expect(
      tester.getTopLeft(calendar).dy,
      greaterThan(tester.getBottomLeft(dateButton).dy),
    );
    // A click on a day takes it.
    await tester.tap(
      find.descendant(of: calendar, matching: find.text('9')).first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppCalendar), findsNothing);

    await tester.tap(find.text('Uhrzeit'));
    await tester.pumpAndSettle();
    expect(find.byType(AppTimeList), findsOneWidget);
    // The keys walk the times from 09:00; Enter takes one.
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.enter);
    expect(find.text('09:15'), findsOneWidget);

    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    final added = store
        .childrenOf('list-einkauf', includeCompleted: false)
        .first;
    expect(added.title, 'Zwiebeln');
    expect(added.dueDate, DateTime(testNow.year, testNow.month, 9));
    expect(added.dueTime, const DayTime(9, 15));
    expect(find.text('Speichern'), findsNothing);
  }, variant: desktop);

  group('touch', () {
    final touch = TargetPlatformVariant.only(TargetPlatform.android);

    /// A title opened for editing in a row (the search field is another).
    final titleEditor = find.descendant(
      of: find.byType(TaskRow),
      matching: find.byType(EditableText),
    );

    /// Holds a finger on [at] until the long press fires, and returns it.
    Future<TestGesture> hold(WidgetTester tester, Offset at) async {
      final gesture = await tester.startGesture(at);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      return gesture;
    }

    testWidgets('a double tap flags the task, and unflags it again', (
      tester,
    ) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      Future<void> doubleTap() async {
        final at = tester.getRect(row('Tomaten')).center;
        await tester.tapAt(at);
        await tester.pump(const Duration(milliseconds: 120));
        await tester.tapAt(at);
        await tester.pumpAndSettle();
      }

      final haptics = recordHaptics(tester);
      await doubleTap();
      expect(store.taskById('t12')!.flagged, isTrue);
      // Neither tap opened the title, and the flag was felt: a full click,
      // Android's strongest (a long press's).
      expect(titleEditor, findsNothing);
      expect(haptics, [null]);

      await doubleTap();
      expect(store.taskById('t12')!.flagged, isFalse);
      // A tap after the window is a new first tap, not a second one.
      await tester.pump(TaskRow.doubleTapWindow);
      expect(titleEditor, findsNothing);
    }, variant: touch);

    testWidgets('a single tap opens the whole title for editing, with the '
        'keyboard', (tester) async {
      final store = await pumpTestApp(tester);
      const long =
          'Tomaten vom Markt, die kleinen gelben, und wenn es keine gibt, '
          'die roten am Strauch, aber bitte nicht die aus dem Gewächshaus';
      store.updateTask('t12', title: long);
      await tapSidebar(tester, 'Einkaufen');
      final shown = tester.getSize(row(long)).height;

      await tester.tapAt(tester.getRect(row(long)).center);
      await tester.pump();
      expect(titleEditor, findsNothing);
      await tester.pump(TaskRow.doubleTapWindow);
      await tester.pumpAndSettle();

      final field = tester.widget<EditableText>(titleEditor);
      expect(field.focusNode.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(field.maxLines, isNull);
      // Two lines while shown, all of them while edited.
      expect(tester.getSize(row(long)).height, greaterThan(shown));

      tester.testTextInput.updateEditingValue(
        const TextEditingValue(text: 'Tomaten'),
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(store.taskById('t12')!.title, 'Tomaten');
      expect(store.taskById('t12')!.flagged, isFalse);
    }, variant: touch);

    testWidgets('a long press released in place opens the task menu', (
      tester,
    ) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final finger = await hold(tester, tester.getRect(row('Tomaten')).center);
      await tester.pump();
      // Held, nothing lifts or opens yet.
      expect(find.byType(AppDragFeedback), findsNothing);
      expect(find.text('Aufgabe löschen'), findsNothing);
      await finger.up();
      await tester.pumpAndSettle();
      expect(find.text('Aufgabe löschen'), findsOneWidget);
      expect(store.taskById('t12')!.flagged, isFalse);
    }, variant: touch);

    testWidgets('rows show the flag, also unset, and no details button', (
      tester,
    ) async {
      await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      expect(find.bySemanticsLabel('Details anzeigen'), findsNothing);
      expect(
        find.descendant(
          of: row('Tomaten'),
          matching: find.byIcon(AppIcons.flagOutline),
        ),
        findsOneWidget,
      );
    }, variant: touch);

    testWidgets('a long press and a move drags the task, the card above the '
        'finger', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final target = tester.getRect(row('Hafermilch'));
      final source = tester.getRect(row('Basilikum'));
      final haptics = recordHaptics(tester);
      final finger = await hold(
        tester,
        tester.getCenter(find.text('Basilikum')),
      );
      await tester.pump();
      // Held, felt as a long press is, and nothing lifts yet.
      expect(find.byType(AppDragFeedback), findsNothing);
      expect(haptics, [null]);

      await finger.moveBy(const Offset(0, -20));
      await tester.pump();
      // A lighter tick as the card lifts.
      expect(haptics.last, 'HapticFeedbackType.heavyImpact');
      Rect surface() => tester.getRect(
        find
            .descendant(
              of: find.byType(AppDragFeedback),
              matching: find.byType(AppSurface),
            )
            .first,
      );
      // Moving on lifts the card from the row itself, gone with the finger,
      // so nothing jumps.
      expect(surface().top, moreOrLessEquals(source.top - 20, epsilon: 1));
      expect(
        surface().bottom,
        moreOrLessEquals(source.bottom - 20, epsilon: 1),
      );
      haptics.clear();
      await finger.moveTo(target.topCenter + const Offset(0, 3));
      await tester.pump();
      await finger.moveBy(const Offset(0, 1));
      await tester.pumpAndSettle();
      // The gap opening is felt as a click, once.
      expect(haptics, ['HapticFeedbackType.mediumImpact']);

      final card = surface();
      final fingerAt = target.topCenter + const Offset(0, 4);
      expect(card.bottom, lessThan(fingerAt.dy));
      expect(find.text('Aufgabe löschen'), findsNothing);

      await finger.up();
      await tester.pumpAndSettle();
      expect(order(store, 'list-einkauf'), ['t13', 't10', 't11', 't12']);
      expect(store.taskById('t13')!.flagged, isFalse);
      expect(find.text('Aufgabe löschen'), findsNothing);
    }, variant: touch);

    testWidgets('the title sits level with its check circle, in a row one '
        'finger tall', (tester) async {
      await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final tomaten = row('Tomaten');
      final check = find.descendant(
        of: tomaten,
        matching: find.byType(AppCheckCircle),
      );
      expect(
        tester.getCenter(find.text('Tomaten')).dy,
        moreOrLessEquals(tester.getCenter(check).dy, epsilon: 0.5),
      );
      // The row and the divider below it; no empty band under the title.
      final metrics = tester.element(tomaten).tokens.metrics;
      expect(
        tester.getSize(tomaten).height,
        moreOrLessEquals(
          metrics.minTouchTarget + metrics.hairline,
          epsilon: 0.5,
        ),
      );
    }, variant: touch);

    Future<void> swipe(WidgetTester tester, String title, double dx) async {
      await tester.timedDragFrom(
        tester.getRect(row(title)).center,
        Offset(dx, 0),
        const Duration(milliseconds: 400),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a swipe toward the start opens the details; a short one or '
        'one toward the end does not', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final inspector = find.byType(TaskInspector);

      await swipe(tester, 'Tomaten', 200);
      expect(inspector, findsNothing);
      expect(store.taskById('t12')!.isCompleted, isFalse);

      await swipe(tester, 'Tomaten', -40);
      expect(inspector, findsNothing);

      await swipe(tester, 'Tomaten', -200);
      expect(inspector, findsOneWidget);
    }, variant: touch);

    testWidgets('the details delete the task, which can be undone', (
      tester,
    ) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      await swipe(tester, 'Tomaten', -200);
      final delete = find.descendant(
        of: find.byType(TaskInspector),
        matching: find.text('Aufgabe löschen'),
      );
      await tester.ensureVisible(delete);
      await tester.pumpAndSettle();
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(store.taskById('t12'), isNull);
      expect(find.byType(TaskInspector), findsNothing);

      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(store.taskById('t12'), isNotNull);
    }, variant: touch);

    testWidgets('the + button adds a task at the top of the list, from a '
        'sheet with Android\'s date and time pickers', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      // The inline row for new tasks is the desktop's way.
      expect(find.text('Neue Aufgabe'), findsNothing);

      await tester.tap(find.bySemanticsLabel('Neue Aufgabe'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, 'Zwiebeln');

      // Compact: the month grid only, and wheels for the time.
      await tester.tap(find.bySemanticsLabel('Datum festlegen'));
      await tester.pumpAndSettle();
      expect(find.byType(CalendarDatePicker), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Uhrzeit'));
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoDatePicker), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('09:00'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Markieren').last);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      final added = store
          .childrenOf('list-einkauf', includeCompleted: false)
          .first;
      expect(added.title, 'Zwiebeln');
      expect(added.dueDate, store.today);
      expect(added.dueTime, const DayTime(9, 0));
      expect(added.flagged, isTrue);
      expect(find.text('Speichern'), findsNothing);
    }, variant: touch);

    testWidgets('a list deleted while the + sheet is open leaves the task '
        'to the first list', (tester) async {
      final store = await pumpTestApp(tester);
      final empty = store.addList(name: 'Leer', color: ListColor.green);
      await tester.pumpAndSettle();
      await tapSidebar(tester, 'Leer');
      await tester.tap(find.bySemanticsLabel('Neue Aufgabe'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, 'Zwiebeln');
      // As a sync from another device would.
      store.deleteList(empty.id);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      final added = store.allTasks.singleWhere((t) => t.title == 'Zwiebeln');
      expect(added.listId, store.lists.first.id);
    }, variant: touch);

    group('on a phone', () {
      const phone = Size(390, 760);

      Future<void> fling(WidgetTester tester, Offset from, double dx) async {
        await tester.timedDragFrom(
          from,
          Offset(dx, 0),
          const Duration(milliseconds: 300),
        );
        await tester.pumpAndSettle();
      }

      Finder sidebarText(String label) =>
          find.descendant(of: find.byType(Sidebar), matching: find.text(label));

      testWidgets('a swipe toward the end turns back to the sidebar, even '
          'over a row; one toward the start turns forward again', (
        tester,
      ) async {
        await pumpTestApp(tester, size: phone);
        await tapSidebar(tester, 'Einkaufen');
        expect(find.text('Tomaten'), findsOneWidget);
        expect(sidebarText('Arbeit'), findsNothing);

        await fling(tester, tester.getCenter(find.text('Tomaten')), 250);
        expect(find.text('Tomaten'), findsNothing);
        expect(sidebarText('Arbeit'), findsOneWidget);

        await fling(tester, tester.getCenter(sidebarText('Arbeit')), -250);
        expect(find.text('Tomaten'), findsOneWidget);
        expect(sidebarText('Arbeit'), findsNothing);
      }, variant: touch);

      testWidgets('a short, slow swipe springs back; the page follows the '
          'finger meanwhile', (tester) async {
        await pumpTestApp(tester, size: phone);
        await tapSidebar(tester, 'Einkaufen');
        final before = tester.getTopLeft(find.text('Tomaten'));

        final gesture = await tester.startGesture(
          tester.getCenter(find.text('Tomaten')),
        );
        for (var i = 0; i < 10; i++) {
          await gesture.moveBy(const Offset(10, 0));
          await tester.pump(const Duration(milliseconds: 100));
        }
        // Both pages show while the finger holds the turn halfway.
        expect(
          tester.getTopLeft(find.text('Tomaten')).dx,
          greaterThan(before.dx + 50),
        );
        expect(sidebarText('Arbeit'), findsOneWidget);

        await gesture.up();
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.text('Tomaten')), before);
        expect(sidebarText('Arbeit'), findsNothing);
      }, variant: touch);

      testWidgets('a row swiped toward the start brings its details page '
          'in with the finger, and it springs back when let go early', (
        tester,
      ) async {
        await pumpTestApp(tester, size: phone);
        await tapSidebar(tester, 'Einkaufen');
        final inspector = find.byType(TaskInspector);

        final gesture = await tester.startGesture(
          tester.getCenter(find.text('Tomaten')),
        );
        for (var i = 0; i < 10; i++) {
          await gesture.moveBy(const Offset(-10, 0));
          await tester.pump(const Duration(milliseconds: 100));
        }
        // Part of the way in, under the finger.
        final left = tester.getTopLeft(inspector).dx;
        expect(left, greaterThan(phone.width / 2));
        expect(left, lessThan(phone.width - 50));

        await gesture.up();
        await tester.pumpAndSettle();
        expect(inspector, findsNothing);
        expect(find.text('Tomaten'), findsOneWidget);

        await fling(tester, tester.getCenter(find.text('Tomaten')), -250);
        expect(tester.getTopLeft(inspector).dx, 0);
        expect(find.bySemanticsLabel('Zurück, Einkaufen'), findsOneWidget);
      }, variant: touch);

      testWidgets('subtasks typed one after another stay above the '
          'keyboard', (tester) async {
        await pumpTestApp(tester, size: phone);
        await tapSidebar(tester, 'Einkaufen');
        await fling(tester, tester.getCenter(find.text('Tomaten')), -250);
        final field = find.widgetWithText(
          CupertinoTextField,
          'Neue Unteraufgabe',
        );
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pump();
        // The keyboard takes the lower part of the screen.
        const keyboard = 330.0;
        tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();

        for (var i = 1; i <= 8; i++) {
          await tester.enterText(field, 'Schritt $i');
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          expect(find.text('Schritt $i'), findsOneWidget);
          expect(
            tester.getRect(field).bottom,
            lessThanOrEqualTo(phone.height - keyboard),
            reason: 'after subtask $i',
          );
        }
      }, variant: touch);

      testWidgets('the details go with a swipe toward the end, and the list '
          'stays', (tester) async {
        await pumpTestApp(tester, size: phone);
        await tapSidebar(tester, 'Einkaufen');
        await fling(tester, tester.getCenter(find.text('Tomaten')), -250);
        final inspector = find.byType(TaskInspector);
        expect(inspector, findsOneWidget);

        await fling(tester, const Offset(100, 600), 250);
        expect(inspector, findsNothing);
        expect(find.text('Tomaten'), findsOneWidget);
        expect(sidebarText('Arbeit'), findsNothing);

        // The back button closes them too.
        await fling(tester, tester.getCenter(find.text('Tomaten')), -250);
        await tester.tap(find.bySemanticsLabel('Zurück, Einkaufen'));
        await tester.pumpAndSettle();
        expect(inspector, findsNothing);
      }, variant: touch);

      testWidgets('a row is highlighted only while its details are open, not '
          'after a drag or a tap', (tester) async {
        await pumpTestApp(tester, size: phone);
        await tapSidebar(tester, 'Einkaufen');
        // The list is offstage behind an open details page.
        bool highlighted(String title) => tester
            .widget<TaskRow>(
              find.ancestor(
                of: find.text(title, skipOffstage: false),
                matching: find.byType(TaskRow, skipOffstage: false),
              ),
            )
            .selected;

        // Dragged to the top: it used to stay selected, greyed out.
        final target = tester.getRect(row('Hafermilch'));
        final finger = await hold(
          tester,
          tester.getCenter(find.text('Basilikum')),
        );
        await tester.pump();
        await finger.moveTo(target.topCenter + const Offset(0, 3));
        await tester.pump();
        await finger.moveBy(const Offset(0, 1));
        await tester.pumpAndSettle();
        await finger.up();
        await tester.pumpAndSettle();
        expect(highlighted('Basilikum'), isFalse);

        await fling(tester, tester.getCenter(find.text('Tomaten')), -250);
        expect(highlighted('Tomaten'), isTrue);
        await tester.tap(find.bySemanticsLabel('Zurück, Einkaufen'));
        await tester.pumpAndSettle();
        expect(highlighted('Tomaten'), isFalse);
      }, variant: touch);
    });

    testWidgets('a quick swipe does not drag', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final target = tester.getRect(row('Hafermilch'));
      await tester.dragFrom(
        tester.getCenter(find.text('Basilikum')),
        target.topCenter - tester.getCenter(find.text('Basilikum')),
      );
      await tester.pumpAndSettle();
      expect(order(store, 'list-einkauf'), ['t10', 't11', 't12', 't13']);
    }, variant: touch);

    testWidgets('a long press on a list in the sidebar opens its menu', (
      tester,
    ) async {
      await pumpTestApp(tester);
      final privat = find.descendant(
        of: find.byType(Sidebar),
        matching: find.text('Privat'),
      );
      final finger = await hold(tester, tester.getCenter(privat));
      await finger.up();
      await tester.pumpAndSettle();
      expect(find.text('Liste löschen'), findsOneWidget);
    }, variant: touch);
  });

  group('drag and drop', () {
    testWidgets('dropping on the top edge of a row inserts before it', (
      tester,
    ) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final target = tester.getRect(row('Hafermilch'));

      await drag(
        tester,
        find.text('Basilikum'),
        target.topCenter + const Offset(0, 3),
      );
      expect(order(store, 'list-einkauf'), ['t13', 't10', 't11', 't12']);
    }, variant: desktop);

    testWidgets('dropping on the middle of a row nests the task', (
      tester,
    ) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final target = tester.getRect(row('Hafermilch'));

      await drag(tester, find.text('Tomaten'), target.center);
      expect(store.taskById('t12')!.parentId, 't10');
      expect(find.text('Tomaten'), findsOneWidget);
    }, variant: desktop);

    test('between rows and inside a row get the same height', () {
      // A row's bottom quarter plus the next row's top quarter make the
      // space between them: half a row, like the middle half that nests.
      expect(dropZoneAt(0.24, allowInside: true), TaskDropZone.before);
      expect(dropZoneAt(0.26, allowInside: true), TaskDropZone.inside);
      expect(dropZoneAt(0.74, allowInside: true), TaskDropZone.inside);
      expect(dropZoneAt(0.76, allowInside: true), TaskDropZone.after);
    });

    testWidgets('hovering opens a gap where the task would land, indented '
        'for a subtask', (tester) async {
      await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final target = tester.getRect(row('Hafermilch'));
      final openGap = find.byWidgetPredicate((w) => w is AppDropGap && w.open);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Basilikum')),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(0, -8));
      await tester.pump();
      expect(openGap, findsNothing);

      await gesture.moveTo(target.center);
      await tester.pumpAndSettle();
      final asSubtask = tester.widget<AppDropGap>(openGap);
      expect(
        tester.getRect(openGap).top,
        greaterThanOrEqualTo(tester.getRect(row('Hafermilch')).bottom),
      );

      await gesture.moveTo(target.topCenter + const Offset(0, 3));
      await tester.pumpAndSettle();
      final between = tester.widget<AppDropGap>(openGap);
      expect(between.indent, lessThan(asSubtask.indent));
      expect(
        tester.getRect(openGap).bottom,
        lessThanOrEqualTo(tester.getRect(row('Hafermilch')).top),
      );

      await gesture.up();
      await tester.pumpAndSettle();
      expect(openGap, findsNothing);
    }, variant: desktop);

    testWidgets('a grabbed row shrinks into a card at the pointer', (
      tester,
    ) async {
      await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final source = tester.getRect(row('Basilikum'));
      final card = find.descendant(
        of: find.byType(AppDragFeedback),
        matching: find.byType(AppSurface),
      );

      final start = tester.getCenter(find.text('Basilikum'));
      final gesture = await tester.startGesture(
        start,
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(0, -8));
      await tester.pump();
      await tester.pump();
      // It starts over the row it was taken from, its check circle on the
      // row's...
      final lifted = tester.getRect(card);
      final check = find.descendant(
        of: find.byType(AppDragFeedback),
        matching: find.byType(AppCheckCircle),
      );
      final rowCheck = find.descendant(
        of: row('Basilikum'),
        matching: find.byType(AppCheckCircle),
      );
      expect(
        tester.getRect(check).left,
        closeTo(tester.getRect(rowCheck).left, 1),
      );
      expect(lifted.right, closeTo(source.right, 1));
      expect(lifted.top, closeTo(source.top - 8, 1));

      await tester.pumpAndSettle();
      // ...and ends as a compact card beside the pointer.
      final pointer = start + const Offset(0, -8);
      final held = tester.getRect(card);
      expect(held.width, lessThanOrEqualTo(300));
      expect(held.left, greaterThan(pointer.dx));
      expect(held.center.dy, closeTo(pointer.dy, 1));

      await gesture.up();
      await tester.pumpAndSettle();
    }, variant: desktop);

    testWidgets('a dropped card unfolds into its row; the rows around it '
        'do not jump', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final flight = find.byType(AppDragFlight);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Basilikum')),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(0, -8));
      await tester.pump();
      await gesture.moveTo(
        tester.getRect(row('Hafermilch')).topCenter + const Offset(0, 3),
      );
      await tester.pumpAndSettle();
      final beforeDrop = tester.getRect(row('Hafermilch'));

      await gesture.up();
      await tester.pump();
      expect(order(store, 'list-einkauf'), ['t13', 't10', 't11', 't12']);
      // The gap turned into the row at once, so nothing below it moved.
      expect(tester.getRect(row('Hafermilch')), beforeDrop);
      expect(flight, findsOneWidget);
      final reveal = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: row('Basilikum'),
              matching: find.byType(FadeTransition),
            )
            .first,
      );
      expect(reveal.opacity.value, lessThan(1));

      await tester.pumpAndSettle();
      expect(flight, findsNothing);
      expect(
        find.ancestor(
          of: row('Basilikum'),
          matching: find.byWidgetPredicate(
            (w) => w is FadeTransition && w.opacity.value < 1,
          ),
        ),
        findsNothing,
      );
    }, variant: desktop);

    testWidgets('a card let go outside any target flies back', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final before = order(store, 'list-einkauf');

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Basilikum')),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(0, -8));
      await tester.pump();
      await gesture.moveTo(const Offset(1000, 30));
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.pump();
      expect(find.byType(AppDragFlight), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.byType(AppDragFlight), findsNothing);
      expect(order(store, 'list-einkauf'), before);
    }, variant: desktop);

    testWidgets('dropping on the new-task row at the top moves the task to '
        'the start', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      await drag(
        tester,
        find.text('Tomaten'),
        tester.getCenter(find.text('Neue Aufgabe')),
      );
      expect(order(store, 'list-einkauf'), ['t12', 't10', 't11', 't13']);
    }, variant: desktop);

    testWidgets('dropping just below the last task moves the task to the '
        'end', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final last = tester.getRect(row('Basilikum'));
      await drag(
        tester,
        find.text('Hafermilch'),
        Offset(last.center.dx, last.bottom + 6),
      );
      expect(order(store, 'list-einkauf'), ['t11', 't12', 't13', 't10']);
    }, variant: desktop);

    testWidgets('dropping on a sidebar list moves the task, with undo', (
      tester,
    ) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final privat = find.descendant(
        of: find.byType(Sidebar),
        matching: find.text('Privat'),
      );

      await drag(tester, find.text('Tomaten'), tester.getCenter(privat));
      expect(store.taskById('t12')!.listId, 'list-privat');
      expect(find.text('Tomaten'), findsNothing);

      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(store.taskById('t12')!.listId, 'list-einkauf');
    }, variant: desktop);

    testWidgets('dropping on the Flagged tile flags the task', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final flagged = find.descendant(
        of: find.byType(Sidebar),
        matching: find.text('Markiert'),
      );

      await drag(tester, find.text('Hafermilch'), tester.getCenter(flagged));
      expect(store.taskById('t10')!.flagged, isTrue);
    }, variant: desktop);

    testWidgets('lists reorder by dragging in the sidebar', (tester) async {
      final store = await pumpTestApp(tester);
      final privat = find.descendant(
        of: find.byType(Sidebar),
        matching: find.text('Privat'),
      );
      final projekte = find.descendant(
        of: find.byType(Sidebar),
        matching: find.text('Projekte'),
      );
      final below = tester.getRect(
        find.ancestor(of: projekte, matching: find.byType(AppSidebarItem)),
      );

      await drag(tester, privat, below.bottomCenter - const Offset(0, 3));
      expect(store.lists.last.id, 'list-privat');
    }, variant: desktop);
  });

  testWidgets(
    'list info changes the colour; deleting the list can be undone',
    (tester) async {
      final store = await pumpTestApp(tester);
      final urlaub = find.descendant(
        of: find.byType(Sidebar),
        matching: find.text('Urlaub Portugal'),
      );
      await tester.tap(
        urlaub,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Listeninfo …'));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Rot'));
      await tester.pumpAndSettle();
      expect(store.listById('list-urlaub')!.color, ListColor.red);

      await tester.tap(find.text('Liste löschen'));
      await tester.pumpAndSettle();
      expect(store.listById('list-urlaub'), isNull);
      expect(find.text('Liste „Urlaub Portugal“ gelöscht'), findsOneWidget);

      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(store.listById('list-urlaub'), isNotNull);
      expect(store.taskById('t16')!.listId, 'list-urlaub');
    },
    variant: desktop,
  );
}
