import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:fsguard/fsguard.dart' show FsGuardError;
import 'package:path/path.dart' as p;
import 'package:timezone/timezone.dart' as tz;

import '../features/reminders/reminder_plan.dart';
import '../features/reminders/reminder_scheduler.dart';
import '../features/reminders/reminder_settings_section.dart';
import 'app_files.dart' show readingOnly;

/// The app's identity towards Windows' notification centre. Changing it
/// orphans notifications scheduled under the old one.
const _windowsAppId = 'dev.todoapp.Tasks';

/// Identifies the COM class Windows starts the app through when a
/// notification is clicked while the app is closed. The runner registers
/// the executable for it (windows/runner/main.cpp); keep both in step.
const _windowsActivatorGuid = '6f0f4c4b-3d5e-4a8f-9b0e-2c1d7a5e8b91';

/// The button on a reminder that ticks its task off. Android reports it
/// as the action id; Windows hands back the button's arguments, which carry
/// the task as `complete:<task id>`.
const reminderCompleteAction = 'complete';

/// What a tap on a reminder asks for: open its task, or tick it off.
typedef ReminderResponse = ({String taskId, bool complete});

/// Reads what a tap on a reminder asks for; null for anything else.
ReminderResponse? readReminderResponse(NotificationResponse response) {
  final payload = response.payload;
  if (payload == null || payload.isEmpty) return null;
  const prefix = '$reminderCompleteAction:';
  if (payload.startsWith(prefix)) {
    return (taskId: payload.substring(prefix.length), complete: true);
  }
  return (
    taskId: payload,
    complete: response.actionId == reminderCompleteAction,
  );
}

/// Reminders through the system's notifications: scheduled toasts on
/// Windows, exact alarms on Android. Both fire while the app is closed.
class SystemNotifications implements NotificationBackend {
  SystemNotifications._(this._plugin, this._completeLabel);

  final FlutterLocalNotificationsPlugin _plugin;
  final String Function() _completeLabel;

