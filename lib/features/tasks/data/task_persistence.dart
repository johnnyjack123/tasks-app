import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../sync/merge.dart';
import '../domain/models.dart';
import 'task_database.dart';
import 'task_store.dart';

/// Connects a [TaskStore] to the database: loads it at startup and writes
/// every change back.
///
/// Writes are coalesced: all changes made in one event-loop turn go to the
/// database in a single transaction, so rapid edits (typing notes, dragging)
/// stay cheap. Each write also records which fields changed, which the sync
/// later uses to merge conflicts field by field.
///
/// The sync goes through here too (the methods after [flush]), so the
/// store, this object's copy of the data and the database always agree,
/// even when the user edits while a sync is under way.
class TaskPersistence implements TaskStoreSink {
  TaskPersistence._(
    this._db,
    this._clock,
    this._lists,
    this._tasks,
    this._listDirty,
    this._taskDirty,
    this._deletedListIds,
    this._deletedTaskIds,
  );

  /// Reads all lists and tasks that are not deleted.
  static Future<TaskPersistence> open(
    TaskDatabase db, {
    DateTime Function()? clock,
  }) async {
    final lists = await db.select(db.listRecords).get();
    // Every column but the server's copy of each task (`baseIcs`, about a
    // kilobyte a task), which only the sync reads: this runs before the
    // app's first frame and in every background run. A row read without
    // it has it null.
    final table = db.taskRecords;
    final columns = [
      for (final column in table.$columns)
        if (column != table.baseIcs)
          column.escapedNameFor(db.typeMapping.dialect),
    ].join(', ');
    final tasks = [
      for (final row
          in await db
              .customSelect(
                'SELECT $columns FROM ${table.actualTableName}',
                readsFrom: {table},
              )
              .get())
        table.map(row.data),
    ];
    return TaskPersistence._(
      db,
      clock ?? DateTime.now,
      {
        for (final row in lists)
          if (!row.deleted) row.id: _listFromRecord(row),
      },
      {
        for (final row in tasks)
          if (!row.deleted) row.id: _taskFromRecord(row),
      },
      {
        for (final row in lists)
          if (!row.deleted && row.dirtyFields != 0) row.id: row.dirtyFields,
      },
      {
        for (final row in tasks)
          if (!row.deleted && row.dirtyFields != 0) row.id: row.dirtyFields,
      },
      {
        for (final row in lists)
          if (row.deleted) row.id,
      },
      {
        for (final row in tasks)
          if (row.deleted) row.id,
      },
    );
  }

  final TaskDatabase _db;
  final DateTime Function() _clock;

  /// The state the database has (or is about to have), to diff against.
  final Map<String, TaskList> _lists;
  final Map<String, Task> _tasks;

  /// [SyncField] masks of edits not uploaded yet, kept current with every
  /// edit, so a merge never misses one still on its way to the database.
  final Map<String, int> _listDirty;
  final Map<String, int> _taskDirty;

  /// Deleted here and not yet on the server, so an incoming server version
  /// does not bring them back.
  final Set<String> _deletedListIds;
  final Set<String> _deletedTaskIds;

  TaskStore? _store;
  // A counter, since a bare ChangeNotifier cannot be notified from outside.
  final _localEdits = ValueNotifier(0);

  /// Notifies after each local edit, never for changes from the server.
  Listenable get localEdits => _localEdits;

  final Map<String, _Pending<TaskList>> _pendingLists = {};
  final Map<String, _Pending<Task>> _pendingTasks = {};
  Future<void> _writing = Future.value();
  bool _scheduled = false;

  /// The sync's writes queued since the last local one, which run together
  /// in one transaction ([_enqueue]); null when none is open.
  List<Future<void> Function()>? _batch;
  Future<void>? _batchDone;

  /// Tasks from the server not yet handed to the store, which hears of a
  /// whole batch at once ([_applyRemoteTasks]).
  final Map<String, Task> _remoteTasks = {};
  bool _remoteScheduled = false;

  /// A store holding the loaded data that reports its changes back here.
  ///
  /// Repeating tasks left undone while nothing ran move on to today's date
  /// first ([TaskStore.catchUpRepeats]), in the app as in a background run.
  TaskStore createStore({DateTime Function()? clock}) => _store = TaskStore(
    lists: _lists.values,
    tasks: _tasks.values,
    clock: clock ?? _clock,
    sink: this,
  )..catchUpRepeats();

