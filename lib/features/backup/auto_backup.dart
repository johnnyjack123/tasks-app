/// Backups this device writes by itself, on a schedule, into a folder of its
/// own; each device is set up on its own.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../reminders/saved_places.dart';
import '../tasks/data/task_store.dart';
import 'backup.dart';
import 'backup_folder.dart';
import 'restore_plan.dart';

/// How often a backup is due.
enum BackupEvery {
  hourly(Duration(hours: 1)),
  daily(Duration(days: 1)),
  weekly(Duration(days: 7));

  const BackupEvery(this.period);

  final Duration period;
}

/// How long backups are kept.
enum BackupKeep {
  week(Duration(days: 7)),
  month(Duration(days: 31)),
  quarter(Duration(days: 92)),
  year(Duration(days: 366));

  const BackupKeep(this.age);

  final Duration age;
}

/// The automatic backups as set up on this device; stored under
/// [autoBackupKey], which is not synced.
@immutable
class AutoBackupSettings {
  const AutoBackupSettings({
    this.enabled = false,
    this.every = BackupEvery.daily,
    this.keep = BackupKeep.month,
    this.folder,
  });

  factory AutoBackupSettings.decode(String? json) {
    try {
      final values = jsonDecode(json ?? '{}') as Map<String, Object?>;
      return AutoBackupSettings(
        enabled: values['enabled'] == true,
        every:
            BackupEvery.values.asNameMap()[values['every']] ??
            BackupEvery.daily,
        keep: BackupKeep.values.asNameMap()[values['keep']] ?? BackupKeep.month,
        folder: switch (values['folder']) {
          final String folder when folder.isNotEmpty => folder,
          _ => null,
        },
      );
    } on Object {
      // Worth no more than backups that are off.
      return const AutoBackupSettings();
    }
  }

  final bool enabled;
  final BackupEvery every;
  final BackupKeep keep;

  /// A PC's folder; null for the default one. Android always uses its own.
  final String? folder;

  String encode() => jsonEncode({
    'enabled': enabled,
    'every': every.name,
    'keep': keep.name,
    'folder': ?folder,
  });

  AutoBackupSettings copyWith({
    bool? enabled,
    BackupEvery? every,
    BackupKeep? keep,
    String? folder,
  }) => AutoBackupSettings(
    enabled: enabled ?? this.enabled,
    every: every ?? this.every,
    keep: keep ?? this.keep,
    folder: folder ?? this.folder,
  );

  @override
  bool operator ==(Object other) =>
      other is AutoBackupSettings &&
      other.enabled == enabled &&
      other.every == every &&
      other.keep == keep &&
      other.folder == folder;

  @override
  int get hashCode => Object.hash(enabled, every, keep, folder);
}

/// Where this platform keeps automatic backups, by their settings; null
/// where it cannot keep them by itself.
///
/// A PC uses the folder chosen, else [defaultPcBackupFolder].
Future<BackupFolder Function(AutoBackupSettings settings)?>
platformBackupFolders() async {
  if (Platform.isAndroid) {
    if (!await AndroidBackupFolder.supported()) return null;
    return (_) => const AndroidBackupFolder();
  }
  if (Platform.isWindows || Platform.isLinux) {
    final fallback = await defaultPcBackupFolder();
    if (fallback == null) return null;
    return (AutoBackupSettings settings) =>
        GuardedBackupFolder(settings.folder ?? fallback);
  }
  return null;
}

/// `Tasks-Backups/<this computer's name>` in the documents; null if there
/// are none.
///
/// The computer's name keeps PCs apart whose documents are synced, as
/// OneDrive does with Windows' documents: each would otherwise take the
/// other's backups as its own, to compare with, delete when old and offer
/// for a restore.
@visibleForTesting
Future<String?> defaultPcBackupFolder({
  Future<Directory> Function() documents = getApplicationDocumentsDirectory,
  String? hostName,
}) async {
  String folder;
  try {
    folder = (await documents()).path;
  } on Object {
    // Linux asks `xdg-user-dir`, which minimal systems lack, and
    // path_provider then throws; this runs before the first frame.
    final home = Platform.environment['HOME'];
    if (home == null) return null;
    folder = '$home${Platform.pathSeparator}Documents';
  }
  var device = (hostName ?? Platform.localHostname).replaceAll(
    RegExp(r'[^A-Za-z0-9._-]'),
    '_',
  );
  if (device.isEmpty || device == '.' || device == '..') device = 'PC';
  final separator = Platform.pathSeparator;
  return '$folder${separator}Tasks-Backups$separator$device';
}

/// Where [AutoBackupSettings] are stored. Not one of the synced settings:
/// each device backs up on its own, into its own folder.
const autoBackupKey = 'backups.auto';

