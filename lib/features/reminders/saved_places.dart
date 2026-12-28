import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../tasks/domain/models.dart';

/// A place kept under a name of the user's choosing, such as "Home", to
/// pick again for location reminders.
@immutable
class SavedPlace {
  const SavedPlace({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.address = '',
    this.id = '',
    this.modified,
  });

  factory SavedPlace.fromJson(Map<String, Object?> json) => SavedPlace(
    id: json['id'] as String? ?? '',
    name: json['name'] as String,
    latitude: (json['lat'] as num).toDouble(),
    longitude: (json['lon'] as num).toDouble(),
    address: json['address'] as String? ?? '',
    modified: switch (json['modified']) {
      final int ms => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
      _ => null,
    },
  );

  /// Stays the same through renames and on every device; given when the
  /// place is saved ([SavedPlacesController.save]), empty before.
  final String id;
  final String name;
  final double latitude;
  final double longitude;

  /// What the geocoder called it, shown beneath the name; may be empty.
  final String address;

  /// When the place was last changed, on whichever device; decides between
  /// two changes to it made before either synced. Null for places saved
  /// before they synced, which count as older than any change.
  final DateTime? modified;

  SavedPlace copyWith({String? name, String? id, DateTime? modified}) =>
      SavedPlace(
        id: id ?? this.id,
        name: name ?? this.name,
        latitude: latitude,
        longitude: longitude,
        address: address,
        modified: modified ?? this.modified,
      );

  /// A location reminder at this place, under its name, so that is what the
  /// task shows here and on other devices.
  TaskLocation toLocation({LocationTrigger? trigger}) => TaskLocation(
    title: name,
    latitude: latitude,
    longitude: longitude,
    trigger: trigger ?? LocationTrigger.arriving,
  );

  Map<String, Object?> toJson() => {
    if (id.isNotEmpty) 'id': id,
    'name': name,
    'lat': latitude,
    'lon': longitude,
    if (address.isNotEmpty) 'address': address,
    if (modified case final at?) 'modified': at.millisecondsSinceEpoch,
  };

  @override
  bool operator ==(Object other) =>
      other is SavedPlace &&
      other.id == id &&
      other.name == name &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.address == address &&
      other.modified == modified;

  @override
  int get hashCode =>
      Object.hash(id, name, latitude, longitude, address, modified);
}

/// The file of a saved place in the user's files, as this device last saw
/// or wrote it.
@immutable
class PlaceFile {
  const PlaceFile(this.name, this.etag, [this.modified]);

  factory PlaceFile.fromJson(Map<String, Object?> json) => PlaceFile(
    json['file'] as String,
    json['etag'] as String?,
    switch (json['modified']) {
      final int ms => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
      _ => null,
    },
  );

  /// The file's name in the places folder, e.g. "Home.json".
  final String name;
  final String? etag;

  /// [SavedPlace.modified] of the version in the file.
  final DateTime? modified;

  Map<String, Object?> toJson() => {
    'file': name,
    'etag': ?etag,
    if (modified case final at?) 'modified': at.millisecondsSinceEpoch,
  };

  @override
  bool operator ==(Object other) =>
      other is PlaceFile &&
      other.name == name &&
      other.etag == etag &&
      other.modified == modified;

  @override
  int get hashCode => Object.hash(name, etag, modified);
}

/// The saved places with what syncing them needs: where each one's file
/// is, which changed here since, and which were removed here while their
/// file is still to go.
@immutable
class PlacesState {
  PlacesState({
    List<SavedPlace> places = const [],
    Map<String, PlaceFile> files = const {},
    Set<String> changed = const {},
    Map<String, PlaceFile> removed = const {},
  }) : places = List.unmodifiable(places),
       files = Map.unmodifiable(files),
       changed = Set.unmodifiable(changed),
       removed = Map.unmodifiable(removed);

  /// [places] as never synced: each with an id, each still to upload.
  factory PlacesState.unsynced(List<SavedPlace> places) {
    final withIds = [
      for (final place in places)
        place.id.isEmpty ? place.copyWith(id: newUid()) : place,
    ];
    return PlacesState(
      places: withIds,
      changed: {for (final place in withIds) place.id},
    );
  }

  /// The state stored by [encode]; a list of places from before places
  /// synced counts as never synced; anything unreadable as no places.
  factory PlacesState.decode(String? json) {
    if (json == null) return PlacesState();
    try {
      final data = jsonDecode(json);
      if (data is List) {
        return PlacesState.unsynced([
          for (final item in data)
            if (item is Map<String, Object?>) SavedPlace.fromJson(item),
        ]);
      }
      final map = data as Map<String, Object?>;
      Map<String, PlaceFile> files(Object? json) => {
        for (final MapEntry(:key, :value)
            in (json as Map<String, Object?>? ?? const {}).entries)
          key: PlaceFile.fromJson(value! as Map<String, Object?>),
      };
      return PlacesState(
        places: [
          for (final item in map['places']! as List<Object?>)
            SavedPlace.fromJson(item! as Map<String, Object?>),
        ],
        files: files(map['files']),
        changed: {...(map['changed'] as List<Object?>? ?? const []).cast()},
        removed: files(map['removed']),
      );
    } on Object {
      // Losing the names is better than an app that does not start.
      return PlacesState();
    }
  }