  @override
  void listsChanged(Iterable<TaskList> upserted, Iterable<TaskList> deleted) {
    for (final list in upserted) {
      final before = _lists[list.id];
      _lists[list.id] = list;
      final fields = before == null
          ? _allListFields
          : _changedListFields(before, list);
      _listDirty[list.id] = (_listDirty[list.id] ?? 0) | fields;
      _deletedListIds.remove(list.id);
      _pendingLists.putIfAbsent(list.id, _Pending.new)
        ..value = list
        ..deleted = false
        ..fields |= fields;
    }
    for (final list in deleted) {
      _lists.remove(list.id);
      _listDirty.remove(list.id);
      _deletedListIds.add(list.id);
      _pendingLists.putIfAbsent(list.id, _Pending.new)
        ..value = list
        ..deleted = true;
    }
    _schedule();
    _localEdits.value++;
  }

  @override
  void tasksChanged(Iterable<Task> upserted, Iterable<Task> deleted) {
    for (final task in upserted) {
      final before = _tasks[task.id];
      _tasks[task.id] = task;
      final fields = before == null
          ? _allTaskFields
          : _changedTaskFields(before, task);
      _taskDirty[task.id] = (_taskDirty[task.id] ?? 0) | fields;
      _deletedTaskIds.remove(task.id);
      _pendingTasks.putIfAbsent(task.id, _Pending.new)
        ..value = task
        ..deleted = false
        ..fields |= fields;
    }
    for (final task in deleted) {
      _tasks.remove(task.id);
      _taskDirty.remove(task.id);
      _deletedTaskIds.add(task.id);
      _pendingTasks.putIfAbsent(task.id, _Pending.new)
        ..value = task
        ..deleted = true;
    }
    _schedule();
    _localEdits.value++;
  }

  /// Writes everything pending; completes when it is on disk.
  Future<void> flush() {
    // Sync writes queued after this one must also run after it.
    _batch = null;
    _writing = _afterWriting(_write);
    return _writing;
  }

