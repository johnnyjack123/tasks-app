import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show NotificationResponse;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'design/design.dart';
import 'features/attachments/attachment_cleanup.dart';
import 'features/attachments/attachment_service.dart';
import 'features/attachments/file_drop.dart';
import 'features/backup/auto_backup.dart';
import 'features/google/google_client_controller.dart';
import 'features/reminders/deadlines.dart';
import 'features/reminders/geofences.dart';
import 'features/reminders/place_finder.dart';
import 'features/reminders/place_watch.dart';
import 'features/reminders/windows_places.dart';
import 'features/reminders/places_sync.dart';
import 'features/reminders/reminder_completion.dart';
import 'features/reminders/reminder_plan.dart';
import 'features/reminders/reminder_scheduler.dart';
import 'features/reminders/saved_places.dart';
import 'features/settings/app_settings_store.dart';
import 'features/settings/settings_sync.dart';
import 'features/settings/language_controller.dart';
import 'features/shell/start_failure_app.dart';
import 'features/shell/task_links.dart';
import 'features/shell/task_services.dart';
import 'features/sync/background_sync.dart';
import 'features/sync/nextcloud_account.dart';
import 'features/sync/sync_controller.dart';
import 'features/tasks/data/day_ticker.dart';
import 'features/tasks/data/sample_data.dart';
import 'features/tasks/data/task_database.dart';
import 'features/tasks/data/task_persistence.dart';
import 'features/tasks/data/task_store.dart';
import 'features/tasks/domain/models.dart';
import 'features/tasks/ui/quick_add_sheet.dart';
import 'features/tasks/ui/task_view_controller.dart';
import 'features/widget/home_widget.dart';
import 'features/widget/widget_quick_add.dart';
import 'l10n/app_localizations.dart';
import 'platform/android_background_sync.dart';
import 'platform/database_lease.dart';
import 'platform/desktop_window.dart';
import 'platform/linux_agent.dart';
import 'platform/notifications.dart';
import 'platform/secret_cipher.dart';
import 'platform/task_link_channel.dart';
import 'platform/wallpaper_backdrop.dart';

/// Starts with the built-in sample data instead of the database, for demos
/// and screenshots: `flutter run --dart-define=DEMO=true`.
const bool _demo = bool.fromEnvironment('DEMO');

Future<void> main(List<String> args) async {
  // Linux cannot start Dart anywhere but here (linux/runner/background.cc).
  if (defaultTargetPlatform == TargetPlatform.linux) {
    if (args case ['--background-sync']) return backgroundSync();
    if (args case ['--complete-task', final taskId]) {
      return _completeTask(taskId);
    }
  }
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await _startApp(args);
  } on Object catch (error, stack) {
    debugPrint('Start failed: $error\n$stack');
    await DesktopWindow.showAfterFailure();
    runApp(StartFailureApp(error: error));
  }
}

