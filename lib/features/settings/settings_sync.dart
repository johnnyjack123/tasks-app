/// The [syncedSettings] synced through the user's Nextcloud files: one
/// readable JSON file, `data/settings.json` in the app's folder, beside the
/// saved places.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../attachments/nextcloud_files.dart';
import '../sync/dav_client.dart';
import '../sync/nextcloud_account.dart';
import 'app_settings_store.dart';

/// The file in the user's files, in the app's [folder].
String settingsFileIn(String folder) => '$folder/data/settings.json';

/// The entries as this device last synced them ([settingEntries]), to tell
/// which side changed one since.
const settingsBaseKey = 'sync.settings.base';

/// What [syncSettings] needs of the file.
abstract interface class SettingsFile {
  /// The file's text and ETag; null if it is missing.
  Future<({String text, String? etag})?> read();

  /// Writes [text], only over version [etag], or only as a new file
  /// without one; over anything with [force].
  ///
  /// Throws [PreconditionFailed] when the file is not as assumed.
  Future<void> write(String text, {String? etag, bool force = false});

  /// Creates the folders the file goes in.
  Future<void> createFolder();
}

/// [SettingsFile] in [account]'s Nextcloud, at [settingsFileIn] its app
/// folder, which it must have.
class NextcloudSettingsFile implements SettingsFile {
  NextcloudSettingsFile(this.dav, this.account)
    : _path = settingsFileIn(account.folder!),
      _href = nextcloudFileUrl(account, settingsFileIn(account.folder!)).path;

  final DavClient dav;
  final NextcloudAccount account;
  final String _path;
  final String _href;

  @override
  Future<({String text, String? etag})?> read() async {
    final file = await dav.get(_href);
    return file == null ? null : (text: file.ics, etag: file.etag);
  }

  @override
  Future<void> write(String text, {String? etag, bool force = false}) =>
      dav.put(
        _href,
        text,
        etag: etag,
        force: force,
        contentType: 'application/json; charset=utf-8',
      );

  @override
  Future<void> createFolder() => makeNextcloudFolders(
    dav,
    account,
    _path.substring(0, _path.lastIndexOf('/')),
  );
}

/// The [syncedSettings] of [values] as entries: each setting under its
/// key, and each task with folded subtasks as an entry of its own
/// (`view.collapsed:<task id>`), so folding on two devices merges.
Map<String, String> settingEntries(Map<String, String> values) => {
  for (final key in syncedSettings)
    if (key != collapsedSettingKey) key: ?values[key],
  for (final id in collapsedFromSettings(values))
    '$collapsedSettingKey:$id': 'true',
};

/// The settings [entries] stand for; null for one to remove, which then
/// takes its default.
Map<String, String?> settingValues(Map<String, String> entries) {
  final prefix = '$collapsedSettingKey:';
  return {
    for (final key in syncedSettings)
      if (key != collapsedSettingKey) key: entries[key],
    collapsedSettingKey: encodeCollapsed([
      for (final key in entries.keys)
        if (key.startsWith(prefix)) key.substring(prefix.length),
    ]),
  };
}

/// What a sync makes of the settings.
@immutable
class SettingsSyncResult {
  const SettingsSyncResult(this.save, this.remove);

  /// To store ([AppSettingsStore.save] with `fromSync`), including the new
  /// [settingsBaseKey].
  final Map<String, String> save;

  /// To remove, so they take their defaults.
  final Set<String> remove;

  bool get changesSettings =>
      remove.isNotEmpty || save.keys.any(syncedSettings.contains);
}

