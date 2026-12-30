import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, FileSystemException, HttpClient, Platform;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:fsguard/fsguard.dart';
import 'package:path/path.dart' as p;

import '../../platform/app_files.dart';
import '../sync/dav_client.dart';
import '../sync/nextcloud_account.dart';
import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import 'attachment_cleanup.dart' show AttachmentCleanup;
import 'nextcloud_files.dart';

/// Thrown by [AttachmentService.addFiles] once the other files are added:
/// the files named [names] could not be read or copied.
class AttachmentsNotAdded implements Exception {
  const AttachmentsNotAdded(this.names);

  final List<String> names;

  @override
  String toString() => 'AttachmentsNotAdded($names)';
}

/// Files of tasks: taken in, uploaded to Nextcloud, and kept at hand on
/// this device for previews, opening and dragging out.
///
/// A dropped file is copied into [_pendingDir] at once, so the task has it
/// even offline and the original may move. The next sync uploads it into
/// the app's folder in the user's Nextcloud ([NextcloudAccount.folder]) and
/// the task keeps only the link (iCalendar ATTACH), which other devices
/// download on demand into [_cacheDir].
///
/// Every file goes through the app's guard ([AppFiles]), which lets this
/// service into its own folder only; a path in a task, from a backup of
/// another device say, never decides what is read or goes.
class AttachmentService extends ChangeNotifier {
  AttachmentService({
    required this.store,
    required this.files,
    this.accounts,
    this.stored,
    this._client,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final TaskStore store;
  final AppFiles files;

  /// Waits until the tasks' changes are in the database
  /// ([TaskPersistence.flush]): an uploaded file's copy here goes only
  /// once its new link is stored, or a crash in between would leave the
  /// task with neither.
  final Future<void> Function()? stored;
  final DateTime Function() _clock;

  /// Null where no account can be stored; then files stay on this device.
  final AccountController? accounts;
  final HttpClient? _client;

  String get _pendingDir => p.join(files.roots.attachments, 'pending');
  String get _cacheDir => p.join(files.roots.attachments, 'cache');
  Guard get _guard => files.guard;

  /// Downloads under way, by URL, so a preview and a drag share one.
  final _downloads = <String, Future<String>>{};

  /// Adds the files at [paths] to the task [taskId], after its existing
  /// attachments.
  ///
  /// Throws [AttachmentsNotAdded] after adding the others if some could not
  /// be read or copied.
  Future<void> addFiles(String taskId, Iterable<String> paths) async {
    final added = <Attachment>[];
    final failed = <String>[];
    for (final (index, path) in paths.indexed) {
      final name = p.basename(path);
      final ({String path, int size})? copy;
      try {
        copy = await _copyIn(
          files,
          path,
          p.join(_pendingDir, '${_stamp()}$index'),
          // The copy's name only; the task keeps the file's own. A name
          // Linux and Android allow may not be one Windows does, whose
          // rules the guard keeps everywhere ("Notes: May.pdf").
          safeFileName(name),
        );
      } on Object {
        // Unreadable, a link to where the app may not read, no room left.
        failed.add(name);
        continue;
      }
      // Folders and vanished files are skipped; there is nothing to link.
      if (copy == null) continue;
      added.add(
        Attachment(
          name: name,
          pendingPath: copy.path,
          mimeType: mimeTypeOf(name),
          size: copy.size,
        ),
      );
    }
    final task = store.taskById(taskId);
    if (task != null && added.isNotEmpty) {
      store.updateTask(taskId, attachments: [...task.attachments, ...added]);
    }
    if (failed.isNotEmpty) throw AttachmentsNotAdded(failed);
  }

  /// Copies the file [source] into [folder] as [name], in an isolate, as a
  /// large file would hold up frames; null for a folder or a file that is
  /// gone. Static, so the isolate gets nothing but these values.
  static Future<({String path, int size})?> _copyIn(
    AppFiles files,
    String source,
    String folder,
    String name,
  ) async {
    try {
      return await files.run((guard) {
        if (guard.metadata(source).kind != EntryKind.file) return null;
        guard.createDir(folder, parents: true);
        try {
          final target = safeJoin(folder, [name]);
          guard.copy(source, target);
          return (path: target, size: guard.metadata(target).size);
        } on Object {
          // Nothing would ever link to the folder or clean it up.
          try {
            guard.deleteDir(folder);
          } on FsGuardError {
            // Not empty after all; better kept than more deleted.
          }
          rethrow;
        }
      }, grants: {source: Perms.read});
    } on FsGuardError catch (error) {
      // The grant of a path that does not exist (any more).
      if (error.code == 'invalid-policy' || error.code == 'not-found') {
        return null;
      }
      rethrow;
    }
  }

  /// Removes [attachment] from [taskId]. The file in Nextcloud stays until
  /// no task has linked to it for a while ([AttachmentCleanup]).
  Future<void> remove(String taskId, Attachment attachment) async {
    final task = store.taskById(taskId);
    if (task == null) return;
    store.updateTask(
      taskId,
      attachments: [
        for (final a in task.attachments)
          if (a.key != attachment.key) a,
      ],
    );
    final pending = attachment.pendingPath;
    if (pending != null) _deleteOwnFolder(pending);
  }

  /// [uploadPending] to [account]'s files; nothing before the account has
  /// its app folder.
  Future<void> uploadPendingFor(NextcloudAccount account) async {
    if (account.folder == null) return;
    final remote = NextcloudFiles(account, client: _client);
    try {
      await uploadPending(remote);
    } on DavException {
      rethrow;
    } on Object catch (error, stack) {
      // A local failure, such as fsguard not loading on a device: the
      // files wait, and the tasks still sync.
      _report(error, stack);
    } finally {
      if (_client == null) remote.close();
    }
  }

  /// Uploads every attachment still only on this device; called before
  /// each sync, so the sync sends the links.
  ///
  /// A file the server refuses (too large, quota full) stays pending and
  /// the others go on, so one file cannot hold up every sync; losing the
  /// connection or the account ends the run, as it would the sync.
  Future<void> uploadPending(NextcloudFiles remote) async {
    _sweepPending();
    final tasks = [
      for (final list in store.lists)
        for (final task in store.tasksOf(list.id))
          if (task.attachments.any((a) => !a.isUploaded)) task,
    ];
    for (final task in tasks) {
      for (final attachment in task.attachments) {
        final pending = attachment.pendingPath;
        if (pending == null) continue;
        final int? size;
        try {
          size = _ownFolderOf(pending) == null ? null : _sizeOf(pending);
        } on FsGuardError catch (error, stack) {
          // The guard could not tell, as with a file held open: the file
          // stays pending for the next sync.
          _report(error, stack);
          continue;
        }
        // Not a copy this device made, or the copy is gone (cleaned up by
        // the system): drop the entry, with nothing to upload or delete.
        if (size == null) {
          await remove(task.id, attachment);
          continue;
        }
        final Uri url;
        try {
          url = await remote.upload(
            () => files.readChunks(pending),
            size,
            '${remote.account.folder}/${remoteFolderOf(task)}/'
            '${attachment.name}',
          );
        } on DavException catch (error, stack) {
          if (error.failure != SyncFailure.server) rethrow;
          _report(error, stack);
          continue;
        } on FsGuardError catch (error, stack) {
          // Reading the copy failed midway; tried again next time.
          _report(error, stack);
          continue;
        }
        // The task may have changed during the upload; swap just this one.
        final current = store.taskById(task.id);
        if (current == null) continue;
        final uploaded = attachment.uploaded(url);
        store.updateTask(
          task.id,
          attachments: [
            for (final a in current.attachments)
              a.key == attachment.key ? uploaded : a,
          ],
        );
        // Stopped here, the next sync uploads the file once more, which
        // the cleanup of unlinked files takes care of; nothing is lost.
        await stored?.call();
        try {
          // Keep the bytes as the cached copy, so this device never
          // downloads its own file.
          _keepAsCached(pending, _cachePathOf(uploaded));
        } on Object {
          // Left to a download when it is next wanted.
        }
        _deleteOwnFolder(pending);
      }
    }
  }

  /// The size of the own file [path]; null if it is gone or not the app's
  /// (a link out of its folder, say). Throws [FsGuardError] when the guard
  /// cannot tell, so a file is never given up for a passing failure.
  int? _sizeOf(String path) {
    try {
      final metadata = _guard.metadata(path);
      return metadata.kind == EntryKind.file ? metadata.size : null;
    } on FsGuardError catch (error) {
      if (_notOurs.contains(error.code)) return null;
      rethrow;
    }
  }

  static const _notOurs = {
    'not-found',
    'outside-roots',
    'denied-by-pattern',
    // The app's copies are plain files.
    'link-in-path',
    'special-file',
  };

  static void _report(Object error, StackTrace stack) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'attachments',
        ),
      );

