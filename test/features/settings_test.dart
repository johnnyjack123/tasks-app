import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/settings/app_settings_store.dart';
import 'package:todo_app/features/settings/language_controller.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/features/tasks/ui/task_view_controller.dart';

import '../helpers/test_app.dart';

void main() {
  group('settings store', () {
    late TaskDatabase db;

    setUp(() => db = TaskDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('theme preferences survive a restart', () async {
      final first = ThemeController();
      await AppSettingsStore(db).bindTheme(first);
      first
        ..mode = AppThemeMode.dark
        ..config = const AppThemeConfig(
          density: AppDensity.compact,
          material: AppMaterial.glass,
          backdrop: AppWindowBackdrop.system,
        );
      // Queries run in order, so this load waits for the pending saves.
      await AppSettingsStore(db).load();

      final second = ThemeController();
      await AppSettingsStore(db).bindTheme(second);
      expect(second.mode, AppThemeMode.dark);
      expect(second.config, first.config);
    });

    test('the language survives a restart', () async {
      final first = LanguageController();
      await AppSettingsStore(db).bindLanguage(first);
      first.locale = const Locale('en');
      await AppSettingsStore(db).load();

      final second = LanguageController();
      await AppSettingsStore(db).bindLanguage(second);
      expect(second.locale, const Locale('en'));

      second.locale = null;
      expect(await _preferences(AppSettingsStore(db)), {'language': 'system'});
    });

    test('folded subtasks survive a restart, those of deleted tasks are '
        'forgotten', () async {
      final store = testStore();
      final tasks = store.tasksOf(store.lists.first.id);
      final first = TaskViewController();
      await AppSettingsStore(db).bindCollapsed(first, store);
      first
        ..setCollapsed(tasks[0].id, true)
        ..setCollapsed(tasks[1].id, true)
        ..setCollapsed('gone', true)
        ..setCollapsed(tasks[1].id, false);
      await AppSettingsStore(db).load();

      final second = TaskViewController();
      await AppSettingsStore(db).bindCollapsed(second, store);
      expect(second.collapsed, {tasks[0].id});

      expect(collapsedFromSettings({'view.collapsed': 'junk'}), isEmpty);
    });

    test('a language without a translation follows the system', () {
      expect(languageFromSettings({'language': 'fr'}), isNull);
      expect(languageFromSettings({}), isNull);
      expect(languageFromSettings({'language': 'de'}), const Locale('de'));
    });

    test('unknown or missing values keep the defaults', () {
      final controller = ThemeController();
      applyThemeSettings(controller, {
        'theme.mode': 'dark',
        'theme.density': 'enormous',
      });
      expect(controller.mode, AppThemeMode.dark);
      expect(controller.config, const AppThemeConfig());
    });
  });

  test(
    'a version 1 database gains the settings table and keeps its data',
    () async {
      final dir = Directory.systemTemp.createTempSync('todo_migration');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/tasks.sqlite');

      // Recreate what the first release left on disk: no settings table,
      // schema version 1.
      var db = TaskDatabase(NativeDatabase(file));
      final persistence = await TaskPersistence.open(db);
      persistence.createStore().addList(name: 'Privat', color: ListColor.blue);
      await persistence.flush();
      await db.customStatement('DROP TABLE settings');
      await db.customStatement('ALTER TABLE tasks DROP COLUMN due_time');
      await db.customStatement('ALTER TABLE tasks DROP COLUMN attachments');
      await db.customStatement('ALTER TABLE tasks DROP COLUMN location');
      await db.customStatement('PRAGMA user_version = 1');
      await db.close();

      db = TaskDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final settings = AppSettingsStore(db);
      await settings.save({'theme.mode': 'light'});
      expect(await _preferences(settings), {'theme.mode': 'light'});
      final lists = await db.select(db.listRecords).get();
      expect(lists.single.name, 'Privat');
    },
  );

  test('a version 3 database gains attachments and locations', () async {
    final dir = Directory.systemTemp.createTempSync('todo_migration');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/tasks.sqlite');

    var db = TaskDatabase(NativeDatabase(file));
    var persistence = await TaskPersistence.open(db);
    final store = persistence.createStore();
    final list = store.addList(name: 'Privat', color: ListColor.blue);
    final task = store.addTask(listId: list.id, title: 'Parcel');
    await persistence.flush();
    await db.customStatement('ALTER TABLE tasks DROP COLUMN attachments');
    await db.customStatement('ALTER TABLE tasks DROP COLUMN location');
    await db.customStatement('PRAGMA user_version = 3');
    await db.close();

    db = TaskDatabase(NativeDatabase(file));
    addTearDown(db.close);
    persistence = await TaskPersistence.open(db);
    final reopened = persistence.createStore();
    expect(reopened.taskById(task.id)?.title, 'Parcel');
    reopened.updateTask(
      task.id,
      location: const TaskLocation(title: 'Post', latitude: 1, longitude: 2),
      attachments: [
        Attachment(name: 'a.pdf', url: Uri.parse('https://x.example/a.pdf')),
      ],
    );
    await persistence.flush();
    final again = (await TaskPersistence.open(db)).createStore();
    expect(again.taskById(task.id)?.location?.title, 'Post');
    expect(again.taskById(task.id)?.attachments.single.name, 'a.pdf');
  });

  test('a version 4 database set back to 3 by an older app opens', () async {
    final dir = Directory.systemTemp.createTempSync('todo_migration');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/tasks.sqlite');

    var db = TaskDatabase(NativeDatabase(file));
    final persistence = await TaskPersistence.open(db);
    persistence.createStore().addList(name: 'Privat', color: ListColor.blue);
    await persistence.flush();
    // What v0.3.0 leaves after opening it: the columns, but version 3.
    await db.customStatement('PRAGMA user_version = 3');
    await db.close();

    db = TaskDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final lists = await db.select(db.listRecords).get();
    expect(lists.single.name, 'Privat');
  });

  Future<void> tapSwitchOf(WidgetTester tester, String row) async {
    final label = find.text(row);
    await tester.ensureVisible(label);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(AppFormRow, row),
        matching: find.byType(AppSwitch),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String row, String option) async {
    await tester.ensureVisible(find.text(row));
    await tester.pumpAndSettle();
    await tester.tap(find.text(row));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  testWidgets('Ctrl+, opens the settings, which change the theme', (
    tester,
  ) async {
    await loadAppFonts();
    final controller = ThemeController(mode: AppThemeMode.light);
    await pumpTestApp(tester, themeController: controller);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    // The large title, and its copy in the bar for when it scrolls away.
    expect(find.text('Einstellungen'), findsWidgets);
    // Mica is only offered where the window supports it.
    expect(find.text('Mica'), findsNothing);
    expect(find.text('1.0.0 (1)'), findsOneWidget);

    await tester.tap(find.text('Dunkel'));
    await tester.pumpAndSettle();
    expect(controller.mode, AppThemeMode.dark);

    await choose(tester, 'Dichte', 'Kompakt');
    expect(controller.config.density, AppDensity.compact);
    expect(find.text('Kompakt'), findsOneWidget);

    await choose(tester, 'Abgrenzung', 'Linien');
    expect(controller.config.separation, AppSeparation.hairline);

    await tapSwitchOf(tester, 'Liquid Glass');
    expect(controller.config.material, AppMaterial.glass);

    await tester.tap(find.bySemanticsLabel('Zurück'));
    await tester.pumpAndSettle();
    expect(find.text('Einstellungen'), findsNothing);
  });

  testWidgets(
    'Escape leaves the settings',
    (tester) async {
      await pumpTestApp(tester, size: const Size(1100, 900));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('Darstellung'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Darstellung'), findsNothing);
      expect(find.text('Meine Listen'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('on a phone a swipe toward the end follows the finger back '
      'out of the settings', (tester) async {
    await pumpTestApp(tester, size: const Size(390, 760));
    await tester.tap(find.bySemanticsLabel('Einstellungen'));
    await tester.pumpAndSettle();
    final title = find.text('Darstellung');
    final start = tester.getTopLeft(title).dx;

    final gesture = await tester.startGesture(const Offset(100, 400));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.getTopLeft(title).dx, greaterThan(start + 50));
    await gesture.moveBy(const Offset(150, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(title, findsNothing);
    expect(find.text('Meine Listen'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('the gear in the sidebar opens the settings with Mica', (
    tester,
  ) async {
    await loadAppFonts();
    final controller = ThemeController(mode: AppThemeMode.light);
    await pumpTestApp(
      tester,
      themeController: controller,
      systemBackdropAvailable: true,
    );

    await tester.tap(find.bySemanticsLabel('Einstellungen'));
    await tester.pumpAndSettle();
    await tapSwitchOf(tester, 'Mica');
    expect(controller.config.backdrop, AppWindowBackdrop.system);
  });

  testWidgets('switching to English translates the app at once', (
    tester,
  ) async {
    await loadAppFonts();
    final language = LanguageController();
    await pumpTestApp(tester, languageController: language);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await choose(tester, 'Sprache', 'English');
    expect(language.locale, const Locale('en'));
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Language'), findsOneWidget);

    // Back to the system language, German in tests.
    await choose(tester, 'Language', 'System');
    expect(language.locale, isNull);
    expect(find.text('Sprache'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Zurück'));
    await tester.pumpAndSettle();
    expect(find.text('Meine Listen'), findsOneWidget);
  });
}

/// The stored preferences, without when synced ones changed here.
Future<Map<String, String>> _preferences(AppSettingsStore store) async => {
  for (final MapEntry(:key, :value) in (await store.load()).entries)
    if (!key.startsWith('sync.')) key: value,
};
