import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';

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
}
