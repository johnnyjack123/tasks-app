import 'package:flutter/cupertino.dart';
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

  Future<List<QuickAddDraft?>> pumpQuickAdd(WidgetTester tester) async {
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

  testWidgets('closing it hands back nothing', (tester) async {
    final done = await pumpQuickAdd(tester);
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(done, [null]);
  }, variant: android);
}
