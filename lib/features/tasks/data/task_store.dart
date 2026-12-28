import 'package:flutter/foundation.dart';

import '../domain/models.dart';

/// Tasks removed by one delete, kept so the delete can be undone.
typedef DeletedTasks = List<Task>;

/// A deleted list together with its tasks, for undo.
typedef DeletedList = ({TaskList list, List<Task> tasks});

/// One occurrence of a repeating task ticked off: the task as it was, and
/// the completed copy that keeps the occurrence.
typedef CompletedOccurrence = ({Task before, Task done});

/// Receives every record-level change, e.g. to persist it.
///
/// Called synchronously after the in-memory state changed; implementations
/// must not call back into the store.
abstract interface class TaskStoreSink {
  void tasksChanged(Iterable<Task> upserted, Iterable<Task> deleted);
  void listsChanged(Iterable<TaskList> upserted, Iterable<TaskList> deleted);
}

/// Task state the UI reads synchronously.
///
/// Holds everything in memory (personal task volumes are small) and reports
/// each change to an optional [TaskStoreSink] for persistence and sync.
class TaskStore extends ChangeNotifier {
  TaskStore({
    required Iterable<TaskList> lists,
    required Iterable<Task> tasks,
    DateTime Function()? clock,
    this.sink,
  }) : _lists = {for (final list in lists) list.id: list},
       _tasks = {for (final task in tasks) task.id: task},
       _clock = clock ?? DateTime.now {
    _shownDay = today;
  }

  final Map<String, TaskList> _lists;
  final Map<String, Task> _tasks;
  final DateTime Function() _clock;
  TaskStoreSink? sink;

  DateTime get today => dateOnly(_clock());
  DateTime now() => _clock();

  /// Now to the millisecond, as the database keeps times: a finer one
  /// differs from the same task read back after a restart, which a restore
  /// preview showed as a change.
  DateTime _stamp() => truncateToMilliseconds(_clock());

  late DateTime _shownDay;

  /// The counts of [openCount], [smartCount] and [subtaskCount], made in
  /// one pass when first asked after a change: the sidebar asks for all of
  /// them on every change, each keystroke in the details included, and
  /// rows for their subtasks.
  _Counts? _counts;

  @override
  void notifyListeners() {
    _counts = null;
    super.notifyListeners();
  }

  _Counts get _currentCounts {
    final today = this.today;
    if (_counts case final counts? when counts.day == today) return counts;
    final counts = _Counts(today);
    for (final task in _tasks.values) {
      final waits = _waits(task, today);
      if (task.parentId case final parent? when !waits) {
        counts.subtasks.update(parent, (n) => n + 1, ifAbsent: () => 1);
      }
      if (task.isCompleted) continue;
      if (!waits) {
        counts.open.update(task.listId, (n) => n + 1, ifAbsent: () => 1);
      }
      if (!_lists.containsKey(task.listId)) continue;
      final due = task.dueDate;
      // Scheduled lists what comes when, tasks out of sight included.
      if (due != null) counts.smart[SmartList.scheduled.index]++;
      if (waits) continue;
      counts.smart[SmartList.all.index]++;
      if (due != null && !due.isAfter(today)) {
        counts.smart[SmartList.today.index]++;
      }
      if (task.flagged) counts.smart[SmartList.flagged.index]++;
    }
    return _counts = counts;
  }

  /// Tells listeners when the day has turned since they last heard: the
  /// Today list, overdue dates and repeating tasks that waited for this day
  /// all depend on it, and repeating tasks left undone move on to the new
  /// day's date ([catchUpRepeats]). Call it at midnight and when the app
  /// comes back.
  void dayMayHaveChanged() {
    final day = today;
    if (day == _shownDay) return;
    _shownDay = day;
    catchUpRepeats();
    notifyListeners();
  }

