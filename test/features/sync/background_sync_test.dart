import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/reminders/reminder_plan.dart';
import 'package:todo_app/features/reminders/reminder_scheduler.dart';
import 'package:todo_app/features/sync/background_sync.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/platform/secret_cipher.dart';

class _Cipher implements SecretCipher {
  @override
  Future<String> seal(String secret) async => secret;

  @override
  Future<String?> open(String sealed) async => sealed;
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
}
