import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/backup/backup.dart';
import 'package:todo_app/features/reminders/geofences.dart';
import 'package:todo_app/features/reminders/reminder_plan.dart';
import 'package:todo_app/features/sync/ics/ics.dart';
import 'package:todo_app/features/sync/ics/vtodo.dart';
import 'package:todo_app/features/shell/sidebar.dart';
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

  group('out of sight until the next date', () {
    test('a ticked-off task leaves every list, count and search but '
        'Scheduled until its day, then comes back', () {
      var clock = now;
      final s = TaskStore(
        lists: const [
          TaskList(
            id: 'a',
            name: 'A',
            color: ListColor.blue,
            icon: ListIcon.list,
            sortOrder: 0,
          ),
        ],
        tasks: [task('t', due: today, repeat: weekly).withFlag(true)],
        clock: () => clock,
      );
      s.setCompleted('t', true);

      final moved = s.taskById('t')!;
      expect(moved.hiddenUntilDue, isTrue);
      expect(s.isWaiting(moved), isTrue);
      expect(s.visibleTaskById('t'), isNull);
      expect(s.childrenOf('a', includeCompleted: true).map((t) => t.id), [
        isNot('t'),
      ]);
      expect(s.childrenByParent('a')[null]!.map((t) => t.id), [isNot('t')]);
      for (final kind in SmartList.values) {
        expect(
          s.smartTasks(kind).map((t) => t.id),
          // Scheduled lists what comes when, this too.
          kind == SmartList.scheduled ? contains('t') : isNot(contains('t')),
        );
      }
      expect(s.smartCount(SmartList.scheduled), 1);
      expect(s.search('Müll').map((t) => t.id), isNot(contains('t')));
      expect(s.openCount('a'), 0);

      // The day before it is still away; on its day it is back.
      var told = 0;
      s.addListener(() => told++);
      clock = DateTime(2026, 12, 15, 23, 59);
      s.dayMayHaveChanged();
      expect(s.visibleTaskById('t'), isNull);
      clock = DateTime(2026, 12, 16, 0, 0, 1);
      s.dayMayHaveChanged();
      s.dayMayHaveChanged();
      expect(told, 2);
      expect(s.visibleTaskById('t'), isNotNull);
      expect(s.smartTasks(SmartList.today).map((t) => t.id), ['t']);
      expect(s.openCount('a'), 1);
    });

    test('its subtasks wait with it', () {
      final s = store([
        task('t', due: today, repeat: weekly),
        task('c', parent: 't'),
      ]);
      s.setCompleted('t', true);
      expect(s.isWaiting(s.taskById('c')!), isTrue);
      expect(s.smartTasks(SmartList.all), isEmpty);
    });

    test('a date ahead chosen by hand stays in sight', () {
      final s = store([task('t', due: DateTime(2026, 12, 20), repeat: weekly)]);
      expect(s.visibleTaskById('t'), isNotNull);

      s.setCompleted('t', true);
      expect(s.visibleTaskById('t'), isNull);
      s.updateTask('t', dueDate: DateTime(2026, 12, 30));
      expect(s.taskById('t')!.hiddenUntilDue, isFalse);
      expect(s.visibleTaskById('t'), isNotNull);
    });

    test('its place counts again from its next date', () {
      final s = store([
        task(
          't',
          due: today,
          time: const DayTime(7, 0),
          repeat: weekly,
        ).copyWith(
          location: const TaskLocation(
            title: 'Post',
            latitude: 52.52,
            longitude: 13.405,
          ),
        ),
      ]);
      s.setCompleted('t', true);
      // The place reminds instead of the time, from then on.
      expect(
        wantedReminders(
          s,
          const ReminderSettings(),
          body: (list, task) => list.name,
        ),
        isEmpty,
      );
      expect(
        wantedGeofences(s, body: (list, task) => '').single.notBefore,
        DateTime(2026, 12, 16, 7),
      );
    });

    test('is written for other devices and read back', () {
      final s = store([task('t', due: today, repeat: weekly)]);
      final before = writeTaskIcs(s.taskById('t')!, now: now);
      expect(before, isNot(contains('X-TASKS-HIDDEN-UNTIL-DUE')));
      s.setCompleted('t', true);
      final ics = writeTaskIcs(s.taskById('t')!, base: before, now: now);
      expect(ics, contains('X-TASKS-HIDDEN-UNTIL-DUE:TRUE'));
      expect(taskFromIcs(ics, listId: 'a')!.hiddenUntilDue, isTrue);

      s.updateTask('t', dueDate: DateTime(2026, 12, 30));
      final shown = writeTaskIcs(s.taskById('t')!, base: ics, now: now);
      expect(shown, isNot(contains('X-TASKS-HIDDEN-UNTIL-DUE')));
    });

    test('goes with the due date in a merge and into backups', () {
      final remote = task('t', due: today, repeat: weekly);
      final local = remote.copyWith(
        dueDate: DateTime(2026, 12, 16),
        hiddenUntilDue: true,
      );
      expect(
        mergeTask(
          remote: remote,
          local: local,
          dirty: SyncField.dueDate.bit,
        ).hiddenUntilDue,
        isTrue,
      );
      expect(
        mergeTask(remote: remote, local: local, dirty: 0).hiddenUntilDue,
        isFalse,
      );

      final source = store([local]);
      final restored = TaskStore(
        lists: const [],
        tasks: const [],
        clock: () => now,
      );
      importBackup(restored, parseBackup(exportBackup(source, now: now)));
      expect(restored.taskById('t')!.hiddenUntilDue, isTrue);
    });
  });

  group('left undone', () {
    final daily = Recurrence.preset(RepeatPreset.daily);

    test('a daily task moves on to today, once, instead of staying overdue '
        'since the first day it missed', () {
      final s = store([
        task(
          't',
          due: DateTime(2026, 12, 6),
          time: const DayTime(8, 0),
          repeat: daily,
        ),
      ]);
      s.catchUpRepeats();
      final moved = s.taskById('t')!;
      expect(moved.dueDate, today);
      expect(moved.dueTime, const DayTime(8, 0));
      expect(moved.recurrence, daily);
      expect(moved.isCompleted, isFalse);
      // Nothing is added for the days passed.
      expect(s.tasksOf('a'), hasLength(1));
      expect(s.smartTasks(SmartList.today).map((t) => t.id), ['t']);
    });

    test(
      'a weekly one stays overdue until its next date comes, at midnight',
      () {
        var clock = now;
        final s = TaskStore(
          lists: [store(const []).lists.single],
          // The Monday before.
          tasks: [task('t', due: DateTime(2026, 12, 7), repeat: weekly)],
          clock: () => clock,
        );
        s.catchUpRepeats();
        expect(s.taskById('t')!.dueDate, DateTime(2026, 12, 7));

        clock = DateTime(2026, 12, 14, 0, 0, 1);
        s.dayMayHaveChanged();
        expect(s.taskById('t')!.dueDate, DateTime(2026, 12, 14));
      },
    );

    test('COUNT goes down by the dates passed; an ended series keeps its '
        'last date', () {
      final s = store([
        task(
          't',
          due: DateTime(2026, 12, 5),
          repeat: Recurrence.tryParse('FREQ=DAILY;COUNT=3'),
        ),
      ]);
      s.catchUpRepeats();
      final moved = s.taskById('t')!;
      // The 5th, 6th and 7th: the 7th is the last.
      expect(moved.dueDate, DateTime(2026, 12, 7));
      expect(moved.recurrence!.rule, 'FREQ=DAILY;COUNT=1');
    });

    test('leaves done, plain and waiting tasks alone', () {
      final s = store([
        task(
          'done',
          due: DateTime(2026, 12, 6),
          repeat: daily,
        ).copyWith(completedAt: DateTime(2026, 12, 6, 8)),
        task('plain', due: DateTime(2026, 12, 6)),
        task('ahead', due: today, repeat: weekly),
      ]);
      s.setCompleted('ahead', true);
      final before = {for (final t in s.tasksOf('a')) t.id: t};
      s.catchUpRepeats();
      expect({for (final t in s.tasksOf('a')) t.id: t}, before);
    });

    test('the store catches up as it is opened', () async {
      final db = TaskDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final first = await TaskPersistence.open(db, clock: () => now);
      final s = first.createStore();
      s.addList(name: 'A', color: ListColor.blue);
      final listId = s.lists.single.id;
      final t = s.addTask(listId: listId, title: 'Vitamine');
      s.updateTask(t.id, dueDate: DateTime(2026, 12, 6), recurrence: daily);
      await first.flush();

      final reopened = await TaskPersistence.open(db, clock: () => now);
      expect(reopened.createStore().taskById(t.id)!.dueDate, today);
      // The move is written back, before the database closes.
      await reopened.flush();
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

    test('a date moved on elsewhere wins over catching up here', () {
      // The phone ticked today's occurrence off: due tomorrow, hidden.
      final remote = task(
        't',
        due: today.add(const Duration(days: 1)),
        repeat: Recurrence.preset(RepeatPreset.daily),
      ).copyWith(hiddenUntilDue: true);
      // The PC, off overnight, moved its copy from yesterday to today.
      final local = remote.copyWith(dueDate: today, hiddenUntilDue: false);
      final merged = mergeTask(
        remote: remote,
        local: local,
        dirty: SyncField.dueDate.bit,
      );
      expect(merged.dueDate, remote.dueDate);
      expect(merged.hiddenUntilDue, isTrue);

      // Postponed here past the server's date, it stays postponed.
      final later = remote.copyWith(
        dueDate: today.add(const Duration(days: 7)),
      );
      expect(
        mergeTask(
          remote: remote,
          local: later,
          dirty: SyncField.dueDate.bit,
        ).dueDate,
        later.dueDate,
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
    var s = persistence.createStore(clock: () => now);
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
    s = persistence.createStore(clock: () => now);
    expect(s.taskById(added.id)?.title, 'Müll');

    s.updateTask(added.id, recurrence: weekly);
    await persistence.flush();
    final reopened = (await TaskPersistence.open(
      db,
    )).createStore(clock: () => now);
    expect(reopened.taskById(added.id)?.recurrence, weekly);
  });

  test('a version 5 database learns to hide repeating tasks', () async {
    final folder = Directory.systemTemp.createTempSync('tasks_db_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/tasks.sqlite');
    var db = TaskDatabase(NativeDatabase(file));
    var persistence = await TaskPersistence.open(db);
    var s = persistence.createStore(clock: () => now);
    final list = s.addList(name: 'Privat');
    final added = s.addTask(listId: list.id, title: 'Müll', dueDate: today);
    s.updateTask(added.id, recurrence: weekly);
    await persistence.flush();
    await db.close();

    db = TaskDatabase(
      NativeDatabase(
        file,
        setup: (raw) => raw
          ..execute('ALTER TABLE tasks DROP COLUMN hidden_until_due')
          ..execute('PRAGMA user_version = 5'),
      ),
    );
    await db.close();

    db = TaskDatabase(NativeDatabase(file));
    addTearDown(db.close);
    persistence = await TaskPersistence.open(db);
    s = persistence.createStore(clock: () => now);
    expect(s.taskById(added.id)?.recurrence, weekly);

    s.setCompleted(added.id, true);
    await persistence.flush();
    final reopened = (await TaskPersistence.open(
      db,
    )).createStore(clock: () => now);
    expect(reopened.taskById(added.id)?.hiddenUntilDue, isTrue);
  });

  testWidgets('a repeat picked in the details shows in the row; ticked '
      'off, the task moves on out of sight, with undo', (tester) async {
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
    // Gone from the list with its details, until the next date.
    expect(
      find.descendant(
        of: find.byType(TaskRow),
        matching: find.text(task.title),
      ),
      findsNothing,
    );
    expect(inspector, findsNothing);

    await tester.tap(find.text('Rückgängig'));
    await tester.pumpAndSettle();
    expect(store.taskById(task.id)!.dueDate, due);
    expect(
      find.descendant(
        of: find.byType(TaskRow),
        matching: find.text(task.title),
      ),
      findsOneWidget,
    );
    expect(
      store
          .smartTasks(SmartList.all, includeCompleted: true)
          .where((t) => t.title == task.title),
      hasLength(1),
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a tick still showing when its list is left counts, '
      'without a rebuild while the list is taken down', (tester) async {
    final store = await pumpTestApp(tester);
    final task = store.smartTasks(SmartList.today).first;
    store.updateTask(task.id, recurrence: weekly);
    final due = store.taskById(task.id)!.dueDate!;
    await tapSidebar(tester, store.listById(task.listId)!.name);

    await tester.tap(
      find.bySemanticsLabel('„${task.title}“ als erledigt markieren'),
    );
    await tester.pump();
    expect(store.taskById(task.id)!.dueDate, due);
    // To another list before it moves on; the list it was in goes once
    // its exit is over, well before the tick would move it on.
    await tester.tap(
      find.descendant(of: find.byType(Sidebar), matching: find.text('Geplant')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(store.taskById(task.id)!.dueDate, isNot(due));
    expect(store.taskById(task.id)!.isCompleted, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a ticked-off task waits in Scheduled at its next date, '
      'with its details, while its list leaves it out', (tester) async {
    final store = await pumpTestApp(tester);
    final task = store.smartTasks(SmartList.today).first;
    store.updateTask(task.id, recurrence: weekly);
    store.setCompleted(task.id, true);
    final next = store.taskById(task.id)!.dueDate!;
    expect(next.isAfter(store.today), isTrue);

    Finder row() => find.ancestor(
      of: find.text(task.title),
      matching: find.byType(TaskRow),
    );
    await tapSidebar(tester, 'Geplant');
    expect(row(), findsOneWidget);
    await tester.tapAt(tester.getRect(row()).center);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byType(TaskInspector), findsOneWidget);

    await tapSidebar(tester, store.listById(task.listId)!.name);
    expect(row(), findsNothing);
    expect(find.byType(TaskInspector), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
