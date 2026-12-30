/// The CalDAV requests the sync needs (RFC 4791, RFC 4918), and nothing
/// more.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';

import '../tasks/domain/models.dart' show newUid;
import 'app_folder.dart';
import 'http_limits.dart';
import 'nextcloud_account.dart';

/// Why talking to the server failed.
enum SyncFailure {
  /// No connection; worth retrying later without telling anyone.
  offline,

  /// The server refused the credentials.
  unauthorized,

  /// The TLS certificate is not trusted.
  certificate,

  /// The server answered, but not as expected.
  server,
}

class DavException implements Exception {
  const DavException(this.failure, [this.detail]);

  final SyncFailure failure;
  final String? detail;

  @override
  String toString() =>
      'DavException(${failure.name}${detail == null ? '' : ', $detail'})';
}

/// HTTP 412: the server's version is not the one the request assumed.
/// The server will not delete a resource, however often asked: the
/// calendar is shared read-only (403), or takes no deletions (405). A
/// server failure to whoever does not tell it apart.
class DeleteRefused extends DavException {
  const DeleteRefused(String detail) : super(SyncFailure.server, detail);
}

class PreconditionFailed implements Exception {
  const PreconditionFailed();
}

/// A calendar collection that can hold tasks.
class RemoteCalendar {
  const RemoteCalendar({
    required this.href,
    required this.name,
    this.color,
    this.token,
    this.onlyTasks = false,
  });

  /// Whether the calendar says it holds tasks and nothing else. One that
  /// also takes events, or does not say, may hold appointments.
  final bool onlyTasks;

  /// Path on the server, ending in a slash.
  final String href;
  final String name;

  /// `#RRGGBB` or `#RRGGBBAA`, as Apple's calendar-color property has it.
  final String? color;

  /// Changes whenever anything in the collection changes (the sync-token,
  /// or the older getctag).
  final String? token;
}

/// A calendar resource as the server has it.
class RemoteResource {
  const RemoteResource({
    required this.href,
    required this.etag,
    required this.ics,
  });

  final String href;
  final String? etag;
  final String ics;
}

class DavResponse {
  const DavResponse(this.status, this.body, {this.etag, this.location});

  final int status;
  final String body;
  final String? etag;
  final String? location;

  bool get ok => status >= 200 && status < 300;
}

const _dav = 'DAV:';
const _caldav = 'urn:ietf:params:xml:ns:caldav';
const _calendarServer = 'http://calendarserver.org/ns/';
const _apple = 'http://apple.com/ns/ical/';
const _owncloud = 'http://owncloud.org/ns';

/// Redirects that keep the method; 303 would turn it into a GET.
const _redirects = {301, 302, 307, 308};

class DavClient {
  DavClient(
    this.account, {
    HttpClient? client,
    this.timeout = const Duration(seconds: 30),
  }) : _http = client ?? HttpClient(),
       _ownsClient = client == null {
    _http.connectionTimeout = timeout;
  }

  final NextcloudAccount account;
  final Duration timeout;
  final HttpClient _http;
  final bool _ownsClient;
  late final FileGuard _guard = FileGuard(account);

  late final String _authorization =
      'Basic ${base64.encode(utf8.encode('${account.user}:${account.password}'))}';

  void close() {
    if (_ownsClient) _http.close(force: true);
  }

  /// The server URL of [href], a path the server returned.
  Uri uriOf(String href) => account.server.resolve(href);

  /// The path of [href], so hrefs from different responses compare equal
  /// whether the server sent them as paths or as full URLs.
  String canonical(String href) => uriOf(href).path;

