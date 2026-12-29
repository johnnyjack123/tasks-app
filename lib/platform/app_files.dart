/// The one gate for the app's own files on this device: every read and
/// write goes through an fsguard [Guard] that knows only the folders the
/// app needs, each with no more than it does there.
///
/// Files elsewhere are reached only through a grant for that one file
/// ([AppFiles.run]), such as a file the user picked.
/// Parts with other folders have guards of their own: the automatic
/// backups (`GuardedBackupFolder`), the file dialogs (`FileDialogs`), the
/// Linux agent (`LinuxAgent`).
library;

import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:fsguard/fsguard.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Names a folder that holds only the app's own files never has.
const secretPatterns = ['.git', '.env', '*.key', '*.pem'];

/// Where the app keeps its files on this device, as plain paths, so that an
/// isolate can build a guard of its own from them ([AppFiles.run]).
@immutable
class AppFileRoots {
  const AppFileRoots(this.data);

  /// The app's support folder: `%APPDATA%\dev.todoapp\todo_app` on
  /// Windows, the app's files on Android, `~/.local/share/…` on Linux.
  final String data;

  /// The name drift gives it in [data] (`TaskDatabase.open`).
  String get database => p.join(data, 'tasks.sqlite');

  /// Copies of dropped files until they are uploaded, and downloads.
  String get attachments => p.join(data, 'attachments');

  /// A guard that allows nothing outside these folders.
  Guard guard() {
    final guard = Guard();
    try {
      // sqlite opens the database itself ([AppFiles.checkedDatabase]) and
      // keeps its journals beside it: read, create and modify, never
      // delete. No name patterns here: fsguard applies every enclosing
      // root's, and the attachments folder inside holds copies of the
      // user's files under their own names, a `server.key` included. The
      // app keeps no secret in a file; the password is sealed in the
      // database.
      guard.addRoot(
        data,
        name: 'data',
        perms: Perms.read | Perms.create | Perms.modify,
        create: true,
      );
      guard.addRoot(
        attachments,
        name: 'attachments',
        // Create: copies and downloads. Modify: Windows' mark on a
        // download that runs code (AttachmentService.markFromInternet).
        // Rename: a finished download and an uploaded copy into the cache.
        // Delete: copies once uploaded, the cache of a file deleted in
        // Nextcloud.
        perms:
            Perms.read |
            Perms.create |
            Perms.modify |
            Perms.rename |
            Perms.delete,
        create: true,
      );
    } on Object {
      guard.close();
      rethrow;
    }
    return guard;
  }
}

/// The app's files on this device, through [guard].
class AppFiles {
  AppFiles(this.roots);

  /// The app's files in its support folder.
  static Future<AppFiles> open() async =>
      AppFiles(AppFileRoots((await getApplicationSupportDirectory()).path));

  /// The database file, checked by the guard: sqlite opens it itself, past
  /// the guard, and keeps its journals beside it.
  ///
  /// A guard that refuses it stops the app from opening its tasks. One that
  /// does not work at all, on a device fsguard does not know (it fails to
  /// load, finds a call unsupported, an I/O error), is reported and passed:
  /// the path is the app's own, never taken from elsewhere, and without the
  /// database the app would not start.
  static Future<String> databasePath() async {
    final files = await open();
    try {
      return files.checkedDatabase();
    } on FsGuardError catch (error, stack) {
      if (refuses(error)) rethrow;
      _report(error, stack);
    } on Object catch (error, stack) {
      _report(error, stack);
    } finally {
      files.close();
    }
    return files.roots.database;
  }

  /// Whether [error] is the guard refusing a path, not the guard failing.
  @visibleForTesting
  static bool refuses(FsGuardError error) =>
      error.category == ErrorCategory.deniedByPolicy ||
      error.category == ErrorCategory.invalidPath;

  static void _report(Object error, StackTrace stack) =>
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'files'),
      );

  final AppFileRoots roots;

  /// Built on first use, so that one failing to load fails what uses it,
  /// such as attachments, not the app's start.
  Guard get guard => _guard ??= roots.guard();
  Guard? _guard;

  void close() {
    _guard?.close();
    _guard = null;
  }

  /// The database file, once the guard allows writing it.
  @visibleForTesting
  String checkedDatabase() {
    guard.check('write', roots.database);
    return roots.database;
  }

  /// Runs [body] in an isolate of its own, through a guard of the same
  /// roots plus [grants]: fsguard works synchronously, and copying a large
  /// file here would hold up frames. [body] must not capture objects an
  /// isolate cannot take, such as a ChangeNotifier.
  Future<T> run<T>(
    T Function(Guard guard) body, {
    Map<String, Perms> grants = const {},
  }) {
    final roots = this.roots;
    return Isolate.run(() {
      final guard = roots.guard();
      try {
        for (final MapEntry(key: path, value: perms) in grants.entries) {
          guard.grant(path, perms);
        }
        return body(guard);
      } finally {
        guard.close();
      }
    });
  }

  /// The file [path] in pieces, for an upload: a large one is never held
  /// whole. Opened when listened to, closed when done or cancelled.
  Stream<Uint8List> readChunks(String path) async* {
    final file = guard.open(path);
    try {
      while (true) {
        final chunk = file.read(_chunkSize);
        if (chunk.isEmpty) return;
        yield chunk;
      }
    } finally {
      file.close();
    }
  }

  /// Writes [data] into the new file [path] as it arrives, for a download;
  /// fails if [path] exists.
  Future<void> writeChunks(String path, Stream<List<int>> data) async {
    final file = guard.open(path, 'x');
    try {
      await for (final chunk in data) {
        file.write(chunk);
      }
      file.flush();
    } finally {
      file.close();
    }
  }

  static const _chunkSize = 64 * 1024;
}

/// Runs [body] through a guard of its own that may only read the one file
/// [path], such as one the system keeps for the app; null if [path] is no
/// file.
T? readingOnly<T>(String path, T Function(Guard guard) body) {
  final guard = Guard();
  try {
    try {
      guard.addRoot(path, perms: Perms.read);
      if (guard.metadata(path).kind != EntryKind.file) return null;
    } on FsGuardError {
      return null;
    }
    return body(guard);
  } finally {
    guard.close();
  }
}
