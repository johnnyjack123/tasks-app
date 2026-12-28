import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/shell/start_failure_app.dart';

void main() {
  testWidgets('a start that failed says so, with what went wrong', (
    tester,
  ) async {
    await tester.pumpWidget(
      StartFailureApp(error: StateError('the database is damaged')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tasks could not start'), findsOneWidget);
    expect(find.textContaining('the database is damaged'), findsOneWidget);
    expect(find.text('Quit'), findsOneWidget);
  });
}
