/// Location reminders on a PC. Windows has no geofences, so the app looks
/// where the PC is every few minutes, and the background run every 15
/// while it is closed, and reminds when the PC went into or out of a task's
/// place since the last look.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tasks/data/task_store.dart';
import '../tasks/domain/models.dart';
import 'geofences.dart';
import 'saved_places.dart';
import 'windows_places.dart';

/// Which side of a place the device is on.
enum PlaceSide { inside, outside }

/// Positions less certain than this (metres), or than the place's radius
/// if larger, decide nothing. Android allows 100 m; a PC locates by Wi-Fi,
/// rarely closer than that (106 m on the development machine), and does
/// not pass by places in a pocket, so it may be vaguer.
const placeAccuracyLimit = 250.0;

/// Which side of [place] [at] lies on; null when too vague to tell.
PlaceSide? sideOf(TaskLocation place, PlacePosition at) {
  final distance = distanceInMetres(
    at.latitude,
    at.longitude,
    place.latitude,
    place.longitude,
  );
  final radius = place.radius;
  // Clear however vague the position is.
  if (distance - at.accuracy > radius) return PlaceSide.outside;
  if (distance + at.accuracy <= radius) return PlaceSide.inside;
  if (at.accuracy > math.max(radius, placeAccuracyLimit)) return null;
  return distance <= radius ? PlaceSide.inside : PlaceSide.outside;
}

/// What a fence is remembered by: another place, or the next date of a
/// repeating task, starts afresh, as with Android's own keys.
String fenceKey(Geofence fence) => [
  fence.taskId,
  fence.location.latitude,
  fence.location.longitude,
  fence.location.trigger.name,
  ?fence.notBefore?.millisecondsSinceEpoch,
].join('|');

/// What one look found.
@immutable
class PlaceCheck {
  const PlaceCheck(this.due, this.sides);

  /// The fences to remind of now.
  final List<Geofence> due;

  /// The side of each fence, by [fenceKey], for the next look.
  final Map<String, PlaceSide> sides;
}

/// Compares where the device is, [at], with where it was at the last look,
/// [before].
///
/// Like Android: a place reminds when the device went in (arriving) or out
/// (leaving) between two looks, not for being there when it is first
/// watched, except a place of a task with a date, which counts from then:
/// already there at that time, the user has arrived as far as the task
/// goes. An unclear position keeps what the last look found.
PlaceCheck checkPlaces(
  List<Geofence> fences,
  PlacePosition? at,
  Map<String, PlaceSide> before,
  DateTime now,
) {
  final due = <Geofence>[];
  final sides = <String, PlaceSide>{};
  for (final fence in fences) {
    final from = fence.notBefore;
    if (from != null && now.isBefore(from)) continue;
    final key = fenceKey(fence);
    final previous = before[key];
    final side = at == null ? null : sideOf(fence.location, at);
    if (side == null) {
      if (previous != null) sides[key] = previous;
      continue;
    }
    sides[key] = side;
    final went = switch (fence.location.trigger) {
      LocationTrigger.arriving =>
        side == PlaceSide.inside &&
            (previous == PlaceSide.outside ||
                (previous == null && from != null)),
      LocationTrigger.leaving =>
        side == PlaceSide.outside && previous == PlaceSide.inside,
    };
    if (went) due.add(fence);
  }
  return PlaceCheck(due, sides);
}

Map<String, PlaceSide> decodeSides(String? json) {
  if (json == null) return const {};
  try {
    return {
      for (final MapEntry(:key, :value)
          in (jsonDecode(json) as Map<String, Object?>).entries)
        key: ?PlaceSide.values.asNameMap()[value],
    };
  } on Object {
    return const {};
  }
}

String encodeSides(Map<String, PlaceSide> sides) => jsonEncode({
  for (final MapEntry(:key, :value) in sides.entries) key: value.name,
});

/// One look at the places of [store]'s tasks: reminds through [notify] of
/// those the device went into or out of, and marks them as reminded.
///
/// [loadSides] and [saveSides] keep what the last look found
/// ([encodeSides]).
class PlaceWatch {
  PlaceWatch({
    required this.store,
    required this.body,
    required this.position,
    required this.notify,
    required this.loadSides,
    required this.saveSides,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final TaskStore store;
  final String Function(TaskList list, Task task) body;
  final Future<PlacePosition?> Function() position;
  final Future<void> Function(Geofence fence) notify;
  final Future<String?> Function() loadSides;
  final Future<void> Function(String sides) saveSides;
  final DateTime Function() _clock;

  Future<void>? _running;

  /// Looks once; a look already running is joined, not repeated.
  Future<void> check() =>
      _running ??= _check().whenComplete(() => _running = null);

  Future<void> _check() async {
    final stored = await loadSides();
    final fences = wantedGeofences(store, body: body);
    // No position asked for nothing to compare it with: Windows shows
    // that the location is in use.
    final at = fences.isEmpty ? null : await position();
    final now = _clock();
    final result = checkPlaces(fences, at, decodeSides(stored), now);
    for (final fence in result.due) {
      await notify(fence);
      acknowledgePlace(
        store,
        taskId: fence.taskId,
        latitude: fence.location.latitude,
        longitude: fence.location.longitude,
        trigger: fence.location.trigger,
        at: now,
      );
    }
    // Reminded places are watched no more.
    final reminded = {for (final fence in result.due) fenceKey(fence)};
    final sides = encodeSides({
      for (final MapEntry(:key, :value) in result.sides.entries)
        if (!reminded.contains(key)) key: value,
    });
    if (sides != (stored ?? encodeSides(const {}))) await saveSides(sides);
  }
}

/// Runs [watch] while [enabled] is on: every few minutes, and when the app
/// comes back to the front.
class PlaceWatchTimer {
  PlaceWatchTimer({
    required this.watch,
    required this.enabled,
    this.interval = const Duration(minutes: 5),
  });

  final PlaceWatch watch;
  final ValueListenable<bool> enabled;
  final Duration interval;

  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  void start() {
    enabled.addListener(_follow);
    // Back at the PC, maybe somewhere else: look at once.
    _lifecycle = AppLifecycleListener(onResume: checkNow);
    _follow();
  }

  /// Looks now, e.g. when the app is back in front.
  void checkNow() {
    if (enabled.value) unawaited(_check());
  }

  void dispose() {
    enabled.removeListener(_follow);
    _lifecycle?.dispose();
    _timer?.cancel();
  }

  void _follow() {
    _timer?.cancel();
    _timer = null;
    if (!enabled.value) return;
    _timer = Timer.periodic(interval, (_) => _check());
    unawaited(_check());
  }

  Future<void> _check() async {
    try {
      await watch.check();
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'places'),
      );
    }
  }
}
