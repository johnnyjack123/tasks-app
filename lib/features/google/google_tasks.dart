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
    this.series = const [],
  });

  final String id;
  final String title;
  final List<GoogleTask> tasks;

  /// Repeating tasks; only Takeout has them.
  final List<GoogleSeries> series;
}

/// A repeating task in a Takeout export (`recurrences` of a list). Google
/// keeps every occurrence as a task of its own, linked by
/// [GoogleTask.seriesId]; the API shows the occurrences only.
class GoogleSeries {
  const GoogleSeries({
    required this.id,
    required this.title,
    required this.start,
    this.rule,
    this.until,
    this.stopped = false,
  });

  static GoogleSeries? fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final schedule = json['schedule'];
    if (id is! String || schedule is! Map<String, Object?>) return null;
    final start = _seriesDay(schedule['first_instance_date']);
    if (start == null) return null;
    final end = schedule['end_condition'];
    return GoogleSeries(
      id: id,
      title: (json['title'] as String? ?? '').trim(),
      start: start,
      rule: _ruleOf(schedule['interval']),
      // A day, written as its midnight in UTC like due dates.
      until: end is Map<String, Object?>
          ? _parseDueDate(end['date_boundary'])
          : null,
      stopped: json['stopped'] == true,
    );
  }

  final String id;
  final String title;

  /// Local date of the first occurrence.
  final DateTime start;

  /// FREQ, INTERVAL and BYDAY of the schedule; null for one the app cannot
  /// express. The end is [until].
  final Recurrence? rule;

  /// Last day of the series, if it ends.
  final DateTime? until;

  /// Ended by hand in Google Tasks.
  final bool stopped;

  /// Whether the series still runs on [today], in a form the app can take.
  bool runsOn(DateTime today) =>
      !stopped && rule != null && !(until?.isBefore(today) ?? false);

  /// The first date of the series on or after [today].
  DateTime? nextOn(DateTime today) {
    final next = rule?.firstOnOrAfter(start, today);
    final until = this.until;
    return next == null || until != null && next.isAfter(until) ? null : next;
  }

  /// [rule] with the end, for a task due at a time of day ([timed]) or on
  /// a day: RFC 5545 wants UNTIL in the same form as DTSTART.
  Recurrence? ruleFor({required bool timed}) {
    final rule = this.rule, until = this.until;
    if (rule == null || until == null) return rule;
    String two(int n) => n.toString().padLeft(2, '0');
    final day = '${until.year}${two(until.month)}${two(until.day)}';
    return Recurrence.tryParse(
      '${rule.rule};UNTIL=${timed ? '${day}T235959Z' : day}',
    );
  }
}

const _googleWeekdays = {
  'MONDAY': 'MO',
  'TUESDAY': 'TU',
  'WEDNESDAY': 'WE',
  'THURSDAY': 'TH',
  'FRIDAY': 'FR',
  'SATURDAY': 'SA',
  'SUNDAY': 'SU',
};

