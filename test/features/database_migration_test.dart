import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('tasks_db_'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('a version 2 database gains due times and keeps its tasks', () async {
    final file = File('${folder.path}/tasks.sqlite');
    var db = TaskDatabase(NativeDatabase(file));
    final first = await TaskPersistence.open(db);
    var store = first.createStore();
    final list = store.addList(name: 'Privat');
    final task = store.addTask(
      listId: list.id,
      title: 'Steuern',
      dueDate: DateTime(2026, 12, 24),
    );
    await first.flush();
    await db.close();

    // Turn the file back into what version 2 left on users' machines.
    db = TaskDatabase(
      NativeDatabase(
        file,
        setup: (raw) => raw
          ..execute('ALTER TABLE tasks DROP COLUMN due_time')
          ..execute('PRAGMA user_version = 2'),
      ),
    );
    await db.close();

    db = TaskDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final persistence = await TaskPersistence.open(db);
    store = persistence.createStore();
    expect(store.taskById(task.id)?.title, 'Steuern');
    expect(store.taskById(task.id)?.dueTime, isNull);

    store.updateTask(task.id, dueTime: const DayTime(8, 15));
    await persistence.flush();
    final reopened = (await TaskPersistence.open(db)).createStore();
    expect(reopened.taskById(task.id)?.dueTime, const DayTime(8, 15));
  });
}
