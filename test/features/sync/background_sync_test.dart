import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/reminders/reminder_plan.dart';
import 'package:todo_app/features/reminders/saved_places.dart';
import 'package:todo_app/features/settings/app_settings_store.dart';
import 'package:todo_app/features/reminders/reminder_scheduler.dart';
import 'package:todo_app/features/sync/background_sync.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/platform/secret_cipher.dart';

import '../../helpers/fake_caldav.dart';

class _Cipher implements SecretCipher {
  @override
  Future<String> seal(String secret) async => secret;

  @override
  Future<String?> open(String sealed) async => sealed;

  @override
  Future<void> forget(String sealed) async {}
}

class _Backend implements NotificationBackend {
  final scheduled = <String>[];

  @override
  Future<void> schedule(Reminder reminder) async =>
      scheduled.add(reminder.title);

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> settle(Iterable<Reminder> held) async {}
}

void main() {
  test('without an account the run ends at once and touches nothing', () async {
    final db = TaskDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final backend = _Backend();
    var asked = false;
    var followed = false;
    final result = await runBackgroundSync(
      db: db,
      cipher: _Cipher(),
      notifications: () async {
        asked = true;
        return backend;
      },
      afterSync: (_) async => followed = true,
    );
    expect(result, BackgroundSyncResult.noAccount);
    expect(asked, isFalse);
    expect(followed, isFalse);
  });

  test('an unreachable server still brings the reminders up to date', () async {
    final db = TaskDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db
        .into(db.settingRecords)
        .insert(
          SettingRecordsCompanion.insert(
            key: 'account.server',
            value: 'https://127.0.0.1:9/',
          ),
        );
    await db
        .into(db.settingRecords)
        .insert(
          SettingRecordsCompanion.insert(key: 'account.user', value: 'anna'),
        );
    final due = DateTime.now().add(const Duration(days: 2));
    final setup = await TaskPersistence.open(db);
    final store = setup.createStore();
    final list = store.addList(name: 'Privat', color: ListColor.blue);
    final task = store.addTask(listId: list.id, title: 'Zahnarzt');
    store.updateTask(
      task.id,
      dueDate: DateTime(due.year, due.month, due.day),
      dueTime: const DayTime(10, 0),
    );
    await setup.flush();

    final backend = _Backend();
    String? followedTitle;
    final result = await runBackgroundSync(
      db: db,
      cipher: _Cipher(),
      notifications: () async => backend,
      // Android updates its watched places here.
      afterSync: (store) async =>
          followedTitle = store.taskById(task.id)?.title,
      timeout: const Duration(seconds: 5),
    );
    expect(result, BackgroundSyncResult.failed);
    expect(backend.scheduled, ['Zahnarzt']);
    expect(followedTitle, 'Zahnarzt');
  });

  test('the saved places and settings sync too, into the app folder it '
      'sets up', () async {
    final server = await FakeCalDav.start();
    addTearDown(server.close);
    server.addCalendar('tasks', 'Privat', components: {'VTODO'});
    // The user's own "Tasks", which the app leaves alone.
    server.files['Tasks/'] = const [];
    server.putFile('Tasks/shopping.txt', 'milk');
    final db = TaskDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final settings = AppSettingsStore(db);
    final account = server.account;
    final places = SavedPlacesController()
      ..save(const SavedPlace(name: 'Zuhause', latitude: 51, longitude: 13));
    await settings.save({
      'account.server': '${account.server}',
      'account.user': account.user,
      'account.password': account.password,
      savedPlacesKey: places.encode(),
      'theme.mode': 'dark',
    });

    final result = await runBackgroundSync(
      db: db,
      cipher: _Cipher(),
      notifications: () async => null,
      timeout: const Duration(seconds: 5),
    );
    expect(result, BackgroundSyncResult.synced);
    expect((await settings.load())['account.folder'], 'Tasks (2)');
    expect(server.files.keys, contains('Tasks (2)/data/places/Zuhause.json'));
    expect(server.fileText('Tasks (2)/README.txt'), contains('Tasks'));
    expect(server.files.keys.where((p) => p.startsWith('Tasks/')), [
      'Tasks/',
      'Tasks/shopping.txt',
    ]);
    final stored = PlacesState.decode((await settings.load())[savedPlacesKey]);
    expect(stored.changed, isEmpty);
    expect(stored.files.values.single.name, 'Zuhause.json');
    // And the settings that follow the user.
    expect(
      server.fileText('Tasks (2)/data/settings.json'),
      contains('"theme.mode"'),
    );
  });

  test('without an account, a run for its own steps still brings the '
      'widget and places up to date', () async {
    final db = TaskDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    var before = false;
    var followed = false;
    final result = await runBackgroundSync(
      db: db,
      cipher: _Cipher(),
      notifications: () async => null,
      // Android marks the places that reminded here.
      beforeSync: (_, _) async => before = true,
      afterSync: (_) async => followed = true,
    );
    expect(result, BackgroundSyncResult.noAccount);
    expect(before, isTrue);
    expect(followed, isTrue);
  });

  test('reminders that cannot be set up leave the rest of the run '
      'alone', () async {
    final db = TaskDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await AppSettingsStore(
      db,
    ).save({'account.server': 'https://127.0.0.1:9/', 'account.user': 'anna'});
    var followed = false;
    final result = await runBackgroundSync(
      db: db,
      cipher: _Cipher(),
      notifications: () async => throw StateError('no notifications'),
      afterSync: (_) async => followed = true,
      timeout: const Duration(seconds: 5),
    );
    expect(result, BackgroundSyncResult.failed);
    expect(followed, isTrue);
  });

  test('a run asked to stop leaves the server for the next one, but still '
      'writes its reminders and widget', () async {
    final server = await FakeCalDav.start();
    addTearDown(server.close);
    server.addCalendar('tasks', 'Privat', components: {'VTODO'});
    final db = TaskDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final account = server.account;
    await AppSettingsStore(db).save({
      'account.server': '${account.server}',
      'account.user': account.user,
      'account.password': account.password,
    });
    final due = DateTime.now().add(const Duration(days: 2));
    final setup = await TaskPersistence.open(db);
    final store = setup.createStore();
    final list = store.addList(name: 'Privat', color: ListColor.blue);
    final task = store.addTask(listId: list.id, title: 'Zahnarzt');
    store.updateTask(
      task.id,
      dueDate: DateTime(due.year, due.month, due.day),
      dueTime: const DayTime(10, 0),
    );
    await setup.flush();

    final backend = _Backend();
    var followed = false;
    final result = await runBackgroundSync(
      db: db,
      cipher: _Cipher(),
      notifications: () async => backend,
      afterSync: (_) async => followed = true,
      timeout: const Duration(seconds: 5),
      stopped: () => true,
    );
    expect(result, BackgroundSyncResult.failed);
    expect(server.requests, isEmpty);
    expect(backend.scheduled, ['Zahnarzt']);
    expect(followed, isTrue);
  });
}
