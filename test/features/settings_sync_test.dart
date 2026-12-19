import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/settings/app_settings_store.dart';
import 'package:todo_app/features/settings/language_controller.dart';
import 'package:todo_app/features/settings/settings_sync.dart';
import 'package:todo_app/features/sync/dav_client.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';

import '../helpers/fake_caldav.dart';

/// The settings file as a server keeps it, with versions.
class _File implements SettingsFile {
  String? text;
  var version = 0;
  var writes = 0;

  /// Runs once, between the next read and write: another device's turn.
  Future<void> Function()? meanwhile;

  @override
  Future<({String text, String? etag})?> read() async {
    final current = text;
    final result = current == null ? null : (text: current, etag: '"$version"');
    final then = meanwhile;
    meanwhile = null;
    await then?.call();
    return result;
  }

  @override
  Future<void> write(String text, {String? etag, bool force = false}) async {
    if (!force && (etag == null ? this.text != null : etag != '"$version"')) {
      throw const PreconditionFailed();
    }
    this.text = text;
    version++;
    writes++;
  }

  @override
  Future<void> createFolder() async {}

  Map<String, Object?> get json => jsonDecode(text!) as Map<String, Object?>;

  String? valueOf(String key) =>
      (json[key] as Map<String, Object?>?)?['value'] as String?;
}

