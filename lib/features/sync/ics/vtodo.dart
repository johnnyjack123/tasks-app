/// Maps between [Task] and the VTODO component of an iCalendar resource.
library;

import 'package:flutter/foundation.dart';

import '../../tasks/domain/models.dart';
import 'ics.dart';
import 'vtodo_extras.dart';

/// Product identifier written into calendars this app creates.
const icsProductId = '-//dev.todoapp//Tasks//EN';

/// The task component of a calendar resource: the VTODO without a
/// RECURRENCE-ID, since overrides of a recurring task share its UID.
IcsComponent? mainTodo(IcsComponent calendar) {
  for (final component in calendar.components) {
    if (component.name == 'VTODO' &&
        component.property('RECURRENCE-ID') == null) {
      return component;
    }
  }
  return null;
}

/// Reads the task stored in [ics], placed in [listId]; null if the
/// resource holds no task (calendars may mix events and tasks) or cannot be
/// read.
Task? taskFromIcs(String ics, {required String listId}) {
  final IcsComponent calendar;
  try {
    calendar = IcsComponent.parse(ics);
  } on FormatException {
    return null;
  }
  final todo = mainTodo(calendar);
  if (todo == null) return null;
  try {
    return taskFromVtodo(todo, listId: listId, zones: zonesOf(calendar));
  } on Object {
    // Any other client may have written it. One task that cannot be read
    // is left out; failing here would stop every sync until it is gone.
    return null;
  }
}

/// The time zones [calendar] defines (VTIMEZONE), by TZID.
Map<String, IcsComponent> zonesOf(IcsComponent calendar) => {
  for (final zone in calendar.components)
    if (zone.name == 'VTIMEZONE') ?zone.property('TZID')?.value.trim(): zone,
};

/// The task in [todo]; [zones] are its calendar's ([zonesOf]), for times
/// given in a zone of their own.
Task? taskFromVtodo(
  IcsComponent todo, {
  required String listId,
  Map<String, IcsComponent> zones = const {},
}) {
  final uid = todo.property('UID')?.text;
  if (uid == null || uid.isEmpty) return null;
  DateTime? parse(String name) => _parseDateTime(todo.property(name), zones);

  final status = todo.property('STATUS')?.value.toUpperCase();
  var completedAt = parse('COMPLETED');
  if (completedAt == null && status == 'COMPLETED') {
    completedAt = parse('LAST-MODIFIED') ?? parse('DTSTAMP') ?? _appleEpoch;
  }

  final dueProperty = todo.property('DUE');
  final due = parse('DUE');
  final timed = due != null && dueProperty!.value.contains('T');
  return Task(
    id: uid,
    listId: listId,
    parentId: _parentOf(todo),
    title: todo.property('SUMMARY')?.text ?? '',
    notes: todo.property('DESCRIPTION')?.text ?? '',
    dueDate: _dateOnly(due),
    dueTime: timed ? DayTime(due.hour, due.minute) : null,
    priority: (int.tryParse(todo.property('PRIORITY')?.value.trim() ?? '') ?? 0)
        .clamp(0, 9),
    completedAt: completedAt,
    sortOrder: _sortOrderOf(todo),
    attachments: attachmentsOf(todo),
    location: locationOf(todo),
    recurrence: Recurrence.tryParse(todo.property('RRULE')?.value),
    hiddenUntilDue:
        todo.property(_hiddenUntilDue)?.value.trim().toUpperCase() == 'TRUE',
  );
}

/// This app's own property for [Task.hiddenUntilDue]; other apps keep it
/// untouched and show the task as usual.
const _hiddenUntilDue = 'X-TASKS-HIDDEN-UNTIL-DUE';

