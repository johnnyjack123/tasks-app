import 'dart:async';

import '../attachments/attachment_cleanup.dart';
import '../backup/auto_backup.dart';
import '../backup/backup_folder.dart';
import '../attachments/attachment_service.dart';
import '../reminders/deadlines.dart';
import '../reminders/places_sync.dart';
import '../reminders/reminder_plan.dart';
import '../reminders/reminder_scheduler.dart';
import '../reminders/saved_places.dart';
import '../settings/settings_sync.dart';
import '../settings/app_settings_store.dart';
import '../tasks/data/task_database.dart';
import '../tasks/data/task_persistence.dart';
import '../tasks/data/task_store.dart';
import '../../platform/app_files.dart';
import '../../platform/secret_cipher.dart';
import 'app_folder.dart';
import 'dav_client.dart';
import 'nextcloud_account.dart';
import 'sync_engine.dart';

/// What a background run did, for the next look into the settings.
enum BackgroundSyncResult { synced, noAccount, failed }

/// A step of [runBackgroundSync] on the tasks; [notifications] gives the
/// run's notifications, if the platform has them.
typedef BackgroundStep =
    Future<void> Function(
      TaskStore store,
      Future<NotificationBackend?> Function() notifications,
    );

/// Syncs once without a window, then brings the reminders up to date, so
/// edits from other devices notify even while the app is closed.
///
/// The caller (Task Scheduler on Windows, the job scheduler on Android)
/// guarantees the app itself is not running: both keep the tasks in memory
/// and would overwrite each other. [beforeSync] changes the tasks first, so
/// the changes go up in this run, also without an account: it marks the
/// places that reminded meanwhile, or checks them on a PC. [afterSync]
/// brings further state of the tasks up to date, such as Android's watched
/// places and widget, also without an account. With [backupFolders], an
/// automatic backup that is due is written too (AutoBackup). Once [stopped]
/// says so, as the app wants to start, the steps left that wait on the
/// server are skipped; what this run changed is still written down.
Future<BackgroundSyncResult> runBackgroundSync({
  required TaskDatabase db,
  required SecretCipher cipher,
  required Future<NotificationBackend?> Function() notifications,
  AppFiles? files,
  BackgroundStep? beforeSync,
  Future<void> Function(TaskStore store)? afterSync,
  Future<BackupFolder Function(AutoBackupSettings settings)?> Function()?
  backupFolders,
  Duration timeout = const Duration(minutes: 2),
  bool Function()? stopped,
}) async {
  bool stop() => stopped?.call() ?? false;
  final settings = AppSettingsStore(db);
  final values = await settings.load();
  final account = await accountFromSettings(values, cipher);
  if (account == null && beforeSync == null && backupFolders == null) {
    return BackgroundSyncResult.noAccount;
  }

  final persistence = await TaskPersistence.open(db);
  final store = persistence.createStore();
  Future<NotificationBackend?>? backend;
  // Reminders that cannot be set up are left out of the run; the tasks,
  // places, backup and settings still go ahead.
  Future<NotificationBackend?> notifier() => backend ??= () async {
    try {
      return await notifications();
    } on Object {
      return null;
    }
  }();
  if (beforeSync != null) {
    try {
      await beforeSync(store, notifier).timeout(timeout);
    } on Object {
      // The tasks still sync; the next run tries again.
    }
  }
  if (account == null) {
    if (!stop()) await _backUpIfDue(store, values, backupFolders, timeout);
    await persistence.flush();
    await _after(persistence, store, afterSync);
    return BackgroundSyncResult.noAccount;
  }
  var result = BackgroundSyncResult.synced;
  final attachments = files == null
      ? null
      : AttachmentService(
          store: store,
          files: files,
          stored: persistence.flush,
        );
  DavClient? dav;
  try {
    if (stop()) throw const _Stopped();
    // As the app does at the start of a sync (SyncController).
    final ready = await withAppFolder(account, setUpAppFolder).timeout(timeout);
    if (ready.folder != account.folder) {
      await settings.save({accountFolderKey: ready.folder!});
    }
    await ensureAppFolderReadme(ready).timeout(timeout);
    final client = dav = DavClient(ready);
    // Files dropped on a task while offline go up with it, as many as the
    // run has time for: the tasks sync either way.
    await attachments?.uploadPendingFor(ready, within: timeout);
    var complete = true;
    try {
      await SyncEngine(
        local: persistence,
        dav: client,
        stopped: stop,
      ).sync().timeout(timeout);
    } on SyncIncomplete {
      // As in the app (SyncController.forPersistence): some tasks failed,
      // the places and settings still sync.
      complete = false;
      result = BackgroundSyncResult.failed;
    }
    if (stop()) throw const _Stopped();
    await _syncPlaces(settings, values, ready, client).timeout(timeout);
    await syncStoredSettings(ready, settings, dav: client).timeout(timeout);
    if (complete) {
      await AttachmentCleanup(
        store: store,
        loadState: () async => (await settings.load())[attachmentCleanupKey],
        saveState: (state) => settings.save({attachmentCleanupKey: state}),
        forgetCached: attachments?.forgetCached,
      ).runFor(ready).timeout(timeout);
    }
  } on Object {
    // Offline or the server refused: the app shows why when it next syncs.
    result = BackgroundSyncResult.failed;
  } finally {
    dav?.close();
  }

  // As the sync left them: another device may have changed them.
  final current = await settings.load();
  if (await notifier() case final backend?) {
    final reminders = ReminderScheduler(
      store: store,
      settings: ReminderSettingsController(reminderSettingsFrom(current)),
      backend: backend,
      body: reminderBody,
      deadlineLine: deadlineLineOf(localizationsFrom(current)),
      loadState: () async => current[reminderStateKey],
      saveState: (state) => settings.save({reminderStateKey: state}),
    );
    await reminders.update();
  }
  if (!stop()) await _backUpIfDue(store, current, backupFolders, timeout);
  await persistence.flush();
  await _after(persistence, store, afterSync);
  return result;
}

