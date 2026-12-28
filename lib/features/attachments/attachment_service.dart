import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../sync/dav_client.dart';
import '../sync/nextcloud_account.dart';
import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import 'attachment_cleanup.dart' show AttachmentCleanup;
import 'nextcloud_files.dart';

/// Files of tasks: taken in, uploaded to Nextcloud, and kept at hand on
/// this device for previews, opening and dragging out.
///
/// A dropped file is copied into [_pendingDir] at once, so the task has it
/// even offline and the original may move. The next sync uploads it into
/// the app's folder in the user's Nextcloud ([NextcloudAccount.folder]) and
/// the task keeps only the link (iCalendar ATTACH), which other devices
/// download on demand into [_cacheDir].
///
/// On this device it only ever moves or deletes files in its own two
/// folders ([_isOwn]): a path in a task, from a backup of another device
/// say, never decides what goes.
class AttachmentService extends ChangeNotifier {
  AttachmentService({
    required this.store,
    required Directory directory,
    this.accounts,
    this._client,
  }) : _pendingDir = Directory('${directory.path}${_sep}pending'),
       _cacheDir = Directory('${directory.path}${_sep}cache');

  final TaskStore store;

  /// Null where no account can be stored; then files stay on this device.
  final AccountController? accounts;
  final Directory _pendingDir;
  final Directory _cacheDir;
  final HttpClient? _client;

  /// Downloads under way, by URL, so a preview and a drag share one.
  final _downloads = <String, Future<File>>{};

  /// Adds the files at [paths] to the task [taskId], after its existing
  /// attachments.
  Future<void> addFiles(String taskId, Iterable<String> paths) async {
    final added = <Attachment>[];
    for (final path in paths) {
      final source = File(path);
      // Folders and vanished files are skipped; there is nothing to link.
      if (!await source.exists()) continue;
      final name = source.uri.pathSegments.last;
      final folder = Directory(
        '${_pendingDir.path}$_sep${_stamp()}${added.length}',
      );
      await folder.create(recursive: true);
      final copy = await source.copy('${folder.path}$_sep$name');
      added.add(
        Attachment(
          name: name,
          pendingPath: copy.path,
          mimeType: mimeTypeOf(name),
          size: await copy.length(),
        ),
      );
    }
    final task = store.taskById(taskId);
    if (task == null || added.isEmpty) return;
    store.updateTask(taskId, attachments: [...task.attachments, ...added]);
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
    if (pending != null) await _deleteOwn(File(pending).parent);
  }

  /// [uploadPending] to [account]'s files; nothing before the account has
  /// its app folder.
  Future<void> uploadPendingFor(NextcloudAccount account) async {
    if (account.folder == null) return;
    final files = NextcloudFiles(account, client: _client);
    try {
      await uploadPending(files);
    } finally {
      if (_client == null) files.close();
    }
  }