  void _keepAsCached(String pending, String cached) {
    try {
      _guard.createDir(p.dirname(cached), parents: true, existOk: true);
      _guard.rename(pending, cached, overwrite: true);
    } on FsGuardError {
      // Held open by a viewer, say: a copy does as well; else the next
      // preview downloads it.
      try {
        _guard.copy(pending, cached, overwrite: true);
      } on FsGuardError {
        // Left to the download.
      }
    }
  }

  /// The path of the file on this device, downloading it first if needed.
  ///
  /// Throws [StateError] for a link this app cannot fetch (another server,
  /// or no account), DavException when the download fails, and
  /// [FsGuardError] for a copy outside the app's folder. The path goes to
  /// code that opens the file itself (a preview, the system's app for it,
  /// a drag), so it is checked as readable first.
  Future<String> localPath(Attachment attachment) => Future.sync(() {
    final pending = attachment.pendingPath;
    if (pending != null) return _readable(pending);
    final url = attachment.url!;
    final cached = _cachePathOf(attachment);
    if (_exists(cached)) return _readable(cached);
    final key = url.toString();
    // A block body: `remove` returns this very future, and whenComplete
    // would wait for it, i.e. for itself.
    return _downloads[key] ??= _download(url, cached, size: attachment.size)
        .whenComplete(() {
          unawaited(_downloads.remove(key));
        });
  });

