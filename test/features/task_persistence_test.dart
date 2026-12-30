import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

void main() {
  late TaskDatabase db;
  final now = DateTime(2026, 12, 8, 10);

  setUp(() => db = TaskDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<TaskPersistence> open() => TaskPersistence.open(db, clock: () => now);

  Future<TaskRecord?> record(String id) => (db.select(
    db.taskRecords,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Pretends the sync uploaded [id]: it now has a server URL and no
  /// unsynced edits.
  Future<void> markSynced(String id) =>
      (db.update(db.taskRecords)..where((t) => t.id.equals(id))).write(
        const TaskRecordsCompanion(
          href: Value('/remote.php/dav/calendars/me/personal/x.ics'),
          etag: Value('"1"'),
          dirtyFields: Value(0),
        ),
      );

  test('copies left by a move are kept with what they held, and those '
      'noted before still read', () async {
    await db
        .into(db.settingRecords)
        .insert(
          SettingRecordsCompanion.insert(
            key: 'sync.staleCopies',
            value: '{"/a/1.ics": "\\"7\\"", "/a/2.ics": null}',
          ),
        );
    final persistence = await open();
    final before = await persistence.staleCopies();
    expect(before.keys, ['/a/1.ics', '/a/2.ics']);
    expect(before['/a/1.ics']!.etag, '"7"');
    expect(before['/a/1.ics']!.base, isNull);
    expect(before['/a/2.ics']!.etag, isNull);

    await persistence.setStaleCopies({
      '/a/1.ics': const StaleCopy(etag: '"8"', base: 'BEGIN:VCALENDAR'),
    });
    final after = await persistence.staleCopies();
    expect(after.keys, ['/a/1.ics']);
    expect(after['/a/1.ics']!.etag, '"8"');
    expect(after['/a/1.ics']!.base, 'BEGIN:VCALENDAR');
  });

  test('everything the store holds survives a restart', () async {
    final persistence = await open();
    final store = persistence.createStore();
    final list = store.addList(name: 'Privat', color: ListColor.green);
    final parent = store.addTask(
      listId: list.id,
      title: 'Steuern',
      dueDate: DateTime(2026, 12, 24),
      flagged: true,
    );
    final child = store.addTask(
      listId: list.id,
      title: 'Belege',
      parentId: parent.id,
    );
    store.updateTask(
      parent.id,
      notes: 'Ordner „Finanzen“',
      dueTime: const DayTime(18, 45),
    );
    store.setCompleted(child.id, true);
    await persistence.flush();

    final reopened = (await open()).createStore();
    expect(reopened.lists, store.lists);
    expect(reopened.taskById(parent.id), store.taskById(parent.id));
    expect(reopened.taskById(child.id), store.taskById(child.id));
    expect(reopened.taskById(child.id)!.isCompleted, isTrue);
    expect(reopened.taskById(parent.id)!.dueTime, const DayTime(18, 45));
  });

  test('clearing the due date clears its time too', () async {
    final persistence = await open();
    final store = persistence.createStore();
    final list = store.addList(name: 'Privat');
    final task = store.addTask(
      listId: list.id,
      title: 'Anrufen',
      dueDate: DateTime(2026, 12, 24),
    );
    store.updateTask(task.id, dueTime: const DayTime(9, 0));
    store.updateTask(task.id, dueDate: null);
    expect(store.taskById(task.id)!.dueTime, isNull);
    await persistence.flush();
  });

  test('only the edited fields are marked for sync', () async {
    final persistence = await open();
    final store = persistence.createStore();
    final list = store.addList(name: 'Privat');
    final task = store.addTask(listId: list.id, title: 'Alt');
    await persistence.flush();
    await markSynced(task.id);

    store.updateTask(task.id, title: 'Neu');
    store.toggleFlag(task.id);
    await persistence.flush();

    final row = await record(task.id);
    expect(SyncField.fromMask(row!.dirtyFields), {
      SyncField.title,
      SyncField.priority,
    });
    // Sync metadata is untouched by local edits.
    expect(row.etag, '"1"');
  });

  test('a task never uploaded is deleted outright', () async {
    final persistence = await open();
    final store = persistence.createStore();
    final list = store.addList(name: 'Privat');
    final task = store.addTask(listId: list.id, title: 'Weg damit');
    await persistence.flush();

    store.deleteTask(task.id);
    await persistence.flush();
    expect(await record(task.id), isNull);
  });

  test('a synced task leaves a tombstone, which undo revives', () async {
    final persistence = await open();
    final store = persistence.createStore();
    final list = store.addList(name: 'Privat');
    final task = store.addTask(listId: list.id, title: 'Synchronisiert');
    await persistence.flush();
    await markSynced(task.id);

    final removed = store.deleteTask(task.id);
    await persistence.flush();
    expect((await record(task.id))!.deleted, isTrue);
    expect((await open()).createStore().taskById(task.id), isNull);

    store.restoreTasks(removed);
    await persistence.flush();
    final row = await record(task.id);
    expect(row!.deleted, isFalse);
    expect(row.href, isNotNull);
  });

  test('edits made in one turn are all written', () async {
    final persistence = await open();
    final store = persistence.createStore();
    final list = store.addList(name: 'Privat');
    final ids = [
      for (var i = 0; i < 50; i++)
        store.addTask(listId: list.id, title: '$i').id,
    ];
    store.moveTask(ids.last, listId: list.id, beforeId: ids.first);
    await persistence.flush();

    final reopened = (await open()).createStore();
    expect(
      reopened.childrenOf(list.id, includeCompleted: true).first.id,
      ids.last,
    );
  });

  test('tasks from the server keep their creation time, are written '
      'together and reach the store in one change', () async {
    final first = await open();
    final firstStore = first.createStore();
    final list = firstStore.addList(name: 'Privat');
    final known = firstStore.addTask(listId: list.id, title: 'Alt');
    await first.flush();
    await markSynced(known.id);
    final created = (await record(known.id))!.createdAt;
    final persistence = await open();
    final store = persistence.createStore();

    var changes = 0;
    store.addListener(() => changes++);
    for (var i = 0; i < 50; i++) {
      persistence.acceptRemoteTask(
        Task(id: 'remote-$i', listId: list.id, title: 'Neu $i', sortOrder: i),
        href: '/remote.php/dav/calendars/me/privat/remote-$i.ics',
        etag: '"$i"',
        ics: 'ICS $i',
      );
    }
    persistence.acceptRemoteTask(
      known.copyWith(title: 'Alt, vom Server'),
      href: '/remote.php/dav/calendars/me/privat/${known.id}.ics',
      etag: '"x"',
      ics: 'ICS x',
    );
    await persistence.flush();

    expect(changes, 1);
    expect(store.tasksOf(list.id), hasLength(51));
    final row = (await record(known.id))!;
    expect(row.title, 'Alt, vom Server');
    expect(row.etag, '"x"');
    expect(row.createdAt, created);
    expect((await record('remote-7'))!.baseIcs, 'ICS 7');
  });

  test('a write the database refuses is tried again, and later ones still '
      'land', () async {
    final persistence = await open();
    final store = persistence.createStore();
    final list = store.addList(name: 'Privat');
    await persistence.flush();
    // Stands in for a busy or full disk: every task row is refused.
    await db.customStatement(
      'CREATE TRIGGER refuse BEFORE INSERT ON ${db.taskRecords.actualTableName} '
      "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
    );
    final first = store.addTask(listId: list.id, title: 'Erst');
    await expectLater(persistence.flush(), throwsA(anything));

    await db.customStatement('DROP TRIGGER refuse');
    final second = store.addTask(listId: list.id, title: 'Danach');
    await persistence.flush();

    expect((await record(first.id))?.title, 'Erst');
    expect((await record(second.id))?.title, 'Danach');
  });
}