void main() {
  /// A device: its own database.
  Future<AppSettingsStore> device() async {
    final db = TaskDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    return AppSettingsStore(db);
  }

  final account = NextcloudAccount(
    server: Uri.parse('https://cloud.example/'),
    user: 'anna',
    password: 'secret',
  );

  Future<Map<String, String>> sync(
    AppSettingsStore store,
    _File file, {
    void Function(Map<String, String>)? apply,
  }) async {
    await syncStoredSettings(account, store, file: file, apply: apply);
    return store.load();
  }

  test('settings go up as a readable file, and a new device takes them on '
      'while what belongs to each device stays', () async {
    final file = _File();
    final pc = await device();
    await pc.save({
      'theme.mode': 'dark',
      'theme.backdrop': 'mica',
      'language': 'de',
      'reminders.enabled': 'false',
      'reminders.allDayAt': '08:30',
      'reminders.deadlineLead': '7',
      collapsedSettingKey: encodeCollapsed(['task-1']),
      placeWatchKey: 'true',
    });
    await sync(pc, file);

    expect(file.valueOf('theme.mode'), 'dark');
    expect(file.valueOf('reminders.allDayAt'), '08:30');
    expect(file.valueOf('$collapsedSettingKey:task-1'), 'true');
    for (final own in [
      'theme.backdrop',
      'reminders.enabled',
      placeWatchKey,
      collapsedSettingKey,
    ]) {
      expect(file.json.containsKey(own), isFalse, reason: own);
    }
    expect(
      DateTime.parse(
        (file.json['language']! as Map<String, Object?>)['modified']! as String,
      ).isUtc,
      isTrue,
    );

    // The phone had its own, from before settings synced.
    final phone = await device();
    await phone.save({'theme.mode': 'light', 'reminders.enabled': 'true'});
    Map<String, String>? applied;
    final values = await sync(phone, file, apply: (v) => applied = v);
    expect(values['theme.mode'], 'dark');
    expect(values['language'], 'de');
    expect(values['reminders.allDayAt'], '08:30');
    expect(collapsedFromSettings(values), {'task-1'});
    expect(values['reminders.enabled'], 'true');
    expect(values.containsKey('theme.backdrop'), isFalse);
    expect(applied?['theme.mode'], 'dark');
    expect(reminderSettingsFrom(values).deadlines.leadDays, 7);

    // Nothing changed: read, not written.
    final writes = file.writes;
    await sync(pc, file);
    await sync(phone, file);
    expect(file.writes, writes);
  });

  test('changes on two devices to different settings both stay, and '
      'folding merges task by task', () async {
    final file = _File();
    final pc = await device();
    final phone = await device();
    await pc.save({'theme.mode': 'dark'});
    await sync(pc, file);
    await sync(phone, file);

    await pc.save({
      'language': 'en',
      collapsedSettingKey: encodeCollapsed(['a']),
    });
    await phone.save({
      'theme.density': 'compact',
      collapsedSettingKey: encodeCollapsed(['b']),
    });
    await sync(pc, file);
    final values = await sync(phone, file);
    expect(values['language'], 'en');
    expect(values['theme.density'], 'compact');
    expect(collapsedFromSettings(values), {'a', 'b'});
    expect(collapsedFromSettings(await sync(pc, file)), {'a', 'b'});

    // Unfolded on one: unfolded on both.
    await phone.save({
      collapsedSettingKey: encodeCollapsed(['b']),
    });
    await sync(phone, file);
    expect(collapsedFromSettings(await sync(pc, file)), {'b'});
  });

  test('of a setting changed on two devices, the later change wins, '
      'whichever syncs first', () async {
    for (final laterFirst in [false, true]) {
      final file = _File();
      final pc = await device();
      final phone = await device();
      await pc.save({'theme.mode': 'system'});
      await sync(pc, file);
      await sync(phone, file);

      Future<void> change(AppSettingsStore store, String mode, int at) async {
        await store.save({'theme.mode': mode});
        await store.save({settingChangedKey('theme.mode'): '$at'});
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      await change(pc, 'light', now + 1000);
      await change(phone, 'dark', now + 2000);

      final order = laterFirst ? [phone, pc] : [pc, phone];
      for (final store in [...order, ...order]) {
        await sync(store, file);
      }
      expect((await pc.load())['theme.mode'], 'dark', reason: '$laterFirst');
      expect((await phone.load())['theme.mode'], 'dark');
      expect(file.valueOf('theme.mode'), 'dark');
    }
  });

  test('a missing file gets this device\'s settings, an unreadable one is '
      'written anew', () async {
    final file = _File();
    final pc = await device();
    await pc.save({'theme.mode': 'dark', 'language': 'de'});
    await sync(pc, file);

    file.text = null;
    expect((await sync(pc, file))['theme.mode'], 'dark');
    expect(file.valueOf('theme.mode'), 'dark');

    file.text = '{ not json';
    expect((await sync(pc, file))['language'], 'de');
    expect(file.valueOf('language'), 'de');
  });

  test('a file changed meanwhile, or a setting changed here meanwhile, '
      'waits for the next sync', () async {
    final file = _File();
    final pc = await device();
    final phone = await device();
    await sync(pc, file);
    await sync(phone, file);

    // Another device writes between this one's read and write.
    await pc.save({'theme.mode': 'dark'});
    file.meanwhile = () async {
      file.text = jsonEncode({
        ...file.json,
        'language': {'value': 'en', 'modified': '2030-01-01T00:00:00.000Z'},
      });
      file.version++;
    };
    await sync(pc, file);
    expect(file.valueOf('theme.mode'), isNull);
    final values = await sync(pc, file);
    expect(file.valueOf('theme.mode'), 'dark');
    expect(values['language'], 'en');

    // Changed here while the sync ran: kept, and sent next time.
    await phone.save({'theme.shape': 'round'});
    file.meanwhile = () => phone.save({'theme.mode': 'light'});
    var after = await sync(phone, file);
    // The file said dark, but this device changed it meanwhile.
    expect(after['theme.mode'], 'light');
    after = await sync(phone, file);
    expect(file.valueOf('theme.mode'), 'light');
    expect(after['theme.shape'], 'round');
  });

  test('only changes made here are noted, and reported to the sync', () async {
    final store = await device();
    var edits = 0;
    store.syncedEdits.addListener(() => edits++);

    await store.save({'theme.mode': 'dark'});
    await store.save({'theme.mode': 'dark'});
    await store.save({'reminders.enabled': 'false'});
    expect(edits, 1);
    final values = await store.load();
    expect(values.containsKey(settingChangedKey('theme.mode')), isTrue);
    expect(values.containsKey(settingChangedKey('reminders.enabled')), isFalse);

    await store.save({'language': 'en'}, fromSync: true);
    expect(edits, 1);
    expect(
      (await store.load()).containsKey(settingChangedKey('language')),
      isFalse,
    );
  });

  test('settings from the sync reach the controllers without counting as '
      'changes here', () async {
    final file = _File();
    final pc = await device();
    // As the app stores them: a change of the theme stores all of it.
    final pcTheme = ThemeController();
    await pc.bindTheme(pcTheme);
    pcTheme.update(
      mode: AppThemeMode.dark,
      config: const AppThemeConfig(density: AppDensity.compact),
    );
    await pc.save({'language': 'en'});
    await sync(pc, file);

    final phone = await device();
    final theme = ThemeController();
    final language = LanguageController();
    await phone.bindTheme(theme);
    await phone.bindLanguage(language);
    var edits = 0;
    phone.syncedEdits.addListener(() => edits++);
    await sync(
      phone,
      file,
      apply: (values) {
        applyThemeSettings(theme, values);
        language.locale = languageFromSettings(values);
      },
    );
    await pumpEventQueue();
    expect(theme.mode, AppThemeMode.dark);
    expect(theme.config.density, AppDensity.compact);
    expect(language.locale?.languageCode, 'en');
    expect(edits, 0);
    final writes = file.writes;
    await sync(phone, file);
    expect(file.writes, writes);
  });

  test('a setting another device never changed takes its default here, '
      'not what this device showed', () async {
    final file = _File();
    final pc = await device();
    await pc.save({'language': 'de'});
    await sync(pc, file);

    final phone = await device();
    final theme = ThemeController();
    await phone.bindTheme(theme);
    theme.update(
      mode: AppThemeMode.dark,
      config: const AppThemeConfig(
        shape: AppShape.subtle,
        backdrop: AppWindowBackdrop.system,
      ),
    );
    await sync(
      phone,
      file,
      apply: (values) => applyThemeSettings(theme, values),
    );
    expect(theme.mode, AppThemeMode.system);
    expect(theme.config.shape, AppShape.rounded);
    // The window's backdrop is this device's own.
    expect(theme.config.backdrop, AppWindowBackdrop.system);
  });

  test('against a server, next to the places', () async {
    final server = await FakeCalDav.start();
    addTearDown(server.close);
    final pc = await device();
    await pc.save({'theme.mode': 'dark'});
    await syncStoredSettings(server.account, pc);
    final text = server.fileText('Tasks/data/settings.json')!;
    expect(text, contains('"theme.mode"'));

    final phone = await device();
    await syncStoredSettings(server.account, phone);
    expect((await phone.load())['theme.mode'], 'dark');

    // Changed afterwards, it goes up over the file too, though the server
    // tags compressed copies apart (FakeCalDav.compressesLikeApache).
    await phone.save({'theme.mode': 'light'});
    await syncStoredSettings(server.account, phone);
    expect(server.fileText('Tasks/data/settings.json'), contains('"light"'));
    await syncStoredSettings(server.account, pc);
    expect((await pc.load())['theme.mode'], 'light');
  });
}
