import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';

import '../../helpers/test_app.dart';

void main() {
  testWidgets('the Google import is reached from the settings and asks '
      'for the OAuth client before signing in', (tester) async {
    await pumpTestApp(tester, size: const Size(1100, 900));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    final open = find.text('Aus Google Tasks importieren …');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.text('Aus Google Tasks importieren'), findsOneWidget);

    AppButton signIn() => tester.widget<AppButton>(
      find.widgetWithText(AppButton, 'Mit Google anmelden …'),
    );
    expect(signIn().onPressed, isNull);

    final fields = find.descendant(
      of: find.byType(AppModalPanel).last,
      matching: find.byType(EditableText),
    );
    await tester.enterText(fields.at(0), 'id.apps.googleusercontent.com');
    await tester.enterText(fields.at(1), 'secret');
    await tester.pump();
    expect(signIn().onPressed, isNotNull);
    expect(find.text('Tasks.json wählen …'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
