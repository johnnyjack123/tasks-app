import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:todo_app/features/sync/nextcloud_login.dart';

/// The part of a Nextcloud that signs apps in.
class _FakeNextcloud {
  _FakeNextcloud._(this._server);

  static Future<_FakeNextcloud> start() async {
    final fake = _FakeNextcloud._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    fake._server.listen((request) async {
      try {
        await fake._answer(request);
      } on IOException {
        // Cancelling cuts the request off, at times half-way through.
      }
    });
    return fake;
  }

  final HttpServer _server;
  final requests = <(String path, String body)>[];
  final userAgents = <String?>{};

  /// How often the app asks in vain before access is granted.
  int pending = 2;

  /// Statuses the first polls get instead of the 404 of a pending sign-in.
  final hiccups = <int>[];
  String? login;
  String? named;

  Uri get address => Uri.parse('http://127.0.0.1:${_server.port}/cloud');
  Future<void> stop() => _server.close(force: true);

  Future<void> _answer(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    requests.add((request.uri.path, body));
    userAgents.add(request.headers.value(HttpHeaders.userAgentHeader));
    final response = request.response;
    switch (request.uri.path) {
      case '/cloud/index.php/login/v2':
        response.write(
          jsonEncode({
            'poll': {'token': 'a+b/c', 'endpoint': '$address/login/v2/poll'},
            'login': login ?? '$address/login/v2/flow/xyz',
          }),
        );
      case '/cloud/login/v2/poll' when hiccups.isNotEmpty:
        response.statusCode = hiccups.removeAt(0);
      case '/cloud/login/v2/poll' when pending-- > 0:
        response.statusCode = HttpStatus.notFound;
      case '/cloud/login/v2/poll':
        response.write(
          jsonEncode({
            'server': named ?? '$address',
            'loginName': 'anna@example.com',
            'appPassword': 'made-for-the-app',
          }),
        );
      case '/moved/index.php/login/v2':
        response
          ..statusCode = HttpStatus.movedPermanently
          ..headers.set(
            HttpHeaders.locationHeader,
            '/cloud/index.php/login/v2',
          );
      default:
        response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  }
}

void main() {
  late _FakeNextcloud cloud;
  late List<Uri> opened;

  setUp(() async {
    cloud = await _FakeNextcloud.start();
    opened = [];
  });
  tearDown(() => cloud.stop());

  NextcloudLogin login({
    Uri? server,
    Future<void> Function(Uri url)? openBrowser,
    Duration validity = const Duration(seconds: 20),
  }) => NextcloudLogin(
    server: server ?? cloud.address,
    openBrowser: openBrowser ?? (url) async => opened.add(url),
    pollInterval: const Duration(milliseconds: 5),
    validity: validity,
  );

  Matcher fails(LoginFailure failure) => throwsA(
    isA<LoginException>().having((e) => e.failure, 'failure', failure),
  );

  test('opens the browser and waits until access is granted', () async {
    cloud.hiccups.addAll([503, 429]);
    final account = await login().signIn();

    expect(opened, [Uri.parse('${cloud.address}/login/v2/flow/xyz')]);
    expect(account.server, cloud.address);
    expect(account.user, 'anna@example.com');
    expect(account.password, 'made-for-the-app');
    expect(account.fromBrowser, isTrue);
    // Two hiccups, two 404s, then the grant; the token survives encoding.
    final polls = cloud.requests.where((r) => r.$1.endsWith('/poll'));
    expect(polls, hasLength(5));
    expect(Uri.splitQueryString(polls.last.$2), {'token': 'a+b/c'});
    expect(cloud.userAgents.single, startsWith('Tasks ('));
  });

  test('a moved server is followed', () async {
    final moved = cloud.address.replace(path: '/moved');
    expect((await login(server: moved).signIn()).server, cloud.address);
  });

  test('cancelling stops asking', () async {
    cloud.pending = 1 << 30;
    final signIn = login();
    final done = expectLater(signIn.signIn(), fails(LoginFailure.cancelled));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    signIn.cancel();
    await done;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final asked = cloud.requests.length;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(cloud.requests, hasLength(asked));
  });

  test('gives up once the token has run out', () async {
    cloud.pending = 1 << 30;
    await expectLater(
      login(validity: const Duration(milliseconds: 60)).signIn(),
      fails(LoginFailure.timedOut),
    );
  });

  test('says what is wrong with the address or the browser', () async {
    await expectLater(
      login(server: cloud.address.replace(path: '/elsewhere')).signIn(),
      fails(LoginFailure.notNextcloud),
    );
    await expectLater(
      login(
        openBrowser: (_) => throw const ProcessException('xdg-open', []),
      ).signIn(),
      fails(LoginFailure.noBrowser),
    );
    final address = cloud.address;
    await cloud.stop();
    await expectLater(
      login(server: address).signIn(),
      fails(LoginFailure.unreachable),
    );
  });

  test('never opens anything but a web page', () async {
    for (final page in ['file:///C:/Windows/notepad.exe', 'calc:', '']) {
      cloud.login = page;
      await expectLater(login().signIn(), fails(LoginFailure.notNextcloud));
    }
    expect(opened, isEmpty);
  });

  test('a server name that is no address leaves the one typed in', () async {
    cloud.named = 'localhost';
    expect((await login().signIn()).server, cloud.address);
  });

  group('the account that came from the browser', () {
    final account = NextcloudAccount(
      server: Uri.parse('https://cloud.example.com'),
      user: 'anna@example.com',
      password: 'made-for-the-app',
      fromBrowser: true,
    );

    test('has its password withdrawn once signed out or replaced', () {
      final revoked = <NextcloudAccount>[];
      final controller = AccountController(
        account: account,
        revoke: (account) async => revoked.add(account),
      );
      // Found out later; the password is the same.
      controller.account = account.withUserId('anna');
      expect(revoked, isEmpty);
      controller.account = null;
      expect(revoked.single.password, 'made-for-the-app');
    });

    test('a password typed in stays, others may use it', () {
      final revoked = <NextcloudAccount>[];
      AccountController(
        account: NextcloudAccount(
          server: account.server,
          user: 'anna',
          password: 'typed',
        ),
        revoke: (account) async => revoked.add(account),
      ).account = null;
      expect(revoked, isEmpty);
    });

    test('withdrawing asks the server as Nextcloud wants it', () async {
      final asked = Completer<HttpRequest>();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        asked.complete(request);
        await request.response.close();
      });
      await revokeAppPassword(
        NextcloudAccount(
          server: Uri.parse('http://127.0.0.1:${server.port}/cloud'),
          user: 'anna',
          password: 'p',
        ),
      );
      final request = await asked.future;
      expect(request.method, 'DELETE');
      expect(request.uri.path, '/cloud/ocs/v2.php/core/apppassword');
      expect(request.headers.value('OCS-APIRequest'), 'true');
    });
  });
}
