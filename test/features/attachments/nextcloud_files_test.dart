// Talks to local sockets over real HTTP, so no testWidgets in this file:
// its binding answers every HttpClient request with 400.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/attachments/nextcloud_files.dart';
import 'package:todo_app/features/sync/dav_client.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';

void main() {
  test(
    'an upload the server stops reading gives up instead of hanging',
    () async {
      // Makes folders, but reads nothing of a file sent to it: an
      // unread body leaves the connection full.
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final held = <HttpRequest>[];
      server.listen((request) {
        if (request.method == 'PUT') {
          held.add(request);
          return;
        }
        request.response.statusCode = 405;
        unawaited(request.response.close());
      });
      addTearDown(() => server.close(force: true));
      final files = NextcloudFiles(
        NextcloudAccount(
          server: Uri.parse('http://127.0.0.1:${server.port}'),
          user: 'anna',
          password: 'x',
          folder: 'Tasks',
        ),
        timeout: const Duration(seconds: 1),
      );
      addTearDown(files.close);

      // Far more than the system buffers between the two ends.
      const chunks = 2048;
      final chunk = Uint8List(64 * 1024);
      Stream<List<int>> open() async* {
        for (var i = 0; i < chunks; i++) {
          yield chunk;
        }
      }

      await expectLater(
        files.upload(open, chunks * chunk.length, 'Tasks/file.bin'),
        throwsA(
          isA<DavException>().having(
            (e) => e.failure,
            'failure',
            SyncFailure.offline,
          ),
        ),
      );
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