/// Brings the [syncedSettings] in [values] and those in [file] in line.
///
/// Entries changed on one side since the last sync ([settingsBaseKey])
/// take that side; changed on both, the later change wins: here, as
/// [AppSettingsStore.save] noted it, there, as the file says. A device
/// that never synced counts its settings as older than any in the file,
/// so a new device takes on the user's settings. A missing file, as
/// before the first sync or after the user deleted it, gets this device's;
/// one that cannot be read is written anew.
///
/// Returns null when the file changed meanwhile ([PreconditionFailed]):
/// the next sync starts over.
Future<SettingsSyncResult?> syncSettings(
  Map<String, String> values,
  SettingsFile file, {
  DateTime Function() clock = DateTime.now,
}) async {
  final now = clock().toUtc();
  final local = settingEntries(values);
  final base = _decodeBase(values[settingsBaseKey]);
  DateTime? changedHere(String entry) {
    final ms = int.tryParse(
      values[settingChangedKey(entry.split(':').first)] ?? '',
    );
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms).toUtc();
  }

  final stored = await file.read();
  final remote = stored == null ? null : _decodeFile(stored.text);
  final merged = <String, _Entry>{};
  if (remote == null) {
    for (final MapEntry(:key, :value) in local.entries) {
      merged[key] = _Entry(value, changedHere(key) ?? now);
    }
  } else {
    for (final key in {...local.keys, ...?base?.keys, ...remote.keys}) {
      final here = local[key];
      final there = remote[key];
      final before = base?[key];
      final _Entry? entry;
      if (here == there?.value) {
        entry = there;
      } else if (base != null && here == before) {
        entry = there;
      } else if (base != null && there?.value == before) {
        entry = here == null ? null : _Entry(here, changedHere(key) ?? now);
      } else {
        // Changed on both sides, or here before this device ever synced.
        final hereAt = base == null ? null : changedHere(key);
        entry = hereAt != null && hereAt.isAfter(there?.modified ?? _epoch)
            ? (here == null ? null : _Entry(here, hereAt))
            : there;
      }
      if (entry != null) merged[key] = entry;
    }
  }

  if (remote == null || !mapEquals(remote, merged)) {
    try {
      if (stored == null) await file.createFolder();
      await file.write(
        _encodeFile(merged),
        etag: stored?.etag,
        // A server that names no version: the read just now is the best
        // there is.
        force: stored != null && stored.etag == null,
      );
    } on PreconditionFailed {
      return null;
    }
  }

  final mergedValues = {
    for (final MapEntry(:key, :value) in merged.entries) key: value.value,
  };
  final save = <String, String>{settingsBaseKey: jsonEncode(mergedValues)};
  final remove = <String>{};
  for (final MapEntry(:key, :value) in settingValues(mergedValues).entries) {
    if (value == null) {
      if (values.containsKey(key)) remove.add(key);
    } else if (values[key] != value &&
        // No folded tasks stored is the same as none folded.
        !(key == collapsedSettingKey &&
            value == encodeCollapsed(const []) &&
            collapsedFromSettings(values).isEmpty)) {
      save[key] = value;
    }
  }
  return SettingsSyncResult(save, remove);
}

/// Syncs the settings of [store] with [account]'s file and stores the
/// result; [apply] then hands changed settings to the app's controllers.
/// Problems with the file are reported rather than thrown, since the tasks
/// synced fine.
Future<void> syncStoredSettings(
  NextcloudAccount account,
  AppSettingsStore store, {
  void Function(Map<String, String> values)? apply,
  DavClient? dav,
  @visibleForTesting SettingsFile? file,
}) async {
  // The file lives in the app's folder, set up before the sync.
  if (file == null && account.folder == null) return;
  final client = dav ?? DavClient(account);
  try {
    final before = await store.load();
    final result = await syncSettings(
      before,
      file ?? NextcloudSettingsFile(client, account),
    );
    if (result == null) return;
    // Changed here while the file was read: that change stays, and as it
    // differs from the new base, goes up with the next sync.
    final now = await store.load();
    bool untouched(String key) =>
        !syncedSettings.contains(key) || now[key] == before[key];
    await store.save({
      for (final MapEntry(:key, :value) in result.save.entries)
        if (untouched(key)) key: value,
    }, fromSync: true);
    final remove = result.remove.where(untouched);
    if (remove.isNotEmpty) await store.remove(remove);
    if (result.changesSettings) apply?.call(await store.load());
  } on DavException catch (error, stack) {
    // Offline or signed out: the tasks' sync says so.
    if (error.failure != SyncFailure.server) rethrow;
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack, library: 'settings'),
    );
  } finally {
    if (dav == null) client.close();
  }
}

final _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

@immutable
class _Entry {
  const _Entry(this.value, this.modified);

  final String value;

  /// When it was last changed, on whichever device; UTC.
  final DateTime modified;

  @override
  bool operator ==(Object other) =>
      other is _Entry && other.value == value && other.modified == modified;

  @override
  int get hashCode => Object.hash(value, modified);
}

Map<String, String>? _decodeBase(String? json) {
  if (json == null) return null;
  try {
    return (jsonDecode(json) as Map<String, Object?>).cast();
  } on Object {
    return null;
  }
}

/// The entries of the file; null if it cannot be read, so it is written
/// anew from this device's.
Map<String, _Entry>? _decodeFile(String text) {
  try {
    final json = jsonDecode(text) as Map<String, Object?>;
    return {
      for (final MapEntry(:key, :value) in json.entries)
        if (value case {
          'value': final String setting,
          'modified': final String modified,
        })
          if (DateTime.tryParse(modified) case final at?)
            key: _Entry(setting, at.toUtc()),
    };
  } on Object {
    return null;
  }
}

/// Readable, sorted by key, so the file can be looked at and its text only
/// changes with its settings.
String _encodeFile(Map<String, _Entry> entries) {
  final keys = entries.keys.toList()..sort();
  return '${const JsonEncoder.withIndent('  ').convert({
    for (final key in keys) key: {'value': entries[key]!.value, 'modified': entries[key]!.modified.toIso8601String()},
  })}\n';
}
