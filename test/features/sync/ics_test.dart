import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/sync/ics/ics.dart';
import 'package:todo_app/features/sync/ics/vtodo.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

/// A task as the Nextcloud Tasks app writes it, with properties this app
/// does not know.
const _nextcloudTodo =
    'BEGIN:VCALENDAR\r\n'
    'VERSION:2.0\r\n'
    'PRODID:-//Nextcloud Tasks v0.16.1\r\n'
    'BEGIN:VTODO\r\n'
    'UID:a1b2c3\r\n'
    'CREATED:20261201T080000Z\r\n'
    'LAST-MODIFIED:20261202T090000Z\r\n'
    'DTSTAMP:20261202T090000Z\r\n'
    'SUMMARY:Steuer\\, Belege\\; Ordner\r\n'
    'DESCRIPTION:Zeile 1\\nZeile 2\r\n'
    'DUE;TZID=Europe/Berlin:20261215T170000\r\n'
    'PRIORITY:1\r\n'
    'RELATED-TO;RELTYPE=PARENT:p9\r\n'
    'RELATED-TO;RELTYPE=SIBLING:s4\r\n'
    'X-APPLE-SORT-ORDER:2048\r\n'
    'CATEGORIES:Büro,Finanzen\r\n'
    'X-CUSTOM;X-NOTE="a;b:c":kept\r\n'
    'BEGIN:VALARM\r\n'
    'ACTION:DISPLAY\r\n'
    'TRIGGER;RELATED=END:-PT1H\r\n'
    'END:VALARM\r\n'
    'END:VTODO\r\n'
    'END:VCALENDAR\r\n';

/// America/New_York as calendars define it, and a task due there.
String _newYork(String due) =>
    'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Other//EN\r\n'
    'BEGIN:VTIMEZONE\r\nTZID:America/New_York\r\n'
    'BEGIN:DAYLIGHT\r\nTZOFFSETFROM:-0500\r\nTZOFFSETTO:-0400\r\n'
    'DTSTART:19700308T020000\r\nRRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=2SU\r\n'
    'END:DAYLIGHT\r\n'
    'BEGIN:STANDARD\r\nTZOFFSETFROM:-0400\r\nTZOFFSETTO:-0500\r\n'
    'DTSTART:19701101T020000\r\nRRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU\r\n'
    'END:STANDARD\r\nEND:VTIMEZONE\r\n'
    'BEGIN:VTODO\r\nUID:ny\r\nDTSTAMP:20261201T080000Z\r\nSUMMARY:Call\r\n'
    'DUE;TZID=America/New_York:$due\r\nEND:VTODO\r\nEND:VCALENDAR\r\n';

/// Central Europe as Outlook names and defines it.
final _outlookBerlin = IcsComponent.parse(
  'BEGIN:VTIMEZONE\r\nTZID:W. Europe Standard Time\r\n'
  'BEGIN:STANDARD\r\nDTSTART:16010101T030000\r\nTZOFFSETFROM:+0200\r\n'
  'TZOFFSETTO:+0100\r\nRRULE:FREQ=YEARLY;INTERVAL=1;BYDAY=-1SU;BYMONTH=10\r\n'
  'END:STANDARD\r\n'
  'BEGIN:DAYLIGHT\r\nDTSTART:16010101T020000\r\nTZOFFSETFROM:+0100\r\n'
  'TZOFFSETTO:+0200\r\nRRULE:FREQ=YEARLY;INTERVAL=1;BYDAY=-1SU;BYMONTH=3\r\n'
  'END:DAYLIGHT\r\nEND:VTIMEZONE\r\n',
);

