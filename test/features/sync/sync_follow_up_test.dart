// Runs against a local fake server over real HTTP, so no testWidgets in
// this file: its binding answers every HttpClient request with 400.
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/sync/app_folder.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:todo_app/features/sync/sync_controller.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';

import '../../helpers/fake_caldav.dart';

void main() {
  test('places and settings follow a sync some tasks failed in; the cleanup '
      'is told so', () async {
    final server = await FakeCalDav.start();
    addTearDown(server.close);
    final db = TaskDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final persistence = await TaskPersistence.open(db);
    addTearDown(persistence.flush);
    final store = persistence.createStore();
    final list = store.addList(name: 'Privat');
    final task = store.addTask(listId: list.id, title: 'Bericht');
    final accounts = AccountController(setUpFolder: setUpAppFolder)
      ..account = server.account;
    final followed = <bool>[];
    final sync = SyncController.forPersistence(
      accounts: accounts,
      persistence: persistence,
      afterSync: (account, dav, {required complete}) async =>
          followed.add(complete),
    );
    addTearDown(sync.dispose);

    await sync.syncNow();
    expect(followed, [true]);

    store.deleteTask(task.id);
    server.failingDeletes = 1;
    await sync.syncNow();
    expect(sync.status, SyncStatus.failed);
    expect(followed, [true, false]);
  });
}
