import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';

void main() {
  Future<TextCapitalization> capitalizationOf(
    WidgetTester tester,
    Widget field,
  ) async {
    await tester.pumpWidget(
      CupertinoApp(
        home: AppThemeHost(
          controller: ThemeController(),
          child: CupertinoPageScaffold(child: Center(child: field)),
        ),
      ),
    );
    return tester
        .widget<EditableText>(find.byType(EditableText))
        .textCapitalization;
  }

  testWidgets('a phone keyboard starts sentences with a capital, but not '
      'in passwords or addresses', (tester) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    expect(
      await capitalizationOf(tester, AppInlineTextField(controller: text)),
      TextCapitalization.sentences,
    );
    expect(
      await capitalizationOf(tester, AppTextArea(controller: text)),
      TextCapitalization.sentences,
    );
    expect(
      await capitalizationOf(
        tester,
        AppTextField(controller: text, label: 'Name'),
      ),
      TextCapitalization.sentences,
    );
    expect(
      await capitalizationOf(
        tester,
        AppTextField(controller: text, label: 'Passwort', obscureText: true),
      ),
      TextCapitalization.none,
    );
    expect(
      await capitalizationOf(
        tester,
        AppTextField(
          controller: text,
          label: 'Server',
          keyboardType: TextInputType.url,
        ),
      ),
      TextCapitalization.none,
    );
  });
}
