import 'models.dart';

/// [siblings] with the flagged ones first, each part keeping its order:
/// flagged tasks rise to the top of their list, and of their parent's
/// subtasks.
List<Task> flaggedFirst(List<Task> siblings) => [
  for (final task in siblings)
    if (task.flagged) task,
  for (final task in siblings)
    if (!task.flagged) task,
];

/// [flaggedFirst] within each run of tasks from the same list, for views
/// that show several lists one after the other.
List<Task> flaggedFirstPerList(List<Task> tasks) {
  final result = <Task>[];
  var start = 0;
  for (var i = 1; i <= tasks.length; i++) {
    if (i == tasks.length || tasks[i].listId != tasks[start].listId) {
      result.addAll(flaggedFirst(tasks.sublist(start, i)));
      start = i;
    }
  }
  return result;
}