Future<void> _startApp(List<String> args) async {
  // Before the first frame, so glass panels never switch rims mid-way.
  await AppGlassShader.load();
  // Android before 15 keeps the app out from under the system bars unless
  // asked; the panes pad themselves (MediaQuery.padding).
  if (defaultTargetPlatform == TargetPlatform.android) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  final themeController = ThemeController();
  final languageController = LanguageController();
  final cipher = SecretCipher.forPlatform();
  final accountController = cipher == null ? null : AccountController();
  final googleClient = GoogleClientController();
  final reminderSettings = ReminderSettingsController();
  final savedPlaces = SavedPlacesController();
  final links = TaskLinks();

  DatabaseLease? lease;
  if (!_demo && AndroidBackgroundSync.supported) {
    await AndroidBackgroundSync.awaitIdle();
    // A reminder's button may be ticking a task off in its own engine. A
    // lease that does not come only means that one held on too long.
    lease = await DatabaseLease.acquire(app: true);
  }
  final db = _demo ? null : TaskDatabase.open();
  final settings = db == null ? null : AppSettingsStore(db);
  if (settings != null) {
    // Read once for all: nothing is saved until a controller changes.
    final stored = await settings.load();
    await settings.bindTheme(themeController, stored: stored);
    await settings.bindLanguage(languageController, stored: stored);
    if (cipher != null) {
      await settings.bindAccount(accountController!, cipher, stored: stored);
    }
    await settings.bindGoogleClient(googleClient, stored: stored);
    await settings.bindReminders(reminderSettings, stored: stored);
    await settings.bindPlaces(savedPlaces, stored: stored);
  }
  final ticks = ReminderTicks();
  final notifications = settings == null
      ? null
      : await SystemNotifications.initialize(
          onOpen: links.open,
          onComplete: ticks.complete,
          onBackground: reminderButtonInBackground,
          completeLabel: _completeLabel(languageController),
        );
  final agent = settings == null
      ? null
      : await LinuxAgent.forPlatform(
          completeLabel: _completeLabel(languageController),
        );
  final NotificationBackend? reminders = notifications ?? agent;

  if (db != null &&
      notifications != null &&
      SystemNotifications.startedByReminder(args)) {
    final asked = await notifications.awaitLaunchResponse();
    if (asked != null && asked.complete) {
      // Nobody asked for the window, which is still hidden: tick off and go.
      // Only returns if that failed; then the app opens and ticks it off.
      await _tickOffAndExit(db, ticks, notifications);
    }
  }

  final window = await DesktopWindow.initialize(
    title: appName,
    size: const Size(1100, 720),
    minimumSize: const Size(360, 480),
  );
  final wallpaper = window == null ? null : WindowsWallpaperBackdrop.create();

  final view = TaskViewController();

  TodoApp app(TaskStore store, {SyncController? sync}) => TodoApp(
    store: store,
    view: view,
    syncController: sync,
    themeController: themeController,
    languageController: languageController,
    accountController: accountController,
    googleClient: googleClient,
    reminderSettings: reminders == null ? null : reminderSettings,
    notificationPermission: notifications?.permission,
    taskLinks: links,
    windowControls: window,
    systemBackdropAvailable: wallpaper != null,
    wallpaper: wallpaper,
  );

  if (db == null || settings == null) {
    runApp(app(createSampleStore()));
    return;
  }

  final persistence = await TaskPersistence.open(db);
  final store = persistence.createStore();
  if (store.lists.isEmpty) {
    final l10n = lookupAppLocalizations(
      languageController.resolve(PlatformDispatcher.instance.locales),
    );
    store.addList(name: l10n.defaultListName, color: ListColor.blue);
  }
  await settings.bindCollapsed(view, store);
  DayTicker(store).start();
  ticks.attach(store);
  lease?.onComplete = ticks.complete;
  lease?.onAdd = (json) => QuickAddDraft.fromJson(
    jsonDecode(json) as Map<String, Object?>,
  ).addOnceTo(store);

  final attachments = AttachmentService(
    store: store,
    directory: await attachmentDirectory(),
    accounts: accountController,
  );
  final cleanup = AttachmentCleanup(
    store: store,
    loadState: () async => (await settings.load())[attachmentCleanupKey],
    saveState: (state) => settings.save({attachmentCleanupKey: state}),
    forgetCached: attachments.forgetCached,
  );

  // The demo data above never syncs; only the real database does.
  final sync = accountController == null
      ? null
      : (SyncController.forPersistence(
          accounts: accountController,
          persistence: persistence,
          // Files first, so the tasks go up with their links.
          beforeSync: attachments.uploadPendingFor,
          afterSync: (account, dav) async {
            await syncSavedPlaces(account, savedPlaces, dav: dav);
            await syncStoredSettings(
              account,
              settings,
              dav: dav,
              // What other devices changed shows at once.
              apply: (values) {
                applyThemeSettings(themeController, values);
                languageController.locale = languageFromSettings(values);
                reminderSettings.settings = reminderSettingsFrom(values);
                view.collapsed = collapsedFromSettings(values);
              },
            );
            // Last: it reads the tasks as this sync left them.
            await cleanup.runFor(account);
          },
          otherEdits: Listenable.merge([
            savedPlaces.edits,
            settings.syncedEdits,
          ]),
        )..start());
  if (accountController != null) agent?.follow(accountController);

  final backups = switch (await platformBackupFolders()) {
    final folderFor? => AutoBackup(
      store: store,
      places: savedPlaces,
      folderFor: folderFor,
    ),
    null => null,
  };
  if (backups != null) {
    await settings.bindAutoBackup(backups);
    backups.start();
  }

  final PlaceFinder? places;
  if (GeofenceScheduler.supported) {
    final geofences = places = GeofenceScheduler(
      store: store,
      body: reminderBody,
    )..start();
    if (accountController != null) {
      AndroidBackgroundSync.follow(
        accountController,
        backups: backups,
        backupsOn: () => backups?.settings.enabled ?? false,
      );
    }
    // What a background run does, for one that found the app open: its job
    // gives this process the network and keeps it from being frozen, which
    // the app's own timers do not get behind other apps.
    AndroidBackgroundSync.answerRuns(() async {
      store.dayMayHaveChanged();
      await geofences.update();
      await sync?.syncNow();
      await backups?.runIfDue();
      await persistence.flush();
    });
  } else if (WindowsPlaces.supported) {
    final watching = ValueNotifier(false);
    await settings.bindPlaceWatch(watching);
    final pc = places = WindowsPlaces(watching: watching);
    PlaceWatchTimer(
      watch: _pcPlaceWatch(store, settings, pc, () async => notifications),
      enabled: watching,
    ).start();
  } else {
    places = null;
  }
  if (TaskLinkChannel.supported) {
    final launchedFor = await TaskLinkChannel.listen(
      open: links.open,
      complete: ticks.complete,
    );
    if (launchedFor != null) links.open(launchedFor);
  }

  if (reminders != null) {
    ReminderScheduler(
      store: store,
      settings: reminderSettings,
      backend: reminders,
      body: reminderBody,
      // Read on each run, so a change of language reaches the next ones.
      deadlineLine: (days, time) => deadlineLineOf(
        lookupAppLocalizations(
          languageController.resolve(PlatformDispatcher.instance.locales),
        ),
      )(days, time),
      loadState: () async => (await settings.load())[reminderStateKey],
      saveState: (state) => settings.save({reminderStateKey: state}),
    ).start();
  }
  final launched = await notifications?.launchResponse();
  if (launched != null) {
    launched.complete
        ? ticks.complete(launched.taskId)
        : links.open(launched.taskId);
  }

  runApp(
    _FlushOnExit(
      persistence: persistence,
      child: TaskServices(
        attachments: attachments,
        places: places,
        savedPlaces: savedPlaces,
        reminders: reminders == null ? null : reminderSettings,
        backups: backups,
        child: FileDropScope(
          onDrop: attachments.addFiles,
          child: app(store, sync: sync),
        ),
      ),
    ),
  );
}

