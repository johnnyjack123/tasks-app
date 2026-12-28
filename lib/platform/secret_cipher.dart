import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

import 'secret_service_cipher.dart';

/// Encrypts small secrets, such as the account password, so that only the
/// current user on this device can read them back. The sealed text can then
/// sit in an ordinary file or database.
abstract interface class SecretCipher {
  /// Base64 text that only [open] on this device and user account can read.
  Future<String> seal(String secret);

  /// Null when [sealed] cannot be read here, e.g. in a database copied from
  /// another user account or machine.
  Future<String?> open(String sealed);

  /// Deletes what [sealed] keeps outside its text, once nothing refers to
  /// it any more; nothing where the sealed text holds it all.
  Future<void> forget(String sealed);

  /// The cipher of this platform; null where none is implemented yet.
  static SecretCipher? forPlatform() => switch (Platform.operatingSystem) {
    'windows' => const DpapiCipher(),
    'android' => const AndroidKeystoreCipher(),
    'linux' => const SecretServiceCipher(),
    _ => null,
  };
}

/// An AES key in the Android Keystore, which never leaves the device's
/// secure hardware where it has some; the Kotlin side is `SecretBox.kt`.
class AndroidKeystoreCipher implements SecretCipher {
  const AndroidKeystoreCipher();

  static const _channel = MethodChannel('todo_app/secrets');

  @override
  Future<String> seal(String secret) async =>
      (await _channel.invokeMethod<String>('seal', secret))!;

  @override
  Future<String?> open(String sealed) async {
    try {
      return await _channel.invokeMethod<String>('open', sealed);
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> forget(String sealed) async {}
}

/// Windows' data protection API (DPAPI), bound to the Windows user account;
/// the same protection the Windows credential manager uses.
class DpapiCipher implements SecretCipher {
  const DpapiCipher();

  @override
  Future<String> seal(String secret) async {
    final sealed = _transform(utf8.encode(secret), protect: true);
    if (sealed == null) {
      throw StateError('CryptProtectData failed: ${_getLastError()}');
    }
    return base64.encode(sealed);
  }

  @override
  Future<String?> open(String sealed) async {
    final Uint8List bytes;
    try {
      bytes = base64.decode(sealed);
    } on FormatException {
      return null;
    }
    final plain = _transform(bytes, protect: false);
    return plain == null ? null : utf8.decode(plain, allowMalformed: true);
  }

  @override
  Future<void> forget(String sealed) async {}

  static Uint8List? _transform(List<int> input, {required bool protect}) {
    final data = calloc<_DataBlob>();
    final result = calloc<_DataBlob>();
    final buffer = calloc<Uint8>(input.isEmpty ? 1 : input.length);
    try {
      buffer.asTypedList(input.length).setAll(0, input);
      data.ref
        ..cbData = input.length
        ..pbData = buffer;
      final ok = protect
          ? _cryptProtectData(
              data,
              nullptr,
              nullptr,
              nullptr,
              nullptr,
              _uiForbidden,
              result,
            )
          : _cryptUnprotectData(
              data,
              nullptr,
              nullptr,
              nullptr,
              nullptr,
              _uiForbidden,
              result,
            );
      if (ok == 0) return null;
      final output = Uint8List.fromList(
        result.ref.pbData.asTypedList(result.ref.cbData),
      );
      _localFree(result.ref.pbData.cast());
      return output;
    } finally {
      // The plain text should not linger in freed memory.
      buffer.asTypedList(input.length).fillRange(0, input.length, 0);
      calloc
        ..free(buffer)
        ..free(data)
        ..free(result);
    }
  }
}

/// Never show a prompt; the app has no window to show it over at times.
const int _uiForbidden = 0x1;

final class _DataBlob extends Struct {
  @Uint32()
  external int cbData;
  external Pointer<Uint8> pbData;
}

final _crypt32 = DynamicLibrary.open('crypt32.dll');
final _kernel32 = DynamicLibrary.open('kernel32.dll');

typedef _CryptNative =
    Int32 Function(
      Pointer<_DataBlob>,
      Pointer<Void>,
      Pointer<_DataBlob>,
      Pointer<Void>,
      Pointer<Void>,
      Uint32,
      Pointer<_DataBlob>,
    );
typedef _CryptDart =
    int Function(
      Pointer<_DataBlob>,
      Pointer<Void>,
      Pointer<_DataBlob>,
      Pointer<Void>,
      Pointer<Void>,
      int,
      Pointer<_DataBlob>,
    );

final _cryptProtectData = _crypt32.lookupFunction<_CryptNative, _CryptDart>(
  'CryptProtectData',
);
final _cryptUnprotectData = _crypt32.lookupFunction<_CryptNative, _CryptDart>(
  'CryptUnprotectData',
);
final _localFree = _kernel32
    .lookupFunction<
      Pointer<Void> Function(Pointer<Void>),
      Pointer<Void> Function(Pointer<Void>)
    >('LocalFree');
final _getLastError = _kernel32
    .lookupFunction<Uint32 Function(), int Function()>('GetLastError');
