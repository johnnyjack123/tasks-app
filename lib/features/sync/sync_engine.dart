/// Two-way sync of lists and tasks with a CalDAV server.
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../tasks/data/task_database.dart';
import '../tasks/data/task_persistence.dart';
import '../tasks/domain/models.dart';
import 'calendar_colors.dart';
import 'dav_client.dart';
import 'ics/vtodo.dart';
import 'nextcloud_account.dart';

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

  /// See [TaskPersistence.staleCopies].
  var _stale = <String, StaleCopy>{};

  /// Tasks a list no longer had, as href and id, settled once every list
  /// is read ([_settleMissing]).
  final _missing = <(String, String)>[];

  /// Whether sync data bound to [bound] (`user@server`) belongs to
  /// [account] all the same: the server's paths name a user whatever the
  /// case, an account saved before the app learnt the server's id for its
  /// user was bound under the name it signs in with, and http and https
  /// reach the same Nextcloud.
  @visibleForTesting
  static bool isSameSyncAccount(String bound, NextcloudAccount account) {
    // The address holds no "@"; a user name may (an email address).
    final at = bound.lastIndexOf('@');
    if (at < 0) return false;
    final user = bound.substring(0, at).toLowerCase();
    final server = Uri.tryParse(bound.substring(at + 1));
    return server != null &&
        _placeOf(server) == _placeOf(account.server) &&
        {
          account.user,
          ?account.userId,
        }.any((name) => name.toLowerCase() == user);
  }

  /// [server] without its scheme, and with its port only where one is
  /// given that is not its scheme's own.
  static String _placeOf(Uri server) {
    final port = server.hasPort ? ':${server.port}' : '';
    final path = server.path.replaceFirst(RegExp(r'/+$'), '');
    return '${server.host.toLowerCase()}$port$path';
  }

  /// Runs one sync.
  ///
  /// Throws [DavException] when the server cannot be reached or refuses
  /// the account, and [SyncIncomplete] when only some items failed.
  Future<SyncReport> sync() async {
    await local.bindSyncAccount(
      '${dav.account.pathUser}@${dav.account.server}',
      sameAs: (bound) => isSameSyncAccount(bound, dav.account),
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
    if (!await local.zonesReread()) _rereadZones(snapshot.tasks);
    _stale = await local.staleCopies();
    final gone = <String>{};
    final links = await _syncLists(home, snapshot.lists, calendars, gone);
    await _deleteTasks(gone);
    // Every list is read before any is written. A task another device
    // moved is then found in its new list before its absence from the old
    // one counts as a deletion, which would send it up there again, and
    // the old copy's changes are in before the task goes anywhere.
    final complete = <String>{};
    for (final MapEntry(key: listId, value: link) in links.entries) {
      if (_stop()) break;
      if (await _pullList(listId, link)) complete.add(listId);
    }
    if (complete.length == links.length) {
      _settleMissing();
    } else {
      _deferMissing(links, complete);
    }
    for (final MapEntry(key: listId, value: link) in links.entries) {
      if (_stop()) break;
      await _pushList(listId, link, complete: complete.contains(listId));
    }
    if (!_stop()) await _deleteStaleCopies(gone);
    await local.setStaleCopies(_stale);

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

  /// Reads once more each task whose last known text gives a time in a
  /// zone (TZID), which was taken as local before 0.24.0, and takes the
  /// moment it really names, unless the due date was edited here since.
  void _rereadZones(List<TaskRecord> rows) {
    final tasks = {for (final task in local.currentTasks) task.id: task};
    for (final row in rows) {
      final base = row.baseIcs;
      final href = row.href;
      final task = tasks[row.id];
      if (base == null || href == null || task == null || row.deleted) {
        continue;
      }
      if (!base.contains('TZID=')) continue;
      if (local.taskDirty(row.id) & SyncField.dueDate.bit != 0) continue;
      final read = taskFromIcs(base, listId: task.listId);
      if (read == null ||
          (read.dueDate == task.dueDate && read.dueTime == task.dueTime)) {
        continue;
      }
      local.acceptRemoteTask(read, href: href, etag: row.etag, ics: base);
    }
    unawaited(local.markZonesReread());
  }

  /// Checked between lists: true leaves the rest for the next run.
  bool _stop() {
    if (!(_stopped?.call() ?? false)) return false;
    if (_problems.isEmpty || _problems.last != _stoppedProblem) {
      _problems.add(_stoppedProblem);
    }
    return true;
  }

  static const _stoppedProblem = 'stopped before every list was synced';

  /// Reads the list's changes; true if all of them came.
  Future<bool> _pullList(String listId, _Link link) async {
    final unchanged = link.token != null && link.token == link.storedToken;
    if (unchanged) return true;
    var whole = false;
    final read = await _attempt(
      'read list ${link.href}',
      () async => whole = await _pull(listId, link.href),
    );
    return read && whole;
  }

  Future<void> _pushList(
    String listId,
    _Link link, {
    required bool complete,
  }) async {
    var pushed = false;
    for (final task in local.currentTasks.toList()) {
      if (task.listId != listId) continue;
      final meta = _meta[task.id];
      if (local.taskDirty(task.id) == 0 && meta?.href != null) continue;
      pushed = true;
      await _attempt('save task ${task.title}', () => _push(task, link.href));
    }
    // An upload changes the calendar's token; the next run lists the
    // ETags again, finds them all known and stores the new token then.
    if (complete && !pushed && link.token != link.storedToken) {
      local.setListToken(listId, link.token);
    }
  }

  /// Where tasks live now, by href.
  Set<String> get _current => {for (final meta in _meta.values) ?meta.href};

  /// A copy left behind by a move, unless the task lives there again (its
  /// move never went up).
  bool _isStale(String href, Set<String> current) =>
      _stale.containsKey(href) && !current.contains(href);

  /// Reads the changes of [collection]; false if the server left out some
  /// it was asked for, so its token is not stored and the next run asks
  /// again.
  Future<bool> _pull(String listId, String collection) async {
    final etags = await dav.taskEtags(collection);
    final current = _current;
    final known = <String, String>{
      for (final MapEntry(key: id, value: meta) in _meta.entries)
        if (meta.href != null && _collectionOf(meta.href!) == collection)
          meta.href!: id,
    };
    final changed = [
      for (final MapEntry(key: href, value: etag) in etags.entries)
        if (!_isStale(href, current) &&
            (known[href] == null || _meta[known[href]]?.etag != etag))
          href,
    ];
    // A copy left behind, changed elsewhere since it was last seen: its
    // changes join the task in its new list. Never the task itself.
    final staleChanged = [
      for (final MapEntry(key: href, value: etag) in etags.entries)
        if (_isStale(href, current) && _stale[href]!.etag != etag) href,
    ];
    for (final href in _stale.keys.toList()) {
      if (_collectionOf(href) == collection && !etags.containsKey(href)) {
        _stale.remove(href);
      }
    }
    final asked = [...changed, ...staleChanged];
    final resources = await dav.fetch(collection, asked);
    final came = {for (final resource in resources) _hrefKey(resource.href)};
    for (final resource in resources) {
      if (staleChanged.contains(resource.href)) {
        _adoptOldCopy(resource.href, resource.ics);
        _stale[resource.href] = StaleCopy(
          etag: resource.etag,
          base: resource.ics,
        );
        continue;
      }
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
      if (!etags.containsKey(href)) _missing.add((href, id));
    }
    return asked.every((href) => came.contains(_hrefKey(href)));
  }

  /// Compares hrefs as the server may write them: encoded or not.
  String _hrefKey(String href) {
    final path = dav.canonical(href);
    try {
      return Uri.decodeFull(path);
    } on ArgumentError {
      return path;
    } on FormatException {
      // Escapes that are no UTF-8 (%FF): compared as sent.
      return path;
    }
  }

  /// Tasks gone from their list, now that every list is read: one found
  /// in another list was moved there; the others were deleted on the
  /// server, and go here too unless edited since ([TaskPersistence.
  /// dropRemoteTask]).
  void _settleMissing() {
    for (final (href, id) in _missing) {
      final meta = _meta[id];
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
    _missing.clear();
  }

  /// Leaves the tasks gone from their list for a run that reads every
  /// list: one stopped, or with a list the server would not give, may not
  /// have read the list a task was moved to, and counting it as deleted
  /// would send it, edited here, up into its old list again. The lists
  /// they are gone from keep their old token, so that run finds them gone
  /// again.
  void _deferMissing(Map<String, _Link> links, Set<String> complete) {
    final from = {for (final (href, _) in _missing) _collectionOf(href)};
    complete.removeWhere((listId) => from.contains(links[listId]!.href));
    _missing.clear();
  }

  /// Deletes the copies moves left behind ([TaskPersistence.staleCopies]).
  /// One changed elsewhere since it was read gives its changes to the task
  /// first; one whose calendar is gone needs nothing.
  ///
  /// One the server refuses to delete (a task moved out of a calendar
  /// shared read-only) stays known as left behind, so that reading its
  /// calendar does not move the task back there, and is asked for again
  /// each run, quietly: the move here is done, and calling every run
  /// failed would hold back nothing but the places and settings.
  Future<void> _deleteStaleCopies(Set<String> goneCalendars) async {
    final current = _current;
    for (final MapEntry(key: href, value: StaleCopy(:etag)) in Map.of(
      _stale,
    ).entries) {
      if (current.contains(href)) continue;
      if (goneCalendars.contains(_collectionOf(href))) {
        _stale.remove(href);
        continue;
      }
      var refused = false;
      final done = await _attempt('delete the old copy $href', () async {
        try {
          try {
            await dav.delete(href, etag: etag);
          } on PreconditionFailed {
            if (await dav.get(href) case final theirs?) {
              _adoptOldCopy(href, theirs.ics);
            }
            await dav.delete(href);
          }
        } on DeleteRefused {
          refused = true;
        }
      });
      if (done && !refused) _stale.remove(href);
    }
  }

  /// Takes what the copy left at [href] by a move, now [ics], changed since
  /// it was last seen into its task ([TaskPersistence.adoptEditsOf]).
  void _adoptOldCopy(String href, String ics) {
    final theirs = taskFromIcs(ics, listId: '');
    if (theirs == null) return;
    final base = switch (_stale[href]?.base) {
      final String seen => taskFromIcs(seen, listId: ''),
      null => null,
    };
    local.adoptEditsOf(theirs, base: base);
  }

  Future<void> _push(Task task, String collection) async {
    final meta = _meta[task.id] ?? _Meta();
    final oldHref = meta.href;
    final inPlace = oldHref != null && _collectionOf(oldHref) == collection;
    final href = inPlace ? oldHref : '$collection${_resourceName(task.id)}';
    var etag = inPlace ? meta.etag : null;
    var base = meta.base;
    var sending = task;
    if (!inPlace) {
      // Moved back to where a copy of it was left: that copy is its own.
      if (_stale.containsKey(href)) etag = _stale.remove(href)!.etag;
      if (oldHref != null) {
        // Noted before the upload, which may reach the server unanswered:
        // the old copy must go even then, and never be taken for a move
        // back by another device.
        _stale[oldHref] = StaleCopy(etag: meta.etag, base: meta.base);
        await local.setStaleCopies(_stale);
      }
    }

    // Two tries: the second after merging a version saved elsewhere in the
    // meantime.
    for (var attempt = 0; attempt < 2; attempt++) {
      final ics = writeTaskIcs(sending, base: base, now: _clock());
      try {
        final newEtag = await dav.put(href, ics, etag: etag);
        local.markTaskUploaded(sending, href: href, etag: newEtag, ics: ics);
        _meta[task.id] = _Meta(href: href, etag: newEtag, base: ics);
        _report.pushed++;
        // Moved to another list: the copy in the old calendar goes at the
        // end of the run (_deleteStaleCopies).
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
  /// other clients do, else one made from it. The same on every try, so
  /// an upload whose answer was lost is replaced by the next, not doubled.
  String _resourceName(String uid) =>
      RegExp(r'^[A-Za-z0-9._-]{1,200}$').hasMatch(uid)
      ? '$uid.ics'
      : '${sha256.convert(utf8.encode(uid))}.ics';
}
