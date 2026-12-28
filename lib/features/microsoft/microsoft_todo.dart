/// Lists from Microsoft To Do as text: the name of a list on a line of its
/// own, below it one line per task, `❏` for an open one and `✔` for one
/// done. Several lists may follow each other.
///
/// More indented tasks are steps of the task above them, more indented
/// lines without a mark its notes. Markdown boxes (`- [ ]`, `- [x]`) and
/// other common box characters are read too, so a list pasted through
/// another app still comes in.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';

/// A list as the text names it.
class TodoTextList {
  TodoTextList(this.name);

  final String name;
  final List<TodoTextTask> tasks = [];
}

class TodoTextTask {
  TodoTextTask(this.title, {required this.done, required this.indent});

  final String title;
  final bool done;

  /// Leading spaces, to tell steps from tasks.
  final int indent;
  final List<TodoTextTask> steps = [];
  final List<String> notes = [];
}

/// The name a list gets when the text starts with tasks.
const microsoftDefaultListName = 'Microsoft To Do';

/// The lists in [text]; lists without tasks are left out. Empty if the text
/// holds no task at all.
List<TodoTextList> parseMicrosoftTodo(String text) {
  final lists = <TodoTextList>[];
  TodoTextList? list;
  TodoTextTask? task;

  for (final raw in const LineSplitter().convert(
    text.replaceFirst('\uFEFF', ''),
  )) {
    final line = raw.replaceAll('\t', '    ').trimRight();
    final content = line.trimLeft();
    if (content.isEmpty) continue;
    final indent = line.length - content.length;

    if (_task(content) case (final title, final done)) {
      if (list == null) {
        list = TodoTextList(microsoftDefaultListName);
        lists.add(list);
      }
      final next = TodoTextTask(title, done: done, indent: indent);
      final parent = list.tasks.lastOrNull;
      if (parent != null && indent > parent.indent) {
        parent.steps.add(next);
      } else {
        list.tasks.add(next);
      }
      task = next;
    } else if (indent == 0) {
      // A name: of the next list, or a second line above the first task,
      // which the list already has a name for.
      if (list == null || list.tasks.isNotEmpty) {
        list = TodoTextList(content);
        lists.add(list);
        task = null;
      }
    } else {
      task?.notes.add(content);
    }
  }
  return [
    for (final list in lists)
      if (list.tasks.isNotEmpty) list,
  ];
}

/// The title and state of a task line; null for any other line.
(String, bool)? _task(String content) {
  final match = _box.firstMatch(content);
  if (match == null) return null;
  final title = content.substring(match.end).trim();
  if (title.isEmpty) return null;
  final mark = match.group(1)!;
  return (title, _done.contains(mark) || mark.toLowerCase() == '[x]');
}

const _open = ['❏', '☐', '□', '◻', '⬜', '○', '◯'];
const _done = ['✔️', '✔', '✓', '☑', '✅'];
final _box = RegExp(
  // Longest first: `✔️` is `✔` with a variation selector after it.
  '^(?:[-*] )?(${([..._done, ..._open]..sort((a, b) => b.length - a.length)).map(RegExp.escape).join('|')}'
  r'|\[[ xX]\])\s+',
);

/// Adds the tasks of [source] to [store]: a list whose name exists here
/// (ignoring case) takes them, any other becomes a new list. Tasks done in
/// To Do come in done, as of [now], since the text does not say when.
///
/// Ids derive from the list, the title and how often that title came before
/// in the list, so importing the same text twice adds nothing twice. A task
/// whose title its list here already has is left out too, such as one typed
/// in by hand before.
({int lists, int tasks}) importMicrosoftTodo(
  TaskStore store,
  List<TodoTextList> source, {
  required DateTime now,
}) {
  String key(String name) => name.trim().toLowerCase();
  final existing = {for (final list in store.lists) key(list.name): list};
  final newLists = <TaskList>[];
  var nextListOrder = store.lists.isEmpty
      ? 0
      : store.lists.last.sortOrder + sortOrderStep;
  final tasks = <Task>[];

  for (final source in source) {
    var found =
        existing[key(source.name)] ??
        newLists.where((l) => key(l.name) == key(source.name)).firstOrNull;
    if (found == null) {
      found = TaskList(
        id: 'mstodo-list-${_hash(key(source.name))}',
        name: source.name,
        color:
            ListColor.values[(store.lists.length + newLists.length) %
                ListColor.values.length],
        icon: ListIcon.list,
        sortOrder: nextListOrder,
      );
      nextListOrder += sortOrderStep;
      newLists.add(found);
    }
    final list = found;
    final known = {
      for (final task in store.allTasks)
        if (task.listId == list.id) task.title,
    };
    final seen = <String, int>{};
    var order = [
      for (final task in store.allTasks)
        if (task.listId == list.id) task.sortOrder,
    ].fold(-sortOrderStep, (a, b) => a > b ? a : b);

    Task taskOf(TodoTextTask source, String id, String? parentId, int at) =>
        Task(
          id: id,
          listId: list.id,
          parentId: parentId,
          title: source.title,
          notes: source.notes.join('\n'),
          completedAt: source.done ? now : null,
          sortOrder: at,
        );

    for (final source in source.tasks) {
      final n = seen.update(source.title, (n) => n + 1, ifAbsent: () => 0);
      if (known.contains(source.title)) continue;
      final id =
          'mstodo-task-${_hash('${key(list.name)}\n${source.title}\n$n')}';
      order += sortOrderStep;
      tasks.add(taskOf(source, id, null, order));
      final stepSeen = <String, int>{};
      for (final (index, step) in source.steps.indexed) {
        final m = stepSeen.update(step.title, (n) => n + 1, ifAbsent: () => 0);
        tasks.add(
          taskOf(
            step,
            'mstodo-task-${_hash('$id\n${step.title}\n$m')}',
            id,
            (index + 1) * sortOrderStep,
          ),
        );
      }
    }
  }
  final used = {for (final task in tasks) task.listId};
  return store.insertMissing(
    lists: [
      for (final list in newLists)
        if (used.contains(list.id)) list,
    ],
    tasks: tasks,
  );
}

/// 128 bits of SHA-256, base64url without padding: short, stable ids.
String _hash(String text) => base64Url
    .encode(sha256.convert(utf8.encode(text)).bytes.sublist(0, 16))
    .replaceAll('=', '');