  /// Null where reminders are not supported.
  ///
  /// A tap on a reminder calls [onOpen]; its button calls [onComplete] where
  /// the app runs (always on Windows), and [onBackground] on Android, which
  /// handles the button in an engine of its own without opening the app.
  /// [onBackground] must be a top-level function marked
  /// `@pragma('vm:entry-point')`.
  static Future<SystemNotifications?> initialize({
    void Function(String taskId)? onOpen,
    void Function(String taskId)? onComplete,
    void Function(NotificationResponse response)? onBackground,
    required String Function() completeLabel,
  }) async {
    if (kIsWeb) return null;
    if (defaultTargetPlatform != TargetPlatform.windows &&
        defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    final plugin = FlutterLocalNotificationsPlugin();
    final ready = await plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings(
          '@drawable/ic_notification',
        ),
        windows: WindowsInitializationSettings(
          appName: 'Tasks',
          appUserModelId: _windowsAppId,
          guid: _windowsActivatorGuid,
          iconPath: _windowsIcon(),
        ),
      ),
      // Without handlers, as in a background run, clicks are left to the
      // app: on Windows the run would take and drop them while it runs.
      onDidReceiveNotificationResponse: onOpen == null && onComplete == null
          ? null
          : (response) {
              final read = readReminderResponse(response);
              if (read == null) return;
              read.complete
                  ? onComplete?.call(read.taskId)
                  : onOpen?.call(read.taskId);
            },
      onDidReceiveBackgroundNotificationResponse: onBackground,
    );
    return ready == true ? SystemNotifications._(plugin, completeLabel) : null;
  }

  @override
  Future<void> schedule(Reminder reminder) async {
    // The plugin refuses past times; this one passed since it was planned.
    if (!reminder.at.isAfter(DateTime.now())) return;
    // Windows' half of the plugin passes the time as a 32-bit int of
    // seconds, which wraps to 1901 after this and makes Windows throw out of
    // native code, ending the app at every start. A reminder that far off
    // is left out instead.
    if (Platform.isWindows && reminder.at.isAfter(_windowsLatest)) return;
    // Windows keeps a second scheduled toast under the same id instead of
    // replacing the first. Not before a follow-up, though: that would also
    // take down the notification on screen, which it is to replace. Its
    // diff had nothing pending under the id (Android would replace it).
    if (!reminder.follows) await _plugin.cancel(id: reminder.id);
    await _plugin.zonedSchedule(
      id: reminder.id,
      title: reminder.title,
      body: reminder.body,
      // An instant, not a wall-clock time: the reminder is recomputed in
      // local time on every run, so UTC spares loading the time zone data.
      scheduledDate: tz.TZDateTime.from(reminder.at.toUtc(), tz.UTC),
      notificationDetails: _details(reminder),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: reminder.taskId,
    );
  }

  static final _windowsLatest = DateTime.utc(2038, 1, 19, 3, 14, 7);

  NotificationDetails _details(Reminder reminder) {
    final label = _completeLabel();
    return NotificationDetails(
      android: AndroidNotificationDetails(
        'reminders',
        'Reminders',
        channelDescription: 'Due tasks',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        actions: [
          // Ticks off in the background; the plugin withdraws the
          // notification at once.
          AndroidNotificationAction(reminderCompleteAction, label),
        ],
      ),
      windows: WindowsNotificationDetails(
        actions: [
          WindowsAction(
            content: label,
            // Windows starts a closed app for it (the runner registers the
            // activator); a running one gets it without coming forward.
            arguments: '$reminderCompleteAction:${reminder.taskId}',
          ),
        ],
      ),
    );
  }

  /// Shows [reminder] at once, e.g. for a place the PC just arrived at.
  Future<void> showNow(Reminder reminder) => _plugin.show(
    id: reminder.id,
    title: reminder.title,
    body: reminder.body,
    notificationDetails: _details(reminder),
    payload: reminder.taskId,
  );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> settle(Iterable<Reminder> held) async {}

  /// What a reminder that started the app asked for, if one did.
  Future<ReminderResponse?> launchResponse() async {
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if (launch?.didNotificationLaunchApp != true || response == null) {
      return null;
    }
    return readReminderResponse(response);
  }

  /// What the reminder asked for that Windows started the closed app for
  /// ([startedByReminder]); null if it does not say within [timeout].
  ///
  /// Windows delivers the click to the running app, moments after its start.
  Future<ReminderResponse?> awaitLaunchResponse({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final waited = Stopwatch()..start();
    while (waited.elapsed < timeout) {
      final response = await launchResponse();
      if (response != null) return response;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return null;
  }

  /// Whether the command line [args] are those of a start for a clicked
  /// reminder: Windows adds `-Embedding` when it starts the class the runner
  /// registers (RegisterToastActivator in windows/runner/main.cpp).
  static bool startedByReminder(List<String> args) =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.windows &&
      args.any((arg) => arg.toLowerCase() == '-embedding');

  /// Android 13 and later ask before an app may notify.
  NotificationPermission? get permission =>
      defaultTargetPlatform == TargetPlatform.android
      ? _AndroidPermission(
          _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()!,
        )
      : null;
}

/// The icon next to the toast: the app icon, copied beside the executable
/// by the build (windows/CMakeLists.txt). Checked by a guard, as Windows
/// reads it itself.
String? _windowsIcon() {
  final icon = p.join(p.dirname(Platform.resolvedExecutable), 'app_icon.ico');
  try {
    return readingOnly(icon, (guard) {
      guard.check('read', icon);
      return icon;
    });
  } on FsGuardError {
    // Toasts without the icon, rather than no reminders at all.
    return null;
  }
}

class _AndroidPermission extends NotificationPermission {
  _AndroidPermission(this._android) {
    unawaited(_refresh());
  }

  final AndroidFlutterLocalNotificationsPlugin _android;
  bool? _granted;

  @override
  bool? get granted => _granted;

  Future<void> _refresh() async {
    final granted = await _android.areNotificationsEnabled();
    if (granted == _granted) return;
    _granted = granted;
    notifyListeners();
  }

  @override
  Future<void> request() async {
    await _android.requestNotificationsPermission();
    await _refresh();
  }
}
