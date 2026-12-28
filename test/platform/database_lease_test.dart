import 'dart:isolate';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/platform/database_lease.dart';

void main() {
  const name = 'dev.todoapp.tasks.database';
  tearDown(() => IsolateNameServer.removePortNameMapping(name));

  test('only one holds the database; the next gets it once released', () async {
    final first = await DatabaseLease.acquire();
    expect(first, isNotNull);
    final second = await DatabaseLease.acquire(
      timeout: const Duration(milliseconds: 800),
    );
    expect(second, isNull);
    first!.release();
    final third = await DatabaseLease.acquire();
    expect(third, isNotNull);
    third!.release();
  });

  test("the app's lease takes reminder ticks, others refuse them", () async {
    expect(await DatabaseLease.forwardCompletion('t1'), isFalse);

    final sync = await DatabaseLease.acquire();
    expect(await DatabaseLease.forwardCompletion('t1'), isFalse);
    sync!.release();

    final app = await DatabaseLease.acquire(app: true);
    final ticked = <String>[];
    // Before the tasks are loaded the tick waits.
    expect(await DatabaseLease.forwardCompletion('t1'), isTrue);
    expect(ticked, isEmpty);
    app!.onComplete = ticked.add;
    expect(ticked, ['t1']);
    expect(await DatabaseLease.forwardCompletion('t2'), isTrue);
    expect(ticked, ['t1', 't2']);
    app.release();
  });

  test('a holder that ended without letting go counts as gone', () async {
    // What an engine destroyed with its isolate leaves behind.
    final dead = ReceivePort();
    IsolateNameServer.registerPortWithName(dead.sendPort, name);
    dead.close();

    expect(await DatabaseLease.forwardCompletion('t1'), isFalse);
    final lease = await DatabaseLease.acquire(
      timeout: const Duration(seconds: 10),
    );
    expect(lease, isNotNull);
    lease!.release();
  });

  test('two short tries, as a waiting tick makes them, free a dead '
      "holder's name", () async {
    final dead = ReceivePort();
    IsolateNameServer.registerPortWithName(dead.sendPort, name);
    dead.close();

    // Each too short for two pings on its own.
    expect(await DatabaseLease.forwardCompletion('t1'), isFalse);
    final lease = await DatabaseLease.acquire(
      timeout: const Duration(seconds: 2),
    );
    expect(lease, isNotNull);
    lease!.release();
  });

  test('a holder too busy to answer one ping keeps the database', () async {
    // The app during its start or a large sync: it misses a ping, then
    // answers the next.
    final busy = ReceivePort();
    addTearDown(busy.close);
    var pings = 0;
    busy.listen((message) {
      if (++pings == 1) return;
      ((message as List).last as SendPort).send(true);
    });
    IsolateNameServer.registerPortWithName(busy.sendPort, name);
    addTearDown(() => IsolateNameServer.removePortNameMapping(name));

    final lease = await DatabaseLease.acquire(
      timeout: const Duration(seconds: 5),
    );
    expect(lease, isNull);
    expect(pings, greaterThan(1));
    expect(IsolateNameServer.lookupPortByName(name), busy.sendPort);
  });

  test(
    "the app's lease takes new tasks too, e.g. from the widget's +",
    () async {
      expect(await DatabaseLease.forwardNewTask('{}'), isFalse);
      final app = await DatabaseLease.acquire(app: true);
      final added = <String>[];
      expect(await DatabaseLease.forwardNewTask('{"title":"a"}'), isTrue);
      app!.onAdd = added.add;
      expect(await DatabaseLease.forwardNewTask('{"title":"b"}'), isTrue);
      expect(added, ['{"title":"a"}', '{"title":"b"}']);
      app.release();
    },
  );
}
