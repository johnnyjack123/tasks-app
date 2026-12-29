import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../design/design.dart';
import '../../../l10n/app_localizations.dart';
import '../../shell/task_services.dart';
import '../domain/models.dart';
import 'task_presentation.dart';

/// One task: completion circle, editable title, notes, metadata and the
/// hover buttons for details and flag.
class TaskRow extends StatefulWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.accent,
    required this.today,
    this.now,
    required this.onCompletedChanged,
    required this.onRename,
    required this.onToggleFlag,
    required this.onSelect,
    required this.onOpenDetails,
    this.depth = 0,
    this.listLabel,
    this.listAccent,
    this.subtaskCount = 0,
    this.selected = false,
    this.focused = false,
    this.expanded,
    this.onExpandedChanged,
    this.onEditingChanged,
    this.dropParent = false,
  });

  final Task task;

  /// Colour roles of the task's list.
  final AppAccent accent;
  final DateTime today;

  /// The current time, to show a task due earlier today as overdue; without
  /// it only past days count.
  final DateTime? now;
  final ValueChanged<bool> onCompletedChanged;

  /// Called with the edited title; an empty title means "delete".
  final ValueChanged<String> onRename;
  final VoidCallback onToggleFlag;
  final VoidCallback onSelect;
  final VoidCallback onOpenDetails;

  /// Nesting level for subtasks shown inline under their parent.
  final int depth;

  /// List name, shown in views that mix lists without grouping by list.
  final String? listLabel;
  final AppAccent? listAccent;

  /// Shown as metadata where subtasks are not rendered inline.
  final int subtaskCount;

  final bool selected;

  /// The list has keyboard focus; the selected row then shows a focus ring.
  final bool focused;

  /// Whether inline subtasks are shown; null hides the disclosure chevron.
  final bool? expanded;
  final ValueChanged<bool>? onExpandedChanged;
  final ValueChanged<bool>? onEditingChanged;

  /// A dragged task would become a subtask of this row.
  final bool dropParent;

  /// Horizontal offset of nesting level [depth] relative to depth 0.
  static double indentOf(AppThemeData tokens, int depth) =>
      depth * (tokens.metrics.checkSize + tokens.spacing.md);

  /// Start inset of the check circle at depth 0: the disclosure gutter.
  static double gutterOf(AppThemeData tokens) => AppDisclosure.widthOf(tokens);

  /// With touch, how long a tap waits for a second one, which flags the
  /// task, before it opens the title for editing. Android counts taps up
  /// to 300 ms apart; a little less keeps the single tap feeling direct and
  /// still leaves time for a relaxed double tap.
  static const doubleTapWindow = Duration(milliseconds: 250);

  /// Lines of the title and of the notes shown while not editing.
  static const maxLines = 2;

  @override
  State<TaskRow> createState() => TaskRowState();
}

class TaskRowState extends State<TaskRow> {
  bool _hovered = false;
  bool _buttonFocused = false;
  bool _editing = false;

  /// With touch, a first tap waiting for a second.
  Timer? _tap;
  final TextEditingController _controller = TextEditingController();
  final FocusNode _editFocus = FocusNode(debugLabel: 'task title');