  final List<SavedPlace> places;

  /// By place id; missing for places not uploaded yet.
  final Map<String, PlaceFile> files;

  /// Ids of places changed here since their last upload.
  final Set<String> changed;

  /// The files of places removed here, by place id, until they are gone.
  final Map<String, PlaceFile> removed;

  SavedPlace? placeById(String id) =>
      places.where((place) => place.id == id).firstOrNull;

  String encode() => jsonEncode({
    'places': [for (final place in places) place.toJson()],
    'files': {
      for (final MapEntry(:key, :value) in files.entries) key: value.toJson(),
    },
    'changed': changed.toList(),
    'removed': {
      for (final MapEntry(:key, :value) in removed.entries) key: value.toJson(),
    },
  });

  @override
  bool operator ==(Object other) =>
      other is PlacesState &&
      listEquals(other.places, places) &&
      mapEquals(other.files, files) &&
      setEquals(other.changed, changed) &&
      mapEquals(other.removed, removed);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(places),
    Object.hashAllUnordered(files.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(changed),
    Object.hashAllUnordered(removed.entries.map((e) => (e.key, e.value))),
  );
}

/// The user's saved places, kept in the settings (`AppSettingsStore`) and,
/// with a Nextcloud account, in the user's files (`syncPlaces`), so every
/// device offers the same ones.
///
/// A task carries its place itself, so it reminds without them, and other
/// apps show the name it was given.
class SavedPlacesController extends ChangeNotifier {
  SavedPlacesController([
    List<SavedPlace> places = const [],
    DateTime Function()? clock,
  ]) : _state = PlacesState.unsynced(places),
       _clock = clock ?? DateTime.now;

  PlacesState _state;
  final DateTime Function() _clock;
  final _edits = _Edits();

  PlacesState get state => _state;

  /// Replaces everything, e.g. with what was stored.
  set state(PlacesState value) {
    if (value == _state) return;
    _state = value;
    notifyListeners();
  }

  List<SavedPlace> get places => _state.places;

  /// Notifies on changes made on this device, not those a sync brings, so
  /// they can be sent soon.
  Listenable get edits => _edits;

  /// Saves [place], replacing one of the same name, which keeps its id.
  void save(SavedPlace place) {
    final same = places.where((kept) => kept.name == place.name).firstOrNull;
    final saved = place.copyWith(
      id: same?.id ?? (place.id.isEmpty ? newUid() : place.id),
      modified: _now(),
    );
    _edit([
      for (final kept in places)
        if (kept.name != place.name) kept,
      saved,
    ], changed: saved.id);
  }

  void rename(SavedPlace place, String name) {
    final id = _idOf(place);
    if (id == null) return;
    _edit([
      for (final kept in places)
        kept.id == id ? kept.copyWith(name: name, modified: _now()) : kept,
    ], changed: id);
  }

  void remove(SavedPlace place) {
    final id = _idOf(place);
    if (id == null) return;
    final file = _state.files[id];
    _state = PlacesState(
      places: [
        for (final kept in places)
          if (kept.id != id) kept,
      ],
      files: {..._state.files}..remove(id),
      changed: {..._state.changed}..remove(id),
      removed: {..._state.removed, id: ?file},
    );
    notifyListeners();
    _edits.tell();
  }

  /// Adds the [saved] places whose id and name are not here yet, as an
  /// import of a backup does: nothing here changes.
  void insertMissing(Iterable<SavedPlace> saved) {
    final ids = {for (final place in places) place.id};
    final names = {for (final place in places) place.name};
    final added = [
      for (final place in saved)
        if (!ids.contains(place.id) && !names.contains(place.name))
          place.copyWith(
            id: place.id.isEmpty ? newUid() : place.id,
            modified: _now(),
          ),
    ];
    if (added.isEmpty) return;
    _state = PlacesState(
      places: [...places, ...added],
      files: _state.files,
      changed: {..._state.changed, for (final place in added) place.id},
      removed: _state.removed,
    );
    notifyListeners();
    _edits.tell();
  }

