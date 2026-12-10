import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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

  group('touch', () {
    final touch = TargetPlatformVariant.only(TargetPlatform.android);

    /// Holds a finger on [at] until the long press fires, and returns it.
    Future<TestGesture> hold(WidgetTester tester, Offset at) async {
      final gesture = await tester.startGesture(at);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      return gesture;
    }

    testWidgets('a long press released in place opens the context menu', (
      tester,
    ) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final finger = await hold(tester, tester.getRect(row('Tomaten')).center);
      await finger.up();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Aufgabe löschen'));
      await tester.pumpAndSettle();
      expect(store.taskById('t12'), isNull);
      await dismissToast(tester);
    }, variant: touch);

    testWidgets('a long press and a move drags the task, the card above the '
        'finger', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final target = tester.getRect(row('Hafermilch'));
      final source = tester.getRect(row('Basilikum'));
      final finger = await hold(
        tester,
        tester.getCenter(find.text('Basilikum')),
      );
      await tester.pump();
      Rect surface() => tester.getRect(
        find
            .descendant(
              of: find.byType(AppDragFeedback),
              matching: find.byType(AppSurface),
            )
            .first,
      );
      // The lift starts over the row itself, so nothing jumps.
      expect(surface().top, moreOrLessEquals(source.top, epsilon: 1));
      expect(surface().bottom, moreOrLessEquals(source.bottom, epsilon: 1));
      await finger.moveTo(target.topCenter + const Offset(0, 3));
      await tester.pump();
      await finger.moveBy(const Offset(0, 1));
      await tester.pumpAndSettle();

      final card = surface();
      final fingerAt = target.topCenter + const Offset(0, 4);
      expect(card.bottom, lessThan(fingerAt.dy));
      expect(find.text('Aufgabe löschen'), findsNothing);

      await finger.up();
      await tester.pumpAndSettle();
      expect(order(store, 'list-einkauf'), ['t13', 't10', 't11', 't12']);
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

    /// A button uncovered by swiping, not the same word elsewhere.
    Finder button(String label) => find.descendant(
      of: find.byType(AppSwipeActions),
      matching: find.text(label),
    );

    Future<void> swipe(WidgetTester tester, String title, double dx) async {
      await tester.timedDragFrom(
        tester.getRect(row(title)).center,
        Offset(dx, 0),
        const Duration(milliseconds: 400),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('swiping toward the start uncovers details, flag and '
        'delete; delete can be undone', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      await swipe(tester, 'Tomaten', -200);
      expect(button('Details'), findsOneWidget);
      expect(button('Markieren'), findsOneWidget);

      await tester.tap(button('Löschen'));
      await tester.pumpAndSettle();
      expect(store.taskById('t12'), isNull);
      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(store.taskById('t12'), isNotNull);
      // The row comes back closed.
      expect(button('Löschen'), findsNothing);
    }, variant: touch);

    testWidgets('a long swipe toward the start deletes the task; one toward '
        'the end leaves the row closed', (tester) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      final width = tester.getSize(row('Tomaten')).width;

      // Rows open only toward the start: toward the end, a phone turns
      // the page back.
      await swipe(tester, 'Tomaten', 200);
      expect(button('Löschen'), findsNothing);
      expect(store.taskById('t12')!.isCompleted, isFalse);

      await swipe(tester, 'Tomaten', -width * 0.8);
      expect(store.taskById('t12'), isNull);
      expect(button('Löschen'), findsNothing);
    }, variant: touch);

    testWidgets('only one row is open at a time', (tester) async {
      await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      await swipe(tester, 'Tomaten', -200);
      await swipe(tester, 'Basilikum', -200);
      expect(button('Löschen'), findsOneWidget);
      final basilikum = tester.getRect(row('Basilikum'));
      expect(
        tester.getCenter(button('Löschen')).dy,
        moreOrLessEquals(basilikum.center.dy, epsilon: basilikum.height / 2),
      );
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
        expect(button('Löschen'), findsNothing);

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

      testWidgets('rows still open toward the start', (tester) async {
        await pumpTestApp(tester, size: phone);
        await tapSidebar(tester, 'Einkaufen');
        await swipe(tester, 'Tomaten', -200);
        expect(button('Löschen'), findsOneWidget);
        expect(find.text('Tomaten'), findsOneWidget);
      }, variant: touch);

      testWidgets('the details go with a swipe toward the end, and the list '
          'stays', (tester) async {
        await pumpTestApp(tester, size: phone);
        await tapSidebar(tester, 'Einkaufen');
        await swipe(tester, 'Tomaten', -200);
        await tester.tap(button('Details'));
        await tester.pumpAndSettle();
        final inspector = find.byType(TaskInspector);
        expect(inspector, findsOneWidget);

        final panel = tester.getRect(inspector);
        await fling(tester, panel.bottomCenter - const Offset(0, 40), 250);
        expect(inspector, findsNothing);
        expect(find.text('Tomaten'), findsOneWidget);
        expect(sidebarText('Arbeit'), findsNothing);

        // Opened again, the panel is back in place.
        await swipe(tester, 'Tomaten', -200);
        await tester.tap(button('Details'));
        await tester.pumpAndSettle();
        expect(tester.getRect(inspector), panel);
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

    testWidgets('dropping on the new-task row moves the task to the end', (
      tester,
    ) async {
      final store = await pumpTestApp(tester);
      await tapSidebar(tester, 'Einkaufen');
      await drag(
        tester,
        find.text('Hafermilch'),
        tester.getCenter(find.text('Neue Aufgabe')),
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
