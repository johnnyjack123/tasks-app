import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../features/reminders/reminder_plan.dart';
import '../features/reminders/reminder_scheduler.dart';
import '../features/reminders/reminder_settings_section.dart';

/// The app's identity towards Windows' notification centre. Changing it
/// orphans notifications scheduled under the old one.
const _windowsAppId = 'dev.todoapp.Tasks';

/// Identifies the COM class Windows starts the app through when a
/// notification is clicked while the app is closed. The runner registers
/// the executable for it (windows/runner/main.cpp); keep both in step.
const _windowsActivatorGuid = '6f0f4c4b-3d5e-4a8f-9b0e-2c1d7a5e8b91';

const _androidChannel = AndroidNotificationDetails(
  'reminders',
  'Reminders',
  channelDescription: 'Due tasks',
  importance: Importance.high,
  priority: Priority.high,
  category: AndroidNotificationCategory.reminder,
);

/// Reminders through the system's notifications: scheduled toasts on
/// Windows, exact alarms on Android. Both fire while the app is closed.
class SystemNotifications implements NotificationBackend {
  SystemNotifications._(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;

  /// Null where reminders are not supported.
  static Future<SystemNotifications?> initialize({
    void Function(String taskId)? onOpen,
  }) async {
    if (kIsWeb) return null;
    if (defaultTargetPlatform != TargetPlatform.windows &&
        defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    final plugin = FlutterLocalNotificationsPlugin();
    final ready = await plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        windows: WindowsInitializationSettings(
          appName: 'Tasks',
          appUserModelId: _windowsAppId,
          guid: _windowsActivatorGuid,
          iconPath: _windowsIcon(),
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        final taskId = response.payload;
        if (taskId != null && taskId.isNotEmpty) onOpen?.call(taskId);
      },
    );
    return ready == true ? SystemNotifications._(plugin) : null;
  }

  @override
  Future<void> schedule(Reminder reminder) async {
    // The plugin refuses past times; this one passed since it was planned.
    if (!reminder.at.isAfter(DateTime.now())) return;
    // Windows keeps a second scheduled toast under the same id instead of
    // replacing the first.
    await _plugin.cancel(id: reminder.id);
    await _plugin.zonedSchedule(
      id: reminder.id,
      title: reminder.title,
      body: reminder.body,
      // An instant, not a wall-clock time: the reminder is recomputed in
      // local time on every run, so UTC spares loading the time zone data.
      scheduledDate: tz.TZDateTime.from(reminder.at.toUtc(), tz.UTC),
      notificationDetails: const NotificationDetails(
        android: _androidChannel,
        windows: WindowsNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: reminder.taskId,
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  /// The task a notification opened the app with, if it did.
  Future<String?> launchTaskId() async {
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp != true) return null;
    return launch?.notificationResponse?.payload;
  }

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
/// by the build (windows/CMakeLists.txt).
String? _windowsIcon() {
  final icon = File(
    '${File(Platform.resolvedExecutable).parent.path}\\app_icon.ico',
  );
  return icon.existsSync() ? icon.path : null;
}

class _AndroidPermission extends NotificationPermission {
  _AndroidPermission(this._android) {
    _refresh();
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
