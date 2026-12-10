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
      expect(await AppSettingsStore(db).load(), {'language': 'system'});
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
      expect(await settings.load(), {'theme.mode': 'light'});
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
    expect(find.text('Einstellungen'), findsOneWidget);
    // Mica is only offered where the window supports it.
    expect(find.text('Mica'), findsNothing);

    await tester.tap(find.text('Dunkel'));
    await tester.pumpAndSettle();
    expect(controller.mode, AppThemeMode.dark);

    await tester.tap(find.text('Kompakt'));
    await tester.pumpAndSettle();
    expect(controller.config.density, AppDensity.compact);

    // Keyboard: a focused segment is chosen with Space.
    Focus.of(tester.element(find.text('Linien'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(controller.config.separation, AppSeparation.hairline);

    await tester.tap(find.bySemanticsLabel('Liquid Glass').last);
    await tester.pumpAndSettle();
    expect(controller.config.material, AppMaterial.glass);

    await tester.tap(find.text('Fertig'));
    await tester.pumpAndSettle();
    expect(find.text('Einstellungen'), findsNothing);
  });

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
    await tester.tap(find.bySemanticsLabel('Mica').last);
    await tester.pumpAndSettle();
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
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(language.locale, const Locale('en'));
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    // Behind the sheet, the sidebar too.
    expect(find.text('My Lists'), findsOneWidget);

    // Back to the system language (German in tests); the language section
    // comes first, so its "System" is the first.
    await tester.tap(find.text('System').first);
    await tester.pumpAndSettle();
    expect(language.locale, isNull);
    expect(find.text('Einstellungen'), findsOneWidget);
    expect(find.text('Meine Listen'), findsOneWidget);
  });
}
