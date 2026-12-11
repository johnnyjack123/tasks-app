import 'package:flutter/widgets.dart';

import '../../../design/design.dart';
import '../../../l10n/app_localizations.dart';
import '../../../platform/window_chrome.dart';
import '../../attachments/attachment_section.dart';
import '../../attachments/file_drop.dart';
import '../../reminders/location_row.dart';
import '../../shell/task_services.dart';
import '../data/task_store.dart';
import '../domain/models.dart';
import 'task_actions.dart';
import 'task_presentation.dart';
import 'task_view_controller.dart';

/// Details of one task: title, notes, date, flag, list and subtasks.
///
/// Edits apply immediately; there is no save button, as in Apple Reminders.
class TaskInspector extends StatefulWidget {
  const TaskInspector({
    super.key,
    required this.store,
    required this.view,
    required this.taskId,
  });

  final TaskStore store;
  final TaskViewController view;
  final String taskId;

  @override
  State<TaskInspector> createState() => _TaskInspectorState();
}

class _TaskInspectorState extends State<TaskInspector> {
  final AppLinkTextController _title = AppLinkTextController();
  final AppLinkTextController _notes = AppLinkTextController();
  final TextEditingController _newSubtask = TextEditingController();
  final FocusNode _titleFocus = FocusNode(debugLabel: 'details title');
  final FocusNode _notesFocus = FocusNode(debugLabel: 'details notes');
  final FocusNode _newSubtaskFocus = FocusNode(debugLabel: 'new subtask');

  Task? get _task => widget.store.taskById(widget.taskId);

  @override
  void initState() {
    super.initState();
    _load();
    widget.store.addListener(_syncFromStore);
    _titleFocus.addListener(() {
      // An empty title is not saved here (that would delete the task); it
      // snaps back when the field loses focus.
      if (!_titleFocus.hasFocus && _title.text.trim().isEmpty) _load();
    });
  }

