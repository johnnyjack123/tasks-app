/// The app's own folder at the top of the user's Nextcloud files, and the
/// one gate every request to the server passes, which keeps the app inside
/// that folder.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;

import '../../l10n/app_localizations.dart';
import 'dav_client.dart';
import 'http_limits.dart';
import 'nextcloud_account.dart';

/// The name the app's folder gets, numbered when a folder of that name is
/// someone else's: `Tasks`, `Tasks (2)`, `Tasks (3)`, …
const appFolderName = 'Tasks';

/// A hidden file in the app's folder that tells it from a folder of the
/// same name the user made, so every device of the account finds the same
/// one. Nextcloud's web pages leave it out unless hidden files are shown.
const appFolderMarker = '.tasks-app';

/// A note in the app's folder for whoever opens it in Nextcloud: what the
/// folder is for, and to leave it be.
const appFolderReadme = 'README.txt';

/// [appFolderReadme]'s text, in every language of the app, as the devices
/// of one account may each speak another.
String appFolderReadmeText() {
  final texts = [
    for (final locale in AppLocalizations.supportedLocales)
      lookupAppLocalizations(locale).appFolderReadme,
  ];
  return '${texts.join('\n\n----\n\n')}\n';
}

/// The app folders, by files root and name, whose [appFolderReadme] this
/// process wrote or found.
final _readmeDone = <String>{};

/// Puts [appFolderReadme] into [account]'s app folder unless a file of that
/// name is there, which stays as it is. Once per folder and process, not
/// at every sync; a problem waits for the next one, as the note is no
/// reason for a sync to fail.
Future<void> ensureAppFolderReadme(
  NextcloudAccount account, {
  HttpClient? client,
}) async {
  final folder = account.folder;
  if (folder == null) return;
  final id = '${account.filesRoot}|$folder';
  if (_readmeDone.contains(id)) return;
  final dav = DavClient(account, client: client);
  try {
    final href =
        '${account.filesRoot.path}/${Uri.encodeComponent(folder)}/'
        '$appFolderReadme';
    try {
      await dav.put(
        href,
        appFolderReadmeText(),
        contentType: 'text/plain; charset=utf-8',
      );
    } on PreconditionFailed {
      // There already, perhaps changed by the user: left alone.
    }
    _readmeDone.add(id);
  } on DavException {
    // Offline or refused: the next sync tries again.
  } on TimeoutException {
    // Likewise.
  } finally {
    dav.close();
  }
}

const _markerText =
    'This folder belongs to the Tasks app: the attachments of tasks, saved '
    'places and settings. The app writes here; please leave it as it is. '
    'This file tells its devices that the folder is theirs.\n';

/// Thrown by [FileGuard] for a request it refuses. A server failure to the
/// code around it, which reports it, while nothing reaches the server.
class FileAccessDenied extends DavException {
  FileAccessDenied(String method, Uri url)
    : super(SyncFailure.server, 'outside the app folder: $method $url');
}

/// The one gate for requests to [account]'s Nextcloud ([DavClient.send],
/// NextcloudFiles): in the user's files only the app's folder
/// ([NextcloudAccount.folder]) and what is in it, so that no mistake
/// elsewhere in the app reaches the user's other files.
///
/// It also lets a listing of the top folder pass, by which the app's folder
/// is found ([setUpAppFolder]), and everything on the server outside the
/// files, such as calendars. The other ways into files (the old `webdav`
/// address, uploads, trash, versions, public shares), other users' files,
/// other servers and paths with `.` or `..` are refused.
///
/// The server is its host and port, as for a redirect ([keepsCredentials]):
/// a request may go from plain http to TLS on it, never another way, so
/// that an address in an answer (`//host:9999/`, `http://host/`) cannot
/// send the password to another service on the host, or in plain text.
class FileGuard {
  const FileGuard(this.account);

  final NextcloudAccount account;

  bool allows(String method, Uri url) {
    if (!keepsCredentials(account.server, url)) return false;
    final List<String> segments;
    try {
      segments = url.pathSegments.where((s) => s.isNotEmpty).toList();
    } on ArgumentError {
      // Not decodable: nothing the app makes.
      return false;
    } on FormatException {
      // An escape that is not UTF-8: nothing the app makes either.
      return false;
    }
    // `..%2F` decodes to one segment `../`, which a server or proxy that
    // decodes before resolving would follow upward.
    if (segments.any(
      (s) => s.split(RegExp(r'[/\\]')).any((p) => p == '.' || p == '..'),
    )) {
      return false;
    }
    if (segments.contains('public.php')) return false;
    // Wherever the server is installed: at its address, or wherever on the
    // host a redirect led.
    final at = segments.indexOf('remote.php');
    if (at < 0) return true;
    final rest = segments.sublist(at);
    if (_startsWith(rest, const ['remote.php', 'webdav'])) return false;
    if (!_startsWith(rest, const ['remote.php', 'dav']) || rest.length < 3) {
      return true;
    }
    final area = rest[2];
    if (const {'uploads', 'trashbin', 'versions'}.contains(area)) {
      return false;
    }
    if (area != 'files') return true;
    if (rest.length < 4 || rest[3] != account.pathUser) return false;
    final inFiles = rest.sublist(4);
    if (inFiles.isEmpty) return method == 'PROPFIND';
    final folder = account.folder;
    return folder != null && inFiles.first == folder;
  }

