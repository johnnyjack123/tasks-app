import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import 'reminder_plan.dart';

/// One place to watch for a task with a location reminder.
@immutable
class Geofence {
  const Geofence({
    required this.taskId,
    required this.title,
    required this.body,
    required this.location,
    this.notBefore,
  });

  final String taskId;
  final String title;
  final String body;
  final TaskLocation location;

  /// From when the place counts: a task with a date reminds at the place
  /// only once its time has come, and not at that time itself
  /// ([wantedReminders] leaves it out). Null for a task without a date.
  final DateTime? notBefore;

  Map<String, Object?> toJson() => {
    'id': taskId,
    'notificationId': notificationId(taskId),
    'title': title,
    'body': body,
    'latitude': location.latitude,
    'longitude': location.longitude,
    'radius': location.radius,
    'leaving': location.trigger == LocationTrigger.leaving,
    if (notBefore case final at?) 'notBefore': at.millisecondsSinceEpoch,
  };
}

/// The geofences [store] calls for: one per open task with a location.
///
/// Android allows 100 per app; beyond that the first ones by list order
/// win, which is rare enough not to need anything smarter.
List<Geofence> wantedGeofences(
  TaskStore store, {
  required String Function(TaskList list, Task task) body,
}) => [
  for (final list in store.lists)
    for (final task in store.tasksOf(list.id))
      // A repeating task waiting for its next date counts there from that
      // date on, like any task with a date, so Android can start watching
      // without the app; one hidden only with its parent stays quiet.
      if (!task.isCompleted &&
          task.location != null &&
          (!store.isWaiting(task) || task.waitsOn(store.today)))
        Geofence(
          taskId: task.id,
          title: task.title,
          body: body(list, task),
          location: task.location!,
          notBefore: placeCountsFrom(task),
        ),
].take(100).toList();

/// When the place of [task] starts to count: at its due time, or at the
/// start of its day for a date alone; null without a date.
DateTime? placeCountsFrom(Task task) {
  final due = task.dueDate;
  if (due == null) return null;
  return task.dueTime?.on(due) ?? DateTime(due.year, due.month, due.day);
}

/// Hands the geofences to Android (GeofenceReminders.kt), which watches
/// them while the app is closed and notifies once the phone is unlocked.
class GeofenceScheduler {
  GeofenceScheduler({
    required this.store,
    required this.body,
    this._channel = const MethodChannel('todo_app/geofences'),
    this.debounce = const Duration(seconds: 1),
  });

  final TaskStore store;
  final String Function(TaskList list, Task task) body;
  final MethodChannel _channel;
  final Duration debounce;

  Timer? _timer;
  String? _sent;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void start() {
    store.addListener(_schedule);
    update();
  }

  void dispose() {
    _timer?.cancel();
    store.removeListener(_schedule);
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(debounce, update);
  }

  /// Sends the current geofences, unless they did not change.
  Future<void> update() async {
    final fences = [
      for (final fence in wantedGeofences(store, body: body)) fence.toJson(),
    ];
    final encoded = jsonEncode(fences);
    if (encoded == _sent) return;
    try {
      await _channel.invokeMethod<void>('set', encoded);
      _sent = encoded;
    } on PlatformException catch (error, stack) {
      // Without location permission Android refuses; the settings show it.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'geofences',
        ),
      );
    }
  }

  /// Whether Android lets the app watch places in the background:
  /// "precise location, allow all the time".
  Future<bool> hasPermission() async =>
      await _channel.invokeMethod<bool>('hasPermission') ?? false;

  /// Asks for location access in the steps Android requires: while in use
  /// first, then all the time (which opens the system settings on
  /// Android 11 and later).
  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('requestPermission') ?? false;

  /// The phone's position now, for "current location"; null without a fix
  /// or permission.
  Future<({double latitude, double longitude})?> currentPosition() async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'currentPosition',
    );
    if (result == null) return null;
    return (
      latitude: (result['latitude'] as num).toDouble(),
      longitude: (result['longitude'] as num).toDouble(),
    );
  }

  /// Places matching [query], through Android's geocoder; names come back
  /// as addresses.
  Future<List<TaskLocation>> search(String query) async {
    final results =
        await _channel.invokeListMethod<Map<Object?, Object?>>(
          'search',
          query,
        ) ??
        const [];
    return [
      for (final result in results)
        TaskLocation(
          title: result['title'] as String? ?? query,
          latitude: (result['latitude'] as num).toDouble(),
          longitude: (result['longitude'] as num).toDouble(),
        ),
    ];
  }

  /// A readable address for a position, e.g. for the current location.
  Future<String?> addressAt(double latitude, double longitude) =>
      _channel.invokeMethod<String>('address', {
        'latitude': latitude,
        'longitude': longitude,
      });
}
