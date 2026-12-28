import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/reminders/deadlines.dart';
import 'package:todo_app/features/reminders/reminder_plan.dart';
import 'package:todo_app/features/reminders/reminder_scheduler.dart';
import 'package:todo_app/features/settings/app_settings_store.dart';
import 'package:todo_app/features/shell/task_links.dart';
import 'package:todo_app/features/shell/task_services.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/l10n/app_localizations.dart';

import '../../helpers/test_app.dart';

void main() {
  final today = DateTime(2026, 12, 19);
  Deadline? parse(String text) => deadlineIn(text, today: today);

  group('found in text', () {
    test('a German day and month after "bis", in the nearest year', () {
      expect(
        parse('Geschenke kaufen bis 24. Dezember'),
        Deadline(DateTime(2026, 12, 24)),
      );
      expect(parse('Abgabe 15.01.'), Deadline(DateTime(2027, 1, 15)));
      expect(parse('bis Mitte Januar'), Deadline(DateTime(2027, 1, 15)));
      expect(parse('bis Ende Februar'), Deadline(DateTime(2027, 2, 28)));
      expect(parse('BIS 3. MÄRZ'), Deadline(DateTime(2027, 3, 3)));
      // Written in October, still in the past rather than a year ahead.
      expect(
        parse('Anmelden bis 3. November'),
        Deadline(DateTime(2026, 11, 3)),
      );
    });

    test('a month in look-alike letters names no date, and throws not', () {
      // A long s and the Kelvin sign match the patterns without case.
      expect(parse('bis 3. ſeptember'), isNull);
      expect(parse('by mid ſeptember'), isNull);
      expect(parse('bis 3. \u212Aw'), isNull);
    });

    test('with a year, after other words, and in English', () {
      expect(parse('Steuer bis 31.07.2027'), Deadline(DateTime(2027, 7, 31)));
      expect(
        parse('Rechnung zahlen bis 2.1.27'),
        Deadline(DateTime(2027, 1, 2)),
      );
      expect(parse('Deadline: 2027-02-01'), Deadline(DateTime(2027, 2, 1)));
      expect(parse('spätestens am 5. Jan.'), Deadline(DateTime(2027, 1, 5)));
      expect(
        parse('Antrag fällig am Freitag, den 8. Januar 2027'),
        Deadline(DateTime(2027, 1, 8)),
      );
      expect(parse('Frist: 20.12.'), Deadline(DateTime(2026, 12, 20)));
      expect(
        parse('submit by December 24th'),
        Deadline(DateTime(2026, 12, 24)),
      );
      expect(parse('until 1 March'), Deadline(DateTime(2027, 3, 1)));
      expect(parse('due end of January'), Deadline(DateTime(2027, 1, 31)));
    });

    test('with a time when one follows', () {
      expect(
        parse('bis 24.12. um 18 Uhr'),
        Deadline(DateTime(2026, 12, 24), time: const DayTime(18, 0)),
      );
      expect(
        parse('Abgabe 15.01.2027, 9:30'),
        Deadline(DateTime(2027, 1, 15), time: const DayTime(9, 30)),
      );
      expect(
        parse('due Dec 24 at 5pm'),
        Deadline(DateTime(2026, 12, 24), time: const DayTime(17, 0)),
      );
      expect(
        parse('due Dec 24, 12 am'),
        Deadline(DateTime(2026, 12, 24), time: const DayTime(0, 0)),
      );
      // Not a time: a year, or nothing after.
      expect(parse('bis 24. Dezember 2027'), Deadline(DateTime(2027, 12, 24)));
    });

    test('not without a word for it, nor for days that move', () {
      expect(parse('Termin am 24.12.'), isNull);
      expect(parse('Weihnachten 24. Dezember'), isNull);
      expect(parse('Seiten 10 bis 17. lesen'), isNull);
      expect(parse('bis zum 17.'), isNull);
      expect(parse('bis Freitag'), isNull);
      expect(parse('bis morgen'), isNull);
      expect(parse('von 9 bis 17 Uhr'), isNull);
      expect(parse('bis 1.5 Stunden'), isNull);
      expect(parse('bis 31.02.'), isNull);
      expect(parse('Abbis 24.12.'), isNull);
    });

    test('in the notes when the title has none', () {
      const task = Task(
        id: 't',
        listId: 'l',
        title: 'Steuererklärung',
        notes: 'Unterlagen sammeln\nAbgabe bis 31.07.2027',
        sortOrder: 0,
      );
      expect(deadlineOf(task, today: today), Deadline(DateTime(2027, 7, 31)));
    });
  });

  test('reminder days run from the lead up to the deadline', () {
    final deadline = Deadline(DateTime(2026, 12, 24));
    List<int> days(int lead, int every) => [
      for (final day in deadlineReminderDays(
        deadline,
        DeadlineSettings(leadDays: lead, everyDays: every),
      ))
        day.day,
    ];
    expect(days(3, 1), [21, 22, 23, 24]);
    expect(days(3, 2), [21, 23]);
    expect(days(7, 7), [17, 24]);
    expect(days(3, 0), [21]);
    expect(days(0, 1), [24]);
    // Across a month.
    expect(
      deadlineReminderDays(
        Deadline(DateTime(2027, 3, 2)),
        const DeadlineSettings(leadDays: 3),
      ),
      [
        DateTime(2027, 2, 27),
        DateTime(2027, 2, 28),
        DateTime(2027, 3, 1),
        DateTime(2027, 3, 2),
      ],
    );
  });

  group('reminders', () {
    late DateTime now;
    late TaskStore store;
    const list = TaskList(
      id: 'l',
      name: 'Privat',
      color: ListColor.blue,
      icon: ListIcon.house,
      sortOrder: 0,
    );

    setUp(() {
      now = DateTime(2026, 12, 19, 10);
      store = TaskStore(lists: const [list], tasks: const [], clock: () => now);
    });

    List<Reminder> wanted({
      ReminderSettings settings = const ReminderSettings(
        allDayAt: DayTime(9, 0),
      ),
      DeadlineLine? line,
    }) => wantedReminders(
      store,
      settings,
      body: (list, task) => list.name,
      deadlineLine:
          line ?? (days, time) => 'in $days${time == null ? '' : ' @$time'}',
    );

    Task add(String title, {DateTime? due}) {
      final task = store.addTask(listId: 'l', title: title);
      store.updateTask(task.id, dueDate: due);
      return store.taskById(task.id)!;
    }

    test('come ahead of a deadline, each under a key of its own', () {
      final task = add('Geschenke bis 24. Dezember');
      final reminders = wanted();
      expect(reminders.map((r) => (r.at, r.body)), [
        (DateTime(2026, 12, 21, 9), 'in 3 · Privat'),
        (DateTime(2026, 12, 22, 9), 'in 2 · Privat'),
        (DateTime(2026, 12, 23, 9), 'in 1 · Privat'),
        (DateTime(2026, 12, 24, 9), 'in 0 · Privat'),
      ]);
      expect(reminders.map((r) => r.taskId).toSet(), {task.id});
      expect(reminders.map((r) => r.id).toSet(), hasLength(4));
      expect(reminders.first.key, '${task.id}#deadline:2026-12-21');
      expect(reminders.first.title, 'Geschenke bis 24. Dezember');
    });

    test('keep only the latest that went off', () {
      add('Geschenke bis 24. Dezember');
      now = DateTime(2026, 12, 22, 10);
      expect(wanted().map((r) => r.at.day), [22, 23, 24]);
    });

    test('leave out the day of the task\'s own reminder and times after '
        'the deadline', () {
      add('Antrag bis 24.12.', due: DateTime(2026, 12, 24));
      expect(wanted().map((r) => (r.at.day, r.key.contains('#'))), [
        (21, true),
        (22, true),
        (23, true),
        (24, false),
      ]);

      store = TaskStore(lists: const [list], tasks: const [], clock: () => now);
      add('Abgabe bis 23.12. um 8 Uhr');
      expect(wanted().map((r) => (r.at.day, r.body)), [
        (20, 'in 3 @08:00 · Privat'),
        (21, 'in 2 @08:00 · Privat'),
        (22, 'in 1 @08:00 · Privat'),
      ]);
    });

    test('follow the settings', () {
      final task = add('Geschenke bis 24. Dezember');
      expect(
        wanted(
          settings: const ReminderSettings(
            deadlines: DeadlineSettings(leadDays: 7, everyDays: 7),
          ),
        ).map((r) => r.at),
        // Without a time for all-day tasks, at nine; the 17th went off.
        [DateTime(2026, 12, 17, 9), DateTime(2026, 12, 24, 9)],
      );
      expect(
        wanted(
          settings: const ReminderSettings(
            allDayAt: DayTime(9, 0),
            deadlines: DeadlineSettings(enabled: false),
          ),
        ),
        isEmpty,
      );
      expect(
        wantedReminders(
          store,
          const ReminderSettings(allDayAt: DayTime(9, 0)),
          body: (list, task) => list.name,
        ),
        isEmpty,
      );
      store.setCompleted(task.id, true);
      expect(wanted(), isEmpty);
    });

    test('are scheduled beside each other and survive a restart', () {
      add('Geschenke bis 24. Dezember');
      final changes = diffReminders({}, wanted(), now: now);
      expect(changes.schedule, hasLength(4));
      final state = decodeReminderState(encodeReminderState(changes.state));
      expect(state, changes.state);
      expect(diffReminders(state, wanted(), now: now).isEmpty, isTrue);

      // A day on, the one shown stays and nothing more changes.
      now = DateTime(2026, 12, 21, 9, 30);
      expect(diffReminders(state, wanted(), now: now).isEmpty, isTrue);
      // The next day, yesterday's goes for today's.
      now = DateTime(2026, 12, 22, 9, 30);
      final next = diffReminders(state, wanted(), now: now);
      expect(next.cancel, [
        notificationId(
          '${store.lists.expand((l) => store.tasksOf(l.id)).single.id}#deadline:2026-12-21',
        ),
      ]);
      expect(next.schedule, isEmpty);
    });

    test('read in the user\'s language', () {
      add('Abgabe bis 20.12. um 18 Uhr');
      final de = lookupAppLocalizations(const Locale('de'));
      expect(wanted(line: deadlineLineOf(de)).map((r) => r.body), [
        'Frist morgen um 18:00 · Privat',
        'Frist heute um 18:00 · Privat',
      ]);
      final line = deadlineLineOf(lookupAppLocalizations(const Locale('en')));
      expect(line(3, null), 'Due in 3 days');
      expect(line(1, null), 'Due tomorrow');
      expect(line(0, const DayTime(9, 5)), 'Due today at 09:05');
    });
  });

  group('stored settings', () {
    test('default to three days ahead, daily', () {
      expect(reminderSettingsFrom({}).deadlines, const DeadlineSettings());
      expect(
        reminderSettingsFrom({
          'reminders.deadlineLead': '5',
          'reminders.deadlineEvery': 'x',
        }).deadlines,
        const DeadlineSettings(),
      );
    });

    test('round-trip through the database', () async {
      final db = TaskDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = AppSettingsStore(db);
      final controller = ReminderSettingsController();
      await store.bindReminders(controller);
      controller.settings = controller.settings.copyWith(
        deadlines: const DeadlineSettings(
          enabled: false,
          leadDays: 7,
          everyDays: 2,
        ),
      );
      await pumpEventQueue();
      final restored = ReminderSettingsController();
      await store.bindReminders(restored);
      expect(
        restored.settings.deadlines,
        const DeadlineSettings(enabled: false, leadDays: 7, everyDays: 2),
      );
      expect(restored.settings.allDayAt, const DayTime(9, 0));
    });
  });

  testWidgets(
    'the settings choose how long ahead and how often',
    (tester) async {
      final controller = ReminderSettingsController();
      await pumpTestApp(
        tester,
        size: const Size(1100, 1400),
        reminderSettings: controller,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.text('Fristen'), findsOneWidget);
      await tester.ensureVisible(find.text('Erste Erinnerung'));
      expect(find.text('3 Tage vorher'), findsOneWidget);
      await tester.tap(find.text('Erste Erinnerung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 Woche vorher'));
      await tester.pumpAndSettle();
      expect(controller.settings.deadlines.leadDays, 7);

      await tester.tap(find.text('Danach'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wöchentlich'));
      await tester.pumpAndSettle();
      expect(controller.settings.deadlines.everyDays, 7);
      expect(controller.settings.allDayAt, const DayTime(9, 0));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('a task\'s details show the deadline found and when it '
      'reminds', (tester) async {
    final controller = ReminderSettingsController();
    final links = TaskLinks();
    final store = await pumpTestApp(
      tester,
      size: const Size(1100, 1000),
      taskLinks: links,
      wrap: (app) => TaskServices(reminders: controller, child: app),
    );
    final task = store.addTask(
      listId: store.lists.first.id,
      title: 'Geschenke kaufen bis 24. Dezember',
    );
    links.open(task.id);
    await tester.pumpAndSettle();

    // testNow is 8 December.
    expect(find.text('Frist'), findsOneWidget);
    expect(find.text('Do., 24. Dez.'), findsOneWidget);
    expect(find.text('Erinnerungen ab Mo., 21. Dez., täglich'), findsOneWidget);

    controller.settings = controller.settings.copyWith(
      deadlines: const DeadlineSettings(everyDays: 0),
    );
    await tester.pump();
    expect(find.text('Erinnerung am Mo., 21. Dez.'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
