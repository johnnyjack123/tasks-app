import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/settings/app_settings_store.dart';
import 'package:todo_app/features/shell/shell_page.dart';
import 'package:todo_app/features/sync/app_folder.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:todo_app/features/sync/nextcloud_login.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/platform/secret_cipher.dart';

import '../helpers/test_app.dart';

/// Reversible and recognisable, so tests can see what was stored.
class _FakeCipher implements SecretCipher {
  const _FakeCipher();

  @override
  Future<String> seal(String secret) async =>
      'sealed:${base64.encode(utf8.encode(secret))}';

  @override
  Future<String?> open(String sealed) async => sealed.startsWith('sealed:')
      ? utf8.decode(base64.decode(sealed.substring(7)))
      : null;

  @override
  Future<void> forget(String sealed) async {}
}

/// Seals into numbered items, like the Linux keyring, and notes which it
/// was told to forget.
class _KeyringCipher implements SecretCipher {
  final items = <String, String>{};
  var _next = 0;

  @override
  Future<String> seal(String secret) async {
    final id = 'item${_next++}';
    items[id] = secret;
    return id;
  }

  @override
  Future<String?> open(String sealed) async => items[sealed];

  @override
  Future<void> forget(String sealed) async => items.remove(sealed);
}

/// A sign-in the test finishes.
class _FakeLogin extends NextcloudLogin {
  _FakeLogin(Uri server) : super(server: server, openBrowser: (_) async {});

  final result = Completer<NextcloudAccount>();
  bool cancelled = false;

  @override
  Future<NextcloudAccount> signIn() => result.future;

  @override
  void cancel() {
    if (result.isCompleted) return;
    cancelled = true;
    result.completeError(const LoginException(LoginFailure.cancelled));
  }
}

final _account = NextcloudAccount(
  server: Uri.parse('https://cloud.example.com'),
  user: 'anna',
  password: 'app-password',
);