/// Writes [task] as a calendar resource.
///
/// With a [base], the text last agreed with the server, only the properties
/// of fields that differ from it are rewritten: everything else stays as
/// another app wrote it.
String writeTaskIcs(Task task, {String? base, required DateTime now}) {
  IcsComponent? calendar;
  if (base != null) {
    try {
      calendar = IcsComponent.parse(base);
    } on FormatException {
      calendar = null;
    }
  }
  final stamp = formatUtc(now);
  calendar ??= IcsComponent(
    'VCALENDAR',
    properties: [
      IcsProperty('VERSION', '2.0'),
      IcsProperty('PRODID', icsProductId),
    ],
  );
  var todo = mainTodo(calendar);
  final zones = calendar.components.isEmpty
      ? const <String, IcsComponent>{}
      : zonesOf(calendar);
  final before = todo == null
      ? null
      : taskFromVtodo(todo, listId: task.listId, zones: zones);
  if (todo == null) {
    todo = IcsComponent(
      'VTODO',
      properties: [
        IcsProperty('UID', escapeText(task.id)),
        IcsProperty('CREATED', stamp),
      ],
    );
    calendar.components.add(todo);
  }

  if (before == null || before.title != task.title) {
    todo.setText('SUMMARY', task.title);
  }
  if (before?.notes != task.notes) {
    task.notes.isEmpty
        ? todo.remove('DESCRIPTION')
        : todo.setText('DESCRIPTION', task.notes);
  }
  final dueChanged =
      before?.dueDate != task.dueDate || before?.dueTime != task.dueTime;
  if (dueChanged) _writeDate(todo, 'DUE', task);
  final recurrenceChanged = before?.recurrence != task.recurrence;
  if (recurrenceChanged) {
    final recurrence = task.recurrence;
    if (recurrence == null) {
      todo
        ..remove('RRULE')
        ..remove('DTSTART');
    } else {
      todo.set('RRULE', recurrence.rule);
    }
  }
  // An RRULE repeats from DTSTART (RFC 5545 §3.8.5.3), which this app keeps
  // on the due date, as Apple Reminders does, and moves on with it.
  if (task.recurrence != null && (dueChanged || recurrenceChanged)) {
    _writeDate(todo, 'DTSTART', task);
  } else if (dueChanged && task.dueDate != null) {
    // A start another app set must stay of DUE's kind, a date or a time,
    // and not after it (RFC 5545 §3.6.2), or a server that checks tasks
    // (Nextcloud's Sabre) refuses the upload for good. It moves to the
    // due date then.
    final start = todo.property('DTSTART');
    if (start != null && !_startFits(start, task, zones)) {
      _writeDate(todo, 'DTSTART', task);
    }
  }
  if ((before?.hiddenUntilDue ?? false) != task.hiddenUntilDue) {
    task.hiddenUntilDue
        ? todo.set(_hiddenUntilDue, 'TRUE')
        : todo.remove(_hiddenUntilDue);
  }
  if (before?.priority != task.priority) {
    task.priority == 0
        ? todo.remove('PRIORITY')
        : todo.set('PRIORITY', '${task.priority}');
  }
  if (before == null || !_sameSecond(before.completedAt, task.completedAt)) {
    _writeCompletion(todo, task.completedAt);
  }
  if (before?.parentId != task.parentId) {
    todo.properties.removeWhere(
      (p) => p.name == 'RELATED-TO' && _isParentRelation(p),
    );
    final parent = task.parentId;
    if (parent != null) {
      todo.properties.add(
        IcsProperty('RELATED-TO', escapeText(parent), {'RELTYPE': 'PARENT'}),
      );
    }
  }
  if (before?.sortOrder != task.sortOrder) {
    todo.set('X-APPLE-SORT-ORDER', '${task.sortOrder}');
  }
  final uploaded = [
    for (final a in task.attachments)
      if (a.isUploaded) a,
  ];
  if (!_sameList(before?.attachments ?? const [], uploaded)) {
    writeAttachments(todo, uploaded);
  }
  if (before?.location != task.location) {
    writeLocation(todo, task.location, '${task.id}-location');
  }
  todo
    ..set('DTSTAMP', stamp)
    ..set('LAST-MODIFIED', stamp);
  return calendar.write();
}

/// Writes the due date of [task] as the date property [name].
void _writeDate(IcsComponent todo, String name, Task task) {
  final date = task.dueDate, at = task.dueAt;
  if (date == null) {
    todo.remove(name);
  } else if (at == null) {
    todo.set(name, formatDate(date), params: {'VALUE': 'DATE'});
  } else {
    // UTC needs no VTIMEZONE, and every client converts it to its zone.
    todo.set(name, formatUtc(at));
  }
}

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

