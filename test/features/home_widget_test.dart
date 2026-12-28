import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/l10n/app_localizations.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/ui/quick_add_sheet.dart';
import 'package:todo_app/features/widget/home_widget.dart';
import 'package:todo_app/features/widget/widget_quick_add.dart';

import '../helpers/test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('todo_app/widget');

  /// What Android got for the widget, by source id.
  late Map<String, Map<String, Object?>> sources;
  late bool dark;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    sources = {};
    dark = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'isDark') return dark;
          final json = jsonDecode(call.arguments as String) as Map;
          sources = {
            for (final source in json['sources'] as List)
              (source as Map)['id'] as String: source.cast(),
          };
          return null;
        });
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  List<Object?> titles(String source) => [
    for (final task in sources[source]!['tasks']! as List)
      (task as Map)['title'],
  ];

  test('a run without the app hands the widget its tasks, in the chosen '
      'language', () async {
    final store = testStore();
    final task = store.addTask(
      listId: store.lists.first.id,
      title: 'Müll rausbringen',
      dueDate: DateTime(2026, 12, 11),
      dueTime: const DayTime(7, 0),
    );
    Future<void> update(String language) => updateHomeWidget(
      store,
      locale: Locale(language),
      mode: AppThemeMode.system,
    );

    await update('de');
    final source = 'list:${store.lists.first.id}';
    expect(titles(source), contains('Müll rausbringen'));
    Object? due() => (sources[source]!['tasks']! as List)
        .cast<Map<Object?, Object?>>()
        .singleWhere((t) => t['id'] == task.id)['due'];
    expect(due(), contains('Dez'));
    expect(sources['smart:today']!['name'], 'Heute');
    // Orange, as the blue of "today" is the same in both modes.
    final light = sources['smart:flagged']!['color'];

    dark = true;
    await update('en');
    expect(due(), contains('Dec'));
    expect(sources['smart:today']!['name'], 'Today');
    expect(sources['smart:flagged']!['color'], isNot(light));

    store.setCompleted(task.id, true);
    await update('de');
    expect(titles(source), isNot(contains('Müll rausbringen')));
  });

  test('other platforms have no widget to update', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await updateHomeWidget(
      testStore(),
      locale: const Locale('de'),
      mode: AppThemeMode.light,
    );
    expect(sources, isEmpty);
  });

  test("the widget's + adds where the app's + would in that list", () {
    final store = testStore();
    final first = store.lists.first.id;
    expect(widgetQuickAddTarget(store, 'list:list-einkauf'), (
      listId: 'list-einkauf',
      dueDate: null,
      flagged: false,
    ));
    expect(widgetQuickAddTarget(store, 'smart:today'), (
      listId: first,
      dueDate: store.today,
      flagged: false,
    ));
    expect(widgetQuickAddTarget(store, 'smart:flagged'), (
      listId: first,
      dueDate: null,
      flagged: true,
    ));
    // A list deleted since the widget showed it: the first list instead.
    expect(widgetQuickAddTarget(store, 'list:gone')?.listId, first);
    expect(
      widgetQuickAddTarget(
        TaskStore(lists: const [], tasks: const []),
        'smart:all',
      ),
      isNull,
    );
  });

  test('a task from the quick add sheet comes through as JSON whole', () {
    final store = testStore();
    final draft = QuickAddDraft(
      listId: 'list-einkauf',
      title: 'Zitronen',
      notes: 'Bio',
      due: DateTime(2026, 12, 9),
      time: const DayTime(17, 45),
      flagged: true,
    );
    final again = QuickAddDraft.fromJson(
      jsonDecode(jsonEncode(draft.toJson())) as Map<String, Object?>,
    );
    final task = again.addTo(store);
    expect(
      (task.title, task.notes, task.dueDate, task.dueTime, task.flagged),
      ('Zitronen', 'Bio', DateTime(2026, 12, 9), const DayTime(17, 45), true),
    );
    // At the top, as in the app.
    expect(
      store.childrenOf('list-einkauf', includeCompleted: false).first.id,
      task.id,
    );

    final plain = QuickAddDraft.fromJson(
      jsonDecode(
            jsonEncode(
              const QuickAddDraft(listId: 'list-einkauf', title: 'x').toJson(),
            ),
          )
          as Map<String, Object?>,
    );
    expect(
      (plain.notes, plain.due, plain.time, plain.flagged),
      ('', null, null, false),
    );
  });

  test('a very long title is cut short, never inside a character', () {
    final store = testStore();
    final title = '${'a' * 199}😀 and more';
    store.addTask(listId: 'list-einkauf', title: title);
    final snapshot = widgetSnapshot(
      store,
      l10n: lookupAppLocalizations(const Locale('de')),
      colors: AppColors.light(),
    );
    final titles = [
      for (final source in snapshot['sources']! as List<Object?>)
        for (final task in (source! as Map)['tasks'] as List<Object?>)
          (task! as Map)['title'] as String,
    ];
    expect(titles, contains('${'a' * 199}…'));
    expect(titles.where((t) => t.length > 201), isEmpty);
  });

  test('a task handed on twice, as a retried job does, comes in once', () {
    final store = testStore();
    final before = store.allTasks.length;
    const draft = QuickAddDraft(
      listId: 'list-einkauf',
      title: 'Zitronen',
      id: 'task-from-the-widget',
    );
    expect(draft.addOnceTo(store), isTrue);
    expect(draft.addOnceTo(store), isTrue);
    expect(store.allTasks.length, before + 1);
    // Its list was deleted meanwhile: nothing to add, nothing to retry.
    expect(draft.withList('list-gone').addOnceTo(store), isFalse);
    expect(store.allTasks.length, before + 1);
  });
}