/// Ticks off what reminder buttons asked for while the app was closed, then
/// ends the process without ever showing its window. Returns if that fails,
/// with the tasks to tick off back in [ticks]: a process left behind hidden
/// would keep the app from starting.
Future<void> _tickOffAndExit(
  TaskDatabase db,
  ReminderTicks ticks,
  SystemNotifications notifications,
) async {
  // Another button may be pressed meanwhile; Windows hands it to this run.
  for (
    var asked = ticks.takePending();
    asked.isNotEmpty;
    asked = ticks.takePending()
  ) {
    try {
      for (final taskId in asked) {
        await completeFromReminderInBackground(
          db: db,
          taskId: taskId,
          notifications: () async => notifications,
        );
      }
    } on Object {
      // Ticking one off twice does nothing (completeFromReminder).
      asked.forEach(ticks.complete);
      return;
    }
  }
  await db.close();
  exit(0);
}

/// Brings what Android shows of the tasks outside the app up to date after
/// a run without the app: the watched places and the home-screen widget.
Future<void> _updateAroundAndroid(TaskDatabase db, TaskStore store) async {
  await GeofenceScheduler(store: store, body: reminderBody).update();
  final values = await AppSettingsStore(db).load();
  final theme = ThemeController();
  applyThemeSettings(theme, values);
  final language = LanguageController()..locale = languageFromSettings(values);
  await updateHomeWidget(
    store,
    locale: language.resolve(PlatformDispatcher.instance.locales),
    mode: theme.mode,
  );
}

