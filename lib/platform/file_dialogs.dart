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

/// The system's dialogs for opening and saving files.
abstract final class FileDialogs {
  static const _android = MethodChannel('todo_app/files');

  /// The text of a file the user picks; null if they cancel.
  static Future<String?> openText(FileKind kind) async {
    final file = await openFile(acceptedTypeGroups: [kind._group]);
    if (file == null) return null;
    return utf8.decode(await file.readAsBytes(), allowMalformed: true);
  }

  /// Saves [text] where the user chooses; false if they cancel.
  static Future<bool> saveText(
    String text, {
    required String suggestedName,
    required FileKind kind,
  }) async {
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
  }
}