  /// Sends one request, following redirects within the same server.
  ///
  /// Throws [DavException] for network and certificate errors, 401, and
  /// server errors (5xx); every other status is the caller's to judge.
  Future<DavResponse> send(
    String method,
    Uri uri, {
    String? body,
    Map<String, String> headers = const {},
    String contentType = 'application/xml; charset=utf-8',
  }) async {
    try {
      for (var hop = 0; hop < 3; hop++) {
        // Each hop of a redirect, and where a MOVE puts the file.
        _guard.check(method, uri);
        if (headers['Destination'] case final destination?) {
          _guard.check(method, Uri.parse(destination));
        }
        final request = await _http.openUrl(method, uri).timeout(timeout);
        request
          ..followRedirects = false
          ..headers.set(HttpHeaders.authorizationHeader, _authorization);
        headers.forEach(request.headers.set);
        if (body != null) {
          request.headers.set(HttpHeaders.contentTypeHeader, contentType);
          request.add(utf8.encode(body));
        }
        final response = await request.close().timeout(timeout);
        final bytes = await readLimited(
          response,
          maxDavResponse,
        ).timeout(timeout);

        // HttpClientResponse.isRedirect only covers GET, HEAD and POST.
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (_redirects.contains(response.statusCode) && location != null) {
          final next = uri.resolve(location);
          if (!keepsCredentials(uri, next)) {
            throw DavException(SyncFailure.server, 'redirect to $next');
          }
          uri = next;
          continue;
        }
        if (response.statusCode == 401) {
          throw const DavException(SyncFailure.unauthorized);
        }
        if (response.statusCode >= 500) {
          throw DavException(
            SyncFailure.server,
            '$method $uri: HTTP ${response.statusCode}',
          );
        }
        return DavResponse(
          response.statusCode,
          utf8.decode(bytes, allowMalformed: true),
          etag: response.headers.value(HttpHeaders.etagHeader),
          location: location,
        );
      }
      throw DavException(SyncFailure.server, 'too many redirects at $uri');
    } on HandshakeException {
      throw const DavException(SyncFailure.certificate);
    } on SocketException catch (error) {
      throw DavException(SyncFailure.offline, error.message);
    } on TimeoutException {
      throw const DavException(SyncFailure.offline, 'timeout');
    } on TooLarge catch (error) {
      throw DavException(SyncFailure.server, '$method $uri: $error');
    } on HttpException catch (error) {
      throw DavException(SyncFailure.offline, error.message);
    }
  }

  /// Calendar homes found in this process, by server and user: finding
  /// one takes two requests, which every sync would repeat.
  static final _homes = <String, String>{};

  String get _homeKey => '${account.server}|${account.pathUser}';

  /// Where the account's calendars live (RFC 4791 §6.2.1), found through
  /// its principal (RFC 5397), or as found before ([forgetCalendarHome]).
  Future<String> calendarHome() async {
    if (_homes[_homeKey] case final home?) return home;
    final principal = await _hrefProperty(
      account.davRoot,
      'current-user-principal',
      _dav,
    );
    return _homes[_homeKey] = await _hrefProperty(
      uriOf(principal),
      'calendar-home-set',
      _caldav,
    );
  }

  /// Whether [calendarHome] answers from what it found before.
  bool get knowsCalendarHome => _homes.containsKey(_homeKey);

  /// Makes [calendarHome] ask the server again, as when the home it
  /// answered with did not answer.
  void forgetCalendarHome() => _homes.remove(_homeKey);

