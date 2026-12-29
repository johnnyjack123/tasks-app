import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import 'place_finder.dart';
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
    'radius': TaskLocation.usableRadius(location.radius),
    'leaving': location.trigger == LocationTrigger.leaving,
    if (notBefore case final at?) 'notBefore': at.millisecondsSinceEpoch,
  };
}

/// The geofences [store] calls for: one per open task with a location
/// that has not reminded yet, here or on another device.
///
/// Android allows 100 per app; beyond that the first ones by list order
/// win, which is rare enough not to need anything smarter.
List<Geofence> wantedGeofences(
  TaskStore store, {
  required String Function(TaskList list, Task task) body,
}) => _placeFences(store, body, reminded: false).take(100).toList();

/// The places of open tasks that reminded already. Android keeps a
/// reminder held back for the unlock while its task still stands there,
/// though [wantedGeofences] no longer has it once the app marked it
/// reminded ([acknowledgePlace]).
List<Geofence> remindedGeofences(
  TaskStore store, {
  required String Function(TaskList list, Task task) body,
}) => _placeFences(store, body, reminded: true).toList();

Iterable<Geofence> _placeFences(
  TaskStore store,
  String Function(TaskList list, Task task) body, {
  required bool reminded,
}) sync* {
  for (final list in store.lists) {
    for (final task in store.tasksOf(list.id)) {
      // A repeating task waiting for its next date counts there from that
      // date on, like any task with a date, so Android can start watching
      // without the app; one hidden only with its parent stays quiet.
      if (!task.isCompleted &&
          task.location != null &&
          task.location!.onEarth &&
          placeReminded(task) == reminded &&
          (!store.isWaiting(task) || task.waitsOn(store.today))) {
        yield Geofence(
          taskId: task.id,
          title: task.title,
          body: body(list, task),
          location: task.location!,
          notBefore: placeCountsFrom(task),
        );
      }
    }
  }
}

/// Whether the place reminder of [task] went off since its place counts:
/// a repeating task's next date reminds again.
bool placeReminded(Task task) {
  final at = task.location?.acknowledged;
  if (at == null) return false;
  final from = placeCountsFrom(task);
  return from == null || !at.isBefore(from);
}

/// Marks the place reminder of [taskId] as gone off at [at], if the task
/// still has that place: synced, it keeps the user's other devices quiet
/// ([wantedGeofences] leaves it out).
void acknowledgePlace(
  TaskStore store, {
  required String taskId,
  required double latitude,
  required double longitude,
  required LocationTrigger trigger,
  required DateTime at,
}) {
  final task = store.taskById(taskId);
  final place = task?.location;
  if (task == null || place == null) return;
  if (place.latitude != latitude ||
      place.longitude != longitude ||
      place.trigger != trigger) {
    return;
  }
  store.updateTask(taskId, location: place.acknowledgedAt(at));
}

/// When the place of [task] starts to count: at its due time, or at the
/// start of its day for a date alone; null without a date.
DateTime? placeCountsFrom(Task task) {
  final due = task.dueDate;
  if (due == null) return null;
  return task.dueTime?.on(due) ?? DateTime(due.year, due.month, due.day);
}

/// Hands the geofences to Android (GeofenceReminders.kt), which watches
/// them while the app is closed and notifies once the phone is unlocked.
class GeofenceScheduler implements PlaceFinder {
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
  AppLifecycleListener? _lifecycle;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  bool get canSearch => true;

  @override
  bool get remindsHere => true;

  void start() {
    store.addListener(_schedule);
    // Places that reminded while the app was away are marked on return.
    _lifecycle = AppLifecycleListener(onResume: update);
    unawaited(update());
  }

  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    store.removeListener(_schedule);
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(debounce, update);
  }

  /// Marks the places that reminded since the last call as reminded, so
  /// the user's other devices stay quiet once that syncs.
  Future<void> takeFired() async {
    final String? json;
    try {
      json = await _channel.invokeMethod<String>('takeFired');
    } on MissingPluginException {
      return;
    }
    for (final fired in jsonDecode(json ?? '[]') as List<Object?>) {
      final entry = fired! as Map<String, Object?>;
      final notBefore = entry['notBefore'] as int? ?? 0;
      final task = store.taskById(entry['id']! as String);
      // Reminded for an earlier date of a repeating task: that one is done.
      if (task == null ||
          (placeCountsFrom(task)?.millisecondsSinceEpoch ?? 0) != notBefore) {
        continue;
      }
      acknowledgePlace(
        store,
        taskId: task.id,
        latitude: (entry['latitude']! as num).toDouble(),
        longitude: (entry['longitude']! as num).toDouble(),
        trigger: entry['leaving'] == true
            ? LocationTrigger.leaving
            : LocationTrigger.arriving,
        at: DateTime.fromMillisecondsSinceEpoch(entry['at']! as int),
      );
    }
  }

  /// The record of what Android reported about places and what came of it
  /// (PlaceLog.kt), headed by the phone's settings; null where there is
  /// none to read.
  Future<String?> log() async {
    try {
      return await _channel.invokeMethod<String>('placeLog');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Sends the current geofences, unless they did not change.
  Future<void> update() async {
    try {
      await takeFired();
    } on PlatformException {
      // Nothing to mark this time; the next update asks again.
    }
    final encoded = jsonEncode({
      'fences': [
        for (final fence in wantedGeofences(store, body: body)) fence.toJson(),
      ],
      // What just went off is marked reminded above and so is no longer
      // wanted; while the phone stays locked, Android still holds its
      // reminder, which must not go with the fence.
      'reminded': [
        for (final fence in remindedGeofences(store, body: body))
          fence.toJson(),
      ],
    });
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
  @override
  Future<bool> hasPermission() async =>
      await _channel.invokeMethod<bool>('hasPermission') ?? false;

  /// Asks for location access in the steps Android requires: while in use
  /// first, then all the time (which opens the system settings on
  /// Android 11 and later).
  @override
  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('requestPermission') ?? false;

  /// The phone's position now, for "current location"; null without a fix
  /// or permission.
  @override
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
  @override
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
  @override
  Future<String?> addressAt(double latitude, double longitude) =>
      _channel.invokeMethod<String>('address', {
        'latitude': latitude,
        'longitude': longitude,
      });
}
