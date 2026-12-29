import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/secret_cipher.dart';
import '../backup/auto_backup.dart';
import '../google/google_client_controller.dart';
import '../google/google_sign_in.dart';
import '../reminders/deadlines.dart';
import '../reminders/reminder_plan.dart';
import '../reminders/reminder_scheduler.dart';
import '../reminders/saved_places.dart';
import '../tasks/domain/models.dart';
import '../sync/nextcloud_account.dart';
import '../tasks/data/task_database.dart';
import '../tasks/data/task_store.dart';
import '../tasks/ui/task_view_controller.dart';
import 'language_controller.dart';

/// Reads and writes app preferences in the database's settings table.
class AppSettingsStore {
  AppSettingsStore(this._db);

  final TaskDatabase _db;
  final _syncedEdits = _Edits();

  /// Notifies when one of the [syncedSettings] changed on this device, so
  /// it can be sent soon.
  Listenable get syncedEdits => _syncedEdits;

  Future<Map<String, String>> load() async {
    final rows = await _db.select(_db.settingRecords).get();
    return {for (final row in rows) row.key: row.value};
  }

  /// Stores [values]. A change to one of the [syncedSettings] is noted with
  /// its time ([settingChangedKey]), which decides against a change made
  /// on another device before they synced; [fromSync] values, which came
  /// from there, are not.
  Future<void> save(Map<String, String> values, {bool fromSync = false}) async {
    final synced = [
      if (!fromSync)
        for (final key in values.keys)
          if (syncedSettings.contains(key)) key,
    ];
    if (synced.isEmpty) return _write(values);
    var changed = false;
    await _db.transaction(() async {
      final stored = {
        for (final row in await (_db.select(
          _db.settingRecords,
        )..where((row) => row.key.isIn(synced))).get())
          row.key: row.value,
      };
      final now = '${DateTime.now().millisecondsSinceEpoch}';
      final marks = {
        for (final key in synced)
          if (stored[key] != values[key]) settingChangedKey(key): now,
      };
      changed = marks.isNotEmpty;
      await _write({...values, ...marks});
    });
    if (changed) _syncedEdits.tell();
  }

  Future<void> _write(Map<String, String> values) {
    return _db.batch((batch) {
      batch.insertAllOnConflictUpdate(_db.settingRecords, [
        for (final MapEntry(:key, :value) in values.entries)
          SettingRecordsCompanion.insert(key: key, value: value),
      ]);
    });
  }

  Future<void> remove(Iterable<String> keys) {
    final doomed = keys.toList();
    return (_db.delete(
      _db.settingRecords,
    )..where((row) => row.key.isIn(doomed))).go();
  }

  /// Restores [controller] from the stored values, then saves every change
  /// it reports. [stored]: the values, read once for several bindings at
  /// startup, where each read of the table delays the first frame.
  Future<void> bindTheme(
    ThemeController controller, {
    Map<String, String>? stored,
  }) async {
    applyThemeSettings(controller, stored ?? await load());
    controller.addListener(() => save(themeSettings(controller)));
  }

  /// Like [bindTheme], for the UI language.
  Future<void> bindLanguage(
    LanguageController controller, {
    Map<String, String>? stored,
  }) async {
    controller.locale = languageFromSettings(stored ?? await load());
    controller.addListener(
      () => save({_language: controller.locale?.languageCode ?? _system}),
    );
  }

  /// Like [bindTheme], for the Nextcloud account; the password is stored
  /// sealed by [cipher].
  Future<void> bindAccount(
    AccountController controller,
    SecretCipher cipher, {
    Map<String, String>? stored,
  }) async {
    final values = stored ?? await load();
    controller.account = await accountFromSettings(values, cipher);
    // The sealed password the settings point at. One it replaced is
    // forgotten only once they no longer do, so that a failure in between
    // never leaves them naming a deleted keyring item.
    var saved = values[_accountPassword];
    Future<void> forgetSaved() async {
      final old = saved;
      saved = null;
      if (old != null && old.isNotEmpty) await cipher.forget(old);
    }

    controller.addListener(() async {
      final account = controller.account;
      if (account == null) {
        await remove(const [
          _accountServer,
          _accountUser,
          _accountPassword,
          _accountUserId,
          _accountFromBrowser,
          accountFolderKey,
        ]);
        await forgetSaved();
        return;
      }
      final sealed = await cipher.seal(account.password);
      // Signed out or changed again while sealing: that change saves.
      if (controller.account != account) {
        await cipher.forget(sealed);
        return;
      }
      await save({
        _accountServer: account.server.toString(),
        _accountUser: account.user,
        _accountPassword: sealed,
        _accountUserId: account.userId ?? '',
        _accountFromBrowser: '${account.fromBrowser}',
        accountFolderKey: account.folder ?? '',
      });
      await forgetSaved();
      saved = sealed;
    });
  }

  /// Like [bindTheme], for the Google client used by the import.
  Future<void> bindGoogleClient(
    GoogleClientController controller, {
    Map<String, String>? stored,
  }) async {
    final values = stored ?? await load();
    controller.client = GoogleClient(
      id: values[_googleClientId] ?? '',
      secret: values[_googleClientSecret] ?? '',
    );
    controller.addListener(() {
      final client = controller.client;
      unawaited(
        save({_googleClientId: client.id, _googleClientSecret: client.secret}),
      );
    });
  }

