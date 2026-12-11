import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/reminders/reminder_plan.dart';
import 'package:todo_app/features/reminders/reminder_scheduler.dart';
import 'package:todo_app/features/reminders/reminder_settings_section.dart';
import 'package:todo_app/features/settings/app_settings_store.dart';
import 'package:todo_app/features/shell/task_links.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

import '../../helpers/test_app.dart';

class _Permission extends NotificationPermission {
  bool? value = false;
  int requests = 0;

  @override
  bool? get granted => value;

  @override
  Future<void> request() async {
    requests++;
    value = true;
    notifyListeners();
  }
}

Future<void> _openSettings(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.comma);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

void main() {
  group('stored settings', () {
    test('default to on, with all-day tasks at nine', () {
      final settings = reminderSettingsFrom({});
      expect(settings.enabled, isTrue);
      expect(settings.allDayAt, const DayTime(9, 0));
    });

    test('round-trip through the database', () async {
      final db = TaskDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = AppSettingsStore(db);
      final controller = ReminderSettingsController();
      await store.bindReminders(controller);

      controller.settings = const ReminderSettings(
        enabled: false,
        allDayAt: DayTime(7, 30),
      );
      await pumpEventQueue();
      expect(reminderSettingsFrom(await store.load()).enabled, isFalse);
      expect(
        reminderSettingsFrom(await store.load()).allDayAt,
        const DayTime(7, 30),
      );

      controller.settings = const ReminderSettings();
      await pumpEventQueue();
      final restored = ReminderSettingsController();
      await store.bindReminders(restored);
      expect(restored.settings.enabled, isTrue);
      expect(restored.settings.allDayAt, isNull);
    });
  });

  testWidgets('the settings show reminders where the platform has them, '
      'and ask for permission when it is missing', (tester) async {
    final controller = ReminderSettingsController();
    final permission = _Permission();
    await pumpTestApp(
      tester,
      size: const Size(1100, 900),
      reminderSettings: controller,
      notificationPermission: permission,
    );
    await _openSettings(tester);

    final allow = find.text('Erlauben …');
    await tester.ensureVisible(allow);
    expect(find.text('Erinnerungen'), findsOneWidget);
    expect(
      find.text(
        'Benachrichtigungen für Tasks sind in den Systemeinstellungen aus.',
      ),
      findsOneWidget,
    );
    await tester.tap(allow);
    await tester.pumpAndSettle();
    expect(permission.requests, 1);
    expect(allow, findsNothing);

    // Turning off the time for tasks without one.
    final allDay = find.bySemanticsLabel('Aufgaben ohne Uhrzeit um');
    expect(allDay, findsWidgets);
    final allDaySwitch = find.descendant(
      of: find.byType(ReminderSettingsSection),
      matching: find.byType(AppSwitch),
    );
    await tester.tap(allDaySwitch.last);
    await tester.pumpAndSettle();
    expect(controller.settings.allDayAt, isNull);
    expect(controller.settings.enabled, isTrue);

    await tester.tap(allDaySwitch.first);
    await tester.pumpAndSettle();
    expect(controller.settings.enabled, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
    'without reminder support the section is hidden',
    (tester) async {
      await pumpTestApp(tester, size: const Size(1100, 900));
      await _openSettings(tester);
      expect(find.text('Erinnerungen'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('a clicked reminder shows its task with details', (tester) async {
    final links = TaskLinks();
    final store = await pumpTestApp(tester, taskLinks: links);
    final task = store.lists
        .expand((list) => store.tasksOf(list.id))
        .firstWhere((t) => t.title == 'Fahrrad zur Inspektion bringen');

    links.open(task.id);
    await tester.pumpAndSettle();
    final list = store.listById(task.listId)!;
    expect(find.text(list.name), findsWidgets);
    // The details panel shows the title in an editable field.
    expect(
      find.byWidgetPredicate(
        (w) => w is EditableText && w.controller.text == task.title,
      ),
      findsOneWidget,
    );
  });
}
