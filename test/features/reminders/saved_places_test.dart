import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/reminders/geofences.dart';
import 'package:todo_app/features/reminders/saved_places.dart';
import 'package:todo_app/features/settings/app_settings_store.dart';
import 'package:todo_app/features/shell/task_services.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/features/tasks/ui/task_row.dart';

import '../../helpers/test_app.dart';

void main() {
  const home = SavedPlace(
    name: 'Zuhause',
    latitude: 51.0504,
    longitude: 13.7373,
    address: 'Altmarkt 1, Dresden',
  );
  const work = SavedPlace(name: 'Arbeit', latitude: 51.0, longitude: 13.7);

  Attachment file(String name) => Attachment(
    name: name,
    url: Uri.parse('https://cloud.example.com/f/$name'),
    size: 10,
  );

  TaskLocation at(double latitude, double longitude, {String title = ''}) =>
      TaskLocation(title: title, latitude: latitude, longitude: longitude);

  test('a place a few metres off is the saved one; farther, it is not', () {
    final places = SavedPlacesController([home, work]);
    // About 30 m north: a geocoder's address of the same house.
    expect(places.placeOf(at(51.05067, 13.7373))?.name, 'Zuhause');
    // About 110 m north: the neighbours.
    expect(places.placeOf(at(51.0514, 13.7373)), isNull);
    expect(
      places.nameOf(at(51.0514, 13.7373, title: 'Neumarkt 2')),
      'Neumarkt 2',
    );
    expect(places.nameOf(at(51.0504, 13.7373, title: 'Altmarkt 1')), 'Zuhause');
  });

  test('saving under a name replaces the place of that name; renaming and '
      'removing change only the one', () {
    final places = SavedPlacesController([home, work]);
    var told = 0;
    places.addListener(() => told++);

    final workId = places.places.last.id;
    places.save(home.copyWith(name: 'Arbeit'));
    expect(places.places.map((p) => p.name), ['Zuhause', 'Arbeit']);
    expect(places.places.last.latitude, home.latitude);
    // The same place to other devices, changed.
    expect(places.places.last.id, workId);

    places.rename(places.places.first, 'Daheim');
    expect(places.places.map((p) => p.name), ['Daheim', 'Arbeit']);
    places.remove(places.places.last);
    expect(places.places.map((p) => p.name), ['Daheim']);
    expect(told, 3);
  });

  test('a saved place picked for a task carries its name', () {
    final location = home.toLocation(trigger: LocationTrigger.leaving);
    expect(location.title, 'Zuhause');
    expect(location.trigger, LocationTrigger.leaving);
    expect((location.latitude, location.longitude), (51.0504, 13.7373));
  });

  test('places survive a restart; unreadable ones are forgotten', () async {
    final db = TaskDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final settings = AppSettingsStore(db);
    final places = SavedPlacesController();
    await settings.bindPlaces(places);
    places.save(home);
    places.save(work);
    await pumpEventQueue();

    final again = SavedPlacesController();
    await settings.bindPlaces(again);
    expect(again.places, places.places);
    expect(again.places.map((p) => (p.name, p.latitude)), [
      ('Zuhause', home.latitude),
      ('Arbeit', work.latitude),
    ]);
    expect(again.state, places.state);

    expect(PlacesState.decode('not json').places, isEmpty);
    expect(PlacesState.decode(null).places, isEmpty);
  });

  testWidgets('a row shows its place, under its saved name, and its files', (
    tester,
  ) async {
    final store = testStore()
      ..updateTask(
        't12',
        location: at(51.05067, 13.7373, title: 'Altmarkt 1, Dresden'),
        attachments: [file('Liste.pdf'), file('Foto.jpg')],
      )
      ..updateTask(
        't11',
        location: const TaskLocation(
          title: 'Bahnhof',
          latitude: 50,
          longitude: 13,
          trigger: LocationTrigger.leaving,
        ),
        attachments: [file('Ticket.pdf')],
      );
    final places = SavedPlacesController([home]);
    await pumpTestApp(
      tester,
      store: store,
      wrap: (app) => TaskServices(savedPlaces: places, child: app),
    );
    await tapSidebar(tester, 'Einkaufen');

    // The row reads as one; the clip names its files within it.
    Finder said(String label) => find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == label,
    );
    Finder inRow(String title, Finder finder) => find.descendant(
      of: find.ancestor(of: find.text(title), matching: find.byType(TaskRow)),
      matching: finder,
    );
    final tomatoes = store.taskById('t12')!.title;
    final other = store.taskById('t11')!.title;
    expect(inRow(tomatoes, find.text('Bei Ankunft: Zuhause')), findsOneWidget);
    expect(inRow(tomatoes, said('2 Anhänge')), findsOneWidget);
    expect(inRow(other, find.text('Beim Verlassen: Bahnhof')), findsOneWidget);
    expect(inRow(other, said('1 Anhang')), findsOneWidget);

    // Renamed in the settings, the row follows.
    places.rename(home, 'Daheim');
    await tester.pump();
    expect(inRow(tomatoes, find.text('Bei Ankunft: Daheim')), findsOneWidget);
  });

  testWidgets('a place found for a task is saved there under a name, which '
      'the task takes', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('todo_app/geofences'), (
          call,
        ) async {
          return switch (call.method) {
            'hasPermission' => true,
            'search' => [
              {
                'title': 'Wochenmarkt, Altmarkt 3, Dresden',
                'latitude': 51.0502,
                'longitude': 13.7381,
              },
            ],
            _ => null,
          };
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('todo_app/geofences'),
            null,
          ),
    );
    final store = testStore();
    final places = SavedPlacesController([home]);
    await pumpTestApp(
      tester,
      size: const Size(390, 760),
      store: store,
      wrap: (app) => TaskServices(
        places: GeofenceScheduler(store: store, body: (list, task) => ''),
        savedPlaces: places,
        child: app,
      ),
    );
    await tapSidebar(tester, 'Einkaufen');
    await tester.timedDragFrom(
      tester.getCenter(find.text('Tomaten')),
      const Offset(-250, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ort'));
    await tester.tap(find.text('Ort'));
    await tester.pumpAndSettle();

    // Saved places come first, to pick without searching.
    expect(find.text('Gespeicherte Orte'), findsOneWidget);
    expect(find.text('Altmarkt 1, Dresden'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(CupertinoTextField, 'Adresse oder Ort'),
      'Wochenmarkt',
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wochenmarkt, Altmarkt 3, Dresden'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ort speichern'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(CupertinoTextField, 'z. B. Zuhause'),
      'Markt',
    );
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.text('Gewählt: Markt'), findsOneWidget);
    expect(find.text('Ort speichern'), findsNothing);
    await tester.tap(find.text('Diesen Ort verwenden'));
    await tester.pumpAndSettle();

    expect(places.places.map((p) => (p.name, p.address)), [
      ('Zuhause', 'Altmarkt 1, Dresden'),
      ('Markt', 'Wochenmarkt, Altmarkt 3, Dresden'),
    ]);
    final location = store.taskById('t12')!.location!;
    expect((location.title, location.latitude), ('Markt', 51.0502));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('a place is saved from the settings, without a task', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('todo_app/geofences'), (
          call,
        ) async {
          return switch (call.method) {
            'hasPermission' => true,
            'search' => [
              {
                'title': 'Prager Straße 10, Dresden',
                'latitude': 51.0459,
                'longitude': 13.7380,
              },
            ],
            _ => null,
          };
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('todo_app/geofences'),
            null,
          ),
    );
    final store = testStore();
    final places = SavedPlacesController([home]);
    await pumpTestApp(
      tester,
      size: const Size(390, 760),
      store: store,
      wrap: (app) => TaskServices(
        places: GeofenceScheduler(store: store, body: (list, task) => ''),
        savedPlaces: places,
        child: app,
      ),
    );
    await tester.tap(find.bySemanticsLabel('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ort hinzufügen'));
    await tester.tap(find.text('Ort hinzufügen'));
    await tester.pumpAndSettle();

    // Only finding and naming: no trigger, no saved places to pick.
    expect(find.text('Neuer Ort'), findsOneWidget);
    expect(find.text('Ankommen'), findsNothing);
    await tester.enterText(
      find.widgetWithText(CupertinoTextField, 'Adresse oder Ort'),
      'Prager',
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prager Straße 10, Dresden'));
    await tester.pumpAndSettle();
    // Saving waits for a name.
    final save = find.widgetWithText(AppButton, 'Speichern');
    expect(tester.widget<AppButton>(save).onPressed, isNull);
    await tester.enterText(
      find.widgetWithText(CupertinoTextField, 'z. B. Zuhause'),
      'Büro',
    );
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text('Neuer Ort'), findsNothing);
    expect(places.places.map((p) => (p.name, p.address)), [
      ('Zuhause', 'Altmarkt 1, Dresden'),
      ('Büro', 'Prager Straße 10, Dresden'),
    ]);
    expect(find.text('Büro'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  test('the location log comes from Android, and none where it cannot be '
      'read', () async {
    const channel = MethodChannel('todo_app/geofences');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final places = GeofenceScheduler(
      store: testStore(),
      body: (list, task) => '',
    );

    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'placeLog' ? 'Tasks place log' : null,
    );
    expect(await places.log(), 'Tasks place log');

    messenger.setMockMethodCallHandler(
      channel,
      (call) async => throw PlatformException(code: 'io'),
    );
    expect(await places.log(), isNull);

    messenger.setMockMethodCallHandler(channel, null);
    expect(await places.log(), isNull);
  });
}
