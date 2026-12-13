import 'dart:async';

import 'package:flutter/widgets.dart';

import 'task_store.dart';

/// Tells the [store] when a new day has begun, so Today, overdue dates and
/// repeating tasks that waited for the day follow the calendar without a
/// restart.
///
/// Checks at local midnight while the app runs, and whenever it comes back
/// to the front: a timer does not fire on time while a phone sleeps or the
/// app is suspended.
class DayTicker {
  DayTicker(this.store);

  final TaskStore store;
  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  void start() {
    _lifecycle ??= AppLifecycleListener(onResume: _tick);
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final now = store.now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    // A second late, so the clock has surely turned when it fires.
    _timer = Timer(
      midnight.difference(now) + const Duration(seconds: 1),
      _tick,
    );
  }

  void _tick() {
    store.dayMayHaveChanged();
    _schedule();
  }

  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
  }
}