  /// Moves each open repeating task left overdue to the latest of its dates
  /// that has come ([Recurrence.catchUp]): one not done shows the date it
  /// is due now, and reminds again then (see `wantedReminders`), instead of
  /// staying overdue since the first date it missed. Nothing is added for
  /// the dates passed.
  void catchUpRepeats() {
    final today = this.today;
    final moved = <Task>[];
    for (final task in _tasks.values) {
      final due = task.dueDate;
      if (task.isCompleted || !task.repeats || !due!.isBefore(today)) {
        continue;
      }
      final next = task.recurrence!.catchUp(due, today);
      if (next == null) continue;
      moved.add(
        task.copyWith(
          dueDate: next.due,
          recurrence: next.rule,
          hiddenUntilDue: false,
        ),
      );
    }
    if (moved.isNotEmpty) _putTasks(moved);
  }

  /// Whether [task] is out of sight today: a repeating task that waits for
  /// its next date ([Task.hiddenUntilDue]), or a subtask of one. Such tasks
  /// are left out of every list, count and search until their day comes;
  /// only Scheduled shows them, at that day.
  bool isWaiting(Task task) => _waits(task, today);

  bool _waits(Task task, DateTime today) {
    if (task.waitsOn(today)) return true;
    // Most tasks have no parent: no set to make for them.
    if (task.parentId == null) return false;
    Task? current = task;
    final seen = <String>{};
    while (current != null && seen.add(current.id)) {
      if (current.waitsOn(today)) return true;
      final parentId = _shownParentOf(current);
      current = parentId == null ? null : _tasks[parentId];
    }
    return false;
  }

  /// [taskById], or null while the task waits out of sight ([isWaiting]).
  Task? visibleTaskById(String id) {
    final task = _tasks[id];
    return task == null || isWaiting(task) ? null : task;
  }

  List<TaskList> get lists =>
      _lists.values.toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  TaskList? listById(String id) => _lists[id];

  Task? taskById(String id) => _tasks[id];

  /// Every task, in no particular order.
  Iterable<Task> get allTasks => _tasks.values;

  /// Direct children of [parentId] in [listId]; top-level tasks when
  /// [parentId] is null.
  List<Task> childrenOf(
    String listId, {
    String? parentId,
    required bool includeCompleted,
  }) {
    final today = this.today;
    return _tasks.values
        .where(
          (t) =>
              t.listId == listId &&
              _shownParentOf(t) == parentId &&
              (includeCompleted || !t.isCompleted) &&
              !_waits(t, today),
        )
        .toList()
      ..sort(_byOrder);
  }

  /// [childrenOf] for every parent in [listId] at once (the top level under
  /// null), completed tasks included: one pass instead of one per parent,
  /// which a list with thousands of tasks needs to stay fast.
  Map<String?, List<Task>> childrenByParent(String listId) {
    final today = this.today;
    final result = <String?, List<Task>>{};
    for (final task in _tasks.values) {
      if (task.listId != listId || _waits(task, today)) continue;
      result.putIfAbsent(_shownParentOf(task), () => []).add(task);
    }
    for (final children in result.values) {
      children.sort(_byOrder);
    }
    return result;
  }

  /// The parent [task] is shown under. Another app may delete a parent and
  /// leave its subtasks, or keep them in another list; those show at the
  /// top level instead of disappearing.
  String? _shownParentOf(Task task) {
    final parent = _tasks[task.parentId];
    if (parent == null || parent.listId != task.listId) return null;
    // In a loop of parents ([_descendantsOf]) nobody is at the top, and
    // the list would show none of them; they show at the top level.
    final seen = {task.id};
    for (Task? up = parent; up != null; up = _tasks[up.parentId]) {
      if (!seen.add(up.id)) return up.id == task.id ? null : parent.id;
    }
    return parent.id;
  }

  /// The task followed by all its descendants; empty if it does not exist.
  List<Task> subtreeOf(String taskId) {
    final task = _tasks[taskId];
    return task == null ? const [] : [task, ..._descendantsOf(taskId)];
  }