  /// The path if the file is on this device already, without downloading.
  ///
  /// Asked while a task's details are built: whatever goes wrong only
  /// means the file is not at hand, never a section that fails to show.
  String? localPathNow(Attachment attachment) {
    try {
      final pending = attachment.pendingPath;
      if (pending != null) return _readable(pending);
      final cached = _cachePathOf(attachment);
      return _exists(cached) ? _readable(cached) : null;
    } on Object {
      return null;
    }
  }

  String _readable(String path) {
    _guard.check('read', path);
    return path;
  }

  bool _exists(String path) {
    try {
      return _guard.exists(path);
    } on FsGuardError {
      return false;
    }
  }

  /// Whether [attachment] can be fetched with the account's credentials.
  bool canDownload(Attachment attachment) {
    if (attachment.pendingPath != null) return true;
    final account = accounts?.account;
    final url = attachment.url;
    return account != null && url != null && NextcloudFiles(account).owns(url);
  }

  Future<String> _download(Uri url, String target, {int? size}) async {
    final account = accounts?.account;
    if (account == null) throw StateError('no account');
    final remote = NextcloudFiles(account, client: _client);
    try {
      if (!remote.owns(url)) throw StateError('not in this account: $url');
      _guard.createDir(p.dirname(target), parents: true, existOk: true);
      // Replaced only once complete, so a broken download is never taken
      // for the file.
      final partial = '$target.part';
      if (_guard.exists(partial)) _guard.deleteFile(partial);
      try {
        await remote.download(
          url,
          (body) => files.writeChunks(partial, body),
          size: size,
        );
        markFromInternet(partial);
      } on Object {
        try {
          if (_exists(partial)) _guard.deleteFile(partial);
        } on FsGuardError {
          // Replaced by the next download.
        }
        rethrow;
      }
      _guard.rename(partial, target, overwrite: true);
      notifyListeners();
      return target;
    } finally {
      if (_client == null) remote.close();
    }
  }

  /// Marks a downloaded [path] that runs code as coming from the internet
  /// on Windows, as browsers do (its Zone.Identifier stream). A click opens
  /// it with its default app, which for a script or a program runs it;
  /// marked, Windows asks first, and Office opens macros switched off. A
  /// file in a shared task list may come from anyone who can edit it.
  @visibleForTesting
  void markFromInternet(String path) {
    if (!Platform.isWindows) return;
    var name = path.toLowerCase();
    if (name.endsWith('.part')) name = name.substring(0, name.length - 5);
    final dot = name.lastIndexOf('.');
    if (dot < 0 || !_runsCode.contains(name.substring(dot + 1))) return;
    // fsguard has no alternate data streams: the file itself is checked,
    // then its stream written directly.
    _guard.check('write', path);
    final stream = '$path:Zone.Identifier';
    try {
      // fsguard: allow(the Zone.Identifier stream of a file just checked)
      File(stream).writeAsStringSync(_internetZone, flush: true);
    } on FileSystemException {
      // FAT and exFAT drives have no streams; nothing to mark there.
    }
  }

  static const _internetZone = '[ZoneTransfer]\r\nZoneId=3\r\n';