/// Thrown to skip the rest of a run's steps on the server.
class _Stopped implements Exception {
  const _Stopped();
}

Future<void> _after(
  TaskPersistence persistence,
  TaskStore store,
  Future<void> Function(TaskStore store)? afterSync,
) async {
  if (afterSync == null) return;
  await afterSync(store);
  // E.g. a place that reminded during the run, marked by the update of
  // Android's watched places; it goes up with the next run.
  await persistence.flush();
}

/// Writes the automatic backup if one is due, as the app does while it runs.
Future<void> _backUpIfDue(
  TaskStore store,
  Map<String, String> values,
  Future<BackupFolder Function(AutoBackupSettings settings)?> Function()?
  backupFolders,
  Duration timeout,
) async {
  final settings = AutoBackupSettings.decode(values[autoBackupKey]);
  if (backupFolders == null || !settings.enabled) return;
  final places = SavedPlacesController()
    ..state = PlacesState.decode(values[savedPlacesKey]);
  try {
    final folderFor = await backupFolders();
    if (folderFor == null) return;
    final backups = AutoBackup(
      store: store,
      places: places,
      folderFor: folderFor,
      settings: settings,
    );
    await backups.runIfDue().timeout(timeout);
    backups.dispose();
  } on Object {
    // The next run tries again.
  } finally {
    places.dispose();
  }
}

/// The saved places, from and back into the settings; the app is closed,
/// so nothing else changes them meanwhile.
Future<void> _syncPlaces(
  AppSettingsStore settings,
  Map<String, String> values,
  NextcloudAccount account,
  DavClient dav,
) async {
  if (account.folder == null) return;
  final before = PlacesState.decode(values[savedPlacesKey]);
  final PlacesState after;
  try {
    after = await syncPlaces(before, NextcloudPlaceFiles(dav, account));
  } on DavException catch (error) {
    // The tasks synced; a server without the files app is no failure.
    if (error.failure != SyncFailure.server) rethrow;
    return;
  }
  if (after != before) await settings.save({savedPlacesKey: after.encode()});
}
