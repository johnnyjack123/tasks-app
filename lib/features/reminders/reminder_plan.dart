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
  });

  factory Reminder.fromJson(Map<String, Object?> json) => Reminder(
    taskId: json['task'] as String,
    at: DateTime.fromMillisecondsSinceEpoch(json['at'] as int),
    title: json['title'] as String,
    body: json['body'] as String,
  );

  final String taskId;
  final DateTime at;
  final String title;
  final String body;

  /// The id the platform knows this notification by: stable per task, so a
  /// changed reminder replaces its predecessor.
  int get id => notificationId(taskId);

  Map<String, Object?> toJson() => {
    'task': taskId,
    'at': at.millisecondsSinceEpoch,
    'title': title,
    'body': body,
  };

  @override
  bool operator ==(Object other) =>
      other is Reminder &&
      other.taskId == taskId &&
      other.at == at &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(taskId, at, title, body);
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
/// Includes reminders already past, so [diffReminders] can tell a shown
/// notification from a dropped one; sorted by time.
List<Reminder> wantedReminders(
  TaskStore store,
  ReminderSettings settings, {
  required String Function(TaskList list, Task task) body,
}) {
  if (!settings.enabled) return const [];
  final allDayAt = settings.allDayAt;
  final wanted = <Reminder>[];
  // Waiting repeating tasks too: they come back on the day they remind.
  for (final task in store.smartTasks(
    SmartList.scheduled,
    includeWaiting: true,
  )) {
    final at = task.dueTime == null ? allDayAt?.on(task.dueDate!) : task.dueAt;
    if (at == null) continue;
    wanted.add(
      Reminder(
        taskId: task.id,
        at: at,
        title: task.title,
        body: body(store.listById(task.listId)!, task),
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
/// notification centre. Once the task is completed, deleted or moved to
/// another time, the notification is withdrawn. Only the [limit] soonest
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
