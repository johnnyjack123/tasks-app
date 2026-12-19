import 'dart:async';

import 'package:flutter/foundation.dart';

import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import 'deadlines.dart';
import 'reminder_plan.dart';

/// The platform's notification service, as far as reminders need it.
abstract interface class NotificationBackend {
  /// Shows [reminder] at its time, even while the app is not running.
  Future<void> schedule(Reminder reminder);

  /// Withdraws the notification [id], whether still pending or on screen.
  Future<void> cancel(int id);

  /// Called with everything the platform should hold once the changes above
  /// are through, and at the start of each run of the app; for platforms that
  /// take the whole rather than the changes.
  Future<void> settle(Iterable<Reminder> held);
}

/// The user's reminder settings.
class ReminderSettingsController extends ChangeNotifier {
  ReminderSettingsController([
    this._settings = const ReminderSettings(allDayAt: DayTime(9, 0)),
  ]);

  ReminderSettings _settings;
  ReminderSettings get settings => _settings;
  set settings(ReminderSettings value) {
    if (value == _settings) return;
    _settings = value;
    notifyListeners();
  }
}

/// Keeps the platform's scheduled notifications in line with the tasks.
///
/// What was handed to the platform is remembered between runs ([loadState]
/// and [saveState]), so each run only sends the difference and a restart
/// does not withdraw notifications that are still on screen.
class ReminderScheduler {
  ReminderScheduler({
    required this.store,
    required this.settings,
    required this.backend,
    required this.body,
    required this.loadState,
    required this.saveState,
    this.deadlineLine,
    this.debounce = const Duration(seconds: 1),
  });

  final TaskStore store;
  final ReminderSettingsController settings;
  final NotificationBackend backend;

  /// The text under the task's title in a notification.
  final String Function(TaskList list, Task task) body;

  /// How a reminder ahead of a deadline starts; without it, deadlines in the
  /// tasks' text do not remind.
  final DeadlineLine? deadlineLine;
  final Duration debounce;

  /// Read and write what was handed to the platform, as encoded by
  /// [encodeReminderState].
  final Future<String?> Function() loadState;
  final Future<void> Function(String state) saveState;

  Timer? _timer;
  Future<void> _running = Future.value();
  Map<String, Reminder>? _state;
  bool _settled = false;

  void start() {
    store.addListener(_schedule);
    settings.addListener(_schedule);
    _running = _run();
  }

  void dispose() {
    _timer?.cancel();
    store.removeListener(_schedule);
    settings.removeListener(_schedule);
  }

  /// Brings the notifications up to date now; done when they are.
  Future<void> update() {
    _timer?.cancel();
    // One run at a time, so two never schedule the same reminder twice.
    // A failed run must not stop the ones after it.
    return _running = _running.then((_) => _run(), onError: (_) => _run());
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(debounce, update);
  }

  Future<void> _run() async {
    final state = _state ??= decodeReminderState(await loadState());
    final changes = diffReminders(
      state,
      wantedReminders(
        store,
        settings.settings,
        body: body,
        deadlineLine: deadlineLine,
      ),
      now: store.now(),
    );
    if (changes.isEmpty && _settled) return;
    try {
      for (final id in changes.cancel) {
        await backend.cancel(id);
      }
      for (final reminder in changes.schedule) {
        await backend.schedule(reminder);
      }
      await backend.settle(changes.state.values);
    } on Object catch (error, stack) {
      // Missing permission or a platform hiccup: the next run tries again,
      // since the state below stays as it was.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'reminders',
        ),
      );
      return;
    }
    _settled = true;
    if (changes.isEmpty) return;
    _state = changes.state;
    await saveState(encodeReminderState(changes.state));
  }
}