  @override
  void initState() {
    super.initState();
    _editFocus.addListener(() {
      if (!_editFocus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(TaskRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  @override
  void dispose() {
    _tap?.cancel();
    _controller.dispose();
    _editFocus.dispose();
    super.dispose();
  }

  void startEditing() {
    if (_editing) return;
    _controller.text = widget.task.title;
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
    setState(() => _editing = true);
    // Asked for, not autofocus: selecting the row has just focused the list,
    // and autofocus leaves a scope that has a focused child alone, which
    // left the field without a cursor or keyboard.
    _editFocus.requestFocus();
    widget.onEditingChanged?.call(true);
  }

  /// A tap with touch: a second one soon after flags the task; a single one
  /// opens the title for editing, with the keyboard.
  void _touchTap() {
    final first = _tap;
    if (first != null) {
      first.cancel();
      _tap = null;
      unawaited(AppHaptics.toggle());
      widget.onToggleFlag();
      return;
    }
    _tap = Timer(TaskRow.doubleTapWindow, () {
      _tap = null;
      if (!mounted) return;
      widget.onSelect();
      startEditing();
    });
  }

  void _commit() {
    if (!_editing) return;
    setState(() => _editing = false);
    widget.onEditingChanged?.call(false);
    if (_controller.text != widget.task.title) {
      widget.onRename(_controller.text);
    }
  }

  /// Scrolls just enough to show the row, e.g. after keyboard navigation.
  void _reveal() {
    if (!mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    final scrollable = Scrollable.maybeOf(context);
    final viewport = scrollable?.context.findRenderObject() as RenderBox?;
    if (box == null || viewport == null || !box.attached) return;
    final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
    final bottom = top + box.size.height;
    final policy = top < 0
        ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
        : bottom > viewport.size.height
        ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
        : null;
    if (policy == null) return;
    final motion = context.tokens.motion;
    unawaited(
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: policy,
        duration: motion.quick,
        curve: motion.standardCurve,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final metrics = tokens.metrics;
    final typography = tokens.typography;
    final motion = tokens.motion;
    final l10n = AppLocalizations.of(context);
    final task = widget.task;

    final lineHeight = typography.body.fontSize! * typography.body.height!;
    final touch = tokens.isTouchPlatform;
    // With touch the first line is a full finger target and the row needs
    // no padding of its own: title and circle are centred in that line,
    // and the circle takes taps across it. Enlarging only the circle would
    // leave the title at the top of a taller row.
    final firstLine = touch
        ? math.max(metrics.minTouchTarget, lineHeight)
        : lineHeight;
    final rowPadding = touch ? 0.0 : spacing.sm;
    final textInset = (firstLine - lineHeight) / 2;
    final checkOffset = math.max(0.0, (firstLine - metrics.checkSize) / 2);
    final checkBelow = math.max(
      0.0,
      firstLine - metrics.checkSize - checkOffset,
    );
    final radius = BorderRadius.circular(tokens.radii.md);
    final gutter = TaskRow.gutterOf(tokens);
    final indent = TaskRow.indentOf(tokens, widget.depth);

    final shownTitle = AppStrikethroughText(
      task.title,
      links: true,
      struck: task.isCompleted,
      maxLines: TaskRow.maxLines,
      style: typography.body.copyWith(color: colors.textPrimary),
      struckColor: colors.textSecondary,
    );
    // Editing shows the whole title, however long.
    final title = _editing
        ? AppInlineTextField(
            controller: _controller,
            focusNode: _editFocus,
            wrap: true,
            onSubmitted: (_) => _commit(),
          )
        // With touch the whole row takes the tap, see [_touchTap].
        : touch
        ? shownTitle
        : AppPressable(
            onPressed: () {
              widget.onSelect();
              startEditing();
            },
            enlargeHitTarget: false,
            focusRingRadius: BorderRadius.circular(tokens.radii.xs),
            builder: (context, _) => shownTitle,
          );

    final revealButtons = _hovered || widget.selected || _buttonFocused;
    final expanded = widget.expanded;
    final onExpandedChanged = widget.onExpandedChanged;
    final disclosure = expanded != null && onExpandedChanged != null;

    final check = AppCheckCircle(
      checked: task.isCompleted,
      accent: widget.accent,
      onChanged: widget.onCompletedChanged,
      semanticLabel: task.isCompleted
          ? l10n.markOpen(task.title)
          : l10n.markCompleted(task.title),
      // The gutter (unless the chevron needs it) and the gap to the title.
      hitPadding: touch
          ? EdgeInsetsDirectional.only(
              start: disclosure ? 0 : gutter,
              end: spacing.md,
              top: checkOffset,
              bottom: checkBelow,
            )
          : null,
    );

    final content = Padding(
      padding: EdgeInsetsDirectional.only(
        start: indent,
        top: rowPadding,
        bottom: rowPadding,
        end: spacing.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (disclosure)
            Padding(
              padding: EdgeInsets.only(top: touch ? 0 : checkOffset),
              child: AppDisclosure(
                expanded: expanded,
                onPressed: () => onExpandedChanged(!expanded),
                semanticLabel: expanded
                    ? l10n.collapseSubtasks(task.title)
                    : l10n.expandSubtasks(task.title),
                hitPadding: touch
                    ? EdgeInsets.only(top: checkOffset, bottom: checkBelow)
                    : null,
              ),
            )
          else if (!touch)
            SizedBox(width: gutter),
          if (touch)
            check
          else ...[
            Padding(
              padding: EdgeInsets.only(top: checkOffset),
              child: check,
            ),
            SizedBox(width: spacing.md),
          ],
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: textInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  title,
                  if (task.notes.isNotEmpty) ...[
                    SizedBox(height: spacing.xxs),
                    _notes(
                      typography.callout.copyWith(color: colors.textSecondary),
                    ),
                  ],
                  ..._metadata(context),
                ],
              ),
            ),
          ),
          SizedBox(width: spacing.sm),
          // Touch has no hover to fade buttons in: a swipe toward the start
          // opens the details there, and the flag stays in view, also as a
          // hint that a double tap sets it.
          if (!touch)
            _TrailingButton(
              lineHeight: firstLine,
              visible: revealButtons,
              onFocusChange: _onButtonFocus,
              child: AppIconButton(
                icon: AppIcons.info,
                semanticLabel: l10n.openDetails,
                onPressed: widget.onOpenDetails,
              ),
            ),
          _TrailingButton(
            lineHeight: firstLine,
            visible: touch || task.flagged || revealButtons,
            onFocusChange: _onButtonFocus,
            child: AppIconButton(
              icon: task.flagged ? AppIcons.flagFilled : AppIcons.flagOutline,
              semanticLabel: task.flagged ? l10n.unflagTask : l10n.flagTask,
              active: task.flagged,
              activeAccent: colors.hue(AppHue.orange),
              pops: true,
              onPressed: widget.onToggleFlag,
            ),
          ),
        ],
      ),
    );

    final highlighted = AppFocusRing(
      visible: widget.selected && widget.focused && !_editing,
      borderRadius: radius,
      child: AnimatedContainer(
        duration: motion.quick,
        curve: motion.standardCurve,
        decoration: BoxDecoration(
          color: widget.dropParent
              ? widget.accent.tint
              : widget.selected
              ? colors.fillSelected
              : null,
          borderRadius: radius,
        ),
        child: content,
      ),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: touch ? _touchTap : widget.onSelect,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            highlighted,
            AppDivider(
              indent: gutter + TaskRow.indentOf(tokens, widget.depth + 1),
            ),
          ],
        ),
      ),
    );
  }

  void _onButtonFocus(bool focused) => setState(() => _buttonFocused = focused);

  Widget _notes(TextStyle style) {
    final notes = widget.task.notes;
    return AppTextEndFade(
      text: notes,
      style: style,
      maxLines: TaskRow.maxLines,
      child: AppLinkText(notes, maxLines: TaskRow.maxLines, style: style),
    );
  }

  List<Widget> _metadata(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final caption = tokens.typography.caption;
    final l10n = AppLocalizations.of(context);
    final task = widget.task;
    final due = task.dueDate;
    final dueAt = task.dueAt;
    final now = widget.now;
    final overdue =
        due != null &&
        !task.isCompleted &&
        (due.isBefore(widget.today) ||
            (dueAt != null && now != null && dueAt.isBefore(now)));

    final parts = <Widget>[
      if (due != null)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Overdue is marked by an icon as well as colour.
            if (overdue) ...[
              Icon(
                AppIcons.overdue,
                size: caption.fontSize,
                color: colors.textDanger,
              ),
              SizedBox(width: tokens.spacing.xxs),
            ],
            Text(
              shortDueLabel(context, due, widget.today, time: task.dueTime),
              style: caption.copyWith(
                color: overdue ? colors.textDanger : colors.textSecondary,
              ),
            ),
          ],
        ),
      if (task.recurrence case final repeat? when due != null)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              AppIcons.repeat,
              size: caption.fontSize,
              color: colors.textSecondary,
            ),
            SizedBox(width: tokens.spacing.xxs),
            Text(
              repeatLabel(l10n, repeat, due),
              style: caption.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      if (task.location case final location?) _PlaceLabel(location: location),
      if (task.attachments.isNotEmpty)
        Semantics(
          label: l10n.attachmentCount(task.attachments.length),
          excludeSemantics: true,
          child: _IconLabel(
            icon: AppIcons.attachment,
            // One file is said by the clip alone.
            label: task.attachments.length > 1
                ? '${task.attachments.length}'
                : null,
          ),
        ),
      if (widget.listLabel case final label?)
        Text(
          label,
          style: caption.copyWith(
            color: widget.listAccent?.text ?? colors.textSecondary,
          ),
        ),
      if (widget.subtaskCount > 0)
        Text(
          l10n.subtaskCount(widget.subtaskCount),
          style: caption.copyWith(color: colors.textSecondary),
        ),
    ];
    if (parts.isEmpty) return const [];

    final separator = Text(
      ' · ',
      style: caption.copyWith(color: colors.textSecondary),
    );
    return [
      SizedBox(height: tokens.spacing.xxs),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (var i = 0; i < parts.length; i++) ...[
            if (i > 0) separator,
            parts[i],
          ],
        ],
      ),
    ];
  }
}