  /// Runs [next] once everything queued before it is done, also if that
  /// failed: one write the disk refused (busy, full) must not stop every
  /// later one. Whoever waits for the failed write still gets its error.
  Future<void> _afterWriting(Future<void> Function() next) =>
      _writing.then((_) => next(), onError: (Object _) => next());

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    // Nobody waits for this write; a refused one is logged and retried.
    scheduleMicrotask(
      () => flush().catchError((Object error) {
        debugPrint('Saving failed, retrying: $error');
      }),
    );
  }

  /// Runs [write] after everything queued before it, in order with the
  /// coalesced edits.
  ///
  /// The sync's writes queued one after another share a transaction: each
  /// on its own would be a commit, and a sync of 2,000 tasks thousands of
  /// them, with the user's edits waiting behind.
  Future<void> _enqueue(Future<void> Function() write) {
    if (_batch case final batch?) {
      batch.add(write);
      return _batchDone!;
    }
    final batch = _batch = [write];
    _writing = _batchDone = _afterWriting(() {
      // Writes queued from now on start the next batch.
      if (identical(_batch, batch)) _batch = null;
      return _db.transaction(() async {
        for (final write in batch) {
          await write();
        }
      });
    });
    return _writing;
  }

  /// Hands a task from the server to the store with the others of its
  /// batch: each hand-over notifies every listener (the sidebar's counts,
  /// the reminder planners), which a pull of hundreds of tasks would
  /// otherwise repeat hundreds of times.
  void _applyRemoteTask(Task task) {
    _remoteTasks[task.id] = task;
    if (_remoteScheduled) return;
    _remoteScheduled = true;
    scheduleMicrotask(_applyRemoteTasks);
  }

  /// Hands the tasks still waiting to the store; before any other change
  /// from the server, so the store sees them in order.
  void _applyRemoteTasks() {
    _remoteScheduled = false;
    if (_remoteTasks.isEmpty) return;
    final tasks = _remoteTasks.values.toList();
    _remoteTasks.clear();
    _store?.applyRemote(tasks: tasks);
  }

  // The sync's side. Values written to the database are computed when the
  // write runs, so edits made in between are never overwritten.

  /// All rows, deleted ones included, once pending edits are written.
  Future<({List<ListRecord> lists, List<TaskRecord> tasks})>
  syncSnapshot() async {
    await flush();
    return (
      lists: await _db.select(_db.listRecords).get(),
      tasks: await _db.select(_db.taskRecords).get(),
    );
  }

  Iterable<TaskList> get currentLists => _lists.values;
  Iterable<Task> get currentTasks => _tasks.values;
  int listDirty(String id) => _listDirty[id] ?? 0;
  int taskDirty(String id) => _taskDirty[id] ?? 0;

  /// Takes the server's version of a task, keeping fields edited here since
  /// the last upload (see [mergeTask]). Returns the task as it is now, or
  /// null if it was deleted here, which the server has yet to learn.
  Task? acceptRemoteTask(
    Task remote, {
    required String href,
    required String? etag,
    required String ics,
  }) {
    final id = remote.id;
    if (_deletedTaskIds.contains(id)) return null;
    final local = _tasks[id];
    final merged = local == null
        ? remote
        : mergeTask(remote: remote, local: local, dirty: taskDirty(id));
    if (merged != local) {
      _tasks[id] = merged;
      _pendingTasks[id]?.value = merged;
      _applyRemoteTask(merged);
    }
    unawaited(
      _enqueue(() async {
        final current = _tasks[id];
        if (current == null) return;
        final now = _clock().toUtc().millisecondsSinceEpoch;
        final row = _taskCompanion(current, createdAt: now, now: now).copyWith(
          href: Value(href),
          etag: Value(etag),
          baseIcs: Value(ics),
          dirtyFields: Value(taskDirty(id)),
        );
        // One statement, not a read for the creation time first: a task
        // already stored keeps its own.
        await _db
            .into(_db.taskRecords)
            .insert(
              row,
              onConflict: DoUpdate(
                (_) => row.copyWith(createdAt: const Value.absent()),
              ),
            );
      }),
    );
    return merged;
  }

  /// The server no longer has the task. It goes here too, unless it was
  /// edited since the last upload: then it is uploaded again as new.
  void dropRemoteTask(String id) {
    if (taskDirty(id) != 0 && _tasks.containsKey(id)) {
      _taskDirty[id] = _allTaskFields;
      unawaited(
        _enqueue(
          () => (_db.update(_db.taskRecords)..where((t) => t.id.equals(id)))
              .write(
                TaskRecordsCompanion(
                  href: const Value(null),
                  etag: const Value(null),
                  baseIcs: const Value(null),
                  dirtyFields: Value(taskDirty(id)),
                ),
              ),
        ),
      );
      return;
    }
    _tasks.remove(id);
    _taskDirty.remove(id);
    _pendingTasks.remove(id);
    _remoteTasks.remove(id);
    _applyRemoteTasks();
    _store?.applyRemote(removedTasks: [id]);
    unawaited(
      _enqueue(
        () => (_db.delete(_db.taskRecords)..where((t) => t.id.equals(id))).go(),
      ),
    );
  }

  /// [sent] reached the server as [ics] at [href]. Edits made since it was
  /// read stay marked for the next upload.
  void markTaskUploaded(
    Task sent, {
    required String href,
    required String? etag,
    required String ics,
  }) {
    if (_tasks[sent.id] == sent) _taskDirty.remove(sent.id);
    // Deleted here while its first upload was under way: its row went at
    // once, as nothing was on the server yet. A deleted row with the href
    // takes the deletion to the server with the next sync, also after a
    // restart, which forgets [_deletedTaskIds].
    final deleted = _deletedTaskIds.contains(sent.id);
    unawaited(
      _enqueue(() async {
        if (deleted) {
          final now = _clock().toUtc().millisecondsSinceEpoch;
          await _db
              .into(_db.taskRecords)
              .insertOnConflictUpdate(
                _taskCompanion(sent, createdAt: now, now: now).copyWith(
                  href: Value(href),
                  etag: Value(etag),
                  baseIcs: Value(ics),
                  deleted: const Value(true),
                  dirtyFields: const Value(0),
                ),
              );
          return;
        }
        await (_db.update(
          _db.taskRecords,
        )..where((t) => t.id.equals(sent.id))).write(
          TaskRecordsCompanion(
            href: Value(href),
            etag: Value(etag),
            baseIcs: Value(ics),
            dirtyFields: Value(taskDirty(sent.id)),
          ),
        );
      }),
    );
  }

  /// Takes into the task what [theirs], a copy of it left behind in the
  /// calendar it was moved out of, changed there meanwhile: each field not
  /// edited here that differs from [base], the copy as last seen, as an
  /// edit of this device's, so it goes up to the task's new place. The
  /// list stays. Null if the task is gone.
  ///
  /// Without [base] every field that differs counts as changed there.
  Task? adoptEditsOf(Task theirs, {Task? base}) {
    final id = theirs.id;
    final local = _tasks[id];
    if (local == null) return null;
    // A field the copy still has as it was: the task may have changed
    // since at its new place, here or elsewhere, and that stays.
    final changedThere = base == null
        ? _allTaskFields
        : _changedTaskFields(base, theirs);
    // Its date as it was is no later turn of a repeating task, which
    // mergeTask would take even over an edit.
    final dueThere = changedThere & SyncField.dueDate.bit != 0;
    final merged = mergeTask(
      remote: theirs.copyWith(
        listId: local.listId,
        dueDate: dueThere ? theirs.dueDate : local.dueDate,
        dueTime: dueThere ? theirs.dueTime : local.dueTime,
      ),
      local: local,
      dirty: taskDirty(id) | (_allTaskFields & ~changedThere),
    );
    final fields = _changedTaskFields(local, merged);
    if (fields == 0) return local;
    _tasks[id] = merged;
    _applyRemoteTask(merged);
    _taskDirty[id] = taskDirty(id) | fields;
    _pendingTasks.putIfAbsent(id, _Pending.new)
      ..value = merged
      ..deleted = false
      ..fields |= fields;
    _schedule();
    _localEdits.value++;
    return merged;
  }

  /// The deletion of a task reached the server.
  void purgeTask(String id) {
    _deletedTaskIds.remove(id);
    unawaited(
      _enqueue(
        () => (_db.delete(
          _db.taskRecords,
        )..where((t) => t.id.equals(id) & t.deleted)).go(),
      ),
    );
  }

  /// Takes the server's name and colour of a list (see [mergeList]), or
  /// adds a list the server has and this device does not. Returns the list
  /// as it is now, or null if it was deleted here.
  TaskList? acceptRemoteList(TaskList remote, {required String href}) {
    final id = remote.id;
    if (_deletedListIds.contains(id)) return null;
    final local = _lists[id];
    final merged = local == null
        ? remote
        : mergeList(remote: remote, local: local, dirty: listDirty(id));
    if (merged != local) {
      _lists[id] = merged;
      _pendingLists[id]?.value = merged;
      _applyRemoteTasks();
      _store?.applyRemote(lists: [merged]);
    }
    unawaited(
      _enqueue(() async {
        final current = _lists[id];
        if (current == null) return;
        await _db
            .into(_db.listRecords)
            .insertOnConflictUpdate(
              _listCompanion(current).copyWith(
                remoteHref: Value(href),
                dirtyFields: Value(listDirty(id)),
              ),
            );
      }),
    );
    return merged;
  }

  /// Connects a list made here to a calendar that already exists, whose
  /// name and colour then win.
  void linkList(String id, {required String href}) {
    _listDirty.remove(id);
    unawaited(
      _enqueue(() async {
        final current = _lists[id];
        if (current == null) return;
        await _db
            .into(_db.listRecords)
            .insertOnConflictUpdate(
              _listCompanion(current).copyWith(
                remoteHref: Value(href),
                dirtyFields: Value(listDirty(id)),
              ),
            );
      }),
    );
  }

  /// The server deleted the calendar; the list and its tasks go too.
  void dropRemoteList(String id) {
    final taskIds = [
      for (final task in _tasks.values)
        if (task.listId == id) task.id,
    ];
    _lists.remove(id);
    _listDirty.remove(id);
    _pendingLists.remove(id);
    for (final taskId in taskIds) {
      _tasks.remove(taskId);
      _taskDirty.remove(taskId);
      _pendingTasks.remove(taskId);
      _remoteTasks.remove(taskId);
    }
    _applyRemoteTasks();
    _store?.applyRemote(removedLists: [id], removedTasks: taskIds);
    unawaited(
      _enqueue(() async {
        await (_db.delete(
          _db.taskRecords,
        )..where((t) => t.listId.equals(id))).go();
        await (_db.delete(_db.listRecords)..where((l) => l.id.equals(id))).go();
      }),
    );
  }

  /// [sent] reached the server at [href].
  void markListUploaded(TaskList sent, {required String href}) {
    if (_lists[sent.id] == sent) _listDirty.remove(sent.id);
    // As for a task (markTaskUploaded): deleted while its calendar was
    // being made, the list's row went, and a deleted one has the next
    // sync delete the calendar instead of taking it for a new list.
    final deleted = _deletedListIds.contains(sent.id);
    unawaited(
      _enqueue(() async {
        if (deleted) {
          await _db
              .into(_db.listRecords)
              .insertOnConflictUpdate(
                _listCompanion(sent).copyWith(
                  remoteHref: Value(href),
                  deleted: const Value(true),
                  dirtyFields: const Value(0),
                ),
              );
          return;
        }
        await (_db.update(
          _db.listRecords,
        )..where((l) => l.id.equals(sent.id))).write(
          ListRecordsCompanion(
            remoteHref: Value(href),
            dirtyFields: Value(listDirty(sent.id)),
          ),
        );
      }),
    );
  }

  /// Remembers the calendar's change token from the last complete pull.
  void setListToken(String id, String? token) => _enqueue(
    () => (_db.update(_db.listRecords)..where((l) => l.id.equals(id))).write(
      ListRecordsCompanion(syncToken: Value(token)),
    ),
  );

  /// The deletion of a list reached the server, which took its tasks along.
  void purgeList(String id) {
    if (_lists.containsKey(id) && !_deletedListIds.contains(id)) {
      return _uploadAnew(id);
    }
    _deletedListIds.remove(id);
    unawaited(
      _enqueue(() async {
        await (_db.delete(
          _db.taskRecords,
        )..where((t) => t.listId.equals(id) & t.deleted)).go();
        await (_db.delete(
          _db.listRecords,
        )..where((l) => l.id.equals(id) & l.deleted)).go();
      }),
    );
  }

  /// The deletion of list [id] was undone while it reached the server: the
  /// calendar is gone, so the list and its tasks count as never uploaded
  /// and go up anew. Kept as they were, the next sync would find their
  /// calendar missing and drop them.
  void _uploadAnew(String id) {
    _listDirty[id] = _allListFields;
    for (final task in _tasks.values) {
      if (task.listId == id) _taskDirty[task.id] = _allTaskFields;
    }
    unawaited(
      _enqueue(
        () => _db.transaction(() async {
          await (_db.delete(
            _db.taskRecords,
          )..where((t) => t.listId.equals(id) & t.deleted)).go();
          await (_db.update(
            _db.taskRecords,
          )..where((t) => t.listId.equals(id))).write(
            TaskRecordsCompanion(
              href: const Value(null),
              etag: const Value(null),
              baseIcs: const Value(null),
              dirtyFields: Value(_allTaskFields),
            ),
          );
          await (_db.update(
            _db.listRecords,
          )..where((l) => l.id.equals(id))).write(
            ListRecordsCompanion(
              remoteHref: const Value(null),
              syncToken: const Value(null),
              dirtyFields: Value(_allListFields),
            ),
          );
        }),
      ),
    );
  }

  /// Calendars that hold events as well, whose list the user deleted here:
  /// their tasks were deleted and the calendar kept, and they do not
  /// become lists again.
  Future<Set<String>> dismissedCalendars() async {
    final row = await (_db.select(
      _db.settingRecords,
    )..where((s) => s.key.equals(_dismissedKey))).getSingleOrNull();
    if (row == null) return {};
    try {
      return {...(jsonDecode(row.value) as List).cast<String>()};
    } on Object {
      return {};
    }
  }

  /// Adds [href] to [dismissedCalendars].
  Future<void> dismissCalendar(String href) async {
    final dismissed = await dismissedCalendars()
      ..add(href);
    await _enqueue(
      () => _db
          .into(_db.settingRecords)
          .insertOnConflictUpdate(
            SettingRecordsCompanion(
              key: const Value(_dismissedKey),
              value: Value(jsonEncode(dismissed.toList())),
            ),
          ),
    );
  }

  static const _dismissedKey = 'sync.dismissedCalendars';

  /// Copies of moved tasks left in the calendar they were moved out of, by
  /// href: the sync deletes them and keeps them out of the tasks until
  /// then. Stored, so a move cut short (a lost answer, a failed deletion)
  /// is finished by a later run, not taken for a move back by another
  /// device.
  Future<Map<String, StaleCopy>> staleCopies() async {
    final row = await (_db.select(
      _db.settingRecords,
    )..where((s) => s.key.equals(_staleKey))).getSingleOrNull();
    if (row == null) return {};
    try {
      return {
        for (final MapEntry(:key, :value)
            in (jsonDecode(row.value) as Map).cast<String, Object?>().entries)
          key: switch (value) {
            {'etag': final String? etag, 'base': final String? base} =>
              StaleCopy(etag: etag, base: base),
            // Before 0.26.1: the ETag alone.
            final String? etag => StaleCopy(etag: etag),
            _ => const StaleCopy(),
          },
      };
    } on Object {
      return {};
    }
  }

  /// Replaces [staleCopies].
  Future<void> setStaleCopies(Map<String, StaleCopy> copies) => _enqueue(
    () => copies.isEmpty
        ? (_db.delete(
            _db.settingRecords,
          )..where((s) => s.key.equals(_staleKey))).go()
        : _db
              .into(_db.settingRecords)
              .insertOnConflictUpdate(
                SettingRecordsCompanion(
                  key: const Value(_staleKey),
                  value: Value(
                    jsonEncode({
                      for (final MapEntry(:key, :value) in copies.entries)
                        key: {'etag': value.etag, 'base': value.base},
                    }),
                  ),
                ),
              ),
  );

  static const _staleKey = 'sync.staleCopies';

  /// Whether the tasks were read again since times in a zone of their own
  /// (TZID) are converted (version 0.24.0); before, they were taken as
  /// local, and such a task edited here would send that time back.
  Future<bool> zonesReread() async =>
      await (_db.select(
        _db.settingRecords,
      )..where((s) => s.key.equals(_zonesKey))).getSingleOrNull() !=
      null;

  Future<void> markZonesReread() => _enqueue(
    () => _db
        .into(_db.settingRecords)
        .insertOnConflictUpdate(
          const SettingRecordsCompanion(
            key: Value(_zonesKey),
            value: Value('1'),
          ),
        ),
  );

  static const _zonesKey = 'sync.zonesReread';

  /// Makes sure the sync data belongs to [account] (server and user), or
  /// one it was bound to that [sameAs] calls the same.
  ///
  /// For another account the old server's paths go, so that nothing is
  /// mixed up with them, and what is here counts as never uploaded: what
  /// the new server lacks goes up; what it has already (a server moved
  /// with its data) is taken from there, but for changes made here and not
  /// sent yet. Marking everything changed instead overwrote every task
  /// there with this device's older copy.
  Future<void> bindSyncAccount(
    String account, {
    bool Function(String bound)? sameAs,
  }) async {
    await flush();
    const key = 'sync.account';
    final row = await (_db.select(
      _db.settingRecords,
    )..where((s) => s.key.equals(key))).getSingleOrNull();
    if (row?.value == account) return;
    if (row != null && !(sameAs?.call(row.value) ?? false)) {
      await _forgetServer();
    }
    await _db
        .into(_db.settingRecords)
        .insertOnConflictUpdate(
          SettingRecordsCompanion(key: const Value(key), value: Value(account)),
        );
  }

  Future<void> _forgetServer() {
    _deletedListIds.clear();
    _deletedTaskIds.clear();
    return _enqueue(
      () => _db.transaction(() async {
        await (_db.delete(
          _db.settingRecords,
        )..where((s) => s.key.isIn([_dismissedKey, _staleKey]))).go();
        await (_db.delete(_db.taskRecords)..where((t) => t.deleted)).go();
        await (_db.delete(_db.listRecords)..where((l) => l.deleted)).go();
        await _db
            .update(_db.taskRecords)
            .write(
              const TaskRecordsCompanion(
                href: Value(null),
                etag: Value(null),
                baseIcs: Value(null),
              ),
            );
        await _db
            .update(_db.listRecords)
            .write(
              const ListRecordsCompanion(
                remoteHref: Value(null),
                syncToken: Value(null),
              ),
            );
      }),
    );
  }

  Future<void> _write() async {
    _scheduled = false;
    if (_pendingLists.isEmpty && _pendingTasks.isEmpty) return;
    final lists = Map.of(_pendingLists);
    final tasks = Map.of(_pendingTasks);
    _pendingLists.clear();
    _pendingTasks.clear();
    final now = _clock().toUtc().millisecondsSinceEpoch;

    try {
      await _db.transaction(() async {
        await _writeLists(lists);
        await _writeTasks(tasks, now);
      });
    } on Object {
      // Nothing of the transaction is on disk: the edits wait again, under
      // any made since, and are tried again shortly.
      _requeue(_pendingLists, lists);
      _requeue(_pendingTasks, tasks);
      _retry ??= Timer(const Duration(seconds: 5), () {
        _retry = null;
        _schedule();
      });
      rethrow;
    }
  }

  Timer? _retry;

  static void _requeue<T>(
    Map<String, _Pending<T>> pending,
    Map<String, _Pending<T>> failed,
  ) {
    for (final MapEntry(key: id, value: old) in failed.entries) {
      pending.update(
        id,
        // A later edit holds the newer value; the fields of both changed.
        (newer) => newer..fields |= old.fields,
        ifAbsent: () => old,
      );
    }
  }

  Future<void> _writeLists(Map<String, _Pending<TaskList>> pending) async {
    final table = _db.listRecords;
    final existing = {
      for (final row in await (_db.select(
        table,
      )..where((l) => l.id.isIn(pending.keys))).get())
        row.id: row,
    };
    for (final MapEntry(key: id, value: change) in pending.entries) {
      final row = existing[id];
      if (change.deleted) {
        if (row == null) continue;
        if (row.remoteHref == null) {
          await (_db.delete(table)..where((l) => l.id.equals(id))).go();
        } else {
          await (_db.update(table)..where((l) => l.id.equals(id))).write(
            const ListRecordsCompanion(deleted: Value(true)),
          );
        }
        continue;
      }
      final list = change.value!;
      await _db
          .into(table)
          .insertOnConflictUpdate(
            _listCompanion(list).copyWith(
              dirtyFields: Value((row?.dirtyFields ?? 0) | change.fields),
            ),
          );
    }
  }

  Future<void> _writeTasks(Map<String, _Pending<Task>> pending, int now) async {
    final table = _db.taskRecords;
    final existing = {
      for (final row in await (_db.select(
        table,
      )..where((t) => t.id.isIn(pending.keys))).get())
        row.id: row,
    };
    for (final MapEntry(key: id, value: change) in pending.entries) {
      final row = existing[id];
      if (change.deleted) {
        if (row == null) continue;
        // Never uploaded: nothing to delete on the server, forget it.
        if (row.href == null) {
          await (_db.delete(table)..where((t) => t.id.equals(id))).go();
        } else {
          await (_db.update(table)..where((t) => t.id.equals(id))).write(
            TaskRecordsCompanion(
              deleted: const Value(true),
              modifiedAt: Value(now),
            ),
          );
        }
        continue;
      }
      final task = change.value!;
      await _db
          .into(table)
          .insertOnConflictUpdate(
            _taskCompanion(
              task,
              createdAt: row?.createdAt ?? now,
              now: now,
            ).copyWith(
              dirtyFields: Value((row?.dirtyFields ?? 0) | change.fields),
            ),
          );
    }
  }
}

