import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/backup/auto_backup.dart';
import 'package:todo_app/features/backup/backup.dart';
import 'package:todo_app/features/backup/backup_folder.dart';
import 'package:todo_app/features/backup/restore_plan.dart';
import 'package:todo_app/features/reminders/saved_places.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

import '../../helpers/memory_backup_folder.dart';

class RecordingSink implements TaskStoreSink {
  final calls = <String>[];

  @override
  void tasksChanged(
    Iterable<Task> upserted,
    Iterable<Task> deleted,
  ) => calls.add(
    'tasks +${[for (final t in upserted) t.id]} -${[for (final t in deleted) t.id]}',
  );

  @override
  void listsChanged(
    Iterable<TaskList> upserted,
    Iterable<TaskList> deleted,
  ) => calls.add(
    'lists +${[for (final l in upserted) l.id]} -${[for (final l in deleted) l.id]}',
  );
}

const _home = TaskList(
  id: 'home',
  name: 'Home',
  color: ListColor.blue,
  icon: ListIcon.list,
  sortOrder: 0,
);
const _work = TaskList(
  id: 'work',
  name: 'Work',
  color: ListColor.orange,
  icon: ListIcon.list,
  sortOrder: 1024,
);

Task _task(String id, String listId, {String? title, int order = 0}) =>
    Task(id: id, listId: listId, title: title ?? id, sortOrder: order);

