// Runs against a local fake server over real HTTP, so no testWidgets in
// this file: its binding answers every HttpClient request with 400.
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/sync/dav_client.dart';
import 'package:todo_app/features/sync/ics/ics.dart';
import 'package:todo_app/features/sync/ics/vtodo.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:todo_app/features/sync/sync_engine.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

import '../../helpers/fake_caldav.dart';

String _todo(String uid, String summary, {String extra = ''}) =>
    'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Other//EN\r\n'
    'BEGIN:VTODO\r\nUID:$uid\r\nDTSTAMP:20261201T080000Z\r\n'
    'SUMMARY:$summary\r\n${extra}END:VTODO\r\nEND:VCALENDAR\r\n';

void main() {
  late FakeCalDav server;
  late TaskDatabase db;
  late TaskPersistence persistence;
  late TaskStore store;

  setUp(() async {
    server = await FakeCalDav.start();
    db = TaskDatabase(NativeDatabase.memory());
    persistence = await TaskPersistence.open(db);
    store = persistence.createStore();
  });

  tearDown(() async {
    await persistence.flush();
    await db.close();
    await server.close();
  });

  Future<SyncReport> sync({
    NextcloudAccount? account,
    bool Function()? stopped,
  }) async {
    final dav = DavClient(account ?? server.account);
    try {
      return await SyncEngine(
        local: persistence,
        dav: dav,
        clock: () => DateTime.utc(2026, 12, 9, 12),
        stopped: stopped,
      ).sync();
    } finally {
      dav.close();
    }
  }

  /// The task with [uid] as the server has it.
  Task? serverTask(String uid) {
    for (final ics in server.allResources.values) {
      final task = taskFromIcs(ics, listId: '');
      if (task?.id == uid) return task;
    }
    return null;
  }

  String hrefOf(String uid) => server.allResources.entries
      .firstWhere((e) => taskFromIcs(e.value, listId: '')?.id == uid)
      .key;

  /// Saves a change to [uid] as another client would.
  void editOnServer(String uid, Task Function(Task) change) {
    final href = hrefOf(uid);
    final calendar = href.substring(0, href.lastIndexOf('/') + 1);
    final ics = server.allResources[href]!;
    final edited = writeTaskIcs(
      change(taskFromIcs(ics, listId: '')!),
      base: ics,
      now: DateTime.utc(2026, 12, 9, 11),
    );
    server.putResource(calendar, href.substring(calendar.length), edited);
  }

  test('the calendar home is looked up once per process', () async {
    store.addList(name: 'Privat');
    await sync();
    expect(
      server.requests,
      contains('PROPFIND /remote.php/dav/principals/users/anna/'),
    );
    server.requests.clear();
    await sync();
    expect(server.requests.where((r) => r.contains('/principals/')), isEmpty);
    expect(server.requests, isNot(contains('PROPFIND /remote.php/dav/')));
  });

  test('the first sync uploads lists and tasks, the next one sends '
      'nothing', () async {
    final list = store.addList(name: 'Einkaufen', color: ListColor.green);
    final milk = store.addTask(listId: list.id, title: 'Milch');
    store.addTask(listId: list.id, title: 'Hafer', parentId: milk.id);

    final first = await sync();
    expect(first.pushed, 2);
    final calendar = server.calendars.values.single;
    expect(calendar.name, 'Einkaufen');
    expect(calendar.color, '#34C759');
    expect(serverTask(milk.id)!.title, 'Milch');
    expect(
      server.allResources.values.where((ics) => ics.contains('RELATED-TO')),
      hasLength(1),
    );

    server.requests.clear();
    final second = await sync();
    expect(second.pushed + second.pulled, 0);
    expect(server.requests.where((r) => r.startsWith('PUT')), isEmpty);
  });

  test('calendars with tasks become lists; events and event-only '
      'calendars stay out', () async {
    final personal = server.addCalendar(
      'personal',
      'Persönlich',
      color: '#E0264BFF',
    );
    server.putResource(personal, 't1.ics', _todo('t1', 'Zahnarzt'));
    server.putResource(
      personal,
      'e1.ics',
      'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:e1\r\nEND:VEVENT\r\n'
          'END:VCALENDAR\r\n',
    );
    server.addCalendar('birthdays', 'Geburtstage', components: {'VEVENT'});

    final report = await sync();
    expect(report.pulled, 1);
    expect(store.lists.map((l) => l.name), ['Persönlich']);
    expect(store.lists.single.color, ListColor.pink);
    expect(store.tasksOf(store.lists.single.id).single.title, 'Zahnarzt');
  });

  test('an unchanged calendar is not listed again', () async {
    final personal = server.addCalendar('personal', 'Persönlich');
    server.putResource(personal, 't1.ics', _todo('t1', 'Zahnarzt'));
    await sync();

    server.requests.clear();
    await sync();
    expect(server.requests.where((r) => r.startsWith('REPORT')), isEmpty);
  });

  test('edits to different fields on both sides are combined', () async {
    final list = store.addList(name: 'Privat');
    final task = store.addTask(listId: list.id, title: 'Steuer');
    await sync();

    editOnServer(task.id, (t) => t.copyWith(dueDate: DateTime(2026, 12, 31)));
    store.renameTask(task.id, 'Steuererklärung');
    await sync();

    final here = store.taskById(task.id)!;
    expect(here.title, 'Steuererklärung');
    expect(here.dueDate, DateTime(2026, 12, 31));
    final there = serverTask(task.id)!;
    expect(there.title, 'Steuererklärung');
    expect(there.dueDate, DateTime(2026, 12, 31));
  });

  test('the same field changed on both sides keeps the local edit', () async {
    final list = store.addList(name: 'Privat');
    final task = store.addTask(listId: list.id, title: 'Steuer');
    await sync();

    editOnServer(task.id, (t) => t.copyWith(title: 'Von dort'));
    store.renameTask(task.id, 'Von hier');
    await sync();

    expect(store.taskById(task.id)!.title, 'Von hier');
    expect(serverTask(task.id)!.title, 'Von hier');
  });

  test('properties other apps wrote survive an edit here', () async {
    final personal = server.addCalendar('personal', 'Persönlich');
    server.putResource(
      personal,
      't1.ics',
      _todo(
        't1',
        'Zahnarzt',
        extra:
            'CATEGORIES:Gesundheit\r\nBEGIN:VALARM\r\nACTION:DISPLAY\r\n'
            'TRIGGER:-PT1H\r\nEND:VALARM\r\n',
      ),
    );
    await sync();

    store.renameTask('t1', 'Zahnarzt anrufen');
    await sync();

    final ics = server.allResources['${personal}t1.ics']!;
    final todo = mainTodo(IcsComponent.parse(ics))!;
    expect(todo.property('SUMMARY')!.text, 'Zahnarzt anrufen');
    expect(todo.property('CATEGORIES')!.value, 'Gesundheit');
    expect(todo.component('VALARM'), isNotNull);
  });

  test('a conflicting upload is merged and sent again', () async {
    final list = store.addList(name: 'Privat');
    final task = store.addTask(listId: list.id, title: 'Steuer');
    await sync();

    store.renameTask(task.id, 'Steuer 2026');
    server.conflictsBeforePut = 1;
    await sync();

    expect(serverTask(task.id)!.title, 'Steuer 2026');
    expect(persistence.taskDirty(task.id), 0);
  });

  test('deletions go both ways', () async {
    final list = store.addList(name: 'Privat');
    final here = store.addTask(listId: list.id, title: 'Hier löschen');
    final there = store.addTask(listId: list.id, title: 'Dort löschen');
    await sync();

    store.deleteTask(here.id);
    server.deleteResource(hrefOf(there.id));
    final report = await sync();

    expect(report.deleted, 1);
    expect(serverTask(here.id), isNull);
    expect(store.taskById(there.id), isNull);
    final rows = await db.select(db.taskRecords).get();
    expect(rows, isEmpty);
  });

  test('a task deleted elsewhere while edited here comes back', () async {
    final list = store.addList(name: 'Privat');
    final task = store.addTask(listId: list.id, title: 'Wichtig');
    await sync();

    server.deleteResource(hrefOf(task.id));
    store.renameTask(task.id, 'Sehr wichtig');
    await sync();

    expect(store.taskById(task.id)!.title, 'Sehr wichtig');
    expect(serverTask(task.id)!.title, 'Sehr wichtig');
  });

  test('moving a task to another list moves it to that calendar', () async {
    final home = store.addList(name: 'Privat');
    final work = store.addList(name: 'Arbeit');
    final task = store.addTask(listId: home.id, title: 'Bericht');
    await sync();
    final before = hrefOf(task.id);

    store.moveTask(task.id, listId: work.id);
    await sync();

    final after = hrefOf(task.id);
    expect(after, isNot(before));
    expect(server.allResources.containsKey(before), isFalse);
    final workCalendar = server.calendars.entries
        .firstWhere((e) => e.value.name == 'Arbeit')
        .key;
    expect(after, startsWith(workCalendar));
  });

  String calendarNamed(String name) =>
      server.calendars.entries.firstWhere((e) => e.value.name == name).key;

  /// Hrefs of every copy of [uid] on the server.
  List<String> copiesOf(String uid) => [
    for (final MapEntry(:key, :value) in server.allResources.entries)
      if (taskFromIcs(value, listId: '')?.id == uid) key,
  ];

  Future<void> restart() async {
    await persistence.flush();
    persistence = await TaskPersistence.open(db);
    store = persistence.createStore();
  }

  test('a move made elsewhere stays, with an edit made here meanwhile, and '
      'leaves no copy behind', () async {
    final home = store.addList(name: 'Privat');
    final work = store.addList(name: 'Arbeit');
    final task = store.addTask(listId: home.id, title: 'Bericht');
    await sync();
    // Another device moves it, while this one edits it.
    final old = hrefOf(task.id);
    final name = old.substring(old.lastIndexOf('/') + 1);
    server.putResource(
      calendarNamed('Arbeit'),
      name,
      server.allResources[old]!,
    );
    server.deleteResource(old);
    store.updateTask(task.id, notes: 'mit Zahlen');

    // "Privat" is read first, where the task is missing now.
    await sync();
    await sync();

    expect(store.taskById(task.id)!.listId, work.id);
    expect(copiesOf(task.id), [startsWith(calendarNamed('Arbeit'))]);
    expect(serverTask(task.id)!.notes, 'mit Zahlen');
  });

  test('a run stopped before the new list is read leaves a move made '
      'elsewhere alone', () async {
    final home = store.addList(name: 'Privat');
    final work = store.addList(name: 'Arbeit');
    final task = store.addTask(listId: home.id, title: 'Bericht');
    await sync();
    final old = hrefOf(task.id);
    final name = old.substring(old.lastIndexOf('/') + 1);
    server.putResource(
      calendarNamed('Arbeit'),
      name,
      server.allResources[old]!,
    );
    server.deleteResource(old);
    store.updateTask(task.id, notes: 'mit Zahlen');

    // Stopped after "Privat", where the task is missing, before "Arbeit",
    // where it is now: no sign yet that it was deleted.
    var lists = 0;
    await expectLater(
      sync(stopped: () => ++lists > 1),
      throwsA(isA<SyncIncomplete>()),
    );
    expect(store.taskById(task.id)!.notes, 'mit Zahlen');
    expect(copiesOf(task.id), [startsWith(calendarNamed('Arbeit'))]);

    await sync();
    await sync();

    expect(store.taskById(task.id)!.listId, work.id);
    expect(copiesOf(task.id), [startsWith(calendarNamed('Arbeit'))]);
    expect(serverTask(task.id)!.notes, 'mit Zahlen');
  });

  test('a move out of a calendar that refuses deletions stays, and syncs '
      'without failing', () async {
    final home = store.addList(name: 'Privat');
    final work = store.addList(name: 'Arbeit');
    final task = store.addTask(listId: home.id, title: 'Bericht');
    await sync();
    server.refusingDeletes.add(calendarNamed('Privat'));

    store.moveTask(task.id, listId: work.id);
    await sync();
    await restart();
    await sync();

    expect(store.taskById(task.id)!.listId, work.id);
    expect(copiesOf(task.id), hasLength(2));

    // Allowed again later: the old copy goes then.
    server.refusingDeletes.clear();
    await sync();
    expect(copiesOf(task.id), [startsWith(calendarNamed('Arbeit'))]);
  });

  test('a move whose old copy could not be deleted is finished by a later '
      'run, not undone', () async {
    final home = store.addList(name: 'Privat');
    final work = store.addList(name: 'Arbeit');
    final task = store.addTask(listId: home.id, title: 'Bericht');
    await sync();

    store.moveTask(task.id, listId: work.id);
    server.failingDeletes = 1;
    await expectLater(sync(), throwsA(isA<SyncIncomplete>()));
    expect(copiesOf(task.id), hasLength(2));

    // The old copy is changed elsewhere meanwhile: that change comes along.
    final old = copiesOf(
      task.id,
    ).firstWhere((h) => h.startsWith(calendarNamed('Privat')));
    server.putResource(
      calendarNamed('Privat'),
      old.substring(old.lastIndexOf('/') + 1),
      writeTaskIcs(
        taskFromIcs(
          server.allResources[old]!,
          listId: '',
        )!.copyWith(title: 'Bericht 2026'),
        base: server.allResources[old]!,
        now: DateTime.utc(2026, 12, 9, 11),
      ),
    );
    await restart();
    await sync();
    await sync();

    expect(store.taskById(task.id)!.listId, work.id);
    expect(store.taskById(task.id)!.title, 'Bericht 2026');
    expect(copiesOf(task.id), [startsWith(calendarNamed('Arbeit'))]);
    expect(serverTask(task.id)!.title, 'Bericht 2026');
  });

  test('a task whose UID is no file name is not doubled by an upload '
      'whose answer was lost', () async {
    final home = store.addList(name: 'Privat');
    final work = store.addList(name: 'Arbeit');
    await sync();
    // As another client may name a task.
    server.putResource(
      calendarNamed('Privat'),
      'odd.ics',
      writeTaskIcs(
        const Task(id: 'a/b c', listId: '', title: 'Seltsam', sortOrder: 0),
        now: DateTime.utc(2026, 12, 9, 11),
      ),
    );
    await sync();
    expect(store.taskById('a/b c')?.listId, home.id);

    store.moveTask('a/b c', listId: work.id);
    server.unansweredPuts = 1;
    await expectLater(sync(), throwsA(isA<DavException>()));
    // The next run does not get to read the copy that went up.
    final sent = copiesOf(
      'a/b c',
    ).firstWhere((h) => h.startsWith(calendarNamed('Arbeit')));
    server.leftOutOfMultiget.add(sent);
    await sync().catchError((Object _) => SyncReport());
    server.leftOutOfMultiget.clear();
    await sync();

    expect(copiesOf('a/b c'), [sent]);
  });

  test('a task under a name that is no UTF-8 does not stop the sync', () async {
    final list = store.addList(name: 'Privat');
    await sync();
    server.putResource(
      calendarNamed('Privat'),
      '%FF.ics',
      writeTaskIcs(
        const Task(id: 'odd', listId: '', title: 'Seltsam', sortOrder: 0),
        now: DateTime.utc(2026, 12, 9, 11),
      ),
    );
    await sync();
    expect(store.taskById('odd')?.title, 'Seltsam');
    expect(store.taskById('odd')?.listId, list.id);
  });

  test('a change to the old copy of a moved task comes along, without '
      'undoing what changed at its new place', () async {
    final home = store.addList(name: 'Privat');
    final work = store.addList(name: 'Arbeit');
    final task = store.addTask(listId: home.id, title: 'Bericht');
    await sync();
    server.refusingDeletes.add(calendarNamed('Privat'));
    store.moveTask(task.id, listId: work.id);
    await sync();

    // Another device renames the task where it is now ...
    final now = copiesOf(
      task.id,
    ).firstWhere((h) => h.startsWith(calendarNamed('Arbeit')));
    server.putResource(
      calendarNamed('Arbeit'),
      now.substring(now.lastIndexOf('/') + 1),
      writeTaskIcs(
        taskFromIcs(
          server.allResources[now]!,
          listId: '',
        )!.copyWith(title: 'Bericht 2026'),
        base: server.allResources[now]!,
        now: DateTime.utc(2026, 12, 9, 11),
      ),
    );
    await sync();
    expect(store.taskById(task.id)!.title, 'Bericht 2026');

    // ... and a third one, not knowing of the move, notes something in
    // the copy left behind.
    final old = copiesOf(
      task.id,
    ).firstWhere((h) => h.startsWith(calendarNamed('Privat')));
    server.putResource(
      calendarNamed('Privat'),
      old.substring(old.lastIndexOf('/') + 1),
      writeTaskIcs(
        taskFromIcs(
          server.allResources[old]!,
          listId: '',
        )!.copyWith(notes: 'mit Zahlen'),
        base: server.allResources[old]!,
        now: DateTime.utc(2026, 12, 9, 12),
      ),
    );
    await restart();
    await sync();

    expect(store.taskById(task.id)!.title, 'Bericht 2026');
    expect(store.taskById(task.id)!.notes, 'mit Zahlen');
    final there = taskFromIcs(server.allResources[now]!, listId: '')!;
    expect(there.title, 'Bericht 2026');
    expect(there.notes, 'mit Zahlen');
  });

  test('a task deleted while its first upload was under way goes from the '
      'server too, also after a restart', () async {
    final list = store.addList(name: 'Privat');
    await sync();
    final task = store.addTask(listId: list.id, title: 'Kurz');
    server.beforeAnswer = (request) {
      if (request.startsWith('PUT') && store.taskById(task.id) != null) {
        store.deleteTask(task.id);
      }
    };
    await sync();
    server.beforeAnswer = null;
    expect(copiesOf(task.id), hasLength(1));

    await restart();
    await sync();
    expect(copiesOf(task.id), isEmpty);
    expect(store.taskById(task.id), isNull);
  });

  test('a list deleted while its calendar was being made is deleted on the '
      'server too', () async {
    final list = store.addList(name: 'Kurz');
    server.beforeAnswer = (request) {
      if (request.startsWith('MKCALENDAR') && store.listById(list.id) != null) {
        store.deleteList(list.id);
      }
    };
    await sync();
    server.beforeAnswer = null;
    await restart();
    await sync();
    expect(server.calendars.values.where((c) => c.name == 'Kurz'), isEmpty);
    expect(store.lists.where((l) => l.name == 'Kurz'), isEmpty);
  });

  test(
    'a task the server left out of its answer is asked for next time',
    () async {
      store.addList(name: 'Privat');
      await sync();
      final href = server.putResource(
        calendarNamed('Privat'),
        'from-elsewhere.ics',
        _todo('from-elsewhere', 'Neu'),
      );
      server.leftOutOfMultiget.add(href);
      await sync();
      expect(store.taskById('from-elsewhere'), isNull);

      server.leftOutOfMultiget.clear();
      await sync();
      expect(store.taskById('from-elsewhere')?.title, 'Neu');
    },
  );

  test('a time in a zone of its own, taken as local before, is read again '
      'once, and nothing goes up for it', () async {
    final calendar = server.addCalendar(
      'tasks',
      'Privat',
      components: {'VTODO'},
    );
    server.putResource(
      calendar,
      'ny.ics',
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Other//EN\r\n'
          'BEGIN:VTIMEZONE\r\nTZID:America/New_York\r\n'
          'BEGIN:STANDARD\r\nTZOFFSETFROM:-0400\r\nTZOFFSETTO:-0500\r\n'
          'DTSTART:19701101T020000\r\n'
          'RRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU\r\nEND:STANDARD\r\n'
          'BEGIN:DAYLIGHT\r\nTZOFFSETFROM:-0500\r\nTZOFFSETTO:-0400\r\n'
          'DTSTART:19700308T020000\r\n'
          'RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=2SU\r\nEND:DAYLIGHT\r\n'
          'END:VTIMEZONE\r\n'
          'BEGIN:VTODO\r\nUID:ny\r\nDTSTAMP:20261201T080000Z\r\n'
          'SUMMARY:Call\r\nDUE;TZID=America/New_York:20261215T170000\r\n'
          'END:VTODO\r\nEND:VCALENDAR\r\n',
    );
    await sync();
    // As 0.23.0 and older stored it: the clock time taken as local.
    await persistence.flush();
    await (db.update(db.taskRecords)..where((t) => t.id.equals('ny'))).write(
      const TaskRecordsCompanion(dueTime: Value(17 * 60)),
    );
    await (db.delete(
      db.settingRecords,
    )..where((s) => s.key.equals('sync.zonesReread'))).go();
    await restart();
    expect(store.taskById('ny')!.dueTime, const DayTime(17, 0));

    server.requests.clear();
    await sync();
    expect(
      store
          .taskById('ny')!
          .dueAt!
          .isAtSameMomentAs(DateTime.utc(2026, 12, 15, 22)),
      isTrue,
    );
    expect(server.requests.where((r) => r.startsWith('PUT')), isEmpty);
  });

  test('a list made here joins a calendar of the same name', () async {
    final shopping = server.addCalendar('einkaufen', 'Einkaufen');
    server.putResource(shopping, 'm.ics', _todo('m', 'Milch'));
    final list = store.addList(name: 'einkaufen', color: ListColor.green);
    store.addTask(listId: list.id, title: 'Brot');

    await sync();

    expect(server.calendars, hasLength(1));
    expect(server.calendars[shopping]!.resources, hasLength(2));
    expect(store.lists.single.name, 'Einkaufen');
    expect(
      store.tasksOf(list.id).map((t) => t.title),
      unorderedEquals(['Milch', 'Brot']),
    );
  });

  test('list renames and deletions reach the server, and back', () async {
    final keep = store.addList(name: 'Privat');
    final drop = store.addList(name: 'Alt');
    final other = server.addCalendar('other', 'Woanders');
    await sync();
    expect(store.lists, hasLength(3));

    store.renameList(keep.id, 'Zuhause');
    store.deleteList(drop.id);
    server.calendars.remove(other);
    await sync();

    expect(server.calendars.values.map((c) => c.name), ['Zuhause']);
    expect(store.lists.map((l) => l.name), ['Zuhause']);
    final rows = await db.select(db.listRecords).get();
    expect(rows.map((r) => r.name), ['Zuhause']);
  });

  test('deleting a list whose calendar also holds events deletes only the '
      'tasks', () async {
    final personal = server.addCalendar('personal', 'Persönlich');
    server.putResource(personal, 't1.ics', _todo('t1', 'Zahnarzt'));
    server.putResource(
      personal,
      'e1.ics',
      'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:e1\r\nEND:VEVENT\r\n'
          'END:VCALENDAR\r\n',
    );
    await sync();

    store.deleteList(store.lists.single.id);
    await sync();

    expect(server.calendars, contains(personal));
    expect(server.calendars[personal]!.resources.keys, ['${personal}e1.ics']);
    expect(store.lists, isEmpty);
    await sync();
    expect(store.lists, isEmpty);
  });

  test('a list deletion undone while it reaches the server is made '
      'again, with its tasks', () async {
    final list = store.addList(name: 'Alt');
    store.addTask(listId: list.id, title: 'Steuer');
    await sync();
    final deleted = store.deleteList(list.id)!;
    // The undo lands while the calendar is being deleted.
    server.beforeAnswer = (request) {
      if (request.startsWith('DELETE ')) store.restoreList(deleted);
    };
    await sync();
    server.beforeAnswer = null;
    expect(store.lists.single.name, 'Alt');

    await sync();
    expect(store.lists.single.name, 'Alt');
    expect(store.tasksOf(store.lists.single.id).single.title, 'Steuer');
    expect(server.calendars.values.single.name, 'Alt');
    expect(server.allResources, hasLength(1));
  });

  test('another account gets everything as new', () async {
    final list = store.addList(name: 'Privat');
    store.addTask(listId: list.id, title: 'Steuer');
    await sync();

    final second = await FakeCalDav.start();
    addTearDown(second.close);
    await sync(account: second.account);

    expect(second.calendars.values.single.name, 'Privat');
    expect(second.allResources, hasLength(1));
  });

  test('another account takes what its server has already, and sends what '
      'it lacks', () async {
    final list = store.addList(name: 'Privat');
    final tax = store.addTask(listId: list.id, title: 'Steuer');
    store.addTask(listId: list.id, title: 'Bericht');
    await sync();

    // A server that has the data already, changed since this device read
    // it, as after a move of the Nextcloud.
    final second = await FakeCalDav.start();
    addTearDown(second.close);
    final calendar = second.addCalendar('privat', 'Privat');
    second.putResource(calendar, '${tax.id}.ics', _todo(tax.id, 'Steuer 2026'));
    await sync(account: second.account);

    expect(store.taskById(tax.id)!.title, 'Steuer 2026');
    final titles = [
      for (final ics in second.allResources.values)
        taskFromIcs(ics, listId: '')!.title,
    ];
    expect(titles, unorderedEquals(['Steuer 2026', 'Bericht']));
  });

  test('the same account under another name or address keeps its sync '
      'data', () async {
    final list = store.addList(name: 'Privat');
    final task = store.addTask(listId: list.id, title: 'Steuer');
    await sync();
    editOnServer(task.id, (t) => t.copyWith(title: 'Steuer 2026'));

    // The server's id for the user, in other case: an account saved
    // before the app asked for that id was bound under its sign-in name.
    final account = server.account;
    await sync(
      account: NextcloudAccount(
        server: account.server,
        user: account.user,
        password: account.password,
        userId: account.user.toUpperCase(),
      ),
    );

    expect(store.taskById(task.id)!.title, 'Steuer 2026');
    expect(serverTask(task.id)!.title, 'Steuer 2026');
    expect(copiesOf(task.id), hasLength(1));
  });

  group('the same account', () {
    final account = NextcloudAccount(
      server: Uri.parse('https://cloud.example.com/nextcloud'),
      user: 'anna@example.com',
      password: 'x',
      userId: 'anna',
    );
    bool same(String bound) => SyncEngine.isSameSyncAccount(bound, account);

    test('is the same by either name, in any case, over http or https', () {
      expect(same('anna@https://cloud.example.com/nextcloud'), isTrue);
      expect(same('Anna@https://Cloud.example.com/nextcloud/'), isTrue);
      expect(
        same('anna@example.com@https://cloud.example.com/nextcloud'),
        isTrue,
      );
      expect(same('anna@http://cloud.example.com/nextcloud'), isTrue);
    });

    test('is another with another user, host, port or path', () {
      expect(same('bob@https://cloud.example.com/nextcloud'), isFalse);
      expect(same('anna@https://other.example.com/nextcloud'), isFalse);
      expect(same('anna@https://cloud.example.com:8443/nextcloud'), isFalse);
      expect(same('anna@https://cloud.example.com'), isFalse);
      expect(same('nonsense'), isFalse);
    });
  });

  test('wrong credentials stop the sync', () async {
    final account = server.account;
    await expectLater(
      sync(
        account: NextcloudAccount(
          server: account.server,
          user: account.user,
          password: 'wrong',
        ),
      ),
      throwsA(
        isA<DavException>().having(
          (e) => e.failure,
          'failure',
          SyncFailure.unauthorized,
        ),
      ),
    );
  });

  test('a closed server counts as offline', () async {
    final account = server.account;
    await server.close();
    await expectLater(
      sync(account: account),
      throwsA(
        isA<DavException>().having(
          (e) => e.failure,
          'failure',
          SyncFailure.offline,
        ),
      ),
    );
  });

  test('sync state survives a restart', () async {
    final list = store.addList(name: 'Privat');
    final task = store.addTask(listId: list.id, title: 'Steuer');
    await sync();
    await persistence.flush();

    persistence = await TaskPersistence.open(db);
    store = persistence.createStore();
    expect(persistence.taskDirty(task.id), 0);
    server.requests.clear();
    await sync();
    expect(server.requests.where((r) => r.startsWith('PUT')), isEmpty);
    expect(server.calendars, hasLength(1));
  });

  test('an edit made while an upload was under way is uploaded next time', () {
    final list = store.addList(name: 'Privat');
    final sent = store.addTask(listId: list.id, title: 'Alt');
    store.renameTask(sent.id, 'Neu');
    persistence.markTaskUploaded(sent, href: '/x.ics', etag: '"1"', ics: '');
    expect(persistence.taskDirty(sent.id), isNot(0));
  });
}
