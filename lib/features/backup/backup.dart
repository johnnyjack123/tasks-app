/// Backups as JSON files: every list and task with the fields this app
/// shows, and the saved places, readable by people and by later versions of
/// the app.
///
/// Sync state (server URLs, etags) stays out. A restored task keeps its id,
/// which is its iCalendar UID, so the server recognises it.
library;

import 'dart:convert';

import '../../l10n/app_localizations.dart';
import '../reminders/saved_places.dart';
import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';

const _format = 'tasks-backup';
const _version = 1;

/// A backup from a newer version of the app, whose format this one does
/// not know.
final class BackupTooNewException extends FormatException {
  const BackupTooNewException() : super('written by a newer version');
}

/// What a backup file holds.
class BackupContents {
  const BackupContents({
    required this.lists,
    required this.tasks,
    this.places,
    this.exportedAt,
  });

  final List<TaskList> lists;
  final List<Task> tasks;

  /// Null in backups from before 0.23.0, which did not hold the places: a
  /// restore then leaves the saved places as they are.
  final List<SavedPlace>? places;

  final DateTime? exportedAt;
}

/// The file name a backup is offered under, e.g. `Tasks-Backup-2026-12-10.json`.
String backupFileName(DateTime now) => 'Tasks-Backup-${_date(now)}.json';

/// [places] go in when given; the backups of 0.23.0 on hold them, and
/// earlier versions read such a file and ignore them.
String exportBackup(
  TaskStore store, {
  required DateTime now,
  List<SavedPlace>? places,
}) {
  final tasks = [for (final list in store.lists) ...store.tasksOf(list.id)];
  return const JsonEncoder.withIndent('  ').convert({
    'format': _format,
    'version': _version,
    'exportedAt': now.toUtc().toIso8601String(),
    'lists': [
      for (final list in store.lists)
        {
          'id': list.id,
          'name': list.name,
          'color': list.color.name,
          'icon': list.icon.name,
          'sortOrder': list.sortOrder,
        },
    ],
    'tasks': [
      for (final task in tasks)
        {
          'id': task.id,
          'listId': task.listId,
          'parentId': ?task.parentId,
          'title': task.title,
          if (task.notes.isNotEmpty) 'notes': task.notes,
          if (task.dueDate case final due?) 'dueDate': _date(due),
          if (task.dueTime case final time?) 'dueTime': '$time',
          if (task.priority != 0) 'priority': task.priority,
          if (task.completedAt case final done?)
            'completedAt': done.toUtc().toIso8601String(),
          'sortOrder': task.sortOrder,
          // Links only: a file waiting for its upload exists on this
          // device alone and cannot travel in a backup.
          if (task.attachments.where((a) => a.isUploaded).toList()
              case final files when files.isNotEmpty)
            'attachments': [for (final a in files) a.toJson()],
          if (task.location case final place?) 'location': place.toJson(),
          if (task.recurrence case final repeat?) 'recurrence': repeat.rule,
          if (task.hiddenUntilDue) 'hiddenUntilDue': true,
        },
    ],
    if (places != null)
      'places': [
        // Without the time of the last change, which only the sync needs:
        // two backups of the same places are then the same text.
        for (final place in places) place.toJson()..remove('modified'),
      ],
  });
}

/// [backup] without the time it was written, to compare two backups by
/// what they hold.
String backupWithoutTime(String backup) =>
    backup.replaceFirst(_exportedAtLine, '');

final _exportedAtLine = RegExp(
  r'^\s*"exportedAt": "[^"]*",?\n',
  multiLine: true,
);

/// Reads a file written by [exportBackup].
///
/// Throws [BackupTooNewException] for a backup from a newer version, and a
/// [FormatException] for anything else that is not a backup of this app.
BackupContents parseBackup(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw const FormatException('not JSON');
  }
  if (json is! Map<String, Object?> || json['format'] != _format) {
    throw const FormatException('not a backup of this app');
  }
  final version = json['version'];
  if (version is! int) throw const FormatException('no version');
  if (version > _version) throw const BackupTooNewException();
  try {
    final lists = [
      for (final item in json['lists']! as List<Object?>)
        _listFrom(item! as Map<String, Object?>),
    ];
    final tasks = [
      for (final item in json['tasks']! as List<Object?>)
        ?_taskFrom(item! as Map<String, Object?>),
    ];
    final places = switch (json['places']) {
      final List<Object?> items => [
        for (final item in items)
          SavedPlace.fromJson(item! as Map<String, Object?>),
      ],
      _ => null,
    };
    return BackupContents(
      lists: lists,
      tasks: tasks,
      places: places,
      exportedAt: switch (json['exportedAt']) {
        final String at => DateTime.tryParse(at)?.toLocal(),
        _ => null,
      },
    );
  } on TypeError {
    throw const FormatException('damaged');
  }
}

/// What an import added.
typedef ImportCount = ({int lists, int tasks});

