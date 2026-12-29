import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kMinFlingVelocity;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../design/design.dart';
import '../../../l10n/app_localizations.dart';
import '../../../platform/window_chrome.dart';
import '../../attachments/file_drop.dart';
import '../../shell/destination.dart';
import '../data/task_store.dart';
import '../domain/models.dart';
import 'quick_add_sheet.dart';
import 'task_actions.dart';
import 'task_drag.dart';
import 'task_presentation.dart';
import 'task_row.dart';
import 'task_view_controller.dart';

/// Content area: toolbar plus the tasks of the current destination or search.
class TaskPane extends StatelessWidget {
  const TaskPane({
    super.key,
    required this.store,
    required this.view,
    required this.destination,
    required this.searchQuery,
    required this.newTaskFocusNode,
    required this.onOpenListInfo,
    this.onBack,
  });

  final TaskStore store;
  final TaskViewController view;
  final Destination destination;
  final String searchQuery;
  final FocusNode newTaskFocusNode;
  final ValueChanged<String> onOpenListInfo;

  /// Shown as a back button in the single-pane (narrow) layout.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = AppLocalizations.of(context);
    final motion = tokens.motion;
    final onBack = this.onBack;
    final searching = searchQuery.trim().isNotEmpty;
    final destination = this.destination;
    final quickAdd = _quickAddTarget(tokens, searching);
    final quickAddList = quickAdd == null
        ? null
        : store.listById(quickAdd.listId);
    final quickAddAccent =
        destination is ListDestination && quickAddList != null
        ? tokens.colors.hue(hueOf(quickAddList.color))
        : null;

    final toolbarRow = Row(
      children: [
        if (onBack != null)
          AppIconButton(
            icon: AppIcons.back,
            semanticLabel: l10n.back,
            onPressed: onBack,
          ),
        const Spacer(),
        if (destination is ListDestination && !searching)
          AppIconButton(
            icon: AppIcons.more,
            semanticLabel: l10n.listInfo,
            onPressed: () => onOpenListInfo(destination.listId),
          ),
      ],
    );

    final list = AnimatedSwitcher(
      duration: motion.standard,
      reverseDuration: motion.exit,
      switchInCurve: motion.enterCurve,
      switchOutCurve: motion.exitCurve,
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: _TaskListBody(
        // Typing in the search field must not restart the transition
        // on every keystroke, so all queries share one key.
        key: ValueKey(searching ? 'search' : destination),
        store: store,
        view: view,
        destination: destination,
        searchQuery: searchQuery.trim(),
        newTaskFocusNode: newTaskFocusNode,
        clearsButton: quickAdd != null,
      ),
    );

