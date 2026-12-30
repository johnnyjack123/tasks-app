import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:xml/xml.dart';

import '../sync/app_folder.dart';
import '../sync/dav_client.dart';
import '../sync/http_limits.dart';
import '../sync/nextcloud_account.dart';

/// Files in the user's Nextcloud, through its WebDAV endpoint
/// (`/remote.php/dav/files/<user>/`), only in the app's folder
/// ([NextcloudAccount.folder]): every request passes [FileGuard].
///
/// Unlike [DavClient], which exchanges small XML and iCalendar texts,
/// this streams file contents to and from disk.
class NextcloudFiles {
  NextcloudFiles(
    this.account, {
    HttpClient? client,
    this.timeout = const Duration(seconds: 30),
  }) : _http = client ?? HttpClient(),
       _ownsClient = client == null {
    _http.connectionTimeout = timeout;
  }

  final NextcloudAccount account;
  late final FileGuard _guard = FileGuard(account);

  /// For connecting and for each chunk; a large file may take longer in all.
  final Duration timeout;
  final HttpClient _http;
  final bool _ownsClient;

  late final String _authorization =
      'Basic ${base64.encode(utf8.encode('${account.user}:${account.password}'))}';

  void close() {
    if (_ownsClient) _http.close(force: true);
  }

  /// The WebDAV URL of [path], a path in the user's files such as
  /// `Tasks/abc/report.pdf`.
  Uri urlOf(String path) => nextcloudFileUrl(account, path);

  /// Whether [url] is a file in the app's folder, the only ones fetched
  /// with the account's credentials.
  bool owns(Uri url) {
    final root = account.filesRoot;
    return url.scheme == root.scheme &&
        url.port == root.port &&
        // With the slash, so another user whose name starts alike is not.
        url.path.startsWith('${root.path}/') &&
        _guard.allows('GET', url) &&
        url.pathSegments.where((s) => s.isNotEmpty).length >
            root.pathSegments.length + 1;
  }

  /// Uploads the [length] bytes [open] streams to [path], creating
  /// missing folders; returns its URL. [open] gives a new stream for each
  /// attempt.
  ///
  /// An existing file at [path] is kept: the upload goes to a free name
  /// next to it ("report (2).pdf").
  Future<Uri> upload(
    Stream<List<int>> Function() open,
    int length,
    String path,
  ) async {
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    await _ensureFolders(segments.sublist(0, segments.length - 1));
    final folder = segments.sublist(0, segments.length - 1).join('/');
    final name = segments.last;
    for (var attempt = 1; attempt < 100; attempt++) {
      final candidate = '$folder/${_numbered(name, attempt)}';
      final url = urlOf(candidate);
      final status = await _request(
        'PUT',
        url,
        headers: {
          // Fails with 412 instead of overwriting another file.
          'If-None-Match': '*',
          HttpHeaders.contentTypeHeader: 'application/octet-stream',
          HttpHeaders.contentLengthHeader: '$length',
        },
        body: open(),
      );
      if (status == 412) continue;
      _check('PUT', url, status, const {200, 201, 204});
      return url;
    }
    throw DavException(SyncFailure.server, 'no free name for $path');
  }

  /// Downloads [url], handing its body to [save], which writes it on this
  /// device; throws DavException unless it all came.
  ///
  /// Stops beyond [maxDownload], or the [size] the task names if that is
  /// more: a server that sends without end must not fill the device. The
  /// size named is no tighter limit, since the file may have been edited
  /// in Nextcloud since.
  Future<void> download(
    Uri url,
    Future<void> Function(Stream<List<int>> body) save, {
    int? size,
  }) async {
    final status = await _request(
      'GET',
      url,
      save: save,
      limit: max(size ?? 0, maxDownload),
    );
    _check('GET', url, status, const {200});
  }

  /// Deletes the file or folder [url]; Nextcloud keeps it in its trash
  /// for a while. One that is gone already counts as deleted.
  Future<void> delete(Uri url) async {
    final status = await _request('DELETE', url);
    _check('DELETE', url, status, const {200, 204, 404});
  }

  /// Whether the folder [url] holds nothing, no file and no folder; false
  /// if it is gone.
  Future<bool> isEmptyFolder(Uri url) async {
    final body = <int>[];
    // No body: all properties (RFC 4918 §9.1); only the entries count.
    final status = await _request(
      'PROPFIND',
      url,
      headers: const {'Depth': '1'},
      into: body,
    );
    if (status == 404) return false;
    _check('PROPFIND', url, status, const {207});
    final XmlDocument document;
    try {
      document = XmlDocument.parse(utf8.decode(body, allowMalformed: true));
    } on XmlException catch (error) {
      throw DavException(SyncFailure.server, 'PROPFIND $url: ${error.message}');
    }
    String folderOf(String path) =>
        Uri.decodeFull(path.endsWith('/') ? path : '$path/');
    final self = folderOf(url.path);
    // The folder answers for itself and for each thing in it.
    return document.findAllElements('response', namespaceUri: 'DAV:').every((
      entry,
    ) {
      final href = entry.getElement('href', namespaceUri: 'DAV:');
      return href == null ||
          folderOf(Uri.parse(href.innerText.trim()).path) == self;
    });
  }

