import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fsguard/fsguard.dart' show safeJoin;
import 'package:todo_app/features/sync/ics/ics.dart';
import 'package:todo_app/features/sync/ics/vtodo.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

/// A task as Apple Reminders and Nextcloud write it, trimmed.
const _foreign = '''
BEGIN:VCALENDAR
VERSION:2.0
PRODID:-//Apple Inc.//iOS 18//EN
BEGIN:VTODO
UID:abc
SUMMARY:Pick up parcel
ATTACH;FMTTYPE=application/pdf;FILENAME=/Receipt.pdf;SIZE=2048:https://cloud.example.com/remote.php/dav/files/anna/Tasks/Receipt.pdf
ATTACH;VALUE=BINARY;ENCODING=BASE64;FMTTYPE=text/plain:aGVsbG8=
BEGIN:VALARM
X-WR-ALARMUID:1
UID:1
TRIGGER;VALUE=DATE-TIME:19760401T005545Z
ACTION:DISPLAY
DESCRIPTION:Reminder
X-APPLE-PROXIMITY:ARRIVE
X-APPLE-STRUCTURED-LOCATION;VALUE=URI;X-APPLE-RADIUS=120;X-TITLE="Post Office, Main St":geo:52.52,13.405
END:VALARM
BEGIN:VALARM
TRIGGER:-PT15M
ACTION:DISPLAY
DESCRIPTION:Fifteen minutes before
END:VALARM
END:VTODO
END:VCALENDAR
''';

void main() {
  final now = DateTime.utc(2026, 12, 10, 12);

  test('reads linked files and a location from other apps', () {
    final task = taskFromIcs(_foreign, listId: 'l')!;
    expect(task.attachments, [
      Attachment(
        name: 'Receipt.pdf',
        url: Uri.parse(
          'https://cloud.example.com/remote.php/dav/files/anna/Tasks/Receipt.pdf',
        ),
        mimeType: 'application/pdf',
        size: 2048,
      ),
    ]);
    expect(
      task.location,
      const TaskLocation(
        title: 'Post Office, Main St',
        latitude: 52.52,
        longitude: 13.405,
        radius: 120,
      ),
    );
  });

  test('writing back keeps inline files and time alarms of other apps', () {
    final task = taskFromIcs(_foreign, listId: 'l')!;
    final changed = task.copyWith(
      attachments: [
        ...task.attachments,
        Attachment(
          name: 'Photo; front.jpg',
          url: Uri.parse('https://cloud.example.com/f/photo.jpg'),
          mimeType: 'image/jpeg',
          size: 99,
        ),
        // Not uploaded yet: not written.
        const Attachment(name: 'later.txt', pendingPath: r'C:\tmp\later.txt'),
      ],
      location: const TaskLocation(
        title: 'Home',
        latitude: 48.1,
        longitude: 11.5,
        trigger: LocationTrigger.leaving,
      ),
    );
    final ics = writeTaskIcs(changed, base: _foreign, now: now);
    final todo = IcsComponent.parse(ics).component('VTODO')!;

    expect(
      todo.all('ATTACH').where((p) => p.param('VALUE') == 'BINARY'),
      hasLength(1),
    );
    expect(ics, contains('FILENAME="Photo; front.jpg"'));
    expect(ics, isNot(contains('later.txt')));
    expect(ics, contains('Fifteen minutes before'));

    final read = taskFromIcs(ics, listId: 'l')!;
    expect(read.attachments.map((a) => a.name), [
      'Receipt.pdf',
      'Photo; front.jpg',
    ]);
    expect(read.location?.trigger, LocationTrigger.leaving);
    expect(read.location?.title, 'Home');
  });

  test('a file name from another app is reduced to a plain name', () {
    String nameIn(String attach) => taskFromIcs(
      _foreign.replaceFirst(RegExp(r'ATTACH;FMTTYPE=[^\n]*'), attach),
      listId: 'l',
    )!.attachments.single.name;

    expect(
      nameIn(
        r'ATTACH;FILENAME="..\..\Microsoft\Startup\a.bat":https://c.example/a',
      ),
      'a.bat',
    );
    expect(nameIn('ATTACH:https://c.example/f/..%5C..%5Cb.bat'), 'b.bat');
    // An escape that is not UTF-8: kept, named after the server.
    expect(nameIn('ATTACH:https://c.example/caf%E9.pdf'), 'c.example');
  });

  test('a place another app wrote off the Earth or without a radius', () {
    TaskLocation? placeIn(String value) => taskFromIcs(
      _foreign.replaceFirst(
        RegExp(r'X-APPLE-STRUCTURED-LOCATION[^\n]*'),
        value,
      ),
      listId: 'l',
    )!.location;

    expect(
      placeIn(
        'X-APPLE-STRUCTURED-LOCATION;VALUE=URI;X-APPLE-RADIUS=0:geo:52.5,13.4',
      )?.radius,
      TaskLocation.defaultRadius,
    );
    expect(
      placeIn('X-APPLE-STRUCTURED-LOCATION;VALUE=URI:geo:95.0,13.4'),
      isNull,
    );
  });

  test('safe file names', () {
    expect(safeFileName('Receipt.pdf'), 'Receipt.pdf');
    expect(safeFileName('../../.bashrc'), '.bashrc');
    expect(safeFileName('..'), 'attachment');
    expect(safeFileName('a:b*c?.txt'), 'a_b_c_.txt');
    expect(safeFileName('x.bat. . '), 'x.bat');
    expect(safeFileName('CON.txt'), '_CON.txt');
    expect(safeFileName('Console.txt'), 'Console.txt');
    expect(safeFileName('COM\u00b9.txt'), '_COM\u00b9.txt');
    expect(safeFileName('a\ud800b.txt'), 'a_b.txt');
  });

  test('a safe file name fits every file system, keeping its extension', () {
    final long = safeFileName('${'文' * 100}.pdf');
    expect(utf8.encode(long).length, lessThanOrEqualTo(255));
    expect(long, endsWith('文.pdf'));
    // Whole characters only: an emoji is never cut in half.
    final emoji = safeFileName('${'😀' * 80}.txt');
    expect(utf8.encode(emoji).length, lessThanOrEqualTo(255));
    expect(emoji, '${'😀' * 62}.txt');
    for (final name in [long, emoji, safeFileName('COM\u00b2'), 'x']) {
      expect(() => safeJoin('/base', [name]), returnsNormally, reason: name);
    }
  });

  test('a task without either writes neither', () {
    final task = Task(id: 'x', listId: 'l', title: 'Plain', sortOrder: 0);
    final ics = writeTaskIcs(task, now: now);
    expect(ics, isNot(contains('ATTACH')));
    expect(ics, isNot(contains('VALARM')));
  });
}