void main() {
  setUpAll(loadAppFonts);

  group('stored account', () {
    late TaskDatabase db;

    setUp(() => db = TaskDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('survives a restart, the password sealed', () async {
      const cipher = _FakeCipher();
      final first = AccountController();
      await AppSettingsStore(db).bindAccount(first, cipher);
      first.account = _account;
      // Sealing is asynchronous (a platform call on Android).
      await pumpEventQueue();
      final stored = await AppSettingsStore(db).load();
      expect(stored.values, isNot(contains('app-password')));
      expect(stored['account.password'], startsWith('sealed:'));

      final second = AccountController();
      await AppSettingsStore(db).bindAccount(second, cipher);
      expect(second.account, _account);

      final signedIn = NextcloudAccount(
        server: _account.server,
        user: 'anna@example.com',
        password: 'made-for-the-app',
        userId: 'anna',
        fromBrowser: true,
        folder: 'Tasks (2)',
      );
      second.account = signedIn;
      await pumpEventQueue();
      final third = AccountController();
      await AppSettingsStore(db).bindAccount(third, cipher);
      expect(third.account, signedIn);
    });

    test('signing out deletes it', () async {
      final controller = AccountController();
      await AppSettingsStore(db).bindAccount(controller, const _FakeCipher());
      controller.account = _account;
      controller.account = null;
      expect(await AppSettingsStore(db).load(), isEmpty);
    });

    test('a replaced password leaves the keyring once the settings name '
        'the new one, and signing out takes the last', () async {
      final cipher = _KeyringCipher();
      final controller = AccountController();
      await AppSettingsStore(db).bindAccount(controller, cipher);
      controller.account = _account;
      await pumpEventQueue();
      expect(cipher.items, {'item0': 'app-password'});

      controller.account = NextcloudAccount(
        server: _account.server,
        user: _account.user,
        password: 'new-password',
      );
      await pumpEventQueue();
      expect(cipher.items, {'item1': 'new-password'});
      expect((await AppSettingsStore(db).load())['account.password'], 'item1');

      // After a restart too.
      final again = AccountController();
      await AppSettingsStore(db).bindAccount(again, cipher);
      again.account = null;
      await pumpEventQueue();
      expect(cipher.items, isEmpty);
    });

    test('a password that does not open here is left empty', () async {
      final account = await accountFromSettings({
        'account.server': 'https://cloud.example.com',
        'account.user': 'anna',
        'account.password': 'from another machine',
      }, const _FakeCipher());
      expect(account?.user, 'anna');
      expect(account?.password, isEmpty);
    });
  });

  group('account page', () {
    late List<NextcloudAccount> checked;
    late List<String> revoked;
    late _FakeLogin login;
    setUp(() {
      checked = [];
      revoked = [];
    });

    // The sidebar's search field is a text field too.
    Finder sheetFields() => find.descendant(
      of: find.byType(ShellPage).last,
      matching: find.byType(CupertinoTextField),
    );

    Future<AccountController> openSheet(
      WidgetTester tester,
      ConnectionResult result,
    ) async {
      final controller = AccountController(
        check: (account) async {
          checked.add(account);
          return (
            result: result,
            userId: result == ConnectionResult.connected ? 'anna' : null,
          );
        },
        login: (server) => login = _FakeLogin(server),
        revoke: (account) async => revoked.add(account.password),
      );
      await pumpTestApp(tester, accountController: controller);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mit Nextcloud verbinden'));
      await tester.pumpAndSettle();
      expect(find.text('Anmeldung'), findsOneWidget);
      return controller;
    }

    Future<void> fillIn(WidgetTester tester) async {
      final fields = sheetFields();
      await tester.enterText(fields.at(0), 'cloud.example.com');
      await tester.enterText(fields.at(1), 'anna');
      await tester.enterText(fields.at(2), 'app-password');
      await tester.tap(find.text('Verbinden'));
      await tester.pumpAndSettle();
    }

    testWidgets('a working account is saved and shown in the settings', (
      tester,
    ) async {
      final controller = await openSheet(tester, ConnectionResult.connected);
      await fillIn(tester);

      // Back on the settings page, which shows the account.
      expect(controller.account, _account.withUserId('anna'));
      expect(find.text('Anmeldung'), findsNothing);
      expect(find.text('anna auf cloud.example.com'), findsOneWidget);

      await tester.tap(find.text('anna auf cloud.example.com'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Abmelden'));
      await tester.tap(find.text('Abmelden'));
      await tester.pumpAndSettle();
      expect(controller.account, isNull);
      expect(find.text('Nicht verbunden'), findsOneWidget);
      // Typed in, so it may be in use elsewhere.
      expect(revoked, isEmpty);
    });

    Future<void> signInWithBrowser(WidgetTester tester) async {
      await tester.enterText(sheetFields().first, 'cloud.example.com');
      await tester.tap(find.text('Im Browser anmelden'));
      await tester.pumpAndSettle();
      expect(login.server, Uri.parse('https://cloud.example.com'));
      expect(find.textContaining('Zugriff erlauben …'), findsOneWidget);
    }

    final granted = NextcloudAccount(
      server: Uri.parse('https://cloud.internal'),
      user: 'anna',
      password: 'made-for-the-app',
      fromBrowser: true,
    );

    testWidgets('signing in in the browser saves the account it grants', (
      tester,
    ) async {
      final controller = await openSheet(tester, ConnectionResult.connected);
      await signInWithBrowser(tester);
      login.result.complete(granted);
      await tester.pumpAndSettle();

      expect(controller.account, granted.withUserId('anna'));
      expect(find.text('anna auf cloud.internal'), findsOneWidget);
      expect(revoked, isEmpty);
    });

    testWidgets('a granted account that is not reachable is tried at the '
        'address typed in, then offered to be saved', (tester) async {
      final controller = await openSheet(tester, ConnectionResult.unreachable);
      await signInWithBrowser(tester);
      login.result.complete(granted);
      await tester.pumpAndSettle();
      expect(
        [for (final a in checked) a.server.host],
        ['cloud.internal', 'cloud.example.com'],
      );
      expect(controller.account, isNull);

      await tester.tap(find.text('Trotzdem speichern'));
      await tester.pumpAndSettle();
      expect(controller.account?.server.host, 'cloud.example.com');
      expect(controller.account?.password, 'made-for-the-app');
      expect(revoked, isEmpty);
    });

    testWidgets('a granted account that is not kept is withdrawn', (
      tester,
    ) async {
      await openSheet(tester, ConnectionResult.notNextcloud);
      await signInWithBrowser(tester);
      login.result.complete(granted);
      await tester.pumpAndSettle();
      expect(
        find.text('Unter dieser Adresse antwortet keine Nextcloud.'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(revoked, ['made-for-the-app']);
    });

    testWidgets('waiting for the browser can be cancelled', (tester) async {
      final controller = await openSheet(tester, ConnectionResult.connected);
      await signInWithBrowser(tester);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(login.cancelled, isTrue);
      // Back at the form, the address still in place.
      final address = tester.widget<CupertinoTextField>(sheetFields().first);
      expect(address.controller?.text, 'cloud.example.com');
      expect(controller.account, isNull);
    });

    testWidgets('a failed sign-in says why', (tester) async {
      await openSheet(tester, ConnectionResult.connected);
      await tester.tap(find.text('Im Browser anmelden'));
      await tester.pumpAndSettle();
      expect(
        find.text('Gib die Adresse deiner Nextcloud ein.'),
        findsOneWidget,
      );

      await signInWithBrowser(tester);
      login.result.completeError(const LoginException(LoginFailure.timedOut));
      await tester.pumpAndSettle();
      expect(
        find.text('Die Anmeldung im Browser wurde nicht abgeschlossen.'),
        findsOneWidget,
      );
    });

    testWidgets('wrong credentials are not saved', (tester) async {
      final controller = await openSheet(tester, ConnectionResult.unauthorized);
      await fillIn(tester);

      expect(controller.account, isNull);
      expect(
        find.text('Benutzername oder App-Passwort stimmt nicht.'),
        findsOneWidget,
      );
      expect(find.text('Trotzdem speichern'), findsNothing);
    });

    testWidgets('an unreachable server can be saved anyway', (tester) async {
      final controller = await openSheet(tester, ConnectionResult.unreachable);
      await fillIn(tester);
      expect(controller.account, isNull);

      await tester.tap(find.text('Trotzdem speichern'));
      await tester.pumpAndSettle();
      expect(controller.account, _account);
    });

    testWidgets('editing keeps the stored password when left empty', (
      tester,
    ) async {
      final controller = AccountController(
        account: _account,
        check: (_) async => (result: ConnectionResult.connected, userId: null),
      );
      await pumpTestApp(tester, accountController: controller);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.tap(find.text('anna auf cloud.example.com'));
      await tester.pumpAndSettle();

      expect(find.text('Gespeichert'), findsOneWidget);
      await tester.enterText(sheetFields().at(1), 'bert');
      await tester.tap(find.text('Verbinden'));
      await tester.pumpAndSettle();
      expect(controller.account?.user, 'bert');
      expect(controller.account?.password, 'app-password');
    });

    testWidgets('the stored password never goes to another server', (
      tester,
    ) async {
      final asked = <NextcloudAccount>[];
      final controller = AccountController(
        account: _account,
        check: (account) async {
          asked.add(account);
          return (result: ConnectionResult.connected, userId: null);
        },
      );
      await pumpTestApp(tester, accountController: controller);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.tap(find.text('anna auf cloud.example.com'));
      await tester.pumpAndSettle();

      // A typo in the address.
      await tester.enterText(sheetFields().at(0), 'cloud.exmaple.com');
      await tester.pumpAndSettle();
      expect(find.text('Gespeichert'), findsNothing);
      await tester.tap(find.text('Verbinden'));
      await tester.pumpAndSettle();
      expect(asked, isEmpty);
      expect(controller.account, _account);
    });

    testWidgets('the page says whether the app folder is set up', (
      tester,
    ) async {
      final controller = AccountController(account: _account);
      await pumpTestApp(tester, accountController: controller);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.tap(find.text('anna auf cloud.example.com'));
      await tester.pumpAndSettle();

      expect(find.text('Ordner der App in Nextcloud'), findsOneWidget);
      expect(find.text('Noch nicht eingerichtet'), findsOneWidget);
      expect(find.textContaining('Der nächste Sync richtet ihn ein'), findsOne);

      // A sync while the page is open.
      controller.folderProblem = AppFolderProblem.failed;
      await tester.pump();
      expect(find.text('Noch nicht eingerichtet'), findsNothing);
      expect(find.text('Konnte nicht eingerichtet werden'), findsOneWidget);
      expect(find.textContaining('bei jedem Sync erneut'), findsOneWidget);

      controller.account = _account.withFolder('Tasks');
      await tester.pump();
      expect(find.text('Konnte nicht eingerichtet werden'), findsNothing);
      expect(find.text('Tasks'), findsOneWidget);
      expect(find.textContaining('im Ordner „Tasks“'), findsOneWidget);

      controller
        ..account = _account
        ..folderProblem = AppFolderProblem.noFiles;
      await tester.pump();
      expect(find.text('Keine Dateien in diesem Konto'), findsOneWidget);
      expect(find.textContaining('App „Dateien“ aus'), findsOneWidget);
    });

    testWidgets('an http address is flagged as unencrypted', (tester) async {
      await openSheet(tester, ConnectionResult.connected);
      await tester.enterText(sheetFields().first, 'http://cloud.example.com');
      await tester.pump();
      expect(find.textContaining('unverschlüsselt'), findsOneWidget);
    });
  });
}
