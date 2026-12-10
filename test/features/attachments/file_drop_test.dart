import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/attachments/file_drop.dart';
import 'package:todo_app/features/tasks/ui/task_row.dart';

import '../../helpers/test_app.dart';

void main() {
  const channel = MethodChannel('todo_app/file_drag');

  Future<void> send(
    WidgetTester tester,
    String method,
    Offset at, [
    List<String>? paths,
  ]) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall(method, {'x': at.dx, 'y': at.dy, 'paths': ?paths}),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'files dropped on a task row attach to that task',
    (tester) async {
      final enabled = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'setEnabled') enabled.add(call.arguments);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );

      final drops = <(String, List<String>)>[];
      await pumpTestApp(
        tester,
        wrap: (app) => FileDropScope(
          onDrop: (taskId, paths) => drops.add((taskId, paths)),
          child: app,
        ),
      );
      await tapSidebar(tester, 'Privat');
      expect(enabled, [true]);

      final row = find.ancestor(
        of: find.text('Steuererklärung 2025 abschließen'),
        matching: find.byType(TaskRow),
      );
      final at = tester.getCenter(row);
      final controller = FileDropScope.maybeOf(tester.element(row))!;

      await send(tester, 'enter', at);
      expect(controller.hovered, 't2');
      await send(tester, 'leave', Offset.zero);
      expect(controller.hovered, isNull);

      final file = '${Directory.systemTemp.path}${Platform.pathSeparator}a.pdf';
      await send(tester, 'over', at);
      await send(tester, 'drop', at, [file]);
      expect(drops.single.$1, 't2');
      expect(drops.single.$2, [file]);
      expect(controller.hovered, isNull);

      // Outside any task: nothing to attach to.
      await send(tester, 'drop', const Offset(5, 5), [file]);
      expect(drops, hasLength(1));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
