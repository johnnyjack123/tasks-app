import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import '../tasks/ui/task_presentation.dart';

/// Keeps the Android home-screen widget current.
///
/// The widget (TasksWidget.kt) cannot run Dart, so the app hands it a
/// snapshot of every list and smart list with its open tasks, already
/// labelled in the user's language, whenever the tasks change. Placing a
/// widget then only means choosing one of these sources.
class HomeWidgetSnapshot extends StatefulWidget {
  const HomeWidgetSnapshot({
    super.key,
    required this.store,
    required this.child,
    this.channel = const MethodChannel('todo_app/widget'),
    this.debounce = const Duration(seconds: 1),
  });

  final TaskStore store;
  final Widget child;
  final MethodChannel channel;
  final Duration debounce;

  /// Tasks per source; a widget shows a dozen at most, the rest scrolls.
  static const taskLimit = 50;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  State<HomeWidgetSnapshot> createState() => _HomeWidgetSnapshotState();
}

class _HomeWidgetSnapshotState extends State<HomeWidgetSnapshot> {
  Timer? _timer;
  String? _sent;

  @override
  void initState() {
    super.initState();
    if (!HomeWidgetSnapshot.supported) return;
    widget.store.addListener(_schedule);
    // After the first frame: the snapshot needs localizations and tokens.
    WidgetsBinding.instance.addPostFrameCallback((_) => _send());
  }

  @override
  void didUpdateWidget(HomeWidgetSnapshot old) {
    super.didUpdateWidget(old);
    if (!HomeWidgetSnapshot.supported || old.store == widget.store) return;
    old.store.removeListener(_schedule);
    widget.store.addListener(_schedule);
    _schedule();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Language or theme changed: the labels and colours follow.
    if (HomeWidgetSnapshot.supported && _sent != null) _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (HomeWidgetSnapshot.supported) widget.store.removeListener(_schedule);
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(widget.debounce, _send);
  }

  Future<void> _send() async {
    if (!mounted) return;
    final json = jsonEncode(widgetSnapshot(context, widget.store));
    if (json == _sent) return;
    try {
      await widget.channel.invokeMethod<void>('set', json);
      _sent = json;
    } on MissingPluginException {
      // An engine without the activity's channels, e.g. in tests.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The sources a widget can show, as TasksWidget.kt reads them.
@visibleForTesting
Map<String, Object?> widgetSnapshot(BuildContext context, TaskStore store) {
  final l10n = AppLocalizations.of(context);
  final colors = context.tokens.colors;
  final today = store.today;

  Map<String, Object?> task(Task task) {
    final due = task.dueDate;
    return {
      'id': task.id,
      'title': task.title,
      if (due != null)
        'due': shortDueLabel(context, due, today, time: task.dueTime),
      'overdue': due != null && due.isBefore(today),
    };
  }

  Map<String, Object?> source(
    String id,
    String name,
    AppHue hue,
    List<Task> tasks,
  ) => {
    'id': id,
    'name': name,
    'color': _hex(colors.hue(hue).fill),
    'empty': l10n.emptyTitle,
    'tasks': [
      for (final t in tasks.take(HomeWidgetSnapshot.taskLimit)) task(t),
    ],
  };

  return {
    'sources': [
      for (final kind in SmartList.values)
        if (SmartListStyle.of(kind, l10n) case final style)
          source(
            'smart:${kind.name}',
            style.label,
            style.hue,
            store.smartTasks(kind),
          ),
      for (final list in store.lists)
        source(
          'list:${list.id}',
          list.name,
          hueOf(list.color),
          store.childrenOf(list.id, includeCompleted: false),
        ),
    ],
  };
}

String _hex(Color color) =>
    '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';