  /// The calendars in [home] that can hold tasks.
  Future<List<RemoteCalendar>> calendars(String home) async {
    final entries = await _multistatus(
      'PROPFIND',
      uriOf(home),
      depth: '1',
      body: _xml(
        '<d:propfind $_namespaces><d:prop>'
        '<d:resourcetype/><d:displayname/><d:sync-token/><cs:getctag/>'
        '<c:supported-calendar-component-set/><a:calendar-color/>'
        '</d:prop></d:propfind>',
      ),
    );
    final calendars = <RemoteCalendar>[];
    for (final entry in entries) {
      if (entry.href == canonical(home)) continue;
      final type = entry.props['{$_dav}resourcetype'];
      final isCalendar =
          type?.childElements.any(
            (e) => e.localName == 'calendar' && e.namespaceUri == _caldav,
          ) ??
          false;
      if (!isCalendar) continue;
      // Without the property a calendar takes every component type.
      final components =
          entry.props['{$_caldav}supported-calendar-component-set'];
      final kinds = {
        for (final e in components?.childElements ?? const <XmlElement>[])
          if (e.localName == 'comp') e.getAttribute('name')?.toUpperCase(),
      };
      final takesTasks = components == null || kinds.contains('VTODO');
      if (!takesTasks) continue;
      final name = entry.props['{$_dav}displayname']?.innerText.trim();
      final color = entry.props['{$_apple}calendar-color']?.innerText.trim();
      final token =
          entry.props['{$_dav}sync-token']?.innerText.trim() ??
          entry.props['{$_calendarServer}getctag']?.innerText.trim();
      calendars.add(
        RemoteCalendar(
          href: entry.href,
          name: name == null || name.isEmpty ? _lastSegment(entry.href) : name,
          color: color == null || color.isEmpty ? null : color,
          token: token == null || token.isEmpty ? null : token,
          onlyTasks: kinds.length == 1 && kinds.single == 'VTODO',
        ),
      );
    }
    return calendars;
  }

  /// The ETag of every task in [calendar], by href. Events are left out
  /// by the query, so a busy personal calendar costs nothing.
  Future<Map<String, String>> taskEtags(String calendar) async {
    final entries = await _multistatus(
      'REPORT',
      uriOf(calendar),
      depth: '1',
      body: _xml(
        '<c:calendar-query $_namespaces><d:prop><d:getetag/></d:prop>'
        '<c:filter><c:comp-filter name="VCALENDAR">'
        '<c:comp-filter name="VTODO"/></c:comp-filter></c:filter>'
        '</c:calendar-query>',
      ),
    );
    return {
      for (final entry in entries)
        if (entry.href != canonical(calendar) &&
            entry.props['{$_dav}getetag'] != null)
          entry.href: entry.props['{$_dav}getetag']!.innerText.trim(),
    };
  }

  /// Downloads [hrefs] from [calendar], in batches.
  Future<List<RemoteResource>> fetch(
    String calendar,
    List<String> hrefs,
  ) async {
    const batch = 100;
    final resources = <RemoteResource>[];
    for (var start = 0; start < hrefs.length; start += batch) {
      final part = hrefs.skip(start).take(batch);
      final entries = await _multistatus(
        'REPORT',
        uriOf(calendar),
        depth: '1',
        body: _xml(
          '<c:calendar-multiget $_namespaces><d:prop><d:getetag/>'
          '<c:calendar-data/></d:prop>'
          '${part.map((h) => '<d:href>${_escape(uriOf(h).path)}</d:href>').join()}'
          '</c:calendar-multiget>',
        ),
      );
      for (final entry in entries) {
        final data = entry.props['{$_caldav}calendar-data']?.innerText;
        if (data == null || data.isEmpty) continue;
        resources.add(
          RemoteResource(
            href: entry.href,
            etag: entry.props['{$_dav}getetag']?.innerText.trim(),
            ics: data,
          ),
        );
      }
    }
    return resources;
  }

  /// One resource, or null if it is gone.
  ///
  /// Asks for it uncompressed: its ETag goes back in `If-Match`, and a
  /// server that compresses on the way tags the compressed copy apart
  /// (Apache's mod_deflate appends "-gzip", nginx makes it weak), which
  /// then never matches, so nothing written over it would ever go up.
  Future<RemoteResource?> get(String href) async {
    final response = await send(
      'GET',
      uriOf(href),
      headers: const {HttpHeaders.acceptEncodingHeader: 'identity'},
    );
    if (response.status == 404 || response.status == 410) return null;
    _expectOk(response, 'GET $href');
    return RemoteResource(
      href: canonical(href),
      etag: response.etag,
      ics: response.body,
    );
  }