  int subtaskCount(String taskId) => _currentCounts.subtasks[taskId] ?? 0;

  bool hasChildren(String taskId) =>
      _tasks.values.any((t) => t.parentId == taskId);

  /// All tasks of [listId], subtasks included, in no particular order.
  List<Task> tasksOf(String listId) =>
      _tasks.values.where((t) => t.listId == listId).toList();

  int openCount(String listId) => _currentCounts.open[listId] ?? 0;

  /// Whether [taskId] is [ancestorId] or nested anywhere below it.
  bool isSelfOrDescendant(String taskId, String ancestorId) {
    String? current = taskId;
    final seen = <String>{};
    while (current != null && seen.add(current)) {
      if (current == ancestorId) return true;
      current = _tasks[current]?.parentId;
    }
    return false;
  }

  /// Tasks of a smart list, including subtasks, in display order.
  ///
  /// Completed tasks are left out unless [includeCompleted] is set or their id
  /// is in [keep]; the UI keeps just-completed tasks visible for a moment.
  /// Tasks out of sight ([isWaiting]) are left out unless [includeWaiting]
  /// is set, as the reminders need it for the day those tasks come back,
  /// or [kind] is Scheduled, which lists what comes when, those included.
  List<Task> smartTasks(
    SmartList kind, {
    bool includeCompleted = false,
    bool includeWaiting = false,
    Set<String> keep = const {},
  }) {
    final today = this.today;
    final matches = _tasks.values.where((t) {
      if (!_lists.containsKey(t.listId)) return false;
      if (!includeWaiting && kind != SmartList.scheduled && _waits(t, today)) {
        return false;
      }
      if (t.isCompleted && !includeCompleted && !keep.contains(t.id)) {
        return false;
      }
      final due = t.dueDate;
      return switch (kind) {
        SmartList.today => due != null && !due.isAfter(today),
        SmartList.scheduled => due != null,
        SmartList.all => true,
        SmartList.flagged => t.flagged,
      };
    }).toList();

    if (kind == SmartList.scheduled) {
      matches.sort((a, b) {
        final byDate = a.dueDate!.compareTo(b.dueDate!);
        return byDate != 0 ? byDate : _byListThenOrder(a, b);
      });
    } else {
      matches.sort(_byListThenOrder);
    }
    return matches;
  }

  /// The length of [smartTasks] as the sidebar shows it, without making
  /// and sorting the list.
  int smartCount(SmartList kind) => _currentCounts.smart[kind.index];

