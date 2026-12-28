import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

/// Keeps the Dart isolates of one process from having the database open
/// at the same time.
///
/// On Android the app, a background sync and the button of a reminder each
/// run in an engine of their own, all in the app's process and Dart VM. Each
/// keeps the tasks in memory and writes them back, so two at once would
/// overwrite each other. The holder registers a port under one name with
/// [IsolateNameServer], which every isolate of the VM sees; the app's lease
/// also takes ticks and new tasks from the others ([forwardCompletion],
/// [forwardNewTask]), since it is the only one with the tasks on screen.
///
/// Windows starts separate processes and guards the database with a named
/// mutex instead (windows/runner/main.cpp).
class DatabaseLease {
  DatabaseLease._(this._port, this._isApp) {
    _port.listen(_answer);
  }

  static const _name = 'dev.todoapp.tasks.database';

  /// How long a holder has to answer a ping. An isolate that ended without
  /// [release] (its engine was destroyed) leaves its name registered and
  /// never answers; a live one may be busy for a moment, the app's during
  /// its start or a large sync, so it counts as gone only after two pings
  /// in a row went unanswered.
  static const _answerTimeout = Duration(seconds: 3);

  final ReceivePort _port;
  final bool _isApp;
  void Function(String taskId)? _onComplete;
  final _pending = <String>[];
  void Function(String json)? _onAdd;
  final _pendingAdds = <String>[];

  /// Waits until no other isolate holds the database, then holds it.
  ///
  /// The [app]'s lease takes reminder ticks, see [onComplete]. Returns null
  /// when [timeout] passes first.
  static Future<DatabaseLease?> acquire({
    bool app = false,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final deadline = DateTime.now().add(timeout);
    final port = ReceivePort('database lease');
    // Once more after the last answer, which may have freed the name.
    while (true) {
      if (IsolateNameServer.registerPortWithName(port.sendPort, _name)) {
        return DatabaseLease._(port, app);
      }
      if (!DateTime.now().isBefore(deadline)) break;
      final holder = IsolateNameServer.lookupPortByName(_name);
      if (holder == null) continue;
      if (await _ask(holder, const ['ping']) != null) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
    port.close();
    return null;
  }

  /// Hands [taskId] to the app to tick off, if the app holds the database.
  ///
  /// False when nobody or another isolate holds it; the caller then takes
  /// the lease and ticks the task off itself.
  static Future<bool> forwardCompletion(String taskId) async {
    final holder = IsolateNameServer.lookupPortByName(_name);
    if (holder == null) return false;
    return await _ask(holder, ['complete', taskId]) == true;
  }

  /// The holder that left the last question unanswered, across calls: a
  /// caller trying to forward, then to acquire, in a loop, has asked twice.
  static SendPort? _silent;

  /// Notes whether [holder] answered; the second miss in a row removes its
  /// name, unless another holder registered since.
  static void _note(SendPort holder, {required bool answered}) {
    if (answered) {
      _silent = null;
    } else if (_silent != holder) {
      _silent = holder;
    } else {
      _silent = null;
      if (IsolateNameServer.lookupPortByName(_name) == holder) {
        IsolateNameServer.removePortNameMapping(_name);
      }
    }
  }

  /// Hands a new task, as JSON, to the app to add, if the app holds the
  /// database; false otherwise, as for [forwardCompletion].
  static Future<bool> forwardNewTask(String json) async {
    final holder = IsolateNameServer.lookupPortByName(_name);
    if (holder == null) return false;
    return await _ask(holder, ['add', json]) == true;
  }

  /// Adds the tasks other isolates forward, like [onComplete].
  set onAdd(void Function(String json) handler) {
    _onAdd = handler;
    for (final json in _pendingAdds) {
      handler(json);
    }
    _pendingAdds.clear();
  }

  /// Ticks off the tasks other isolates forward, once the app's tasks are
  /// loaded; ticks that came before wait until then.
  set onComplete(void Function(String taskId) handler) {
    _onComplete = handler;
    for (final taskId in _pending) {
      handler(taskId);
    }
    _pending.clear();
  }

  void release() {
    IsolateNameServer.removePortNameMapping(_name);
    _port.close();
  }

  void _answer(Object? message) {
    if (message is! List || message.isEmpty || message.last is! SendPort) {
      return;
    }
    final reply = message.last as SendPort;
    switch (message.first) {
      case 'ping':
        reply.send(true);
      case 'complete' when _isApp && message[1] is String:
        final taskId = message[1] as String;
        final handler = _onComplete;
        handler == null ? _pending.add(taskId) : handler(taskId);
        reply.send(true);
      case 'add' when _isApp && message[1] is String:
        final json = message[1] as String;
        final handler = _onAdd;
        handler == null ? _pendingAdds.add(json) : handler(json);
        reply.send(true);
      default:
        reply.send(false);
    }
  }

  /// Sends [message] with a reply port to [holder]; null without an answer.
  static Future<Object?> _ask(SendPort holder, List<Object> message) async {
    final reply = ReceivePort('database lease reply');
    try {
      holder.send([...message, reply.sendPort]);
      final answer = await reply.first.timeout(
        _answerTimeout,
        onTimeout: () => null,
      );
      _note(holder, answered: answer != null);
      return answer;
    } finally {
      reply.close();
    }
  }
}
