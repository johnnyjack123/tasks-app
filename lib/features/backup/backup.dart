/// Backups as JSON files: every list and task with the fields this app
/// shows, readable by people and by later versions of the app.
///
/// Sync state (server URLs, etags) stays out. A restored task keeps its id,
/// which is its iCalendar UID, so the server recognises it.
library;

import 'dart:convert';

import '../../l10n/app_localizations.dart';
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
  const BackupContents({required this.lists, required this.tasks});

  final List<TaskList> lists;
  final List<Task> tasks;
}

/// The file name a backup is offered under, e.g. `Tasks-Backup-2026-12-10.json`.
String backupFileName(DateTime now) => 'Tasks-Backup-${_date(now)}.json';

String exportBackup(TaskStore store, {required DateTime now}) {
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
  });
}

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
    return BackupContents(lists: lists, tasks: tasks);
  } on TypeError {
    throw const FormatException('damaged');
  }
}

/// What an import added.
typedef ImportCount = ({int lists, int tasks});

/// Adds what [contents] holds and the store does not, by id; nothing here
/// is changed or removed, so importing the same backup twice adds nothing.
ImportCount importBackup(TaskStore store, BackupContents contents) =>
    store.insertMissing(lists: contents.lists, tasks: contents.tasks);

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
    completedAt: completed == null
        ? null
        : DateTime.tryParse(completed)?.toLocal(),
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    attachments: [
      for (final item in json['attachments'] as List? ?? const [])
        if (item is Map<String, Object?> && item['url'] is String)
          Attachment.fromJson(item),
    ],
    location: switch (json['location']) {
      final Map<String, Object?> place => TaskLocation.fromJson(place),
      _ => null,
    },
    recurrence: Recurrence.tryParse(json['recurrence'] as String?),
    hiddenUntilDue: json['hiddenUntilDue'] == true,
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
