import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../features/sync/nextcloud_account.dart';

/// The background sync on Android (BackgroundSync.kt): Android's job
/// scheduler starts a windowless run of `backgroundSync` in lib/main.dart
/// about every 15 minutes, and once after midnight. While the app's engine
/// lives, the run asks the app to sync instead ([answerRuns]).
abstract final class AndroidBackgroundSync {
  static const _channel = MethodChannel('todo_app/background');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Completes once no background run has the database open. The app and a
  /// run both keep the tasks in memory and would overwrite each other. A
  /// run under way is asked to wind up ([onStop]).
  static Future<void> awaitIdle() => _channel.invokeMethod<void>('awaitIdle');

  /// Keeps the background runs scheduled exactly while an account is set up
  /// or automatic backups are on ([backupsOn], told by [backups]), so a
  /// phone with neither never starts the app in the background.
  static void follow(
    AccountController accounts, {
    Listenable? backups,
    bool Function()? backupsOn,
  }) {
    bool? scheduled;
    void apply() {
      final wanted =
          accounts.account != null || (backupsOn?.call() ?? false);
      if (wanted == scheduled) return;
      scheduled = wanted;
      unawaited(_channel.invokeMethod<void>('schedule', wanted));
    }

    accounts.addListener(apply);
    backups?.addListener(apply);
    apply();
  }

  /// The app's side: a background run found the app's engine alive, even
  /// stopped behind other apps, and leaves the work to it; [sync] does what
  /// a run would. The run's job keeps the process awake and online until it
  /// completes.
  static void answerRuns(Future<void> Function() sync) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'sync') await sync();
      return null;
    });
  }

  /// A run's side: [stop] is called when the app wants to start, so the run
  /// skips what is left of it.
  static void onStop(VoidCallback stop) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'stop') stop();
      return null;
    });
  }

  /// Ticks [taskId] off in a job of Android's (WidgetTickWorker), which
  /// tries until it can: for an engine that could not get at the tasks in
  /// time and may end any moment.
  static Future<void> completeLater(String taskId) =>
      _widget.invokeMethod<void>('completeLater', taskId);

  /// Adds the task [json] describes (a QuickAddDraft) like [completeLater].
  static Future<void> addLater(String json) =>
      _widget.invokeMethod<void>('addLater', json);

  /// Asks a background run under way to wind up, as [awaitIdle] does, for
  /// an engine waiting to change the tasks.
  static Future<void> askRunToStop() async {
    try {
      await _runs.invokeMethod<void>('stop');
    } on MissingPluginException {
      // An engine without the app's channels, as in tests.
    }
  }

  static const _widget = MethodChannel('todo_app/widget');
  static const _runs = MethodChannel('todo_app/runs');

  /// Ends a background run; Android then shuts its engine down. False for
  /// [applied] has a widget tick tried again later (WidgetTickWorker).
  static Future<void> finish({bool applied = true}) =>
      _channel.invokeMethod<void>('done', applied);
}