  /// Like [bindTheme], for the reminder settings.
  Future<void> bindReminders(
    ReminderSettingsController controller, {
    Map<String, String>? stored,
  }) async {
    controller.settings = reminderSettingsFrom(stored ?? await load());
    controller.addListener(() {
      final settings = controller.settings;
      final deadlines = settings.deadlines;
      unawaited(
        save({
          _remindersEnabled: '${settings.enabled}',
          _remindersAllDay: settings.allDayAt?.toString() ?? _never,
          _deadlinesEnabled: '${deadlines.enabled}',
          _deadlinesLead: '${deadlines.leadDays}',
          _deadlinesEvery: '${deadlines.everyDays}',
        }),
      );
    });
  }

  /// Like [bindTheme], for the places saved under a name.
  Future<void> bindPlaces(
    SavedPlacesController controller, {
    Map<String, String>? stored,
  }) async {
    controller.state = PlacesState.decode(
      (stored ?? await load())[savedPlacesKey],
    );
    controller.addListener(() => save({savedPlacesKey: controller.encode()}));
  }

  /// Like [bindTheme], for how this device backs up by itself.
  Future<void> bindAutoBackup(
    AutoBackup backups, {
    Map<String, String>? stored,
  }) async {
    var saved = backups.settings = AutoBackupSettings.decode(
      (stored ?? await load())[autoBackupKey],
    );
    // The backups also notify for each run; only their settings are stored.
    backups.addListener(() {
      if (backups.settings == saved) return;
      saved = backups.settings;
      unawaited(save({autoBackupKey: saved.encode()}));
    });
  }

  /// Like [bindTheme], for whether this PC checks places itself.
  Future<void> bindPlaceWatch(ValueNotifier<bool> watching) async {
    watching.value = (await load())[placeWatchKey] == 'true';
    watching.addListener(() => save({placeWatchKey: '${watching.value}'}));
  }

  /// Like [bindTheme], for the tasks whose subtasks are folded away. Tasks
  /// that are gone from [store] are forgotten here, so the record does not
  /// grow forever.
  Future<void> bindCollapsed(
    TaskViewController controller,
    TaskStore store,
  ) async {
    var saved = {
      for (final id in collapsedFromSettings(await load()))
        if (store.taskById(id) != null) id,
    };
    controller.collapsed = saved;
    controller.addListener(() {
      final collapsed = controller.collapsed;
      // The controller also reports each selection.
      if (setEquals(collapsed, saved)) return;
      saved = collapsed;
      unawaited(save({_collapsed: encodeCollapsed(collapsed)}));
    });
  }
}

class _Edits extends ChangeNotifier {
  void tell() => notifyListeners();
}

const _collapsed = 'view.collapsed';

/// The setting of the tasks with folded subtasks; synced as one entry per
/// task (`settingEntries`).
const collapsedSettingKey = _collapsed;

/// The tasks with folded subtasks as stored: sorted, so the same set is
/// always the same text.
String encodeCollapsed(Iterable<String> taskIds) =>
    jsonEncode(taskIds.toList()..sort());

/// The settings that follow the user to every device (`syncSettings`).
/// The others belong to the device: the account, whether it notifies at
/// all or checks places, the window's backdrop (Windows only), the Google
/// client, and what was scheduled or synced.
const syncedSettings = {
  _remindersAllDay,
  _deadlinesEnabled,
  _deadlinesLead,
  _deadlinesEvery,
  _mode,
  _density,
  _separation,
  _shape,
  _material,
  _language,
  _collapsed,
};

/// When [key], one of the [syncedSettings], last changed on this device,
/// in milliseconds since the epoch.
String settingChangedKey(String key) => 'sync.changed.$key';

/// The saved places and their sync state ([PlacesState.encode]).
const savedPlacesKey = 'places.saved';

/// Whether this PC checks places itself ('true'), and what the last look
/// found (`encodeSides`).
const placeWatchKey = 'places.watchHere';
const placeSidesKey = 'places.sides';

/// The stored ids of tasks with folded subtasks; none for anything else.
Set<String> collapsedFromSettings(Map<String, String> values) {
  try {
    return {
      ...(jsonDecode(values[_collapsed] ?? '[]') as List<Object?>)
          .whereType<String>(),
    };
  } on Object {
    // Worth no more than unfolded subtasks.
    return {};
  }
}

/// Which files the tasks linked to at the last sync, and since when the
/// ones no task links to any more are unlinked (AttachmentCleanup), as
/// JSON. Per device: each notices on its own.
const attachmentCleanupKey = 'attachments.cleanup';

/// What the reminder scheduler handed to the platform, as JSON.
///
/// v2: reminders carry a "Mark as done" button. Under a new key the state
/// starts empty, so every reminder is scheduled afresh once and the ones
/// handed over before gain the button.
const reminderStateKey = 'reminders.scheduled.v2';
const _remindersEnabled = 'reminders.enabled';
const _remindersAllDay = 'reminders.allDayAt';
const _deadlinesEnabled = 'reminders.deadlines';
const _deadlinesLead = 'reminders.deadlineLead';
const _deadlinesEvery = 'reminders.deadlineEvery';
const _never = 'never';

