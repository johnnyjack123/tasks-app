import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';

import '../helpers/test_app.dart';

void main() {
  final desktop = TargetPlatformVariant.only(TargetPlatform.windows);

  testWidgets('starts on Today with overdue and due tasks', (tester) async {
    await pumpTestApp(tester);
    expect(find.text('Zahnarzttermin vereinbaren'), findsOneWidget);
    expect(find.text('Steuererklärung 2025 abschließen'), findsOneWidget);
    expect(find.text('Quartalsbericht vorbereiten'), findsNothing);
  }, variant: desktop);

  testWidgets('selecting a list shows its tasks with subtasks', (tester) async {
    await pumpTestApp(tester);
    await tapSidebar(tester, 'Arbeit');
    expect(find.text('Quartalsbericht vorbereiten'), findsOneWidget);
    expect(find.text('Folienvorlage aktualisieren'), findsOneWidget);
  }, variant: desktop);

  testWidgets('a checked task is struck through in place, then moves into '
      'the completed section; unchecking brings it back', (tester) async {
    var now = testNow;
    final store = await pumpTestApp(tester, clock: () => now);
    await tapSidebar(tester, 'Einkaufen');
    expect(find.text('Olivenöl'), findsNothing);
    expect(find.bySemanticsLabel('1 erledigte Aufgabe'), findsOneWidget);

    // Completed before Olivenöl, although it comes first in the list.
    now = testNow.subtract(const Duration(hours: 1));
    await tester.tap(
      find.bySemanticsLabel('„Kaffeebohnen“ als erledigt markieren'),
    );
    await tester.pumpAndSettle();
    expect(store.taskById('t11')!.isCompleted, isTrue);
    expect(find.text('Kaffeebohnen'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Kaffeebohnen'), findsNothing);

    await tester.tap(find.bySemanticsLabel('2 erledigte Aufgaben'));
    await tester.pumpAndSettle();
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Olivenöl'), lessThan(top('Kaffeebohnen')));
    expect(top('Hafermilch'), lessThan(top('Olivenöl')));

    await tester.tap(
      find.bySemanticsLabel('„Kaffeebohnen“ als offen markieren'),
    );
    await tester.pumpAndSettle();
    expect(top('Kaffeebohnen'), greaterThan(top('Olivenöl')));

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(store.taskById('t11')!.isCompleted, isFalse);
    expect(top('Hafermilch'), lessThan(top('Kaffeebohnen')));
    expect(top('Kaffeebohnen'), lessThan(top('Tomaten')));
    expect(find.bySemanticsLabel('1 erledigte Aufgabe'), findsOneWidget);
  }, variant: desktop);

  testWidgets('checking twice within the linger leaves the task in place', (
    tester,
  ) async {
    final store = await pumpTestApp(tester);
    await tapSidebar(tester, 'Einkaufen');
    final before = tester.getTopLeft(find.text('Tomaten'));

    final check = find.bySemanticsLabel('„Tomaten“ als erledigt markieren');
    await tester.tap(check);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.bySemanticsLabel('„Tomaten“ als offen markieren'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(store.taskById('t12')!.isCompleted, isFalse);
    expect(tester.getTopLeft(find.text('Tomaten')), before);
  }, variant: desktop);

  testWidgets('Ctrl+N focuses the new-task field above the tasks, and '
      'Enter adds a task at the top, the field staying above it', (
    tester,
  ) async {
    final store = await pumpTestApp(tester);
    await tapSidebar(tester, 'Einkaufen');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.enterText(find.byType(AppInlineTextField), 'Brot');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(
      store.childrenOf('list-einkauf', includeCompleted: false).first.title,
      'Brot',
    );
    double top(Finder finder) => tester.getTopLeft(finder).dy;
    final field = find.byType(AppInlineTextField);
    expect(top(field), lessThan(top(find.text('Brot'))));
    expect(top(find.text('Brot')), lessThan(top(find.text('Hafermilch'))));
    // Still focused for the next one.
    await tester.enterText(field, 'Butter');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(top(find.text('Butter')), lessThan(top(find.text('Brot'))));
  }, variant: desktop);

  testWidgets('search shows matches across lists', (tester) async {
    await pumpTestApp(tester);
    await tester.enterText(find.byType(AppSearchField), 'porto');
    await tester.pumpAndSettle();
    expect(find.text('Ergebnisse'), findsOneWidget);
    expect(find.text('Unterkunft in Porto buchen'), findsOneWidget);
  }, variant: desktop);

  testWidgets('narrow windows show sidebar and content one at a time', (
    tester,
  ) async {
    await pumpTestApp(tester, size: const Size(390, 800));
    expect(find.text('Meine Listen'), findsOneWidget);
    await tapSidebar(tester, 'Privat');
    expect(find.text('Meine Listen'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Zurück'));
    await tester.pumpAndSettle();
    expect(find.text('Meine Listen'), findsOneWidget);
  }, variant: desktop);

  testWidgets('the system back button closes details, then the list, and '
      'only then leaves the app', (tester) async {
    await pumpTestApp(tester, size: const Size(390, 800));
    await tapSidebar(tester, 'Privat');
    // A swipe toward the start opens a phone's details page.
    await tester.timedDrag(
      find.text('Fahrrad zur Inspektion bringen'),
      const Offset(-250, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    final inspector = find.bySemanticsLabel('Zurück, Privat');
    expect(inspector, findsOneWidget);

    Future<bool> back() async {
      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      return handled;
    }

    expect(await back(), isTrue);
    expect(inspector, findsNothing);
    expect(find.text('Meine Listen'), findsNothing);

    expect(await back(), isTrue);
    expect(find.text('Meine Listen'), findsOneWidget);

    // Nothing left to close: the system takes over and leaves the app.
    expect(await back(), isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('on phones the panes keep clear of the status and navigation '
      'bars', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 40, bottom: 30);
    addTearDown(tester.view.resetPadding);
    await pumpTestApp(tester, size: const Size(390, 800));
    expect(tester.getTopLeft(find.text('Meine Listen')).dy, greaterThan(40));
    await tapSidebar(tester, 'Privat');
    final back = tester.getRect(find.bySemanticsLabel('Zurück'));
    expect(back.top, greaterThanOrEqualTo(40));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
    'touch platforms get 44 pt hit targets',
    (tester) async {
      await pumpTestApp(tester, size: const Size(390, 800));
      await tapSidebar(tester, 'Privat');
      final size = tester.getSize(find.bySemanticsLabel('Zurück'));
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
