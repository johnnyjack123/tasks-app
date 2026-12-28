/// Signing in to Nextcloud in the browser: its Login Flow v2.
///
/// The server hands out a page for the user to sign in on and grant access,
/// and a token to ask with until they did. The answer is a password made for
/// this app alone, so the app never sees the user's own, and two-factor or
/// single sign-on work as in any browser.
/// https://docs.nextcloud.com/server/latest/developer_manual/client_apis/LoginFlow/
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'http_limits.dart';
import 'nextcloud_account.dart';

enum LoginFailure {
  cancelled,

  /// Nobody finished signing in while the token was valid.
  timedOut,

  /// The address answers, but not as a Nextcloud with this sign-in does.
  notNextcloud,
  untrustedCertificate,
  unreachable,
  noBrowser,
}

class LoginException implements Exception {
  const LoginException(this.failure, [this.detail]);

  final LoginFailure failure;
  final String? detail;

  @override
  String toString() =>
      'LoginException(${failure.name}${detail == null ? '' : ', $detail'})';
}

/// One sign-in; [cancel] ends the wait for the browser.
class NextcloudLogin {
  NextcloudLogin({
    required this.server,
    required this.openBrowser,
    HttpClient? client,
    this.pollInterval = const Duration(seconds: 1),
    this.validity = const Duration(minutes: 20),
    this.requestTimeout = const Duration(seconds: 15),
  }) : _http = client ?? HttpClient() {
    _http
      ..connectionTimeout = requestTimeout
      ..userAgent = _appName;
  }

  final Uri server;
  final Future<void> Function(Uri url) openBrowser;
  final Duration pollInterval;

  /// How long the server keeps the token.
  final Duration validity;
  final Duration requestTimeout;
  final HttpClient _http;
  final _cancelled = Completer<Never>()..future.ignore();

  /// Shown on the page that asks for access, and names the password in the
  /// user's list of devices.
  static String get _appName {
    final system = switch (defaultTargetPlatform) {
      TargetPlatform.android => 'Android',
      TargetPlatform.iOS => 'iOS',
      TargetPlatform.linux => 'Linux',
      TargetPlatform.macOS => 'macOS',
      _ => 'Windows',
    };
    return 'Tasks ($system)';
  }

  void cancel() {
    if (_cancelled.isCompleted) return;
    _cancelled.completeError(const LoginException(LoginFailure.cancelled));
  }

  /// Opens the browser and waits for the user to grant access there.
  ///
  /// Throws [LoginException]. The account's [NextcloudAccount.userId] is not
  /// known yet; [checkConnection] finds it.
  Future<NextcloudAccount> signIn() async {
    try {
      return await Future.any([_signIn(), _cancelled.future]);
    } finally {
      _http.close(force: true);
    }
  }

  Future<NextcloudAccount> _signIn() async {
    final (:login, :endpoint, :token) = await _start();
    if (_cancelled.isCompleted) return _cancelled.future;
    try {
      await openBrowser(login);
    } on Exception catch (error) {
      throw LoginException(LoginFailure.noBrowser, '$error');
    }
    return _awaitGrant(endpoint, token);
  }

  Future<({Uri login, Uri endpoint, String token})> _start() async {
    final (int status, String body) answer;
    try {
      answer = await _post(
        server.replace(path: '${server.path}/index.php/login/v2'),
      );
    } on HandshakeException {
      throw const LoginException(LoginFailure.untrustedCertificate);
    } on IOException catch (error) {
      throw LoginException(LoginFailure.unreachable, '$error');
    } on TimeoutException {
      throw const LoginException(LoginFailure.unreachable, 'timeout');
    }
    if (_json(answer) case {
      'login': final String login,
      'poll': {'endpoint': final String endpoint, 'token': final String token},
    }) {
      final page = _trusted(login);
      final poll = _trusted(endpoint);
      if (page != null && poll != null) {
        return (login: page, endpoint: poll, token: token);
      }
    }
    throw LoginException(LoginFailure.notNextcloud, 'HTTP ${answer.$1}');
  }

  Future<NextcloudAccount> _awaitGrant(Uri endpoint, String token) async {
    final waited = Stopwatch()..start();
    while (waited.elapsed < validity) {
      await Future<void>.delayed(pollInterval);
      if (_cancelled.isCompleted) return _cancelled.future;
      final (int status, String body) answer;
      try {
        answer = await _post(endpoint, form: {'token': token});
      } on IOException {
        // A phone changes networks while its user signs in; ask again.
        continue;
      } on TimeoutException {
        continue;
      }
      final status = answer.$1;
      // 404 until access is granted; the others pass by themselves.
      if (status == 404 || status == 429 || status >= 500) continue;
      if (_json(answer)
          case {
                'loginName': final String user,
                'appPassword': final String password,
              } &&
              final granted) {
        final named = granted['server'];
        final address = named is String ? _trusted(named) : null;
        return NextcloudAccount(
          server: address == null
              ? server
              : parseServerAddress('$address') ?? server,
          user: user,
          password: password,
          fromBrowser: true,
        );
      }
      throw LoginException(LoginFailure.notNextcloud, 'HTTP $status');
    }
    throw const LoginException(LoginFailure.timedOut);
  }

  /// A web address the server named, or null for anything else: the system
  /// would run a `file:` one.
  ///
  /// Nextcloud behind a proxy that ends TLS may call itself `http`. A server
  /// reached through TLS stays on it.
  Uri? _trusted(String address) {
    final uri = Uri.tryParse(address);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.isScheme('https')) return uri;
    if (!uri.isScheme('http')) return null;
    return server.isScheme('https') ? uri.replace(scheme: 'https') : uri;
  }

  static Map<String, Object?>? _json((int, String) answer) {
    if (answer.$1 != 200) return null;
    try {
      final json = jsonDecode(answer.$2);
      return json is Map<String, Object?> ? json : null;
    } on FormatException {
      return null;
    }
  }

  Future<(int, String)> _post(
    Uri uri, {
    Map<String, String> form = const {},
  }) async {
    for (var hop = 0; ; hop++) {
      final request = await _http.postUrl(uri).timeout(requestTimeout);
      request
        ..followRedirects = false
        ..headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
        )
        ..write(Uri(queryParameters: form.isEmpty ? null : form).query);
      final response = await request.close().timeout(requestTimeout);
      final String body;
      try {
        body = utf8.decode(
          await readLimited(response, maxLoginResponse).timeout(requestTimeout),
          allowMalformed: true,
        );
      } on TooLarge {
        // Not what Nextcloud answers; read as no answer at all.
        return (0, '');
      }
      // Mostly from http to https. Dart follows no redirect of a POST.
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (hop < 3 &&
          location != null &&
          const {301, 302, 307, 308}.contains(response.statusCode)) {
        final next = uri.resolve(location);
        // The poll's form holds the token that fetches the app password.
        if (keepsCredentials(uri, next)) {
          uri = next;
          continue;
        }
      }
      return (response.statusCode, body);
    }
  }
}
