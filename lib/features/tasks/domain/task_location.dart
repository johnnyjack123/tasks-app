/// When a location reminder goes off.
enum LocationTrigger { arriving, leaving }

/// A place a task reminds of when the user arrives there or leaves it.
///
/// Syncs the way Apple Reminders stores it, as a VALARM with
/// X-APPLE-STRUCTURED-LOCATION and X-APPLE-PROXIMITY, so iPhones and Macs
/// show the same reminder.
class TaskLocation {
  const TaskLocation({
    required this.title,
    required this.latitude,
    required this.longitude,
    this.radius = defaultRadius,
    this.trigger = LocationTrigger.arriving,
  });

  factory TaskLocation.fromJson(Map<String, Object?> json) => TaskLocation(
    title: json['title'] as String,
    latitude: (json['lat'] as num).toDouble(),
    longitude: (json['lon'] as num).toDouble(),
    radius: (json['radius'] as num?)?.toDouble() ?? defaultRadius,
    trigger: json['trigger'] == 'leaving'
        ? LocationTrigger.leaving
        : LocationTrigger.arriving,
  );

  /// In metres. Below about 100 m, Android's geofences get unreliable.
  static const double defaultRadius = 150;

  final String title;
  final double latitude;
  final double longitude;

  /// In metres.
  final double radius;
  final LocationTrigger trigger;

  TaskLocation copyWith({double? radius, LocationTrigger? trigger}) =>
      TaskLocation(
        title: title,
        latitude: latitude,
        longitude: longitude,
        radius: radius ?? this.radius,
        trigger: trigger ?? this.trigger,
      );

  Map<String, Object?> toJson() => {
    'title': title,
    'lat': latitude,
    'lon': longitude,
    'radius': radius,
    'trigger': trigger.name,
  };

  @override
  bool operator ==(Object other) =>
      other is TaskLocation &&
      other.title == title &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.radius == radius &&
      other.trigger == trigger;

  @override
  int get hashCode => Object.hash(title, latitude, longitude, radius, trigger);
}
