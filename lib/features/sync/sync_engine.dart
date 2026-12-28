/// Two-way sync of lists and tasks with a CalDAV server.
library;

import '../tasks/data/task_database.dart';
import '../tasks/data/task_persistence.dart';
import '../tasks/domain/models.dart';
import 'calendar_colors.dart';
import 'dav_client.dart';
import 'ics/vtodo.dart';

/// Some items could not be synced, though the rest was. They are tried
/// again on the next run.
class SyncIncomplete implements Exception {
  const SyncIncomplete(this.problems);

  final List<String> problems;

  @override
  String toString() => 'SyncIncomplete(${problems.join('; ')})';
}

/// What one run changed, for tests and logs.
class SyncReport {
  int pulled = 0;
  int pushed = 0;
  int deleted = 0;

  @override
  String toString() => 'pulled $pulled, pushed $pushed, deleted $deleted';
}

/// Sync state of one task on this device.
class _Meta {
  _Meta({this.href, this.etag, this.base, this.deleted = false});

  String? href;
  String? etag;
  String? base;
  bool deleted;
}

typedef _Link = ({String href, String? token, String? storedToken});

/// Brings the local lists and tasks and the account's calendars in line.
///
/// Each list is a calendar collection and each task a VTODO resource in it
/// (RFC 4791). Conflicts are resolved field by field, without conflict
/// copies:
/// - an edit made here wins for the fields it touched, the server's
///   version for all others (see `mergeTask`);
/// - a deletion wins over an edit on the other side, except that a task
///   deleted on the server while it was edited here comes back, so no
///   typing is lost;
/// - uploads are conditional (If-Match), so a change made elsewhere in the
///   meantime is merged in instead of overwritten.
class SyncEngine {
  SyncEngine({
    required this.local,
    required this.dav,
    DateTime Function()? clock,
    this._stopped,
  }) : _clock = clock ?? DateTime.now;

  final TaskPersistence local;
  final DavClient dav;
  final DateTime Function() _clock;

  /// Asked between lists: true leaves the rest for the next run, which
  /// then counts as incomplete.
  final bool Function()? _stopped;

  final _meta = <String, _Meta>{};
  final _problems = <String>[];
  final _report = SyncReport();

  /// Runs one sync.
  ///
  /// Throws [DavException] when the server cannot be reached or refuses
  /// the account, and [SyncIncomplete] when only some items failed.
  Future<SyncReport> sync() async {
    await local.bindSyncAccount(
      '${dav.account.pathUser}@${dav.account.server}',
    );
    final snapshot = await local.syncSnapshot();
    for (final row in snapshot.tasks) {
      _meta[row.id] = _Meta(
        href: row.href,
        etag: row.etag,
        base: row.baseIcs,
        deleted: row.deleted,
      );
    }

    final remembered = dav.knowsCalendarHome;
    var home = await dav.calendarHome();
    List<RemoteCalendar> calendars;
    try {
      calendars = await dav.calendars(home);
    } on DavException {
      // A home found in an earlier run may have moved (an admin moved the
      // account, or the server changed); asking anew settles it.
      if (!remembered) rethrow;
      dav.forgetCalendarHome();
      home = await dav.calendarHome();
      calendars = await dav.calendars(home);
    }
    final gone = <String>{};
    final links = await _syncLists(home, snapshot.lists, calendars, gone);
    await _deleteTasks(gone);
    for (final MapEntry(key: listId, value: link) in links.entries) {
      if (_stopped?.call() ?? false) {
        _problems.add('stopped before every list was synced');
        break;
      }
      await _syncTasks(listId, link);
    }

    // Done means stored: whoever awaits this may read the database.
    await local.flush();
    if (_problems.isNotEmpty) throw SyncIncomplete(List.of(_problems));
    return _report;
  }

