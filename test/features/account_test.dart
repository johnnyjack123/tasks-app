import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/settings/app_settings_store.dart';
import 'package:todo_app/features/shell/shell_page.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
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
}

final _account = NextcloudAccount(
  server: Uri.parse('https://cloud.example.com'),
  user: 'anna',
  password: 'app-password',
);

void main() {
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
    });

    test('signing out deletes it', () async {
      final controller = AccountController();
      await AppSettingsStore(db).bindAccount(controller, const _FakeCipher());
      controller.account = _account;
      controller.account = null;
      expect(await AppSettingsStore(db).load(), isEmpty);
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
    // The sidebar's search field is a text field too.
    Finder sheetFields() => find.descendant(
      of: find.byType(ShellPage).last,
      matching: find.byType(CupertinoTextField),
    );

    Future<AccountController> openSheet(
      WidgetTester tester,
      ConnectionResult result,
    ) async {
      await loadAppFonts();
      final controller = AccountController(check: (_) async => result);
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
      expect(controller.account, _account);
      expect(find.text('Anmeldung'), findsNothing);
      expect(find.text('anna auf cloud.example.com'), findsOneWidget);

      await tester.tap(find.text('anna auf cloud.example.com'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Abmelden'));
      await tester.tap(find.text('Abmelden'));
      await tester.pumpAndSettle();
      expect(controller.account, isNull);
      expect(find.text('Nicht verbunden'), findsOneWidget);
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
      await loadAppFonts();
      final controller = AccountController(
        account: _account,
        check: (_) async => ConnectionResult.connected,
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

    testWidgets('an http address is flagged as unencrypted', (tester) async {
      await openSheet(tester, ConnectionResult.connected);
      await tester.enterText(sheetFields().first, 'http://cloud.example.com');
      await tester.pump();
      expect(find.textContaining('unverschlüsselt'), findsOneWidget);
    });
  });
}