  /// Throws [FileAccessDenied] unless [allows].
  void check(String method, Uri url) {
    if (!allows(method, url)) throw FileAccessDenied(method, url);
  }

  static bool _startsWith(List<String> list, List<String> prefix) {
    if (list.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (list[i] != prefix[i]) return false;
    }
    return true;
  }
}

/// Why an account has no app folder after a try to set it up.
enum AppFolderProblem {
  /// The server keeps no files for the user, e.g. with Nextcloud's Files
  /// app turned off: attachments, places and settings stay on each device.
  noFiles,

  /// Looking for the folder or making it failed; the next sync tries
  /// again. Nothing else shows it, as the tasks sync without the folder.
  failed,
}

/// Thrown by [setUpAppFolder] when the server keeps no files for the user.
class NoUserFiles extends DavException {
  const NoUserFiles() : super(SyncFailure.server, 'no files for the user');
}

/// [account] with its app folder, set up now if it has none yet; [account]
/// as it is if the server keeps no files for it or the lookup fails, so
/// the tasks still sync and the files wait, with [onProblem] told why.
/// Losing the connection or the sign-in throws.
Future<NextcloudAccount> withAppFolder(
  NextcloudAccount account,
  Future<String> Function(NextcloudAccount account) setUp, {
  void Function(AppFolderProblem problem)? onProblem,
}) async {
  if (account.folder != null) return account;
  try {
    return account.withFolder(await setUp(account));
  } on NoUserFiles {
    onProblem?.call(AppFolderProblem.noFiles);
    return account;
  } on DavException catch (error) {
    if (error.failure != SyncFailure.server) rethrow;
    debugPrint('App folder not set up: $error');
    onProblem?.call(AppFolderProblem.failed);
    return account;
  } on Object catch (error) {
    // Such as an answer the lookup misread: up to 0.22.0 a folder name it
    // decoded twice threw here and stopped every sync of an account
    // without its folder. The tasks need no folder.
    debugPrint('App folder not set up: $error');
    onProblem?.call(AppFolderProblem.failed);
    return account;
  }
}

/// Finds the app's folder in [account]'s files, or makes one, and returns
/// its name.
///
/// The app's folder is the first of `Tasks`, `Tasks (2)`, … holding
/// [appFolderMarker], made by another device of the account. A `Tasks`
/// with the app's data from before there was a marker is taken over and
/// marked. Otherwise the first of those names that is free becomes the
/// app's folder, so a `Tasks` of the user's own, perhaps shared, is never
/// written to. A folder another user shares in is never the app's, even
/// with a marker: the tasks' files would go to that user's storage, and
/// be theirs to read and delete.
Future<String> setUpAppFolder(
  NextcloudAccount account, {
  HttpClient? client,
}) async {
  if (account.folder case final folder?) return folder;
  final http = client ?? HttpClient();
  final opened = <DavClient>[];
  // Each candidate through a client whose guard lets in that folder only.
  DavClient davIn(String? folder) {
    final dav = DavClient(account.withFolder(folder), client: http);
    opened.add(dav);
    return dav;
  }

  final root = '${account.filesRoot.path}/';
  String href(String folder, [String path = '']) =>
      '$root${Uri.encodeComponent(folder)}/$path';
  try {
    final top = await davIn(null).folderContents(root);
    if (top == null) throw const NoUserFiles();
    final folders = top.folders.difference(top.shared);
    final taken = {...top.folders, ...top.files};
    final candidates = folders.where((name) => _numberOf(name) != null).toList()
      ..sort((a, b) => _numberOf(a)!.compareTo(_numberOf(b)!));
    for (final name in candidates) {
      final dav = davIn(name);
      if (await dav.get(href(name, appFolderMarker)) != null) return name;
    }
    if (folders.contains(appFolderName)) {
      final dav = davIn(appFolderName);
      final hadData =
          await dav.get(href(appFolderName, 'data/settings.json')) != null ||
          await dav.fileEtags(href(appFolderName, 'data/places/')) != null;
      if (hadData) {
        await _mark(dav, href(appFolderName, appFolderMarker));
        return appFolderName;
      }
    }
    for (var n = 1; n <= _maxNumber; n++) {
      final name = n == 1 ? appFolderName : '$appFolderName ($n)';
      if (taken.contains(name)) continue;
      final dav = davIn(name);
      // Made meanwhile, by the user perhaps: on to the next name.
      if (!await dav.makeFolder(href(name))) continue;
      await _mark(dav, href(name, appFolderMarker));
      return name;
    }
    // A server that refuses every folder.
    throw const DavException(SyncFailure.server, 'no free folder name');
  } finally {
    for (final dav in opened) {
      dav.close();
    }
    if (client == null) http.close(force: true);
  }
}

Future<void> _mark(DavClient dav, String href) async {
  try {
    await dav.put(href, _markerText, contentType: 'text/plain; charset=utf-8');
  } on PreconditionFailed {
    // Another device marked it meanwhile.
  }
}

/// The highest n of `Tasks (n)` tried.
const _maxNumber = 100;

/// 1 for `Tasks`, n for `Tasks (n)`; null for any other name.
int? _numberOf(String name) {
  if (name == appFolderName) return 1;
  final match = RegExp(
    '^${RegExp.escape(appFolderName)} \\(([0-9]{1,4})\\)\$',
  ).firstMatch(name);
  final n = match == null ? null : int.parse(match.group(1)!);
  return n != null && n >= 2 ? n : null;
}
