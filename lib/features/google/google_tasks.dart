/// Google Tasks as the import reads it, from the Tasks API or from a Google
/// Takeout export (`Takeout/Tasks/Tasks.json`), and how it maps onto this
/// app's lists and tasks.
library;

import 'dart:convert';
import 'dart:io';

import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';

/// One Google task list with its tasks.
class GoogleTaskList {
  const GoogleTaskList({
    required this.id,
    required this.title,
    required this.tasks,
  });

  final String id;
  final String title;
  final List<GoogleTask> tasks;
}

/// A task in the shape of the API's `tasks#task` resource, which Takeout
/// shares.
class GoogleTask {
  const GoogleTask({
    required this.id,
    required this.title,
    this.notes = '',
    this.completed = false,
    this.completedAt,
    this.dueDate,
    this.dueTime,
    this.parentId,
    this.position = '',
    this.links = const [],
    this.hidden = false,
  });

  /// Reads the JSON both sources use; null for entries that are not
  /// tasks or are deleted.
  static GoogleTask? fromJson(Map<String, Object?> json) {
    final id = json['id'];
    if (id is! String || json['deleted'] == true) return null;
    final completed = json['status'] == 'completed';
    final scheduled = _scheduledStart(json['scheduled_time']);
    final visibility = json['visibility'];
    return GoogleTask(
      id: id,
      title: (json['title'] as String? ?? '').trim(),
      notes: (json['notes'] as String? ?? '').trim(),
      completed: completed,
      hidden:
          !completed && visibility is String && visibility.endsWith('HIDDEN'),
      completedAt: completed
          ? _parseInstant(json['completed']) ?? _parseInstant(json['updated'])
          : null,
      dueDate: scheduled == null
          ? _parseDueDate(json['due'])
          : DateTime(scheduled.year, scheduled.month, scheduled.day),
      dueTime: scheduled == null
          ? null
          : DayTime(scheduled.hour, scheduled.minute),
      parentId: json['parent'] as String?,
      position: json['position'] as String? ?? '',
      links: [
        for (final link in json['links'] as List<Object?>? ?? const [])
          if (link is Map<String, Object?> && link['link'] is String)
            (
              description: (link['description'] as String? ?? '').trim(),
              url: link['link']! as String,
            ),
      ],
    );
  }

  final String id;
  final String title;
  final String notes;
  final bool completed;
  final DateTime? completedAt;
  final DateTime? dueDate;
  final DayTime? dueTime;
  final String? parentId;

  /// Order among siblings; Google's positions sort as strings.
  final String position;

  /// E.g. the mail a task was created from in Gmail.
  final List<({String description, String url})> links;

  /// An open task Google no longer shows. Takeout keeps every past
  /// occurrence of a repeating task, also the ones never done, and marks
  /// those `visibility: PAST_HIDDEN`; a daily series leaves hundreds.
  final bool hidden;
}

/// Reads a Google Takeout export of Tasks.
///
/// Throws [FormatException] if [text] is not one.
List<GoogleTaskList> parseTakeout(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw const FormatException('not JSON');
  }
  if (json is! Map<String, Object?> || json['kind'] != 'tasks#taskLists') {
    throw const FormatException('not a Google Tasks export');
  }
  return [
    for (final item in json['items'] as List<Object?>? ?? const [])
      if (item is Map<String, Object?> && item['id'] is String)
        GoogleTaskList(
          id: item['id']! as String,
          title: (item['title'] as String? ?? '').trim(),
          tasks: [
            for (final task in item['items'] as List<Object?>? ?? const [])
              if (task is Map<String, Object?>) ?GoogleTask.fromJson(task),
          ],
        ),
  ];
}

/// Google refused or failed a request; [message] is Google's own text,
/// e.g. that the Tasks API is not enabled for the project.
class GoogleApiException implements Exception {
  const GoogleApiException(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => 'GoogleApiException($status): $message';
}

/// Reads all task lists and their tasks through the Google Tasks API.
class GoogleTasksClient {
  GoogleTasksClient({
    required this.accessToken,
    HttpClient? http,
    Uri? endpoint,
  }) : _http = http ?? HttpClient(),
       _endpoint = endpoint ?? Uri.https('tasks.googleapis.com', '/tasks/v1/');