/// Adds what [contents] holds and the store does not, by id; nothing here
/// is changed or removed, so importing the same backup twice adds nothing.
/// Saved places come along into [places] the same way.
ImportCount importBackup(
  TaskStore store,
  BackupContents contents, {
  SavedPlacesController? places,
}) {
  if (contents.places case final saved? when places != null) {
    places.insertMissing(saved);
  }
  final matched = matchListsByName(contents, store.lists);
  return store.insertMissing(lists: matched.lists, tasks: matched.tasks);
}

/// [contents] with each list this device knows under another id taken as
/// that one: the same name, any case.
///
/// List ids are made per device, as each device names the calendars it
/// finds on its own, and a reinstalled one anew. A backup from another
/// device, or from before a reinstall, would otherwise bring every list as
/// new and drop every list here; with Nextcloud every calendar would be
/// deleted and made again, its shares and other apps' entries with it.
/// Task ids are the server's UIDs, the same on every device.
BackupContents matchListsByName(
  BackupContents contents,
  Iterable<TaskList> here,
) {
  final known = {for (final list in here) list.id};
  // A list here that the backup holds by its id stays that list.
  final claimed = {
    for (final list in contents.lists)
      if (known.contains(list.id)) list.id,
  };
  final byName = <String, TaskList>{};
  for (final list in here) {
    if (claimed.contains(list.id)) continue;
    byName.putIfAbsent(list.name.trim().toLowerCase(), () => list);
  }
  final ids = <String, String>{};
  for (final list in contents.lists) {
    if (known.contains(list.id)) continue;
    if (byName.remove(list.name.trim().toLowerCase()) case final match?) {
      ids[list.id] = match.id;
    }
  }
  if (ids.isEmpty) return contents;
  return BackupContents(
    lists: [
      for (final list in contents.lists)
        if (ids[list.id] case final id?)
          TaskList(
            id: id,
            name: list.name,
            color: list.color,
            icon: list.icon,
            sortOrder: list.sortOrder,
          )
        else
          list,
    ],
    tasks: [
      for (final task in contents.tasks)
        if (ids[task.listId] case final id?)
          task.copyWith(listId: id)
        else
          task,
    ],
    places: contents.places,
    exportedAt: contents.exportedAt,
  );
}

/// The toast after an import: what it added, or that nothing was new.
String importMessage(AppLocalizations l10n, ImportCount added) =>
    added.lists == 0 && added.tasks == 0
    ? l10n.importNothingNew
    : l10n.importAdded(added.lists, added.tasks);

TaskList _listFrom(Map<String, Object?> json) => TaskList(
  id: json['id']! as String,
  name: json['name']! as String,
  color:
      ListColor.values.asNameMap()[json['color'] as String? ?? ''] ??
      ListColor.blue,
  icon:
      ListIcon.values.asNameMap()[json['icon'] as String? ?? ''] ??
      ListIcon.list,
  sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
);

Task? _taskFrom(Map<String, Object?> json) {
  final due = _parseDate(json['dueDate'] as String?);
  final time = json['dueTime'] as String?;
  final completed = json['completedAt'] as String?;
  return Task(
    id: json['id']! as String,
    listId: json['listId']! as String,
    parentId: json['parentId'] as String?,
    title: json['title'] as String? ?? '',
    notes: json['notes'] as String? ?? '',
    dueDate: due,
    dueTime: due == null || time == null ? null : _parseTime(time),
    priority: ((json['priority'] as num?)?.toInt() ?? 0).clamp(0, 9),
    completedAt: switch (DateTime.tryParse(completed ?? '')) {
      final time? => truncateToMilliseconds(time.toLocal()),
      null => null,
    },
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    attachments: [
      for (final item in json['attachments'] as List? ?? const [])
        if (item is Map<String, Object?>) ?_attachmentFrom(item),
    ],
    location: switch (json['location']) {
      final Map<String, Object?> place => TaskLocation.fromJson(place),
      _ => null,
    },
    recurrence: Recurrence.tryParse(json['recurrence'] as String?),
    hiddenUntilDue: json['hiddenUntilDue'] == true,
  );
}

/// An uploaded attachment from a backup, or null.
///
/// A backup file may come from anywhere, so only what an export writes is
/// taken: a web link and a plain name. A path on this device (`pending`)
/// or a `file:` link would open, or run, whatever it names when clicked.
Attachment? _attachmentFrom(Map<String, Object?> json) {
  final url = Uri.tryParse(json['url'] as String? ?? '');
  if (url == null || !(url.isScheme('https') || url.isScheme('http'))) {
    return null;
  }
  return Attachment(
    name: safeFileName(json['name'] as String? ?? ''),
    url: url,
    mimeType: json['type'] as String?,
    size: (json['size'] as num?)?.toInt(),
  );
}

String _date(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

DateTime? _parseDate(String? text) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text ?? '');
  if (match == null) return null;
  return DateTime(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

DayTime? _parseTime(String text) {
  final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(text);
  if (match == null) return null;
  final hour = int.parse(match.group(1)!), minute = int.parse(match.group(2)!);
  return hour < 24 && minute < 60 ? DayTime(hour, minute) : null;
}
