import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/microsoft/microsoft_todo.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

/// Made up, in the shape Microsoft To Do writes a list as text.
const _shared = '''Books

  ❏ The long walk
  ❏ Atlas (library)
  ❏ atlas (library)
  ✔ Night train
  ✔ The long walk
''';

void main() {
  final now = DateTime(2026, 12, 28, 10);

  TaskStore emptyStore() =>
      TaskStore(lists: const [], tasks: const [], clock: () => now);

  List<Task> tasksIn(TaskStore store, String listName) {
    final list = store.lists.firstWhere((l) => l.name == listName);
    return store.allTasks.where((t) => t.listId == list.id).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  group('reading', () {
    test('a list: its name, then open and done tasks in their order', () {
      final [list] = parseMicrosoftTodo(_shared);
      expect(list.name, 'Books');
      expect(
        [for (final t in list.tasks) t.title],
        [
          'The long walk',
          'Atlas (library)',
          'atlas (library)',
          'Night train',
          'The long walk',
        ],
      );
      expect(
        [for (final t in list.tasks) t.done],
        [false, false, false, true, true],
      );
    });

    test('several lists, steps, notes, Windows line ends and a BOM', () {
      final lists = parseMicrosoftTodo(
        '\uFEFFGroceries\r\n\r\n'
        '  ❏ Bread\r\n'
        '      ❏ Rye\r\n'
        '      ✔ Seeds\r\n'
        '      only if fresh\r\n'
        '  ✔ Milk\r\n'
        '\r\n'
        'Work\r\n'
        '\r\n'
        '  ❏ Report\r\n'
        '    due Friday\r\n',
      );
      expect([for (final l in lists) l.name], ['Groceries', 'Work']);
      final bread = lists[0].tasks.first;
      expect(
        [for (final s in bread.steps) (s.title, s.done)],
        [('Rye', false), ('Seeds', true)],
      );
      expect(bread.steps.last.notes, ['only if fresh']);
      expect(lists[0].tasks.last.title, 'Milk');
      expect(lists[1].tasks.single.notes, ['due Friday']);
    });

    test('markdown boxes and other box characters, tasks without a name', () {
      final [list] = parseMicrosoftTodo(
        '- [ ] Call Sam\n'
        '- [x] Pay rent\n'
        '☐ Water plants\n'
        '☑ Book flight\n'
        '✔️ Renew pass\n',
      );
      expect(list.name, microsoftDefaultListName);
      expect(
        [for (final t in list.tasks) (t.title, t.done)],
        [
          ('Call Sam', false),
          ('Pay rent', true),
          ('Water plants', false),
          ('Book flight', true),
          ('Renew pass', true),
        ],
      );
    });

    test('text without tasks gives no lists', () {
      expect(parseMicrosoftTodo(''), isEmpty);
      expect(parseMicrosoftTodo('Just a note\n\nand another line\n'), isEmpty);
      expect(parseMicrosoftTodo('{"format": "tasks-backup"}'), isEmpty);
    });
  });

  group('importing', () {
    test('makes a new list with every task, done ones ticked off', () {
      final store = emptyStore();
      final added = importMicrosoftTodo(
        store,
        parseMicrosoftTodo(_shared),
        now: now,
      );
      expect(added, (lists: 1, tasks: 5));
      final tasks = tasksIn(store, 'Books');
      expect(
        [for (final t in tasks) t.title],
        [
          'The long walk',
          'Atlas (library)',
          'atlas (library)',
          'Night train',
          'The long walk',
        ],
      );
      expect(
        [for (final t in tasks) t.completedAt],
        [null, null, null, now, now],
      );
    });

    test('importing the same text twice adds nothing twice', () {
      final store = emptyStore();
      importMicrosoftTodo(store, parseMicrosoftTodo(_shared), now: now);
      final again = importMicrosoftTodo(
        store,
        parseMicrosoftTodo(_shared),
        now: now,
      );
      expect(again, (lists: 0, tasks: 0));
      expect(store.allTasks, hasLength(5));
    });

    test('a list of the same name takes the tasks, leaving out titles it '
        'has already', () {
      final store = emptyStore();
      final books = store.addList(name: 'books');
      store.addTask(listId: books.id, title: 'Night train');
      final added = importMicrosoftTodo(
        store,
        parseMicrosoftTodo(_shared),
        now: now,
      );
      expect(added, (lists: 0, tasks: 4));
      expect(store.lists, hasLength(1));
      final titles = [for (final t in tasksIn(store, 'books')) t.title];
      expect(titles.first, 'Night train');
      expect(titles.where((t) => t == 'Night train'), hasLength(1));
    });

    test('steps become subtasks with their notes', () {
      final store = emptyStore();
      importMicrosoftTodo(
        store,
        parseMicrosoftTodo(
          'Trip\n\n  ❏ Pack\n      ❏ Socks\n      ✔ Charger\n        two\n',
        ),
        now: now,
      );
      final pack = store.allTasks.firstWhere((t) => t.title == 'Pack');
      final steps = store.allTasks.where((t) => t.parentId == pack.id).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      expect([for (final s in steps) s.title], ['Socks', 'Charger']);
      expect(steps.last.isCompleted, isTrue);
      expect(steps.last.notes, 'two');
    });
  });
}
