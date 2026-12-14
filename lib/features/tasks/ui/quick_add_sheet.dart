import 'package:flutter/widgets.dart';

import '../../../design/design.dart';
import '../../../l10n/app_localizations.dart';
import '../data/task_store.dart';
import '../domain/models.dart';
import 'task_presentation.dart';

/// Where a task added from the "+" button goes, and what it starts with,
/// e.g. due today in the Today list.
typedef QuickAddTarget = ({String listId, DateTime? dueDate, bool flagged});

/// Asks for a new task: a title, optionally notes, a day and time, and a
/// flag. With touch in a sheet from the bottom edge, as Google Tasks does,
/// with Android's own pickers; on a desktop in a dialog. The task goes to
/// the top of its list, once the sheet is out of the way, so its row is
/// seen arriving.
Future<Task?> showQuickAdd(
  BuildContext context, {
  required TaskStore store,
  required QuickAddTarget target,
}) async {
  final tokens = context.tokens;
  final spacing = tokens.spacing;
  final form = _QuickAddSheet(store: store, target: target);
  final draft = tokens.isTouchPlatform
      ? await showAppSheet<_Draft>(
          context: context,
          builder: (_) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(spacing.lg, spacing.sm, spacing.md, 0),
            child: form,
          ),
        )
      : await showAppModal<_Draft>(
          context: context,
          dismissLabel: AppLocalizations.of(context).cancel,
          builder: (_) =>
              AppModalPanel(width: tokens.metrics.inspectorWidth, child: form),
        );
  if (draft == null) return null;
  return store.addTask(
    listId: target.listId,
    title: draft.title,
    notes: draft.notes,
    dueDate: draft.due,
    dueTime: draft.time,
    flagged: draft.flagged,
    atTop: true,
  );
}

typedef _Draft = ({
  String title,
  String notes,
  DateTime? due,
  DayTime? time,
  bool flagged,
});

class _QuickAddSheet extends StatefulWidget {
  const _QuickAddSheet({required this.store, required this.target});

  final TaskStore store;
  final QuickAddTarget target;

  @override
  State<_QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<_QuickAddSheet> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _notes = TextEditingController();
  final FocusNode _titleFocus = FocusNode(debugLabel: 'quick add title');
  final FocusNode _notesFocus = FocusNode(debugLabel: 'quick add notes');

  late DateTime? _due = widget.target.dueDate;
  DayTime? _time;
  late bool _flagged = widget.target.flagged;
  bool _showNotes = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _titleFocus.dispose();
    _notesFocus.dispose();
    super.dispose();
  }

  bool get _canSave => _title.text.trim().isNotEmpty;

  void _save() {
    if (!_canSave) return;
    Navigator.of(context).pop<_Draft>((
      title: _title.text,
      notes: _showNotes ? _notes.text : '',
      due: _due,
      time: _due == null ? null : _time,
      flagged: _flagged,
    ));
  }

  AppAccent _accent(BuildContext context) {
    final list = widget.store.listById(widget.target.listId);
    return context.tokens.colors.hue(hueOf(list?.color ?? ListColor.blue));
  }

  /// [anchor] is the button pressed; on a desktop the calendar opens
  /// below it.
  Future<void> _pickDate(BuildContext anchor) async {
    final today = widget.store.today;
    final picked = await showAppDatePicker(
      anchor,
      initial: _due ?? today,
      first: DateTime(today.year - 5),
      today: today,
      last: DateTime(today.year + 10, 12, 31),
      accent: _accent(context),
    );
    if (picked != null && mounted) setState(() => _due = picked);
  }

  Future<void> _pickTime(BuildContext anchor) async {
    final picked = await showAppTimePicker(
      anchor,
      initial: Duration(minutes: (_time ?? const DayTime(9, 0)).minutes),
      accent: _accent(context),
    );
    if (picked != null && mounted) {
      setState(() => _time = DayTime.fromMinutes(picked.inMinutes));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context);
    final due = _due;
    final time = _time;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.only(end: spacing.sm),
          child: AppInlineTextField(
            controller: _title,
            focusNode: _titleFocus,
            autofocus: true,
            placeholder: l10n.newTaskPlaceholder,
            variant: AppInlineTextVariant.title,
            wrap: true,
            onSubmitted: (_) => _save(),
          ),
        ),
        if (_showNotes)
          Padding(
            padding: EdgeInsetsDirectional.only(
              top: spacing.xs,
              end: spacing.sm,
            ),
            child: AppTextArea(
              controller: _notes,
              focusNode: _notesFocus,
              placeholder: l10n.notesPlaceholder,
            ),
          ),
        if (due != null)
          Padding(
            padding: EdgeInsets.only(top: spacing.sm),
            child: Wrap(
              spacing: spacing.xs,
              runSpacing: spacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Builder(
                  builder: (chip) => AppChip(
                    label: shortDueLabel(context, due, widget.store.today),
                    icon: AppIcons.calendarFill,
                    selected: true,
                    onPressed: () => _pickDate(chip),
                  ),
                ),
                Builder(
                  builder: (chip) => AppChip(
                    label: time == null
                        ? l10n.quickAddTime
                        : formatTimeOfDay(Duration(minutes: time.minutes)),
                    icon: AppIcons.clock,
                    selected: time != null,
                    onPressed: () => _pickTime(chip),
                  ),
                ),
                AppIconButton(
                  icon: AppIcons.close,
                  semanticLabel: time == null
                      ? l10n.removeDate
                      : l10n.removeTime,
                  onPressed: () => setState(() {
                    if (_time != null) {
                      _time = null;
                    } else {
                      _due = null;
                    }
                  }),
                ),
              ],
            ),
          ),
        SizedBox(height: spacing.xs),
        Row(
          children: [
            AppIconButton(
              icon: AppIcons.notes,
              semanticLabel: l10n.quickAddNotes,
              active: _showNotes,
              onPressed: () {
                setState(() => _showNotes = !_showNotes);
                if (_showNotes) {
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => _notesFocus.requestFocus(),
                  );
                }
              },
            ),
            Builder(
              builder: (button) => AppIconButton(
                icon: AppIcons.clock,
                semanticLabel: l10n.quickAddDate,
                active: due != null,
                onPressed: () => _pickDate(button),
              ),
            ),
            AppIconButton(
              icon: _flagged ? AppIcons.flagFilled : AppIcons.flagOutline,
              semanticLabel: _flagged ? l10n.unflagTask : l10n.flagTask,
              active: _flagged,
              activeAccent: colors.hue(AppHue.orange),
              onPressed: () => setState(() => _flagged = !_flagged),
            ),
            const Spacer(),
            AppButton(
              label: l10n.quickAddSave,
              onPressed: _canSave ? _save : null,
            ),
          ],
        ),
        SizedBox(height: spacing.xs),
      ],
    );
  }
}