  /// Uploads [ics] to [href]: as a new resource without an [etag], else
  /// only if the server still has version [etag]; over whatever is there
  /// with [force].
  ///
  /// Returns the new ETag, which servers may leave out when they changed
  /// the data on the way in (RFC 4791 §5.3.4).
  Future<String?> put(
    String href,
    String ics, {
    String? etag,
    bool force = false,
    String contentType = 'text/calendar; charset=utf-8',
  }) async {
    final response = await send(
      'PUT',
      uriOf(href),
      body: ics,
      contentType: contentType,
      headers: force
          ? const {}
          : etag == null
          ? {'If-None-Match': '*'}
          : {'If-Match': etag},
    );
    if (response.status == 412) throw const PreconditionFailed();
    _expectOk(response, 'PUT $href');
    return response.etag;
  }

  /// Deletes [href], only if it still is version [etag] when one is given.
  /// A resource that is already gone counts as deleted.
  Future<void> delete(String href, {String? etag}) async {
    final response = await send(
      'DELETE',
      uriOf(href),
      headers: etag == null ? const {} : {'If-Match': etag},
    );
    if (response.status == 412) throw const PreconditionFailed();
    if (response.status == 404 || response.status == 410) return;
    if (response.status == 403 || response.status == 405) {
      throw DeleteRefused('DELETE $href: HTTP ${response.status}');
    }
    _expectOk(response, 'DELETE $href');
  }

  /// Renames [from] to [to] in one step (RFC 4918 §9.9), only if it still
  /// is version [etag] when one is given, and never over another resource.
  ///
  /// Throws [PreconditionFailed] when [from] changed or is gone, or [to] is
  /// taken.
  Future<void> move(String from, String to, {String? etag}) async {
    final response = await send(
      'MOVE',
      uriOf(from),
      headers: {
        'Destination': uriOf(to).toString(),
        'Overwrite': 'F',
        'If-Match': ?etag,
      },
    );
    if (const {404, 409, 412}.contains(response.status)) {
      throw const PreconditionFailed();
    }
    _expectOk(response, 'MOVE $from');
  }

  /// The ETags of the files directly in the folder [href], by name; null if
  /// the folder does not exist.
  Future<Map<String, String>?> fileEtags(String href) async {
    final response = await send(
      'PROPFIND',
      uriOf(href),
      body: _xml(
        '<d:propfind $_namespaces><d:prop><d:getetag/><d:resourcetype/>'
        '</d:prop></d:propfind>',
      ),
      headers: {'Depth': '1'},
    );
    if (response.status == 404) return null;
    final folder = canonical(href);
    final etags = <String, String>{};
    for (final entry in _entries(response, 'PROPFIND $href')) {
      final etag = entry.props['{$_dav}getetag']?.innerText.trim();
      final folderType = entry.props['{$_dav}resourcetype']?.getElement(
        'collection',
        namespaceUri: _dav,
      );
      if (etag == null || folderType != null) continue;
      if (_trimSlash(entry.href) == _trimSlash(folder)) continue;
      etags[_lastSegment(entry.href)] = etag;
    }
    return etags;
  }

