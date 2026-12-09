import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'dav_client.dart';

/// The Nextcloud account the app syncs with.
@immutable
class NextcloudAccount {
  const NextcloudAccount({
    required this.server,
    required this.user,
    required this.password,
  });

  /// Base address of the Nextcloud without a trailing slash, e.g.
  /// `https://cloud.example.com` or `https://example.com/nextcloud`.
  final Uri server;
  final String user;

  /// An app password; empty when the stored one could not be read back.
  final String password;

  /// The WebDAV root; CalDAV calendars live below it.
  Uri get davRoot => server.replace(path: '${server.path}/remote.php/dav/');

  /// Basic authentication sends the password readable to anyone on the way.
  bool get unencrypted => server.isScheme('http');

  @override
  bool operator ==(Object other) =>
      other is NextcloudAccount &&
      other.server == server &&
      other.user == user &&
      other.password == password;

  @override
  int get hashCode => Object.hash(server, user, password);

  // Without the password, so it cannot end up in a log.
  @override
  String toString() => 'NextcloudAccount($user at $server)';
}

/// The base address of a Nextcloud from what a user typed or pasted.
///
/// Adds `https://` when no scheme is given, and cuts off the path of a page
/// inside Nextcloud (a link copied from the Files app, say). Null for text
/// that is no web address.
Uri? parseServerAddress(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'https://$text';
  final uri = Uri.tryParse(text);
  if (uri == null ||
      !(uri.isScheme('https') || uri.isScheme('http')) ||
      uri.host.isEmpty) {
    return null;
  }
  var path = uri.path;
  for (final page in ['/index.php', '/remote.php', '/apps/', '/login']) {
    final at = path.indexOf(page);
    if (at >= 0) path = path.substring(0, at);
  }
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  return Uri(
    scheme: uri.scheme.toLowerCase(),
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  );
}

enum ConnectionResult {
  connected,
  unauthorized,
  notNextcloud,
  untrustedCertificate,
  unreachable,
}

typedef ConnectionCheck =
    Future<ConnectionResult> Function(NextcloudAccount account);

/// Asks the server for the account's user (a WebDAV PROPFIND of
/// `current-user-principal`), which only succeeds with working credentials
/// at a working DAV endpoint.
Future<ConnectionResult> checkConnection(
  NextcloudAccount account, {
  HttpClient? client,
  Duration timeout = const Duration(seconds: 15),
}) async {
  final dav = DavClient(account, client: client, timeout: timeout);
  try {
    final response = await dav.send(
      'PROPFIND',
      account.davRoot,
      body: _currentUserPrincipal,
      headers: {'Depth': '0'},
    );
    return switch (response.status) {
      207 => ConnectionResult.connected,
      403 => ConnectionResult.unauthorized,
      _ => ConnectionResult.notNextcloud,
    };
  } on DavException catch (error) {
    return switch (error.failure) {
      SyncFailure.unauthorized => ConnectionResult.unauthorized,
      SyncFailure.certificate => ConnectionResult.untrustedCertificate,
      SyncFailure.offline => ConnectionResult.unreachable,
      SyncFailure.server => ConnectionResult.notNextcloud,
    };
  } finally {
    dav.close();
  }
}

const _currentUserPrincipal =
    '<?xml version="1.0" encoding="utf-8"?>'
    '<d:propfind xmlns:d="DAV:"><d:prop><d:current-user-principal/></d:prop>'
    '</d:propfind>';

/// The Nextcloud account, once one is set up.
class AccountController extends ChangeNotifier {
  AccountController({this._account, this.check = checkConnection});

  NextcloudAccount? _account;

  /// Tried before an account is saved; tests replace it.
  final ConnectionCheck check;

  NextcloudAccount? get account => _account;

  set account(NextcloudAccount? value) {
    if (value == _account) return;
    _account = value;
    notifyListeners();
  }
}