  final String accessToken;
  final HttpClient _http;
  final Uri _endpoint;

  Future<List<GoogleTaskList>> fetchAll() async {
    final lists = await _paged('users/@me/lists', const {});
    return [
      for (final list in lists)
        if (list['id'] case final String id)
          GoogleTaskList(
            id: id,
            title: (list['title'] as String? ?? '').trim(),
            tasks: [
              for (final task in await _paged(
                'lists/${Uri.encodeComponent(id)}/tasks',
                // Completed tasks that were cleared are "hidden"; tasks
                // assigned from Docs or Chat are left out by default.
                const {
                  'showCompleted': 'true',
                  'showHidden': 'true',
                  'showAssigned': 'true',
                },
              ))
                ?GoogleTask.fromJson(task),
            ],
          ),
    ];
  }

  void close() => _http.close(force: true);

  Future<List<Map<String, Object?>>> _paged(
    String path,
    Map<String, String> query,
  ) async {
    final items = <Map<String, Object?>>[];
    String? pageToken;
    do {
      final uri = _endpoint
          .resolve(path)
          .replace(
            queryParameters: {
              ...query,
              'maxResults': '100',
              'pageToken': ?pageToken,
            },
          );
      final page = await _get(uri);
      for (final item in page['items'] as List<Object?>? ?? const []) {
        if (item is Map<String, Object?>) items.add(item);
      }
      pageToken = page['nextPageToken'] as String?;
    } while (pageToken != null);
    return items;
  }

  Future<Map<String, Object?>> _get(Uri uri) async {
    final request = await _http.getUrl(uri);
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $accessToken');
    final response = await request.close();
    final body = await utf8.decodeStream(response);
    final Object? json;
    try {
      json = jsonDecode(body);
    } on FormatException {
      throw GoogleApiException(response.statusCode, body);
    }
    if (response.statusCode != 200 || json is! Map<String, Object?>) {
      final error = json is Map<String, Object?> ? json['error'] : null;
      throw GoogleApiException(
        response.statusCode,
        error is Map<String, Object?>
            ? error['message'] as String? ?? '$error'
            : body,
      );
    }
    return json;
  }
}

/// What importing [GoogleTaskList]s would add, and what it would clean up.
class GoogleImportPlan {
  const GoogleImportPlan({
    required this.newLists,
    required this.tasks,
    required this.completedCount,
    this.hiddenCount = 0,
    this.staleIds = const [],
  });

  /// Lists that do not exist here by name and are created.
  final List<TaskList> newLists;

  /// Every task, completed ones included; [apply] may leave those out.
  final List<Task> tasks;
  final int completedCount;

  /// Tasks left out because Google hides them ([GoogleTask.hidden]).
  final int hiddenCount;

  /// Hidden tasks that an earlier import added (before 0.6.0 it took them
  /// along, or they were shown back then) and that are still open here;
  /// [apply] deletes them.
  final List<String> staleIds;