ListRecordsCompanion _listCompanion(TaskList list) => ListRecordsCompanion(
  id: Value(list.id),
  name: Value(list.name),
  color: Value(list.color.name),
  icon: Value(list.icon.name),
  sortOrder: Value(list.sortOrder),
  deleted: const Value(false),
);

TaskRecordsCompanion _taskCompanion(
  Task task, {
  required int createdAt,
  required int now,
}) => TaskRecordsCompanion(
  id: Value(task.id),
  listId: Value(task.listId),
  parentId: Value(task.parentId),
  title: Value(task.title),
  notes: Value(task.notes),
  dueDate: Value(_formatDate(task.dueDate)),
  dueTime: Value(task.dueTime?.minutes),
  priority: Value(task.priority),
  completedAt: Value(task.completedAt?.toUtc().millisecondsSinceEpoch),
  sortOrder: Value(task.sortOrder),
  createdAt: Value(createdAt),
  modifiedAt: Value(now),
  deleted: const Value(false),
  attachments: Value(encodeAttachments(task.attachments)),
  location: Value(
    task.location == null ? null : jsonEncode(task.location!.toJson()),
  ),
  recurrence: Value(task.recurrence?.rule),
  hiddenUntilDue: Value(task.hiddenUntilDue),
);

class _Pending<T> {
  T? value;
  bool deleted = false;
  int fields = 0;
}