  /// Uploads every attachment still only on this device; called before
  /// each sync, so the sync sends the links.
  ///
  /// A file the server refuses (too large, quota full) stays pending and
  /// the others go on, so one file cannot hold up every sync; losing the
  /// connection or the account ends the run, as it would the sync.
  Future<void> uploadPending(NextcloudFiles files) async {
    final tasks = [
      for (final list in store.lists)
        for (final task in store.tasksOf(list.id))
          if (task.attachments.any((a) => !a.isUploaded)) task,
    ];
    for (final task in tasks) {
      for (final attachment in task.attachments) {
        final pending = attachment.pendingPath;
        if (pending == null) continue;
        final file = File(pending);
        // Not a copy this device made, or the copy is gone (cleaned up by
        // the system): drop the entry, with nothing to upload or delete.
        if (!_isOwn(file) || !await file.exists()) {
          await remove(task.id, attachment);
          continue;
        }
        final Uri url;
        try {
          url = await files.upload(
            file,
            '${files.account.folder}/${remoteFolderOf(task)}/'
            '${attachment.name}',
          );
        } on DavException catch (error, stack) {
          if (error.failure != SyncFailure.server) rethrow;
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stack,
              library: 'attachments',
            ),
          );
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
        // Keep the bytes as the cached copy, so this device never
        // downloads its own file.
        final cached = _cacheFileOf(uploaded);
        await cached.parent.create(recursive: true);
        await file
            .rename(cached.path)
            .catchError((_) => file.copy(cached.path));
        await _deleteOwn(file.parent);
      }
    }
  }

  /// The file on this device, downloading it first if needed.
  ///
  /// Throws [StateError] for a link this app cannot fetch (another server,
  /// or no account), and DavException when the download fails.
  Future<File> localFile(Attachment attachment) {
    final pending = attachment.pendingPath;
    if (pending != null) return Future.value(File(pending));
    final url = attachment.url!;
    final cached = _cacheFileOf(attachment);
    if (cached.existsSync()) return Future.value(cached);
    final key = url.toString();
    // A block body: `remove` returns this very future, and whenComplete
    // would wait for it, i.e. for itself.
    return _downloads[key] ??= _download(url, cached, size: attachment.size)
        .whenComplete(() {
          _downloads.remove(key);
        });
  }

  /// The file if it is on this device already, without downloading.
  File? localFileNow(Attachment attachment) {
    final pending = attachment.pendingPath;
    if (pending != null) return File(pending);
    final cached = _cacheFileOf(attachment);
    return cached.existsSync() ? cached : null;
  }

  /// Whether [attachment] can be fetched with the account's credentials.
  bool canDownload(Attachment attachment) {
    if (attachment.pendingPath != null) return true;
    final account = accounts?.account;
    final url = attachment.url;
    return account != null && url != null && NextcloudFiles(account).owns(url);
  }

  Future<File> _download(Uri url, File target, {int? size}) async {
    final account = accounts?.account;
    if (account == null) throw StateError('no account');
    final files = NextcloudFiles(account, client: _client);
    try {
      if (!files.owns(url)) throw StateError('not in this account: $url');
      await files.download(url, target, size: size);
      await markFromInternet(target);
      notifyListeners();
      return target;
    } finally {
      if (_client == null) files.close();
    }
  }

  /// Marks a downloaded [file] that runs code as coming from the internet
  /// on Windows, as browsers do (its Zone.Identifier stream). A click opens
  /// it with its default app, which for a script or a program runs it;
  /// marked, Windows asks first, and Office opens macros switched off. A
  /// file in a shared task list may come from anyone who can edit it.
  @visibleForTesting
  static Future<void> markFromInternet(File file) async {
    if (!Platform.isWindows) return;
    final name = file.path.toLowerCase();
    final dot = name.lastIndexOf('.');
    if (dot < 0 || !_runsCode.contains(name.substring(dot + 1))) return;
    try {
      await File(
        '${file.path}:Zone.Identifier',
      ).writeAsString('[ZoneTransfer]\r\nZoneId=3\r\n');
    } on FileSystemException {
      // FAT and exFAT drives have no streams; nothing to mark there.
    }
  }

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
  Future<void> forgetCached(Uri url) => _deleteOwn(_cacheFolderOf(url));

  File _cacheFileOf(Attachment attachment) {
    final folder = _cacheFolderOf(attachment.url!);
    final file = File('${folder.path}$_sep${safeFileName(attachment.name)}');
    // Names are made safe where they come in; this holds even if one was
    // missed, since the copy may be opened and run.
    if (!isInside(file.path, folder.path)) {
      throw StateError('attachment name leaves its folder: ${attachment.name}');
    }
    return file;
  }

  Directory _cacheFolderOf(Uri url) {
    final hash = sha1.convert(utf8.encode(url.toString()));
    return Directory(
      '${_cacheDir.path}$_sep${hash.toString().substring(0, 16)}',
    );
  }

  /// Whether [entity] is inside one of this service's own folders.
  bool _isOwn(FileSystemEntity entity) =>
      isInside(entity.path, _pendingDir.path) ||
      isInside(entity.path, _cacheDir.path);

  /// Deletes [entity], only if it is inside this service's own folders.
  Future<void> _deleteOwn(FileSystemEntity entity) async {
    if (!_isOwn(entity)) return;
    try {
      await entity.delete(recursive: true);
    } on FileSystemException {
      // Locked by a viewer or gone already; the next cleanup gets it.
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
  final parts = File(path).absolute.path.split(RegExp(r'[\\/]'));
  if (parts.any((p) => p == '.' || p == '..')) return false;
  final base = Directory(
    folder,
  ).absolute.path.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty).toList();
  final inner = parts.where((p) => p.isNotEmpty).toList();
  if (inner.length <= base.length) return false;
  bool same(String a, String b) =>
      Platform.isWindows ? a.toLowerCase() == b.toLowerCase() : a == b;
  for (var i = 0; i < base.length; i++) {
    if (!same(inner[i], base[i])) return false;
  }
  return true;
}

final _sep = Platform.pathSeparator;

String _stamp() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