  ({int lists, int tasks, int removed}) apply(
    TaskStore store, {
    required bool includeCompleted,
  }) {
    final chosen = includeCompleted
        ? tasks
        : [
            for (final task in tasks)
              if (!task.isCompleted) task,
          ];
    // Lists that would stay empty are not worth creating.
    final used = {for (final task in chosen) task.listId};
    final removed = store.deleteTasks(staleIds).length;
    final added = store.insertMissing(
      lists: [
        for (final list in newLists)
          if (used.contains(list.id)) list,
      ],
      tasks: chosen,
    );
    return (lists: added.lists, tasks: added.tasks, removed: removed);
  }
}

/// Maps Google's lists onto this app: a list whose name exists here
/// (ignoring case) takes its tasks, any other becomes a new list. Tasks
/// Google hides are left out.
///
/// Task ids derive from Google's, so importing twice adds nothing twice,
/// and a hidden task an earlier import added can be found again.
GoogleImportPlan planGoogleImport(
  TaskStore store,
  List<GoogleTaskList> source, {
  required DateTime now,
}) {
  String key(String name) => name.trim().toLowerCase();
  final existing = {for (final list in store.lists) key(list.name): list};
  final newLists = <TaskList>[];
  var nextOrder = store.lists.isEmpty
      ? 0
      : store.lists.last.sortOrder + sortOrderStep;
  final tasks = <Task>[];
  var hiddenCount = 0;
  final staleIds = <String>[];

  for (final googleList in source) {
    for (final task in googleList.tasks) {
      if (!task.hidden) continue;
      hiddenCount++;
      final id = _localId('task', task.id);
      if (store.taskById(id) case final earlier? when !earlier.isCompleted) {
        staleIds.add(id);
      }
    }
  }

  for (final googleList in source) {
    final name = googleList.title.isEmpty ? 'Google Tasks' : googleList.title;
    var list =
        existing[key(name)] ??
        newLists.where((l) => key(l.name) == key(name)).firstOrNull;
    if (list == null) {
      list = TaskList(
        id: _localId('list', googleList.id),
        name: name,
        color:
            ListColor.values[(store.lists.length + newLists.length) %
                ListColor.values.length],
        icon: ListIcon.list,
        sortOrder: nextOrder,
      );
      nextOrder += sortOrderStep;
      newLists.add(list);
    }
    tasks.addAll(_tasksOf(googleList, list.id, now));
  }
  return GoogleImportPlan(
    newLists: newLists,
    tasks: tasks,
    completedCount: tasks.where((t) => t.isCompleted).length,
    hiddenCount: hiddenCount,
    staleIds: staleIds,
  );
}

List<Task> _tasksOf(GoogleTaskList list, String listId, DateTime now) {
  final shown = [
    for (final task in list.tasks)
      if (!task.hidden) task,
  ];
  final known = {for (final task in shown) task.id};
  final siblings = <String?, List<GoogleTask>>{};
  for (final task in shown) {
    final parent = known.contains(task.parentId) ? task.parentId : null;
    siblings.putIfAbsent(parent, () => []).add(task);
  }
  final result = <Task>[];
  for (final MapEntry(key: parent, value: children) in siblings.entries) {
    children.sort((a, b) => a.position.compareTo(b.position));
    for (final (index, google) in children.indexed) {
      final (title, notes) = _titleAndNotes(google);
      if (title.isEmpty) continue;
      result.add(
        Task(
          id: _localId('task', google.id),
          listId: listId,
          parentId: parent == null ? null : _localId('task', parent),
          title: title,
          notes: notes,
          dueDate: google.dueDate,
          dueTime: google.dueDate == null ? null : google.dueTime,
          completedAt: google.completed ? google.completedAt ?? now : null,
          sortOrder: index * sortOrderStep,
        ),
      );
    }
  }
  return result;
}

/// Tasks without a title but with notes take their first line as title,
/// so they do not turn up blank; links are kept as lines in the notes.
(String, String) _titleAndNotes(GoogleTask task) {
  var title = task.title;
  var notes = task.notes;
  if (title.isEmpty && notes.isNotEmpty) {
    final lines = notes.split('\n');
    title = lines.first.trim();
    notes = lines.skip(1).join('\n').trim();
  }
  final links = [
    for (final link in task.links)
      link.description.isEmpty ? link.url : '${link.description}: ${link.url}',
  ];
  if (links.isNotEmpty) {
    notes = [if (notes.isNotEmpty) notes, ...links].join('\n\n');
  }
  return (title, notes);
}

/// A stable id that is also a safe file name on the CalDAV server.
String _localId(String kind, String googleId) =>
    'google-$kind-${base64Url.encode(utf8.encode(googleId)).replaceAll('=', '')}';

/// Google stores due dates as midnight UTC of the day; the day is what
/// counts, so it is read as written, not converted to local time (which
/// would move it a day back west of Greenwich).
DateTime? _parseDueDate(Object? value) {
  if (value is! String) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
  if (match == null) return null;
  return DateTime(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

DateTime? _parseInstant(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

/// Takeout may carry the time Google's own apps let one set, which the API
/// does not expose: `scheduled_time: [{start: <RFC 3339>, …}]`.
DateTime? _scheduledStart(Object? value) {
  if (value is! List<Object?>) return null;
  for (final entry in value) {
    if (entry is Map<String, Object?> && entry['current'] != false) {
      final start = _parseInstant(entry['start']);
      if (start != null) return start;
    }
  }
  return null;
}
