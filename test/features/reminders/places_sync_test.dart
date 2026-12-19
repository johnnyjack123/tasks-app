import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/reminders/places_sync.dart';
import 'package:todo_app/features/reminders/saved_places.dart';
import 'package:todo_app/features/sync/dav_client.dart';

import '../../helpers/fake_caldav.dart';

void main() {
  const folder = 'Tasks/data/places/';
  late FakeCalDav server;
  var clock = DateTime.utc(2026, 12, 19, 12);

  setUp(() async {
    server = await FakeCalDav.start();
    clock = DateTime.utc(2026, 12, 19, 12);
  });
  tearDown(() => server.close());

  /// A device with its own saved places.
  SavedPlacesController device() =>
      SavedPlacesController(const [], () => clock);

  Future<void> sync(SavedPlacesController places) =>
      syncSavedPlaces(server.account, places);

  const home = SavedPlace(name: 'Zuhause', latitude: 51.05, longitude: 13.73);
  const work = SavedPlace(name: 'Arbeit', latitude: 51.0, longitude: 13.7);

  List<String> names(SavedPlacesController places) => [
    for (final place in places.places) place.name,
  ];

  Set<String> placeFiles() => {
    for (final path in server.files.keys)
      if (path.startsWith(folder) && path != folder)
        path.substring(folder.length),
  };

  Map<String, Object?> fileOf(String name) =>
      jsonDecode(server.fileText('$folder$name')!) as Map<String, Object?>;

  test(
    'places go up as readable files and come down on other devices',
    () async {
      final phone = device()
        ..save(home)
        ..save(work);
      await sync(phone);

      expect(placeFiles(), {'Zuhause.json', 'Arbeit.json'});
      expect(fileOf('Zuhause.json'), {
        'id': phone.places.first.id,
        'name': 'Zuhause',
        'latitude': 51.05,
        'longitude': 13.73,
        'modified': '2026-12-19T12:00:00.000Z',
      });
      expect(phone.state.changed, isEmpty);

      final laptop = device();
      await sync(laptop);
      expect(names(laptop), ['Zuhause', 'Arbeit']);
      expect(laptop.places, phone.places);

      // Nothing changed: one look at the folder, nothing sent.
      server.requests.clear();
      await sync(phone);
      await sync(laptop);
      expect(server.requests.map((r) => r.split(' ').first), [
        'PROPFIND',
        'PROPFIND',
      ]);
    },
  );

  test('a rename moves the file, a removal deletes it, and the other '
      'devices follow', () async {
    final phone = device()..save(home);
    await sync(phone);
    final laptop = device();
    await sync(laptop);

    clock = clock.add(const Duration(minutes: 1));
    phone.rename(phone.places.single, 'Daheim');
    await sync(phone);
    expect(placeFiles(), {'Daheim.json'});
    await sync(laptop);
    expect(names(laptop), ['Daheim']);
    expect(laptop.places.single.id, phone.places.single.id);

    laptop.remove(laptop.places.single);
    await sync(laptop);
    expect(placeFiles(), isEmpty);
    expect(laptop.state.removed, isEmpty);
    await sync(phone);
    expect(phone.places, isEmpty);
  });

  test('of a place changed on two devices before they synced, the later '
      'change wins, whichever syncs first', () async {
    for (final laterFirst in [false, true]) {
      server.files.removeWhere((path, _) => path.startsWith('Tasks/'));
      final phone = device()..save(home);
      await sync(phone);
      final laptop = device();
      await sync(laptop);

      clock = clock.add(const Duration(minutes: 1));
      phone.rename(phone.places.single, 'Daheim');
      clock = clock.add(const Duration(minutes: 1));
      laptop.rename(laptop.places.single, 'Heim');

      final order = laterFirst ? [laptop, phone] : [phone, laptop];
      for (final places in [...order, ...order]) {
        await sync(places);
      }
      expect(names(phone), ['Heim'], reason: 'later first: $laterFirst');
      expect(names(laptop), ['Heim']);
      expect(placeFiles(), {'Heim.json'});
    }
  });

  test('a change here wins over a removal elsewhere', () async {
    final phone = device()..save(home);
    await sync(phone);
    final laptop = device();
    await sync(laptop);

    laptop.remove(laptop.places.single);
    await sync(laptop);
    phone.rename(phone.places.single, 'Daheim');
    await sync(phone);
    expect(placeFiles(), {'Daheim.json'});

    await sync(laptop);
    expect(names(laptop), ['Daheim']);
  });

  test('a place removed here but changed elsewhere since comes back', () async {
    final phone = device()..save(home);
    await sync(phone);
    final laptop = device();
    await sync(laptop);

    laptop.remove(laptop.places.single);
    clock = clock.add(const Duration(minutes: 1));
    phone.save(home.copyWith(name: 'Zuhause'));
    await sync(phone);
    await sync(laptop);
    expect(names(laptop), ['Zuhause']);
    expect(placeFiles(), {'Zuhause.json'});
  });

  test('places saved on two devices before they synced become one', () async {
    // As stored before places synced: a list without ids.
    final old = jsonEncode([home.toJson()]);
    final phone = device()..state = PlacesState.decode(old);
    final laptop = device()
      ..state = PlacesState.decode(
        jsonEncode([home.copyWith(name: 'Zuhause').toJson()]),
      );
    expect(phone.state.changed, {phone.places.single.id});

    await sync(phone);
    await sync(laptop);
    expect(placeFiles(), {'Zuhause.json'});
    expect(laptop.places.single.id, phone.places.single.id);
    expect(laptop.state.changed, isEmpty);
  });

  test('a missing folder brings everything up again', () async {
    final phone = device()
      ..save(home)
      ..save(work);
    await sync(phone);
    server.files.removeWhere((path, _) => path.startsWith('Tasks/data/'));

    await sync(phone);
    expect(names(phone), ['Zuhause', 'Arbeit']);
    expect(placeFiles(), {'Zuhause.json', 'Arbeit.json'});
  });

  test('other files in the folder are left alone', () async {
    final phone = device()..save(home);
    await sync(phone);
    server.putFile('${folder}Notizen.txt', 'Hallo');
    server.putFile('${folder}kaputt.json', '{"name": 3}');

    final laptop = device();
    await sync(laptop);
    expect(names(laptop), ['Zuhause']);
    expect(placeFiles(), {'Zuhause.json', 'Notizen.txt', 'kaputt.json'});
  });

  test('a place saved elsewhere under a name taken here is read first, '
      'then merged', () async {
    final laptop = device()..save(work.copyWith(name: 'Zuhause'));
    await sync(laptop);
    clock = clock.add(const Duration(minutes: 1));
    final phone = device()..save(home);
    await sync(phone);
    // The phone's is newer: it goes over the laptop's, under its id.
    expect(placeFiles(), {'Zuhause.json'});
    expect(fileOf('Zuhause.json')['latitude'], 51.05);
    expect(phone.places.single.id, laptop.places.single.id);
    await sync(laptop);
    expect(laptop.places.single.latitude, 51.05);

    // The other way round, the older one gives way.
    clock = clock.add(const Duration(minutes: 1));
    final tablet = device()..save(work.copyWith(name: 'Arbeit'));
    clock = clock.add(const Duration(minutes: 1));
    laptop.save(home.copyWith(name: 'Arbeit'));
    await sync(laptop);
    await sync(tablet);
    expect(tablet.places.map((p) => (p.name, p.latitude)), [
      ('Zuhause', 51.05),
      ('Arbeit', 51.05),
    ]);
  });

  test('edits made during a sync stay for the next one', () async {
    final phone = device()..save(home);
    final before = phone.state;
    final dav = DavClient(server.account);
    addTearDown(dav.close);
    final after = await syncPlaces(
      before,
      NextcloudPlaceFiles(dav, server.account),
    );
    phone.rename(phone.places.single, 'Daheim');
    phone.applySync(before, after);

    expect(names(phone), ['Daheim']);
    expect(phone.state.changed, {phone.places.single.id});
    expect(phone.state.files[phone.places.single.id]?.name, 'Zuhause.json');

    await sync(phone);
    expect(placeFiles(), {'Daheim.json'});
    expect(phone.state.changed, isEmpty);
  });

  test('file names follow the place names as far as files allow', () {
    String name(String place) => placeFileName(
      SavedPlace(id: 'abc', name: place, latitude: 0, longitude: 0),
    );
    expect(name('Zuhause'), 'Zuhause.json');
    expect(name('Büro: 3/4'), 'Büro 3 4.json');
    expect(name('...'), 'abc.json');
  });
}