/// Writes the backups on time, lists them, and restores one.
///
/// A backup is due when backups are on and the newest one is older than
/// [AutoBackupSettings.every]; it is written only if the tasks differ from
/// the newest one, so a quiet week leaves one file, not 168. Backups older
/// than [AutoBackupSettings.keep] are deleted, except the newest, so a state
/// to go back to always remains.
class AutoBackup extends ChangeNotifier {
  AutoBackup({
    required this.store,
    required this._folderFor,
    this.places,
    this._settings = const AutoBackupSettings(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final TaskStore store;

  /// Null where nothing is stored: backups then hold no places.
  final SavedPlacesController? places;

  final BackupFolder Function(AutoBackupSettings settings) _folderFor;
  final DateTime Function() _clock;

  AutoBackupSettings _settings;
  BackupFolder? _folder;
  List<BackupEntry>? _entries;
  String? _failure;
  Future<void>? _running;
  ({String name, String text})? _newest;
  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  /// Due a little early, so a check every quarter hour does not push an
  /// hourly backup back by a quarter each time.
  static const _slack = Duration(minutes: 5);

  AutoBackupSettings get settings => _settings;

  /// A change takes effect at once: turned on, the first backup is written.
  set settings(AutoBackupSettings value) {
    if (value == _settings) return;
    final moved = value.folder != _settings.folder;
    _settings = value;
    if (moved) {
      _folder = null;
      _entries = null;
      _newest = null;
    }
    notifyListeners();
    if (_timer != null) unawaited(runIfDue());
  }

  BackupFolder get folder => _folder ??= _folderFor(_settings);

  /// The backups in the folder, newest first; null until first read.
  List<BackupEntry>? get entries => _entries;

  /// Why the folder could not be used last time; null when it worked.
  String? get failure => _failure;

  /// Checks now, every [every] while the app runs, and when it is hidden.
  void start({
    Duration every = const Duration(minutes: 15),
    Duration first = const Duration(seconds: 20),
  }) {
    _timer?.cancel();
    // Not at once: the start of the app has better things to do.
    _timer = Timer(first, () {
      unawaited(runIfDue());
      _timer = Timer.periodic(every, (_) => unawaited(runIfDue()));
    });
    _lifecycle ??= AppLifecycleListener(onHide: () => unawaited(runIfDue()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  /// Reads the folder again.
  Future<void> refresh() async {
    await _list();
  }

  /// Writes a backup if one is due (see [AutoBackup]), then deletes the
  /// ones too old to keep.
  Future<void> runIfDue() => _serially(() async {
    if (!_settings.enabled) return;
    final entries = await _list();
    if (entries == null) return;
    final now = _clock();
    final newest = entries.firstOrNull;
    if (newest == null ||
        now.difference(newest.time) >= _settings.every.period - _slack) {
      final text = _export(now);
      if (newest == null || !await _sameAs(newest, text)) {
        await _write(BackupEntry.at(now), text);
      }
    }
    await _prune(now);
  });

  /// Writes a backup now, due or not. Throws [BackupFolderException] if
  /// the folder cannot be written.
  Future<BackupEntry> backUpNow({bool beforeRestore = false}) async {
    late BackupEntry entry;
    await _serially(() async {
      final now = _clock();
      entry = BackupEntry.at(now, beforeRestore: beforeRestore);
      if (!await _write(entry, _export(now))) {
        throw BackupFolderException(_failure ?? 'unknown');
      }
    });
    return entry;
  }

  /// What [entry] holds. Throws [BackupFolderException] or, for a damaged
  /// file, [FormatException].
  Future<BackupContents> read(BackupEntry entry) async =>
      parseBackup(await folder.read(entry));

  /// What restoring [contents] would change.
  RestorePlan planRestore(BackupContents contents) => RestorePlan.of(
    contents,
    store: store,
    places: places?.places ?? const [],
  );

  /// Backs up what is there now, then applies [plan]; if that backup fails,
  /// nothing changes and [BackupFolderException] is thrown. Returns the
  /// backup of the state before.
  Future<BackupEntry> restore(RestorePlan plan) async {
    final before = await backUpNow(beforeRestore: true);
    plan.apply(store, places: places);
    return before;
  }

  /// Runs [body] unless a run is under way, then waits for that one instead:
  /// two runs at once could both write, or prune what the other just read.
  Future<void> _serially(Future<void> Function() body) async {
    for (var running = _running; running != null; running = _running) {
      try {
        await running;
      } on Object {
        // That run's caller gets its error; this one starts afresh.
      }
    }
    final run = _running = body();
    try {
      await run;
    } finally {
      _running = null;
    }
  }

  String _export(DateTime now) =>
      exportBackup(store, now: now, places: places?.places ?? const []);

  Future<List<BackupEntry>?> _list() async {
    try {
      final entries = await folder.list();
      _entries = entries;
      _failure = null;
      return entries;
    } on BackupFolderException catch (error) {
      _entries = const [];
      _failure = error.code;
      return null;
    } finally {
      notifyListeners();
    }
  }

  Future<bool> _sameAs(BackupEntry newest, String text) async {
    var known = _newest;
    if (known == null || known.name != newest.name) {
      try {
        known = (
          name: newest.name,
          text: backupWithoutTime(await folder.read(newest)),
        );
      } on BackupFolderException {
        return false;
      }
      _newest = known;
    }
    return known.text == backupWithoutTime(text);
  }

  Future<bool> _write(BackupEntry entry, String text) async {
    try {
      await folder.write(entry, text);
      _newest = (name: entry.name, text: backupWithoutTime(text));
      _entries = newestFirst([...?_entries, entry]);
      _failure = null;
      return true;
    } on BackupFolderException catch (error) {
      _failure = error.code;
      return false;
    } finally {
      notifyListeners();
    }
  }

  Future<void> _prune(DateTime now) async {
    final entries = _entries;
    if (entries == null || entries.length < 2) return;
    final cutoff = now.subtract(_settings.keep.age);
    final old = [
      for (final entry in entries.skip(1))
        if (entry.time.isBefore(cutoff)) entry,
    ];
    if (old.isEmpty) return;
    final deleted = <BackupEntry>{};
    for (final entry in old) {
      try {
        await folder.delete(entry);
        deleted.add(entry);
      } on BackupFolderException {
        // Tried again at the next run.
      }
    }
    _entries = [
      for (final entry in entries)
        if (!deleted.contains(entry)) entry,
    ];
    notifyListeners();
  }
}