  Future<Map<String, _Link>> _syncLists(
    String home,
    List<ListRecord> rows,
    List<RemoteCalendar> calendars,
    Set<String> gone,
  ) async {
    final remote = {for (final calendar in calendars) calendar.href: calendar};
    final rowsById = {for (final row in rows) row.id: row};
    final links = <String, _Link>{};
    // A dismissed calendar counts as taken: neither a list made here nor
    // a new list from the server is linked to it.
    final claimed = await local.dismissedCalendars();

    for (final row in rows) {
      final href = row.remoteHref;
      if (href == null) {
        if (row.deleted) local.purgeList(row.id);
        continue;
      }
      final calendar = remote[href];
      claimed.add(href);
      if (row.deleted) {
        if (calendar != null) {
          if (!await _attempt(
            'delete list ${row.name}',
            () => dav.deleteTaskList(calendar),
          )) {
            continue;
          }
          // Its events stay, and with them the calendar, which would
          // otherwise come back as an empty list.
          if (!calendar.onlyTasks) await local.dismissCalendar(href);
        }
        gone.add(href);
        local.purgeList(row.id);
        continue;
      }
      if (calendar == null) {
        local.dropRemoteList(row.id);
        continue;
      }
      final current = local.currentLists
          .where((l) => l.id == row.id)
          .firstOrNull;
      if (current == null) continue;
      final remoteVersion = current.copyWith(
        name: calendar.name,
        color: listColorOf(calendar.color) ?? current.color,
      );
      // Unchanged on the server, under the same address: nothing to store,
      // which would otherwise be a write per list on every run.
      final merged = remoteVersion == current
          ? current
          : local.acceptRemoteList(remoteVersion, href: href);
      if (merged == null) continue;
      final edited =
          local.listDirty(row.id) &
          SyncField.maskOf([SyncField.name, SyncField.color]);
      if (edited != 0) {
        await _attempt('rename list ${merged.name}', () async {
          await dav.updateCalendar(
            href,
            name: merged.name,
            color: calendarColorOf(merged.color),
          );
          local.markListUploaded(merged, href: href);
        });
      }
      links[row.id] = (
        href: href,
        token: calendar.token,
        storedToken: row.syncToken,
      );
    }

    // Lists made here: a calendar of the same name is taken to be the same
    // list (the usual case when an existing account is added), anything
    // else gets a new calendar.
    for (final list in local.currentLists.toList()) {
      if (rowsById[list.id]?.remoteHref != null) continue;
      final match = calendars
          .where(
            (c) =>
                !claimed.contains(c.href) &&
                c.name.trim().toLowerCase() == list.name.trim().toLowerCase(),
          )
          .firstOrNull;
      if (match != null) {
        claimed.add(match.href);
        local.linkList(list.id, href: match.href);
        local.acceptRemoteList(
          list.copyWith(
            name: match.name,
            color: listColorOf(match.color) ?? list.color,
          ),
          href: match.href,
        );
        links[list.id] = (
          href: match.href,
          token: match.token,
          storedToken: null,
        );
        continue;
      }
      await _attempt('create list ${list.name}', () async {
        final href = await dav.makeCalendar(
          home,
          name: list.name,
          color: calendarColorOf(list.color),
        );
        local.markListUploaded(list, href: href);
        links[list.id] = (href: href, token: null, storedToken: null);
      });
    }

    // Calendars this device has not seen become lists, after the others.
    var order = local.currentLists.fold<int>(
      0,
      (max, l) => l.sortOrder > max ? l.sortOrder : max,
    );
    for (final calendar in calendars) {
      if (claimed.contains(calendar.href)) continue;
      order += sortOrderStep;
      final list = TaskList(
        id: newUid(),
        name: calendar.name,
        color: listColorOf(calendar.color) ?? ListColor.blue,
        icon: ListIcon.list,
        sortOrder: order,
      );
      local.acceptRemoteList(list, href: calendar.href);
      links[list.id] = (
        href: calendar.href,
        token: calendar.token,
        storedToken: null,
      );
    }
    return links;
  }

  /// Sends the deletions made here, except for tasks whose calendar was
  /// deleted with them.
  Future<void> _deleteTasks(Set<String> goneCalendars) async {
    for (final MapEntry(key: id, value: meta) in _meta.entries.toList()) {
      if (!meta.deleted) continue;
      final href = meta.href;
      if (href != null && !goneCalendars.contains(_collectionOf(href))) {
        final done = await _attempt(
          'delete task $id',
          () => _deleteRemote(href, meta.etag),
        );
        if (!done) continue;
        _report.deleted++;
      }
      local.purgeTask(id);
      _meta.remove(id);
    }
  }

  Future<void> _syncTasks(String listId, _Link link) async {
    final collection = link.href;
    final unchanged = link.token != null && link.token == link.storedToken;
    var complete = true;
    if (!unchanged) {
      complete = await _attempt(
        'read list $collection',
        () => _pull(listId, collection),
      );
    }

    var pushed = false;
    for (final task in local.currentTasks.toList()) {
      if (task.listId != listId) continue;
      final meta = _meta[task.id];
      if (local.taskDirty(task.id) == 0 && meta?.href != null) continue;
      pushed = true;
      await _attempt('save task ${task.title}', () => _push(task, collection));
    }
    // An upload changes the calendar's token; the next run lists the
    // ETags again, finds them all known and stores the new token then.
    if (complete && !pushed && link.token != link.storedToken) {
      local.setListToken(listId, link.token);
    }
  }