void _writeCompletion(IcsComponent todo, DateTime? completedAt) {
  if (completedAt != null) {
    todo
      ..set('STATUS', 'COMPLETED')
      ..set('COMPLETED', formatUtc(completedAt))
      ..set('PERCENT-COMPLETE', '100');
    return;
  }
  todo
    ..set('STATUS', 'NEEDS-ACTION')
    ..remove('COMPLETED');
  if (todo.property('PERCENT-COMPLETE')?.value.trim() == '100') {
    todo.remove('PERCENT-COMPLETE');
  }
}

/// RFC 5545 §3.2.15: a RELATED-TO without RELTYPE means PARENT.
bool _isParentRelation(IcsProperty property) {
  final type = property.param('RELTYPE')?.toUpperCase();
  return type == null || type == 'PARENT';
}

String? _parentOf(IcsComponent todo) {
  for (final property in todo.all('RELATED-TO')) {
    if (_isParentRelation(property)) {
      final id = property.text.trim();
      if (id.isNotEmpty) return id;
    }
  }
  return null;
}

final _appleEpoch = DateTime.utc(2001);

/// Apple Reminders and Nextcloud Tasks store the manual order in
/// X-APPLE-SORT-ORDER. Without it, Nextcloud Tasks orders by creation as
/// seconds since 2001, which this follows so both apps agree.
int _sortOrderOf(IcsComponent todo) {
  final explicit = int.tryParse(
    todo.property('X-APPLE-SORT-ORDER')?.value.trim() ?? '',
  );
  if (explicit != null) return explicit;
  final created =
      _parseDateTime(todo.property('CREATED')) ??
      _parseDateTime(todo.property('DTSTAMP'));
  if (created == null) return 0;
  return created.toUtc().difference(_appleEpoch).inSeconds;
}

/// Whether [start], another app's DTSTART, may stay beside [task]'s due
/// date: of the same kind and not after it.
bool _startFits(IcsProperty start, Task task, Map<String, IcsComponent> zones) {
  final timed = start.value.contains('T');
  final due = task.dueAt;
  if (timed != (due != null)) return false;
  final value = _parseDateTime(start, zones);
  if (value == null) return false;
  return !value.isAfter(due ?? task.dueDate!);
}

/// Reads a DATE or DATE-TIME value. UTC times (`Z`) become local, as do
/// times in a zone the calendar defines (TZID); floating times, and those
/// in a zone it leaves out, are taken as local, which is right for a due
/// date.
DateTime? _parseDateTime(
  IcsProperty? property, [
  Map<String, IcsComponent> zones = const {},
]) {
  if (property == null) return null;
  final match = _dateTime.firstMatch(property.value.trim());
  if (match == null) return null;
  int part(int group) => int.parse(match.group(group) ?? '0');
  if (match.group(4) == null) return DateTime(part(1), part(2), part(3));
  final wall = DateTime.utc(
    part(1),
    part(2),
    part(3),
    part(4),
    part(5),
    part(6),
  );
  if (match.group(7) == 'Z') return wall.toLocal();
  final zone = zones[property.params['TZID']?.trim()];
  if (zone != null) {
    if (offsetIn(zone, wall) case final offset?) {
      return wall.subtract(offset).toLocal();
    }
  }
  return DateTime(
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
    wall.second,
  );
}

final _dateTime = RegExp(
  r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z?))?$',
);

/// The offset from UTC that [zone], a VTIMEZONE, gives the clock time
/// [wall] (its fields, held as UTC); null if the zone says nothing usable.
///
/// The observance (STANDARD or DAYLIGHT) whose latest onset is not after
/// [wall] applies. Onsets are its DTSTART, its RDATEs and the yearly ones
/// of its RRULE as every client writes them for time zones: a month and an
/// nth weekday (`BYMONTH=10;BYDAY=-1SU`) or day of the month.
@visibleForTesting
Duration? offsetIn(IcsComponent zone, DateTime wall) {
  DateTime? latest;
  Duration? offset;
  Duration? fallback;
  for (final observance in zone.components) {
    if (observance.name != 'STANDARD' && observance.name != 'DAYLIGHT') {
      continue;
    }
    final to = _utcOffset(observance.property('TZOFFSETTO')?.value);
    final start = _wallTime(observance.property('DTSTART')?.value);
    if (to == null || start == null) continue;
    if (observance.name == 'STANDARD') fallback ??= to;
    for (final onset in _onsets(observance, start, wall.year)) {
      if (onset.isAfter(wall) || (latest != null && !onset.isAfter(latest))) {
        continue;
      }
      latest = onset;
      offset = to;
    }
  }
  return offset ?? fallback;
}

