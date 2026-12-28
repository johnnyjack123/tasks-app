/// What restoring a backup changes, worked out before anything changes, so
/// the user sees it first.
library;

import 'package:flutter/foundation.dart';

import '../reminders/saved_places.dart';
import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import 'backup.dart';

/// What about a task a restore changes, in the words the preview uses.
enum TaskAspect {
  title,
  notes,
  date,
  priority,
  reopened,
  completed,
  list,
  parent,
  attachments,
  location,
  repeat,
  hidden,
}

/// A task that exists now and in the backup, but differently.
@immutable
class TaskChange {
  const TaskChange(this.before, this.after, this.aspects);

  final Task before;
  final Task after;

  /// Never empty: a task that only moved within its list counts in
  /// [RestorePlan.reordered] instead.
  final Set<TaskAspect> aspects;
}

/// A list that exists now and in the backup, but under another name, colour
/// or symbol.
typedef ListChange = ({TaskList before, TaskList after});

/// The difference between the tasks and places now and a backup.
///
/// Tasks of a list that comes back or goes count with that list, not one by
/// one: the preview names the list and how many tasks it holds.
class RestorePlan {
  RestorePlan._({
    required this.contents,
    required this.listsBack,
    required this.listsGone,
    required this.listsChanged,
    required this.tasksBack,
    required this.tasksGone,
    required this.tasksChanged,
    required this.reordered,
    required this.placesBack,
    required this.placesGone,
    required this.placesChanged,
    required this._tasksPerList,
  });

  /// Compares what [store] and [places] hold with [backup], its lists
  /// matched by name where their ids differ ([matchListsByName]).
  factory RestorePlan.of(
    BackupContents backup, {
    required TaskStore store,
    List<SavedPlace> places = const [],
  }) {
    final contents = matchListsByName(backup, store.lists);
    final backupLists = {for (final list in contents.lists) list.id: list};
    // As TaskStore.replaceAll: a task without its list is not restored.
    final backupTasks = {
      for (final task in contents.tasks)
        if (backupLists.containsKey(task.listId)) task.id: task,
    };
    final nowLists = {for (final list in store.lists) list.id: list};

    final tasksPerList = <String, int>{};
    for (final task in backupTasks.values) {
      if (!nowLists.containsKey(task.listId)) {
        tasksPerList.update(task.listId, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    for (final task in store.allTasks) {
      if (!backupLists.containsKey(task.listId)) {
        tasksPerList.update(task.listId, (n) => n + 1, ifAbsent: () => 1);
      }
    }

    final tasksBack = <Task>[];
    final tasksChanged = <TaskChange>[];
    var reordered = 0;
    for (final task in backupTasks.values) {
      if (!nowLists.containsKey(task.listId)) continue;
      final now = store.taskById(task.id);
      if (now == null) {
        tasksBack.add(task);
        continue;
      }
      if (now == task) continue;
      final aspects = _aspects(now, task, backupTasks);
      if (aspects.isEmpty) {
        reordered++;
      } else {
        tasksChanged.add(TaskChange(now, task, aspects));
      }
    }

    final placesNow = {for (final place in places) place.id: place};
    final placesThen = contents.places;
    final placeIds = {
      for (final place in placesThen ?? const <SavedPlace>[]) place.id,
    };

    return RestorePlan._(
      contents: contents,
      listsBack: [
        for (final list in contents.lists)
          if (!nowLists.containsKey(list.id)) list,
      ],
      listsGone: [
        for (final list in store.lists)
          if (!backupLists.containsKey(list.id)) list,
      ],
      listsChanged: [
        for (final list in contents.lists)
          if (nowLists[list.id] case final now?
              when now.name != list.name ||
                  now.color != list.color ||
                  now.icon != list.icon)
            (before: now, after: list),
      ],
      tasksBack: tasksBack,
      tasksGone: [
        for (final task in store.allTasks)
          if (backupLists.containsKey(task.listId) &&
              !backupTasks.containsKey(task.id))
            task,
      ],
      tasksChanged: tasksChanged,
      reordered: reordered,
      // A backup without places leaves them as they are.
      placesBack: [
        for (final place in placesThen ?? const <SavedPlace>[])
          if (!placesNow.containsKey(place.id)) place,
      ],
      placesGone: [
        if (placesThen != null)
          for (final place in places)
            if (!placeIds.contains(place.id)) place,
      ],
      placesChanged: [
        for (final place in placesThen ?? const <SavedPlace>[])
          if (placesNow[place.id] case final now?
              when !sameSavedPlace(now, place))
            place,
      ],
      tasksPerList: tasksPerList,
    );
  }

  final BackupContents contents;

  final List<TaskList> listsBack;

  /// Deleted with all their tasks.
  final List<TaskList> listsGone;
  final List<ListChange> listsChanged;

  /// Tasks that come back into lists that exist now.
  final List<Task> tasksBack;

  /// Tasks deleted from lists that stay.
  final List<Task> tasksGone;
  final List<TaskChange> tasksChanged;

  /// Tasks that change nothing but their place in the order.
  final int reordered;

  final List<SavedPlace> placesBack;
  final List<SavedPlace> placesGone;

  /// As they will be.
  final List<SavedPlace> placesChanged;

  final Map<String, int> _tasksPerList;

  /// How many tasks a list in [listsBack] or [listsGone] brings or takes.
  int tasksIn(TaskList list) => _tasksPerList[list.id] ?? 0;

  bool get isEmpty =>
      listsBack.isEmpty &&
      listsGone.isEmpty &&
      listsChanged.isEmpty &&
      tasksBack.isEmpty &&
      tasksGone.isEmpty &&
      tasksChanged.isEmpty &&
      reordered == 0 &&
      placesBack.isEmpty &&
      placesGone.isEmpty &&
      placesChanged.isEmpty;

  /// Makes [store] and [places] what the backup holds.
  void apply(TaskStore store, {SavedPlacesController? places}) {
    store.replaceAll(lists: contents.lists, tasks: contents.tasks);
    if (contents.places case final saved? when places != null) {
      places.replaceAll(saved);
    }
  }

  static Set<TaskAspect> _aspects(
    Task now,
    Task then,
    Map<String, Task> backupTasks,
  ) {
    // A parent the backup lacks is dropped on restore (replaceAll).
    final parentThen = backupTasks.containsKey(then.parentId)
        ? then.parentId
        : null;
    return {
      if (now.title != then.title) TaskAspect.title,
      if (now.notes != then.notes) TaskAspect.notes,
      if (now.dueDate != then.dueDate || now.dueTime != then.dueTime)
        TaskAspect.date,
      if (now.priority != then.priority) TaskAspect.priority,
      if (now.isCompleted && !then.isCompleted) TaskAspect.reopened,
      // Also one ticked off again since, which the list shows elsewhere.
      if (then.isCompleted && now.completedAt != then.completedAt)
        TaskAspect.completed,
      if (now.listId != then.listId) TaskAspect.list,
      if (now.parentId != parentThen) TaskAspect.parent,
      if (!listEquals(now.attachments, then.attachments))
        TaskAspect.attachments,
      if (now.location != then.location) TaskAspect.location,
      if (now.recurrence != then.recurrence) TaskAspect.repeat,
      if (now.hiddenUntilDue != then.hiddenUntilDue) TaskAspect.hidden,
    };
  }
}
