import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/features/widget/home_widget.dart';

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
}
