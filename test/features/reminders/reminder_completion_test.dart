import 'package:drift/native.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/reminders/reminder_completion.dart';
import 'package:todo_app/features/reminders/reminder_plan.dart';
import 'package:todo_app/features/reminders/reminder_scheduler.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/platform/notifications.dart';

void main() {
  group('a tap on a reminder', () {
    NotificationResponse response({String? payload, String? actionId}) =>
        NotificationResponse(
          notificationResponseType: actionId == null
              ? NotificationResponseType.selectedNotification
              : NotificationResponseType.selectedNotificationAction,
          payload: payload,
          actionId: actionId,
        );

    test('on the notification opens its task', () {
      expect(readReminderResponse(response(payload: 't1')), (
        taskId: 't1',
        complete: false,
      ));
      // Windows hands back the payload as the action id, too.
      expect(readReminderResponse(response(payload: 't1', actionId: 't1')), (
        taskId: 't1',
        complete: false,
      ));
    });

    test('on its button ticks the task off, on Android and Windows', () {
      expect(
        readReminderResponse(
          response(payload: 't1', actionId: reminderCompleteAction),
        ),
        (taskId: 't1', complete: true),
      );
      expect(
        readReminderResponse(
          response(payload: 'complete:t1', actionId: 'complete:t1'),
        ),
        (taskId: 't1', complete: true),
      );
      expect(readReminderResponse(response()), isNull);
    });
  });

  test('Windows starts the closed app for a reminder with -Embedding', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(SystemNotifications.startedByReminder(['-Embedding']), isTrue);
    expect(SystemNotifications.startedByReminder([]), isFalse);
  });

  group('ticking off from a reminder', () {
    final today = DateTime(2026, 12, 9);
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
      clock: () => DateTime(2026, 12, 9, 10),
    );

    test('completes the task once', () {
      final s = store([
        Task(id: 't', listId: 'a', title: 'Zahnarzt', sortOrder: 0),
      ]);
      expect(completeFromReminder(s, 't'), isTrue);
      expect(s.taskById('t')!.isCompleted, isTrue);
      expect(completeFromReminder(s, 't'), isFalse);
      expect(completeFromReminder(s, 'gone'), isFalse);
    });

    test('leaves a repeating task alone that already waits for its next '
        'date', () {
      final s = store([
        Task(
          id: 't',
          listId: 'a',
          title: 'Müll',
          sortOrder: 0,
          dueDate: today,
          recurrence: Recurrence.preset(RepeatPreset.weekly),
        ),
      ]);
      expect(completeFromReminder(s, 't'), isTrue);
      final next = s.taskById('t')!.dueDate;
      // The button of the same, stale reminder once more.
      expect(completeFromReminder(s, 't'), isFalse);
      expect(s.taskById('t')!.dueDate, next);
    });

    test('a start that never shows the tasks takes the ticks itself', () {
      final ticks = ReminderTicks()
        ..complete('a')
        ..complete('b');
      expect(ticks.takePending(), ['a', 'b']);
      expect(ticks.takePending(), isEmpty);
    });

    test('ticks that come before the tasks are loaded wait for them', () {
      final s = store([
        Task(id: 't', listId: 'a', title: 'Zahnarzt', sortOrder: 0),
      ]);
      final ticks = ReminderTicks()..complete('t');
      expect(s.taskById('t')!.isCompleted, isFalse);
      ticks.attach(s);
      expect(s.taskById('t')!.isCompleted, isTrue);
    });
  });

  test('in the background, a repeating task moves on, is written back and '
      'reminds again on its next date', () async {
    final db = TaskDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var persistence = await TaskPersistence.open(db);
    var store = persistence.createStore();
    final list = store.addList(name: 'Privat');
    final task = store.addTask(
      listId: list.id,
      title: 'Müll rausbringen',
      dueDate: today,
      dueTime: const DayTime(7, 0),
    );
    store.updateTask(
      task.id,
      recurrence: Recurrence.preset(RepeatPreset.weekly),
    );
    await persistence.flush();

    final backend = _RecordingBackend();
    var ticked = 0;
    await completeFromReminderInBackground(
      db: db,
      taskId: task.id,
      notifications: () async => backend,
      afterTick: (store) async {
        ticked++;
        expect(store.isWaiting(store.taskById(task.id)!), isTrue);
      },
    );
    expect(ticked, 1);

    persistence = await TaskPersistence.open(db);
    store = persistence.createStore();
    final moved = store.taskById(task.id)!;
    final next = DateTime(today.year, today.month, today.day + 7);
    expect(moved.dueDate, next);
    expect(moved.hiddenUntilDue, isTrue);
    expect(store.tasksOf(list.id).where((t) => t.isCompleted), hasLength(1));
    expect(backend.scheduled.single.at, const DayTime(7, 0).on(next));
  });
}

class _RecordingBackend implements NotificationBackend {
  final scheduled = <Reminder>[];

  @override
  Future<void> schedule(Reminder reminder) async => scheduled.add(reminder);

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> settle(Iterable<Reminder> held) async {}
}
