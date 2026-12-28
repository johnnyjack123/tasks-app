import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/reminders/geofences.dart';
import 'package:todo_app/features/reminders/reminder_plan.dart';
import 'package:todo_app/features/reminders/reminder_scheduler.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

void main() {
  var now = DateTime(2026, 12, 10, 9);
  late TaskStore store;

  const list = TaskList(
    id: 'l',
    name: 'Privat',
    color: ListColor.blue,
    icon: ListIcon.house,
    sortOrder: 0,
  );

  setUp(() {
    now = DateTime(2026, 12, 10, 9);
    store = TaskStore(lists: const [list], tasks: const [], clock: () => now);
  });

  String body(TaskList list, Task task) => list.name;

  List<Reminder> wanted([ReminderSettings? settings]) => wantedReminders(
    store,
    settings ?? const ReminderSettings(allDayAt: DayTime(9, 0)),
    body: body,
  );

  Task add(String title, {DateTime? due, DayTime? time}) {
    final task = store.addTask(listId: 'l', title: title);
    store.updateTask(task.id, dueDate: due, dueTime: time);
    return store.taskById(task.id)!;
  }

  test('timed tasks remind at their time, the others at the all-day time', () {
    add('Call', due: DateTime(2026, 12, 11), time: const DayTime(14, 30));
    add('Shop', due: DateTime(2026, 12, 12));
    add('Someday');
    final done = add('Done', due: DateTime(2026, 12, 11));
    store.setCompleted(done.id, true);

    expect(wanted().map((r) => (r.title, r.at, r.body)), [
      ('Call', DateTime(2026, 12, 11, 14, 30), 'Privat'),
      ('Shop', DateTime(2026, 12, 12, 9), 'Privat'),
    ]);
    expect(wanted(const ReminderSettings()).map((r) => r.title), ['Call']);
    expect(wanted(const ReminderSettings(enabled: false)), isEmpty);
  });

  test('ids are stable, positive and 31-bit', () {
    final id = notificationId('google-task-abc');
    expect(id, notificationId('google-task-abc'));
    expect(id, isNot(notificationId('google-task-abd')));
    for (final taskId in ['', 'x', 'a-very-long-id-' * 10]) {
      expect(notificationId(taskId), inInclusiveRange(0, 0x7fffffff));
    }
  });

  group('diff', () {
    test('schedules new ones and leaves unchanged ones alone', () {
      add('Call', due: DateTime(2026, 12, 11), time: const DayTime(14, 30));
      final first = diffReminders({}, wanted(), now: now);
      expect(first.schedule.map((r) => r.title), ['Call']);
      expect(first.cancel, isEmpty);

      final again = diffReminders(first.state, wanted(), now: now);
      expect(again.isEmpty, isTrue);
      expect(again.state, first.state);
    });

    test('a changed time replaces the reminder, a completed task '
        'withdraws it', () {
      final task = add(
        'Call',
        due: DateTime(2026, 12, 11),
        time: const DayTime(14, 30),
      );
      final state = diffReminders({}, wanted(), now: now).state;

      store.updateTask(task.id, dueTime: const DayTime(16, 0));
      final moved = diffReminders(state, wanted(), now: now);
      expect(moved.cancel, [notificationId(task.id)]);
      expect(moved.schedule.single.at, DateTime(2026, 12, 11, 16));

      store.setCompleted(task.id, true);
      final done = diffReminders(moved.state, wanted(), now: now);
      expect(done.cancel, [notificationId(task.id)]);
      expect(done.schedule, isEmpty);
      expect(done.state, isEmpty);
    });

    test('a reminder that went off stays on screen until its task is done', () {
      final task = add(
        'Call',
        due: DateTime(2026, 12, 10),
        time: const DayTime(10, 0),
      );
      final state = diffReminders({}, wanted(), now: now).state;

      now = DateTime(2026, 12, 10, 11);
      final later = diffReminders(state, wanted(), now: now);
      expect(later.isEmpty, isTrue);
      expect(later.state.keys, [task.id]);

      store.setCompleted(task.id, true);
      expect(diffReminders(later.state, wanted(), now: now).cancel, [
        notificationId(task.id),
      ]);
    });

    test('a repeating task left undone reminds again at its next date, '
        'replacing the notification on screen instead of adding one', () {
      final task = add(
        'Vitamine',
        due: DateTime(2026, 12, 10),
        time: const DayTime(10, 0),
      );
      store.updateTask(
        task.id,
        recurrence: Recurrence.preset(RepeatPreset.daily),
      );
      final id = notificationId(task.id);
      final first = diffReminders({}, wanted(), now: now);
      expect(first.schedule.single.at, DateTime(2026, 12, 10, 10));

      // It went off, and the task was not done: tomorrow's is scheduled
      // under the same id, and today's stays up until then.
      now = DateTime(2026, 12, 10, 11);
      final undone = diffReminders(first.state, wanted(), now: now);
      expect(undone.cancel, isEmpty);
      expect(undone.schedule.single.at, DateTime(2026, 12, 11, 10));
      expect(undone.schedule.single.follows, isTrue);
      expect(undone.schedule.single.id, id);

      // At midnight the task itself moves on to it, and the notification
      // on screen stays up, the one scheduled with it.
      now = DateTime(2026, 12, 11, 0, 0, 5);
      store.dayMayHaveChanged();
      expect(store.taskById(task.id)!.dueDate, DateTime(2026, 12, 11));
      final midnight = diffReminders(undone.state, wanted(), now: now);
      expect(midnight.isEmpty, isTrue);

      // Once it went off, the plan holds.
      now = DateTime(2026, 12, 11, 10, 30);
      final again = diffReminders(midnight.state, wanted(), now: now);
      expect(again.cancel, isEmpty);
      expect(again.schedule.single.at, DateTime(2026, 12, 12, 10));

      // Ticked off, the notification on screen goes.
      store.setCompleted(task.id, true);
      final done = diffReminders(again.state, wanted(), now: now);
      expect(done.cancel, [id]);
      expect(done.schedule.single.follows, isFalse);
      expect(
        decodeReminderState(encodeReminderState(again.state)),
        again.state,
      );
    });

    test('past reminders are never scheduled', () {
      add('Missed', due: DateTime(2026, 12, 10), time: const DayTime(8, 0));
      expect(diffReminders({}, wanted(), now: now).isEmpty, isTrue);
    });

    test('only the soonest are scheduled; the rest follow later', () {
      for (var day = 1; day <= 5; day++) {
        add('Day $day', due: DateTime(2026, 12, 10 + day));
      }
      final first = diffReminders({}, wanted(), now: now, limit: 2);
      expect(first.schedule.map((r) => r.title), ['Day 1', 'Day 2']);

      now = DateTime(2026, 12, 11, 10);
      final next = diffReminders(first.state, wanted(), now: now, limit: 2);
      expect(next.schedule.map((r) => r.title), ['Day 3']);
      expect(next.cancel, isEmpty);
    });

    test('the state survives a round trip and junk reads as empty', () {
      add('Call', due: DateTime(2026, 12, 11), time: const DayTime(14, 30));
      final state = diffReminders({}, wanted(), now: now).state;
      expect(decodeReminderState(encodeReminderState(state)), state);
      expect(decodeReminderState('{nope'), isEmpty);
      expect(decodeReminderState(null), isEmpty);
    });
  });

  test('the scheduler sends only differences and remembers them', () async {
    final backend = _RecordingBackend();
    String? saved;
    final settings = ReminderSettingsController();
    ReminderScheduler scheduler() => ReminderScheduler(
      store: store,
      settings: settings,
      backend: backend,
      body: body,
      loadState: () async => saved,
      saveState: (state) async => saved = state,
      debounce: Duration.zero,
    );

    add('Call', due: DateTime(2026, 12, 11), time: const DayTime(14, 30));
    await scheduler().update();
    expect(backend.log, ['schedule Call']);
    expect(backend.settled, {'Call'});

    // A restart: nothing to do.
    backend.log.clear();
    backend.settled = null;
    await scheduler().update();
    expect(backend.log, isEmpty);
    // Told the whole all the same, in case the platform lost it.
    expect(backend.settled, {'Call'});

    settings.settings = const ReminderSettings(enabled: false);
    await scheduler().update();
    expect(backend.log, [startsWith('cancel ')]);
    expect(backend.settled, isEmpty);
  });
  group('a task with a place', () {
    const shop = TaskLocation(title: 'Markt', latitude: 51, longitude: 13.7);

    test('reminds there instead of at its time, from its time on', () {
      final timed = add(
        'Milch',
        due: DateTime(2026, 12, 11),
        time: const DayTime(18, 0),
      );
      final dated = add('Brot', due: DateTime(2026, 12, 12));
      final undated = add('Eier');
      for (final task in [timed, dated, undated]) {
        store.updateTask(task.id, location: shop);
      }
      add('Anrufen', due: DateTime(2026, 12, 11), time: const DayTime(9, 30));

      expect(wanted().map((r) => r.title), ['Anrufen']);
      final fences = {
        for (final fence in wantedGeofences(store, body: body))
          fence.title: fence.toJson()['notBefore'],
      };
      expect(fences, {
        'Milch': DateTime(2026, 12, 11, 18).millisecondsSinceEpoch,
        // A date alone counts from the start of its day.
        'Brot': DateTime(2026, 12, 12).millisecondsSinceEpoch,
        // Without a date the place counts at once.
        'Eier': null,
      });
    });

    test('a place Android would refuse is left out, a radius it would '
        'refuse replaced', () {
      final off = add('Nirgends');
      store.updateTask(
        off.id,
        location: const TaskLocation(title: 'X', latitude: 95, longitude: 13),
      );
      final zero = add('Null');
      store.updateTask(
        zero.id,
        location: const TaskLocation(
          title: 'Y',
          latitude: 51,
          longitude: 13,
          radius: double.nan,
        ),
      );
      final [fence] = wantedGeofences(store, body: body);
      expect(fence.title, 'Null');
      // NaN would also break the JSON for Android.
      expect(jsonEncode(fence.toJson()), contains('"radius":150.0'));
    });

    test('a repeating one counts from its next date once ticked off', () {
      final task = add(
        'Müll',
        due: DateTime(2026, 12, 10),
        time: const DayTime(19, 0),
      );
      store.updateTask(
        task.id,
        location: shop,
        recurrence: Recurrence.preset(RepeatPreset.weekly),
      );
      expect(
        placeCountsFrom(store.taskById(task.id)!),
        DateTime(2026, 12, 10, 19),
      );
      store.setCompleted(task.id, true);
      expect(store.isWaiting(store.taskById(task.id)!), isTrue);
      // Out of sight until then; Android holds the place back as long.
      expect(
        wantedGeofences(store, body: body).single.notBefore,
        DateTime(2026, 12, 17, 19),
      );
    });
  });
}

class _RecordingBackend implements NotificationBackend {
  final log = <String>[];
  Set<String>? settled;

  @override
  Future<void> schedule(Reminder reminder) async =>
      log.add('schedule ${reminder.title}');

  @override
  Future<void> cancel(int id) async => log.add('cancel $id');

  @override
  Future<void> settle(Iterable<Reminder> held) async =>
      settled = {for (final reminder in held) reminder.title};
}
