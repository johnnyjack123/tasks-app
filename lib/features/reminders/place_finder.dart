import '../tasks/domain/models.dart';

/// What picking a place for a location reminder needs of the platform:
/// Android's geofences (GeofenceScheduler) or Windows' location
/// (WindowsPlaces).
abstract interface class PlaceFinder {
  /// Whether places can be found by name; Windows has no geocoder.
  bool get canSearch;

  /// Whether this device reminds at places itself; if not, a place picked
  /// here reminds on the user's phone.
  bool get remindsHere;

  /// Whether the platform lets the app read the location as reminders need.
  Future<bool> hasPermission();

  /// Asks for that, or opens the settings where it is given.
  Future<bool> requestPermission();

  /// The device's position now, for "current location"; null without a fix
  /// or permission.
  Future<({double latitude, double longitude})?> currentPosition();

  /// Places matching [query]; empty where [canSearch] is false.
  Future<List<TaskLocation>> search(String query);

  /// A readable address for a position, if the platform can tell.
  Future<String?> addressAt(double latitude, double longitude);
}
