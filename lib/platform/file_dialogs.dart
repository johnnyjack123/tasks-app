import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:isolate';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:fsguard/fsguard.dart';
import 'package:path/path.dart' as p;

import 'web_mark.dart';

/// A kind of file the dialogs offer, e.g. JSON backups.
class FileKind {
  const FileKind({
    required this.label,
    required this.extensions,
    required this.mimeTypes,
  });

  final String label;
  final List<String> extensions;

  /// Android filters by type, not by extension.
  final List<String> mimeTypes;

  XTypeGroup get _group =>
      XTypeGroup(label: label, extensions: extensions, mimeTypes: mimeTypes);
}

const jsonFiles = FileKind(
  label: 'JSON',
  extensions: ['json'],
  // Downloads and cloud storage often label JSON as plain text or binary.
  mimeTypes: ['application/json', 'text/plain', 'application/octet-stream'],
);

const textFiles = FileKind(
  label: 'Text',
  extensions: ['txt'],
  mimeTypes: ['text/plain'],
);

/// A file could not be written where the user chose, e.g. a cloud folder
/// that refused it or a drive that is full.
class SaveFailedException implements Exception {
  const SaveFailedException(this.cause);

  final Object cause;

  @override
  String toString() => 'SaveFailedException: $cause';
}

/// The system's dialogs for opening and saving files.
abstract final class FileDialogs {
  static const _android = MethodChannel('todo_app/files');

  /// Runs [save], turning the ways writing fails into one exception the
  /// callers can tell the user about.
  static Future<bool> _saving(Future<bool> Function() save) async {
    try {
      return await save();
    } on PlatformException catch (error) {
      throw SaveFailedException(error);
    } on FsGuardError catch (error) {
      throw SaveFailedException(error);
    } on RemoteError catch (error) {
      // An error from the copying isolate that it could not hand over.
      throw SaveFailedException(error);
    }
  }

  /// The text of a file the user picks; null if they cancel.
  static Future<String?> openText(FileKind kind) async {
    final file = await openFile(acceptedTypeGroups: [kind._group]);
    if (file == null) return null;
    final path = file.path;
    return Isolate.run(
      () => throughPicked(
        (guard) => utf8.decode(guard.read(path), allowMalformed: true),
        read: path,
      ),
    );
  }

  /// Saves [text] where the user chooses; false if they cancel. Throws
  /// [SaveFailedException] when it cannot be written there.
  static Future<bool> saveText(
    String text, {
    required String suggestedName,
    required FileKind kind,
  }) => _saving(() async {
    final bytes = utf8.encode(text);
    if (Platform.isAndroid) {
      // The plugin has no save dialog on Android; the system's document
      // picker (ACTION_CREATE_DOCUMENT) is in MainActivity.kt.
      return await _android.invokeMethod<bool>('saveDocument', {
            'name': suggestedName,
            'mimeType': kind.mimeTypes.first,
            'bytes': bytes,
          }) ??
          false;
    }
    final location = await getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: [kind._group],
    );
    if (location == null) return false;
    final target = location.path;
    throughPicked((guard) => guard.write(target, bytes), write: target);
    return true;
  });

  /// Paths of files the user picks; empty if they cancel. On Android the
  /// plugin hands out copies in the app's cache.
  static Future<List<String>> pickFiles() async => [
    for (final file in await openFiles()) file.path,
  ];

  /// Copies the file [path] to where the user chooses; false if they
  /// cancel. Throws [SaveFailedException] when it cannot be written there.
  /// [path] is the app's own file, checked by the app's guard
  /// (AttachmentService), as Android reads it past the guard.
  static Future<bool> saveFile(
    String path, {
    required String suggestedName,
    required String mimeType,
  }) => _saving(() async {
    if (Platform.isAndroid) {
      // Streams from the file: attachments may be too large to pass over
      // the channel as bytes.
      return await _android.invokeMethod<bool>('saveFile', {
            'name': suggestedName,
            'mimeType': mimeType,
            'path': path,
          }) ??
          false;
    }
    final location = await getSaveLocation(suggestedName: suggestedName);
    if (location == null) return false;
    final target = location.path;
    // In an isolate: an attachment may be large, and fsguard synchronous.
    await Isolate.run(
      () => throughPicked(
        (guard) {
          guard.copy(path, target, overwrite: true);
          // Downloaded, the file keeps the mark that makes Windows ask
          // before running it.
          carryWebMark(guard, path, target);
        },
        read: path,
        write: target,
      ),
    );
    return true;
  });

  /// Runs [body] through a guard of its own that reaches only the file
  /// [read] (to read it) and the file [write] (to write it): files the
  /// user picked, outside the app's own folders.
  @visibleForTesting
  static T throughPicked<T>(
    T Function(Guard guard) body, {
    String? read,
    String? write,
  }) {
    final guard = Guard();
    try {
      if (read != null) guard.addRoot(read);
      if (write != null) _allowWriting(guard, write);
      return body(guard);
    } finally {
      guard.close();
    }
  }

  /// Lets [guard] write [path]: the file itself if it is there (the user
  /// agreed to replace it in the dialog), else its folder, only to create
  /// a file in.
  static void _allowWriting(Guard guard, String path) {
    try {
      guard.addRoot(path, perms: Perms.modify);
    } on FsGuardError catch (error) {
      // No such file yet: a root must exist.
      if (error.code != 'invalid-policy') rethrow;
      guard.addRoot(
        p.dirname(path),
        perms: Perms.create,
        // The top of a USB stick (E:\) is a file-system root, which
        // fsguard refuses unless told; this guard can only create there.
        allowFilesystemRoot: true,
      );
    }
  }
}
