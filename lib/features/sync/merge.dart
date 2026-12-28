import '../tasks/data/task_database.dart' show SyncField;
import '../tasks/domain/models.dart';

/// Combines the server's version of a task with local edits that have not
/// been uploaded yet: fields edited here ([dirty], a [SyncField] mask) keep
/// the local value, all others take the server's.
///
/// A field changed on both sides keeps the local value. The user changed it
/// last on this device, and the result is the same however often it runs,
/// so there are no conflict copies to sort out.
///
/// One exception: a repeating task the server has at a later date keeps
/// that date. Another device ticked an occurrence off there, while the
/// date changed here is most often this device moving the task to today
/// on its own (TaskStore.catchUpRepeats), with data from before that tick;
/// keeping it would bring the done occurrence back.
Task mergeTask({
  required Task remote,
  required Task local,
  required int dirty,
}) {
  final movedOn =
      remote.repeats &&
      local.repeats &&
      remote.dueDate!.isAfter(local.dueDate!);
  bool mine(SyncField field) =>
      dirty & field.bit != 0 && !(field == SyncField.dueDate && movedOn);
  return Task(
    id: local.id,
    listId: mine(SyncField.list) ? local.listId : remote.listId,
    parentId: mine(SyncField.parent) ? local.parentId : remote.parentId,
    title: mine(SyncField.title) ? local.title : remote.title,
    notes: mine(SyncField.notes) ? local.notes : remote.notes,
    dueDate: mine(SyncField.dueDate) ? local.dueDate : remote.dueDate,
    dueTime: mine(SyncField.dueDate) ? local.dueTime : remote.dueTime,
    priority: mine(SyncField.priority) ? local.priority : remote.priority,
    completedAt: mine(SyncField.completed)
        ? local.completedAt
        : remote.completedAt,
    sortOrder: mine(SyncField.sortOrder) ? local.sortOrder : remote.sortOrder,
    attachments: mine(SyncField.attachments)
        ? local.attachments
        : _withPending(remote.attachments, local.attachments),
    location: mine(SyncField.location) ? local.location : remote.location,
    recurrence: mine(SyncField.recurrence)
        ? local.recurrence
        : remote.recurrence,
    hiddenUntilDue: mine(SyncField.dueDate)
        ? local.hiddenUntilDue
        : remote.hiddenUntilDue,
  );
}

/// The server's attachments plus files still waiting for their upload,
/// which the server cannot know yet.
List<Attachment> _withPending(List<Attachment> remote, List<Attachment> local) {
  final pending = local.where((a) => !a.isUploaded);
  return pending.isEmpty ? remote : [...remote, ...pending];
}

/// [mergeTask] for lists. Icon and order exist only in this app, so they
/// always stay local.
TaskList mergeList({
  required TaskList remote,
  required TaskList local,
  required int dirty,
}) => local.copyWith(
  name: dirty & SyncField.name.bit != 0 ? local.name : remote.name,
  color: dirty & SyncField.color.bit != 0 ? local.color : remote.color,
);
