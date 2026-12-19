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
  });

  factory SavedPlace.fromJson(Map<String, Object?> json) => SavedPlace(
    name: json['name'] as String,
    latitude: (json['lat'] as num).toDouble(),
    longitude: (json['lon'] as num).toDouble(),
    address: json['address'] as String? ?? '',
  );

  final String name;
  final double latitude;
  final double longitude;

  /// What the geocoder called it, shown beneath the name; may be empty.
  final String address;

  SavedPlace copyWith({String? name}) => SavedPlace(
    name: name ?? this.name,
    latitude: latitude,
    longitude: longitude,
    address: address,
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
    'name': name,
    'lat': latitude,
    'lon': longitude,
    if (address.isNotEmpty) 'address': address,
  };

  @override
  bool operator ==(Object other) =>
      other is SavedPlace &&
      other.name == name &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.address == address;

  @override
  int get hashCode => Object.hash(name, latitude, longitude, address);
}

/// The user's saved places, kept in the settings (`AppSettingsStore`).
///
/// They stay on the device: CalDAV has no place for them. A task carries
/// its place itself, so it reminds without them, and other devices show the
/// name it was given.
class SavedPlacesController extends ChangeNotifier {
  SavedPlacesController([List<SavedPlace> places = const []])
    : _places = List.unmodifiable(places);

  List<SavedPlace> _places;

  List<SavedPlace> get places => _places;

  set places(List<SavedPlace> places) {
    if (listEquals(places, _places)) return;
    _places = List.unmodifiable(places);
    notifyListeners();
  }

  /// Saves [place], replacing one of the same name.
  void save(SavedPlace place) => places = [
    for (final kept in _places)
      if (kept.name != place.name) kept,
    place,
  ];

  void rename(SavedPlace place, String name) => places = [
    for (final kept in _places)
      kept == place ? kept.copyWith(name: name) : kept,
  ];

  void remove(SavedPlace place) => places = [
    for (final kept in _places)
      if (kept != place) kept,
  ];

  /// The saved place [location] lies at, if any.
  SavedPlace? placeOf(TaskLocation location) {
    SavedPlace? nearest;
    var nearestDistance = double.infinity;
    for (final place in _places) {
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

  String encode() => jsonEncode([for (final place in _places) place.toJson()]);

  /// The places stored by [encode]; none for anything unreadable.
  static List<SavedPlace> decode(String? json) {
    if (json == null) return const [];
    try {
      return [
        for (final item in jsonDecode(json) as List<Object?>)
          if (item is Map<String, Object?>) SavedPlace.fromJson(item),
      ];
    } on Object {
      // Losing the names is better than an app that does not start.
      return const [];
    }
  }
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