  static const _runsCode = {
    'exe',
    'com',
    'scr',
    'pif',
    'msi',
    'msp',
    'cpl',
    'bat',
    'cmd',
    'ps1',
    'psm1',
    'vbs',
    'vbe',
    'js',
    'jse',
    'wsf',
    'wsh',
    'hta',
    'lnk',
    'url',
    'reg',
    'jar',
    'appref-ms',
    'settingcontent-ms',
    'docm',
    'dotm',
    'xlsm',
    'xltm',
    'xlam',
    'pptm',
    'potm',
    'ppam',
    'one',
    'iso',
    'img',
    'vhd',
    'vhdx',
  };

  /// Drops this device's copy of the file at [url], deleted in Nextcloud.
  Future<void> forgetCached(Uri url) async =>
      _deleteFolder(_cacheFolderOf(url));

  String _cachePathOf(Attachment attachment) {
    try {
      // Names are made safe where they come in; safeJoin refuses one that
      // was missed, since the copy may be opened and run.
      return safeJoin(_cacheFolderOf(attachment.url!), [
        safeFileName(attachment.name),
      ]);
    } on FsGuardError {
      throw StateError('attachment name leaves its folder: ${attachment.name}');
    }
  }

  String _cacheFolderOf(Uri url) {
    final hash = sha1.convert(utf8.encode(url.toString()));
    return p.join(_cacheDir, hash.toString().substring(0, 16));
  }

  /// The folder of [path] if it is a file this service made: directly in
  /// a folder of its own in [_pendingDir] or [_cacheDir]; else null.
  String? _ownFolderOf(String path) {
    final folder = p.dirname(path);
    final parent = p.dirname(folder);
    final own =
        isInside(path, folder) &&
        (p.equals(parent, _pendingDir) || p.equals(parent, _cacheDir));
    return own ? folder : null;
  }

  /// Deletes the copies no task links to, a week after they were made:
  /// those of tasks deleted before their files went up, and folders left
  /// by a copy or a deletion that failed. A week, so that a file being
  /// added (copied, not on its task yet) or a deletion that may still be
  /// undone keeps its copy.
  void _sweepPending() {
    final linked = [
      for (final task in store.allTasks)
        for (final attachment in task.attachments)
          if (attachment.pendingPath case final path?) ?_ownFolderOf(path),
    ];
    final List<DirEntry> entries;
    try {
      entries = _guard.listDir(_pendingDir);
    } on FsGuardError {
      // None made yet, or not readable now: the next sync looks again.
      return;
    }
    final before = _clock().subtract(const Duration(days: 7));
    for (final entry in entries) {
      if (entry.kind != EntryKind.dir) continue;
      if (linked.any((folder) => p.equals(folder, entry.path))) continue;
      try {
        if (_guard.metadata(entry.path).modified.isAfter(before)) continue;
      } on FsGuardError {
        continue;
      }
      _deleteFolder(entry.path);
    }
  }

  /// Deletes the folder of the own file [path], with what is in it.
  void _deleteOwnFolder(String path) {
    final folder = _ownFolderOf(path);
    if (folder != null) _deleteFolder(folder);
  }

  /// Deletes the files in [folder], then [folder]; one level only, as the
  /// service puts nothing deeper. Fails quietly: a file held by a viewer,
  /// or gone already, waits for the next cleanup.
  void _deleteFolder(String folder) {
    try {
      for (final entry in _guard.listDir(folder)) {
        if (entry.kind == EntryKind.file) _guard.deleteFile(entry.path);
      }
      _guard.deleteDir(folder);
    } on FsGuardError {
      // Left for later.
    }
  }
}

/// The task's folder in Nextcloud: readable, and unique by the id prefix,
/// so two tasks of the same name never share files.
String remoteFolderOf(Task task) {
  final title = task.title
      .replaceAll(RegExp(r'[\\/:*?"<>|#%\x00-\x1f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final short = title.length > 40 ? title.substring(0, 40).trim() : title;
  final id = task.id.replaceAll('-', '');
  final prefix = id.length > 8 ? id.substring(0, 8) : id;
  return short.isEmpty ? prefix : '$short ($prefix)';
}

/// Whether [path] lies below the folder [folder], both made absolute and
/// with no `.` or `..` in [path] that could lead out of it.
@visibleForTesting
bool isInside(String path, String folder) {
  if (p.split(path).any((s) => s == '.' || s == '..')) return false;
  // Case-insensitive on Windows, as its file systems are.
  return p.isWithin(p.absolute(folder), p.absolute(path));
}

String _stamp() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
