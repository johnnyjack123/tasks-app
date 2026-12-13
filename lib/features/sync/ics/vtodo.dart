/// Maps between [Task] and the VTODO component of an iCalendar resource.
library;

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
  return todo == null ? null : taskFromVtodo(todo, listId: listId);
}

Task? taskFromVtodo(IcsComponent todo, {required String listId}) {
  final uid = todo.property('UID')?.text;
  if (uid == null || uid.isEmpty) return null;

  final status = todo.property('STATUS')?.value.toUpperCase();
  var completedAt = _parseDateTime(todo.property('COMPLETED'));
  if (completedAt == null && status == 'COMPLETED') {
    completedAt =
        _parseDateTime(todo.property('LAST-MODIFIED')) ??
        _parseDateTime(todo.property('DTSTAMP')) ??
        _appleEpoch;
  }

  final dueProperty = todo.property('DUE');
  final due = _parseDateTime(dueProperty);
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
  final before = todo == null ? null : taskFromVtodo(todo, listId: task.listId);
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

/// Reads a DATE or DATE-TIME value. UTC times (`Z`) become local; floating
/// and TZID times are taken as local, which is right for a due date.
DateTime? _parseDateTime(IcsProperty? property) {
  if (property == null) return null;
  final match = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z?))?$',
  ).firstMatch(property.value.trim());
  if (match == null) return null;
  int part(int group) => int.parse(match.group(group) ?? '0');
  if (match.group(4) == null) return DateTime(part(1), part(2), part(3));
  final args = [part(1), part(2), part(3), part(4), part(5), part(6)];
  return match.group(7) == 'Z'
      ? DateTime.utc(
          args[0],
          args[1],
          args[2],
          args[3],
          args[4],
          args[5],
        ).toLocal()
      : DateTime(args[0], args[1], args[2], args[3], args[4], args[5]);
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
