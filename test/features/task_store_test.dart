import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

void main() {
  final now = DateTime(2026, 12, 8, 10);
  final today = DateTime(2026, 12, 8);

  TaskStore store(List<Task> tasks) => TaskStore(
    lists: const [
      TaskList(
        id: 'a',
        name: 'A',
        color: ListColor.blue,
        icon: ListIcon.list,
        sortOrder: 0,
      ),
      TaskList(
        id: 'b',
        name: 'B',
        color: ListColor.red,
        icon: ListIcon.list,
        sortOrder: 1,
      ),
    ],
    tasks: tasks,
    clock: () => now,
  );

  Task task(
    String id, {
    String list = 'a',
    String? parent,
    DateTime? due,
    bool flagged = false,
    int order = 0,
  }) => Task(
    id: id,
    listId: list,
    parentId: parent,
    title: id,
    dueDate: due,
    priority: flagged ? 1 : 0,
    sortOrder: order,
  );

  List<String> ids(Iterable<Task> tasks) => [for (final t in tasks) t.id];

  test(
    'completing a parent completes its open subtasks, reopening does not',
    () {
      final s = store([
        task('p'),
        task('c1', parent: 'p'),
        task('c2', parent: 'p'),
      ]);
      s.setCompleted('p', true);
      expect(s.taskById('c1')!.isCompleted, isTrue);
      expect(s.taskById('c2')!.isCompleted, isTrue);

      s.setCompleted('p', false);
      expect(s.taskById('p')!.isCompleted, isFalse);
      expect(s.taskById('c1')!.isCompleted, isTrue);
    },
  );

  test('reopening a subtask reopens its completed ancestors', () {
    final s = store([
      task('g'),
      task('p', parent: 'g'),
      task('c', parent: 'p'),
      task('sibling', parent: 'p'),
    ]);
    s.setCompleted('g', true);

    final changed = s.setCompleted('c', false);

    expect(changed, unorderedEquals(['c', 'p', 'g']));
    expect(s.taskById('g')!.isCompleted, isFalse);
    expect(s.taskById('p')!.isCompleted, isFalse);
    expect(s.taskById('sibling')!.isCompleted, isTrue);
  });

  test('renaming to an empty title deletes the task and its subtasks', () {
    final s = store([task('p'), task('c', parent: 'p')]);
    s.renameTask('p', '   ');
    expect(s.taskById('p'), isNull);
    expect(s.taskById('c'), isNull);
  });

  test('today includes overdue tasks but not future ones', () {
    final s = store([
      task('overdue', due: today.subtract(const Duration(days: 2))),
      task('today', due: today),
      task('future', due: today.add(const Duration(days: 1))),
      task('undated'),
    ]);
    expect(s.smartTasks(SmartList.today).map((t) => t.id), [
      'overdue',
      'today',
    ]);
  });

  test('scheduled is ordered by date, then list order', () {
    final tomorrow = today.add(const Duration(days: 1));
    final s = store([
      task('b-today', list: 'b', due: today),
      task('a-tomorrow', due: tomorrow),
      task('a-today', due: today),
    ]);
    expect(s.smartTasks(SmartList.scheduled).map((t) => t.id), [
      'a-today',
      'b-today',
      'a-tomorrow',
    ]);
  });

  test('completed tasks leave smart lists unless kept', () {
    final s = store([task('x', flagged: true)]);
    s.setCompleted('x', true);
    expect(s.smartTasks(SmartList.flagged), isEmpty);
    expect(s.smartTasks(SmartList.flagged, keep: {'x'}).single.id, 'x');
  });

  test('new tasks are appended after their siblings', () {
    final s = store([task('first', order: 5)]);
    final added = s.addTask(listId: 'a', title: '  Second  ');
    expect(added.title, 'Second');
    expect(added.sortOrder, 5 + sortOrderStep);
    expect(s.childrenOf('a', includeCompleted: false).last.id, added.id);
  });

  test('calendar day difference ignores daylight-saving shifts', () {
    // Europe switches to summer time on 29 March 2026.
    expect(
      calendarDaysBetween(DateTime(2026, 3, 28), DateTime(2026, 3, 30)),
      2,
    );
  });

  test('generated UIDs are version 4 UUIDs', () {
    final uid = newUid();
    expect(
      uid,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
  });

  test('priorities 1 to 4 count as flagged, matching Nextcloud Tasks', () {
    Task withPriority(int p) => task('x').copyWith(priority: p);
    expect(
      [for (var p = 0; p <= 9; p++) withPriority(p).flagged],
      [false, true, true, true, true, false, false, false, false, false],
    );
    expect(task('x').withFlag(true).priority, 1);
    // Unflagging must not keep a "high" priority the user can no longer see.
    expect(withPriority(3).withFlag(false).priority, 0);
  });

  test('sortOrderBetween picks the midpoint and reports a missing gap', () {
    expect(sortOrderBetween(null, null), 0);
    expect(sortOrderBetween(null, 2048), 1024);
    expect(sortOrderBetween(1024, null), 2048);
    expect(sortOrderBetween(1024, 2048), 1536);
    expect(sortOrderBetween(7, 8), isNull);
  });

  group('moveTask', () {
    TaskStore three() => store([
      task('t1', order: 0),
      task('t2', order: sortOrderStep),
      task('t3', order: 2 * sortOrderStep),
    ]);

    test('places a task before or after a sibling', () {
      final s = three();
      s.moveTask('t3', listId: 'a', beforeId: 't1');
      expect(ids(s.childrenOf('a', includeCompleted: true)), [
        't3',
        't1',
        't2',
      ]);
      s.moveTask('t3', listId: 'a', afterId: 't2');
      expect(ids(s.childrenOf('a', includeCompleted: true)), [
        't1',
        't2',
        't3',
      ]);
    });

    test('rewrites only the moved task while a gap is left', () {
      final sink = RecordingSink();
      final s = three()..sink = sink;
      s.moveTask('t3', listId: 'a', afterId: 't1');
      expect(sink.upserted, ['t3']);
    });

    test('renumbers siblings once the gap is used up', () {
      final s = store([
        task('t1', order: 0),
        task('t2', order: 1),
        task('t3', order: 2),
      ]);
      s.moveTask('t3', listId: 'a', afterId: 't1');
      final order = s.childrenOf('a', includeCompleted: true);
      expect(ids(order), ['t1', 't3', 't2']);
      expect(order.map((t) => t.sortOrder).toSet().length, 3);
    });

    test('nests a task and carries its subtasks to another list', () {
      final s = store([
        task('p'),
        task('c', parent: 'p'),
        task('target', list: 'b'),
      ]);
      s.moveTask('p', listId: 'b', parentId: 'target');
      expect(s.taskById('p')!.listId, 'b');
      expect(s.taskById('p')!.parentId, 'target');
      expect(s.taskById('c')!.listId, 'b');
    });

    test('refuses to nest a task inside its own subtree', () {
      final s = store([task('p'), task('c', parent: 'p')]);
      s.moveTask('p', listId: 'a', parentId: 'c');
      expect(s.taskById('p')!.parentId, isNull);
    });
  });

  test('indent nests under the previous sibling, outdent undoes it', () {
    final s = store([task('t1', order: 0), task('t2', order: sortOrderStep)]);
    s.indentTask('t2');
    expect(s.taskById('t2')!.parentId, 't1');
    s.outdentTask('t2');
    expect(s.taskById('t2')!.parentId, isNull);
    expect(ids(s.childrenOf('a', includeCompleted: true)), ['t1', 't2']);
  });

  test('the first task cannot be indented', () {
    final s = store([task('t1'), task('t2', order: sortOrderStep)]);
    s.indentTask('t1');
    expect(s.taskById('t1')!.parentId, isNull);
  });

  test('a loop of parents shows its tasks and breaks nothing', () {
    // Two devices nested each under the other offline; one more task is
    // its own parent, as another app may write it.
    final s = store([
      task('x', parent: 'y'),
      task('y', parent: 'x'),
      task('self', parent: 'self'),
      task('child', parent: 'x'),
    ]);
    final top = s.childrenByParent('a')[null]!.map((t) => t.id);
    expect(top, unorderedEquals(['x', 'y', 'self']));
    expect(s.childrenOf('a', parentId: 'x', includeCompleted: true), [
      isA<Task>().having((t) => t.id, 'id', 'child'),
    ]);
    expect(s.openCount('a'), 4);

    expect(s.subtreeOf('x').map((t) => t.id), ['x', 'y', 'child']);
    s.setCompleted('self', true);
    s.moveTask('y', listId: 'b');
    s.deleteTask('x');
    expect(s.taskById('self')!.isCompleted, isTrue);
  });

  test('a deleted task comes back with its subtasks on undo', () {
    final sink = RecordingSink();
    final s = store([task('p'), task('c', parent: 'p'), task('other')])
      ..sink = sink;
    final removed = s.deleteTask('p');
    expect(ids(removed), unorderedEquals(['p', 'c']));
    expect(sink.deleted, unorderedEquals(['p', 'c']));
    s.restoreTasks(removed);
    expect(s.taskById('c')!.parentId, 'p');
  });

  test('a deleted list comes back with its tasks on undo', () {
    final s = store([task('x', list: 'b')]);
    final deleted = s.deleteList('b')!;
    expect(s.listById('b'), isNull);
    expect(s.taskById('x'), isNull);
    s.restoreList(deleted);
    expect(s.taskById('x')!.listId, 'b');
  });

  test('moveList reorders the sidebar', () {
    final s = store(const []);
    s.moveList('a', afterId: 'b');
    expect(s.lists.map((l) => l.id), ['b', 'a']);
  });

  test('the counts match the lists they count, and follow every change', () {
    final tomorrow = today.add(const Duration(days: 1));
    final s = store([
      task('open', due: today, flagged: true),
      task('later', due: tomorrow),
      task('waits', due: tomorrow).copyWith(hiddenUntilDue: true),
      task('under waiting', parent: 'waits'),
      task('done', due: today).copyWith(completedAt: now),
      task('parent', list: 'b'),
      task('child', list: 'b', parent: 'parent', flagged: true),
      task(
        'done child',
        list: 'b',
        parent: 'parent',
      ).copyWith(completedAt: now),
      task('orphan', list: 'gone', due: today),
    ]);

    void expectConsistent() {
      for (final kind in SmartList.values) {
        expect(s.smartCount(kind), s.smartTasks(kind).length, reason: '$kind');
      }
      for (final list in ['a', 'b', 'gone']) {
        expect(
          s.openCount(list),
          s
              .tasksOf(list)
              .where((t) => !t.isCompleted && !s.isWaiting(t))
              .length,
          reason: list,
        );
      }
      for (final id in ['waits', 'parent', 'open']) {
        expect(
          s.subtaskCount(id),
          s.allTasks.where((t) => t.parentId == id && !s.isWaiting(t)).length,
          reason: id,
        );
      }
    }

    expectConsistent();
    expect(s.smartCount(SmartList.scheduled), 3);
    expect(s.subtaskCount('parent'), 2);
    s.setCompleted('open', true);
    expectConsistent();
    s.updateTask('later', flagged: true);
    expectConsistent();
    s.deleteTask('child');
    expectConsistent();
  });
}

/// Records every change the store reports, like the persistence layer will.
final class RecordingSink implements TaskStoreSink {
  final List<String> upserted = [];
  final List<String> deleted = [];

  @override
  void tasksChanged(Iterable<Task> up, Iterable<Task> del) {
    upserted.addAll(up.map((t) => t.id));
    deleted.addAll(del.map((t) => t.id));
  }

  @override
  void listsChanged(Iterable<TaskList> up, Iterable<TaskList> del) {}
}