/// The stored reminder settings: on, with all-day tasks at 09:00 and
/// deadlines from three days ahead, daily, unless changed.
ReminderSettings reminderSettingsFrom(Map<String, String> values) {
  final allDay = values[_remindersAllDay];
  final time = allDay == null ? null : parseTimeOfDay(allDay);
  const defaults = DeadlineSettings();
  // Only the offered choices: a value from elsewhere would show no choice
  // as picked.
  int choice(String key, List<int> choices, int fallback) {
    final value = int.tryParse(values[key] ?? '');
    return choices.contains(value) ? value! : fallback;
  }

  return ReminderSettings(
    enabled: values[_remindersEnabled] != 'false',
    allDayAt: allDay == _never
        ? null
        : time == null
        ? const DayTime(9, 0)
        : DayTime.fromMinutes(time.inMinutes),
    deadlines: DeadlineSettings(
      enabled: values[_deadlinesEnabled] != 'false',
      leadDays: choice(
        _deadlinesLead,
        DeadlineSettings.leadChoices,
        defaults.leadDays,
      ),
      everyDays: choice(
        _deadlinesEvery,
        DeadlineSettings.everyChoices,
        defaults.everyDays,
      ),
    ),
  );
}

/// The app's texts in the language stored in [values], for runs without
/// the app such as the background sync.
AppLocalizations localizationsFrom(Map<String, String> values) =>
    lookupAppLocalizations(
      LanguageController(
        locale: languageFromSettings(values),
      ).resolve(PlatformDispatcher.instance.locales),
    );

const _googleClientId = 'google.clientId';
const _googleClientSecret = 'google.clientSecret';
const _language = 'language';
const _system = 'system';
const _accountServer = 'account.server';
const _accountUser = 'account.user';
const _accountPassword = 'account.password';
const _accountUserId = 'account.userId';
const _accountFromBrowser = 'account.fromBrowser';

/// The app's folder in the account's files ([NextcloudAccount.folder]);
/// empty until set up. Per device: each finds the same one by its marker.
const accountFolderKey = 'account.folder';

/// The stored language; null (follow the system) for anything that is not a
/// translated language, e.g. one a newer version added.
Locale? languageFromSettings(Map<String, String> values) {
  final code = values[_language];
  return AppLocalizations.supportedLocales
      .where((locale) => locale.languageCode == code)
      .firstOrNull;
}

/// The stored account; its password is empty when [cipher] cannot open it,
/// e.g. in a database copied from another Windows account.
Future<NextcloudAccount?> accountFromSettings(
  Map<String, String> values,
  SecretCipher cipher,
) async {
  final server = Uri.tryParse(values[_accountServer] ?? '');
  final user = values[_accountUser];
  if (server == null || !server.hasScheme || user == null) return null;
  final sealed = values[_accountPassword];
  final userId = values[_accountUserId] ?? '';
  final folder = values[accountFolderKey] ?? '';
  return NextcloudAccount(
    server: server,
    user: user,
    password: sealed == null ? '' : await cipher.open(sealed) ?? '',
    userId: userId.isEmpty ? null : userId,
    fromBrowser: values[_accountFromBrowser] == 'true',
    folder: folder.isEmpty ? null : folder,
  );
}

const _mode = 'theme.mode';
const _density = 'theme.density';
const _separation = 'theme.separation';
const _shape = 'theme.shape';
const _material = 'theme.material';
const _backdrop = 'theme.backdrop';

/// The theme preferences as storable strings (enum names).
Map<String, String> themeSettings(ThemeController controller) {
  final config = controller.config;
  return {
    _mode: controller.mode.name,
    _density: config.density.name,
    _separation: config.separation.name,
    _shape: config.shape.name,
    _material: config.material.name,
    _backdrop: config.backdrop.name,
  };
}

/// Applies stored values; unknown or missing ones keep their defaults, so
/// settings written by a newer version never break an older one.
void applyThemeSettings(
  ThemeController controller,
  Map<String, String> values,
) {
  T pick<T extends Enum>(List<T> options, String key, T fallback) =>
      options.asNameMap()[values[key]] ?? fallback;

  // A synced setting that is missing was removed by another device, so it
  // takes its default, not what this device showed before.
  const defaults = AppThemeConfig();
  // At once: one change at a time would store the old rest in between.
  controller.update(
    mode: pick(AppThemeMode.values, _mode, AppThemeMode.system),
    config: AppThemeConfig(
      density: pick(AppDensity.values, _density, defaults.density),
      separation: pick(AppSeparation.values, _separation, defaults.separation),
      shape: pick(AppShape.values, _shape, defaults.shape),
      material: pick(AppMaterial.values, _material, defaults.material),
      // This device's own.
      backdrop: pick(
        AppWindowBackdrop.values,
        _backdrop,
        controller.config.backdrop,
      ),
    ),
  );
}
