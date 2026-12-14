import 'models.dart';

/// [siblings] with the flagged ones first, each part keeping its order:
/// flagged tasks rise to the top of their list, and of their parent's
/// subtasks.
///
/// [flagged] tells which count as flagged; the list view passes the flag a
/// task is still placed by while it lingers after a change.
List<Task> flaggedFirst(
  List<Task> siblings, {
  bool Function(Task task) flagged = _isFlagged,
}) => [
  for (final task in siblings)
    if (flagged(task)) task,
  for (final task in siblings)
    if (!flagged(task)) task,
];

/// [flaggedFirst] within each run of tasks from the same list, for views
/// that show several lists one after the other.
List<Task> flaggedFirstPerList(
  List<Task> tasks, {
  bool Function(Task task) flagged = _isFlagged,
}) {
  final result = <Task>[];
  var start = 0;
  for (var i = 1; i <= tasks.length; i++) {
    if (i == tasks.length || tasks[i].listId != tasks[start].listId) {
      result.addAll(flaggedFirst(tasks.sublist(start, i), flagged: flagged));
      start = i;
    }
  }
  return result;
}

bool _isFlagged(Task task) => task.flagged;
