import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/tasks/ui/task_row.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/features/tasks/ui/task_inspector.dart';

import '../helpers/test_app.dart';

void main() {
  group('time of day parsing', () {
    test('accepts the usual ways of typing a time', () {
      for (final (text, hours, minutes) in [
        ('9', 9, 0),
        ('09', 9, 0),
        ('930', 9, 30),
        ('0930', 9, 30),
        ('9:30', 9, 30),
        ('21.15', 21, 15),
        (' 7 45 ', 7, 45),
      ]) {
        expect(
          parseTimeOfDay(text),
          Duration(hours: hours, minutes: minutes),
          reason: text,
        );
      }
    });

    test('rejects what is not a time', () {
      for (final text in ['', '24', '9:60', 'abc', '12345', '9:3']) {
        expect(parseTimeOfDay(text), isNull, reason: text);
      }
    });
  });

  final desktop = TargetPlatformVariant.only(TargetPlatform.windows);

  testWidgets('a due date gets a time in the details, shown in the row', (
    tester,
  ) async {
    final store = await pumpTestApp(tester);
    final task = store.smartTasks(SmartList.today).first;
    // The empty middle of the row selects it; the title would be edited.
    await tester.tapAt(
      tester
          .getRect(
            find.ancestor(
              of: find.text(task.title),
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

    final inspector = find.byType(TaskInspector);
    final timeSwitch = find.descendant(
      of: inspector,
      matching: find.bySemanticsLabel('Uhrzeit'),
    );
    expect(find.byType(AppTimeField), findsNothing);
    // Below the calendar; scrolled into view, it is in the semantics tree.
    await tester.ensureVisible(
      find.descendant(of: inspector, matching: find.text('Uhrzeit')),
    );
    await tester.pumpAndSettle();
    await tester.tap(timeSwitch.last);
    await tester.pumpAndSettle();
    // Due today at 10:00 test time: the next full hour.
    expect(store.taskById(task.id)!.dueTime, const DayTime(11, 0));

    await tester.enterText(
      find.descendant(
        of: find.byType(AppTimeField),
        matching: find.byType(EditableText),
      ),
      '1430',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(store.taskById(task.id)!.dueTime, const DayTime(14, 30));
    expect(find.text('Heute, 14:30'), findsOneWidget);

    // A click opens the times below the field; the arrow keys walk them,
    // Enter takes one.
    await tester.tap(find.byType(AppTimeField));
    await tester.pumpAndSettle();
    expect(find.byType(AppTimeList), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(store.taskById(task.id)!.dueTime, const DayTime(14, 30));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(store.taskById(task.id)!.dueTime, const DayTime(14, 45));
    expect(find.byType(AppTimeList), findsNothing);

    // Or a click on a time.
    await tester.tap(find.byType(AppTimeField));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppTimeList),
        matching: find.bySemanticsLabel('15:30'),
      ),
    );
    await tester.pumpAndSettle();
    expect(store.taskById(task.id)!.dueTime, const DayTime(15, 30));
    expect(find.byType(AppTimeList), findsNothing);

    await tester.tap(timeSwitch.last);
    await tester.pumpAndSettle();
    expect(store.taskById(task.id)!.dueTime, isNull);
  }, variant: desktop);

  testWidgets('a time earlier today marks the task overdue', (tester) async {
    final store = await pumpTestApp(tester);
    final task = store.smartTasks(SmartList.today).first;
    store.updateTask(task.id, dueDate: testNow, dueTime: const DayTime(8, 0));
    await tester.pumpAndSettle();
    expect(find.text('Heute, 08:00'), findsOneWidget);
    expect(find.byIcon(AppIcons.overdue), findsWidgets);
  }, variant: desktop);
}
