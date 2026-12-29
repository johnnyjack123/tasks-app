import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../design/design.dart';
import '../../../l10n/app_localizations.dart';
import '../../../platform/window_chrome.dart';
import '../../attachments/attachment_section.dart';
import '../../attachments/file_drop.dart';
import '../../reminders/deadlines.dart';
import '../../reminders/location_row.dart';
import '../../reminders/reminder_scheduler.dart';
import '../../shell/task_services.dart';
import '../data/task_store.dart';
import '../domain/models.dart';
import 'task_actions.dart';
import 'task_presentation.dart';
import 'task_view_controller.dart';

/// Details of one task: title, notes, date, flag, list and subtasks, on
/// grouped cards as in the settings.
///
/// Edits apply immediately; there is no save button, as in Apple Reminders.
class TaskInspector extends StatefulWidget {
  const TaskInspector({
    super.key,
    required this.store,
    required this.view,
    required this.taskId,
    this.asPage = false,
  });

  final TaskStore store;
  final TaskViewController view;
  final String taskId;

  /// Shown as a phone's page of its own instead of a panel: a way back to
  /// the list instead of a close button, clear of the system bars.
  final bool asPage;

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
    // The new subtask pushes the field down, maybe under the keyboard.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final field = _newSubtaskFocus.context;
      if (field == null || !field.mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          field,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: context.tokens.motion.standard,
          curve: context.tokens.motion.enterCurve,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context);
    final asPage = widget.asPage;

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final task = _task;
        if (task == null) return const SizedBox.shrink();
        final list = widget.store.listById(task.listId);
        final header = asPage
            ? _PageHeader(
                label: list?.name ?? l10n.back,
                onBack: widget.view.closeDetails,
              )
            : _PanelHeader(onClose: widget.view.closeDetails);
        final body = _content(context, task);
        final inspector = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              // The keyboard shortens the page rather than covering its
              // end, so the field being typed in scrolls into view. Only
              // this Builder reads it, as it changes on every frame of the
              // keyboard's slide; the form inside is built once.
              child: Builder(
                builder: (context) {
                  final keyboard = asPage
                      ? MediaQuery.viewInsetsOf(context).bottom
                      : 0.0;
                  final bottomBar = asPage && keyboard == 0
                      ? MediaQuery.paddingOf(context).bottom
                      : 0.0;
                  return Padding(
                    padding: EdgeInsets.only(bottom: keyboard),
                    child: AppScrollView(
                      padding: EdgeInsets.fromLTRB(
                        spacing.md,
                        spacing.xs,
                        spacing.md,
                        spacing.xl + bottomBar,
                      ),
                      child: body,
                    ),
                  );
                },
              ),
            ),
          ],
        );
        // Files dropped anywhere on the details attach to its task.
        final content = FileDropTarget(
          taskId: task.id,
          borderRadius: BorderRadius.zero,
          child: inspector,
        );
        return asPage
            ? ColoredBox(color: colors.groupedBackground, child: content)
            : content;
      },
    );
  }

  Widget _content(BuildContext context, Task task) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final typography = tokens.typography;
    final metrics = tokens.metrics;
    final l10n = AppLocalizations.of(context);
    final store = widget.store;
    final actions = TaskActions(context, store, widget.view);
    final list = store.listById(task.listId);
    final accent = colors.hue(hueOf(list?.color ?? ListColor.blue));
    final touch = tokens.isTouchPlatform;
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
    final repeat = task.recurrence;
    final preset = repeat?.presetFor(due ?? today);
    final deadline = deadlineOf(task, today: today);

    Widget badge(IconData icon, AppHue hue) =>
        AppIconBadge(icon: icon, accent: colors.hue(hue), square: true);
    final chooser = Icon(
      AppIcons.choose,
      size: metrics.disclosureSize,
      color: colors.textPlaceholder,
    );

    Future<void> pickDate() async {
      final picked = await showAppDatePicker(
        context,
        initial: due ?? today,
        first: DateTime(today.year - 5),
        today: today,
        last: DateTime(today.year + 10, 12, 31),
        accent: accent,
      );
      if (picked != null) setDue(picked);
    }

    Future<void> pickTime(DateTime due) async {
      final picked = await showAppTimePicker(
        context,
        initial: Duration(
          minutes: (dueTime ?? _suggestedTime(due, store.now())).minutes,
        ),
        accent: accent,
      );
      if (picked != null) setTime(DayTime.fromMinutes(picked.inMinutes));
    }

    void pickRepeat(BuildContext rowContext) {
      void pick(Recurrence? rule) =>
          store.updateTask(task.id, recurrence: rule);
      showAppMenuBelow(rowContext, [
        AppMenuItem(
          label: l10n.repeatNever,
          checked: repeat == null,
          onSelected: () => pick(null),
        ),
        const AppMenuSeparator(),
        for (final option in RepeatPreset.values)
          AppMenuItem(
            label: presetLabel(l10n, option),
            checked: preset == option,
            onSelected: () => pick(Recurrence.preset(option)),
          ),
        // A rule from another app stays until another is picked.
        if (repeat != null && preset == null) ...[
          const AppMenuSeparator(),
          AppMenuItem(
            label: repeatLabel(l10n, repeat, due ?? today),
            checked: true,
            enabled: false,
            onSelected: () {},
          ),
        ],
      ], alignEnd: true);
    }

    final quickDates = Wrap(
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
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppFormSection(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                spacing.md,
                spacing.sm,
                spacing.md,
                spacing.xs,
              ),
              child: AppInlineTextField(
                controller: _title,
                focusNode: _titleFocus,
                placeholder: l10n.titlePlaceholder,
                variant: AppInlineTextVariant.title,
                wrap: true,
                links: true,
                onChanged: (text) {
                  if (text.trim().isNotEmpty) {
                    store.updateTask(task.id, title: text);
                  }
                },
                onSubmitted: (_) => _notesFocus.requestFocus(),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: spacing.md,
                vertical: spacing.xs,
              ),
              child: AppTextArea(
                controller: _notes,
                focusNode: _notesFocus,
                placeholder: l10n.notesPlaceholder,
                links: true,
                onChanged: (text) => store.updateTask(task.id, notes: text),
              ),
            ),
          ],
        ),
        SizedBox(height: spacing.lg),
        AppFormSection(
          children: [
            AppFormRow(
              leading: badge(AppIcons.calendarFill, AppHue.red),
              title: l10n.dueDate,
              value: due == null
                  ? l10n.noDate
                  : longDayLabel(context, due, today),
              chevron: touch,
              // Phones pick the day in Android's calendar dialog; the
              // desktop has the month right here.
              onPressed: touch ? pickDate : null,
              below: Padding(
                padding: EdgeInsets.only(top: spacing.xxs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    quickDates,
                    if (!touch) ...[
                      SizedBox(height: spacing.sm),
                      AppCalendar(
                        selected: due,
                        today: today,
                        onSelected: setDue,
                        previousMonthLabel: l10n.previousMonth,
                        nextMonthLabel: l10n.nextMonth,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (due != null)
              AppFormRow(
                leading: badge(AppIcons.time, AppHue.blue),
                title: l10n.dueTime,
                value: touch && dueTime != null
                    ? formatTimeOfDay(Duration(minutes: dueTime.minutes))
                    : null,
                onPressed: touch ? () => pickTime(due) : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (dueTime != null && !touch) ...[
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
            Builder(
              builder: (rowContext) => AppFormRow(
                leading: badge(AppIcons.repeat, AppHue.graphite),
                title: l10n.repeat,
                value: repeat == null || due == null
                    ? l10n.repeatNever
                    : repeatLabel(l10n, repeat, due),
                trailing: chooser,
                onPressed: () => pickRepeat(rowContext),
              ),
            ),
            if (deadline != null)
              _DeadlineRow(
                deadline: deadline,
                today: today,
                reminders: services?.reminders,
                leading: badge(AppIcons.overdue, AppHue.purple),
              ),
          ],
        ),
        SizedBox(height: spacing.lg),
        AppFormSection(
          children: [
            AppFormRow(
              leading: badge(AppIcons.flagFilled, AppHue.orange),
              title: l10n.smartFlagged,
              trailing: AppSwitch(
                value: task.flagged,
                semanticLabel: l10n.smartFlagged,
                onChanged: (value) => store.updateTask(task.id, flagged: value),
              ),
            ),
            Builder(
              builder: (rowContext) => AppFormRow(
                leading: AppIconBadge(
                  icon: iconOf(list?.icon ?? ListIcon.list),
                  accent: accent,
                ),
                title: l10n.list,
                value: list?.name ?? '',
                trailing: chooser,
                onPressed: () => showAppMenuBelow(rowContext, [
                  for (final option in store.lists)
                    AppMenuItem(
                      label: option.name,
                      leading: AppIconBadge(
                        icon: iconOf(option.icon),
                        accent: colors.hue(hueOf(option.color)),
                      ),
                      checked: option.id == task.listId,
                      onSelected: () {
                        if (option.id != task.listId) {
                          actions.moveToList(task.id, option.id);
                        }
                      },
                    ),
                ], alignEnd: true),
              ),
            ),
          ],
        ),
        if (places != null || task.location != null) ...[
          SizedBox(height: spacing.lg),
          AppFormSection(
            children: [
              LocationRow(
                store: store,
                task: task,
                places: places,
                saved: services?.savedPlaces,
              ),
            ],
          ),
        ],
        SizedBox(height: spacing.lg),
        AppFormSection(
          header: l10n.subtasks,
          children: [
            for (final subtask in subtasks)
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.md,
                  vertical: spacing.sm,
                ),
                child: Row(
                  children: [
                    AppCheckCircle(
                      checked: subtask.isCompleted,
                      accent: accent,
                      onChanged: (value) =>
                          store.setCompleted(subtask.id, value),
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
              padding: EdgeInsets.symmetric(
                horizontal: spacing.md,
                vertical: spacing.sm,
              ),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: GestureDetector(
                      onTap: _newSubtaskFocus.requestFocus,
                      child: Icon(
                        AppIcons.addPlain,
                        size: metrics.checkSize,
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
          ],
        ),
        if (attachments != null) ...[
          SizedBox(height: spacing.sm),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: spacing.xs),
            child: AttachmentSection(task: task, service: attachments),
          ),
        ],
        SizedBox(height: spacing.lg),
        AppFormSection(
          children: [
            AppFormRow(
              leading: badge(AppIcons.delete, AppHue.red),
              title: l10n.deleteTask,
              destructive: true,
              onPressed: () => actions.delete(task.id),
            ),
          ],
        ),
      ],
    );
  }
}

/// The desktop panel's top: its name and a close button, below the
/// window's caption buttons where they sit above this corner.
class _PanelHeader extends StatelessWidget {
  const _PanelHeader({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context);
    return Stack(
      children: [
        // The strip the caption buttons leave grabs the window.
        const Positioned.fill(child: WindowDragArea()),
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            spacing.lg,
            spacing.sm + captionInset(context).height,
            spacing.sm,
            spacing.xs,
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
                onPressed: onClose,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A phone page's top: back to the list, named after it, under the status
/// bar.
class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.label, required this.onBack});

  final String label;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final metrics = tokens.metrics;
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      child: SizedBox(
        height: metrics.toolbarHeight,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: EdgeInsetsDirectional.only(start: spacing.xs),
            child: AppPressable(
              onPressed: onBack,
              semanticLabel: '${l10n.back}, $label',
              focusRingRadius: BorderRadius.circular(tokens.radii.sm),
              builder: (context, state) => Opacity(
                opacity: state.pressed ? 0.5 : 1,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      AppIcons.back,
                      size: metrics.iconSize + spacing.xxs,
                      color: colors.accentText,
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: metrics.sidebarWidth,
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typography.body.copyWith(
                          color: colors.accentText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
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

/// The deadline found in the task's text, and when it reminds of it, so the
/// user sees that "bis 24. Dezember" was understood.
class _DeadlineRow extends StatelessWidget {
  const _DeadlineRow({
    required this.deadline,
    required this.today,
    required this.reminders,
    required this.leading,
  });

  final Deadline deadline;
  final DateTime today;

  /// Null where the platform cannot remind; then only the date shows.
  final ReminderSettingsController? reminders;
  final Widget leading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reminders = this.reminders;
    Widget row(String? subtitle) => AppFormRow(
      leading: leading,
      title: l10n.deadlineFound,
      value: shortDueLabel(context, deadline.date, today, time: deadline.time),
      subtitle: subtitle,
    );
    if (reminders == null) return row(null);
    return ListenableBuilder(
      listenable: reminders,
      builder: (context, _) {
        final settings = reminders.settings;
        final deadlines = settings.deadlines;
        if (!settings.enabled || !deadlines.enabled) {
          return row(l10n.deadlineRemindersOff);
        }
        final first = shortDueLabel(
          context,
          deadlineReminderDays(deadline, deadlines).first,
          today,
        );
        return row(
          deadlines.everyDays == 0
              ? l10n.deadlineRemindsOn(first)
              : l10n.deadlineRemindsFrom(
                  first,
                  deadlines.everyDays == 7
                      ? l10n.deadlineOftenWeek
                      : l10n.deadlineOftenDays(deadlines.everyDays),
                ),
        );
      },
    );
  }
}
