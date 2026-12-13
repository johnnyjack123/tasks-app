import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'design/design.dart';
import 'features/attachments/attachment_service.dart';
import 'features/attachments/file_drop.dart';
import 'features/google/google_client_controller.dart';
import 'features/reminders/geofences.dart';
import 'features/reminders/reminder_plan.dart';
import 'features/reminders/reminder_scheduler.dart';
import 'features/settings/app_settings_store.dart';
import 'features/settings/language_controller.dart';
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
import 'l10n/app_localizations.dart';
import 'platform/android_background_sync.dart';
import 'platform/desktop_window.dart';
import 'platform/notifications.dart';
import 'platform/secret_cipher.dart';
import 'platform/task_link_channel.dart';
import 'platform/wallpaper_backdrop.dart';

/// Starts with the built-in sample data instead of the database, for demos
/// and screenshots: `flutter run --dart-define=DEMO=true`.
const bool _demo = bool.fromEnvironment('DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  final links = TaskLinks();

  if (!_demo && AndroidBackgroundSync.supported) {
    await AndroidBackgroundSync.awaitIdle();
  }
  final db = _demo ? null : TaskDatabase.open();
  final settings = db == null ? null : AppSettingsStore(db);
  if (settings != null) {
    await settings.bindTheme(themeController);
    await settings.bindLanguage(languageController);
    if (cipher != null) {
      await settings.bindAccount(accountController!, cipher);
    }
    await settings.bindGoogleClient(googleClient);
    await settings.bindReminders(reminderSettings);
  }
  final notifications = settings == null
      ? null
      : await SystemNotifications.initialize(onOpen: links.open);

  final window = await DesktopWindow.initialize(
    title: appName,
    size: const Size(1100, 720),
    minimumSize: const Size(360, 480),
  );
  final wallpaper = window == null ? null : WindowsWallpaperBackdrop.create();

  TodoApp app(TaskStore store, {SyncController? sync}) => TodoApp(
    store: store,
    syncController: sync,
    themeController: themeController,
    languageController: languageController,
    accountController: accountController,
    googleClient: googleClient,
    reminderSettings: notifications == null ? null : reminderSettings,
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
  DayTicker(store).start();

  final attachments = AttachmentService(
    store: store,
    directory: await attachmentDirectory(),
    accounts: accountController,
  );

  // The demo data above never syncs; only the real database does.
  final sync = accountController == null
      ? null
      : (SyncController.forPersistence(
          accounts: accountController,
          persistence: persistence,
          // Files first, so the tasks go up with their links.
          beforeSync: attachments.uploadPendingFor,
        )..start());
  if (accountController != null && AndroidBackgroundSync.supported) {
    AndroidBackgroundSync.follow(accountController);
  }

  final places = GeofenceScheduler.supported
      ? (GeofenceScheduler(store: store, body: reminderBody)..start())
      : null;
  if (AndroidTaskLinks.supported) {
    final launchedFor = await AndroidTaskLinks.listen(links.open);
    if (launchedFor != null) links.open(launchedFor);
  }

  if (notifications != null) {
    ReminderScheduler(
      store: store,
      settings: reminderSettings,
      backend: notifications,
      body: reminderBody,
      loadState: () async => (await settings.load())[reminderStateKey],
      saveState: (state) => settings.save({reminderStateKey: state}),
    ).start();
    final launchedFor = await notifications.launchTaskId();
    if (launchedFor != null) links.open(launchedFor);
  }

  runApp(
    _FlushOnExit(
      persistence: persistence,
      child: TaskServices(
        attachments: attachments,
        places: places,
        child: FileDropScope(
          onDrop: attachments.addFiles,
          child: app(store, sync: sync),
        ),
      ),
    ),
  );
}

/// Where task files are kept on this device: copies waiting for their
/// upload, and downloaded files for previews.
Future<Directory> attachmentDirectory() async => Directory(
  '${(await getApplicationSupportDirectory()).path}'
  '${Platform.pathSeparator}attachments',
);

/// Entry of the background sync: Task Scheduler on Windows
/// (windows/runner/main.cpp, `--background-sync`) and the job scheduler on
/// Android (BackgroundSync.kt). Syncs once without a window, then ends the
/// process or engine, so nothing stays in memory between runs.
@pragma('vm:entry-point')
Future<void> backgroundSync() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final cipher = SecretCipher.forPlatform();
  final db = TaskDatabase.open();
  var code = 0;
  try {
    if (cipher != null) {
      final result = await runBackgroundSync(
        db: db,
        cipher: cipher,
        notifications: SystemNotifications.initialize,
        attachmentDirectory: await attachmentDirectory(),
        afterSync: GeofenceScheduler.supported
            ? (store) =>
                  GeofenceScheduler(store: store, body: reminderBody).update()
            : null,
      );
      if (result == BackgroundSyncResult.failed) code = 1;
    }
  } on Object {
    code = 2;
  } finally {
    await db.close();
  }
  // On Android the run shares the app's process, which must not end here;
  // BackgroundSync.kt shuts the engine down instead.
  if (AndroidBackgroundSync.supported) {
    await AndroidBackgroundSync.finish();
  } else {
    exit(code);
  }
}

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