final int _allListFields = SyncField.maskOf([
  SyncField.name,
  SyncField.color,
  SyncField.icon,
]);

final int _allTaskFields = SyncField.maskOf([
  SyncField.title,
  SyncField.notes,
  SyncField.dueDate,
  SyncField.priority,
  SyncField.completed,
  SyncField.parent,
  SyncField.sortOrder,
  SyncField.list,
  SyncField.attachments,
  SyncField.location,
  SyncField.recurrence,
]);

/// List order is local only (CalDAV has no standard for it), so it is not a
/// sync field.
int _changedListFields(TaskList a, TaskList b) => SyncField.maskOf([
  if (a.name != b.name) SyncField.name,
  if (a.color != b.color) SyncField.color,
  if (a.icon != b.icon) SyncField.icon,
]);

int _changedTaskFields(Task a, Task b) => SyncField.maskOf([
  if (a.title != b.title) SyncField.title,
  if (a.notes != b.notes) SyncField.notes,
  // Hiding until the due date belongs to the date: both change together.
  if (a.dueDate != b.dueDate ||
      a.dueTime != b.dueTime ||
      a.hiddenUntilDue != b.hiddenUntilDue)
    SyncField.dueDate,
  if (a.priority != b.priority) SyncField.priority,
  if (a.completedAt != b.completedAt) SyncField.completed,
  if (a.parentId != b.parentId) SyncField.parent,
  if (a.sortOrder != b.sortOrder) SyncField.sortOrder,
  if (a.listId != b.listId) SyncField.list,
  if (!listEquals(a.attachments, b.attachments)) SyncField.attachments,
  if (a.location != b.location) SyncField.location,
  if (a.recurrence != b.recurrence) SyncField.recurrence,
]);