  /// The names of what is directly in the folder [href], files and
  /// folders; null if it does not exist.
  ///
  /// [shared] are the folders among [folders] that another user shares
  /// with this one: Nextcloud names their owner (`oc:owner-id`), and marks
  /// them shared (`S` in `oc:permissions`).
  Future<({Set<String> folders, Set<String> files, Set<String> shared})?>
  folderContents(String href) async {
    final response = await send(
      'PROPFIND',
      uriOf(href),
      body: _xml(
        '<d:propfind $_namespaces xmlns:oc="$_owncloud"><d:prop>'
        '<d:resourcetype/><oc:owner-id/><oc:permissions/>'
        '</d:prop></d:propfind>',
      ),
      headers: {'Depth': '1'},
    );
    if (response.status == 404) return null;
    final folder = _trimSlash(canonical(href));
    final folders = <String>{};
    final files = <String>{};
    final shared = <String>{};
    for (final entry in _entries(response, 'PROPFIND $href')) {
      if (_trimSlash(entry.href) == folder) continue;
      final isFolder =
          entry.props['{$_dav}resourcetype']?.getElement(
            'collection',
            namespaceUri: _dav,
          ) !=
          null;
      final name = _lastSegment(entry.href);
      (isFolder ? folders : files).add(name);
      final owner = entry.props['{$_owncloud}owner-id']?.innerText.trim();
      final permissions = entry.props['{$_owncloud}permissions']?.innerText;
      // Ignoring case: an account saved before the app kept the server's
      // id ([NextcloudAccount.userId]) has the name as typed ("Anna" for
      // the id "anna"), and Nextcloud's ids are unique regardless of case.
      final someoneElse =
          owner != null &&
          owner.isNotEmpty &&
          owner.toLowerCase() != account.pathUser.toLowerCase();
      if (isFolder && (someoneElse || (permissions ?? '').contains('S'))) {
        shared.add(name);
      }
    }
    return (folders: folders, files: files, shared: shared);
  }

  /// Creates the folder [href]; one that exists counts as made. Returns
  /// false if there was something at [href] already.
  Future<bool> makeFolder(String href) async {
    final response = await send('MKCOL', uriOf(href));
    // 405: there is something at the path already.
    if (response.status == 405) return false;
    _expectOk(response, 'MKCOL $href');
    return true;
  }

  /// Creates a calendar for tasks in [home] and returns its href.
  Future<String> makeCalendar(
    String home, {
    required String name,
    String? color,
  }) async {
    final href = '${canonical(home)}${newUid()}/';
    final response = await send(
      'MKCALENDAR',
      uriOf(href),
      body: _xml(
        '<c:mkcalendar $_namespaces><d:set><d:prop>'
        '<d:displayname>${_escape(name)}</d:displayname>'
        '${color == null ? '' : '<a:calendar-color>${_escape(color)}</a:calendar-color>'}'
        '<c:supported-calendar-component-set><c:comp name="VTODO"/>'
        '</c:supported-calendar-component-set>'
        '</d:prop></d:set></c:mkcalendar>',
      ),
    );
    _expectOk(response, 'MKCALENDAR $href');
    return href;
  }

  Future<void> updateCalendar(
    String href, {
    required String name,
    String? color,
  }) async {
    final response = await send(
      'PROPPATCH',
      uriOf(href),
      body: _xml(
        '<d:propertyupdate $_namespaces><d:set><d:prop>'
        '<d:displayname>${_escape(name)}</d:displayname>'
        '${color == null ? '' : '<a:calendar-color>${_escape(color)}</a:calendar-color>'}'
        '</d:prop></d:set></d:propertyupdate>',
      ),
    );
    _expectOk(response, 'PROPPATCH $href');
  }

  Future<void> deleteCalendar(String href) => delete(href);

  /// Deletes the task list [calendar]: the calendar itself if it holds
  /// only tasks, else only the tasks in it. Nextcloud's "calendar with task
  /// list", Thunderbird's calendars and older default ones hold events as
  /// well, which deleting the calendar would take with it.
  Future<void> deleteTaskList(RemoteCalendar calendar) async {
    if (calendar.onlyTasks) return deleteCalendar(calendar.href);
    for (final href in (await taskEtags(calendar.href)).keys) {
      await delete(href);
    }
  }