    // Phones: the canvas runs under the status bar, navigation bar and
    // keyboard; the content stays clear of them. Only the Builders below
    // read where they are: the keyboard moves them on every frame of its
    // slide, which must not build the list anew each time.
    return ColoredBox(
      color: tokens.colors.canvas,
      child: Column(
        children: [
          Builder(
            builder: (context) =>
                SizedBox(height: MediaQuery.paddingOf(context).top),
          ),
          SizedBox(
            height: tokens.metrics.toolbarHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const Positioned.fill(child: WindowDragArea()),
                // A Builder, so only the toolbar row rebuilds while the
                // caption clearance animates.
                Builder(
                  builder: (context) => Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: tokens.spacing.md,
                      end: tokens.spacing.md + captionInset(context).width,
                    ),
                    child: toolbarRow,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Builder(
              builder: (context) {
                final keyboard = MediaQuery.viewInsetsOf(context).bottom;
                return Padding(
                  padding: EdgeInsets.only(
                    bottom: math.max(
                      keyboard,
                      MediaQuery.paddingOf(context).bottom,
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      list,
                      // A big button adds tasks, in a phone's thumb reach and out
                      // of the way while the keyboard is up.
                      if (quickAdd != null && keyboard == 0)
                        PositionedDirectional(
                          end: tokens.spacing.lg,
                          bottom: tokens.spacing.lg,
                          child: AppFloatingButton(
                            icon: AppIcons.addPlain,
                            semanticLabel: l10n.newTask,
                            accent: quickAddAccent,
                            onPressed: () => showQuickAdd(
                              context,
                              store: store,
                              target: quickAdd,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Where the "+" button adds a task in this view, or null where it has
  /// no place: in search results, or without lists.
  QuickAddTarget? _quickAddTarget(AppThemeData tokens, bool searching) {
    if (searching) return null;
    final lists = store.lists;
    return switch (destination) {
      ListDestination(:final listId) when store.listById(listId) != null => (
        listId: listId,
        dueDate: null,
        flagged: false,
      ),
      SmartDestination(:final kind) when lists.isNotEmpty => (
        listId: lists.first.id,
        // Due today in the views that only show tasks with a date.
        dueDate: kind == SmartList.today || kind == SmartList.scheduled
            ? store.today
            : null,
        flagged: kind == SmartList.flagged,
      ),
      _ => null,
    };
  }
}

sealed class _Entry {
  const _Entry();
  Key get key;
}

class _SectionEntry extends _Entry {
  const _SectionEntry(this.title, this.color);
  final String title;
  final Color color;

  @override
  Key get key => ValueKey('section:$title');
}

class _TaskEntry extends _Entry {
  const _TaskEntry(
    this.task, {
    this.depth = 0,
    this.showListLabel = false,
    this.showSubtaskCount = false,
    this.expanded,
    this.firstChildId,
    this.done = false,
  });
  final Task task;
  final int depth;
  final bool showListLabel;
  final bool showSubtaskCount;

  /// Null when the task has no visible subtasks.
  final bool? expanded;

  /// First subtask shown directly below this row, if expanded.
  final String? firstChildId;

  /// Shown in the completed section, where rows are neither dragged nor
  /// dropped on.
  final bool done;

  @override
  Key get key => keyOf(task.id, done: done);

  // The section is part of the key, so a task moving between sections
  // leaves one place and appears in the other instead of jumping.
  static Key keyOf(String taskId, {bool done = false}) =>
      ValueKey('${done ? 'done' : 'task'}:$taskId');
}

class _AddEntry extends _Entry {
  const _AddEntry(this.listId, this.dueDate);
  final String listId;
  final DateTime? dueDate;

  @override
  Key get key => const ValueKey('add');
}

/// Room below the open tasks to drop one at the end of the list.
class _EndEntry extends _Entry {
  const _EndEntry(this.listId);
  final String listId;

  @override
  Key get key => const ValueKey('end');
}

class _EmptyEntry extends _Entry {
  const _EmptyEntry({required this.searching});
  final bool searching;

  @override
  Key get key => const ValueKey('empty');
}

class _DoneHeaderEntry extends _Entry {
  const _DoneHeaderEntry(this.count, {required this.expanded});
  final int count;
  final bool expanded;

  @override
  Key get key => const ValueKey('done-header');
}

/// A row that has just left the view and shrinks away where it was.
class _GhostEntry extends _Entry {
  const _GhostEntry(
    this.entry, {
    this.dimmed = false,
    this.hidden = false,
    this.glides = false,
  });
  final _TaskEntry entry;

  /// Starts at the dimmed look of a drag source: the row was dragged away.
  final bool dimmed;

  /// Shows nothing but its shrinking space: a card has lifted the row off
  /// and carries it to its new place.
  final bool hidden;

  /// The row glides to a new place, where it grows in as this shrinks, see
  /// [_ViewModel.gliding].
  final bool glides;

  @override
  Key get key => ValueKey(('ghost', entry.key));
}

/// Everything the body renders for one destination.
class _ViewModel {
  _ViewModel({
    required this.title,
    required this.titleColor,
    required this.count,
    required this.entries,
    this.editableListId,
  });

  final String title;
  final Color titleColor;
  final int count;

  /// Rows in display order; departing rows are merged in after building.
  List<_Entry> entries;

  /// Set when the header is a list name the user may rename; also enables
  /// reordering and nesting, which need the task tree.
  final String? editableListId;

  /// Entries that were not shown in the previous build; they animate in.
  Set<Key> fresh = const {};

  /// Fresh entries that glided here from another place, whose old rows
  /// shrink as these grow, with the same timing, so the rows in between
  /// move by exactly one row and the rest of the list stays put.
  Set<Key> gliding = const {};

  late final List<String> taskIds = [
    for (final entry in entries)
      if (entry is _TaskEntry) entry.task.id,
  ];

  late final Map<Key, int> indexByKey = {
    for (final (index, entry) in entries.indexed) entry.key: index,
  };
}

/// Where a dragged task would be dropped: next to, or as the first subtask
/// of, the row [targetId], or at the end of the list for [_endSlot].
typedef _DropSlot = ({String targetId, TaskDropZone zone});

const String _endSlot = '';

/// Placement of a task whose completion was just toggled: the section it is
/// still shown in, and its completion time before the toggle, so it keeps
/// its place among the completed tasks.
typedef _Pin = ({bool done, DateTime? completedAt, int batch});

class _TaskListBody extends StatefulWidget {
  const _TaskListBody({
    super.key,
    required this.store,
    required this.view,
    required this.destination,
    required this.searchQuery,
    required this.newTaskFocusNode,
    required this.clearsButton,
  });

  final TaskStore store;
  final TaskViewController view;
  final Destination destination;
  final String searchQuery;
  final FocusNode newTaskFocusNode;

  /// Whether the floating "+" button is over the list, whose last rows then
  /// scroll clear of it.
  final bool clearsButton;

  @override
  State<_TaskListBody> createState() => _TaskListBodyState();
}

class _TaskListBodyState extends State<_TaskListBody>
    with SingleTickerProviderStateMixin {
  final TextEditingController _newTask = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final FocusNode _titleFocus = FocusNode();
  final FocusNode _listFocus = FocusNode(debugLabel: 'task list');
  final ScrollController _scroll = ScrollController();
  final Map<String, GlobalKey<TaskRowState>> _rowKeys = {};
  bool _editingTitle = false;
  bool _listFocused = false;
  String? _editingTaskId;

  /// Just-toggled tasks stay in their old section for
  /// [AppMotion.completionLinger], so the strike-through plays where the
  /// user clicked and a mis-click can be undone in place.
  final Map<String, _Pin> _pins = {};
  final List<Timer> _pinTimers = [];
  int _pinBatch = 0;

  /// Repeating tasks ticked off a moment ago. They show ticked for
  /// [AppMotion.completionLinger] before moving on to their next date, so
  /// the tick plays where the user clicked, as for any other task, and a
  /// second click takes it back.
  final Map<String, ({Task shown, Timer timer})> _ticking = {};

  String? _draggingTaskId;

  /// Height of the dragged row; the drop gap opens to this height.
  double _dragHeight = 0;
  _DropSlot? _slot;

  /// Entry whose drop target reported [_slot]; only it may clear the slot
  /// when the pointer leaves, since the next target reports first.
  Key? _slotOwner;

  List<_Entry>? _lastEntries;
  String? _lastQuery;

  /// Rows that left the view and are still shrinking, with the key of the
  /// entry they were below (null at the top). Moved rows shrink away at their
  /// old place although they are still shown, at the new one.
  final Map<
    Key,
    ({_TaskEntry entry, Key? anchor, bool moved, _GhostEntry ghost})
  >
  _departing = {};

  /// The drag feedback's card, to find where it was let go.
  final GlobalKey _feedbackKey = GlobalKey(debugLabel: 'drag feedback');

  /// Last seen place of the feedback; it is gone when a cancelled drag ends.
  Rect? _feedbackRect;

  /// The task the last drop moved, or whose new flag moved it ([glides]),
  /// and its subtasks, until the next build has shrunk their old rows away.
  ({String root, Set<String> ids, bool glides})? _moved;

  /// Tasks whose flag changed a moment ago, and the flag they are still
  /// placed by: they stay where they were for [AppMotion.flagLinger], so
  /// the flag is seen turning on where the user looked, then glide to
  /// their new place among the flagged or the other tasks.
  final Map<String, ({bool flagged, Timer timer})> _flagPins = {};

  /// Where a gliding task's row lifts off as a card: its place before the
  /// move, global.
  Rect? _glideFrom;

  /// True for the build of a drop: the row takes the place of the gap it
  /// lands in, so the gap must vanish at once.
  bool _dropping = false;

  /// The card flying from the drop into the dropped row, and that row, which
  /// fades in as the card arrives.
  late final AnimationController _flight;
  Animation<double> _reveal = kAlwaysCompleteAnimation;
  OverlayEntry? _flightEntry;
  String? _landingId;

  @override
  void initState() {
    super.initState();
    _flight = AnimationController(vsync: this);
    _titleFocus.addListener(() {
      if (!_titleFocus.hasFocus) _commitTitle();
    });
    _listFocus.addListener(() {
      if (_listFocus.hasPrimaryFocus != _listFocused) {
        setState(() => _listFocused = _listFocus.hasPrimaryFocus);
      }
    });
  }

  @override
  void dispose() {
    for (final timer in _pinTimers) {
      timer.cancel();
    }
    for (final pin in _flagPins.values) {
      pin.timer.cancel();
    }
    // Leaving the view does not take back a tick. The store tells its
    // listeners, which must not rebuild while the tree is being torn down
    // (unmounting locks it), so once that is over.
    final store = _store;
    for (final id in _ticking.keys.toList()) {
      _ticking.remove(id)!.timer.cancel();
      scheduleMicrotask(() => store.completeOccurrence(id));
    }
    final flight = _flightEntry;
    _flightEntry = null;
    flight
      ?..remove()
      ..dispose();
    _flight.dispose();
    _newTask.dispose();
    _titleController.dispose();
    _titleFocus.dispose();
    _listFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  TaskStore get _store => widget.store;
  TaskViewController get _view => widget.view;
  TaskActions get _actions => TaskActions(context, _store, _view);

  bool get _structureEditable =>
      widget.searchQuery.isEmpty && widget.destination is ListDestination;

  /// Whether [task] is shown in the completed section right now.
  bool _placedDone(Task task) => _pins[task.id]?.done ?? task.isCompleted;

  DateTime? _doneSince(Task task) =>
      _pins[task.id]?.completedAt ?? task.completedAt;

  /// The flag [task] is placed by right now, see [_flagPins].
  bool _placedFlagged(Task task) => _flagPins[task.id]?.flagged ?? task.flagged;

  /// Pins every open task shown in the last build whose flag has changed
  /// since to its place there ([_flagPins]), wherever the change came from:
  /// a double tap, the menu, the keyboard, the details or a sync. A change
  /// taken back within the linger leaves the task where it is.
  void _noticeFlagChanges() {
    final previous = _lastEntries;
    if (previous == null) return;
    final moved = _moved;
    for (final entry in previous) {
      if (entry is! _TaskEntry || entry.done) continue;
      final id = entry.task.id;
      final task = _store.taskById(id);
      if (task == null) continue;
      final pin = _flagPins[id];
      if (pin != null) {
        if (task.flagged == pin.flagged) {
          pin.timer.cancel();
          _flagPins.remove(id);
        }
        continue;
      }
      // A drop flags the task like its new neighbours: it is in place.
      if (task.flagged == entry.task.flagged ||
          (moved?.ids.contains(id) ?? false)) {
        continue;
      }
      _flagPins[id] = (
        flagged: entry.task.flagged,
        timer: Timer(context.tokens.motion.flagLinger, () => _glide(id)),
      );
    }
  }

  /// Ends [taskId]'s linger: the next build places it by its flag, and if
  /// that moves it, it glides there (see [_trackDepartures]).
  void _glide(String taskId) {
    if (_flagPins.remove(taskId) == null || !mounted) return;
    setState(() {
      _glideFrom = _rectOf(_rowKeys[taskId]?.currentContext);
      _moved = (
        root: taskId,
        ids: {
          for (final entry in _lastEntries ?? const <_Entry>[])
            if (entry is _TaskEntry &&
                !entry.done &&
                _store.isSelfOrDescendant(entry.task.id, taskId))
              entry.task.id,
        },
        glides: true,
      );
    });
  }

  void _setCompleted(Task task, bool completed) {
    if (_ticking.containsKey(task.id)) {
      if (!completed) setState(() => _ticking.remove(task.id)!.timer.cancel());
      return;
    }
    if (completed && _store.movesOn(task.id)) {
      setState(() {
        _ticking[task.id] = (
          shown: task.copyWith(completedAt: _store.now()),
          timer: Timer(
            context.tokens.motion.completionLinger,
            () => _moveOn(task.id),
          ),
        );
      });
      return;
    }
    final before = <String, DateTime?>{
      for (final t in _store.subtreeOf(task.id)) t.id: t.completedAt,
    };
    for (var parentId = task.parentId; parentId != null;) {
      final parent = _store.taskById(parentId);
      if (parent == null || before.containsKey(parent.id)) break;
      before[parent.id] = parent.completedAt;
      parentId = parent.parentId;
    }

    final changed = _store.setCompleted(task.id, completed);
    if (changed.isEmpty) return;
    if (completed) {
      final l10n = AppLocalizations.of(context);
      AppToastHost.show(
        context,
        message: l10n.taskCompleted(task.title),
        actionLabel: l10n.undo,
        onAction: () => _store.reopenTasks(changed),
      );
    }
    final batch = ++_pinBatch;
    for (final id in changed) {
      // Toggling back within the linger keeps the original placement, so the
      // row does not move at all.
      final pin = _pins[id];
      _pins[id] = (
        done: pin?.done ?? before[id] != null,
        completedAt: pin == null ? before[id] : pin.completedAt,
        batch: batch,
      );
    }
    _pinTimers
      ..removeWhere((timer) => !timer.isActive)
      ..add(
        Timer(context.tokens.motion.completionLinger, () {
          if (!mounted) return;
          setState(() => _pins.removeWhere((_, pin) => pin.batch == batch));
        }),
      );
  }

  void _moveOn(String taskId) {
    final ticking = _ticking.remove(taskId);
    if (ticking == null) return;
    ticking.timer.cancel();
    if (!mounted) {
      _store.completeOccurrence(taskId);
      return;
    }
    setState(() {});
    _actions.completeOccurrence(taskId);
  }

  void _select(String taskId) {
    _view.select(taskId);
    _listFocus.requestFocus();
  }

  void _commitTitle() {
    if (!_editingTitle) return;
    final destination = widget.destination;
    if (destination is ListDestination) {
      _store.renameList(destination.listId, _titleController.text);
    }
    setState(() => _editingTitle = false);
  }

  void _addTask(_AddEntry entry, String title) {
    if (title.trim().isEmpty) return;
    // At the top, right under the field, where it is seen arriving.
    _store.addTask(
      listId: entry.listId,
      title: title,
      dueDate: entry.dueDate,
      atTop: true,
    );
    _newTask.clear();
    // Keep the field focused for rapid entry of several tasks in a row.
    widget.newTaskFocusNode.requestFocus();
  }

  /// Deletes [taskId] and selects its neighbour, so repeated Delete presses
  /// walk down the list.
  void _deleteSelected(String taskId, List<String> order) {
    final index = order.indexOf(taskId);
    String? next;
    for (final candidate in [
      ...order.skip(index + 1),
      ...order.take(index).toList().reversed,
    ]) {
      if (!_store.isSelfOrDescendant(candidate, taskId)) {
        next = candidate;
        break;
      }
    }
    _actions.delete(taskId);
    if (next != null) _view.select(next);
  }

  KeyEventResult _onKey(_ViewModel model, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    // Keys typed into a row's text field bubble up here; leave them alone.
    if (!_listFocus.hasPrimaryFocus) return KeyEventResult.ignored;

    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final command = keyboard.isControlPressed || keyboard.isMetaPressed;
    final shift = keyboard.isShiftPressed;
    final order = model.taskIds;
    final selectedId = _view.selectedId;
    final task = selectedId == null ? null : _store.taskById(selectedId);
    // Completed tasks are ordered by completion time, not by hand.
    final structure = _structureEditable && task != null && !_placedDone(task);

    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final delta = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      if (command) {
        if (task == null || !structure) return KeyEventResult.ignored;
        _store.moveTaskBy(task.id, delta, includeCompleted: false);
        return KeyEventResult.handled;
      }
      if (order.isEmpty) return KeyEventResult.handled;
      final index = task == null ? -1 : order.indexOf(task.id);
      final next = index < 0
          ? (delta > 0 ? 0 : order.length - 1)
          : (index + delta).clamp(0, order.length - 1);
      _view.select(order[next]);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.escape) {
      if (_view.detailsId != null) {
        _view.closeDetails();
        return KeyEventResult.handled;
      }
      if (selectedId != null) {
        _view.select(null);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (task == null) return KeyEventResult.ignored;
    final hasVisibleChildren = model.entries.any(
      (e) => e is _TaskEntry && e.task.id == task.id && e.expanded != null,
    );

    switch (key) {
      case LogicalKeyboardKey.space when !command:
        _setCompleted(task, !task.isCompleted);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        _rowKeys[task.id]?.currentState?.startEditing();
      case LogicalKeyboardKey.keyI when command:
        _view.toggleDetails(task.id);
      case LogicalKeyboardKey.keyF when command && shift:
        _store.toggleFlag(task.id);
      case LogicalKeyboardKey.keyT when command:
        _actions.setDueToday(task.id);
      case LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace:
        _deleteSelected(task.id, order);
      case LogicalKeyboardKey.tab when structure:
        if (shift) {
          _store.outdentTask(task.id);
        } else {
          _store.indentTask(task.id, includeCompleted: false);
        }
      case LogicalKeyboardKey.arrowRight when hasVisibleChildren:
        _view.setCollapsed(task.id, false);
      case LogicalKeyboardKey.arrowLeft:
        // Outline convention: collapse an open parent, otherwise jump to the
        // parent row.
        if (hasVisibleChildren && !_view.isCollapsed(task.id)) {
          _view.setCollapsed(task.id, true);
        } else if (task.parentId case final parentId?
            when order.contains(parentId)) {
          _view.select(parentId);
        } else {
          return KeyEventResult.ignored;
        }
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // Drag and drop ------------------------------------------------------------

  void _setSlot(_DropSlot? slot, Key owner) {
    if (slot == _slot && owner == _slotOwner) return;
    // Felt as the gap opens, so the task seems to click into each place it
    // passes.
    if (slot != null && slot != _slot) unawaited(AppHaptics.snap());
    setState(() {
      _slot = slot;
      _slotOwner = owner;
    });
  }

  void _clearSlot(Key owner) {
    if (_slotOwner != owner) return;
    setState(() {
      _slot = null;
      _slotOwner = null;
    });
  }

  /// [slot] unless dropping there is impossible or would change nothing;
  /// no gap opens next to the row's own place.
  _DropSlot? _validSlot(_DropSlot slot, String sourceId) {
    final source = _store.taskById(sourceId);
    if (source == null) return null;
    final openSiblings = _store.childrenOf(
      source.listId,
      parentId: source.parentId,
      includeCompleted: false,
    );
    final index = openSiblings.indexWhere((t) => t.id == sourceId);
    bool siblingAt(int i, String id) =>
        i >= 0 && i < openSiblings.length && openSiblings[i].id == id;

    if (slot.targetId == _endSlot) {
      final alreadyLast =
          source.parentId == null && index == openSiblings.length - 1;
      return alreadyLast ? null : slot;
    }
    final target = _store.taskById(slot.targetId);
    if (target == null || _store.isSelfOrDescendant(target.id, sourceId)) {
      return null;
    }
    final unchanged = switch (slot.zone) {
      TaskDropZone.before =>
        target.parentId == source.parentId && siblingAt(index + 1, target.id),
      TaskDropZone.after =>
        target.parentId == source.parentId && siblingAt(index - 1, target.id),
      TaskDropZone.inside => target.id == source.parentId && index == 0,
    };
    return unchanged ? null : slot;
  }

  /// The slot for "below [entry]": in front of its first subtask when those
  /// are shown, since that is where the gap would appear.
  _DropSlot _below(_TaskEntry entry) => entry.firstChildId != null
      ? (targetId: entry.firstChildId!, zone: TaskDropZone.before)
      : (targetId: entry.task.id, zone: TaskDropZone.after);

  /// Maps the pointer to a slot from the row's own content box. Above or
  /// below it the pointer is inside an open gap of this row, which keeps its
  /// slot; otherwise the gap would close under the pointer and reopen.
  _DropSlot? _slotAt(_TaskEntry entry, Offset pointer) {
    final box =
        _rowKeys[entry.task.id]?.currentContext?.findRenderObject()
            as RenderBox?;
    if (box == null || !box.hasSize || box.size.height == 0) return _slot;
    final y = box.globalToLocal(pointer).dy;
    final taskId = entry.task.id;
    if (y < 0) return (targetId: taskId, zone: TaskDropZone.before);
    if (y > box.size.height) {
      final slot = _slot;
      final ownGap =
          slot != null &&
          slot.targetId == taskId &&
          slot.zone != TaskDropZone.before;
      return ownGap ? slot : _below(entry);
    }
    return switch (dropZoneAt(y / box.size.height, allowInside: true)) {
      TaskDropZone.before => (targetId: taskId, zone: TaskDropZone.before),
      TaskDropZone.inside => (targetId: taskId, zone: TaskDropZone.inside),
      TaskDropZone.after => _below(entry),
    };
  }

  void _drop(String draggedId) {
    final slot = _slot;
    final dragged = _store.taskById(draggedId);
    // Where it is dropped is its place, whatever its flag was a moment ago.
    _flagPins.remove(draggedId)?.timer.cancel();
    setState(() {
      _slot = null;
      _slotOwner = null;
      _dropping = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _dropping = false);
    // While the feedback is still there to start from.
    if (dragged != null) _land(dragged, _accentOf(dragged));
    if (slot == null) return;
    unawaited(AppHaptics.snap());
    _moved = (
      root: draggedId,
      ids: {
        for (final entry in _lastEntries ?? const <_Entry>[])
          if (entry is _TaskEntry &&
              _store.isSelfOrDescendant(entry.task.id, draggedId))
            entry.task.id,
      },
      glides: false,
    );
    final destination = widget.destination;
    if (slot.targetId == _endSlot) {
      if (destination is ListDestination) {
        _store.moveTask(draggedId, listId: destination.listId);
        // Flagged tasks come first, so the end of the list is among the
        // unflagged ones, unless there are none.
        final last = flaggedFirst([
          for (final t in _store.childrenOf(
            destination.listId,
            parentId: null,
            includeCompleted: false,
          ))
            if (t.id != draggedId) t,
        ]).lastOrNull;
        _flagLike(dragged, last);
      }
      _view.select(draggedId);
      return;
    }
    final target = _store.taskById(slot.targetId);
    if (target == null) return;
    // Next to a task is among the flagged or the unflagged ones, which are
    // shown apart; the dropped task joins the group the gap was in.
    if (slot.zone != TaskDropZone.inside) _flagLike(dragged, target);
    switch (slot.zone) {
      case TaskDropZone.before:
        _store.moveTask(
          draggedId,
          listId: target.listId,
          parentId: target.parentId,
          beforeId: target.id,
        );
      case TaskDropZone.after:
        _store.moveTask(
          draggedId,
          listId: target.listId,
          parentId: target.parentId,
          afterId: target.id,
        );
      case TaskDropZone.inside:
        // As the first subtask: that is where the gap opened, right below
        // the new parent.
        final first = _store
            .childrenOf(
              target.listId,
              parentId: target.id,
              includeCompleted: false,
            )
            .where((t) => t.id != draggedId)
            .firstOrNull;
        _store.moveTask(
          draggedId,
          listId: target.listId,
          parentId: target.id,
          beforeId: first?.id,
        );
        _view.setCollapsed(target.id, false);
    }
    _view.select(draggedId);
  }

  /// Flags or unflags [task] to match [neighbour], if both are given.
  void _flagLike(Task? task, Task? neighbour) {
    if (task == null || neighbour == null) return;
    if (task.flagged != neighbour.flagged) {
      _store.updateTask(task.id, flagged: neighbour.flagged);
    }
  }

  Rect? _rectOf(BuildContext? context) {
    final box = context?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// How far the drag card's edge sits inside a row at [depth], so that the
  /// card's check circle and title line up with the row's own.
  double _cardInset(int depth) {
    final tokens = context.tokens;
    return TaskRow.gutterOf(tokens) +
        TaskRow.indentOf(tokens, depth) -
        tokens.spacing.md;
  }

  /// The rectangle a card covering [taskId]'s row takes, see [_cardInset].
  Rect? _cardRectOf(String taskId) {
    final rect = _rectOf(_rowKeys[taskId]?.currentContext);
    if (rect == null) return null;
    final entry = _lastEntries
        ?.whereType<_TaskEntry>()
        .where((entry) => entry.task.id == taskId)
        .firstOrNull;
    final inset = _cardInset(entry?.depth ?? 0);
    return Rect.fromLTRB(rect.left + inset, rect.top, rect.right, rect.bottom);
  }

  /// Flies the let-go drag feedback into [task]'s row, wherever that ends
  /// up: its new place after a drop, its old one after a cancelled drag.
  void _land(Task task, AppAccent accent) {
    final from = _rectOf(_feedbackKey.currentContext) ?? _feedbackRect;
    _feedbackRect = null;
    _fly(
      task,
      from,
      card: TaskDragPreview(task: task, accent: accent),
      to: () => _cardRectOf(task.id),
    );
  }

  /// Flies [card] from [from] (global) to [to], into [task]'s row, which
  /// fades in as the card arrives; [padding] as [AppDragFlight.padding].
  void _fly(
    Task task,
    Rect? from, {
    required Widget card,
    required ValueGetter<Rect?> to,
    EdgeInsetsGeometry? padding,
  }) {
    final previous = _flightEntry;
    _flightEntry = null;
    previous
      ?..remove()
      ..dispose();
    final motion = context.tokens.motion;
    if (from == null || motion.emphasized == Duration.zero) {
      if (_landingId != null) setState(() => _landingId = null);
      return;
    }

    final entry = OverlayEntry(
      builder: (_) => AppDragFlight(
        animation: _flight,
        from: from,
        to: to,
        padding: padding,
        child: card,
      ),
    );
    _flightEntry = entry;
    Overlay.of(context).insert(entry);
    _reveal = _flight.drive(CurveTween(curve: motion.handoffCurve));
    setState(() => _landingId = task.id);
    _flight.duration = motion.emphasized;
    _flight.forward(from: 0).whenCompleteOrCancel(() {
      // A newer landing has taken over the overlay.
      if (_flightEntry != entry) return;
      _flightEntry = null;
      entry
        ..remove()
        ..dispose();
      if (mounted) setState(() => _landingId = null);
    });
  }

  // Building -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_store, _view]),
      builder: (context, _) {
        _noticeFlagChanges();
        final model = _buildModel(context);
        _trackDepartures(
          model,
          animate: context.tokens.motion.standard > Duration.zero,
        );
        // Only rows on screen in this frame grow in. The list builds the
        // others as they scroll into view, from this same model; growing
        // from no height there would shift every row below and make the
        // list jump while scrolling.
        if (model.fresh.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            model
              ..fresh = const {}
              ..gliding = const {};
          });
        }
        final shown = model.taskIds.toSet();
        _rowKeys.removeWhere((id, _) => !shown.contains(id));

        final tokens = context.tokens;
        final spacing = tokens.spacing;
        final gutter = TaskRow.gutterOf(tokens);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                spacing.xl,
                0,
                spacing.xl,
                spacing.md,
              ),
              child: _header(context, model),
            ),
            Expanded(
              child: Focus(
                focusNode: _listFocus,
                onKeyEvent: (_, event) => _onKey(model, event),
                child: GestureDetector(
                  // Clicking empty space clears the selection, as in Finder.
                  behavior: HitTestBehavior.translucent,
                  onTap: () {
                    _view.select(null);
                    _listFocus.requestFocus();
                  },
                  child: AppDragAutoScroll(
                    controller: _scroll,
                    active: _draggingTaskId != null,
                    child: ListView.builder(
                      controller: _scroll,
                      padding: EdgeInsetsDirectional.fromSTEB(
                        spacing.xl - gutter,
                        0,
                        spacing.lg,
                        widget.clearsButton
                            ? tokens.metrics.fabSize + 2 * spacing.lg
                            : spacing.xxl,
                      ),
                      itemCount: model.entries.length,
                      findChildIndexCallback: (key) => model.indexByKey[key],
                      itemBuilder: (context, index) {
                        final entry = model.entries[index];
                        return KeyedSubtree(
                          key: entry.key,
                          child: _buildEntry(context, model, entry),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Compares [model] with the previous build: rows that disappeared shrink
  /// away where they were, rows that appeared grow in. Within one search
  /// only, since a new query replaces the results rather than editing them.
  void _trackDepartures(_ViewModel model, {required bool animate}) {
    final entries = model.entries;
    final keys = {for (final entry in entries) entry.key};
    final previous = _lastEntries;
    final continuous =
        previous != null && widget.searchQuery == _lastQuery && animate;
    var moved = _moved;
    _moved = null;
    final glideFrom = _glideFrom;
    _glideFrom = null;
    _lastEntries = entries;
    _lastQuery = widget.searchQuery;

    if (!continuous) {
      _departing.clear();
      return;
    }
    // A new flag that leaves the task between the same rows moves nothing;
    // one that takes it out of the view lets it leave like any other row.
    if (moved != null &&
        moved.glides &&
        !_reordered(previous, entries, moved.root)) {
      moved = null;
    }
    final glides = moved?.glides ?? false;
    bool wasMoved(_Entry entry) =>
        moved != null &&
        entry is _TaskEntry &&
        !entry.done &&
        moved.ids.contains(entry.task.id);
    final movedHere = {
      for (final entry in entries)
        if (wasMoved(entry)) entry.key,
    };
    final rootKey = moved == null ? null : _TaskEntry.keyOf(moved.root);
    model.fresh = {
      ...keys.difference({for (final entry in previous) entry.key}),
      // A dropped task lands with the drag feedback (see _land); its subtasks,
      // and every row of a glide, grow in at the new place.
      for (final key in movedHere)
        if (glides || key != rootKey) key,
    };
    if (glides) model.gliding = movedHere;

    // The card a gliding task rides in, carried off the old row once the
    // list has laid out the new one; that row shows when the card arrives.
    final flying =
        glides &&
        glideFrom != null &&
        context.tokens.motion.emphasized > Duration.zero;
    if (flying) {
      // The row itself rides along, flag and all, so nothing changes as it
      // lifts off or lands.
      final arrival = entries.whereType<_TaskEntry>().firstWhere(
        (entry) => entry.key == rootKey,
      );
      final id = arrival.task.id;
      _landingId = id;
      _reveal = kAlwaysDismissedAnimation;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _fly(
          arrival.task,
          glideFrom,
          card: _plainRow(context, arrival),
          to: () => _rectOf(_rowKeys[id]?.currentContext),
          padding: EdgeInsets.zero,
        );
      });
    }

    Key? anchor;
    for (final entry in previous) {
      final movedAway = wasMoved(entry);
      if (keys.contains(entry.key) && !movedAway) {
        anchor = entry.key;
      } else if (entry is _TaskEntry) {
        _departing.putIfAbsent(
          entry.key,
          () => (
            entry: entry,
            anchor: anchor,
            moved: movedAway,
            ghost: _GhostEntry(
              entry,
              dimmed: movedAway && !glides,
              hidden: movedAway && flying && entry.key == rootKey,
              glides: movedAway && glides,
            ),
          ),
        );
      }
    }
    _departing.removeWhere(
      (key, departure) =>
          (keys.contains(key) && !departure.moved) ||
          (departure.anchor != null && !keys.contains(departure.anchor)),
    );
    if (_departing.isEmpty) return;

    final byAnchor = <Key?, List<_Entry>>{};
    for (final departure in _departing.values) {
      byAnchor.putIfAbsent(departure.anchor, () => []).add(departure.ghost);
    }
    model.entries = [
      ...?byAnchor[null],
      for (final entry in entries) ...[entry, ...?byAnchor[entry.key]],
    ];
  }

  /// Whether the open row of [taskId] follows another entry in [after] than
  /// in [before]; false if it is missing from either.
  bool _reordered(List<_Entry> before, List<_Entry> after, String taskId) {
    final key = _TaskEntry.keyOf(taskId);
    final was = before.indexWhere((entry) => entry.key == key);
    final now = after.indexWhere((entry) => entry.key == key);
    if (was < 0 || now < 0) return false;
    Key? above(List<_Entry> entries, int index) =>
        index == 0 ? null : entries[index - 1].key;
    return above(before, was) != above(after, now);
  }

  Widget _header(BuildContext context, _ViewModel model) {
    final tokens = context.tokens;
    final style = tokens.typography.largeTitle.copyWith(
      color: model.titleColor,
    );
    final editableListId = model.editableListId;

    final Widget title;
    if (_editingTitle && editableListId != null) {
      title = AppInlineTextField(
        controller: _titleController,
        focusNode: _titleFocus,
        autofocus: true,
        variant: AppInlineTextVariant.largeTitle,
        color: model.titleColor,
        onSubmitted: (_) => _commitTitle(),
      );
    } else if (editableListId != null) {
      title = AppPressable(
        onPressed: () {
          _titleController.text = model.title;
          setState(() => _editingTitle = true);
        },
        enlargeHitTarget: false,
        focusRingRadius: BorderRadius.circular(tokens.radii.sm),
        builder: (context, _) => Text(
          model.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      );
    } else {
      title = Semantics(
        header: true,
        child: Text(
          model.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      );
    }

    return Row(
      children: [
        Expanded(child: title),
        SizedBox(width: tokens.spacing.md),
        Text(
          '${model.count}',
          style: style.copyWith(
            fontFeatures: tokens.typography.metric.fontFeatures,
          ),
        ),
      ],
    );
  }

  Widget _buildEntry(BuildContext context, _ViewModel model, _Entry entry) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context);
    final gutter = TaskRow.gutterOf(tokens);

    switch (entry) {
      case _SectionEntry(:final title, :final color):
        return Semantics(
          header: true,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: gutter,
              top: spacing.lg,
              bottom: spacing.xxs,
            ),
            child: Text(
              title,
              style: tokens.typography.headline.copyWith(color: color),
            ),
          ),
        );
      case _TaskEntry():
        return _AppearTransition(
          animate: model.fresh.contains(entry.key),
          // A glide's old row shrinks with the same curve, see _ViewModel.
          curve: model.gliding.contains(entry.key)
              ? tokens.motion.standardCurve
              : null,
          child: _taskRow(context, entry),
        );
      case _GhostEntry(
        entry: final departed,
        :final dimmed,
        :final hidden,
        :final glides,
      ):
        Widget ghost = _plainRow(context, departed);
        if (dimmed || hidden) {
          ghost = Opacity(
            opacity: hidden ? 0 : colors.dragSourceOpacity,
            child: ghost,
          );
        }
        return _DepartTransition(
          // Reversed, this shrinks by exactly what the glide's new row grows.
          curve: glides ? tokens.motion.standardCurve.flipped : null,
          onDone: () => setState(() {
            _departing.remove(departed.key);
          }),
          child: ExcludeSemantics(child: IgnorePointer(child: ghost)),
        );
      case _DoneHeaderEntry(:final count, :final expanded):
        return _AppearTransition(
          animate: model.fresh.contains(entry.key),
          child: Padding(
            padding: EdgeInsets.only(top: spacing.lg, bottom: spacing.xxs),
            child: AppCollapsibleHeader(
              label: l10n.completedSection,
              count: count,
              expanded: expanded,
              semanticLabel: l10n.completedCount(count),
              onToggle: () => _view.setCompletedExpanded(!expanded),
            ),
          ),
        );
      case _AddEntry():
        final list = _store.listById(entry.listId);
        final accent = colors.hue(hueOf(list?.color ?? ListColor.blue));
        // As tall as a task row: with touch that is one finger target.
        final touch = tokens.isTouchPlatform;
        final row = Padding(
          padding: EdgeInsetsDirectional.only(
            start: gutter,
            top: touch ? 0 : spacing.sm,
            bottom: touch ? 0 : spacing.sm,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: touch ? tokens.metrics.minTouchTarget : 0,
            ),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: GestureDetector(
                    onTap: widget.newTaskFocusNode.requestFocus,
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
                    controller: _newTask,
                    focusNode: widget.newTaskFocusNode,
                    placeholder: l10n.newTaskPlaceholder,
                    onSubmitted: (title) => _addTask(entry, title),
                  ),
                ),
              ],
            ),
          ),
        );
        if (!_structureEditable) return row;
        // Dropping on the new-task row puts the task first; the gap opens
        // above the first task, right below this row.
        final first = model.entries
            .whereType<_TaskEntry>()
            .where((e) => !e.done && e.depth == 0)
            .firstOrNull;
        return DragTarget<TaskDragData>(
          onMove: (details) => _setSlot(
            _validSlot(
              first == null
                  ? (targetId: _endSlot, zone: TaskDropZone.before)
                  : (targetId: first.task.id, zone: TaskDropZone.before),
              details.data.taskId,
            ),
            entry.key,
          ),
          onLeave: (_) => _clearSlot(entry.key),
          onAcceptWithDetails: (details) => _drop(details.data.taskId),
          builder: (context, _, _) => row,
        );
      case _EndEntry(:final listId):
        final list = _store.listById(listId);
        final accent = colors.hue(hueOf(list?.color ?? ListColor.blue));
        final room = SizedBox(height: spacing.lg);
        if (!_structureEditable) return room;
        // Dropping here appends at the end of the list, also below a last
        // task whose subtasks are shown.
        return DragTarget<TaskDragData>(
          onMove: (details) => _setSlot(
            _validSlot((
              targetId: _endSlot,
              zone: TaskDropZone.before,
            ), details.data.taskId),
            entry.key,
          ),
          onLeave: (_) => _clearSlot(entry.key),
          onAcceptWithDetails: (details) => _drop(details.data.taskId),
          builder: (context, _, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppDropGap(
                open: _slot?.targetId == _endSlot,
                animate: !_dropping,
                height: _dragHeight,
                indent: gutter,
                accent: accent,
              ),
              room,
            ],
          ),
        );
      case _EmptyEntry(:final searching):
        return Padding(
          padding: EdgeInsets.only(top: spacing.xxl),
          child: searching
              ? AppEmptyState(
                  icon: AppIcons.noResults,
                  title: l10n.noSearchResults(widget.searchQuery),
                )
              : AppEmptyState(
                  icon: AppIcons.allDone,
                  title: l10n.emptyTitle,
                  message: l10n.emptyMessage,
                ),
        );
    }
  }

  AppAccent _accentOf(Task task) {
    final list = _store.listById(task.listId);
    return context.tokens.colors.hue(hueOf(list?.color ?? ListColor.graphite));
  }

  /// The row without interaction, as shown for a row that is leaving.
  Widget _plainRow(BuildContext context, _TaskEntry entry) {
    final task = entry.task;
    final accent = _accentOf(task);
    return TaskRow(
      task: task,
      accent: accent,
      depth: entry.depth,
      today: _store.today,
      now: _store.now(),
      listLabel: entry.showListLabel
          ? _store.listById(task.listId)?.name
          : null,
      listAccent: accent,
      subtaskCount: entry.showSubtaskCount ? _store.subtaskCount(task.id) : 0,
      expanded: entry.expanded,
      onSelect: () {},
      onOpenDetails: () {},
      onCompletedChanged: (_) {},
      onRename: (_) {},
      onToggleFlag: () {},
    );
  }

  Widget _taskRow(BuildContext context, _TaskEntry entry) {
    final tokens = context.tokens;
    final task = entry.task;
    final list = _store.listById(task.listId);
    final accent = _accentOf(task);
    final slot = _slot;
    final dragging = _draggingTaskId;

    Widget row = TaskRow(
      key: _rowKeys.putIfAbsent(task.id, GlobalKey<TaskRowState>.new),
      task: _ticking[task.id]?.shown ?? task,
      accent: accent,
      depth: entry.depth,
      today: _store.today,
      now: _store.now(),
      listLabel: entry.showListLabel ? list?.name : null,
      listAccent: accent,
      subtaskCount: entry.showSubtaskCount ? _store.subtaskCount(task.id) : 0,
      // A phone has no keyboard to act on a selection and nothing that
      // would take the highlight away again, so there a row is highlighted
      // only while its details page is open, as on iOS.
      selected: tokens.isTouchPlatform
          ? _view.detailsId == task.id
          : _view.selectedId == task.id,
      focused: _listFocused,
      expanded: entry.expanded,
      onExpandedChanged: (expanded) => _view.setCollapsed(task.id, !expanded),
      onEditingChanged: (editing) => setState(() {
        if (editing) {
          _editingTaskId = task.id;
        } else if (_editingTaskId == task.id) {
          _editingTaskId = null;
        }
      }),
      dropParent:
          slot != null &&
          slot.targetId == task.id &&
          slot.zone == TaskDropZone.inside,
      onSelect: () => _select(task.id),
      onOpenDetails: () => _view.toggleDetails(task.id),
      onCompletedChanged: (value) => _setCompleted(task, value),
      onRename: (title) => _actions.rename(task.id, title),
      onToggleFlag: () => _store.toggleFlag(task.id),
    );
    if (task.id == _landingId) {
      row = FadeTransition(opacity: _reveal, child: row);
    }
    row = FileDropTarget(taskId: task.id, child: row);
    row = _detailsSwipe(task, row);
    final menu = AppContextMenuRegion(
      onOpen: () => _select(task.id),
      entries: () => _actions.menuFor(
        task,
        structureEditable: _structureEditable && !entry.done,
        onCompletedChanged: (value) => _setCompleted(task, value),
        onEditTitle: () => _rowKeys[task.id]?.currentState?.startEditing(),
      ),
      // Completed rows cannot be dragged, so the menu takes their long press
      // directly; open rows get it from the drag, once held without moving.
      longPress: entry.done,
      child: row,
    );
    row = menu;

    // The dragged row and its subtasks stay in place, dimmed, so the list
    // keeps its shape while the gap shows the new position.
    if (dragging != null && _store.isSelfOrDescendant(task.id, dragging)) {
      row = Opacity(opacity: tokens.colors.dragSourceOpacity, child: row);
    }
    if (entry.done) return row;
    row = _draggable(
      task,
      accent,
      entry.depth,
      row,
      onHeld: (position) => menu.open(context, position),
    );
    if (!_structureEditable) return row;

    final gutter = TaskRow.gutterOf(tokens);
    final ownSlot = slot != null && slot.targetId == task.id;
    // "After" and "inside" share the gap below the row; it slides to the
    // nesting level the task would get.
    final gapBelow = ownSlot && slot.zone != TaskDropZone.before;
    final belowDepth = ownSlot && slot.zone == TaskDropZone.inside
        ? entry.depth + 1
        : entry.depth;

    bool accepts(TaskDragData data) =>
        !_store.isSelfOrDescendant(task.id, data.taskId);

    return DragTarget<TaskDragData>(
      onWillAcceptWithDetails: (details) => accepts(details.data),
      onMove: (details) {
        if (!accepts(details.data)) return;
        final pointer = details.offset + details.data.grabOffset;
        final next = _slotAt(entry, pointer);
        _setSlot(
          next == null ? null : _validSlot(next, details.data.taskId),
          entry.key,
        );
      },
      onLeave: (_) => _clearSlot(entry.key),
      onAcceptWithDetails: (details) => _drop(details.data.taskId),
      builder: (context, _, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppDropGap(
            open: ownSlot && slot.zone == TaskDropZone.before,
            animate: !_dropping,
            height: _dragHeight,
            indent: gutter + TaskRow.indentOf(tokens, entry.depth),
            accent: accent,
          ),
          row,
          AppDropGap(
            open: gapBelow,
            animate: !_dropping,
            height: _dragHeight,
            indent: gutter + TaskRow.indentOf(tokens, belowDepth),
            accent: accent,
          ),
        ],
      ),
    );
  }

  /// With touch, a row swiped toward the start brings in its details: on a
  /// phone as a page that follows the finger, elsewhere once let go far or
  /// fast enough. Toward the end the swipe is left to the page behind.
  Widget _detailsSwipe(Task task, Widget row) {
    final tokens = context.tokens;
    if (!tokens.isTouchPlatform) return row;
    final turn = AppPageTurn.maybeOf(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    double toStart(double delta) => rtl ? delta : -delta;
    var travelled = 0.0;
    return AppDirectionalDrag(
      enabled: _editingTaskId != task.id,
      accepts: (toEnd) => toEnd < 0,
      onStart: (_) {
        travelled = 0;
        if (turn == null) return;
        // Before the details open, so the page follows the finger instead
        // of turning in by itself.
        turn.startForward();
        _view.openDetails(task.id);
      },
      onUpdate: (details) {
        if (turn != null) {
          turn.update(details);
        } else {
          travelled += toStart(details.primaryDelta ?? 0);
        }
      },
      onEnd: (details) {
        if (turn != null) {
          turn.end(details);
          return;
        }
        final fling = toStart(details.primaryVelocity ?? 0) > kMinFlingVelocity;
        if (fling || travelled > tokens.metrics.swipeOpenDistance) {
          _view.openDetails(task.id);
        }
      },
      child: row,
    );
  }

  Widget _draggable(
    Task task,
    AppAccent accent,
    int depth,
    Widget child, {
    ValueChanged<Offset>? onHeld,
  }) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;
    final metrics = tokens.metrics;
    final body = tokens.typography.body;
    final width = metrics.dragPreviewMaxWidth;
    final previewHeight =
        2 * spacing.sm +
        math.max(metrics.checkSize, body.fontSize! * body.height!);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // The preview hangs beside the pointer instead of under it, so it does
    // not cover the gap that opens where the task would land. A finger
    // covers more than a pointer, so with touch the card rides above it.
    final data = TaskDragData(
      task.id,
      grabOffset: tokens.isTouchPlatform
          ? Offset(rtl ? width - spacing.lg : spacing.lg, spacing.xl)
          : Offset(rtl ? width + spacing.lg : -spacing.lg, previewHeight / 2),
    );
    // Where the row sat relative to the feedback, known once the drag starts.
    Rect? liftFrom;
    Offset anchor(
      Draggable<Object> draggable,
      BuildContext context,
      Offset position,
    ) {
      final box = context.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        final row =
            (box.localToGlobal(Offset.zero) - (position - data.grabOffset)) &
            box.size;
        liftFrom = Rect.fromLTRB(
          row.left + _cardInset(depth),
          row.top,
          row.right,
          row.bottom,
        );
      }
      return data.grabOffset;
    }

    final feedback = AppDragFeedback(
      width: width,
      origin: () => liftFrom,
      surfaceKey: _feedbackKey,
      rises: tokens.isTouchPlatform,
      child: TaskDragPreview(task: task, accent: accent),
    );

    return Builder(
      builder: (sourceContext) {
        void started() {
          final box = sourceContext.findRenderObject() as RenderBox?;
          setState(() {
            _draggingTaskId = task.id;
            _dragHeight = box != null && box.hasSize
                ? box.size.height
                : metrics.taskRowMinHeight;
          });
        }

        void ended(DraggableDetails details) {
          setState(() {
            _draggingTaskId = null;
            _slot = null;
            _slotOwner = null;
          });
          // A drop lands in _drop; anywhere else the card goes back home.
          if (!details.wasAccepted) _land(task, accent);
        }

        void moved(DragUpdateDetails _) =>
            _feedbackRect = _rectOf(_feedbackKey.currentContext);

        return AppDraggable<TaskDragData>(
          data: data,
          feedback: feedback,
          dragAnchorStrategy: anchor,
          // Dragging inside a title being edited selects text instead.
          maxSimultaneousDrags: _editingTaskId == task.id ? 0 : 1,
          onDragStarted: started,
          onDragUpdate: moved,
          onDragEnd: ended,
          onHeld: onHeld,
          child: child,
        );
      },
    );
  }

  _ViewModel _buildModel(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.tokens.colors;
    final touch = context.tokens.isTouchPlatform;

    if (widget.searchQuery.isNotEmpty) {
      final results = _store.search(widget.searchQuery);
      final open = [
        for (final t in results)
          if (!_placedDone(t)) t,
      ];
      final done = [
        for (final t in results)
          if (_placedDone(t)) t,
      ];
      final entries = _groupByList(open, colors);
      if (results.isEmpty) entries.add(const _EmptyEntry(searching: true));
      _addDoneSection(entries, done);
      return _ViewModel(
        title: l10n.searchResults,
        titleColor: colors.textPrimary,
        count: open.length,
        entries: entries,
      );
    }

    switch (widget.destination) {
      case ListDestination(:final listId):
        final list = _store.listById(listId);
        final entries = <_Entry>[];
        final children = _store.childrenByParent(listId);
        List<Task> openChildren(String? parentId) => flaggedFirst([
          for (final t in children[parentId] ?? const <Task>[])
            if (!_placedDone(t)) t,
        ], flagged: _placedFlagged);
        void addOpenTree(String? parentId, int depth) {
          for (final task in openChildren(parentId)) {
            final subtasks = openChildren(task.id);
            final expanded = subtasks.isEmpty
                ? null
                : !_view.isCollapsed(task.id);
            entries.add(
              _TaskEntry(
                task,
                depth: depth,
                expanded: expanded,
                firstChildId: expanded == true ? subtasks.first.id : null,
              ),
            );
            if (expanded == true) addOpenTree(task.id, depth + 1);
          }
        }

        // New tasks go to the top, so the field to type them is there too.
        // Touch adds with the floating "+" button only.
        if (!touch) entries.add(_AddEntry(listId, null));
        final before = entries.length;
        addOpenTree(null, 0);
        final hasOpen = entries.length > before;
        if (hasOpen && !touch) entries.add(_EndEntry(listId));
        if (!hasOpen) entries.add(const _EmptyEntry(searching: false));

        final done = [
          for (final group in children.values)
            for (final t in group)
              if (_placedDone(t)) t,
        ];
        _addDoneSection(entries, done, children: children);
        return _ViewModel(
          title: list?.name ?? '',
          titleColor: colors.hue(hueOf(list?.color ?? ListColor.blue)).text,
          count: _store.openCount(listId),
          entries: entries,
          editableListId: list?.id,
        );

      case SmartDestination(:final kind):
        final style = SmartListStyle.of(kind, l10n);
        // A task unflagged a moment ago stays in "Flagged" while it lingers.
        final tasks = kind == SmartList.flagged
            ? [
                for (final t in _store.smartTasks(
                  SmartList.all,
                  includeCompleted: true,
                ))
                  if (_placedFlagged(t)) t,
              ]
            : _store.smartTasks(kind, includeCompleted: true);
        final open = [
          for (final t in tasks)
            if (!_placedDone(t)) t,
        ];
        // "Today" lists what was done today, not every overdue task ever
        // completed.
        final done = [
          for (final t in tasks)
            if (_placedDone(t) && (kind != SmartList.today || _doneToday(t))) t,
        ];
        final lists = _store.lists;
        final entries = <_Entry>[
          if (kind == SmartList.today && lists.isNotEmpty && !touch)
            _AddEntry(lists.first.id, _store.today),
          ...kind == SmartList.scheduled
              ? _groupByDay(context, open, colors)
              : _groupByList(open, colors),
        ];
        if (open.isEmpty) entries.add(const _EmptyEntry(searching: false));
        _addDoneSection(entries, done);
        return _ViewModel(
          title: style.label,
          titleColor: colors.hue(style.hue).text,
          count: _store.smartCount(kind),
          entries: entries,
        );
    }
  }

  bool _doneToday(Task task) {
    final at = _doneSince(task)?.toLocal();
    final today = _store.today;
    return at != null &&
        at.year == today.year &&
        at.month == today.month &&
        at.day == today.day;
  }

  /// Appends the collapsible completed section, latest completion first.
  ///
  /// In a list the section keeps the task tree: a completed task carries its
  /// subtasks along. Views that mix lists show every task on its own row.
  ///
  /// [children] is [TaskStore.childrenByParent] of the list; without it the
  /// view mixes lists and the section is flat.
  void _addDoneSection(
    List<_Entry> entries,
    List<Task> done, {
    Map<String?, List<Task>>? children,
  }) {
    final flat = children == null;
    if (done.isEmpty) return;
    final expanded = _view.completedExpanded;
    entries.add(_DoneHeaderEntry(done.length, expanded: expanded));
    if (!expanded) return;

    final ids = {for (final t in done) t.id};
    final roots = flat
        ? done
        : [
            for (final t in done)
              if (t.parentId == null || !ids.contains(t.parentId)) t,
          ];
    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    roots.sort((a, b) {
      final byTime = (_doneSince(b) ?? epoch).compareTo(_doneSince(a) ?? epoch);
      return byTime != 0 ? byTime : a.sortOrder.compareTo(b.sortOrder);
    });

    void addTree(Task task, int depth) {
      final subtasks = children?[task.id] ?? const <Task>[];
      final open = subtasks.isEmpty ? null : !_view.isCollapsed(task.id);
      entries.add(
        _TaskEntry(
          task,
          depth: depth,
          expanded: open,
          showListLabel: flat,
          done: true,
        ),
      );
      if (open == true) {
        for (final subtask in subtasks) {
          addTree(subtask, depth + 1);
        }
      }
    }

    for (final root in roots) {
      addTree(root, 0);
    }
  }

  List<_Entry> _groupByList(List<Task> tasks, AppColors colors) {
    final entries = <_Entry>[];
    String? currentList;
    for (final task in flaggedFirstPerList(tasks, flagged: _placedFlagged)) {
      if (task.listId != currentList) {
        currentList = task.listId;
        final list = _store.listById(task.listId);
        entries.add(
          _SectionEntry(
            list?.name ?? '',
            colors.hue(hueOf(list?.color ?? ListColor.graphite)).text,
          ),
        );
      }
      entries.add(_TaskEntry(task, showSubtaskCount: true));
    }
    return entries;
  }

  List<_Entry> _groupByDay(
    BuildContext context,
    List<Task> tasks,
    AppColors colors,
  ) {
    final l10n = AppLocalizations.of(context);
    final today = _store.today;
    final entries = <_Entry>[];
    String? currentSection;
    DateTime? currentDay;
    for (final task in tasks) {
      final due = task.dueDate!;
      final overdue = due.isBefore(today);
      // Sorted by date: a day's title is made once, not once per task.
      final section = overdue
          ? l10n.overdue
          : due == currentDay
          ? currentSection!
          : longDayLabel(context, due, today);
      currentDay = overdue ? null : due;
      if (section != currentSection) {
        currentSection = section;
        entries.add(
          _SectionEntry(
            section,
            overdue ? colors.textDanger : colors.textPrimary,
          ),
        );
      }
      entries.add(
        _TaskEntry(task, showListLabel: true, showSubtaskCount: true),
      );
    }
    return entries;
  }
}

/// Shrinks and fades out a row that has left the view, then reports
/// [onDone] so the list can drop it.
class _DepartTransition extends StatefulWidget {
  const _DepartTransition({
    required this.onDone,
    required this.child,
    this.curve,
  });

  final VoidCallback onDone;
  final Widget child;

  /// Defaults to [AppMotion.standardCurve].
  final Curve? curve;

  @override
  State<_DepartTransition> createState() => _DepartTransitionState();
}

class _DepartTransitionState extends State<_DepartTransition>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _size;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final motion = context.tokens.motion;
    final controller = AnimationController(
      vsync: this,
      duration: motion.standard,
      value: 1,
    );
    _controller = controller;
    _size = CurvedAnimation(
      parent: controller,
      curve: widget.curve ?? motion.standardCurve,
    );
    controller.reverse().whenCompleteOrCancel(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = _size!;
    return SizeTransition(
      sizeFactor: size,
      alignment: AlignmentDirectional.topStart,
      child: FadeTransition(opacity: size, child: widget.child),
    );
  }
}

/// Grows and fades a row in once, when it first appears in a view that was
/// already on screen (a new task, an expanded subtree), or when it arrives
/// at another place while its row is kept (a task gliding there).
class _AppearTransition extends StatefulWidget {
  const _AppearTransition({
    required this.animate,
    required this.child,
    this.curve,
  });

  final bool animate;
  final Widget child;

  /// Defaults to [AppMotion.enterCurve].
  final Curve? curve;

  @override
  State<_AppearTransition> createState() => _AppearTransitionState();
}

class _AppearTransitionState extends State<_AppearTransition>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  CurvedAnimation? _curve;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller == null && widget.animate) _grow();
  }

  @override
  void didUpdateWidget(_AppearTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !oldWidget.animate) _grow();
  }

  void _grow() {
    final motion = context.tokens.motion;
    final controller = _controller ??= AnimationController(vsync: this);
    controller.duration = motion.standard;
    _curve?.dispose();
    _curve = CurvedAnimation(
      parent: controller,
      curve: widget.curve ?? motion.enterCurve,
    );
    unawaited(controller.forward(from: 0));
  }

  @override
  void dispose() {
    _curve?.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = _curve;
    if (curve == null) return widget.child;
    return SizeTransition(
      sizeFactor: curve,
      alignment: AlignmentDirectional.topStart,
      child: FadeTransition(opacity: curve, child: widget.child),
    );
  }
}
