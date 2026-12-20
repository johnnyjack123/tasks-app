import 'dart:convert';

import '../sync/dav_client.dart';
import '../sync/nextcloud_account.dart';
import '../tasks/data/task_store.dart';
import 'attachment_service.dart' show remoteFolderOf;
import 'nextcloud_files.dart';

/// Deletes the files this app uploaded once no task has linked to them for
/// [delay]: their task was deleted, here or on another device, or the
/// attachment was removed.
///
/// Until then a task that comes back, from Nextcloud's trash for instance,
/// still finds its files; after that Nextcloud keeps them in its own trash
/// for a while longer. Only files in a task's folder in the app's folder
/// ([NextcloudAccount.folder]) are ever deleted, never a link to anything
/// else.
///
/// Each device notes on its own, after each sync, which links went
/// ([loadState]), so a deletion made elsewhere is noticed as well; a task
/// that synced back meanwhile keeps its files on every device.
class AttachmentCleanup {
  AttachmentCleanup({
    required this.store,
    required this.loadState,
    required this.saveState,
    this.forgetCached,
    this.delay = const Duration(days: 14),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final TaskStore store;

  /// This device's state, as [saveState] stored it; null at first.
  final Future<String?> Function() loadState;
  final Future<void> Function(String state) saveState;

  /// Drops this device's copy of a deleted file.
  final Future<void> Function(Uri url)? forgetCached;

  final Duration delay;
  final DateTime Function() _clock;

  /// [run] against [account]'s files, once it has its app folder.
  Future<void> runFor(NextcloudAccount account) async {
    if (account.folder == null) return;
    final files = NextcloudFiles(account);
    try {
      await run(files);
    } finally {
      files.close();
    }
  }

  /// Notes the links gone since the last run, and deletes the files whose
  /// link went [delay] ago or longer. Call it after a sync, so the tasks
  /// are the server's.
  ///
  /// A file the server will not delete (locked, shared to this user) is
  /// left where it is; losing the connection ends the run, and the next
  /// one goes on.
  Future<void> run(NextcloudFiles files) async {
    final now = _clock();
    final before = _CleanupState.decode(await loadState());
    final linked = _linked(files);
    final unlinked = <String, DateTime>{
      // On the first run nothing went yet: files of tasks deleted earlier
      // stay, as the app never knew them.
      for (final url in before?.linked ?? const <String>{})
        if (!linked.contains(url)) url: now,
    };
    before?.unlinked.forEach((url, since) {
      if (!linked.contains(url)) unlinked[url] = since;
    });

    final folders = <Uri>{};
    try {
      for (final MapEntry(key: url, value: since)
          in unlinked.entries.toList()) {
        if (now.difference(since) < delay) continue;
        final uri = Uri.parse(url);
        // Again, as in the app the tasks change meanwhile (an undo), and
        // the account may have changed since the link went.
        if (_linked(files).contains(url)) {
          linked.add(url);
          unlinked.remove(url);
          continue;
        }
        if (!isDeletable(files, uri)) {
          unlinked.remove(url);
          continue;
        }
        try {
          await files.delete(uri);
          folders.add(uri.resolve('.'));
          await forgetCached?.call(uri);
        } on DavException catch (error) {
          if (error.failure != SyncFailure.server) rethrow;
        }
        unlinked.remove(url);
      }
      // A task's folder goes with its last file; one that holds anything
      // else, put there by hand, stays.
      for (final folder in folders) {
        try {
          if (await files.isEmptyFolder(folder)) await files.delete(folder);
        } on DavException catch (error) {
          if (error.failure != SyncFailure.server) rethrow;
        }
      }
    } finally {
      await saveState(_CleanupState(linked, unlinked).encode());
    }
  }

  /// The files the tasks link to that this cleanup may delete later.
  Set<String> _linked(NextcloudFiles files) => {
    for (final task in store.allTasks)
      for (final attachment in task.attachments)
        if (attachment.url case final url? when isDeletable(files, url))
          url.toString(),
  };

  /// Whether [url] is a file this app uploaded: in a task's folder,
  /// `<title> (<id>)` ([remoteFolderOf]), in the app's folder. Not `data`,
  /// where places and settings sync.
  static bool isDeletable(NextcloudFiles files, Uri url) {
    if (!files.owns(url)) return false;
    final segments = url.pathSegments
        .where((s) => s.isNotEmpty)
        .skip(files.account.filesRoot.pathSegments.length)
        .toList();
    return segments.length == 3 &&
        segments[0] == files.account.folder &&
        _taskFolder.hasMatch(segments[1]) &&
        segments[2].isNotEmpty;
  }

  static final _taskFolder = RegExp(r'\([^()\s/]{1,8}\)$');
}

/// The links of the last run, and since when each gone one is gone.
class _CleanupState {
  const _CleanupState(this.linked, this.unlinked);

  final Set<String> linked;
  final Map<String, DateTime> unlinked;

  static _CleanupState? decode(String? json) {
    if (json == null) return null;
    try {
      final map = jsonDecode(json) as Map<String, Object?>;
      return _CleanupState(
        {for (final url in map['linked'] as List<Object?>) url as String},
        {
          for (final MapEntry(:key, :value)
              in (map['unlinked'] as Map<String, Object?>).entries)
            key: DateTime.parse(value as String),
        },
      );
    } on Object {
      // Unreadable: start again, as on the first run.
      return null;
    }
  }

  String encode() => jsonEncode({
    'linked': linked.toList()..sort(),
    'unlinked': {
      for (final MapEntry(:key, :value) in unlinked.entries)
        key: value.toUtc().toIso8601String(),
    },
  });
}
