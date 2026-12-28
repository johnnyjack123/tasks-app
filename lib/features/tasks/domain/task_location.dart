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
    this.acknowledged,
  });

  factory TaskLocation.fromJson(Map<String, Object?> json) => TaskLocation(
    title: json['title'] as String,
    latitude: (json['lat'] as num).toDouble(),
    longitude: (json['lon'] as num).toDouble(),
    radius: usableRadius((json['radius'] as num?)?.toDouble()),
    trigger: json['trigger'] == 'leaving'
        ? LocationTrigger.leaving
        : LocationTrigger.arriving,
    acknowledged: switch (json['ack']) {
      final int ms => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
      _ => null,
    },
  );

  /// In metres. Below about 100 m, Android's geofences get unreliable.
  static const double defaultRadius = 150;

  /// [radius] if Android takes it, else [defaultRadius]. Another app may
  /// write 0, and Play services throws on a radius that is not positive.
  static double usableRadius(double? radius) =>
      radius != null && radius.isFinite && radius > 0 ? radius : defaultRadius;

  /// Whether the position is one on Earth; Play services throws on others.
  bool get onEarth =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180;

  final String title;
  final double latitude;
  final double longitude;

  /// In metres.
  final double radius;
  final LocationTrigger trigger;

  /// When the reminder went off on some device, UTC; synced as the alarm's
  /// ACKNOWLEDGED (RFC 9074 §6), so the others stay quiet.
  final DateTime? acknowledged;

  /// A changed place reminds again: the copy is not [acknowledged].
  TaskLocation copyWith({double? radius, LocationTrigger? trigger}) =>
      TaskLocation(
        title: title,
        latitude: latitude,
        longitude: longitude,
        radius: radius ?? this.radius,
        trigger: trigger ?? this.trigger,
      );

  /// This place, its reminder gone off at [at]; whole seconds, as iCalendar
  /// keeps it.
  TaskLocation acknowledgedAt(DateTime at) => TaskLocation(
    title: title,
    latitude: latitude,
    longitude: longitude,
    radius: radius,
    trigger: trigger,
    acknowledged: DateTime.fromMillisecondsSinceEpoch(
      at.millisecondsSinceEpoch ~/ 1000 * 1000,
      isUtc: true,
    ),
  );

  /// Whether this is [other], however its reminder went.
  bool samePlaceAs(TaskLocation other) =>
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.radius == radius &&
      other.trigger == trigger;

  Map<String, Object?> toJson() => {
    'title': title,
    'lat': latitude,
    'lon': longitude,
    'radius': radius,
    'trigger': trigger.name,
    if (acknowledged case final at?) 'ack': at.millisecondsSinceEpoch,
  };

  @override
  bool operator ==(Object other) =>
      other is TaskLocation &&
      other.title == title &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.radius == radius &&
      other.trigger == trigger &&
      other.acknowledged == acknowledged;

  @override
  int get hashCode =>
      Object.hash(title, latitude, longitude, radius, trigger, acknowledged);
}
