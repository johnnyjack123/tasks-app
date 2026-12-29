import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../platform/open_url.dart';
import 'app_folder.dart';
import 'dav_client.dart';
import 'nextcloud_login.dart';

/// The Nextcloud account the app syncs with.
@immutable
class NextcloudAccount {
  const NextcloudAccount({
    required this.server,
    required this.user,
    required this.password,
    this.userId,
    this.fromBrowser = false,
    this.folder,
  });

  /// Base address of the Nextcloud without a trailing slash, e.g.
  /// `https://cloud.example.com` or `https://example.com/nextcloud`.
  final Uri server;

  /// What the user signs in with, which may be an email address. An app
  /// password only works together with the name it was made for.
  final String user;

  /// An app password; empty when the stored one could not be read back.
  final String password;

  /// The server's own name for the user, which its paths contain; null until
  /// a [ConnectionCheck] found it.
  final String? userId;

  /// Whether [password] was made for this app by a sign-in in the browser,
  /// so nothing else uses it and it goes when the app signs out.
  final bool fromBrowser;

  /// The app's own folder at the top of the user's files, such as `Tasks`
  /// or `Tasks (2)`, which every file the app keeps there is in; null until
  /// one was set up (setUpAppFolder). The FileGuard lets nothing else in
  /// the files be read or written.
  final String? folder;

  /// The user in paths on the server.
  String get pathUser => userId ?? user;

  NextcloudAccount withUserId(String? userId) => NextcloudAccount(
    server: server,
    user: user,
    password: password,
    userId: userId,
    fromBrowser: fromBrowser,
    folder: folder,
  );

  NextcloudAccount withFolder(String? folder) => NextcloudAccount(
    server: server,
    user: user,
    password: password,
    userId: userId,
    fromBrowser: fromBrowser,
    folder: folder,
  );

  /// The WebDAV root; CalDAV calendars live below it.
  Uri get davRoot => server.replace(path: '${server.path}/remote.php/dav/');

  /// The top of the user's files over WebDAV,
  /// `…/remote.php/dav/files/<user>`, without a trailing slash.
  Uri get filesRoot => server.replace(
    pathSegments: [
      ...server.pathSegments.where((s) => s.isNotEmpty),
      'remote.php',
      'dav',
      'files',
      pathUser,
    ],
  );

  /// Basic authentication sends the password readable to anyone on the way.
  bool get unencrypted => server.isScheme('http');

  @override
  bool operator ==(Object other) =>
      other is NextcloudAccount &&
      other.server == server &&
      other.user == user &&
      other.password == password &&
      other.userId == userId &&
      other.fromBrowser == fromBrowser &&
      other.folder == folder;

  @override
  int get hashCode =>
      Object.hash(server, user, password, userId, fromBrowser, folder);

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

/// How a check went, and once connected the user's id, if the server told.
typedef Connection = ({ConnectionResult result, String? userId});

typedef ConnectionCheck = Future<Connection> Function(NextcloudAccount account);

/// Asks the server for the account's user (a WebDAV PROPFIND of
/// `current-user-principal`), which only succeeds with working credentials
/// at a working DAV endpoint.
Future<Connection> checkConnection(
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
    final result = switch (response.status) {
      207 => ConnectionResult.connected,
      403 => ConnectionResult.unauthorized,
      _ => ConnectionResult.notNextcloud,
    };
    return (
      result: result,
      userId: result == ConnectionResult.connected
          ? _userIdIn(response.body)
          : null,
    );
  } on DavException catch (error) {
    final result = switch (error.failure) {
      SyncFailure.unauthorized => ConnectionResult.unauthorized,
      SyncFailure.certificate => ConnectionResult.untrustedCertificate,
      SyncFailure.offline => ConnectionResult.unreachable,
      SyncFailure.server => ConnectionResult.notNextcloud,
    };
    return (result: result, userId: null);
  } finally {
    dav.close();
  }
}

/// The user's id from the principal a server answered with, e.g.
/// `/remote.php/dav/principals/users/anna/`.
String? _userIdIn(String multistatus) {
  final href = RegExp(
    r'/principals/users/([^/<\s]+)/?\s*<',
  ).firstMatch(multistatus)?.group(1);
  if (href == null) return null;
  try {
    return Uri.decodeComponent(href);
  } on ArgumentError {
    return null;
  }
}

/// Withdraws an app password the browser sign-in made, so it does not stay
/// in the user's list of devices. The app signs out either way, as Nextcloud
/// asks clients to.
Future<void> revokeAppPassword(NextcloudAccount account) async {
  final dav = DavClient(account, timeout: const Duration(seconds: 15));
  try {
    await dav.send(
      'DELETE',
      account.server.replace(
        path: '${account.server.path}/ocs/v2.php/core/apppassword',
      ),
      headers: {'OCS-APIRequest': 'true'},
    );
  } on DavException {
    // Offline, or withdrawn on the server already.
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
  AccountController({
    this._account,
    this.check = checkConnection,
    this.login = _loginInBrowser,
    this.revoke = revokeAppPassword,
    this.setUpFolder = setUpAppFolder,
  });

  NextcloudAccount? _account;

  // Tests replace these.

  /// Tried before an account is saved.
  final ConnectionCheck check;

  /// Starts signing in to a server in the browser.
  final NextcloudLogin Function(Uri server) login;

  /// Withdraws the password of an account that came from the browser once
  /// it is signed out or replaced.
  final Future<void> Function(NextcloudAccount account) revoke;

  /// Finds or makes the app's folder in the account's files, and returns
  /// its name ([NextcloudAccount.folder]).
  final Future<String> Function(NextcloudAccount account) setUpFolder;

  static NextcloudLogin _loginInBrowser(Uri server) =>
      NextcloudLogin(server: server, openBrowser: openUrl);

  NextcloudAccount? get account => _account;

  set account(NextcloudAccount? value) {
    final old = _account;
    if (value == old) return;
    _account = value;
    // Another account, or the folder found: the old problem is over.
    _folderProblem = null;
    notifyListeners();
    if (old != null &&
        old.fromBrowser &&
        old.password.isNotEmpty &&
        old.password != value?.password) {
      unawaited(revoke(old));
    }
  }

  /// Why [account] has no app folder ([NextcloudAccount.folder]) after the
  /// last try to set it up in this run of the app; null while it has one,
  /// or no try has ended yet (e.g. offline).
  AppFolderProblem? get folderProblem => _folderProblem;
  AppFolderProblem? _folderProblem;

  set folderProblem(AppFolderProblem? value) {
    if (value == _folderProblem) return;
    _folderProblem = value;
    notifyListeners();
  }
}