void main() {
  group('time zones', () {
    test('a due time in a zone the calendar defines is that moment here', () {
      final winter = taskFromIcs(_newYork('20261215T170000'), listId: 'l')!;
      expect(
        winter.dueAt!.isAtSameMomentAs(DateTime.utc(2026, 12, 15, 22)),
        isTrue,
      );
      final summer = taskFromIcs(_newYork('20260715T170000'), listId: 'l')!;
      expect(
        summer.dueAt!.isAtSameMomentAs(DateTime.utc(2026, 7, 15, 21)),
        isTrue,
      );
    });

    test('a zone with rules out of range still lets the task be read and '
        'written', () {
      for (final rule in [
        'BYMONTH=4000000;BYDAY=2SU',
        'BYMONTH=3;BYMONTHDAY=99999999',
        'BYMONTH=0;BYMONTHDAY=-40',
      ]) {
        final ics = _newYork(
          '20261215T170000',
        ).replaceFirst('BYMONTH=3;BYDAY=2SU', rule);
        final task = taskFromIcs(ics, listId: 'l');
        expect(task?.title, 'Call', reason: rule);
        expect(
          writeTaskIcs(
            task!.copyWith(title: 'Call back'),
            base: ics,
            now: DateTime.utc(2026, 12, 9),
          ),
          contains('SUMMARY:Call back'),
          reason: rule,
        );
      }
    });

    test('daylight saving begins and ends on the days the rules name', () {
      Duration? at(int month, int day, int hour) =>
          offsetIn(_outlookBerlin, DateTime.utc(2026, month, day, hour, 30));
      expect(at(1, 15, 12), const Duration(hours: 1));
      // The last Sundays of March and October 2026.
      expect(at(3, 29, 1), const Duration(hours: 1));
      expect(at(3, 29, 3), const Duration(hours: 2));
      expect(at(7, 1, 12), const Duration(hours: 2));
      expect(at(10, 25, 1), const Duration(hours: 2));
      expect(at(10, 25, 3), const Duration(hours: 1));
    });

    test('a time written back unchanged keeps its zone', () {
      final ics = _newYork('20261215T170000');
      final task = taskFromIcs(ics, listId: 'l')!;
      final written = writeTaskIcs(
        task.copyWith(title: 'Call back'),
        base: ics,
        now: DateTime.utc(2026, 12, 2),
      );
      expect(written, contains('DUE;TZID=America/New_York:20261215T170000'));
    });
  });

  group("another app's start date", () {
    String todo(String start, String due) =>
        'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Other//EN\r\n'
        'BEGIN:VTODO\r\nUID:s1\r\nDTSTAMP:20261201T080000Z\r\n'
        'SUMMARY:Plan\r\nDTSTART;VALUE=DATE:$start\r\n'
        'DUE;VALUE=DATE:$due\r\nEND:VTODO\r\nEND:VCALENDAR\r\n';

    String startOf(String ics) =>
        IcsComponent.parse(ics).components.single.property('DTSTART')!.value;

    test('becomes a time too when the due date gets one', () {
      final ics = todo('20261201', '20261215');
      final task = taskFromIcs(ics, listId: 'l')!;
      final written = writeTaskIcs(
        task.copyWith(dueTime: const DayTime(10, 0)),
        base: ics,
        now: DateTime.utc(2026, 12, 2),
      );
      final todoOut = IcsComponent.parse(written).components.single;
      expect(startOf(written), todoOut.property('DUE')!.value);
      expect(startOf(written), contains('T'));
    });

    test('moves with a due date put before it, and stays otherwise', () {
      final ics = todo('20261210', '20261215');
      final task = taskFromIcs(ics, listId: 'l')!;
      final earlier = writeTaskIcs(
        task.copyWith(dueDate: DateTime(2026, 12, 5)),
        base: ics,
        now: DateTime.utc(2026, 12, 2),
      );
      expect(startOf(earlier), '20261205');
      final later = writeTaskIcs(
        task.copyWith(dueDate: DateTime(2026, 12, 20)),
        base: ics,
        now: DateTime.utc(2026, 12, 2),
      );
      expect(startOf(later), '20261210');
    });
  });

  group('iCalendar text', () {
    test('writes back exactly what it read', () {
      expect(IcsComponent.parse(_nextcloudTodo).write(), _nextcloudTodo);
    });

    test('folds long lines at 75 octets without splitting a character', () {
      final todo = IcsComponent('VTODO')
        ..setText('SUMMARY', 'Überweisung für März ' * 8);
      final text = todo.write();
      for (final line in text.split('\r\n')) {
        expect(utf8.encode(line).length, lessThanOrEqualTo(75));
      }
      final read = IcsComponent.parse(text);
      expect(read.property('SUMMARY')!.text, 'Überweisung für März ' * 8);
    });

    test('a big inline file is read in moments', () {
      // About 4 MB folded into 75-octet lines took 46 s when each piece was
      // added to a string.
      final todo = IcsComponent('VTODO')
        ..properties.add(
          IcsProperty('ATTACH', 'A' * (4 << 20), {'VALUE': 'BINARY'}),
        );
      final text = (IcsComponent('VCALENDAR')..components.add(todo)).write();
      final watch = Stopwatch()..start();
      final read = IcsComponent.parse(text);
      expect(read.components.single.property('ATTACH')!.value.length, 4 << 20);
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('escapes and unescapes text values', () {
      const text = 'a, b; c\\d\nnext';
      expect(unescapeText(escapeText(text)), text);
      expect(escapeText(text), r'a\, b\; c\\d\nnext');
    });

    test('reads quoted parameters containing separators', () {
      final todo = mainTodo(IcsComponent.parse(_nextcloudTodo))!;
      final custom = todo.property('X-CUSTOM')!;
      expect(custom.param('X-NOTE'), 'a;b:c');
      expect(custom.value, 'kept');
    });

    test('rejects text without a complete component', () {
      expect(
        () => IcsComponent.parse('BEGIN:VCALENDAR\r\nVERSION:2.0\r\n'),
        throwsFormatException,
      );
    });
  });

  group('VTODO mapping', () {
    test('reads the fields this app shows', () {
      final task = taskFromIcs(_nextcloudTodo, listId: 'l1')!;
      expect(task.id, 'a1b2c3');
      expect(task.listId, 'l1');
      expect(task.title, 'Steuer, Belege; Ordner');
      expect(task.notes, 'Zeile 1\nZeile 2');
      expect(task.dueDate, DateTime(2026, 12, 15));
      // A TZID the calendar does not define is read as local time.
      expect(task.dueTime, const DayTime(17, 0));
      expect(task.priority, 1);
      expect(task.flagged, isTrue);
      expect(task.parentId, 'p9');
      expect(task.sortOrder, 2048);
      expect(task.completedAt, isNull);
    });

    test('reads completion from STATUS when COMPLETED is missing', () {
      final ics = _nextcloudTodo.replaceFirst(
        'PRIORITY:1\r\n',
        'STATUS:COMPLETED\r\n',
      );
      final task = taskFromIcs(ics, listId: 'l1')!;
      expect(task.completedAt, DateTime.utc(2026, 12, 2, 9).toLocal());
    });

    test('ignores resources without a task', () {
      const event =
          'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:e1\r\nEND:VEVENT\r\n'
          'END:VCALENDAR\r\n';
      expect(taskFromIcs(event, listId: 'l1'), isNull);
      expect(taskFromIcs('not a calendar', listId: 'l1'), isNull);
    });

    test('without X-APPLE-SORT-ORDER, orders by creation like Nextcloud '
        'Tasks', () {
      final ics = _nextcloudTodo.replaceFirst(
        'X-APPLE-SORT-ORDER:2048\r\n',
        '',
      );
      final task = taskFromIcs(ics, listId: 'l1')!;
      expect(
        task.sortOrder,
        DateTime.utc(2026, 12, 1, 8).difference(DateTime.utc(2001)).inSeconds,
      );
    });

    test('a new task gets a complete VTODO', () {
      final ics = writeTaskIcs(
        Task(
          id: 'n1',
          listId: 'l1',
          title: 'Milch',
          sortOrder: 1024,
          dueDate: DateTime(2026, 12, 24),
        ),
        now: DateTime.utc(2026, 12, 9, 12),
      );
      final todo = mainTodo(IcsComponent.parse(ics))!;
      expect(todo.property('UID')!.text, 'n1');
      expect(todo.property('SUMMARY')!.text, 'Milch');
      expect(todo.property('STATUS')!.value, 'NEEDS-ACTION');
      expect(todo.property('DUE')!.value, '20261224');
      expect(todo.property('DUE')!.param('VALUE'), 'DATE');
      expect(todo.property('DTSTAMP')!.value, '20261209T120000Z');
      expect(taskFromIcs(ics, listId: 'l1')!.title, 'Milch');
    });

    test('a due time is written in UTC and read back in local time', () {
      final task = Task(
        id: 't1',
        listId: 'l1',
        title: 'Zahnarzt',
        sortOrder: 0,
        dueDate: DateTime(2026, 12, 15),
        dueTime: const DayTime(9, 30),
      );
      final ics = writeTaskIcs(task, now: DateTime.utc(2026, 12, 9));
      final due = mainTodo(IcsComponent.parse(ics))!.property('DUE')!;
      expect(due.value, formatUtc(DateTime(2026, 12, 15, 9, 30)));
      expect(due.param('VALUE'), isNull);
      expect(taskFromIcs(ics, listId: 'l1'), task);

      // Taking the time away writes a plain date again.
      final dateOnly = writeTaskIcs(
        task.copyWith(dueTime: null),
        base: ics,
        now: DateTime.utc(2026, 12, 10),
      );
      final plain = mainTodo(IcsComponent.parse(dateOnly))!.property('DUE')!;
      expect(plain.value, '20261215');
      expect(plain.param('VALUE'), 'DATE');
    });

    test('saving keeps everything this app did not change', () {
      final before = taskFromIcs(_nextcloudTodo, listId: 'l1')!;
      final ics = writeTaskIcs(
        before.copyWith(title: 'Steuer erledigen'),
        base: _nextcloudTodo,
        now: DateTime.utc(2026, 12, 9),
      );
      final todo = mainTodo(IcsComponent.parse(ics))!;
      expect(todo.property('SUMMARY')!.text, 'Steuer erledigen');
      // The due time was not edited, so it keeps its zone.
      expect(todo.property('DUE')!.value, '20261215T170000');
      expect(todo.property('DUE')!.param('TZID'), 'Europe/Berlin');
      expect(todo.property('CATEGORIES')!.value, 'Büro,Finanzen');
      expect(todo.property('X-CUSTOM')!.param('X-NOTE'), 'a;b:c');
      expect(todo.component('VALARM')!.property('TRIGGER')!.value, '-PT1H');
      expect(todo.property('PRODID'), isNull);
      expect(
        IcsComponent.parse(ics).property('PRODID')!.value,
        contains('Nextcloud'),
      );
    });

    test('completing and reopening rewrites the status properties', () {
      final open = taskFromIcs(_nextcloudTodo, listId: 'l1')!;
      final doneIcs = writeTaskIcs(
        open.copyWith(completedAt: DateTime.utc(2026, 12, 9, 10)),
        base: _nextcloudTodo,
        now: DateTime.utc(2026, 12, 9, 10),
      );
      var todo = mainTodo(IcsComponent.parse(doneIcs))!;
      expect(todo.property('STATUS')!.value, 'COMPLETED');
      expect(todo.property('COMPLETED')!.value, '20261209T100000Z');
      expect(todo.property('PERCENT-COMPLETE')!.value, '100');

      final reopenedIcs = writeTaskIcs(
        taskFromIcs(doneIcs, listId: 'l1')!.copyWith(completedAt: null),
        base: doneIcs,
        now: DateTime.utc(2026, 12, 9, 11),
      );
      todo = mainTodo(IcsComponent.parse(reopenedIcs))!;
      expect(todo.property('STATUS')!.value, 'NEEDS-ACTION');
      expect(todo.property('COMPLETED'), isNull);
      expect(todo.property('PERCENT-COMPLETE'), isNull);
    });

    test('moving to the top level drops only the parent relation', () {
      final task = taskFromIcs(_nextcloudTodo, listId: 'l1')!;
      final ics = writeTaskIcs(
        task.copyWith(parentId: null),
        base: _nextcloudTodo,
        now: DateTime.utc(2026, 12, 9),
      );
      final relations = mainTodo(IcsComponent.parse(ics))!.all('RELATED-TO');
      expect(relations.map((p) => p.value), ['s4']);
      expect(taskFromIcs(ics, listId: 'l1')!.parentId, isNull);
    });
  });
}
