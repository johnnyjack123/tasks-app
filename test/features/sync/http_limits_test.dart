import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/sync/http_limits.dart';

// Kept apart from widget tests: their binding answers every real HTTP
// request with 400.
void main() {
  group('redirects that keep the credentials', () {
    bool keeps(String from, String to) =>
        keepsCredentials(Uri.parse(from), Uri.parse(to));

    test('stay on the same host and port', () {
      expect(keeps('https://cloud.example/a', 'https://cloud.example/b'), true);
      expect(
        keeps('https://cloud.example/a', 'https://CLOUD.example:443/b'),
        true,
      );
      expect(keeps('https://cloud.example/', 'https://other.example/'), false);
      expect(
        keeps('https://cloud.example/', 'https://cloud.example:8443/'),
        false,
      );
      expect(
        keeps('http://cloud.example:8080/', 'http://cloud.example:9090/'),
        false,
      );
    });

    test('may go from http to https on the default ports only', () {
      expect(keeps('http://cloud.example/', 'https://cloud.example/'), true);
      expect(
        keeps('http://cloud.example:8080/', 'https://cloud.example/'),
        false,
      );
      expect(keeps('https://cloud.example/', 'http://cloud.example/'), false);
    });
  });

  test('a download may hold the size its task names, within bounds', () {
    expect(downloadLimit(null), maxDownload);
    expect(downloadLimit(5), maxDownload);
    expect(downloadLimit(3 * maxDownload), 3 * maxDownload);
    expect(downloadLimit(1 << 50), maxNamedDownload);
  });

  group('reading an answer', () {
    late HttpServer server;
    late HttpClient client;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      client = HttpClient();
      server.listen((request) async {
        final response = request.response;
        final size = int.parse(request.uri.queryParameters['size']!);
        if (request.uri.path == '/declared') {
          response.contentLength = size;
        }
        // Without a length the answer is chunked, so only its bytes tell.
        response.add(List.filled(size, 65));
        await response.close();
      });
    });

    tearDown(() async {
      client.close(force: true);
      await server.close(force: true);
    });

    Future<HttpClientResponse> get(String path, int size) async {
      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.port}$path?size=$size'),
      );
      return request.close();
    }

    test('up to the limit gives every byte', () async {
      expect(
        await readLimited(await get('/chunked', 1000), 1000),
        hasLength(1000),
      );
      final chunks = await limited(await get('/chunked', 1000), 1000).toList();
      expect(chunks.expand((c) => c), hasLength(1000));
    });

    test(
      'beyond the limit stops, whether the length was declared or not',
      () async {
        await expectLater(
          readLimited(await get('/declared', 5000), 1000),
          throwsA(isA<TooLarge>()),
        );
        await expectLater(
          readLimited(await get('/chunked', 5000), 1000),
          throwsA(isA<TooLarge>()),
        );
        await expectLater(
          limited(await get('/chunked', 5000), 1000).drain<void>(),
          throwsA(isA<TooLarge>()),
        );
      },
    );
  });
}