TaskList _listFromRecord(ListRecord row) => TaskList(
  id: row.id,
  name: row.name,
  color: ListColor.values.asNameMap()[row.color] ?? ListColor.blue,
  icon: ListIcon.values.asNameMap()[row.icon] ?? ListIcon.list,
  sortOrder: row.sortOrder,
);

Task _taskFromRecord(TaskRecord row) => Task(
  id: row.id,
  listId: row.listId,
  parentId: row.parentId,
  title: row.title,
  notes: row.notes,
  dueDate: _parseDate(row.dueDate),
  dueTime: row.dueDate == null || row.dueTime == null
      ? null
      : DayTime.fromMinutes(row.dueTime!),
  priority: row.priority,
  completedAt: row.completedAt == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(
          row.completedAt!,
          isUtc: true,
        ).toLocal(),
  sortOrder: row.sortOrder,
  attachments: decodeAttachments(row.attachments),
  location: _decodeLocation(row.location),
  recurrence: Recurrence.tryParse(row.recurrence),
  hiddenUntilDue: row.hiddenUntilDue,
);

TaskLocation? _decodeLocation(String? text) {
  if (text == null || text.isEmpty) return null;
  try {
    return TaskLocation.fromJson(jsonDecode(text) as Map<String, Object?>);
  } on Object {
    // Written by a newer version in a shape this one does not know.
    return null;
  }
}

String? _formatDate(DateTime? date) {
  if (date == null) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${date.year.toString().padLeft(4, '0')}-${two(date.month)}-${two(date.day)}';
}

DateTime? _parseDate(String? text) {
  if (text == null) return null;
  final parts = text.split('-');
  if (parts.length != 3) return null;
  final [year, month, day] = parts.map(int.tryParse).toList();
  if (year == null || month == null || day == null) return null;
  return DateTime(year, month, day);
}

/// A copy of a moved task left in the calendar it was moved out of
/// ([TaskPersistence.staleCopies]).
class StaleCopy {
  const StaleCopy({this.etag, this.base});

  /// Its ETag as last seen; null if never known.
  final String? etag;

  /// Its content as last seen, to tell what was changed in it since; null
  /// for copies noted before 0.26.1.
  final String? base;
}
