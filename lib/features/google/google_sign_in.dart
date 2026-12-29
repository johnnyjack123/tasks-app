/// Signing in to Google for a one-off read of Google Tasks, the way Google
/// prescribes for desktop apps: the system browser, a redirect to a port on
/// this machine, and PKCE (RFC 7636), so no secret has to stay hidden.
///
/// The access token lives only in memory for the import; nothing is stored.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Read-only access to Google Tasks.
const googleTasksScope = 'https://www.googleapis.com/auth/tasks.readonly';

/// The OAuth client, created once by the user in the Google Cloud Console
/// (application type "Desktop app"). Google calls the second part a secret,
/// but for desktop apps it is not one; PKCE protects the sign-in.
class GoogleClient {
  const GoogleClient({required this.id, required this.secret});

  final String id;
  final String secret;

  bool get isComplete => id.trim().isNotEmpty && secret.trim().isNotEmpty;
}

/// The sign-in failed; [code] is OAuth's error code (e.g. `access_denied`
/// when the user declined) or `cancelled`.
class GoogleSignInException implements Exception {
  const GoogleSignInException(this.code, [this.detail]);

  final String code;
  final String? detail;

  @override
  String toString() => 'GoogleSignInException($code, $detail)';
}

/// One sign-in; [cancel] ends the wait for the browser.
class GoogleSignIn {
  GoogleSignIn({
    required this.client,
    required this.openBrowser,
    required this.donePage,
    HttpClient? http,
    Uri? authorizationEndpoint,
    Uri? tokenEndpoint,
  }) : _http = http ?? HttpClient(),
       _authorizationEndpoint =
           authorizationEndpoint ??
           Uri.https('accounts.google.com', '/o/oauth2/v2/auth'),
       _tokenEndpoint =
           tokenEndpoint ?? Uri.https('oauth2.googleapis.com', '/token');

  final GoogleClient client;
  final Future<void> Function(Uri url) openBrowser;

  /// The HTML the browser shows once Google sent it back here.
  final String donePage;

  final HttpClient _http;
  final Uri _authorizationEndpoint;
  final Uri _tokenEndpoint;
  final _cancelled = Completer<Never>();

  void cancel() {
    if (!_cancelled.isCompleted) {
      _cancelled.completeError(const GoogleSignInException('cancelled'));
    }
  }

  /// Opens the browser for the user to sign in and allow access, and
  /// returns an access token for [googleTasksScope].
  Future<String> accessToken({
    Duration timeout = const Duration(minutes: 10),
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    try {
      final redirect = 'http://${server.address.address}:${server.port}';
      final verifier = _random(64);
      final challenge = base64Url
          .encode(sha256.convert(ascii.encode(verifier)).bytes)
          .replaceAll('=', '');
      final state = _random(24);
      // Listening before the browser opens: a fast browser may come back
      // before openBrowser returns.
      final codeArrived = _awaitCode(server, state)..ignore();
      await openBrowser(
        _authorizationEndpoint.replace(
          queryParameters: {
            'client_id': client.id.trim(),
            'redirect_uri': redirect,
            'response_type': 'code',
            'scope': googleTasksScope,
            'code_challenge': challenge,
            'code_challenge_method': 'S256',
            'state': state,
          },
        ),
      );
      final code = await Future.any([codeArrived, _cancelled.future]).timeout(
        timeout,
        onTimeout: () => throw const GoogleSignInException('timeout'),
      );
      return await _exchange(code, redirect: redirect, verifier: verifier);
    } finally {
      await server.close(force: true);
    }
  }

  Future<String> _awaitCode(HttpServer server, String state) async {
    await for (final request in server) {
      final query = request.uri.queryParameters;
      // Browsers also ask for /favicon.ico and the like.
      if (query['state'] != state) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        continue;
      }
      request.response.headers.contentType = ContentType.html;
      request.response.write(donePage);
      await request.response.close();
      final error = query['error'];
      if (error != null) throw GoogleSignInException(error);
      final code = query['code'];
      if (code == null || code.isEmpty) {
        throw const GoogleSignInException('no_code');
      }
      return code;
    }
    throw const GoogleSignInException('cancelled');
  }

  Future<String> _exchange(
    String code, {
    required String redirect,
    required String verifier,
  }) async {
    final request = await _http.postUrl(_tokenEndpoint);
    request.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
      charset: 'utf-8',
    );
    request.write(
      Uri(
        queryParameters: {
          'code': code,
          'client_id': client.id.trim(),
          'client_secret': client.secret.trim(),
          'redirect_uri': redirect,
          'grant_type': 'authorization_code',
          'code_verifier': verifier,
        },
      ).query,
    );
    final response = await request.close();
    final body = await utf8.decodeStream(response);
    Object? json;
    try {
      json = jsonDecode(body);
    } on FormatException {
      json = null;
    }
    final token = json is Map<String, Object?> ? json['access_token'] : null;
    if (response.statusCode != 200 || token is! String) {
      final map = json is Map<String, Object?>
          ? json
          : const <String, Object?>{};
      throw GoogleSignInException(
        map['error'] as String? ?? 'token_${response.statusCode}',
        map['error_description'] as String?,
      );
    }
    return token;
  }
}

String _random(int length) {
  const chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
  final random = Random.secure();
  return String.fromCharCodes([
    for (var i = 0; i < length; i++)
      chars.codeUnitAt(random.nextInt(chars.length)),
  ]);
}