  /// Makes the saved places [target], as restoring a backup does: places
  /// not in it go (their files with the next sync), the others come back or
  /// take its name and position. Unchanged ones stay untouched.
  void replaceAll(List<SavedPlace> target) {
    final now = _now();
    final kept = {for (final place in places) place.id: place};
    final files = {..._state.files};
    final changed = {..._state.changed};
    final removed = {..._state.removed};
    final next = <SavedPlace>[];
    for (final place in target) {
      final id = place.id.isEmpty ? newUid() : place.id;
      final before = kept.remove(id);
      if (before != null && sameSavedPlace(before, place)) {
        next.add(before);
        continue;
      }
      next.add(place.copyWith(id: id, modified: now));
      changed.add(id);
      // Its file still waits to be deleted: it is written again instead.
      if (removed.remove(id) case final file?) files[id] = file;
    }
    for (final gone in kept.keys) {
      changed.remove(gone);
      if (files.remove(gone) case final file?) removed[gone] = file;
    }
    final state = PlacesState(
      places: next,
      files: files,
      changed: changed,
      removed: removed,
    );
    if (state == _state) return;
    _state = state;
    notifyListeners();
    _edits.tell();
  }

  /// Takes in what a sync made of [before], keeping what changed here
  /// meanwhile: such a place keeps its change for the next sync and only
  /// learns where its file now is.
  void applySync(PlacesState before, PlacesState after) {
    final now = _state;
    bool touched(String id) =>
        now.placeById(id) != before.placeById(id) ||
        now.changed.contains(id) != before.changed.contains(id) ||
        now.removed[id] != before.removed[id];
    final ids = {
      for (final state in [before, after, now]) ...[
        ...state.places.map((place) => place.id),
        ...state.files.keys,
        ...state.removed.keys,
      ],
    };
    final files = <String, PlaceFile>{};
    final changed = <String>{};
    final removed = <String, PlaceFile>{};
    for (final id in ids) {
      if (!touched(id)) {
        if (after.files[id] case final file?) files[id] = file;
        if (after.changed.contains(id)) changed.add(id);
        if (after.removed[id] case final file?) removed[id] = file;
        continue;
      }
      final file = after.files[id] ?? now.files[id] ?? now.removed[id];
      if (now.removed.containsKey(id)) {
        if (file != null) removed[id] = file;
      } else if (file != null && now.placeById(id) != null) {
        files[id] = file;
      }
      if (now.changed.contains(id)) changed.add(id);
    }
    final places = [
      for (final place in after.places)
        if (!touched(place.id)) place else ?now.placeById(place.id),
      for (final place in now.places)
        if (touched(place.id) && after.placeById(place.id) == null) place,
    ];
    state = PlacesState(
      places: places,
      files: files,
      changed: changed,
      removed: removed,
    );
  }

  /// The saved place [location] lies at, if any.
  SavedPlace? placeOf(TaskLocation location) {
    SavedPlace? nearest;
    var nearestDistance = double.infinity;
    for (final place in places) {
      final distance = distanceInMetres(
        place.latitude,
        place.longitude,
        location.latitude,
        location.longitude,
      );
      if (distance <= samePlaceDistance && distance < nearestDistance) {
        nearest = place;
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  /// How a task shows [location]: under the name of the saved place it lies
  /// at, else as it came, e.g. an address from another device.
  String nameOf(TaskLocation location) =>
      placeOf(location)?.name ?? location.title;

  /// Locations this close count as the same place. Positions come from a
  /// geocoder or the phone's fix, so one address never yields exactly the
  /// same coordinates twice.
  static const samePlaceDistance = 50.0;

  String encode() => _state.encode();

  @override
  void dispose() {
    _edits.dispose();
    super.dispose();
  }

  /// In whole milliseconds, as it is stored.
  DateTime _now() => DateTime.fromMillisecondsSinceEpoch(
    _clock().millisecondsSinceEpoch,
    isUtc: true,
  );

  /// The id of [place] as kept here: places from before ids, such as one
  /// a widget still holds, are found by their name.
  String? _idOf(SavedPlace place) {
    for (final kept in places) {
      if (place.id.isNotEmpty ? kept.id == place.id : kept.name == place.name) {
        return kept.id;
      }
    }
    return null;
  }

  void _edit(List<SavedPlace> places, {required String changed}) {
    _state = PlacesState(
      places: places,
      files: _state.files,
      changed: {..._state.changed, changed},
      removed: _state.removed,
    );
    notifyListeners();
    _edits.tell();
  }
}

/// Whether [a] and [b] are the same place under the same name, whenever
/// each was last changed.
bool sameSavedPlace(SavedPlace a, SavedPlace b) =>
    a.name == b.name &&
    a.latitude == b.latitude &&
    a.longitude == b.longitude &&
    a.address == b.address;

class _Edits extends ChangeNotifier {
  void tell() => notifyListeners();
}

/// The distance between two positions along the earth's surface
/// (haversine), in metres.
double distanceInMetres(double lat1, double lon1, double lat2, double lon2) {
  const earthRadius = 6371000.0;
  double radians(double degrees) => degrees * math.pi / 180;
  final dLat = radians(lat2 - lat1);
  final dLon = radians(lon2 - lon1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(radians(lat1)) *
          math.cos(radians(lat2)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * earthRadius * math.asin(math.sqrt(a));
}
