import 'package:flutter/widgets.dart';

import '../../../design/design.dart';
import '../../../l10n/app_localizations.dart';
import '../data/task_store.dart';
import '../domain/models.dart';
import 'task_presentation.dart';
import 'task_view_controller.dart';

/// Task commands shared by the list, the context menu, keyboard shortcuts
/// and the details panel, so each behaves the same everywhere (including the
/// undo toast).
class TaskActions {
  const TaskActions(this.context, this.store, this.view);

  /// Must be below an [AppToastHost].
  final BuildContext context;
  final TaskStore store;
  final TaskViewController view;

  AppLocalizations get _l10n => AppLocalizations.of(context);

  void delete(String taskId) {
    final task = store.taskById(taskId);
    if (task == null) return;
    final removed = store.deleteTask(taskId);
    if (view.selectedId == taskId) view.select(null);
    _showUndo(_l10n.taskDeleted(task.title), () => store.restoreTasks(removed));
  }

  /// Ticks off the current occurrence of a repeating task, telling when it
  /// is due again, with undo; false when the task does not move on (see
  /// [TaskStore.completeOccurrence]).
  bool completeOccurrence(String taskId) {
    final occurrence = store.completeOccurrence(taskId);
    final next = store.taskById(taskId);
    if (occurrence == null || next == null) return false;
    final date = shortDueLabel(
      context,
      next.dueDate!,
      store.today,
      time: next.dueTime,
    );
    _showUndo(_l10n.repeatedTask(date), () => store.undoOccurrence(occurrence));
    return true;
  }

  /// Handles an edited title; an empty title deletes the task.
  void rename(String taskId, String title) {
    if (title.trim().isEmpty) {
      delete(taskId);
    } else {
      store.updateTask(taskId, title: title);
    }
  }

  /// Moves the task with its subtasks to the end of [listId].
  void moveToList(String taskId, String listId) {
    final before = store.subtreeOf(taskId);
    final list = store.listById(listId);
    if (before.isEmpty || list == null || before.first.listId == listId) return;
    store.moveTask(taskId, listId: listId);
    _showUndo(_l10n.movedToList(list.name), () => store.restoreTasks(before));
  }

  void setDueToday(String taskId) =>
      store.updateTask(taskId, dueDate: store.today);

  void clearDueDate(String taskId) => store.updateTask(taskId, dueDate: null);

  /// Context-menu entries for [task].
  ///
  /// [structureEditable] enables indent and outdent, which only make sense
  /// where the task tree is visible.
  List<AppMenuEntry> menuFor(
    Task task, {
    required bool structureEditable,
    required ValueChanged<bool> onCompletedChanged,
    VoidCallback? onEditTitle,
  }) {
    final l10n = _l10n;
    final colors = context.tokens.colors;
    final siblings = store.childrenOf(
      task.listId,
      parentId: task.parentId,
      includeCompleted: true,
    );
    final canIndent = siblings.isNotEmpty && siblings.first.id != task.id;
    final otherLists = store.lists.where((l) => l.id != task.listId);

    return [
      AppMenuItem(
        label: l10n.openDetails,
        icon: AppIcons.info,
        shortcut: shortcutLabel(l10n, 'I'),
        onSelected: () => view.openDetails(task.id),
      ),
      if (onEditTitle != null)
        AppMenuItem(
          label: l10n.editTitle,
          icon: AppIcons.edit,
          shortcut: '↵',
          onSelected: onEditTitle,
        ),
      const AppMenuSeparator(),
      AppMenuItem(
        label: task.isCompleted ? l10n.markOpenShort : l10n.markCompletedShort,
        icon: AppIcons.check,
        shortcut: shortcutLabel(l10n, '␣', control: false),
        onSelected: () => onCompletedChanged(!task.isCompleted),
      ),
      AppMenuItem(
        label: task.flagged ? l10n.unflagTask : l10n.flagTask,
        icon: task.flagged ? AppIcons.flagOutline : AppIcons.flagFilled,
        shortcut: shortcutLabel(l10n, 'F', shift: true),
        onSelected: () => store.toggleFlag(task.id),
      ),
      if (task.dueDate == null || task.dueDate != store.today)
        AppMenuItem(
          label: l10n.dueToday,
          icon: AppIcons.dateAdd,
          shortcut: shortcutLabel(l10n, 'T'),
          onSelected: () => setDueToday(task.id),
        ),
      if (task.dueDate != null)
        AppMenuItem(
          label: l10n.removeDate,
          icon: AppIcons.dateRemove,
          onSelected: () => clearDueDate(task.id),
        ),
      if (structureEditable) ...[
        const AppMenuSeparator(),
        AppMenuItem(
          label: l10n.indent,
          icon: AppIcons.indent,
          shortcut: shortcutLabel(l10n, 'Tab', control: false),
          enabled: canIndent,
          onSelected: () => store.indentTask(task.id),
        ),
        AppMenuItem(
          label: l10n.outdent,
          icon: AppIcons.outdent,
          shortcut: shortcutLabel(l10n, 'Tab', control: false, shift: true),
          enabled: task.parentId != null,
          onSelected: () => store.outdentTask(task.id),
        ),
      ],
      if (otherLists.isNotEmpty) ...[
        const AppMenuSeparator(),
        AppMenuSectionLabel(l10n.moveTo),
        for (final list in otherLists)
          AppMenuItem(
            label: list.name,
            leading: AppIconBadge(
              icon: iconOf(list.icon),
              accent: colors.hue(hueOf(list.color)),
            ),
            onSelected: () => moveToList(task.id, list.id),
          ),
      ],
      const AppMenuSeparator(),
      AppMenuItem(
        label: l10n.deleteTask,
        icon: AppIcons.delete,
        destructive: true,
        shortcut: defaultShortcutDelete(l10n),
        onSelected: () => delete(task.id),
      ),
    ];
  }

  void _showUndo(String message, VoidCallback undo) {
    AppToastHost.show(
      context,
      message: message,
      actionLabel: _l10n.undo,
      onAction: undo,
    );
  }
}

/// Label of the delete key on this platform.
String defaultShortcutDelete(AppLocalizations l10n) =>
    shortcutLabel(l10n, l10n.keyDelete, control: false);