/// Reads Takeout's `interval`, e.g. `{interval_multiplier: 2, weekly:
/// {day_of_week: [TUESDAY, FRIDAY]}}` or `{monthly: {monthly_day_of_week:
/// {week_number: 2, day_of_week: SATURDAY}}}`.
Recurrence? _ruleOf(Object? interval) {
  if (interval is! Map<String, Object?>) return null;
  final every = switch (interval['interval_multiplier']) {
    final int n when n > 1 => ';INTERVAL=$n',
    _ => '',
  };
  String? day(Object? name) => _googleWeekdays[name];
  final String? rule;
  if (interval['daily'] is Map) {
    rule = 'FREQ=DAILY';
  } else if (interval['weekly'] case final Map<String, Object?> weekly) {
    final days = [
      for (final name in weekly['day_of_week'] as List<Object?>? ?? const [])
        ?day(name),
    ];
    rule = days.isEmpty ? 'FREQ=WEEKLY' : 'FREQ=WEEKLY;BYDAY=${days.join(',')}';
  } else if (interval['monthly'] case {
    'monthly_day_of_week': {
      'week_number': final int week,
      'day_of_week': final name,
    },
  } when day(name) != null) {
    // Google's fifth week is the last one of the month.
    rule = 'FREQ=MONTHLY;BYDAY=${week >= 5 ? -1 : week}${day(name)}';
  } else {
    rule = null;
  }
  return rule == null ? null : Recurrence.tryParse('$rule$every');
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
    this.seriesId,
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
      seriesId: json['task_recurrence_id'] as String?,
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

  /// The [GoogleSeries] this task is an occurrence of.
  final String? seriesId;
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
          series: [
            for (final series
                in item['recurrences'] as List<Object?>? ?? const [])
              if (series is Map<String, Object?>)
                ?GoogleSeries.fromJson(series),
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
    this.repeats = const [],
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

  /// Open tasks an earlier import added as plain occurrences of a series
  /// that still runs; [apply] lets them repeat.
  final List<Task> repeats;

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
    for (final task in repeats) {
      store.updateTask(task.id, recurrence: task.recurrence);
    }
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
/// and a hidden task an earlier import added can be found again. A repeating
/// task is found through any occurrence of its series: it moves on under one
/// id here, while Google gives each date a task of its own.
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
      // One that repeats here stands for the whole series, not for the
      // date Google hides.
      if (store.taskById(id) case final earlier?
          when !earlier.isCompleted && !earlier.repeats) {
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
    tasks.addAll(_tasksOf(googleList, list.id, now, store));
  }
  return GoogleImportPlan(
    newLists: newLists,
    tasks: tasks,
    completedCount: tasks.where((t) => t.isCompleted).length,
    hiddenCount: hiddenCount,
    staleIds: staleIds,
    repeats: [
      for (final task in tasks)
        if (task.recurrence != null)
          if (store.taskById(task.id) case final earlier?
              when !earlier.isCompleted && earlier.recurrence == null)
            task,
    ],
  );
}

/// The tasks of [list]: its occurrences as Google shows them, except that
/// the open occurrence of a series that still runs repeats, as one task
/// does here. A running series without an open occurrence comes in as a
/// task due on its next date. A series an earlier import brought into
/// [store] keeps the id it has there.
List<Task> _tasksOf(
  GoogleTaskList list,
  String listId,
  DateTime now,
  TaskStore store,
) {
  final today = dateOnly(now);

  /// The task that repeats for [seriesId] in [store], under the id of the
  /// occurrence it was once imported as; [id] if there is none.
  String idInSeries(String seriesId, String id) {
    if (store.taskById(id) != null) return id;
    return [
          _localId('series', seriesId),
          for (final task in list.tasks)
            if (task.seriesId == seriesId) _localId('task', task.id),
        ].where((known) {
          final task = store.taskById(known);
          return task != null && !task.isCompleted && task.repeats;
        }).firstOrNull ??
        id;
  }

  final shown = [
    for (final task in list.tasks)
      if (!task.hidden) task,
  ];
  final running = {
    for (final series in list.series)
      if (series.runsOn(today)) series.id: series,
  };
  // The earliest open occurrence carries the repeat; Google shows one.
  final carriers = <String, GoogleTask>{};
  for (final task in shown) {
    final seriesId = task.seriesId;
    if (task.completed || seriesId == null || !running.containsKey(seriesId)) {
      continue;
    }
    final carrier = carriers[seriesId];
    if (carrier == null ||
        (task.dueDate ?? today).isBefore(carrier.dueDate ?? today)) {
      carriers[seriesId] = task;
    }
  }
  final carried = {
    for (final MapEntry(key: seriesId, value: task) in carriers.entries)
      task.id: idInSeries(seriesId, _localId('task', task.id)),
  };
  String localId(String googleId) =>
      carried[googleId] ?? _localId('task', googleId);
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
      final series = carriers[google.seriesId] == google
          ? running[google.seriesId]
          : null;
      final due = google.dueDate ?? series?.nextOn(today);
      result.add(
        Task(
          id: localId(google.id),
          listId: listId,
          parentId: parent == null ? null : localId(parent),
          title: title,
          notes: notes,
          dueDate: due,
          dueTime: due == null ? null : google.dueTime,
          completedAt: google.completed ? google.completedAt ?? now : null,
          sortOrder: index * sortOrderStep,
          recurrence: due == null
              ? null
              : series?.ruleFor(timed: google.dueTime != null),
        ),
      );
    }
  }

  var order = siblings[null]?.length ?? 0;
  for (final series in running.values) {
    if (carriers.containsKey(series.id) || series.title.isEmpty) continue;
    final due = series.nextOn(today);
    if (due == null) continue;
    // The time of day the latest occurrence had.
    final occurrences = [
      for (final task in list.tasks)
        if (task.seriesId == series.id && task.dueDate != null) task,
    ]..sort((a, b) => b.dueDate!.compareTo(a.dueDate!));
    final time = occurrences.firstOrNull?.dueTime;
    result.add(
      Task(
        id: idInSeries(series.id, _localId('series', series.id)),
        listId: listId,
        title: series.title,
        dueDate: due,
        dueTime: time,
        sortOrder: order++ * sortOrderStep,
        recurrence: series.ruleFor(timed: time != null),
      ),
    );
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

/// The local day a series starts. A series without a time of day starts
/// at midnight UTC, which stands for that day as written (see
/// [_parseDueDate]); one with a time starts on that moment's local day.
DateTime? _seriesDay(Object? value) {
  final instant = value is String ? DateTime.tryParse(value) : null;
  if (instant == null) return null;
  final utc = instant.toUtc();
  if (utc.hour == 0 && utc.minute == 0 && utc.second == 0) {
    return DateTime(utc.year, utc.month, utc.day);
  }
  return dateOnly(instant.toLocal());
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
