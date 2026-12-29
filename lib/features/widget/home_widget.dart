import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;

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
/// widget then only means choosing one of these sources. While the app is
/// closed, background runs do the same ([updateHomeWidget]).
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
    final json = jsonEncode(
      widgetSnapshot(
        widget.store,
        l10n: AppLocalizations.of(context),
        colors: context.tokens.colors,
      ),
    );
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

/// Brings the home-screen widget up to date without the app's window: after
/// a background sync, or when a reminder's button ticked a task off.
Future<void> updateHomeWidget(
  TaskStore store, {
  required Locale locale,
  required AppThemeMode mode,
  MethodChannel channel = const MethodChannel('todo_app/widget'),
}) async {
  if (!HomeWidgetSnapshot.supported) return;
  // Loads the date formats, which the app gets with its widget tree.
  await GlobalWidgetsLocalizations.delegate.load(locale);
  await GlobalCupertinoLocalizations.delegate.load(locale);
  final dark = switch (mode) {
    AppThemeMode.system => await channel.invokeMethod<bool>('isDark') ?? false,
    AppThemeMode.light => false,
    AppThemeMode.dark => true,
  };
  final snapshot = widgetSnapshot(
    store,
    l10n: lookupAppLocalizations(locale),
    colors: dark ? AppColors.dark(phone: true) : AppColors.light(phone: true),
  );
  await channel.invokeMethod<void>('set', jsonEncode(snapshot));
}

/// A row shows two lines at most; each carries its title three times
/// (TasksWidget.kt), and 50 rows of very long titles would come near the
/// size Android hands a widget's views over in one piece (1 MB).
String _clipped(String title) => title.length <= _titleLimit
    ? title
    : '${title.substring(0, title.offsetBefore(_titleLimit))}…';

const _titleLimit = 200;

extension on String {
  /// [index], or one before it if a surrogate pair would be split there.
  int offsetBefore(int index) =>
      index > 0 && (codeUnitAt(index - 1) & 0xFC00) == 0xD800
      ? index - 1
      : index;
}

/// The sources a widget can show, as TasksWidget.kt reads them.
@visibleForTesting
Map<String, Object?> widgetSnapshot(
  TaskStore store, {
  required AppLocalizations l10n,
  required AppColors colors,
}) {
  final today = store.today;

  Map<String, Object?> task(Task task) {
    final due = task.dueDate;
    return {
      'id': task.id,
      'title': _clipped(task.title),
      if (due != null)
        'due': shortDueText(l10n, due, today, time: task.dueTime),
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
