import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required bool busy,
    bool reduceMotion = false,
  }) {
    if (reduceMotion) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
    }
    return tester.pumpWidget(
      CupertinoApp(
        home: AppThemeHost(
          controller: ThemeController(),
          child: Center(
            child: AppIconButton(
              icon: AppIcons.sync,
              semanticLabel: 'Sync',
              busy: busy,
              onPressed: () {},
            ),
          ),
        ),
      ),
    );
  }

  double turns(WidgetTester tester) => tester
      .widget<RotationTransition>(
        find.descendant(
          of: find.byType(AppIconButton),
          matching: find.byType(RotationTransition),
        ),
      )
      .turns
      .value;

  testWidgets('a busy button turns, and comes to rest upright', (tester) async {
    await pump(tester, busy: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(turns(tester), greaterThan(0.1));

    await pump(tester, busy: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(turns(tester), greaterThan(0.1), reason: 'finishes the turn');
    await tester.pumpAndSettle();
    expect(turns(tester), 0);
  });

  testWidgets('with reduced motion a busy button stands still', (tester) async {
    await pump(tester, busy: true, reduceMotion: true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(turns(tester), 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
