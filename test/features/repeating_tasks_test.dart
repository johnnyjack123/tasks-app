import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/backup/backup.dart';
import 'package:todo_app/features/sync/ics/ics.dart';
import 'package:todo_app/features/sync/ics/vtodo.dart';
import 'package:todo_app/features/sync/merge.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/features/tasks/ui/task_inspector.dart';
import 'package:todo_app/features/tasks/ui/task_row.dart';

import '../helpers/test_app.dart';

void main() {
  // A Wednesday.
  final now = DateTime(2026, 12, 9, 10);
  final today = DateTime(2026, 12, 9);
  final weekly = Recurrence.preset(RepeatPreset.weekly);

  TaskStore store(List<Task> tasks) => TaskStore(
    lists: const [
      TaskList(
        id: 'a',
        name: 'A',
        color: ListColor.blue,
        icon: ListIcon.list,
        sortOrder: 0,
      ),
    ],
    tasks: tasks,
    clock: () => now,
  );

  Task task(
    String id, {
    DateTime? due,
    DayTime? time,
    Recurrence? repeat,
    String? parent,
  }) => Task(
    id: id,
    listId: 'a',
    parentId: parent,
    title: 'Müll rausbringen',
    notes: 'Gelbe Tonne',
    sortOrder: 0,
    dueDate: due,
    dueTime: time,
    recurrence: repeat,
  );

  group('ticking off', () {
    test('keeps a completed copy and moves the task on', () {
      final s = store([
        task('t', due: today, time: const DayTime(7, 0), repeat: weekly),
      ]);
      expect(s.movesOn('t'), isTrue);
      final changed = s.setCompleted('t', true);

      final moved = s.taskById('t')!;
      expect(moved.isCompleted, isFalse);
      expect(moved.dueDate, DateTime(2026, 12, 16));
      expect(moved.dueTime, const DayTime(7, 0));
      expect(moved.recurrence, weekly);

      final done = s.taskById(changed.first)!;
      expect(changed, [done.id, 't']);
      expect(done.id, isNot('t'));
      expect(done.isCompleted, isTrue);
      expect(done.title, 'Müll rausbringen');
      expect(done.notes, 'Gelbe Tonne');
      expect(done.dueDate, today);
      expect(done.recurrence, isNull);
    });

    test('can be taken back', () {
      final original = task('t', due: today, repeat: weekly);
      final s = store([original]);
      final occurrence = s.completeOccurrence('t')!;
      s.undoOccurrence(occurrence);
      expect(s.taskById('t'), original);
      expect(s.taskById(occurrence.done.id), isNull);
      expect(s.smartTasks(SmartList.all, includeCompleted: true), hasLength(1));
    });

    test('leaves the subtasks as they are', () {
      final s = store([
        task('t', due: today, repeat: weekly),
        task('c', parent: 't'),
      ]);
      s.setCompleted('t', true);
      expect(s.taskById('c')!.isCompleted, isFalse);
    });

    test('completes the last occurrence like any task', () {
      final s = store([
        task(
          't',
          due: today,
          repeat: Recurrence.tryParse('FREQ=DAILY;COUNT=1'),
        ),
      ]);
      expect(s.movesOn('t'), isFalse);
      expect(s.setCompleted('t', true), ['t']);
      expect(s.taskById('t')!.isCompleted, isTrue);
    });
  });

  group('picking a repeat', () {
    test('without a due date makes the task due today', () {
      final s = store([task('t')]);
      s.updateTask('t', recurrence: weekly);
      expect(s.taskById('t')!.dueDate, today);
      expect(s.taskById('t')!.recurrence, weekly);
    });

    test('weekdays on a Saturday start on Monday', () {
      final s = store([task('t', due: DateTime(2026, 12, 12))]);
      s.updateTask('t', recurrence: Recurrence.preset(RepeatPreset.weekdays));
      expect(s.taskById('t')!.dueDate, DateTime(2026, 12, 14));
    });

    test('clearing the due date stops the repeat', () {
      final s = store([task('t', due: today, repeat: weekly)]);
      s.updateTask('t', dueDate: null);
      expect(s.taskById('t')!.recurrence, isNull);
    });
  });

  group('CalDAV', () {
    test('a repeat is written as RRULE from a DTSTART on the due date', () {
      final repeating = task('t', due: today, repeat: weekly);
      final ics = writeTaskIcs(repeating, now: DateTime.utc(2026, 12, 9));
      final todo = mainTodo(IcsComponent.parse(ics))!;
      expect(todo.property('RRULE')!.value, 'FREQ=WEEKLY');
      expect(todo.property('DTSTART')!.value, '20261209');
      expect(todo.property('DTSTART')!.param('VALUE'), 'DATE');
      expect(taskFromIcs(ics, listId: 'a'), repeating);

      // Moving on moves the start with the due date.
      final moved = writeTaskIcs(
        repeating.copyWith(dueDate: DateTime(2026, 12, 16)),
        base: ics,
        now: DateTime.utc(2026, 12, 9),
      );
      final next = mainTodo(IcsComponent.parse(moved))!;
      expect(next.property('DUE')!.value, '20261216');
      expect(next.property('DTSTART')!.value, '20261216');

      final stopped = writeTaskIcs(
        repeating.copyWith(recurrence: null),
        base: ics,
        now: DateTime.utc(2026, 12, 9),
      );
      final plain = mainTodo(IcsComponent.parse(stopped))!;
      expect(plain.property('RRULE'), isNull);
      expect(plain.property('DTSTART'), isNull);
    });

    test('with a time, DTSTART is the same moment in UTC', () {
      final ics = writeTaskIcs(
        task('t', due: today, time: const DayTime(7, 30), repeat: weekly),
        now: DateTime.utc(2026, 12, 9),
      );
      final todo = mainTodo(IcsComponent.parse(ics))!;
      expect(todo.property('DTSTART')!.value, todo.property('DUE')!.value);
    });

    test("another app's rule survives an edit of something else", () {
      const rule = 'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1';
      final base = writeTaskIcs(
        task('t', due: today, repeat: Recurrence.tryParse(rule)),
        now: DateTime.utc(2026, 12, 9),
      );
      final read = taskFromIcs(base, listId: 'a')!;
      expect(read.recurrence!.isSupported, isFalse);
      final edited = writeTaskIcs(
        read.copyWith(title: 'Miete'),
        base: base,
        now: DateTime.utc(2026, 12, 10),
      );
      expect(
        mainTodo(IcsComponent.parse(edited))!.property('RRULE')!.value,
        rule,
      );
    });

    test('a local change of the repeat wins the merge', () {
      final remote = task('t', due: today, repeat: weekly);
      final local = remote.copyWith(
        recurrence: Recurrence.preset(RepeatPreset.daily),
      );
      expect(
        mergeTask(
          remote: remote,
          local: local,
          dirty: SyncField.recurrence.bit,
        ).recurrence,
        local.recurrence,
      );
      expect(
        mergeTask(remote: remote, local: local, dirty: 0).recurrence,
        weekly,
      );
    });
  });

  test('backups keep the repeat', () {
    final source = store([task('t', due: today, repeat: weekly)]);
    final restored = TaskStore(
      lists: const [],
      tasks: const [],
      clock: () => now,
    );
    importBackup(restored, parseBackup(exportBackup(source, now: now)));
    expect(restored.taskById('t')!.recurrence, weekly);
  });

  test('a version 4 database gains repeats and keeps its tasks', () async {
    final folder = Directory.systemTemp.createTempSync('tasks_db_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/tasks.sqlite');
    var db = TaskDatabase(NativeDatabase(file));
    var persistence = await TaskPersistence.open(db);
    var s = persistence.createStore();
    final list = s.addList(name: 'Privat');
    final added = s.addTask(listId: list.id, title: 'Müll', dueDate: today);
    await persistence.flush();
    await db.close();

    db = TaskDatabase(
      NativeDatabase(
        file,
        setup: (raw) => raw
          ..execute('ALTER TABLE tasks DROP COLUMN recurrence')
          ..execute('PRAGMA user_version = 4'),
      ),
    );
    await db.close();

    db = TaskDatabase(NativeDatabase(file));
    addTearDown(db.close);
    persistence = await TaskPersistence.open(db);
    s = persistence.createStore();
    expect(s.taskById(added.id)?.title, 'Müll');

    s.updateTask(added.id, recurrence: weekly);
    await persistence.flush();
    final reopened = (await TaskPersistence.open(db)).createStore();
    expect(reopened.taskById(added.id)?.recurrence, weekly);
  });

  testWidgets('a repeat picked in the details shows in the row; ticked '
      'off, the task moves on, with undo', (tester) async {
    final store = await pumpTestApp(tester);
    final task = store.smartTasks(SmartList.today).first;
    await tester.tapAt(tester.getCenter(find.text(task.title)));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    final inspector = find.byType(TaskInspector);
    final never = find.descendant(of: inspector, matching: find.text('Nie'));
    await tester.ensureVisible(never);
    await tester.pumpAndSettle();
    await tester.tap(never);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wöchentlich').last);
    await tester.pumpAndSettle();
    final due = store.taskById(task.id)!.dueDate!;
    expect(store.taskById(task.id)!.recurrence, weekly);
    expect(
      find.descendant(
        of: find.byType(TaskRow),
        matching: find.text('Wöchentlich'),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.bySemanticsLabel('„${task.title}“ als erledigt markieren'),
    );
    await tester.pump();
    // Shown ticked for a moment, then moved on.
    expect(store.taskById(task.id)!.dueDate, due);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final moved = store.taskById(task.id)!;
    expect(moved.isCompleted, isFalse);
    expect(moved.dueDate, DateTime(due.year, due.month, due.day + 7));
    expect(find.textContaining('Wieder fällig'), findsOneWidget);

    await tester.tap(find.text('Rückgängig'));
    await tester.pumpAndSettle();
    expect(store.taskById(task.id)!.dueDate, due);
    expect(
      store
          .smartTasks(SmartList.all, includeCompleted: true)
          .where((t) => t.title == task.title),
      hasLength(1),
    );
  });
}
