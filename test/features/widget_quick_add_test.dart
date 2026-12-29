import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/settings/language_controller.dart';
import 'package:todo_app/features/tasks/ui/quick_add_sheet.dart';
import 'package:todo_app/features/widget/widget_quick_add.dart';

import '../helpers/test_app.dart';

/// The quick add sheet the "+" of the home-screen widget opens over the
/// home screen (QuickAddActivity.kt).
void main() {
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  Future<List<QuickAddDraft?>> pumpQuickAdd(
    WidgetTester tester, {
    Future<void>? windowEntered,
  }) async {
    tester.view.physicalSize = const Size(390, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = testStore();
    final done = <QuickAddDraft?>[];
    await tester.pumpWidget(
      WidgetQuickAddApp(
        store: store,
        target: widgetQuickAddTarget(store, 'smart:flagged')!,
        theme: ThemeController(),
        language: LanguageController(locale: const Locale('de')),
        onDone: done.add,
        windowEntered: windowEntered,
      ),
    );
    await tester.pumpAndSettle();
    return done;
  }

  testWidgets('opens the sheet at once and hands back the task', (
    tester,
  ) async {
    final done = await pumpQuickAdd(tester);
    await tester.enterText(find.byType(EditableText).first, 'Zwiebeln');
    // Saving is possible once the title shows.
    await tester.pump();
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(done.single?.title, 'Zwiebeln');
    // Flagged, as from the app's + in "Markiert".
    expect(done.single?.flagged, isTrue);
  }, variant: android);

  testWidgets('waits for its window to come in before the sheet opens', (
    tester,
  ) async {
    final entered = Completer<void>();
    await pumpQuickAdd(tester, windowEntered: entered.future);
    expect(find.byType(EditableText), findsNothing);
    entered.complete();
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsWidgets);
  }, variant: android);

  testWidgets('asks for the keyboard again once the sheet is up', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = testStore();
    await tester.pumpWidget(
      WidgetQuickAddApp(
        store: store,
        target: widgetQuickAddTarget(store, 'smart:flagged')!,
        theme: ThemeController(),
        language: LanguageController(locale: const Locale('de')),
        onDone: (_) {},
      ),
    );
    // The field has asked as the sheet started to come up.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    tester.testTextInput.log.clear();
    await tester.pumpAndSettle();
    expect(
      tester.testTextInput.log.map((call) => call.method),
      contains('TextInput.show'),
    );
  }, variant: android);

  testWidgets('closing it hands back nothing', (tester) async {
    final done = await pumpQuickAdd(tester);
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(done, [null]);
  }, variant: android);

  testWidgets('asks for the keyboard again once its window has focus', (
    tester,
  ) async {
    await pumpQuickAdd(tester);
    // As Android reports a window that has no focus yet, then has it.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.testTextInput.log.clear();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(
      tester.testTextInput.log.map((call) => call.method),
      contains('TextInput.show'),
    );
  }, variant: android);

  test('a draft keeps the id it was shown under, also when handed on', () {
    final store = testStore();
    const draft = QuickAddDraft(listId: 'list-einkauf', title: 'Zwiebeln');
    final named = QuickAddDraft.fromJson(draft.withId('w1').toJson());
    expect(named.addTo(store).id, 'w1');
    expect(store.taskById('w1')?.title, 'Zwiebeln');
    expect(draft.addTo(store).id, isNot('w1'));
  });
}