/// Checks where the PC is for location reminders while the app is closed,
/// if the user turned that on.
Future<void> _checkPcPlaces(
  TaskDatabase db,
  TaskStore store,
  Future<NotificationBackend?> Function() notifications,
) async {
  final settings = AppSettingsStore(db);
  if ((await settings.load())[placeWatchKey] != 'true') return;
  await _pcPlaceWatch(
    store,
    settings,
    WindowsPlaces(watching: ValueNotifier(true)),
    notifications,
  ).check();
}

/// [PlaceWatch] on a PC, in the app and in the background run.
PlaceWatch _pcPlaceWatch(
  TaskStore store,
  AppSettingsStore settings,
  WindowsPlaces places,
  Future<NotificationBackend?> Function() notifications,
) => PlaceWatch(
  store: store,
  body: reminderBody,
  position: places.position,
  notify: (fence) async {
    if (await notifications() case final SystemNotifications shown) {
      await shown.showNow(
        Reminder(
          taskId: fence.taskId,
          at: DateTime.now(),
          title: fence.title,
          body: fence.body,
        ),
      );
    }
  },
  loadSides: () async => (await settings.load())[placeSidesKey],
  saveSides: (sides) => settings.save({placeSidesKey: sides}),
);

/// Where task files are kept on this device: copies waiting for their
/// upload, and downloaded files for previews.
Future<Directory> attachmentDirectory() async => Directory(
  '${(await getApplicationSupportDirectory()).path}'
  '${Platform.pathSeparator}attachments',
);

/// Entry of the background sync: Task Scheduler on Windows
/// (windows/runner/main.cpp, `--background-sync`), the agent on Linux
/// (linux/runner/agent.cc) and the job scheduler on Android
/// (BackgroundSync.kt). Syncs once without a window, then ends the
/// process or engine, so nothing stays in memory between runs.
@pragma('vm:entry-point')
Future<void> backgroundSync() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final cipher = SecretCipher.forPlatform();
  var stopped = false;
  if (AndroidBackgroundSync.supported) {
    AndroidBackgroundSync.onStop(() => stopped = true);
  }
  // Android: a reminder's button may have the database (Windows guards it
  // with a mutex in the runner). Busy for long, the run waits for the next.
  final lease = AndroidBackgroundSync.supported
      ? await DatabaseLease.acquire(timeout: const Duration(seconds: 20))
      : null;
  if (AndroidBackgroundSync.supported && lease == null) {
    await AndroidBackgroundSync.finish();
    return;
  }
  final db = TaskDatabase.open();
  var code = 0;
  try {
    if (cipher != null) {
      final label = await _completeLabelFrom(db);
      final result = await runBackgroundSync(
        db: db,
        cipher: cipher,
        notifications: () => _reminderBackend(label),
        attachmentDirectory: await attachmentDirectory(),
        beforeSync: AndroidBackgroundSync.supported
            ? (store, _) => GeofenceScheduler(
                store: store,
                body: reminderBody,
              ).takeFired()
            : WindowsPlaces.supported
            ? (store, notifications) => _checkPcPlaces(db, store, notifications)
            : null,
        afterSync: AndroidBackgroundSync.supported
            ? (store) => _updateAroundAndroid(db, store)
            : null,
        backupFolders: platformBackupFolders,
        stopped: () => stopped,
      );
      if (result == BackgroundSyncResult.failed) code = 1;
    }
  } on Object {
    code = 2;
  } finally {
    await db.close();
    lease?.release();
  }
  // On Android the run shares the app's process, which must not end here;
  // BackgroundSync.kt shuts the engine down instead.
  if (AndroidBackgroundSync.supported) {
    await AndroidBackgroundSync.finish();
  } else {
    exit(code);
  }
}