void main() {
  var now = DateTime(2026, 12, 28, 10);

  setUp(() => now = DateTime(2026, 12, 28, 10));

  TaskStore storeWith(List<TaskList> lists, List<Task> tasks) =>
      TaskStore(lists: lists, tasks: tasks, clock: () => now);

  group('the plan', () {
    test('names what comes back, what goes and what changes', () {
      final then = BackupContents(
        lists: [
          _home,
          _work.copyWith(name: 'Office'),
        ],
        tasks: [
          _task('kept', 'home'),
          _task('deleted-since', 'home'),
          _task('renamed', 'home', title: 'Old name'),
          _task('done-then', 'home').copyWith(completedAt: now),
          _task('moved', 'home', order: 5),
          _task('w1', 'work'),
        ],
      );
      final store = storeWith(
        [
          _home,
          _work,
          const TaskList(
            id: 'new',
            name: 'New',
            color: ListColor.red,
            icon: ListIcon.list,
            sortOrder: 2048,
          ),
        ],
        [
          _task('kept', 'home'),
          _task('renamed', 'home', title: 'New name'),
          _task('done-then', 'home'),
          _task('moved', 'home', order: 9),
          _task('added-since', 'home'),
          _task('w1', 'work'),
          _task('n1', 'new'),
          _task('n2', 'new'),
        ],
      );
      final plan = RestorePlan.of(then, store: store);

      expect([for (final t in plan.tasksBack) t.id], ['deleted-since']);
      expect([for (final t in plan.tasksGone) t.id], ['added-since']);
      expect(
        {for (final c in plan.tasksChanged) c.after.id: c.aspects},
        {
          'renamed': {TaskAspect.title},
          'done-then': {TaskAspect.completed},
        },
      );
      expect(plan.reordered, 1);
      // The tasks of a list that goes count with it, not one by one.
      expect([for (final l in plan.listsGone) l.id], ['new']);
      expect(plan.tasksIn(plan.listsGone.single), 2);
      expect([for (final c in plan.listsChanged) c.after.name], ['Office']);
      expect(plan.listsBack, isEmpty);
      expect(plan.isEmpty, isFalse);

      plan.apply(store);
      expect(RestorePlan.of(then, store: store).isEmpty, isTrue);
      expect(store.listById('new'), isNull);
      expect(store.taskById('n1'), isNull);
      expect(store.taskById('deleted-since'), isNotNull);
      expect(store.taskById('renamed')!.title, 'Old name');
    });

    test('a backup from another device takes its lists as the ones here '
        'of the same name', () {
      // Each device has its own ids for the same calendars.
      const there = TaskList(
        id: 'home-on-the-phone',
        name: 'HOME',
        color: ListColor.red,
        icon: ListIcon.list,
        sortOrder: 0,
      );
      final then = BackupContents(
        lists: [there],
        tasks: [
          _task('h', 'home-on-the-phone', title: 'Changed'),
          _task('h2', 'home-on-the-phone'),
        ],
      );
      final store = storeWith([_home], [_task('h', 'home')]);
      final plan = RestorePlan.of(then, store: store);
      expect(plan.listsBack, isEmpty);
      expect(plan.listsGone, isEmpty);
      expect([for (final c in plan.listsChanged) c.after.name], ['HOME']);
      expect([for (final t in plan.tasksBack) t.id], ['h2']);
      expect([for (final c in plan.tasksChanged) c.after.id], ['h']);

      plan.apply(store);
      expect([for (final l in store.lists) l.id], ['home']);
      expect(store.taskById('h2')!.listId, 'home');

      // Importing it adds into the list here, too.
      final other = storeWith([_home], const []);
      expect(importBackup(other, then), (lists: 0, tasks: 2));
      expect([for (final l in other.lists) l.id], ['home']);
    });

    test('a backup taken before a restart shows no change after it', () async {
      final db = TaskDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      // A clock with microseconds, which the database does not keep.
      DateTime clock() => DateTime(2026, 12, 28, 8, 0, 0, 123, 456);
      final persistence = await TaskPersistence.open(db, clock: clock);
      final store = persistence.createStore();
      final list = store.addList(name: 'Home');
      final task = store.addTask(listId: list.id, title: 'Done');
      store.setCompleted(task.id, true);
      await persistence.flush();
      final backup = parseBackup(exportBackup(store, now: clock()));

      final restarted = (await TaskPersistence.open(
        db,
        clock: clock,
      )).createStore();
      expect(RestorePlan.of(backup, store: restarted).isEmpty, isTrue);
    });

    test('a list that comes back brings its tasks', () {
      final then = BackupContents(
        lists: [_home, _work],
        tasks: [_task('h', 'home'), _task('w1', 'work'), _task('w2', 'work')],
      );
      final store = storeWith([_home], [_task('h', 'home')]);
      final plan = RestorePlan.of(then, store: store);
      expect([for (final l in plan.listsBack) l.id], ['work']);
      expect(plan.tasksIn(plan.listsBack.single), 2);
      expect(plan.tasksBack, isEmpty);
    });

    test('a backup without places leaves the places as they are', () {
      final store = storeWith([_home], const []);
      final places = SavedPlacesController([
        const SavedPlace(id: 'p', name: 'Gym', latitude: 1, longitude: 2),
      ]);
      final plan = RestorePlan.of(
        BackupContents(lists: const [_home], tasks: const []),
        store: store,
        places: places.places,
      );
      expect(plan.isEmpty, isTrue);
      plan.apply(store, places: places);
      expect(places.places, hasLength(1));
    });

    test('places come back, go and change with a backup that holds them', () {
      final store = storeWith([_home], const []);
      final places = SavedPlacesController([
        const SavedPlace(id: 'gym', name: 'Gym', latitude: 1, longitude: 2),
        const SavedPlace(id: 'new', name: 'New', latitude: 5, longitude: 6),
      ]);
      final then = BackupContents(
        lists: const [_home],
        tasks: const [],
        places: const [
          SavedPlace(id: 'gym', name: 'Fitness', latitude: 1, longitude: 2),
          SavedPlace(id: 'home', name: 'Home', latitude: 3, longitude: 4),
        ],
      );
      final plan = RestorePlan.of(then, store: store, places: places.places);
      expect([for (final p in plan.placesBack) p.id], ['home']);
      expect([for (final p in plan.placesGone) p.id], ['new']);
      expect([for (final p in plan.placesChanged) p.name], ['Fitness']);

      plan.apply(store, places: places);
      expect([for (final p in places.places) p.name], ['Fitness', 'Home']);
      expect(places.state.changed, {'gym', 'home'});
    });
  });

  group('replacing everything in the store', () {
    test('is one change, deletions first, lists before their tasks', () {
      final sink = RecordingSink();
      final store = storeWith(
        [_home, _work],
        [_task('h1', 'home'), _task('w1', 'work')],
      )..sink = sink;
      var notified = 0;
      store.addListener(() => notified++);

      store.replaceAll(
        lists: [
          _home,
          _work.copyWith(name: 'Office'),
        ],
        tasks: [
          _task('h1', 'home', title: 'changed'),
          _task('h2', 'home'),
        ],
      );
      expect(notified, 1);
      expect(sink.calls, [
        'tasks +[] -[w1]',
        'lists +[work] -[]',
        'tasks +[h1, h2] -[]',
      ]);
    });

    test('changes nothing when it is the same', () {
      final sink = RecordingSink();
      final store = storeWith([_home], [_task('h1', 'home')])..sink = sink;
      var notified = 0;
      store.addListener(() => notified++);
      store.replaceAll(lists: [_home], tasks: [_task('h1', 'home')]);
      expect(notified, 0);
      expect(sink.calls, isEmpty);
    });

    test('drops tasks without their list and parents that are missing', () {
      final store = storeWith(const [], const []);
      store.replaceAll(
        lists: [_home],
        tasks: [
          _task('orphan', 'gone'),
          _task('child', 'home').copyWith(parentId: 'missing'),
        ],
      );
      expect(store.taskById('orphan'), isNull);
      expect(store.taskById('child')!.parentId, isNull);
    });
  });

  group('automatic backups', () {
    late MemoryFolder folder;
    late TaskStore store;

    AutoBackup backups({
      AutoBackupSettings settings = const AutoBackupSettings(enabled: true),
    }) => AutoBackup(
      store: store,
      folderFor: (_) => folder,
      settings: settings,
      clock: () => now,
    );

    setUp(() {
      folder = MemoryFolder();
      store = storeWith([_home], [_task('a', 'home')]);
    });

    test('write when due and only when the tasks changed', () async {
      final auto = backups();
      await auto.runIfDue();
      expect(folder.files.keys, ['Tasks-Backup-2026-12-28-100000.json']);

      // Not due yet.
      now = now.add(const Duration(hours: 5));
      store.addTask(listId: 'home', title: 'b');
      await auto.runIfDue();
      expect(folder.files, hasLength(1));

      // Due, but nothing changed since: no second file.
      now = now.add(const Duration(days: 1));
      store.deleteTasks([
        for (final t in store.allTasks)
          if (t.title == 'b') t.id,
      ]);
      await auto.runIfDue();
      expect(folder.files, hasLength(1));

      store.addTask(listId: 'home', title: 'c');
      now = now.add(const Duration(minutes: 15));
      await auto.runIfDue();
      expect(folder.files, hasLength(2));
      expect(auto.entries!.first.time, now);
    });

    test('do nothing while off, and say when the folder fails', () async {
      final auto = backups(settings: const AutoBackupSettings());
      await auto.runIfDue();
      expect(folder.files, isEmpty);

      auto.settings = const AutoBackupSettings(enabled: true);
      folder.fail = true;
      await auto.runIfDue();
      expect(auto.failure, 'io');

      folder.fail = false;
      await auto.runIfDue();
      expect(auto.failure, isNull);
      expect(folder.files, hasLength(1));
    });

    test('delete the old ones, but always keep the newest', () async {
      final auto = backups(
        settings: const AutoBackupSettings(
          enabled: true,
          keep: BackupKeep.week,
        ),
      );
      for (var day = 0; day < 10; day++) {
        store.addTask(listId: 'home', title: 'day $day');
        await auto.runIfDue();
        now = now.add(const Duration(days: 1));
      }
      // Ten days written; those more than a week older than the last
      // deleted, the one exactly a week old kept.
      expect(folder.files, hasLength(8));

      // Nothing changes for a month: the newest stays.
      now = now.add(const Duration(days: 30));
      await auto.runIfDue();
      expect(folder.files, hasLength(1));
    });

    test('a restore saves the state before, then restores', () async {
      final auto = backups();
      await auto.runIfDue();
      final entry = auto.entries!.single;

      now = now.add(const Duration(minutes: 1));
      store.addTask(listId: 'home', title: 'since');
      final plan = auto.planRestore(await auto.read(entry));
      expect([for (final t in plan.tasksGone) t.title], ['since']);

      final before = await auto.restore(plan);
      expect(before.beforeRestore, isTrue);
      expect([for (final t in store.allTasks) t.title], ['a']);
      // The state before holds the task that went, so it can come back.
      final undo = auto.planRestore(await auto.read(before));
      expect([for (final t in undo.tasksBack) t.title], ['since']);
    });

    test(
      'a restore changes nothing when the state before cannot be saved',
      () async {
        final auto = backups();
        await auto.runIfDue();
        final contents = await auto.read(auto.entries!.single);
        store.addTask(listId: 'home', title: 'since');
        folder.fail = true;
        await expectLater(
          auto.restore(auto.planRestore(contents)),
          throwsA(isA<BackupFolderException>()),
        );
        expect(store.allTasks, hasLength(2));
      },
    );

    test('a backup holds the saved places, and the same tasks give the same '
        'text whenever written', () async {
      final places = SavedPlacesController([
        const SavedPlace(id: 'p', name: 'Gym', latitude: 1, longitude: 2),
      ]);
      final auto = AutoBackup(
        store: store,
        places: places,
        folderFor: (_) => folder,
        settings: const AutoBackupSettings(enabled: true),
        clock: () => now,
      );
      await auto.runIfDue();
      final contents = parseBackup(folder.files.values.single);
      expect(contents.places!.single.name, 'Gym');

      final later = exportBackup(
        store,
        now: now.add(const Duration(days: 3)),
        places: places.places,
      );
      expect(
        backupWithoutTime(later),
        backupWithoutTime(folder.files.values.single),
      );
    });
  });

  test('settings are stored and read back; damaged ones mean off', () {
    const settings = AutoBackupSettings(
      enabled: true,
      every: BackupEvery.hourly,
      keep: BackupKeep.year,
      folder: r'D:\Backups',
    );
    expect(AutoBackupSettings.decode(settings.encode()), settings);
    expect(AutoBackupSettings.decode(null), const AutoBackupSettings());
    expect(AutoBackupSettings.decode('[1, 2]'), const AutoBackupSettings());
    expect(
      AutoBackupSettings.decode('{"enabled": true, "every": "yearly"}'),
      const AutoBackupSettings(enabled: true),
    );
  });
}
