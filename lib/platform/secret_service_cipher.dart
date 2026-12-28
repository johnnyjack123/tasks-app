import 'dart:ffi';
import 'dart:isolate';
import 'dart:math';

import 'package:ffi/ffi.dart';

import 'secret_cipher.dart';

/// The desktop's keyring on Linux (GNOME Keyring, KWallet), through
/// libsecret and the freedesktop Secret Service: the secret itself lives
/// there, encrypted with the login password, and the sealed text only names
/// its item.
///
/// Calls run on a helper isolate because a locked keyring answers only once
/// the user has typed the password into its prompt.
class SecretServiceCipher implements SecretCipher {
  const SecretServiceCipher();

  static const _prefix = 'secret-service:';

  @override
  Future<String> seal(String secret) {
    final id = _randomId();
    return Isolate.run(() {
      final error = _LibSecret.open().store(id, secret);
      if (error != null) throw StateError('Secret Service: $error');
      return '$_prefix$id';
    });
  }

  @override
  Future<String?> open(String sealed) async {
    if (!sealed.startsWith(_prefix)) return null;
    final id = sealed.substring(_prefix.length);
    return Isolate.run(() {
      try {
        return _LibSecret.open().lookup(id);
      } on ArgumentError {
        // libsecret is missing, so no keyring holds the secret here.
        return null;
      }
    });
  }

  @override
  Future<void> forget(String sealed) async {
    if (!sealed.startsWith(_prefix)) return;
    final id = sealed.substring(_prefix.length);
    await Isolate.run(() {
      try {
        _LibSecret.open().clear(id);
      } on ArgumentError {
        // No libsecret, no item to delete.
      }
    });
  }

  static String _randomId() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }
}

typedef _ClearNative =
    Int32 Function(
      Pointer<Void> schema,
      Pointer<Void> cancellable,
      Pointer<Pointer<_GError>> error,
      VarArgs<(Pointer<Utf8>, Pointer<Utf8>, Pointer<Void>)>,
    );
typedef _Clear =
    int Function(
      Pointer<Void> schema,
      Pointer<Void> cancellable,
      Pointer<Pointer<_GError>> error,
      Pointer<Utf8> key,
      Pointer<Utf8> value,
      Pointer<Void> end,
    );
typedef _StoreNative =
    Int32 Function(
      Pointer<Void> schema,
      Pointer<Utf8> collection,
      Pointer<Utf8> label,
      Pointer<Utf8> password,
      Pointer<Void> cancellable,
      Pointer<Pointer<_GError>> error,
      VarArgs<(Pointer<Utf8>, Pointer<Utf8>, Pointer<Void>)>,
    );
typedef _Store =
    int Function(
      Pointer<Void> schema,
      Pointer<Utf8> collection,
      Pointer<Utf8> label,
      Pointer<Utf8> password,
      Pointer<Void> cancellable,
      Pointer<Pointer<_GError>> error,
      Pointer<Utf8> key,
      Pointer<Utf8> value,
      Pointer<Void> end,
    );
typedef _LookupNative =
    Pointer<Utf8> Function(
      Pointer<Void> schema,
      Pointer<Void> cancellable,
      Pointer<Pointer<_GError>> error,
      VarArgs<(Pointer<Utf8>, Pointer<Utf8>, Pointer<Void>)>,
    );
typedef _Lookup =
    Pointer<Utf8> Function(
      Pointer<Void> schema,
      Pointer<Void> cancellable,
      Pointer<Pointer<_GError>> error,
      Pointer<Utf8> key,
      Pointer<Utf8> value,
      Pointer<Void> end,
    );

/// GLib's GError: a quark, a code, then the message.
final class _GError extends Struct {
  @Uint32()
  external int domain;

  @Int32()
  external int code;

  external Pointer<Utf8> message;
}

