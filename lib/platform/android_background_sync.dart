import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../features/sync/nextcloud_account.dart';

/// The background sync on Android (BackgroundSync.kt): Android's job
/// scheduler starts a windowless run of `backgroundSync` in lib/main.dart
/// about every 15 minutes while the app is closed.
abstract final class AndroidBackgroundSync {
  static const _channel = MethodChannel('todo_app/background');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Completes once no background run has the database open. The app and a
  /// run both keep the tasks in memory and would overwrite each other.
  static Future<void> awaitIdle() => _channel.invokeMethod<void>('awaitIdle');

  /// Keeps the background runs scheduled exactly while an account is set up,
  /// so a phone without one never starts the app in the background.
  static void follow(AccountController accounts) {
    void apply() =>
        _channel.invokeMethod<void>('schedule', accounts.account != null);
    accounts.addListener(apply);
    apply();
  }

  /// Ends a background run; Android then shuts its engine down.
  static Future<void> finish() => _channel.invokeMethod<void>('done');
}
