import 'dart:async';

import 'package:flutter/widgets.dart';

import '../tasks/data/task_persistence.dart';
import 'app_folder.dart';
import 'dav_client.dart';
import 'nextcloud_account.dart';
import 'sync_engine.dart';

enum SyncStatus {
  /// No account set up.
  off,
  idle,
  syncing,

  /// The server could not be reached; edits wait and go out later.
  offline,
  failed,
}

/// Runs one sync against [account].
typedef SyncRun = Future<void> Function(NextcloudAccount account);

/// Runs after a sync against [account], through the sync's own [dav]
/// connection, which saves each further step a connection of its own.
/// [complete] is false after a sync some tasks failed in: what does not
/// depend on every task having gone up still runs then.
typedef SyncFollowUp =
    Future<void> Function(
      NextcloudAccount account,
      DavClient dav, {
      required bool complete,
    });

/// Decides when to sync and tells the UI how it went.
///
/// Syncs when an account is set up, shortly after local edits, every few
/// minutes, and when the app comes back to the foreground. Runs never
/// overlap; an edit made during a run triggers another one after it.
class SyncController extends ChangeNotifier {
  SyncController({
    required this.accounts,
    required this.localEdits,
    required this._run,
    this.debounce = const Duration(seconds: 2),
    this.interval = const Duration(minutes: 5),
    this.hiddenInterval = const Duration(minutes: 15),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Syncs [persistence] with the account's server through [SyncEngine].
  ///
  /// Each sync first gives the account its app folder if it has none yet
  /// ([withAppFolder]), and keeps it in [accounts]. [beforeSync] runs next,
  /// e.g. to upload files the tasks will link to; [afterSync] last, e.g.
  /// for data beside the tasks, whose edits [otherEdits] reports.
  factory SyncController.forPersistence({
    required AccountController accounts,
    required TaskPersistence persistence,
    SyncRun? beforeSync,
    SyncFollowUp? afterSync,
    Listenable? otherEdits,
  }) => SyncController(
    accounts: accounts,
    localEdits: Listenable.merge([persistence.localEdits, ?otherEdits]),
    run: (given) async {
      final account = await withAppFolder(
        given,
        accounts.setUpFolder,
        onProblem: (problem) {
          if (accounts.account == given) accounts.folderProblem = problem;
        },
      );
      if (account != given && accounts.account == given) {
        accounts.account = account;
      }
      await ensureAppFolderReadme(account);
      await beforeSync?.call(account);
      final dav = DavClient(account);
      try {
        SyncIncomplete? incomplete;
        try {
          await SyncEngine(local: persistence, dav: dav).sync();
        } on SyncIncomplete catch (error) {
          // A task the server refuses for good must not hold back the
          // places and settings too, every run.
          incomplete = error;
        }
        await afterSync?.call(account, dav, complete: incomplete == null);
        if (incomplete != null) throw incomplete;
      } finally {
        dav.close();
      }
    },
  );

  final AccountController accounts;

  /// Notifies on edits made on this device.
  final Listenable localEdits;

  /// Quiet time after an edit before it is sent, so typing a title is one
  /// upload, not one per key.
  final Duration debounce;
  final Duration interval;

  /// [interval] while the app is out of sight. Android's own background
  /// sync stays away while the app's engine lives, so this keeps going,
  /// only less often: nobody looks, and each run wakes the radio.
  final Duration hiddenInterval;
  final DateTime Function() _clock;
  final SyncRun _run;

  SyncStatus _status = SyncStatus.off;
  SyncFailure? _failure;
  DateTime? _lastSynced;
  Timer? _debounceTimer;
  Timer? _periodic;
  AppLifecycleListener? _lifecycle;
  Future<void>? _running;
  bool _again = false;
  NextcloudAccount? _account;

  SyncStatus get status => _status;

  /// Why the last run failed, while [status] is offline or failed.
  SyncFailure? get failure => _failure;

  /// When the last run completed without problems.
  DateTime? get lastSynced => _lastSynced;

  void start() {
    accounts.addListener(_accountChanged);
    localEdits.addListener(_edited);
    _every(interval);
    _lifecycle = AppLifecycleListener(
      onResume: _resumed,
      onHide: () => _every(hiddenInterval),
      onShow: () => _every(interval),
    );
    _accountChanged();
  }

  /// Syncs now, or right after the run under way.
  Future<void> syncNow() {
    if (accounts.account == null) return Future.value();
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    _debounceTimer?.cancel();
    return _running = _runLoop();
  }

  Future<void> _runLoop() async {
    try {
      do {
        _again = false;
        final account = accounts.account;
        if (account == null) break;
        await _once(account);
      } while (_again);
    } finally {
      _running = null;
    }
  }

  Future<void> _once(NextcloudAccount account) async {
    _setStatus(SyncStatus.syncing);
    try {
      await _run(account);
      _failure = null;
      _lastSynced = _clock();
      _setStatus(SyncStatus.idle);
    } on DavException catch (error) {
      _failure = error.failure;
      _setStatus(
        error.failure == SyncFailure.offline
            ? SyncStatus.offline
            : SyncStatus.failed,
      );
    } on SyncIncomplete catch (error) {
      debugPrint('Sync incomplete: ${error.problems.join('; ')}');
      _failure = SyncFailure.server;
      _setStatus(SyncStatus.failed);
    } on Object catch (error) {
      // Such as the database refusing a write: shown as failed, not left
      // syncing for good, and tried again with the next run.
      debugPrint('Sync failed: $error');
      _failure = SyncFailure.server;
      _setStatus(SyncStatus.failed);
    }
    // Signed out while it ran: nothing syncs now, whatever the run did.
    if (accounts.account == null) {
      _failure = null;
      _setStatus(SyncStatus.off);
    }
  }

  void _accountChanged() {
    final account = accounts.account;
    if (account == _account) return;
    // Its app folder, found by a sync: nothing new to sync for.
    final onlyFolder =
        account != null &&
        _account?.folder == null &&
        account.withFolder(null) == _account;
    _account = account;
    if (onlyFolder) return;
    if (account == null) {
      _debounceTimer?.cancel();
      _failure = null;
      _setStatus(SyncStatus.off);
      return;
    }
    unawaited(syncNow());
  }

  void _edited() {
    if (accounts.account == null) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, syncNow);
  }

  void _every(Duration period) {
    _periodic?.cancel();
    _periodic = Timer.periodic(period, (_) => syncNow());
  }

  void _resumed() {
    // Desktop windows "resume" on every focus change; a fresh sync is
    // enough there.
    final last = _lastSynced;
    if (last != null &&
        _clock().difference(last) < const Duration(minutes: 1)) {
      return;
    }
    unawaited(syncNow());
  }

  void _setStatus(SyncStatus status) {
    _status = status;
    notifyListeners();
  }

  @override
  void dispose() {
    accounts.removeListener(_accountChanged);
    localEdits.removeListener(_edited);
    _debounceTimer?.cancel();
    _periodic?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }
}
