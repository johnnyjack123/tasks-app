import 'dart:async';
import 'dart:convert' show LineSplitter;
import 'dart:io' show Platform, Process, ProcessStartMode;

import 'package:flutter/foundation.dart';
import 'package:fsguard/fsguard.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../features/reminders/reminder_plan.dart';
import '../features/reminders/reminder_scheduler.dart';
import '../features/sync/nextcloud_account.dart';
import 'app_files.dart' show secretPatterns;

/// Reminders and the background sync on Linux, where nothing in the system
/// does either on every desktop: `tasks_agent` (linux/runner/agent.cc), a
/// small program next to the app that runs from sign-in on. This tells it
/// what to show, whether to sync, and starts it.
///
/// Its files go through a guard of its own ([_guard]) that knows only
/// [directory], and its entry in [autostart] for as long as it writes it.
class LinuxAgent implements NotificationBackend {
  LinuxAgent({
    required this.directory,
    required this.autostart,
    required this.executable,
    required this.completeLabel,
    this._start = _startDetached,
    this._clock = DateTime.now,
  }) : _guard = Guard()
         ..addRoot(
           directory,
           name: 'agent',
           // Delete: the file that tells the agent to sync, once signed
           // out.
           perms: Perms.read | Perms.create | Perms.modify | Perms.delete,
           deny: secretPatterns,
           create: true,
         );

  /// Where the app leaves its notes for the agent.
  final String directory;

  /// The user's folder of programs to start at sign-in.
  final String autostart;
  final String executable;
  final Guard _guard;

  /// The label of a reminder's button.
  final String Function() completeLabel;
  final Future<void> Function(String executable, List<String> arguments) _start;
  final DateTime Function() _clock;

  /// What the agent has to do, as far as this run of the app told it.
  bool _reminds = false;
  bool _syncs = false;

  /// The latest reminder the agent was told of that lay ahead. Once it has
  /// passed, with nothing on screen and no sync, the agent ends after a
  /// minute; a later reminder must start it again.
  DateTime? _waitsUntil;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  /// Null on other platforms.
  static Future<LinuxAgent?> forPlatform({
    required String Function() completeLabel,
  }) async {
    if (!supported) return null;
    final environment = Platform.environment;
    final config = environment['XDG_CONFIG_HOME'];
    try {
      return LinuxAgent(
        directory: p.join(
          (await getApplicationSupportDirectory()).path,
          'agent',
        ),
        autostart: p.join(
          config == null || config.isEmpty
              ? p.join(environment['HOME'] ?? '', '.config')
              : config,
          'autostart',
        ),
        executable: p.join(
          p.dirname(Platform.resolvedExecutable),
          'tasks_agent',
        ),
        completeLabel: completeLabel,
      );
    } on Object catch (error) {
      // Its folder cannot be made or used: reminders come only while the
      // app is open, which beats an app that does not start.
      debugPrint('Linux agent: $error');
      return null;
    }
  }

  static Future<void> _startDetached(String executable, List<String> args) =>
      Process.start(executable, args, mode: ProcessStartMode.detached);

  // The agent takes the whole plan and finds the changes itself, so it is
  // right again after anything went wrong.
  @override
  Future<void> schedule(Reminder reminder) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> settle(Iterable<Reminder> held) async {
    final text = StringBuffer()
      ..writeln('[labels]')
      ..writeln('complete=${_escape(completeLabel())}');
    for (final reminder in held) {
      text
        ..writeln()
        ..writeln('[reminder ${reminder.id}]')
        ..writeln('at=${reminder.at.millisecondsSinceEpoch}')
        ..writeln('task=${_escape(reminder.taskId)}')
        ..writeln('title=${_escape(reminder.title)}')
        ..writeln('body=${_escape(reminder.body)}');
      if (reminder.follows) text.writeln('follows=true');
    }
    // Atomic, so the agent never reads half a plan.
    _guard.write(p.join(directory, 'reminders.ini'), '$text');
    final now = _clock();
    final waiting = _waitsUntil?.isAfter(now) ?? false;
    _waitsUntil = null;
    for (final reminder in held) {
      if (reminder.at.isAfter(_waitsUntil ?? now)) _waitsUntil = reminder.at;
    }
    final had = _reminds;
    _reminds = held.isNotEmpty;
    if ((_reminds && !had) || (_waitsUntil != null && !waiting)) {
      await _ensureRunning();
    }
  }

  /// Syncs in the background as long as there is an account.
  void follow(AccountController accounts) {
    Future<void> update() async {
      try {
        await setSyncs(accounts.account != null);
      } on FsGuardError catch (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'background sync',
          ),
        );
      }
    }

    accounts.addListener(update);
    unawaited(update());
  }

  @visibleForTesting
  Future<void> setSyncs(bool syncs) async {
    final marker = p.join(directory, 'sync');
    if (syncs) {
      _guard.write(marker, '');
    } else if (_guard.exists(marker)) {
      _guard.deleteFile(marker);
    }
    final had = _syncs;
    _syncs = syncs;
    if (syncs && !had) await _ensureRunning();
  }

  /// Starts the agent, now and with every sign-in. One that runs already
  /// makes the second end at once.
  Future<void> _ensureRunning() async {
    final command = 'Exec=${_quote(executable)} ${_quote(directory)}';
    _writeEntry(
      command,
      '[Desktop Entry]\n'
      'Type=Application\n'
      'Name=Tasks\n'
      'Comment=Reminders and background sync\n'
      '$command\n'
      'Icon=dev.todoapp.todo_app\n'
      'NoDisplay=true\n'
      'X-GNOME-Autostart-enabled=true\n',
    );
    await _start(executable, [directory]);
  }

  /// Writes [text] as the agent's autostart entry unless it holds
  /// [command] already: left alone while it is right, as desktops note in
  /// it that the user switched it off.
  ///
  /// The guard reaches the entry alone while it is read and written, or,
  /// for a new one, the folder only to create a file in; nothing else of
  /// the user's autostart programs.
  void _writeEntry(String command, String text) {
    final entry = p.join(autostart, _entryName);
    final Grant grant;
    try {
      grant = _guard.grant(entry, Perms.read | Perms.modify);
    } on FsGuardError catch (error) {
      // No entry yet: a grant needs something that exists.
      if (error.code != 'invalid-policy') rethrow;
      _guard.addRoot(
        autostart,
        name: 'autostart',
        perms: Perms.create,
        deny: secretPatterns,
        // Missing on a desktop that never started anything at sign-in.
        create: true,
      );
      try {
        _guard.write(entry, text);
      } finally {
        _guard.removeRoot('autostart');
      }
      return;
    }
    try {
      final lines = const LineSplitter().convert(_guard.readText(entry));
      // In place: a grant of one file creates nothing beside it.
      if (!lines.contains(command)) _guard.write(entry, text);
    } finally {
      grant.revoke();
    }
  }

  static const _entryName = 'dev.todoapp.todo_app.agent.desktop';

  /// [text] as a value in a GLib key file.
  static String _escape(String text) => text
      .replaceAll('\u0000', '')
      .replaceAll(r'\', r'\\')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r')
      .replaceAll('\t', r'\t')
      .replaceFirst(RegExp('^ '), r'\s');

  /// [argument] in the `Exec` line of a desktop entry: quoted for the command
  /// line, and the backslashes once more as in every value there.
  static String _quote(String argument) {
    final quoted = argument.replaceAllMapped(
      RegExp(r'["`$\\]'),
      (match) => '\\${match[0]}',
    );
    return '"${quoted.replaceAll(r'\', r'\\').replaceAll('%', '%%')}"';
  }
}
