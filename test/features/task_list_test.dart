import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/features/tasks/ui/task_row.dart';

import '../helpers/test_app.dart';

void main() {
  final desktop = TargetPlatformVariant.only(TargetPlatform.windows);

  String listNamed(TaskStore store, String name) =>
      store.lists.firstWhere((l) => l.name == name).id;

  testWidgets('completed rows built while scrolling do not grow in', (
    tester,
  ) async {
    final store = testStore();
    final listId = listNamed(store, 'Privat');
    for (var i = 0; i < 200; i++) {
      final task = store.addTask(listId: listId, title: 'Erledigt $i');
      store.setCompleted(task.id, true);
    }
    await pumpTestApp(tester, store: store);
    await tapSidebar(tester, 'Privat');
    await tester.tap(find.text('Erledigt'));
    await tester.pumpAndSettle();

    // Rows that scroll into view were never on screen before; animating
    // them in from no height shifted everything below and made the list
    // jump while scrolling.
    final list = find.byType(Scrollable).last;
    for (var step = 0; step < 10; step++) {
      await tester.drag(list, const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 16));
      final growing = tester
          .widgetList<SizeTransition>(find.byType(SizeTransition))
          .where((transition) => transition.sizeFactor.value < 1);
      expect(growing, isEmpty, reason: 'step $step');
    }
  }, variant: desktop);

  test('flagged tasks come first, per list, keeping their order', () {
    Task task(String id, String list, {bool flagged = false}) => Task(
      id: id,
      listId: list,
      title: id,
      priority: flagged ? 1 : 0,
      sortOrder: 0,
    );
    final tasks = [
      task('a', 'one'),
      task('b', 'one', flagged: true),
      task('c', 'one'),
      task('d', 'one', flagged: true),
      task('e', 'two'),
      task('f', 'two', flagged: true),
    ];
    expect(flaggedFirst(tasks.sublist(0, 4)).map((t) => t.id), [
      'b',
      'd',
      'a',
      'c',
    ]);
    expect(flaggedFirstPerList(tasks).map((t) => t.id), [
      'b',
      'd',
      'a',
      'c',
      'f',
      'e',
    ]);
  });

  testWidgets('a flagged task rises to the top of its list', (tester) async {
    final store = await pumpTestApp(tester);
    await tapSidebar(tester, 'Privat');
    double top(String title) => tester
        .getTopLeft(
          find.ancestor(of: find.text(title), matching: find.byType(TaskRow)),
        )
        .dy;
    const bike = 'Fahrrad zur Inspektion bringen';
    const tax = 'Steuererklärung 2025 abschließen';
    expect(top(bike), greaterThan(top(tax)));

    final id = store
        .smartTasks(SmartList.all, includeCompleted: true)
        .firstWhere((t) => t.title == bike)
        .id;
    store.updateTask(id, flagged: true);
    await tester.pumpAndSettle();
    expect(top(bike), lessThan(top(tax)));
  }, variant: desktop);

  testWidgets('ticking a task off tells so, and undo reopens it', (
    tester,
  ) async {
    final store = await pumpTestApp(tester);
    await tapSidebar(tester, 'Privat');
    const tax = 'Steuererklärung 2025 abschließen';
    final task = store
        .smartTasks(SmartList.all, includeCompleted: true)
        .firstWhere((t) => t.title == tax);
    final subtasks = store.childrenOf(
      task.listId,
      parentId: task.id,
      includeCompleted: true,
    );
    // A subtask done before stays done after the undo.
    store.setCompleted(subtasks.first.id, true);
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('„$tax“ als erledigt markieren'));
    await tester.pumpAndSettle();
    expect(find.text('„$tax“ erledigt'), findsOneWidget);
    expect(store.taskById(task.id)!.isCompleted, isTrue);
    expect(store.taskById(subtasks.last.id)!.isCompleted, isTrue);

    await tester.tap(find.text('Rückgängig'));
    await tester.pumpAndSettle();
    expect(store.taskById(task.id)!.isCompleted, isFalse);
    expect(store.taskById(subtasks.last.id)!.isCompleted, isFalse);
    expect(store.taskById(subtasks.first.id)!.isCompleted, isTrue);
  }, variant: desktop);
}
