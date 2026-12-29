import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/reminders/reminder_plan.dart';
import 'package:todo_app/platform/linux_agent.dart';
import 'package:todo_app/platform/task_link_channel.dart';

/// What the app leaves for `tasks_agent`. The agent itself is tested on
/// Linux, see test/linux/agent_test.py.
void main() {
  late Directory folder;
  late List<List<String>> started;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('linux_agent');
    started = [];
  });
  tearDown(() => folder.deleteSync(recursive: true));

  LinuxAgent agent({
    String executable = '/opt/tasks/tasks_agent',
    DateTime Function()? clock,
  }) => LinuxAgent(
    directory: '${folder.path}${Platform.pathSeparator}agent',
    autostart: '${folder.path}${Platform.pathSeparator}autostart',
    executable: executable,
    completeLabel: () => 'Erledigt',
    start: (executable, arguments) async =>
        started.add([executable, ...arguments]),
    clock: clock ?? DateTime.now,
  );

  File file(String path) => File('${folder.path}/$path');
  final entry = 'autostart/dev.todoapp.todo_app.agent.desktop';

  Reminder reminder(
    String task, {
    String title = 'Müll',
    bool follows = false,
    DateTime? at,
  }) => Reminder(
    taskId: task,
    at: at ?? DateTime.fromMillisecondsSinceEpoch(1781000000000),
    title: title,
    body: 'Privat',
    follows: follows,
  );

  test('the plan holds every reminder, as GLib reads it', () async {
    final first = reminder('a', title: ' C:\\neu\n\tund so');
    final second = reminder('b', follows: true);
    await agent().settle([first, second]);
    expect(file('agent/reminders.ini').readAsStringSync(), '''
[labels]
complete=Erledigt

[reminder ${first.id}]
at=1781000000000
task=a
title=\\sC:\\\\neu\\n\\tund so
body=Privat

[reminder ${second.id}]
at=1781000000000
task=b
title=Müll
body=Privat
follows=true
''');
    expect(file('agent/reminders.ini.part').existsSync(), isFalse);
  });

  test('starts the agent once there is something to do, and with every '
      'sign-in', () async {
    final agent_ = agent();
    await agent_.settle([]);
    expect(started, isEmpty);
    expect(file(entry).existsSync(), isFalse);

    await agent_.settle([reminder('a')]);
    await agent_.settle([reminder('a'), reminder('b')]);
    expect(started, [
      [
        '/opt/tasks/tasks_agent',
        '${folder.path}${Platform.pathSeparator}agent',
      ],
    ]);
    expect(
      file(entry).readAsStringSync(),
      contains('\nExec="/opt/tasks/tasks_agent" "'),
    );

    // It ended once the plan was empty.
    await agent_.settle([]);
    await agent_.settle([reminder('c')]);
    expect(started, hasLength(2));
  });

  test(
    'a reminder ahead starts the agent again once it may have ended',
    () async {
      var now = DateTime(2026, 12, 28, 9);
      final agent_ = agent(clock: () => now);
      final shown = reminder('a', at: DateTime(2026, 12, 28, 8));
      final at15 = reminder('b', at: DateTime(2026, 12, 28, 15));
      await agent_.settle([shown]);
      expect(started, hasLength(1));

      // Only a reminder from the past: the agent ended a minute later.
      await agent_.settle([shown, at15]);
      expect(started, hasLength(2));
      // It waits for 15:00 now.
      await agent_.settle([
        shown,
        at15,
        reminder('c', at: DateTime(2026, 12, 28, 12)),
      ]);
      expect(started, hasLength(2));

      // 15:00 has passed; a reminder for tomorrow needs it again.
      now = DateTime(2026, 12, 28, 16);
      await agent_.settle([
        shown,
        at15,
        reminder('d', at: DateTime(2026, 12, 29, 9)),
      ]);
      expect(started, hasLength(3));
    },
  );

  test('a sign-in entry the user switched off stays that way, unless the app '
      'has moved', () async {
    await agent().settle([reminder('a')]);
    final off = file(entry).readAsStringSync().replaceFirst(
      'X-GNOME-Autostart-enabled=true',
      'X-GNOME-Autostart-enabled=false',
    );
    file(entry).writeAsStringSync(off);
    await agent().settle([reminder('a')]);
    expect(file(entry).readAsStringSync(), off);

    await agent(
      executable: r'/home/a/100% $neu/tasks_agent',
    ).settle([reminder('a')]);
    expect(
      file(entry).readAsStringSync(),
      contains(
        '\n'
        r'Exec="/home/a/100%% \\$neu/tasks_agent" "',
      ),
    );
  });

  test('syncs in the background only with an account', () async {
    final agent_ = agent();
    await agent_.setSyncs(false);
    expect(file('agent/sync').existsSync(), isFalse);
    expect(started, isEmpty);
    await agent_.setSyncs(true);
    expect(file('agent/sync').existsSync(), isTrue);
    expect(started, hasLength(1));
    await agent_.setSyncs(false);
    expect(file('agent/sync').existsSync(), isFalse);
  });

  testWidgets('tasks opened and ticked off from outside come in', (
    tester,
  ) async {
    const channel = MethodChannel('todo_app/links');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => 'first');
    final seen = <String>[];
    final initial = await TaskLinkChannel.listen(
      open: (id) => seen.add('open $id'),
      complete: (id) => seen.add('complete $id'),
    );
    expect(initial, 'first');
    for (final call in const [
      MethodCall('open', 'a'),
      MethodCall('complete', 'b'),
      MethodCall('open'),
    ]) {
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(call),
        null,
      );
    }
    expect(seen, ['open a', 'complete b']);
  });
}