  Future<void> _ensureFolders(List<String> segments) async {
    for (var i = 1; i <= segments.length; i++) {
      final url = urlOf(segments.sublist(0, i).join('/'));
      final status = await _request('MKCOL', url);
      // 405: exists already.
      _check('MKCOL', url, status, const {201, 405});
    }
  }

  /// Sends [body], giving up once [timeout] passes without the connection
  /// taking any more of it: a server that stops reading would otherwise
  /// hold the sync for as long as the system keeps the connection open.
  ///
  /// The stream's own timeout would not do: it stops counting while the
  /// stream is paused, which is just what a full connection does to it.
  Future<void> _send(HttpClientRequest request, Stream<List<int>> body) async {
    final stalled = Completer<void>();
    Timer? watch;
    void rearm() {
      watch?.cancel();
      watch = Timer(timeout, () {
        if (stalled.isCompleted) return;
        stalled.completeError(TimeoutException('upload stalled', timeout));
      });
    }

    rearm();
    try {
      await Future.any([
        request.addStream(
          body.map((chunk) {
            rearm();
            return chunk;
          }),
        ),
        stalled.future,
      ]);
    } on TimeoutException {
      request.abort();
      rethrow;
    } finally {
      watch?.cancel();
    }
  }

  Future<int> _request(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    Stream<List<int>>? body,
    Future<void> Function(Stream<List<int>> body)? save,
    List<int>? into,
    int limit = maxDavResponse,
  }) async {
    _guard.check(method, url);
    try {
      final request = await _http.openUrl(method, url).timeout(timeout);
      request
        ..followRedirects = false
        ..headers.set(HttpHeaders.authorizationHeader, _authorization);
      headers.forEach(request.headers.set);
      if (body != null) await _send(request, body);
      final response = await request.close().timeout(timeout);
      if (save != null && response.statusCode == 200) {
        await save(limited(response, limit).timeout(timeout));
      } else if (into != null) {
        into.addAll(await readLimited(response, limit).timeout(timeout));
      } else {
        await response.drain<void>().timeout(timeout);
      }
      if (response.statusCode == 401) {
        throw const DavException(SyncFailure.unauthorized);
      }
      return response.statusCode;
    } on HandshakeException {
      throw const DavException(SyncFailure.certificate);
    } on SocketException catch (error) {
      throw DavException(SyncFailure.offline, error.message);
    } on TimeoutException {
      throw const DavException(SyncFailure.offline, 'timeout');
    } on TooLarge catch (error) {
      throw DavException(SyncFailure.server, '$method $url: $error');
    } on HttpException catch (error) {
      throw DavException(SyncFailure.offline, error.message);
    }
  }

  void _check(String method, Uri url, int status, Set<int> expected) {
    if (expected.contains(status)) return;
    // 507: the user's quota is full.
    throw DavException(SyncFailure.server, '$method $url: HTTP $status');
  }
}

/// The WebDAV URL of [path] in [account]'s files, such as
/// `Tasks/abc/report.pdf`.
Uri nextcloudFileUrl(NextcloudAccount account, String path) {
  final root = account.filesRoot;
  return root.replace(
    pathSegments: [
      ...root.pathSegments,
      ...path.split('/').where((s) => s.isNotEmpty),
    ],
  );
}

/// "report.pdf" as the [n]th candidate: report.pdf, report (2).pdf, …
String _numbered(String name, int n) {
  if (n == 1) return name;
  final dot = name.lastIndexOf('.');
  return dot <= 0
      ? '$name ($n)'
      : '${name.substring(0, dot)} ($n)${name.substring(dot)}';
}

/// Creates the folder [path] in [account]'s files, and each one above it
/// that is missing.
Future<void> makeNextcloudFolders(
  DavClient dav,
  NextcloudAccount account,
  String path,
) async {
  final root = nextcloudFileUrl(account, '').path;
  var href = root.endsWith('/') ? root : '$root/';
  for (final segment in path.split('/').where((s) => s.isNotEmpty)) {
    href = '$href${Uri.encodeComponent(segment)}/';
    await dav.makeFolder(href);
  }
}
