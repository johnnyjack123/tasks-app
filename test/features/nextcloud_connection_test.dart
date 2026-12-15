import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/attachments/nextcloud_files.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';

// Kept apart from widget tests: their binding answers every real HTTP
// request with 400.
void main() {
  group('server address', () {
    String? parse(String input) => parseServerAddress(input)?.toString();

    test('gets https when none is typed', () {
      expect(parse('cloud.example.com'), 'https://cloud.example.com');
      expect(parse('  cloud.example.com/  '), 'https://cloud.example.com');
    });

    test('keeps an installation in a folder, without pages inside it', () {
      expect(
        parse('https://example.com/nextcloud/index.php/apps/files/?dir=/'),
        'https://example.com/nextcloud',
      );
      expect(
        parse('http://192.168.1.5:8080/remote.php/dav'),
        'http://192.168.1.5:8080',
      );
    });

    test('rejects what is no web address', () {
      expect(parse(''), isNull);
      expect(parse('ftp://example.com'), isNull);
      expect(parse('https://'), isNull);
    });

    test('the DAV root is below the base address', () {
      final account = NextcloudAccount(
        server: parseServerAddress('example.com/nextcloud')!,
        user: 'u',
        password: 'p',
      );
      expect(
        account.davRoot.toString(),
        'https://example.com/nextcloud/remote.php/dav/',
      );
      expect(account.toString(), isNot(contains('p)')));
    });
  });

  group('connection check', () {
    late HttpServer server;
    late List<HttpRequest> requests;

    setUp(() async {
      requests = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        requests.add(request);
        await request.drain<void>();
        final response = request.response;
        final auth = request.headers.value(HttpHeaders.authorizationHeader);
        final valid =
            auth == 'Basic ${base64.encode(utf8.encode('anna:right'))}';
        if (request.uri.path == '/moved/remote.php/dav/') {
          response
            ..statusCode = HttpStatus.movedPermanently
            ..headers.set(HttpHeaders.locationHeader, '/remote.php/dav/');
        } else if (request.uri.path != '/remote.php/dav/') {
          response.statusCode = HttpStatus.notFound;
        } else if (!valid) {
          response.statusCode = HttpStatus.unauthorized;
        } else {
          response
            ..statusCode = 207
            ..write(
              '<d:multistatus xmlns:d="DAV:"><d:response>'
              '<d:href>/remote.php/dav/</d:href><d:propstat><d:prop>'
              '<d:current-user-principal><d:href>'
              '/remote.php/dav/principals/users/anna%20b/'
              '</d:href></d:current-user-principal></d:prop>'
              '<d:status>HTTP/1.1 200 OK</d:status></d:propstat>'
              '</d:response></d:multistatus>',
            );
        }
        await response.close();
      });
    });

    tearDown(() => server.close(force: true));

    NextcloudAccount account(String password, {String path = ''}) =>
        NextcloudAccount(
          server: Uri.parse('http://127.0.0.1:${server.port}$path'),
          user: 'anna',
          password: password,
        );

    test('working credentials connect', () async {
      expect(
        (await checkConnection(account('right'))).result,
        ConnectionResult.connected,
      );
      final request = requests.single;
      expect(request.method, 'PROPFIND');
      expect(request.headers.value('Depth'), '0');
    });

    test(
      "the user's id comes from the server, not from the sign-in name",
      () async {
        final connection = await checkConnection(account('right'));
        expect(connection.userId, 'anna b');
        final files = NextcloudFiles(
          account('right').withUserId(connection.userId),
        );
        expect(
          files.urlOf('Tasks/a.txt').path,
          '/remote.php/dav/files/anna%20b/Tasks/a.txt',
        );
      },
    );

    test('a wrong password is told apart from a wrong address', () async {
      expect(
        (await checkConnection(account('wrong'))).result,
        ConnectionResult.unauthorized,
      );
      expect(
        (await checkConnection(account('right', path: '/elsewhere'))).result,
        ConnectionResult.notNextcloud,
      );
    });

    test('a redirect on the same server is followed', () async {
      expect(
        (await checkConnection(account('right', path: '/moved'))).result,
        ConnectionResult.connected,
      );
    });

    test('a server that is not there is unreachable', () async {
      final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = closed.port;
      await closed.close();
      final result = await checkConnection(
        NextcloudAccount(
          server: Uri.parse('http://127.0.0.1:$port'),
          user: 'anna',
          password: 'right',
        ),
        timeout: const Duration(seconds: 2),
      );
      expect(result.result, ConnectionResult.unreachable);
    });
  });
}