Iterable<DateTime> _onsets(
  IcsComponent observance,
  DateTime start,
  int year,
) sync* {
  yield start;
  for (final rdate in observance.all('RDATE')) {
    for (final value in rdate.value.split(',')) {
      if (_wallTime(value) case final onset?) yield onset;
    }
  }
  final rule = observance.property('RRULE')?.value.toUpperCase();
  if (rule == null) return;
  final parts = {
    for (final part in rule.split(';'))
      if (part.split('=') case [final key, final value]) key.trim(): value,
  };
  if (parts['FREQ'] != 'YEARLY') return;
  final until = _wallTime(parts['UNTIL']);
  final month = int.tryParse(parts['BYMONTH'] ?? '') ?? start.month;
  // DateTime rolls a month or day out of range over into the next, and
  // throws far out of it.
  if (month < 1 || month > 12) return;
  for (final y in [year - 1, year]) {
    if (y < start.year) continue;
    final day = _ruleDay(parts, y, month) ?? start.day;
    final onset = DateTime.utc(
      y,
      month,
      day,
      start.hour,
      start.minute,
      start.second,
    );
    if (until == null || !onset.isAfter(until)) yield onset;
  }
}

/// The day of [month] in [year] a time zone rule's BYDAY (`-1SU`, `2SU`)
/// or BYMONTHDAY names; null if it names neither.
int? _ruleDay(Map<String, String> parts, int year, int month) {
  final days = DateTime.utc(year, month + 1, 0).day;
  if (int.tryParse(parts['BYMONTHDAY'] ?? '') case final day?) {
    // RFC 5545 3.3.10: negative days count back from the month's end.
    final counted = day < 0 ? days + 1 + day : day;
    return counted >= 1 && counted <= days ? counted : null;
  }
  final match = RegExp(
    r'^([+-]?\d{1,2})(MO|TU|WE|TH|FR|SA|SU)$',
  ).firstMatch(parts['BYDAY']?.trim() ?? '');
  if (match == null) return null;
  final nth = int.parse(match.group(1)!);
  const names = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
  final weekday = names.indexOf(match.group(2)!) + 1;
  if (nth > 0) {
    final first = DateTime.utc(year, month).weekday;
    final day = 1 + (weekday - first + 7) % 7 + (nth - 1) * 7;
    return day <= days ? day : null;
  }
  final last = DateTime.utc(year, month, days).weekday;
  final day = days - (last - weekday + 7) % 7 + (nth + 1) * 7;
  return day >= 1 ? day : null;
}

/// A DATE-TIME's fields as UTC, whatever its zone; null if it is none.
DateTime? _wallTime(String? value) {
  final match = _dateTime.firstMatch(value?.trim() ?? '');
  if (match == null) return null;
  int part(int group) => int.parse(match.group(group) ?? '0');
  return DateTime.utc(part(1), part(2), part(3), part(4), part(5), part(6));
}

/// A UTC offset such as `+0100` or `-053000`.
Duration? _utcOffset(String? value) {
  final match = RegExp(
    r'^([+-])(\d{2})(\d{2})(\d{2})?$',
  ).firstMatch(value?.trim() ?? '');
  if (match == null) return null;
  final size = Duration(
    hours: int.parse(match.group(2)!),
    minutes: int.parse(match.group(3)!),
    seconds: int.parse(match.group(4) ?? '0'),
  );
  return match.group(1) == '-' ? -size : size;
}

DateTime? _dateOnly(DateTime? value) =>
    value == null ? null : DateTime(value.year, value.month, value.day);

bool _sameSecond(DateTime? a, DateTime? b) {
  if (a == null || b == null) return a == b;
  return a.millisecondsSinceEpoch ~/ 1000 == b.millisecondsSinceEpoch ~/ 1000;
}

String _two(int n) => n.toString().padLeft(2, '0');

String formatDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}${_two(date.month)}${_two(date.day)}';

String formatUtc(DateTime time) {
  final utc = time.toUtc();
  return '${formatDate(utc)}T${_two(utc.hour)}${_two(utc.minute)}${_two(utc.second)}Z';
}