/// Entry of a reminder's "Mark as done" button on Android, which runs in an
/// engine of its own, also while the app is closed. The app, when it runs,
/// ticks the task off itself, so the list on screen follows; otherwise this
/// opens the database, ticks it off and brings the reminders up to date.
@pragma('vm:entry-point')
Future<void> reminderButtonInBackground(NotificationResponse response) async {
  final read = readReminderResponse(response);
  if (read == null || !read.complete) return;
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final done = await _changeBesideTheApp(
    forward: () => DatabaseLease.forwardCompletion(read.taskId),
    change: (store) => completeFromReminder(store, read.taskId),
  );
  // This engine may end any time now; a job of Android's keeps trying.
  if (!done) await AndroidBackgroundSync.completeLater(read.taskId);
}

/// Entry of a tick on the home-screen widget (TasksWidget.kt), in an engine
/// of its own like [reminderButtonInBackground]; [args] are the ids of the
/// tasks ticked, or `--add` and a [QuickAddDraft] as JSON, which a reminder
/// button or the quick add sheet could not write down in time.
@pragma('vm:entry-point')
Future<void> widgetTickInBackground(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  var applied = false;
  try {
    if (args case ['--add', final json]) {
      applied = await _changeBesideTheApp(
        forward: () => DatabaseLease.forwardNewTask(json),
        change: QuickAddDraft.fromJson(
          jsonDecode(json) as Map<String, Object?>,
        ).addOnceTo,
      );
    } else {
      var all = true;
      for (final taskId in args) {
        all &= await _changeBesideTheApp(
          forward: () => DatabaseLease.forwardCompletion(taskId),
          change: (store) => completeFromReminder(store, taskId),
        );
      }
      applied = all;
    }
  } finally {
    // The engine is the widget's (WidgetTickWorker), which ends it now and
    // tries again later unless every tick was applied; a second tick off
    // of a task done meanwhile changes nothing.
    await AndroidBackgroundSync.finish(applied: applied);
  }
}

/// Entry of the "+" on the home-screen widget: the quick add sheet over the
/// home screen (QuickAddActivity.kt), for the list or smart list [args]
/// names. The new task goes to the app if it runs, like a tick.
@pragma('vm:entry-point')
Future<void> widgetQuickAdd(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  // Only reads, so the app may have the database open meanwhile; SQLite's
  // write-ahead log lets both read.
  final db = TaskDatabase.open();
  final Map<String, String> values;
  final TaskStore read;
  try {
    values = await AppSettingsStore(db).load();
    read = (await TaskPersistence.open(db)).createStore();
  } finally {
    await db.close();
  }
  final target = widgetQuickAddTarget(read, args.firstOrNull ?? '');
  if (target == null) {
    await SystemNavigator.pop();
    return;
  }
  final theme = ThemeController();
  applyThemeSettings(theme, values);
  final language = LanguageController()..locale = languageFromSettings(values);
  runApp(
    WidgetQuickAddApp(
      store: read,
      target: target,
      theme: theme,
      language: language,
      windowEntered: quickAddWindowEntered(),
      onDone: (asked) async {
        if (asked != null) {
          final draft = asked.withId(newUid());
          // In the widget at once: writing it down takes a moment, longer
          // while a sync holds the database. The task keeps its id there.
          if (read.listById(draft.listId) != null) {
            draft.addTo(read);
            try {
              await updateHomeWidget(
                read,
                locale: language.resolve(PlatformDispatcher.instance.locales),
                mode: theme.mode,
              );
            } on PlatformException {
              // The widget follows when the task is written down.
            }
          }
          final json = jsonEncode(draft.toJson());
          final done = await _changeBesideTheApp(
            forward: () => DatabaseLease.forwardNewTask(json),
            change: draft.addOnceTo,
          );
          // The sheet goes now; a job of Android's keeps trying.
          if (!done) await AndroidBackgroundSync.addLater(json);
        }
        await SystemNavigator.pop();
      },
    ),
  );
}