  Future<void> _pull(String listId, String collection) async {
    final etags = await dav.taskEtags(collection);
    final known = <String, String>{
      for (final MapEntry(key: id, value: meta) in _meta.entries)
        if (meta.href != null && _collectionOf(meta.href!) == collection)
          meta.href!: id,
    };
    final changed = [
      for (final MapEntry(key: href, value: etag) in etags.entries)
        if (known[href] == null || _meta[known[href]]?.etag != etag) href,
    ];
    for (final resource in await dav.fetch(collection, changed)) {
      final task = taskFromIcs(resource.ics, listId: listId);
      if (task == null) continue;
      final meta = _meta[task.id];
      if (meta != null && meta.deleted) continue;
      final accepted = local.acceptRemoteTask(
        task,
        href: resource.href,
        etag: resource.etag,
        ics: resource.ics,
      );
      if (accepted == null) {
        // Deleted here while this run was under way.
        await _deleteRemote(resource.href, resource.etag);
        local.purgeTask(task.id);
        _meta.remove(task.id);
        _report.deleted++;
        continue;
      }
      _meta[task.id] = _Meta(
        href: resource.href,
        etag: resource.etag,
        base: resource.ics,
      );
      _report.pulled++;
    }

    for (final MapEntry(key: href, value: id) in known.entries) {
      if (etags.containsKey(href)) continue;
      final meta = _meta[id];
      // Another collection may have taken the task over in this run.
      if (meta == null || meta.href != href) continue;
      if (meta.deleted) {
        local.purgeTask(id);
        _meta.remove(id);
        continue;
      }
      local.dropRemoteTask(id);
      if (local.taskDirty(id) != 0) {
        _meta[id] = _Meta();
      } else {
        _meta.remove(id);
      }
    }
  }

  Future<void> _push(Task task, String collection) async {
    final meta = _meta[task.id] ?? _Meta();
    final oldHref = meta.href;
    final inPlace = oldHref != null && _collectionOf(oldHref) == collection;
    final href = inPlace ? oldHref : '$collection${_resourceName(task.id)}';
    var etag = inPlace ? meta.etag : null;
    var base = meta.base;
    var sending = task;

    // Two tries: the second after merging a version saved elsewhere in the
    // meantime.
    for (var attempt = 0; attempt < 2; attempt++) {
      final ics = writeTaskIcs(sending, base: base, now: _clock());
      try {
        final newEtag = await dav.put(href, ics, etag: etag);
        local.markTaskUploaded(sending, href: href, etag: newEtag, ics: ics);
        _meta[task.id] = _Meta(href: href, etag: newEtag, base: ics);
        _report.pushed++;
        // Moved to another list: the copy in the old calendar goes.
        if (!inPlace && oldHref != null) {
          await _deleteRemote(oldHref, meta.etag);
        }
        return;
      } on PreconditionFailed {
        final theirs = await dav.get(href);
        if (theirs == null) {
          etag = null;
          continue;
        }
        final remote = taskFromIcs(theirs.ics, listId: task.listId);
        final merged = remote == null
            ? null
            : local.acceptRemoteTask(
                remote,
                href: href,
                etag: theirs.etag,
                ics: theirs.ics,
              );
        if (merged == null) return;
        etag = theirs.etag;
        base = theirs.ics;
        sending = merged;
      }
    }
    _problems.add('task ${task.id} kept changing on the server');
  }

  /// Deletes [href]; a deletion wins over a change made elsewhere.
  Future<void> _deleteRemote(String href, String? etag) async {
    try {
      await dav.delete(href, etag: etag);
    } on PreconditionFailed {
      await dav.delete(href);
    }
  }

  /// Runs one item's requests. A failure that is about this item only is
  /// noted and the sync goes on; losing the connection or the account
  /// stops it.
  Future<bool> _attempt(String what, Future<void> Function() work) async {
    try {
      await work();
      return true;
    } on DavException catch (error) {
      if (error.failure != SyncFailure.server) rethrow;
      _problems.add('$what: ${error.detail ?? error.failure.name}');
      return false;
    }
  }

  String _collectionOf(String href) =>
      href.substring(0, href.lastIndexOf('/', href.length - 2) + 1);

  /// The task's file name: its UID when that is a safe path segment, as
  /// other clients do, else a fresh one.
  String _resourceName(String uid) =>
      RegExp(r'^[A-Za-z0-9._-]{1,200}$').hasMatch(uid)
      ? '$uid.ics'
      : '${newUid()}.ics';
}