  /// Tasks whose title or notes contain [query], case-insensitively.
  List<Task> search(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) return const [];
    final today = this.today;
    return _tasks.values
        .where(
          (t) =>
              _lists.containsKey(t.listId) &&
              !_waits(t, today) &&
              (t.title.toLowerCase().contains(needle) ||
                  t.notes.toLowerCase().contains(needle)),
        )
        .toList()
      ..sort(_byListThenOrder);
  }

  /// Completing a task also completes its open subtasks, matching Apple
  /// Reminders and Nextcloud Tasks, so the tree never shows open children
  /// under a done parent. For the same reason reopening a task reopens its
  /// completed ancestors, but not its children.
  ///
  /// A repeating task moves on instead, see [completeOccurrence]; its
  /// subtasks stay as they are.
  ///
  /// Returns the ids of all tasks whose state changed.
  List<String> setCompleted(String id, bool completed) {
    final task = _tasks[id];
    if (task == null || task.isCompleted == completed) return const [];
    if (completed) {
      if (completeOccurrence(id) case final occurrence?) {
        return [occurrence.done.id, id];
      }
    }
    final now = _stamp();
    final changed = <Task>[];
    if (completed) {
      for (final t in [task, ..._descendantsOf(id)]) {
        if (!t.isCompleted) changed.add(t.copyWith(completedAt: now));
      }
    } else {
      Task? current = task;
      final seen = <String>{};
      while (current != null && seen.add(current.id)) {
        if (current.isCompleted) {
          changed.add(current.copyWith(completedAt: null));
        }
        final parentId = current.parentId;
        current = parentId == null ? null : _tasks[parentId];
      }
    }
    _putTasks(changed);
    return [for (final t in changed) t.id];
  }

  /// Takes back a [setCompleted] that ticked tasks off: reopens exactly
  /// the tasks it changed, [ids], so subtasks done before stay done.
  void reopenTasks(Iterable<String> ids) {
    _putTasks([
      for (final id in ids)
        if (_tasks[id] case final task? when task.isCompleted)
          task.copyWith(completedAt: null),
    ]);
  }

  /// Ticks off the current occurrence of a repeating task, as Apple
  /// Reminders does: a completed copy with a new id keeps the occurrence
  /// in the completed tasks, and the task itself moves on to its next date,
  /// out of sight until then ([Task.hiddenUntilDue]).
  ///
  /// Returns null, changing nothing, when [id] does not repeat or its
  /// series ends here; [setCompleted] then completes it like any task.
  CompletedOccurrence? completeOccurrence(String id) {
    final task = _tasks[id];
    if (task == null || task.isCompleted || !task.repeats) return null;
    final next = task.recurrence!.advance(task.dueDate!, today);
    if (next == null) return null;
    final done = Task(
      id: newUid(),
      listId: task.listId,
      parentId: task.parentId,
      title: task.title,
      notes: task.notes,
      dueDate: task.dueDate,
      dueTime: task.dueTime,
      priority: task.priority,
      completedAt: _stamp(),
      sortOrder: task.sortOrder,
    );
    _putTasks([
      done,
      task.copyWith(
        dueDate: next.due,
        recurrence: next.rule,
        hiddenUntilDue: true,
      ),
    ]);
    return (before: task, done: done);
  }

  /// Whether ticking [id] off moves it on to a next date instead of
  /// completing it.
  bool movesOn(String id) {
    final task = _tasks[id];
    return task != null &&
        !task.isCompleted &&
        task.repeats &&
        task.recurrence!.advance(task.dueDate!, today) != null;
  }

  /// Takes back a [completeOccurrence].
  void undoOccurrence(CompletedOccurrence occurrence) {
    final done = _tasks[occurrence.done.id];
    if (done != null) {
      _tasks.remove(done.id);
      sink?.tasksChanged(const [], [done]);
    }
    if (_tasks.containsKey(occurrence.before.id)) {
      _putTasks([occurrence.before]);
    } else {
      notifyListeners();
    }
  }

  Task addTask({
    required String listId,
    required String title,
    String? parentId,
    DateTime? dueDate,
    DayTime? dueTime,
    String notes = '',
    bool flagged = false,
    bool atTop = false,

    /// Given when the task was shown elsewhere before it was added, e.g. in
    /// the home-screen widget, so it stays the same task there.
    String? id,
  }) {
    final siblings = childrenOf(
      listId,
      parentId: parentId,
      includeCompleted: true,
    );
    final task = Task(
      id: id ?? newUid(),
      listId: listId,
      parentId: parentId,
      title: title.trim(),
      notes: notes.trim(),
      dueDate: dueDate == null ? null : dateOnly(dueDate),
      // A time of day needs a day to fall on.
      dueTime: dueDate == null ? null : dueTime,
      priority: flagged ? 1 : 0,
      sortOrder: siblings.isEmpty
          ? 0
          : atTop
          ? siblings.first.sortOrder - sortOrderStep
          : siblings.last.sortOrder + sortOrderStep,
    );
    _putTasks([task]);
    return task;
  }

  /// Updates the editable fields of a task. Pass `dueDate: null` to clear it.
  ///
  /// A repeat needs a due date to count from: setting one on a task without
  /// makes it due today, and clearing the date stops the repeat. A newly set
  /// repeat moves the date to its first fitting day, such as Monday for
  /// weekdays picked on a Saturday.
  void updateTask(
    String id, {
    String? title,
    String? notes,
    Object? dueDate = _keep,
    Object? dueTime = _keep,
    bool? flagged,
    List<Attachment>? attachments,
    Object? location = _keep,
    Object? recurrence = _keep,
  }) {
    final task = _tasks[id];
    if (task == null) return;
    if (!identical(recurrence, _keep) && recurrence is Recurrence) {
      final from = identical(dueDate, _keep)
          ? task.dueDate
          : dueDate as DateTime?;
      final start = dateOnly(from ?? today);
      dueDate = recurrence.firstOnOrAfter(start, start) ?? start;
    }
    var updated = task.copyWith(
      title: title?.trim(),
      notes: notes,
      dueDate: identical(dueDate, _keep)
          ? task.dueDate
          : (dueDate as DateTime?) == null
          ? null
          : dateOnly(dueDate as DateTime),
      dueTime: identical(dueTime, _keep) ? task.dueTime : dueTime as DayTime?,
      attachments: attachments,
      location: identical(location, _keep) ? task.location : location,
      recurrence: identical(recurrence, _keep) ? task.recurrence : recurrence,
    );
    if (updated.dueDate == null && updated.recurrence != null) {
      updated = updated.copyWith(recurrence: null);
    }
    // A date or repeat chosen by hand is shown as chosen, also when it lies
    // ahead; hiding is only for the next date a tick moved the task to.
    if (updated.dueDate != task.dueDate ||
        updated.recurrence != task.recurrence) {
      updated = updated.copyWith(hiddenUntilDue: false);
    }
    if (flagged != null) updated = updated.withFlag(flagged);
    if (updated == task) return;
    _putTasks([updated]);
  }

  /// Renames a task; an empty title deletes it, as in Apple Reminders.
  /// Returns the deleted tasks in that case, for undo.
  DeletedTasks? renameTask(String id, String title) {
    if (title.trim().isEmpty) return deleteTask(id);
    updateTask(id, title: title);
    return null;
  }

  void toggleFlag(String id) {
    final task = _tasks[id];
    if (task == null) return;
    _putTasks([task.withFlag(!task.flagged)]);
  }

  /// Deletes a task together with its subtasks and returns them for undo.
  DeletedTasks deleteTask(String id) {
    final task = _tasks[id];
    if (task == null) return const [];
    final removed = [task, ..._descendantsOf(id)];
    _removeTasks(removed);
    return removed;
  }

  /// Deletes several tasks with their subtasks in one change, so a
  /// clean-up of hundreds does not notify for each.
  DeletedTasks deleteTasks(Iterable<String> ids) {
    final removed = <String, Task>{};
    for (final id in ids) {
      final task = _tasks[id];
      if (task == null) continue;
      removed[id] = task;
      for (final descendant in _descendantsOf(id)) {
        removed[descendant.id] = descendant;
      }
    }
    final list = removed.values.toList();
    _removeTasks(list);
    return list;
  }

  void restoreTasks(DeletedTasks tasks) {
    final restorable = tasks
        .where((t) => _lists.containsKey(t.listId))
        .toList();
    _putTasks(restorable);
  }

  /// Moves [id] (with its subtasks) to [listId] under [parentId], placed
  /// directly before [beforeId] or after [afterId]; at the end if neither is
  /// given. Moves that would nest a task inside itself are ignored.
  void moveTask(
    String id, {
    required String listId,
    String? parentId,
    String? beforeId,
    String? afterId,
  }) {
    final task = _tasks[id];
    if (task == null || !_lists.containsKey(listId)) return;
    if (parentId != null) {
      final parent = _tasks[parentId];
      if (parent == null || isSelfOrDescendant(parentId, id)) return;
      // A subtask always lives in its parent's list (one CalDAV collection).
      listId = parent.listId;
    }

    final siblings = childrenOf(
      listId,
      parentId: parentId,
      includeCompleted: true,
    ).where((t) => t.id != id).toList();
    var insertAt = siblings.length;
    if (beforeId != null) {
      final index = siblings.indexWhere((t) => t.id == beforeId);
      if (index >= 0) insertAt = index;
    } else if (afterId != null) {
      final index = siblings.indexWhere((t) => t.id == afterId);
      if (index >= 0) insertAt = index + 1;
    }

    final changed = <Task>[];
    var order = sortOrderBetween(
      insertAt > 0 ? siblings[insertAt - 1].sortOrder : null,
      insertAt < siblings.length ? siblings[insertAt].sortOrder : null,
    );
    if (order == null) {
      // No gap left: renumber the siblings once, then insert into a fresh gap.
      for (var i = 0; i < siblings.length; i++) {
        final slot = (i < insertAt ? i : i + 1) * sortOrderStep;
        if (siblings[i].sortOrder != slot) {
          changed.add(siblings[i].copyWith(sortOrder: slot));
        }
      }
      order = insertAt * sortOrderStep;
    }

    final moved = task.copyWith(
      listId: listId,
      parentId: parentId,
      sortOrder: order,
    );
    if (moved == task && changed.isEmpty) return;
    changed.add(moved);
    if (listId != task.listId) {
      for (final child in _descendantsOf(id)) {
        changed.add(child.copyWith(listId: listId));
      }
    }
    _putTasks(changed);
  }

  /// Moves a task one position up or down among its siblings.
  void moveTaskBy(String id, int delta, {bool includeCompleted = true}) {
    final task = _tasks[id];
    if (task == null || delta == 0) return;
    final siblings = childrenOf(
      task.listId,
      parentId: task.parentId,
      includeCompleted: includeCompleted,
    );
    final index = siblings.indexWhere((t) => t.id == id);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= siblings.length) return;
    moveTask(
      id,
      listId: task.listId,
      parentId: task.parentId,
      beforeId: delta < 0 ? siblings[target].id : null,
      afterId: delta > 0 ? siblings[target].id : null,
    );
  }

  /// Makes a task the last subtask of its previous sibling.
  void indentTask(String id, {bool includeCompleted = true}) {
    final task = _tasks[id];
    if (task == null) return;
    final siblings = childrenOf(
      task.listId,
      parentId: task.parentId,
      includeCompleted: includeCompleted,
    );
    final index = siblings.indexWhere((t) => t.id == id);
    if (index <= 0) return;
    moveTask(id, listId: task.listId, parentId: siblings[index - 1].id);
  }

  /// Moves a subtask up one level, directly after its former parent.
  void outdentTask(String id) {
    final task = _tasks[id];
    final parent = task?.parentId == null ? null : _tasks[task!.parentId!];
    if (task == null || parent == null) return;
    moveTask(
      id,
      listId: task.listId,
      parentId: parent.parentId,
      afterId: parent.id,
    );
  }

  /// Adds a list at the end; without [color] the lists cycle through the
  /// palette.
  TaskList addList({required String name, ListColor? color}) {
    final existing = lists;
    final list = TaskList(
      id: newUid(),
      name: name,
      color:
          color ?? ListColor.values[existing.length % ListColor.values.length],
      icon: ListIcon.list,
      sortOrder: existing.isEmpty ? 0 : existing.last.sortOrder + sortOrderStep,
    );
    _putLists([list]);
    return list;
  }

  void updateList(String id, {String? name, ListColor? color, ListIcon? icon}) {
    final list = _lists[id];
    if (list == null) return;
    final trimmed = name?.trim();
    final updated = list.copyWith(
      name: trimmed == null || trimmed.isEmpty ? null : trimmed,
      color: color,
      icon: icon,
    );
    if (updated == list) return;
    _putLists([updated]);
  }

  void renameList(String id, String name) => updateList(id, name: name);

  /// Moves a list before [beforeId] or after [afterId] in the sidebar.
  void moveList(String id, {String? beforeId, String? afterId}) {
    final list = _lists[id];
    if (list == null) return;
    final others = lists.where((l) => l.id != id).toList();
    var insertAt = others.length;
    if (beforeId != null) {
      final index = others.indexWhere((l) => l.id == beforeId);
      if (index >= 0) insertAt = index;
    } else if (afterId != null) {
      final index = others.indexWhere((l) => l.id == afterId);
      if (index >= 0) insertAt = index + 1;
    }
    final changed = <TaskList>[];
    var order = sortOrderBetween(
      insertAt > 0 ? others[insertAt - 1].sortOrder : null,
      insertAt < others.length ? others[insertAt].sortOrder : null,
    );
    if (order == null) {
      for (var i = 0; i < others.length; i++) {
        final slot = (i < insertAt ? i : i + 1) * sortOrderStep;
        if (others[i].sortOrder != slot) {
          changed.add(others[i].copyWith(sortOrder: slot));
        }
      }
      order = insertAt * sortOrderStep;
    }
    final moved = list.copyWith(sortOrder: order);
    if (moved == list && changed.isEmpty) return;
    _putLists([...changed, moved]);
  }

  /// Deletes a list with all its tasks and returns them for undo.
  DeletedList? deleteList(String id) {
    final list = _lists[id];
    if (list == null) return null;
    final tasks = _tasks.values.where((t) => t.listId == id).toList();
    _lists.remove(id);
    for (final t in tasks) {
      _tasks.remove(t.id);
    }
    sink?.tasksChanged(const [], tasks);
    sink?.listsChanged(const [], [list]);
    notifyListeners();
    return (list: list, tasks: tasks);
  }

  void restoreList(DeletedList deleted) {
    _putLists([deleted.list]);
    _putTasks(deleted.tasks);
  }

  /// Adds the [lists] and [tasks] whose ids are not here yet, keeping
  /// their ids; whatever exists already stays as it is. Imports use this:
  /// they may add, never change or remove.
  ///
  /// A task whose list exists neither here nor in [lists] is skipped; one
  /// whose parent does not exist becomes a top-level task.
  ({int lists, int tasks}) insertMissing({
    Iterable<TaskList> lists = const [],
    Iterable<Task> tasks = const [],
  }) {
    final newLists = [
      for (final list in lists)
        if (!_lists.containsKey(list.id)) list,
    ];
    final listIds = {..._lists.keys, for (final list in newLists) list.id};
    final candidates = [
      for (final task in tasks)
        if (!_tasks.containsKey(task.id) && listIds.contains(task.listId)) task,
    ];
    final taskIds = {..._tasks.keys, for (final task in candidates) task.id};
    final newTasks = [
      for (final task in candidates)
        task.parentId == null || taskIds.contains(task.parentId)
            ? task
            : task.copyWith(parentId: null),
    ];
    _putLists(newLists);
    _putTasks(newTasks);
    return (lists: newLists.length, tasks: newTasks.length);
  }

  /// Makes the lists and tasks exactly [lists] and [tasks], keeping their
  /// ids, as restoring a backup does: what is not in them is deleted, what
  /// differs is changed, the rest stays untouched. One change, so the sync
  /// and the screens hear of it once.
  ///
  /// As in [insertMissing], a task whose list is not in [lists] is left
  /// out, and one whose parent is missing becomes a top-level task.
  void replaceAll({required List<TaskList> lists, required List<Task> tasks}) {
    final listIds = {for (final list in lists) list.id};
    final kept = [
      for (final task in tasks)
        if (listIds.contains(task.listId)) task,
    ];
    final taskIds = {for (final task in kept) task.id};
    final goneTasks = [
      for (final task in _tasks.values)
        if (!taskIds.contains(task.id)) task,
    ];
    final goneLists = [
      for (final list in _lists.values)
        if (!listIds.contains(list.id)) list,
    ];
    final putLists = [
      for (final list in lists)
        if (_lists[list.id] != list) list,
    ];
    final putTasks = [
      for (final task in kept)
        if (task.parentId == null || taskIds.contains(task.parentId)
                ? task
                : task.copyWith(parentId: null)
            case final next when _tasks[task.id] != next)
          next,
    ];
    if (goneTasks.isEmpty &&
        goneLists.isEmpty &&
        putLists.isEmpty &&
        putTasks.isEmpty) {
      return;
    }
    for (final task in goneTasks) {
      _tasks.remove(task.id);
    }
    for (final list in goneLists) {
      _lists.remove(list.id);
    }
    for (final list in putLists) {
      _lists[list.id] = list;
    }
    for (final task in putTasks) {
      _tasks[task.id] = task;
    }
    // In the order of deleteList and restoreList: tasks leave before their
    // lists, lists exist before their tasks.
    if (goneTasks.isNotEmpty) sink?.tasksChanged(const [], goneTasks);
    if (putLists.isNotEmpty || goneLists.isNotEmpty) {
      sink?.listsChanged(putLists, goneLists);
    }
    if (putTasks.isNotEmpty) sink?.tasksChanged(putTasks, const []);
    notifyListeners();
  }

  /// Applies changes that came from the server. They are no local edits,
  /// so the sink does not hear of them.
  void applyRemote({
    Iterable<TaskList> lists = const [],
    Iterable<String> removedLists = const [],
    Iterable<Task> tasks = const [],
    Iterable<String> removedTasks = const [],
  }) {
    for (final list in lists) {
      _lists[list.id] = list;
    }
    removedLists.forEach(_lists.remove);
    for (final task in tasks) {
      _tasks[task.id] = task;
    }
    removedTasks.forEach(_tasks.remove);
    notifyListeners();
  }

  void _putTasks(List<Task> tasks) {
    if (tasks.isEmpty) return;
    for (final t in tasks) {
      _tasks[t.id] = t;
    }
    sink?.tasksChanged(tasks, const []);
    notifyListeners();
  }

  void _removeTasks(List<Task> tasks) {
    if (tasks.isEmpty) return;
    for (final t in tasks) {
      _tasks.remove(t.id);
    }
    sink?.tasksChanged(const [], tasks);
    notifyListeners();
  }

  void _putLists(List<TaskList> lists) {
    if (lists.isEmpty) return;
    for (final l in lists) {
      _lists[l.id] = l;
    }
    sink?.listsChanged(lists, const []);
    notifyListeners();
  }

  List<Task> _descendantsOf(String id) {
    final result = <Task>[];
    // Parents can form a loop: two devices nesting A under B and B under A
    // offline both win the merge, and another app may make a task its own
    // parent. Each task is visited once, so that ends.
    final seen = {id};
    void walk(String parentId) {
      for (final child in _tasks.values.where((t) => t.parentId == parentId)) {
        if (!seen.add(child.id)) continue;
        result.add(child);
        walk(child.id);
      }
    }

    walk(id);
    return result;
  }

  int _byOrder(Task a, Task b) {
    final byOrder = a.sortOrder.compareTo(b.sortOrder);
    // Ties happen when other clients write equal sort orders; fall back to a
    // stable key so the list does not flicker between renders.
    return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
  }

  int _byListThenOrder(Task a, Task b) {
    final listA = _lists[a.listId]?.sortOrder ?? 0;
    final listB = _lists[b.listId]?.sortOrder ?? 0;
    return listA != listB ? listA.compareTo(listB) : _byOrder(a, b);
  }
}

const Object _keep = Object();

/// What [TaskStore._currentCounts] counted, for the day it counted on.
class _Counts {
  _Counts(this.day);

  final DateTime day;
  final Map<String, int> open = {};
  final Map<String, int> subtasks = {};
  final List<int> smart = List.filled(SmartList.values.length, 0);
}