/// Makes [change] to the tasks from an engine beside the app's: the app
/// takes it through [forward] if it runs, so the list on screen follows;
/// otherwise this opens the database and brings the reminders, places and
/// widget up to date as well. False if neither came about in time.
Future<bool> _changeBesideTheApp({
  required Future<bool> Function() forward,
  required bool Function(TaskStore store) change,
}) async {
  // A background sync may hold the database for a while, and the app may
  // start meanwhile; ask again until one of them takes the change.
  final deadline = DateTime.now().add(const Duration(seconds: 60));
  var hurried = false;
  while (DateTime.now().isBefore(deadline)) {
    if (await forward()) return true;
    final lease = await DatabaseLease.acquire(
      timeout: const Duration(seconds: 2),
    );
    if (lease == null) {
      // Most likely a background sync, which can leave the server for its
      // next run.
      if (!hurried) await AndroidBackgroundSync.askRunToStop();
      hurried = true;
      continue;
    }
    final db = TaskDatabase.open();
    try {
      final label = await _completeLabelFrom(db);
      await changeTasksInBackground(
        db: db,
        change: change,
        notifications: () => _reminderBackend(label),
        afterChange: (store) => _updateAroundAndroid(db, store),
      );
    } finally {
      await db.close();
      lease.release();
    }
    return true;
  }
  return false;
}

/// Entry of a reminder's button on Linux while the app is closed
/// (linux/runner/background.cc, which makes sure it is).
Future<void> _completeTask(String taskId) async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = TaskDatabase.open();
  var code = 0;
  try {
    final label = await _completeLabelFrom(db);
    await completeFromReminderInBackground(
      db: db,
      taskId: taskId,
      notifications: () => _reminderBackend(label),
    );
  } on Object catch (error) {
    stderr.writeln('Ticking off: $error');
    code = 2;
  } finally {
    await db.close();
  }
  exit(code);
}

/// Where runs without the app hand the reminders to.
Future<NotificationBackend?> _reminderBackend(String Function() label) async =>
    await SystemNotifications.initialize(completeLabel: label) ??
    await LinuxAgent.forPlatform(completeLabel: label);

/// The label of a reminder's button, in the language the app is set to.
String Function() _completeLabel(LanguageController language) =>
    () => lookupAppLocalizations(
      language.resolve(PlatformDispatcher.instance.locales),
    ).reminderComplete;

/// [_completeLabel] where only the database knows the chosen language.
Future<String Function()> _completeLabelFrom(TaskDatabase db) async =>
    _completeLabel(
      LanguageController()
        ..locale = languageFromSettings(await AppSettingsStore(db).load()),
    );

/// Makes sure pending writes reach the disk before the window closes or the
/// app goes to the background.
class _FlushOnExit extends StatefulWidget {
  const _FlushOnExit({required this.persistence, required this.child});

  final TaskPersistence persistence;
  final Widget child;

  @override
  State<_FlushOnExit> createState() => _FlushOnExitState();
}

class _FlushOnExitState extends State<_FlushOnExit> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onExitRequested: () async {
        await widget.persistence.flush();
        return AppExitResponse.exit;
      },
      onHide: widget.persistence.flush,
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
