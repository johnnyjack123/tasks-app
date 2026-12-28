@TestOn('linux')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/platform/secret_service_cipher.dart';

/// Needs a running Secret Service, which test machines rarely have: CI
/// starts gnome-keyring for it (.github/workflows/desktop.yml).
final _skip = Platform.environment['TASKS_KEYRING_TEST'] == '1'
    ? false
    : 'set TASKS_KEYRING_TEST=1 with an unlocked keyring';

void main() {
  const cipher = SecretServiceCipher();

  test('keeps the secret in the keyring, not in the sealed text', () async {
    final sealed = await cipher.seal('pässwort ✓');

    expect(sealed, isNot(contains('pässwort')));
    expect(await cipher.open(sealed), 'pässwort ✓');
  }, skip: _skip);

  test('a new secret keeps the earlier one until that is forgotten', () async {
    final first = await cipher.seal('one');
    final second = await cipher.seal('two');
    expect(await cipher.open(first), 'one');

    await cipher.forget(first);
    expect(await cipher.open(first), isNull);
    expect(await cipher.open(second), 'two');
    await cipher.forget(second);
    expect(await cipher.open(second), isNull);
  }, skip: _skip);

  test('text sealed elsewhere opens to null', () async {
    // DPAPI output from a Windows database, and an item this keyring lacks.
    expect(await cipher.open('AQAAANCMnd8BFdERjHoAwE'), isNull);
    expect(await cipher.open('secret-service:0123456789abcdef'), isNull);
  }, skip: _skip);
}
