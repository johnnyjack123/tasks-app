import 'dart:convert';

import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';

/// A notification due at [at] for the open task [taskId].
class Reminder {
  const Reminder({
    required this.taskId,
    required this.at,
    required this.title,
    required this.body,
    this.follows = false,
  });

  factory Reminder.fromJson(Map<String, Object?> json) => Reminder(
    taskId: json['task'] as String,
    at: DateTime.fromMillisecondsSinceEpoch(json['at'] as int),
    title: json['title'] as String,
    body: json['body'] as String,
    follows: json['follows'] == true,
  );

  final String taskId;
  final DateTime at;
  final String title;
  final String body;

  /// The next date of a repeating task whose last reminder went off with
  /// the task left undone: the notification still shown stays up until this
  /// one replaces it, so the task never shows two.
  final bool follows;

  /// The id the platform knows this notification by: stable per task, so a
  /// changed reminder replaces its predecessor.
  int get id => notificationId(taskId);

  Map<String, Object?> toJson() => {
    'task': taskId,
    'at': at.millisecondsSinceEpoch,
    'title': title,
    'body': body,
    if (follows) 'follows': true,
  };

  @override
  bool operator ==(Object other) =>
      other is Reminder &&
      other.taskId == taskId &&
      other.at == at &&
      other.title == title &&
      other.body == body &&
      other.follows == follows;

  @override
  int get hashCode => Object.hash(taskId, at, title, body, follows);
}

/// A positive 31-bit FNV-1a hash of [taskId]: Android takes a signed 32-bit
/// notification id, Windows a string tag of at most 16 characters.
int notificationId(String taskId) {
  var hash = 0x811c9dc5;
  for (final unit in utf8.encode(taskId)) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

/// When and how to remind of due tasks.
class ReminderSettings {
  const ReminderSettings({this.enabled = true, this.allDayAt});

  final bool enabled;

  /// When tasks with a date but no time remind on their day; never if null.
  final DayTime? allDayAt;
}

/// The reminders [store] calls for: one per open task with a due date, at
/// its time of day or, without one, at [ReminderSettings.allDayAt].
///
/// A task with a place reminds there instead, from its time on
/// (`wantedGeofences`): its date only says when the place starts to count.
///
/// A repeating task whose reminder went off, done or not, reminds again at
/// its next date ([Reminder.follows]): left undone, it is not repeated
/// beside the old notification but brings that one up to date, also while
/// the app is closed.
///
/// Includes reminders already past, so [diffReminders] can tell a shown
/// notification from a dropped one; sorted by time.
List<Reminder> wantedReminders(
  TaskStore store,
  ReminderSettings settings, {
  required String Function(TaskList list, Task task) body,
}) {
  if (!settings.enabled) return const [];
  final allDayAt = settings.allDayAt;
  final now = store.now();
  final wanted = <Reminder>[];
  // Waiting repeating tasks too: they come back on the day they remind.
  for (final task in store.smartTasks(
    SmartList.scheduled,
    includeWaiting: true,
  )) {
    if (task.location != null) continue;
    DateTime? on(DateTime day) => (task.dueTime ?? allDayAt)?.on(day);
    var at = on(task.dueDate!);
    if (at == null) continue;
    var follows = false;
    if (task.repeats && !at.isAfter(now)) {
      for (final day in task.recurrence!.datesAfter(task.dueDate!)) {
        final next = on(day)!;
        if (next.isAfter(now)) {
          at = next;
          follows = true;
          break;
        }
      }
    }
    wanted.add(
      Reminder(
        taskId: task.id,
        at: at!,
        title: task.title,
        body: body(store.listById(task.listId)!, task),
        follows: follows,
      ),
    );
  }
  wanted.sort((a, b) => a.at.compareTo(b.at));
  return wanted;
}

/// What to tell the platform so its notifications match [wanted].
class ReminderChanges {
  const ReminderChanges({
    required this.cancel,
    required this.schedule,
    required this.state,
  });

  /// Ids to withdraw, scheduled or already shown.
  final List<int> cancel;
  final List<Reminder> schedule;

  /// What the platform holds afterwards, to pass to the next diff.
  final Map<String, Reminder> state;

  bool get isEmpty => cancel.isEmpty && schedule.isEmpty;
}

/// Compares what the platform holds ([state], from the last run) with what
/// the tasks call for now.
///
/// A reminder that already went off stays as it is while its task is
/// open and unchanged: its notification is still on screen or in the
/// notification centre, also while the task's next date is scheduled to
/// replace it ([Reminder.follows]). Once the task is completed, deleted or
/// moved to another time, the notification is withdrawn. Only the [limit] soonest
/// future reminders are scheduled, since platforms cap how many an app may
/// hold (Android 500 alarms, iOS 64 notifications); later ones follow as
/// earlier ones pass.
ReminderChanges diffReminders(
  Map<String, Reminder> state,
  List<Reminder> wanted, {
  required DateTime now,
  int limit = 60,
}) {
  final upcoming = [
    for (final reminder in wanted)
      if (reminder.at.isAfter(now)) reminder,
  ].take(limit).toList();
  final wantedById = {for (final r in wanted) r.taskId: r};
  final next = <String, Reminder>{};
  final cancel = <int>[];
  final schedule = <Reminder>[];

  for (final held in state.values) {
    final still = wantedById[held.taskId];
    final shown = !held.at.isAfter(now);
    if (still == held && shown) {
      next[held.taskId] = held;
    } else if (shown &&
        still != null &&
        still.follows &&
        upcoming.contains(still)) {
      // Stays on screen until the next date, scheduled below under the
      // same id, replaces it.
    } else if (still != held || !upcoming.contains(held)) {
      cancel.add(held.id);
    }
  }
  for (final reminder in upcoming) {
    if (state[reminder.taskId] == reminder) {
      next[reminder.taskId] = reminder;
    } else {
      schedule.add(reminder);
      next[reminder.taskId] = reminder;
    }
  }
  return ReminderChanges(cancel: cancel, schedule: schedule, state: next);
}

String encodeReminderState(Map<String, Reminder> state) =>
    jsonEncode([for (final reminder in state.values) reminder.toJson()]);

Map<String, Reminder> decodeReminderState(String? text) {
  if (text == null || text.isEmpty) return {};
  try {
    final items = jsonDecode(text) as List<Object?>;
    return {
      for (final item in items.cast<Map<String, Object?>>())
        item['task'] as String: Reminder.fromJson(item),
    };
  } on Object {
    // A corrupt record only means reminders get scheduled afresh.
    return {};
  }
}

/// The line under the title: the list, and the first line of the notes.
String reminderBody(TaskList list, Task task) {
  final notes = task.notes.trim();
  if (notes.isEmpty) return list.name;
  return '${list.name} · ${notes.split('\n').first.trim()}';
}
