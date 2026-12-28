/// The folder automatic backups go to, visible to the user: on a PC one
/// they choose, on Android `Download/Tasks-Backups`.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:fsguard/fsguard.dart';

/// One backup in the folder, known by its name.
@immutable
class BackupEntry {
  const BackupEntry._(this.name, this.time, this.beforeRestore);

  /// The entry a backup written at [time] gets.
  factory BackupEntry.at(DateTime time, {bool beforeRestore = false}) {
    String two(int n) => n.toString().padLeft(2, '0');
    final name =
        'Tasks-Backup-${time.year.toString().padLeft(4, '0')}-'
        '${two(time.month)}-${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}'
        '${beforeRestore ? _beforeRestore : ''}.json';
    return BackupEntry._(
      name,
      DateTime(
        time.year,
        time.month,
        time.day,
        time.hour,
        time.minute,
        time.second,
      ),
      beforeRestore,
    );
  }

  /// The entry named [name], or null for any other file, such as a backup
  /// the user exported by hand (`Tasks-Backup-2026-12-10.json`): only files
  /// named like this are ever read as automatic backups or deleted.
  static BackupEntry? parse(String name) {
    final match = _name.firstMatch(name);
    if (match == null) return null;
    final [year, month, day, hour, minute, second] = [
      for (var group = 1; group <= 6; group++) int.parse(match.group(group)!),
    ];
    final time = DateTime(year, month, day, hour, minute, second);
    // Rejects names such as month 13, which DateTime would roll over.
    if (time.month != month || time.day != day || hour > 23) return null;
    return BackupEntry._(name, time, match.group(7) != null);
  }

  static final _name = RegExp(
    r'^Tasks-Backup-(\d{4})-(\d{2})-(\d{2})-(\d{2})(\d{2})(\d{2})'
    '($_beforeRestore)?'
    r'\.json$',
  );
  static const _beforeRestore = '-before-restore';

  final String name;

  /// Local time, to the second, as the name says.
  final DateTime time;

  /// Written by a restore just before it changed anything, so the restore
  /// can be undone.
  final bool beforeRestore;

  @override
  bool operator ==(Object other) => other is BackupEntry && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

/// The folder could not be read or written; [code] says why, for the log
/// and the tests, not for people.
class BackupFolderException implements Exception {
  const BackupFolderException(this.code);

  final String code;

  @override
  String toString() => 'BackupFolderException($code)';
}

/// Where automatic backups are kept.
abstract interface class BackupFolder {
  /// Where it is, as the user finds it in a file manager.
  String get location;

  /// The automatic backups in it, newest first. Throws
  /// [BackupFolderException].
  Future<List<BackupEntry>> list();

  /// Writes a new backup; never replaces one.
  Future<void> write(BackupEntry entry, String text);

  Future<String> read(BackupEntry entry);

  Future<void> delete(BackupEntry entry);
}

/// The newest first, as [BackupFolder.list] returns them.
List<BackupEntry> newestFirst(Iterable<BackupEntry> entries) =>
    entries.toList()..sort((a, b) => b.time.compareTo(a.time));

/// A folder on a PC, every access through fsguard: the guard knows only
/// this folder, may read files in it, create new ones and delete, and
/// nothing else. Deleting is for old backups only; [delete] passes nothing
/// else.
///
/// Each call builds its guard in a short-lived isolate: fsguard works
/// synchronously, and a large backup would hold up a frame.
class GuardedBackupFolder implements BackupFolder {
  GuardedBackupFolder(this.path);

  final String path;

  static const _root = 'backups';

  @override
  String get location => path;

  @override
  Future<List<BackupEntry>> list() async => newestFirst([
    for (final name in await _guarded(
      path,
      (guard) => [
        for (final entry in guard.listDir(path))
          if (entry.kind == EntryKind.file) entry.name,
      ],
    ))
      ?BackupEntry.parse(name),
  ]);

  @override
  Future<void> write(BackupEntry entry, String text) => _guarded(
    path,
    (guard) =>
        guard.write(guard.join(_root, [entry.name]), text, overwrite: false),
  );

  @override
  Future<String> read(BackupEntry entry) => _guarded(
    path,
    (guard) => guard.readText(guard.join(_root, [entry.name])),
  );

  @override
  Future<void> delete(BackupEntry entry) {
    // Only what parses as an automatic backup, whatever the caller holds.
    if (BackupEntry.parse(entry.name) == null) {
      throw const BackupFolderException('not-a-backup');
    }
    return _guarded(
      path,
      (guard) => guard.deleteFile(guard.join(_root, [entry.name])),
    );
  }

  /// The guard every call works through: it knows only [path].
  @visibleForTesting
  static Guard guardFor(String path) => Guard()
    ..addRoot(
      path,
      perms: Perms.read | Perms.create | Perms.delete,
      name: _root,
      // Made on the first backup, also again if the user removed it.
      create: true,
      deny: const ['.git', '.env', '*.key', '*.pem'],
    );

  static Future<T> _guarded<T>(
    String path,
    T Function(Guard guard) body,
  ) async {
    try {
      return await Isolate.run(() {
        Guard? guard;
        try {
          guard = guardFor(path);
          return body(guard);
        } on FsGuardError catch (error) {
          throw BackupFolderException(error.code);
        } on FileSystemException catch (error) {
          throw BackupFolderException('io: ${error.osError?.errorCode}');
        } finally {
          guard?.close();
        }
      });
    } on BackupFolderException {
      rethrow;
    } on Object catch (error) {
      // Anything else, such as fsguard's library failing to load or the
      // isolate not starting, counts as the folder failing, which the app
      // shows, instead of an error nobody catches.
      throw BackupFolderException('failed: ${error.runtimeType}');
    }
  }
}

/// `Download/Tasks-Backups` on Android, through the media store
/// (`BackupFiles.kt`): visible in the Files app and kept when the app is
/// uninstalled. Without a permission the app sees only the files it wrote
/// itself, so after a reinstall the older ones are restored with "Restore
/// from file".
class AndroidBackupFolder implements BackupFolder {
  const AndroidBackupFolder();

  static const _channel = MethodChannel('todo_app/backups');

  /// From Android 10 on; earlier ones would need the storage permission.
  static Future<bool> supported() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('supported') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  String get location => 'Download/Tasks-Backups';

  @override
  Future<List<BackupEntry>> list() async => newestFirst([
    for (final name
        in await _call<List<Object?>>('list', const {}) ?? const <Object?>[])
      if (name is String) ?BackupEntry.parse(name),
  ]);

  @override
  Future<void> write(BackupEntry entry, String text) =>
      _call<void>('write', {'name': entry.name, 'bytes': utf8.encode(text)});

  @override
  Future<String> read(BackupEntry entry) async => utf8.decode(
    await _call<Uint8List>('read', {'name': entry.name}) ?? Uint8List(0),
    allowMalformed: true,
  );

  @override
  Future<void> delete(BackupEntry entry) =>
      _call<void>('delete', {'name': entry.name});

  static Future<T?> _call<T>(String method, Map<String, Object?> args) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (error) {
      throw BackupFolderException(error.code);
    } on MissingPluginException {
      throw const BackupFolderException('unsupported');
    }
  }
}
