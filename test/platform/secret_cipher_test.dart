import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/platform/secret_cipher.dart';

void main() {
  const cipher = DpapiCipher();

  test(
    'a sealed secret opens again, and is not readable as it is',
    () async {
      const secret = 'Ab3x-Q9zT-pL4m-Wn7c-Ys2d';
      final sealed = await cipher.seal(secret);
      expect(sealed, isNot(contains(secret)));
      expect(await cipher.open(sealed), secret);
      // Sealing twice gives different text: DPAPI salts every call.
      expect(await cipher.seal(secret), isNot(sealed));
    },
    skip: !Platform.isWindows,
  );

  test('text that was not sealed here does not open', () async {
    expect(await cipher.open('bm90IHNlYWxlZA=='), isNull);
    expect(await cipher.open('not base64 at all!'), isNull);
  }, skip: !Platform.isWindows);

  test('Windows and Android have a cipher so far', () {
    expect(
      SecretCipher.forPlatform() != null,
      Platform.isWindows || Platform.isAndroid,
    );
  });
}
