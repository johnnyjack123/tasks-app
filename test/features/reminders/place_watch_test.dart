import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/reminders/geofences.dart';
import 'package:todo_app/features/reminders/place_watch.dart';
import 'package:todo_app/features/reminders/saved_places.dart';
import 'package:todo_app/features/reminders/windows_places.dart';
import 'package:todo_app/features/shell/task_links.dart';
import 'package:todo_app/features/shell/task_services.dart';
import 'package:todo_app/features/sync/background_sync.dart';
import 'package:todo_app/features/sync/ics/ics.dart';
import 'package:todo_app/features/sync/ics/vtodo.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/platform/secret_cipher.dart';

import '../../helpers/test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var now = DateTime(2026, 12, 19, 9);
  late TaskStore store;

  const list = TaskList(
    id: 'l',
    name: 'Privat',
    color: ListColor.blue,
    icon: ListIcon.house,
    sortOrder: 0,
  );
  // A radius of 100 m around a shop.
  const shop = TaskLocation(
    title: 'Markt',
    latitude: 51.05,
    longitude: 13.74,
    radius: 100,
  );

  setUp(() {
    now = DateTime(2026, 12, 19, 9);
    store = TaskStore(lists: const [list], tasks: const [], clock: () => now);
  });

  String body(TaskList list, Task task) => list.name;

  Task add(String title, {TaskLocation? location, DateTime? due}) {
    final task = store.addTask(listId: 'l', title: title);
    store.updateTask(task.id, location: location ?? shop, dueDate: due);
    return store.taskById(task.id)!;
  }

  /// [metres] north of the shop, give or take [accuracy].
  PlacePosition north(double metres, {double accuracy = 30}) => (
    latitude: shop.latitude + metres / 111195,
    longitude: shop.longitude,
    accuracy: accuracy,
  );

  group('reminded on one device', () {
    test('syncs as the alarm\'s ACKNOWLEDGED, and a changed place reminds '
        'again', () {
      final at = DateTime.utc(2026, 12, 19, 8, 15, 30, 250);
      final reminded = shop.acknowledgedAt(at);
      expect(reminded.acknowledged, DateTime.utc(2026, 12, 19, 8, 15, 30));
      expect(TaskLocation.fromJson(reminded.toJson()), reminded);
      expect(reminded.copyWith(radius: 200).acknowledged, isNull);
      expect(reminded.samePlaceAs(shop), isTrue);

      final task = Task(
        id: 't',
        listId: 'l',
        title: 'Milch',
        sortOrder: 0,
        location: reminded,
      );
      final ics = writeTaskIcs(task, now: DateTime.utc(2026, 12, 19));
      final alarm = IcsComponent.parse(
        ics,
      ).component('VTODO')!.component('VALARM')!;
      expect(alarm.property('ACKNOWLEDGED')?.value, '20261219T081530Z');
      expect(taskFromIcs(ics, listId: 'l')!.location, reminded);

      // Untouched by other apps that do not know it.
      final plain = writeTaskIcs(
        task.copyWith(location: shop),
        now: DateTime.utc(2026, 12, 19),
      );
      expect(plain, isNot(contains('ACKNOWLEDGED')));
    });

    test(
      'is watched nowhere any more, until a repeating task\'s next date',
      () {
        final undated = add('Eier');
        final dated = add('Brot', due: DateTime(2026, 12, 19));
        for (final task in [undated, dated]) {
          store.updateTask(
            task.id,
            location: shop.acknowledgedAt(DateTime(2026, 12, 19, 8)),
          );
        }
        expect(wantedGeofences(store, body: body), isEmpty);

        // Reminded before its date came: that was for an earlier one.
        store.updateTask(dated.id, dueDate: DateTime(2026, 12, 26));
        expect(wantedGeofences(store, body: body).map((f) => f.title), [
          'Brot',
        ]);
      },
    );

    test('on Android, is marked on the task when the app next looks', () async {
      final undated = add('Eier');
      final dated = add('Brot', due: DateTime(2026, 12, 19));
      final moved = add('Käse');
      store.updateTask(
        moved.id,
        location: const TaskLocation(
          title: 'Woanders',
          latitude: 1,
          longitude: 2,
        ),
      );
      final at = DateTime(2026, 12, 19, 8, 30);
      Map<String, Object?> fired(Task task, {int? notBefore}) => {
        'id': task.id,
        'latitude': shop.latitude,
        'longitude': shop.longitude,
        'leaving': false,
        'notBefore': notBefore ?? 0,
        'at': at.millisecondsSinceEpoch,
      };
      final calls = <String>[];
      final channel = const MethodChannel('test/geofences');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            if (call.method != 'takeFired') return null;
            return jsonEncode([
              fired(undated),
              fired(
                dated,
                notBefore: DateTime(2026, 12, 19).millisecondsSinceEpoch,
              ),
              // The place changed since.
              fired(moved),
            ]);
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      final scheduler = GeofenceScheduler(
        store: store,
        body: body,
        channel: channel,
      );
      await scheduler.update();
      expect(calls, ['takeFired', 'set']);
      expect(store.taskById(undated.id)!.location!.acknowledged, at.toUtc());
      expect(store.taskById(dated.id)!.location!.acknowledged, at.toUtc());
      expect(store.taskById(moved.id)!.location!.acknowledged, isNull);
      expect(wantedGeofences(store, body: body).map((f) => f.title), ['Käse']);
    });

    test('on Android, keeps a reminder held for the unlock while its task '
        'stands there', () async {
      final eggs = add('Eier');
      final bread = add('Brot');
      final sent = <Map<String, Object?>>[];
      var fired = [eggs];
      final channel = const MethodChannel('test/geofences');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'set') {
              sent.add(
                jsonDecode(call.arguments as String) as Map<String, Object?>,
              );
              return null;
            }
            final report = jsonEncode([
              for (final task in fired)
                {
                  'id': task.id,
                  'latitude': shop.latitude,
                  'longitude': shop.longitude,
                  'leaving': false,
                  'notBefore': 0,
                  'at': DateTime(2026, 12, 19, 8).millisecondsSinceEpoch,
                },
            ]);
            fired = [];
            return report;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final scheduler = GeofenceScheduler(
        store: store,
        body: body,
        channel: channel,
      );
      List<Object?> ids(String part) => [
        for (final fence in sent.last[part]! as List<Object?>)
          (fence! as Map<String, Object?>)['id'],
      ];

      // The phone is locked: Android holds the reminder of "Eier" while
      // the app marks it reminded and stops watching its place.
      await scheduler.update();
      expect(ids('fences'), [bread.id]);
      expect(ids('reminded'), [eggs.id]);

      // Done meanwhile: the held reminder may go.
      store.setCompleted(eggs.id, true);
      await scheduler.update();
      expect(ids('reminded'), isEmpty);
    });
  });

  group('a PC', () {
    test('tells inside from outside as far as the position allows', () {
      expect(sideOf(shop, north(50)), PlaceSide.inside);
      expect(sideOf(shop, north(150)), PlaceSide.outside);
      // Kilometres off, however vague: outside.
      expect(sideOf(shop, north(5000, accuracy: 2000)), PlaceSide.outside);
      // Close, but too vague to tell.
      expect(sideOf(shop, north(120, accuracy: 300)), isNull);
      // As vague as Wi-Fi tends to be: enough to tell.
      expect(sideOf(shop, north(60, accuracy: 110)), PlaceSide.inside);
      expect(sideOf(shop, north(180, accuracy: 110)), PlaceSide.outside);
      // Vague, but all of it inside a large place.
      expect(
        sideOf(shop.copyWith(radius: 1000), north(100, accuracy: 300)),
        PlaceSide.inside,
      );
    });

    test('reminds on the way in or out, not for being there at first', () {
      final arrive = add('Milch');
      final leave = add(
        'Licht aus',
        location: shop.copyWith(trigger: LocationTrigger.leaving),
      );
      final fences = wantedGeofences(store, body: body);
      Set<String> due(PlaceCheck check) => {
        for (final fence in check.due) fence.taskId,
      };

      final first = checkPlaces(fences, north(20), const {}, now);
      expect(due(first), isEmpty);
      final out = checkPlaces(fences, north(400), first.sides, now);
      expect(due(out), {leave.id});
      // An unclear look keeps what the last found.
      final vague = checkPlaces(
        fences,
        north(120, accuracy: 300),
        out.sides,
        now,
      );
      expect(due(vague), isEmpty);
      expect(vague.sides, out.sides);
      final back = checkPlaces(fences, north(10), vague.sides, now);
      expect(due(back), {arrive.id});
      // No position at all: the same.
      expect(checkPlaces(fences, null, back.sides, now).sides, back.sides);
    });

    test('a place of a task with a date counts from then, also if the PC is '
        'already there', () {
      final task = add('Brot', due: DateTime(2026, 12, 20));
      final fences = wantedGeofences(store, body: body);
      final before = checkPlaces(fences, north(10), const {}, now);
      expect(before.due, isEmpty);
      expect(before.sides, isEmpty);

      final then = checkPlaces(
        fences,
        north(10),
        before.sides,
        DateTime(2026, 12, 20, 0, 5),
      );
      expect(then.due.single.taskId, task.id);
    });

    test('a look reminds, marks the task and remembers the sides', () async {
      final task = add('Milch');
      String? sides;
      final shown = <String>[];
      var at = north(400);
      final watch = PlaceWatch(
        store: store,
        body: body,
        position: () async => at,
        notify: (fence) async => shown.add('${fence.title} · ${fence.body}'),
        loadSides: () async => sides,
        saveSides: (value) async => sides = value,
        clock: () => now,
      );

      await watch.check();
      expect(shown, isEmpty);
      expect(decodeSides(sides).values, [PlaceSide.outside]);

      at = north(30);
      now = now.add(const Duration(minutes: 5));
      await watch.check();
      expect(shown, ['Milch · Privat']);
      expect(store.taskById(task.id)!.location!.acknowledged, now.toUtc());
      // Reminded: not watched any more, here or elsewhere.
      expect(decodeSides(sides), isEmpty);

      await watch.check();
      expect(shown, hasLength(1));
    });

    test('without places to watch, no position is asked for', () async {
      var asked = false;
      await PlaceWatch(
        store: store,
        body: body,
        position: () async {
          asked = true;
          return null;
        },
        notify: (_) async {},
        loadSides: () async => null,
        saveSides: (_) async {},
      ).check();
      expect(asked, isFalse);
    });

    test('the background run looks also without an account, and keeps the '
        'mark', () async {
      final db = TaskDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final setup = await TaskPersistence.open(db);
      final saved = setup.createStore();
      final privat = saved.addList(name: 'Privat', color: ListColor.blue);
      final task = saved.addTask(listId: privat.id, title: 'Milch');
      saved.updateTask(task.id, location: shop);
      await setup.flush();

      final result = await runBackgroundSync(
        db: db,
        cipher: _Cipher(),
        notifications: () async => null,
        beforeSync: (store, _) async => acknowledgePlace(
          store,
          taskId: task.id,
          latitude: shop.latitude,
          longitude: shop.longitude,
          trigger: LocationTrigger.arriving,
          at: DateTime.utc(2026, 12, 19, 8),
        ),
      );
      expect(result, BackgroundSyncResult.noAccount);
      final reopened = (await TaskPersistence.open(db)).createStore();
      expect(
        reopened.taskById(task.id)!.location!.acknowledged,
        DateTime.utc(2026, 12, 19, 8),
      );
    });
  });
  group('on Windows', () {
    const channel = MethodChannel('todo_app/location');
    late List<String> calls;
    var access = 'allowed';

    setUp(() {
      calls = [];
      access = 'allowed';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            return switch (call.method) {
              'access' => access,
              'position' => {
                'latitude': 51.0,
                'longitude': 13.7,
                'accuracy': 40.0,
              },
              _ => null,
            };
          });
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    testWidgets('a place is picked from the saved ones, without a search', (
      tester,
    ) async {
      final links = TaskLinks();
      final places = WindowsPlaces(watching: ValueNotifier(false));
      final saved = SavedPlacesController([
        const SavedPlace(name: 'Zuhause', latitude: 51.05, longitude: 13.74),
      ]);
      final store = await pumpTestApp(
        tester,
        size: const Size(1100, 1000),
        taskLinks: links,
        wrap: (app) =>
            TaskServices(places: places, savedPlaces: saved, child: app),
      );
      final task = store.addTask(
        listId: store.lists.first.id,
        title: 'Blumen gießen',
      );
      links.open(task.id);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ort'));
      await tester.pumpAndSettle();
      expect(find.text('Adresse oder Ort'), findsNothing);
      expect(
        find.textContaining('Damit auch dieser PC erinnert'),
        findsOneWidget,
      );
      await tester.tap(find.text('Zuhause'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diesen Ort verwenden'));
      await tester.pumpAndSettle();
      expect(store.taskById(task.id)!.location?.title, 'Zuhause');
      // This PC does not check places: the phone reminds.
      expect(
        find.textContaining('Erinnert auf deinem Android-Handy'),
        findsOneWidget,
      );

      // The current position, without an address to name it by.
      expect(await places.currentPosition(), (latitude: 51.0, longitude: 13.7));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('the settings turn the checks on and lead to Windows\' '
        'setting when it withholds the location', (tester) async {
      access = 'denied';
      final watching = ValueNotifier(false);
      final places = WindowsPlaces(watching: watching);
      await pumpTestApp(
        tester,
        size: const Size(1100, 2000),
        wrap: (app) => TaskServices(
          places: places,
          savedPlaces: SavedPlacesController(),
          child: app,
        ),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Orte auf diesem PC prüfen'));
      expect(find.text('Einstellungen öffnen'), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(AppFormRow, 'Orte auf diesem PC prüfen'),
          matching: find.byType(AppSwitch),
        ),
      );
      await tester.pumpAndSettle();
      expect(watching.value, isTrue);
      expect(places.remindsHere, isTrue);
      expect(find.text('Einstellungen öffnen'), findsOneWidget);

      await tester.tap(find.text('Einstellungen öffnen'));
      await tester.pumpAndSettle();
      expect(calls, containsAllInOrder(['access', 'access', 'openSettings']));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  });
}

class _Cipher implements SecretCipher {
  @override
  Future<String> seal(String secret) async => secret;

  @override
  Future<String?> open(String sealed) async => sealed;

  @override
  Future<void> forget(String sealed) async {}
}
