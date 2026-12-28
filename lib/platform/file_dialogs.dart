import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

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
    } on FileSystemException catch (error) {
      throw SaveFailedException(error);
    }
  }

  /// The text of a file the user picks; null if they cancel.
  static Future<String?> openText(FileKind kind) async {
    final file = await openFile(acceptedTypeGroups: [kind._group]);
    if (file == null) return null;
    return utf8.decode(await file.readAsBytes(), allowMalformed: true);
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
    await File(location.path).writeAsBytes(bytes, flush: true);
    return true;
  });

  /// Paths of files the user picks; empty if they cancel. On Android the
  /// plugin hands out copies in the app's cache.
  static Future<List<String>> pickFiles() async => [
    for (final file in await openFiles()) file.path,
  ];

  /// Copies [file] to where the user chooses; false if they cancel. Throws
  /// [SaveFailedException] when it cannot be written there.
  static Future<bool> saveFile(
    File file, {
    required String suggestedName,
    required String mimeType,
  }) => _saving(() async {
    if (Platform.isAndroid) {
      // Streams from the file: attachments may be too large to pass over
      // the channel as bytes.
      return await _android.invokeMethod<bool>('saveFile', {
            'name': suggestedName,
            'mimeType': mimeType,
            'path': file.path,
          }) ??
          false;
    }
    final location = await getSaveLocation(suggestedName: suggestedName);
    if (location == null) return false;
    await file.copy(location.path);
    return true;
  });
}
