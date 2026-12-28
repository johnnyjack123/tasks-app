import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../features/reminders/reminder_plan.dart';
import '../features/reminders/reminder_scheduler.dart';
import '../features/sync/nextcloud_account.dart';

/// Reminders and the background sync on Linux, where nothing in the system
/// does either on every desktop: `tasks_agent` (linux/runner/agent.cc), a
/// small program next to the app that runs from sign-in on. This tells it
/// what to show, whether to sync, and starts it.
class LinuxAgent implements NotificationBackend {
  LinuxAgent({
    required this.directory,
    required this.autostart,
    required this.executable,
    required this.completeLabel,
    this._start = _startDetached,
    this._clock = DateTime.now,
  });

  /// Where the app leaves its notes for the agent.
  final Directory directory;

  /// The user's folder of programs to start at sign-in.
  final Directory autostart;
  final String executable;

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
    return LinuxAgent(
      directory: Directory(
        '${(await getApplicationSupportDirectory()).path}/agent',
      ),
      autostart: Directory(
        '${config == null || config.isEmpty ? '${environment['HOME']}/.config' : config}'
        '/autostart',
      ),
      executable:
          '${File(Platform.resolvedExecutable).parent.path}/tasks_agent',
      completeLabel: completeLabel,
    );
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
    await directory.create(recursive: true);
    await _replace(File('${directory.path}/reminders.ini'), '$text');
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
      } on IOException catch (error, stack) {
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
    update();
  }

  @visibleForTesting
  Future<void> setSyncs(bool syncs) async {
    final marker = File('${directory.path}/sync');
    if (syncs) {
      await marker.create(recursive: true);
    } else if (await marker.exists()) {
      await marker.delete();
    }
    final had = _syncs;
    _syncs = syncs;
    if (syncs && !had) await _ensureRunning();
  }

  /// Starts the agent, now and with every sign-in. One that runs already
  /// makes the second end at once.
  Future<void> _ensureRunning() async {
    final entry = File('${autostart.path}/dev.todoapp.todo_app.agent.desktop');
    final command = 'Exec=${_quote(executable)} ${_quote(directory.path)}';
    // Left alone while it is right: desktops note in it that the user
    // switched it off.
    if (!await entry.exists() ||
        !(await entry.readAsLines()).contains(command)) {
      await autostart.create(recursive: true);
      await _replace(
        entry,
        '[Desktop Entry]\n'
        'Type=Application\n'
        'Name=Tasks\n'
        'Comment=Reminders and background sync\n'
        '$command\n'
        'Icon=dev.todoapp.todo_app\n'
        'NoDisplay=true\n'
        'X-GNOME-Autostart-enabled=true\n',
      );
    }
    await _start(executable, [directory.path]);
  }

  /// In one go, so nobody reads half a file.
  static Future<void> _replace(File file, String text) async {
    final part = File('${file.path}.part');
    await part.writeAsString(text, flush: true);
    await part.rename(file.path);
  }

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
