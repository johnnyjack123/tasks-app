import '../settings/app_settings_store.dart';
import '../tasks/data/task_database.dart';
import '../tasks/data/task_persistence.dart';
import '../tasks/data/task_store.dart';
import 'reminder_plan.dart';
import 'reminder_scheduler.dart';

/// Ticks off [taskId] for the button of its reminder, unless that already
/// happened. A repeating task ticked off in the app meanwhile waits for its
/// next date, and the old reminder's button must not tick that one off too.
///
/// Returns whether anything changed.
bool completeFromReminder(TaskStore store, String taskId) {
  final task = store.taskById(taskId);
  if (task == null || task.isCompleted || store.isWaiting(task)) return false;
  store.setCompleted(taskId, true);
  return true;
}

/// Ticks off what reminder buttons ask for in the app, holding the asks
/// that come before its tasks are loaded.
class ReminderTicks {
  TaskStore? _store;
  final _pending = <String>[];

  void complete(String taskId) {
    final store = _store;
    store == null ? _pending.add(taskId) : completeFromReminder(store, taskId);
  }

  void attach(TaskStore store) {
    _store = store;
    for (final taskId in _pending) {
      completeFromReminder(store, taskId);
    }
    _pending.clear();
  }
}

/// [completeFromReminder] while the app is closed (Android runs reminder
/// buttons in an engine of its own): loads the tasks, ticks the one off,
/// brings the reminders up to date, so a repeating task reminds again on
/// its next date, and writes everything back.
///
/// The caller holds the database alone (`DatabaseLease`).
Future<void> completeFromReminderInBackground({
  required TaskDatabase db,
  required String taskId,
  required Future<NotificationBackend?> Function() notifications,
}) async {
  final persistence = await TaskPersistence.open(db);
  final store = persistence.createStore();
  if (completeFromReminder(store, taskId)) {
    final settings = AppSettingsStore(db);
    final values = await settings.load();
    final backend = await notifications();
    if (backend != null) {
      await ReminderScheduler(
        store: store,
        settings: ReminderSettingsController(reminderSettingsFrom(values)),
        backend: backend,
        body: reminderBody,
        loadState: () async => values[reminderStateKey],
        saveState: (state) => settings.save({reminderStateKey: state}),
      ).update();
    }
  }
  await persistence.flush();
}
