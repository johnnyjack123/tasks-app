import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/sync/dav_client.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';

// Kept apart from widget tests: their binding answers every real HTTP
// request with 400.
void main() {
  test('an address in an answer no URL parser takes is left out, not a '
      'failed sync', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await utf8.decoder.bind(request).join();
      request.response
        ..statusCode = 207
        ..headers.contentType = ContentType('application', 'xml')
        ..write(
          '<?xml version="1.0"?><d:multistatus xmlns:d="DAV:">'
          '${_entry('http://[broken/cal/a.ics', '"1"')}'
          '${_entry('/cal/b.ics', '"2"')}'
          '</d:multistatus>',
        );
      await request.response.close();
    });
    final dav = DavClient(
      NextcloudAccount(
        server: Uri.parse('http://127.0.0.1:${server.port}'),
        user: 'anna',
        password: 'pw',
      ),
    );
    addTearDown(dav.close);

    expect(await dav.taskEtags('/cal/'), {'/cal/b.ics': '"2"'});
  });
}

String _entry(String href, String etag) =>
    '<d:response><d:href>$href</d:href><d:propstat><d:prop>'
    '<d:getetag>$etag</d:getetag></d:prop>'
    '<d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>';