/// What a row says of its place: when it reminds, and where, under the name
/// the place was saved as on this device.
class _PlaceLabel extends StatelessWidget {
  const _PlaceLabel({required this.location});

  final TaskLocation location;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saved = TaskServices.maybeOf(context)?.savedPlaces;
    String label() {
      final name = saved?.nameOf(location) ?? location.title;
      return location.trigger == LocationTrigger.leaving
          ? l10n.locationLeavingFrom(name)
          : l10n.locationArrivingAt(name);
    }

    if (saved == null) {
      return _IconLabel(icon: AppIcons.location, label: label());
    }
    // A place renamed in the settings shows its new name at once.
    return ListenableBuilder(
      listenable: saved,
      builder: (context, _) =>
          _IconLabel(icon: AppIcons.location, label: label()),
    );
  }
}

/// A small icon with an optional label, in the row's caption style.
class _IconLabel extends StatelessWidget {
  const _IconLabel({required this.icon, this.label});

  final IconData icon;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final caption = tokens.typography.caption;
    final color = tokens.colors.textSecondary;
    final label = this.label;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: caption.fontSize, color: color),
        if (label != null) ...[
          SizedBox(width: tokens.spacing.xxs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: caption.copyWith(color: color),
            ),
          ),
        ],
      ],
    );
  }
}

/// Icon button at the end of a row that fades in on hover or selection.
///
/// The button may be taller than one text line; it overflows vertically so
/// it stays centred on the title.
class _TrailingButton extends StatelessWidget {
  const _TrailingButton({
    required this.lineHeight,
    required this.visible,
    required this.onFocusChange,
    required this.child,
  });

  final double lineHeight;
  final bool visible;
  final ValueChanged<bool> onFocusChange;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      width: tokens.metrics.controlHeight,
      height: lineHeight,
      child: OverflowBox(
        maxHeight: math.max(tokens.metrics.controlHeight, lineHeight),
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: onFocusChange,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: tokens.motion.quick,
            curve: tokens.motion.standardCurve,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Compact copy of a task row that follows the pointer during a drag.
class TaskDragPreview extends StatelessWidget {
  const TaskDragPreview({super.key, required this.task, required this.accent});

  final Task task;
  final AppAccent accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IgnorePointer(
          child: AppCheckCircle(
            checked: task.isCompleted,
            accent: accent,
            onChanged: (_) {},
            semanticLabel: task.title,
          ),
        ),
        SizedBox(width: tokens.spacing.md),
        Flexible(
          child: Text(
            task.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.typography.body.copyWith(
              color: tokens.colors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