class _LibSecret {
  _LibSecret._(DynamicLibrary secret, DynamicLibrary glib)
    : _clear = secret.lookupFunction<_ClearNative, _Clear>(
        'secret_password_clear_sync',
      ),
      _store = secret.lookupFunction<_StoreNative, _Store>(
        'secret_password_store_sync',
      ),
      _lookup = secret.lookupFunction<_LookupNative, _Lookup>(
        'secret_password_lookup_sync',
      ),
      _free = secret
          .lookupFunction<
            Void Function(Pointer<Utf8>),
            void Function(Pointer<Utf8>)
          >('secret_password_free'),
      _freeError = glib
          .lookupFunction<
            Void Function(Pointer<_GError>),
            void Function(Pointer<_GError>)
          >('g_error_free');

  /// Throws [ArgumentError] where libsecret is not installed.
  factory _LibSecret.open() => _LibSecret._(
    DynamicLibrary.open('libsecret-1.so.0'),
    DynamicLibrary.open('libglib-2.0.so.0'),
  );

  final _Clear _clear;
  final _Store _store;
  final _Lookup _lookup;
  final void Function(Pointer<Utf8>) _free;
  final void Function(Pointer<_GError>) _freeError;

  static const _schemaName = 'dev.todoapp.todo_app.Account';
  static const _idAttribute = 'id';
  static const _label = 'Tasks: Nextcloud account';

  /// Stores [secret] as a new item under [id]; the error message on
  /// failure. The earlier item stays until the settings point at this one
  /// and [clear] deletes it: deleting first lost the password whenever the
  /// keyring then refused to store.
  String? store(String id, String secret) => using((arena) {
    final error = arena<Pointer<_GError>>();
    final stored = _store(
      _schema(arena),
      nullptr,
      _label.toNativeUtf8(allocator: arena),
      secret.toNativeUtf8(allocator: arena),
      nullptr,
      error,
      _idAttribute.toNativeUtf8(allocator: arena),
      id.toNativeUtf8(allocator: arena),
      nullptr,
    );
    if (error.value != nullptr) return _takeMessage(error);
    return stored == 0 ? 'not stored' : null;
  });

  /// Deletes the item under [id], if there is one.
  void clear(String id) => using((arena) {
    final error = arena<Pointer<_GError>>();
    _clear(
      _schema(arena),
      nullptr,
      error,
      _idAttribute.toNativeUtf8(allocator: arena),
      id.toNativeUtf8(allocator: arena),
      nullptr,
    );
    if (error.value != nullptr) _takeMessage(error);
  });

  /// The secret stored under [id]; null if there is none or the keyring
  /// refused.
  String? lookup(String id) => using((arena) {
    final error = arena<Pointer<_GError>>();
    final found = _lookup(
      _schema(arena),
      nullptr,
      error,
      _idAttribute.toNativeUtf8(allocator: arena),
      id.toNativeUtf8(allocator: arena),
      nullptr,
    );
    if (error.value != nullptr) {
      _takeMessage(error);
      return null;
    }
    if (found == nullptr) return null;
    try {
      return found.toDartString();
    } finally {
      // Wipes the copy libsecret made.
      _free(found);
    }
  });

  String _takeMessage(Pointer<Pointer<_GError>> error) {
    final message = error.value.ref.message.toDartString();
    _freeError(error.value);
    error.value = nullptr;
    return message;
  }

  /// A SecretSchema with one string attribute. The struct, from
  /// libsecret/secret-schema.h on 64-bit: name, flags (padded to 8), 32
  /// attributes of {name, type} (16 bytes each, a null name ends the list),
  /// then reserved fields that must be zero.
  static Pointer<Void> _schema(Allocator arena) {
    const size = 8 + 8 + 32 * 16 + 8 + 7 * 8;
    final schema = arena<Uint8>(size);
    schema.asTypedList(size).fillRange(0, size, 0);
    // SECRET_SCHEMA_NONE (0) and SECRET_SCHEMA_ATTRIBUTE_STRING (0) are the
    // zeros already there.
    (schema.cast<Pointer<Utf8>>()).value = _schemaName.toNativeUtf8(
      allocator: arena,
    );
    (schema + 16).cast<Pointer<Utf8>>().value = _idAttribute.toNativeUtf8(
      allocator: arena,
    );
    return schema.cast();
  }
}