  Future<String> _hrefProperty(Uri uri, String name, String namespace) async {
    final prefix = namespace == _dav ? 'd' : 'c';
    final entries = await _multistatus(
      'PROPFIND',
      uri,
      depth: '0',
      body: _xml(
        '<d:propfind $_namespaces><d:prop><$prefix:$name/></d:prop>'
        '</d:propfind>',
      ),
    );
    for (final entry in entries) {
      final href = entry.props['{$namespace}$name']
          ?.findElements('href', namespaceUri: _dav)
          .firstOrNull
          ?.innerText
          .trim();
      if (href != null && href.isNotEmpty) {
        try {
          return canonical(href);
        } on FormatException {
          throw DavException(SyncFailure.server, 'unreadable $name at $uri');
        }
      }
    }
    throw DavException(SyncFailure.server, 'no $name at $uri');
  }

  Future<List<_Entry>> _multistatus(
    String method,
    Uri uri, {
    required String depth,
    required String body,
  }) async {
    final response = await send(
      method,
      uri,
      body: body,
      headers: {'Depth': depth},
    );
    return _entries(response, '$method $uri');
  }

  /// The responses of a multistatus answer (RFC 4918 §13).
  List<_Entry> _entries(DavResponse response, String what) {
    if (response.status != 207) {
      throw DavException(SyncFailure.server, '$what: HTTP ${response.status}');
    }
    final XmlDocument document;
    try {
      document = XmlDocument.parse(response.body);
    } on XmlException catch (error) {
      throw DavException(SyncFailure.server, '$what: ${error.message}');
    }
    final entries = <_Entry>[];
    for (final element in document.findAllElements(
      'response',
      namespaceUri: _dav,
    )) {
      final href = element
          .getElement('href', namespaceUri: _dav)
          ?.innerText
          .trim();
      if (href == null || href.isEmpty) continue;
      final props = <String, XmlElement>{};
      for (final propstat in element.findElements(
        'propstat',
        namespaceUri: _dav,
      )) {
        final status = _statusOf(
          propstat.getElement('status', namespaceUri: _dav)?.innerText,
        );
        if (status == null || status < 200 || status >= 300) continue;
        for (final prop in propstat.findElements('prop', namespaceUri: _dav)) {
          for (final value in prop.childElements) {
            props['{${value.namespaceUri}}${value.localName}'] = value;
          }
        }
      }
      try {
        entries.add(_Entry(canonical(href), props));
      } on FormatException {
        // An address no URL parser takes (a broken host in a full URL,
        // say): nothing the app could ask for, so as if not listed.
        continue;
      }
    }
    return entries;
  }

  void _expectOk(DavResponse response, String what) {
    if (!response.ok) {
      throw DavException(SyncFailure.server, '$what: HTTP ${response.status}');
    }
  }
}

class _Entry {
  const _Entry(this.href, this.props);

  final String href;

  /// Properties the server returned with a 2xx status, keyed `{ns}name`.
  final Map<String, XmlElement> props;
}

const _namespaces =
    'xmlns:d="DAV:" xmlns:c="$_caldav" xmlns:cs="$_calendarServer" '
    'xmlns:a="$_apple"';

String _xml(String body) => '<?xml version="1.0" encoding="utf-8"?>$body';

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// `HTTP/1.1 200 OK` → 200.
int? _statusOf(String? line) {
  if (line == null) return null;
  final match = RegExp(r'\s(\d{3})\b').firstMatch(line);
  return match == null ? null : int.parse(match.group(1)!);
}

String _trimSlash(String path) =>
    path.endsWith('/') ? path.substring(0, path.length - 1) : path;

String _lastSegment(String href) {
  try {
    final segments = Uri.parse(href).pathSegments.where((s) => s.isNotEmpty);
    // Decoded already: decoding again threw on a `%` in a name ("100%
    // Rabatt.pdf" in the user's files stopped every sync) and misread
    // `a%2541` as `aA`.
    return segments.isEmpty ? href : segments.last;
  } on FormatException {
    // An escape that is not UTF-8: the raw name, which matches nothing the
    // app makes.
    final raw = href.split('/').where((s) => s.isNotEmpty);
    return raw.isEmpty ? href : raw.last;
  }
}
