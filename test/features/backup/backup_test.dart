import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/backup/backup.dart';
import 'package:todo_app/features/reminders/saved_places.dart';
import 'package:todo_app/features/tasks/data/sample_data.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

void main() {
  final now = DateTime(2026, 12, 10, 9);

  List<Task> allTasks(TaskStore store) =>
      [for (final list in store.lists) ...store.tasksOf(list.id)]
        ..sort((a, b) => a.id.compareTo(b.id));

  test('a backup restores every list and task into an empty app', () {
    final source = createSampleStore(clock: () => now);
    final first = source.tasksOf(source.lists.first.id).first;
    source.updateTask(first.id, dueTime: const DayTime(7, 45));
    source.setCompleted(first.id, true);

    final contents = parseBackup(exportBackup(source, now: now));
    final restored = TaskStore(
      lists: const [],
      tasks: const [],
      clock: () => now,
    );
    final added = importBackup(restored, contents);

    expect(added.lists, source.lists.length);
    expect(restored.lists, source.lists);
    expect(allTasks(restored), allTasks(source));
    expect(added.tasks, allTasks(source).length);
  });

  test('importing only adds: existing tasks keep their edits, nothing '
      'is removed, and a second import adds nothing', () {
    final store = createSampleStore(clock: () => now);
    final backup = exportBackup(store, now: now);
    final kept = store.tasksOf(store.lists.first.id).first;
    final removed = store.tasksOf(store.lists.first.id).last;
    store.updateTask(kept.id, title: 'Changed after the backup');
    store.deleteTask(removed.id);
    final extra = store.addTask(listId: store.lists.first.id, title: 'New');

    final added = importBackup(store, parseBackup(backup));
    expect(added.lists, 0);
    expect(store.taskById(removed.id), isNotNull);
    expect(store.taskById(kept.id)!.title, 'Changed after the backup');
    expect(store.taskById(extra.id), isNotNull);

    expect(importBackup(store, parseBackup(backup)), (lists: 0, tasks: 0));
  });

  test('links and places travel in a backup, local copies do not', () {
    final source = createSampleStore(clock: () => now);
    final task = source.tasksOf(source.lists.first.id).first;
    final link = Attachment(
      name: 'Receipt.pdf',
      url: Uri.parse('https://cloud.example.com/f/receipt.pdf'),
      mimeType: 'application/pdf',
      size: 12,
    );
    const place = TaskLocation(
      title: 'Office',
      latitude: 48.1,
      longitude: 11.5,
      trigger: LocationTrigger.leaving,
    );
    source.updateTask(
      task.id,
      attachments: [
        link,
        const Attachment(name: 'draft.txt', pendingPath: r'C:	mp\draft.txt'),
      ],
      location: place,
    );

    final restored = TaskStore(
      lists: const [],
      tasks: const [],
      clock: () => now,
    );
    importBackup(restored, parseBackup(exportBackup(source, now: now)));

    final copy = restored.taskById(task.id)!;
    expect(copy.attachments, [link]);
    expect(copy.location, place);
  });

  test('a backup brings only web links: no paths on this device, no '
      'file links, no names that lead elsewhere', () {
    final json = jsonEncode({
      'format': 'tasks-backup',
      'version': 1,
      'lists': [
        {'id': 'l1', 'name': 'Privat', 'color': 'green', 'icon': 'house'},
      ],
      'tasks': [
        {
          'id': 't1',
          'listId': 'l1',
          'title': 'Belege',
          'attachments': [
            {'name': 'calc.exe', 'url': 'file:///C:/Windows/System32/calc.exe'},
            {
              'name': 'a.png',
              'url': 'https://cloud.example.com/a.png',
              'pending': r'\\host\share\a.exe',
              'type': 'image/png',
            },
            {'name': r'..\..\Startup\x.bat', 'url': 'https://x.example/x'},
          ],
        },
      ],
    });
    final store = TaskStore(lists: const [], tasks: const [], clock: () => now);
    importBackup(store, parseBackup(json));
    expect(store.taskById('t1')!.attachments, [
      Attachment(
        name: 'a.png',
        url: Uri.parse('https://cloud.example.com/a.png'),
        mimeType: 'image/png',
      ),
      Attachment(name: 'x.bat', url: Uri.parse('https://x.example/x')),
    ]);
  });

  test('a task whose parent is missing becomes a top-level task', () {
    final json = jsonEncode({
      'format': 'tasks-backup',
      'version': 1,
      'lists': [
        {'id': 'l1', 'name': 'Privat', 'color': 'green', 'icon': 'house'},
      ],
      'tasks': [
        {'id': 't1', 'listId': 'l1', 'parentId': 'gone', 'title': 'Belege'},
        {'id': 't2', 'listId': 'nowhere', 'title': 'Skipped'},
      ],
    });
    final store = TaskStore(lists: const [], tasks: const [], clock: () => now);
    expect(importBackup(store, parseBackup(json)), (lists: 1, tasks: 1));
    expect(store.taskById('t1')!.parentId, isNull);
    expect(store.listById('l1')!.icon, ListIcon.house);
  });

  test('files that are no backup are refused', () {
    expect(() => parseBackup('not json'), throwsFormatException);
    expect(
      () => parseBackup('{"kind": "tasks#taskLists"}'),
      throwsFormatException,
    );
    expect(
      () => parseBackup('{"format": "tasks-backup", "version": 99}'),
      throwsA(isA<BackupTooNewException>()),
    );
    expect(
      () => parseBackup('{"format": "tasks-backup", "version": 1}'),
      throwsFormatException,
    );
  });

  test('a backup holds the saved places; an import adds the missing ones '
      'and leaves those of the same name', () {
    final store = createSampleStore(clock: () => now);
    final text = exportBackup(
      store,
      now: now,
      places: [
        SavedPlace(
          id: 'gym',
          name: 'Gym',
          latitude: 1,
          longitude: 2,
          modified: now.toUtc(),
        ),
        const SavedPlace(id: 'home', name: 'Home', latitude: 3, longitude: 4),
      ],
    );
    // Without the time of a change, which only the sync needs.
    expect(text, isNot(contains('modified')));
    final contents = parseBackup(text);
    expect([for (final p in contents.places!) p.name], ['Gym', 'Home']);
    expect(contents.exportedAt, now);

    final places = SavedPlacesController([
      const SavedPlace(id: 'other', name: 'Home', latitude: 9, longitude: 9),
    ]);
    importBackup(store, contents, places: places);
    expect(
      [for (final p in places.places) (p.id, p.latitude)],
      [('other', 9), ('gym', 1)],
    );
  });

  test('a backup from before places has none, which is not the same as an '
      'empty list', () {
    final store = createSampleStore(clock: () => now);
    expect(parseBackup(exportBackup(store, now: now)).places, isNull);
    expect(
      parseBackup(exportBackup(store, now: now, places: const [])).places,
      isEmpty,
    );
  });
}
