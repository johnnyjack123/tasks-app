import 'dart:convert';
import 'dart:io';

import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:xml/xml.dart';

/// A calendar on the [FakeCalDav] server.
class FakeCalendar {
  FakeCalendar(
    this.name, {
    this.color,
    this.components = const {'VEVENT', 'VTODO'},
  });

  String name;
  String? color;
  final Set<String> components;

  /// Resources by href: iCalendar text and ETag.
  final resources = <String, ({String ics, String etag})>{};
  int version = 1;
}

/// An in-process CalDAV server that answers like Nextcloud (sabre/dav)
/// for the requests the sync makes.
///
/// Only for tests without `testWidgets`, whose binding replaces every
/// HttpClient with one that answers 400.
class FakeCalDav {
  FakeCalDav._(this._server);

  static const user = 'anna';
  static const password = 'secret';
  static const _root = '/remote.php/dav/';
  static const _principal = '/remote.php/dav/principals/users/anna/';
  static const home = '/remote.php/dav/calendars/anna/';

  static Future<FakeCalDav> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final fake = FakeCalDav._(server);
    server.listen(fake._handle);
    return fake;
  }

  final HttpServer _server;

  /// Calendars by href.
  final calendars = <String, FakeCalendar>{};

  /// `METHOD path` of every request, for checking what the sync sent.
  final requests = <String>[];

  /// Runs before each request is answered, with `METHOD path`: for what
  /// the user does while a sync is on its way.
  void Function(String request)? beforeAnswer;

  /// Answer the next PUT with 412, as if another client saved first.
  int conflictsBeforePut = 0;

  /// Answer the next DELETEs of tasks with 500, as a server in trouble.
  int failingDeletes = 0;

  /// Store the next PUTs of tasks, but drop the connection instead of
  /// answering, as a line lost on the way back.
  int unansweredPuts = 0;

  /// Answer DELETEs of tasks in these calendars with 403, as a calendar
  /// shared read-only.
  final refusingDeletes = <String>{};

  /// Hrefs a calendar-multiget leaves out of its answer, as some servers
  /// do now and then.
  final leftOutOfMultiget = <String>{};

  /// Compresses what a GET asks to have compressed, tagging it apart as
  /// Apache's mod_deflate does ("-gzip"), as in front of many Nextclouds.
  /// Its ETag never matches an `If-Match`, as on such a server.
  bool compressesLikeApache = true;

  /// Writes [bytes] as the answer to a GET with [etag].
  void _answerGet(HttpRequest request, List<int> bytes, String? etag) {
    // Closed by _handle once answered.
    // ignore: close_sinks
    final response = request.response;
    final gzipped =
        compressesLikeApache &&
        (request.headers.value(HttpHeaders.acceptEncodingHeader) ?? '')
            .contains('gzip');
    if (etag != null) {
      response.headers.set(
        HttpHeaders.etagHeader,
        gzipped ? '${etag.substring(0, etag.length - 1)}-gzip"' : etag,
      );
    }
    if (gzipped) {
      response.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
      response.add(gzip.encode(bytes));
    } else {
      response.add(bytes);
    }
  }

  var _etags = 0;

  /// The account, with its app folder `Tasks` set up already.
  NextcloudAccount get account => NextcloudAccount(
    server: Uri.parse('http://127.0.0.1:${_server.port}'),
    user: user,
    password: password,
    folder: 'Tasks',
  );

  Future<void> close() => _server.close(force: true);

  String addCalendar(
    String slug,
    String name, {
    String? color,
    Set<String> components = const {'VEVENT', 'VTODO'},
  }) {
    final href = '$home$slug/';
    calendars[href] = FakeCalendar(name, color: color, components: components);
    return href;
  }

  /// Saves [ics] as another client would; returns the resource href.
  String putResource(String calendarHref, String name, String ics) {
    final href = '$calendarHref$name';
    final calendar = calendars[calendarHref]!;
    calendar.resources[href] = (ics: ics, etag: _nextEtag());
    calendar.version++;
    return href;
  }

  void deleteResource(String href) {
    final calendar = calendars[_collectionOf(href)]!;
    calendar.resources.remove(href);
    calendar.version++;
  }

  /// Every task resource's text, by href.
  Map<String, String> get allResources => {
    for (final calendar in calendars.values)
      for (final MapEntry(:key, :value) in calendar.resources.entries)
        key: value.ics,
  };

  String _nextEtag() => '"${++_etags}"';

  /// The user's files (WebDAV), where attachments are uploaded.
  static const filesHome = '/remote.php/dav/files/anna/';

  /// Files by path below [filesHome]; folders end in `/`.
  final files = <String, List<int>>{};

  /// The ETag of each file in [files].
  final fileEtags = <String, String>{};

  /// Folders in [files] another user shares with this one, by owner.
  final sharedFolders = <String, String>{};

  /// The user's own id in `oc:owner-id`. Nextcloud writes it as the account
  /// was made, which may differ in case from the name signed in with.
  String ownerId = user;

  /// Saves a file as another device would; returns its ETag.
  String putFile(String path, String text) {
    files[path] = utf8.encode(text);
    return fileEtags[path] = _nextEtag();
  }

  /// The text of the file at [path], or null.
  String? fileText(String path) {
    final bytes = files[path];
    return bytes == null ? null : utf8.decode(bytes);
  }

  void _file(HttpRequest request, String path, List<int> bytes) {
    // Closed by _handle once answered.
    // ignore: close_sinks
    final response = request.response;
    final relative = path.substring(filesHome.length);
    String parentOf(String p) {
      final trimmed = p.endsWith('/') ? p.substring(0, p.length - 1) : p;
      final slash = trimmed.lastIndexOf('/');
      return slash < 0 ? '' : trimmed.substring(0, slash + 1);
    }

    bool exists(String folder) => folder.isEmpty || files.containsKey(folder);
    final ifMatch = request.headers.value('If-Match');
    switch (request.method) {
      case 'MKCOL':
        final folder = relative.endsWith('/') ? relative : '$relative/';
        // sabre/dav: 405 if it exists, 409 if the parent is missing.
        response.statusCode = files.containsKey(folder)
            ? 405
            : !exists(parentOf(folder))
            ? 409
            : 201;
        if (response.statusCode == 201) files[folder] = const [];
      case 'PUT':
        if (!exists(parentOf(relative))) {
          response.statusCode = 409;
        } else if ((request.headers.value('If-None-Match') == '*' &&
                files.containsKey(relative)) ||
            (ifMatch != null && fileEtags[relative] != ifMatch)) {
          response.statusCode = 412;
        } else {
          response.statusCode = files.containsKey(relative) ? 204 : 201;
          files[relative] = bytes;
          response.headers.set(
            HttpHeaders.etagHeader,
            fileEtags[relative] = _nextEtag(),
          );
        }
      case 'GET':
        final file = files[relative];
        if (file == null) {
          response.statusCode = 404;
        } else {
          _answerGet(request, file, fileEtags[relative]);
        }
      case 'DELETE':
        if (ifMatch != null &&
            files.containsKey(relative) &&
            fileEtags[relative] != ifMatch) {
          response.statusCode = 412;
        } else {
          fileEtags.remove(relative);
          response.statusCode = files.remove(relative) == null ? 404 : 204;
        }
      case 'MOVE':
        final destination = _decoded(
          Uri.parse(request.headers.value('Destination')!).path,
        ).substring(filesHome.length);
        if (!files.containsKey(relative)) {
          response.statusCode = 404;
        } else if ((ifMatch != null && fileEtags[relative] != ifMatch) ||
            (request.headers.value('Overwrite') == 'F' &&
                files.containsKey(destination))) {
          response.statusCode = 412;
        } else {
          files[destination] = files.remove(relative)!;
          fileEtags[destination] = fileEtags.remove(relative)!;
          response.statusCode = 201;
        }
      case 'PROPFIND':
        final folder = relative.isEmpty || relative.endsWith('/')
            ? relative
            : '$relative/';
        if (!exists(folder)) {
          response.statusCode = 404;
          break;
        }
        String href(String p) => Uri(path: '$filesHome$p').toString();
        response
          ..statusCode = 207
          ..write(
            _multistatus([
              _entry(
                href(folder),
                '<d:resourcetype><d:collection/></d:resourcetype>',
              ),
              for (final p in files.keys)
                if (p != folder &&
                    p.startsWith(folder) &&
                    !p.substring(folder.length, p.length - 1).contains('/'))
                  _entry(
                    href(p),
                    p.endsWith('/')
                        ? '<d:resourcetype><d:collection/></d:resourcetype>'
                              '<oc:owner-id>${sharedFolders[p] ?? ownerId}'
                              '</oc:owner-id><oc:permissions>'
                              '${sharedFolders.containsKey(p) ? 'SRGDNVCK' : 'RGDNVCK'}'
                              '</oc:permissions>'
                        : '<d:resourcetype/><d:getetag>'
                              '${_escape(fileEtags[p] ?? '"$p"')}</d:getetag>',
                  ),
            ]),
          );
      default:
        response.statusCode = 405;
    }
  }

  String _collectionOf(String href) =>
      href.substring(0, href.lastIndexOf('/', href.length - 2) + 1);

  Future<void> _handle(HttpRequest request) async {
    final bytes = await request.fold<List<int>>([], (all, chunk) {
      return all..addAll(chunk);
    });
    final body = utf8.decode(bytes, allowMalformed: true);
    final path = _decoded(request.uri.path);
    requests.add('${request.method} $path');
    beforeAnswer?.call('${request.method} $path');
    final response = request.response;
    final expected = 'Basic ${base64.encode(utf8.encode('$user:$password'))}';
    if (request.headers.value(HttpHeaders.authorizationHeader) != expected) {
      response.statusCode = 401;
      await response.close();
      return;
    }
    if (path.startsWith(filesHome)) {
      _file(request, path, bytes);
      await response.close();
      return;
    }

    switch (request.method) {
      case 'PROPFIND':
        await _propfind(request, path);
      case 'REPORT':
        await _report(request, path, body);
      case 'GET':
        final resource = calendars[_collectionOf(path)]?.resources[path];
        if (resource == null) {
          response.statusCode = 404;
        } else {
          _answerGet(request, utf8.encode(resource.ics), resource.etag);
        }
      case 'PUT':
        _put(request, path, body);
        if (unansweredPuts > 0 && response.statusCode < 300) {
          unansweredPuts--;
          (await response.detachSocket(writeHeaders: false)).destroy();
          return;
        }
      case 'DELETE':
        _delete(request, path);
      case 'MKCALENDAR':
        final props = XmlDocument.parse(body);
        calendars[path] = FakeCalendar(
          props
              .findAllElements('displayname', namespaceUri: 'DAV:')
              .first
              .innerText,
          color: props
              .findAllElements(
                'calendar-color',
                namespaceUri: 'http://apple.com/ns/ical/',
              )
              .firstOrNull
              ?.innerText,
          components: {'VTODO'},
        );
        response.statusCode = 201;
      case 'PROPPATCH':
        final props = XmlDocument.parse(body);
        final calendar = calendars[path]!;
        calendar.name = props
            .findAllElements('displayname', namespaceUri: 'DAV:')
            .first
            .innerText;
        calendar.color = props
            .findAllElements(
              'calendar-color',
              namespaceUri: 'http://apple.com/ns/ical/',
            )
            .firstOrNull
            ?.innerText;
        calendar.version++;
        response.statusCode = 207;
        response.write(
          _multistatus(['<d:response><d:href>$path</d:href></d:response>']),
        );
      default:
        response.statusCode = 405;
    }
    await response.close();
  }

  Future<void> _propfind(HttpRequest request, String path) async {
    // Closed by _handle once answered.
    // ignore: close_sinks
    final response = request.response;
    response.statusCode = 207;
    if (path == _root) {
      response.write(
        _multistatus([
          _entry(
            path,
            '<d:current-user-principal><d:href>$_principal</d:href>'
            '</d:current-user-principal>',
          ),
        ]),
      );
    } else if (path == _principal) {
      response.write(
        _multistatus([
          _entry(
            path,
            '<c:calendar-home-set><d:href>$home</d:href>'
            '</c:calendar-home-set>',
          ),
        ]),
      );
    } else if (path == home) {
      response.write(
        _multistatus([
          _entry(home, '<d:resourcetype><d:collection/></d:resourcetype>'),
          // Not a calendar: must be skipped.
          _entry(
            '${home}inbox/',
            '<d:resourcetype><d:collection/><c:schedule-inbox/></d:resourcetype>',
          ),
          for (final MapEntry(key: href, value: calendar) in calendars.entries)
            _entry(
              href,
              '<d:resourcetype><d:collection/><c:calendar/></d:resourcetype>'
              '<d:displayname>${_escape(calendar.name)}</d:displayname>'
              '<d:sync-token>http://sabre.io/ns/sync/${calendar.version}</d:sync-token>'
              '<c:supported-calendar-component-set>'
              '${calendar.components.map((c) => '<c:comp name="$c"/>').join()}'
              '</c:supported-calendar-component-set>'
              '${calendar.color == null ? '' : '<a:calendar-color>${calendar.color}</a:calendar-color>'}',
            ),
        ]),
      );
    } else {
      response.statusCode = 404;
    }
  }

  Future<void> _report(HttpRequest request, String path, String body) async {
    // Closed by _handle once answered.
    // ignore: close_sinks
    final response = request.response;
    final calendar = calendars[path];
    if (calendar == null) {
      response.statusCode = 404;
      return;
    }
    response.statusCode = 207;
    if (body.contains('calendar-query')) {
      response.write(
        _multistatus([
          for (final MapEntry(key: href, value: resource)
              in calendar.resources.entries)
            if (resource.ics.contains('BEGIN:VTODO'))
              _entry(href, '<d:getetag>${_escape(resource.etag)}</d:getetag>'),
        ]),
      );
      return;
    }
    final hrefs = XmlDocument.parse(body)
        .findAllElements('href', namespaceUri: 'DAV:')
        .map((e) => _decoded(e.innerText));
    response.write(
      _multistatus([
        for (final href in hrefs)
          if (leftOutOfMultiget.contains(href))
            ''
          else if (calendar.resources[href] case final resource?)
            _entry(
              href,
              '<d:getetag>${_escape(resource.etag)}</d:getetag>'
              '<c:calendar-data>${_escape(resource.ics)}</c:calendar-data>',
            )
          else
            '<d:response><d:href>$href</d:href>'
                '<d:status>HTTP/1.1 404 Not Found</d:status></d:response>',
      ]),
    );
  }

  void _put(HttpRequest request, String path, String body) {
    // Closed by _handle once answered.
    // ignore: close_sinks
    final response = request.response;
    final calendar = calendars[_collectionOf(path)];
    if (calendar == null) {
      response.statusCode = 409;
      return;
    }
    final existing = calendar.resources[path];
    final ifMatch = request.headers.value('If-Match');
    final ifNoneMatch = request.headers.value('If-None-Match');
    if (conflictsBeforePut > 0) {
      conflictsBeforePut--;
      response.statusCode = 412;
      return;
    }
    if ((ifMatch != null && existing?.etag != ifMatch) ||
        (ifNoneMatch == '*' && existing != null)) {
      response.statusCode = 412;
      return;
    }
    final etag = _nextEtag();
    calendar.resources[path] = (ics: body, etag: etag);
    calendar.version++;
    response
      ..statusCode = existing == null ? 201 : 204
      ..headers.set(HttpHeaders.etagHeader, etag);
  }

  void _delete(HttpRequest request, String path) {
    // Closed by _handle once answered.
    // ignore: close_sinks
    final response = request.response;
    if (calendars.remove(path) != null) {
      response.statusCode = 204;
      return;
    }
    if (failingDeletes > 0) {
      failingDeletes--;
      response.statusCode = 500;
      return;
    }
    if (refusingDeletes.contains(_collectionOf(path))) {
      response.statusCode = 403;
      return;
    }
    final calendar = calendars[_collectionOf(path)];
    final existing = calendar?.resources[path];
    if (existing == null) {
      response.statusCode = 404;
      return;
    }
    final ifMatch = request.headers.value('If-Match');
    if (ifMatch != null && ifMatch != existing.etag) {
      response.statusCode = 412;
      return;
    }
    calendar!.resources.remove(path);
    calendar.version++;
    response.statusCode = 204;
  }

  String _entry(String href, String props) =>
      '<d:response><d:href>$href</d:href><d:propstat><d:prop>$props</d:prop>'
      '<d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>';

  String _multistatus(List<String> responses) =>
      '<?xml version="1.0"?><d:multistatus xmlns:d="DAV:" '
      'xmlns:c="urn:ietf:params:xml:ns:caldav" '
      'xmlns:a="http://apple.com/ns/ical/" xmlns:oc="http://owncloud.org/ns">'
      '${responses.join()}</d:multistatus>';

  String _escape(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}

/// [path] decoded as a server reads it; escapes that are no UTF-8 (%FF)
/// stay as they are, part of the name.
String _decoded(String path) {
  try {
    return Uri.decodeFull(path);
  } on FormatException {
    return path;
  }
}