  @override
  void didUpdateWidget(TaskInspector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_syncFromStore);
      widget.store.addListener(_syncFromStore);
    }
    if (oldWidget.taskId != widget.taskId) {
      _newSubtask.clear();
      _load();
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_syncFromStore);
    _title.dispose();
    _notes.dispose();
    _newSubtask.dispose();
    _titleFocus.dispose();
    _notesFocus.dispose();
    _newSubtaskFocus.dispose();
    super.dispose();
  }

  void _load() {
    final task = _task;
    _title.text = task?.title ?? '';
    _notes.text = task?.notes ?? '';
  }

  /// Picks up edits made elsewhere (in the list, by sync) unless the user is
  /// typing in the field.
  void _syncFromStore() {
    final task = _task;
    if (task == null) return;
    if (!_titleFocus.hasFocus && _title.text != task.title) {
      _title.text = task.title;
    }
    if (!_notesFocus.hasFocus && _notes.text != task.notes) {
      _notes.text = task.notes;
    }
  }

  void _addSubtask(Task parent, String title) {
    if (title.trim().isEmpty) return;
    widget.store.addTask(
      listId: parent.listId,
      parentId: parent.id,
      title: title,
    );
    _newSubtask.clear();
    _newSubtaskFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context);

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final task = _task;
        if (task == null) return const SizedBox.shrink();
        final inspector = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The caption buttons may sit above this corner; the header moves
            // below them, and the strip they leave grabs the window.
            Stack(
              children: [
                const Positioned.fill(child: WindowDragArea()),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    spacing.lg,
                    spacing.sm + captionInset(context).height,
                    spacing.sm,
                    0,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            l10n.taskDetails,
                            style: tokens.typography.headline.copyWith(
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                      AppIconButton(
                        icon: AppIcons.close,
                        semanticLabel: l10n.closeDetails,
                        onPressed: widget.view.closeDetails,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  spacing.lg,
                  spacing.xs,
                  spacing.lg,
                  spacing.lg,
                ),
                child: _content(context, task),
              ),
            ),
          ],
        );
        // Files dropped anywhere on the details attach to its task.
        return FileDropTarget(
          taskId: task.id,
          borderRadius: BorderRadius.zero,
          child: inspector,
        );
      },
    );
  }

  Widget _content(BuildContext context, Task task) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final typography = tokens.typography;
    final l10n = AppLocalizations.of(context);
    final store = widget.store;
    final actions = TaskActions(context, store, widget.view);
    final list = store.listById(task.listId);
    final accent = colors.hue(hueOf(list?.color ?? ListColor.blue));
    final today = store.today;
    final due = task.dueDate;
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final nextWeek = DateTime(today.year, today.month, today.day + 7);
    void setDue(DateTime? date) => store.updateTask(task.id, dueDate: date);
    void setTime(DayTime? time) => store.updateTask(task.id, dueTime: time);
    final dueTime = task.dueTime;
    final subtasks = store.childrenOf(
      task.listId,
      parentId: task.id,
      includeCompleted: true,
    );
    final services = TaskServices.maybeOf(context);
    final attachments = services?.attachments;
    final places = services?.places;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppInlineTextField(
          controller: _title,
          focusNode: _titleFocus,
          placeholder: l10n.titlePlaceholder,
          variant: AppInlineTextVariant.title,
          wrap: true,
          links: true,
          onChanged: (text) {
            if (text.trim().isNotEmpty) store.updateTask(task.id, title: text);
          },
          onSubmitted: (_) => _notesFocus.requestFocus(),
        ),
        SizedBox(height: spacing.md),
        AppTextArea(
          controller: _notes,
          focusNode: _notesFocus,
          placeholder: l10n.notesPlaceholder,
          links: true,
          onChanged: (text) => store.updateTask(task.id, notes: text),
        ),
        AppSectionHeader(label: l10n.dueDate),
        Wrap(
          spacing: spacing.xs,
          runSpacing: spacing.xs,
          children: [
            AppChip(
              label: l10n.today,
              selected: due == today,
              onPressed: () => setDue(today),
            ),
            AppChip(
              label: l10n.tomorrow,
              selected: due == tomorrow,
              onPressed: () => setDue(tomorrow),
            ),
            AppChip(
              label: l10n.nextWeek,
              selected: due == nextWeek,
              onPressed: () => setDue(nextWeek),
            ),
            AppChip(
              label: l10n.noDate,
              selected: due == null,
              onPressed: () => setDue(null),
            ),
          ],
        ),
        SizedBox(height: spacing.sm),
        AppCalendar(
          selected: due,
          today: today,
          onSelected: setDue,
          previousMonthLabel: l10n.previousMonth,
          nextMonthLabel: l10n.nextMonth,
        ),
        SizedBox(height: spacing.md),
        const AppDivider(),
        if (due != null) ...[
          _LabeledRow(
            label: l10n.dueTime,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dueTime != null) ...[
                  AppTimeField(
                    value: Duration(minutes: dueTime.minutes),
                    semanticLabel: l10n.dueTime,
                    onChanged: (time) =>
                        setTime(DayTime.fromMinutes(time.inMinutes)),
                  ),
                  SizedBox(width: spacing.sm),
                ],
                AppSwitch(
                  value: dueTime != null,
                  semanticLabel: l10n.dueTime,
                  onChanged: (on) =>
                      setTime(on ? _suggestedTime(due, store.now()) : null),
                ),
              ],
            ),
          ),
          const AppDivider(),
        ],
        _LabeledRow(
          label: l10n.repeat,
          child: Builder(
            builder: (buttonContext) {
              final repeat = task.recurrence;
              final anchor = due ?? today;
              final preset = repeat?.presetFor(anchor);
              void pick(Recurrence? rule) =>
                  store.updateTask(task.id, recurrence: rule);
              return AppButton(
                label: repeat == null || due == null
                    ? l10n.repeatNever
                    : repeatLabel(l10n, repeat, due),
                icon: AppIcons.repeat,
                onPressed: () => showAppMenuBelow(buttonContext, [
                  AppMenuItem(
                    label: l10n.repeatNever,
                    icon: repeat == null ? AppIcons.check : null,
                    onSelected: () => pick(null),
                  ),
                  const AppMenuSeparator(),
                  for (final option in RepeatPreset.values)
                    AppMenuItem(
                      label: presetLabel(l10n, option),
                      icon: preset == option ? AppIcons.check : null,
                      onSelected: () => pick(Recurrence.preset(option)),
                    ),
                  // A rule from another app stays until another is picked.
                  if (repeat != null && preset == null) ...[
                    const AppMenuSeparator(),
                    AppMenuItem(
                      label: repeatLabel(l10n, repeat, anchor),
                      icon: AppIcons.check,
                      enabled: false,
                      onSelected: () {},
                    ),
                  ],
                ]),
              );
            },
          ),
        ),
        const AppDivider(),
        _LabeledRow(
          label: l10n.smartFlagged,
          child: AppSwitch(
            value: task.flagged,
            semanticLabel: l10n.smartFlagged,
            onChanged: (value) => store.updateTask(task.id, flagged: value),
          ),
        ),
        const AppDivider(),
        _LabeledRow(
          label: l10n.list,
          child: Builder(
            builder: (buttonContext) => AppButton(
              label: list?.name ?? '',
              icon: iconOf(list?.icon ?? ListIcon.list),
              onPressed: () => showAppMenuBelow(buttonContext, [
                for (final option in store.lists)
                  AppMenuItem(
                    label: option.name,
                    leading: AppIconBadge(
                      icon: iconOf(option.icon),
                      accent: colors.hue(hueOf(option.color)),
                    ),
                    enabled: option.id != task.listId,
                    onSelected: () => actions.moveToList(task.id, option.id),
                  ),
              ]),
            ),
          ),
        ),
        if (places != null || task.location != null) ...[
          const AppDivider(),
          AppSectionHeader(label: l10n.location),
          LocationRow(store: store, task: task, places: places),
        ],
        const AppDivider(),
        AppSectionHeader(label: l10n.subtasks),
        for (final subtask in subtasks)
          Padding(
            padding: EdgeInsets.symmetric(vertical: spacing.xs),
            child: Row(
              children: [
                AppCheckCircle(
                  checked: subtask.isCompleted,
                  accent: accent,
                  onChanged: (value) => store.setCompleted(subtask.id, value),
                  semanticLabel: subtask.isCompleted
                      ? l10n.markOpen(subtask.title)
                      : l10n.markCompleted(subtask.title),
                ),
                SizedBox(width: spacing.md),
                Expanded(
                  child: AppPressable(
                    onPressed: () => widget.view.openDetails(subtask.id),
                    enlargeHitTarget: false,
                    focusRingRadius: BorderRadius.circular(tokens.radii.xs),
                    builder: (context, state) => Text(
                      subtask.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: typography.body.copyWith(
                        color: subtask.isCompleted
                            ? colors.textSecondary
                            : colors.textPrimary,
                        decoration: state.hovered
                            ? TextDecoration.underline
                            : null,
                        decorationColor: colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: spacing.xs),
          child: Row(
            children: [
              ExcludeSemantics(
                child: GestureDetector(
                  onTap: _newSubtaskFocus.requestFocus,
                  child: Icon(
                    AppIcons.addPlain,
                    size: tokens.metrics.checkSize,
                    color: accent.control,
                  ),
                ),
              ),
              SizedBox(width: spacing.md),
              Expanded(
                child: AppInlineTextField(
                  controller: _newSubtask,
                  focusNode: _newSubtaskFocus,
                  placeholder: l10n.newSubtaskPlaceholder,
                  onSubmitted: (title) => _addSubtask(task, title),
                ),
              ),
            ],
          ),
        ),
        if (attachments != null) ...[
          const AppDivider(),
          AttachmentSection(task: task, service: attachments),
        ],
        SizedBox(height: spacing.lg),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            label: l10n.deleteTask,
            icon: AppIcons.delete,
            variant: AppButtonVariant.destructive,
            onPressed: () => actions.delete(task.id),
          ),
        ),
      ],
    );
  }
}

/// The time a due date gets when its time is switched on: the next full
/// hour on today's date, the morning on any other.
DayTime _suggestedTime(DateTime due, DateTime now) {
  final today =
      due.year == now.year && due.month == now.month && due.day == now.day;
  return today && now.hour < 23
      ? DayTime(now.hour + 1, 0)
      : const DayTime(9, 0);
}

class _LabeledRow extends StatelessWidget {
  const _LabeledRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: tokens.metrics.taskRowMinHeight),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: tokens.typography.body.copyWith(
                color: tokens.colors.textPrimary,
              ),
            ),
          ),
          SizedBox(width: tokens.spacing.md),
          // Labels are single words; the controls (a time field beside a
          // switch, a list's name) need the room.
          Flexible(
            flex: 2,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}
