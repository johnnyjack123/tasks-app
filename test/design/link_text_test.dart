import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/tasks/ui/task_inspector.dart';
import 'package:todo_app/features/tasks/ui/task_row.dart';

import '../helpers/test_app.dart';

void main() {
  group('findLinks', () {
    List<String> urls(String text) => [
      for (final link in findLinks(text)) link.url.toString(),
    ];

    test('finds addresses with a scheme or www, without trailing '
        'punctuation', () {
      expect(urls('Siehe https://example.com/a?b=1.'), [
        'https://example.com/a?b=1',
      ]);
      expect(urls('Bei www.shop.de, dann (http://x.org/y).'), [
        'https://www.shop.de',
        'http://x.org/y',
      ]);
      expect(urls('https://de.wikipedia.org/wiki/Foo_(Bar)'), [
        'https://de.wikipedia.org/wiki/Foo_(Bar)',
      ]);
    });

    test('leaves out text that only looks like an address', () {
      expect(urls('Kein Link hier, nur www und http:'), isEmpty);
      expect(urls('http://localhost'), isEmpty);
    });

    test('reports where each link is', () {
      const text = 'Ab https://a.de bis';
      final link = findLinks(text).single;
      expect(text.substring(link.start, link.end), 'https://a.de');
    });
  });

  final desktop = TargetPlatformVariant.only(TargetPlatform.windows);
  const address = 'https://shop.example.com/bohnen';

  Future<(List<Uri>, String)> pumpWithLink(WidgetTester tester) async {
    final opened = <Uri>[];
    final store = testStore();
    final list = store.lists.firstWhere((l) => l.name == 'Privat');
    final task = store.addTask(listId: list.id, title: 'Bohnen bei $address');
    store.updateTask(task.id, notes: 'Oder www.kaffee.de.');
    await pumpTestApp(tester, store: store, openLink: opened.add);
    await tapSidebar(tester, 'Privat');
    return (opened, task.id);
  }

  testWidgets('links in a row open instead of editing the title', (
    tester,
  ) async {
    final (opened, _) = await pumpWithLink(tester);
    await tester.tapOnText(find.textRange.ofSubstring(address));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse(address)]);
    expect(
      [
        for (final field in tester.widgetList<EditableText>(
          find.byType(EditableText),
        ))
          field.controller.text,
      ],
      isNot(contains(contains('Bohnen'))),
      reason: 'the title is not being edited',
    );

    await tester.tapOnText(find.textRange.ofSubstring('www.kaffee.de'));
    await tester.pumpAndSettle();
    expect(opened.last, Uri.parse('https://www.kaffee.de'));
  }, variant: desktop);

  testWidgets('links in the details open until the field is edited', (
    tester,
  ) async {
    final (opened, id) = await pumpWithLink(tester);
    final row = find.ancestor(
      of: find.textContaining('Bohnen bei'),
      matching: find.byType(TaskRow),
    );
    await tester.tapAt(tester.getRect(row).centerRight - const Offset(90, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Details anzeigen').first);
    await tester.pumpAndSettle();
    expect(find.byType(TaskInspector), findsOneWidget);

    final notes = find.descendant(
      of: find.byType(TaskInspector),
      matching: find.byWidgetPredicate(
        (w) => w is EditableText && w.controller.text.contains('kaffee'),
      ),
    );
    // The links lie over the idle field as text of their own.
    final overlay = find.descendant(
      of: find.byType(TaskInspector),
      matching: find.byType(AppLinkOverlay),
    );
    Future<void> tapOn(String part) => tester.tapOnText(
      find.textRange.ofSubstring(part, descendentOf: overlay).last,
    );

    await tapOn('www');
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://www.kaffee.de')]);
    expect(tester.widget<EditableText>(notes).focusNode.hasFocus, isFalse);

    // A tap beside the link edits the notes.
    await tester.tapAt(
      tester.getRect(overlay.last).bottomRight - const Offset(12, 12),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(notes).focusNode.hasFocus, isTrue);
    expect(
      find.textRange.ofSubstring('kaffee', descendentOf: overlay),
      findsNothing,
    );
    expect(opened, hasLength(1), reason: id);
  }, variant: desktop);
}
