import 'dart:io';

import 'package:flutter/services.dart';

/// Opens [file] in the app the system associates with its type.
Future<void> openLocalFile(File file, {String? mimeType}) async {
  if (Platform.isWindows) {
    // ShellExecute in the runner (file_drag.cpp): no command line to quote.
    await const MethodChannel(
      'todo_app/file_drag',
    ).invokeMethod<bool>('open', file.path);
  } else if (Platform.isMacOS) {
    await Process.start('open', [file.path]);
  } else if (Platform.isLinux) {
    await Process.start('xdg-open', [file.path]);
  } else {
    // Android: a content URI through FileProvider (FileOpener.kt).
    await const MethodChannel(
      'todo_app/files',
    ).invokeMethod('openFile', {'path': file.path, 'mimeType': mimeType});
  }
}

/// Opens [url] in the user's default browser.
Future<void> openUrl(Uri url) async {
  final text = url.toString();
  if (Platform.isWindows) {
    // `start` would need a shell and quoting; this opens the URL as Explorer
    // does, with the default browser.
    await Process.start('rundll32', ['url.dll,FileProtocolHandler', text]);
  } else if (Platform.isMacOS) {
    await Process.start('open', [text]);
  } else if (Platform.isLinux) {
    await Process.start('xdg-open', [text]);
  } else {
    // Android: an ACTION_VIEW intent in MainActivity.kt.
    await const MethodChannel('todo_app/files').invokeMethod('openUrl', text);
  }
}
