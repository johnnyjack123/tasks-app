import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fsguard/fsguard.dart';
import 'package:path/path.dart' as p;
import 'package:todo_app/platform/file_dialogs.dart';
import 'package:todo_app/platform/web_mark.dart';

/// What a file picked in a dialog lets the app do: that file, nothing
/// beside it.
void main() {
  late Directory folder;
  late String source;
  late String other;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('file_dialogs');
    source = p.join(folder.path, 'source.txt');
    other = p.join(folder.path, 'other.txt');
    File(source).writeAsStringSync('picked');
    File(other).writeAsStringSync('not picked');
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Matcher fails(String code) =>
      throwsA(isA<FsGuardError>().having((e) => e.code, 'code', code));

  test('a file picked to open is read, and nothing else', () {
    expect(
      FileDialogs.throughPicked((g) => g.readText(source), read: source),
      'picked',
    );
    expect(
      () => FileDialogs.throughPicked((g) => g.read(other), read: source),
      fails('outside-roots'),
    );
    expect(
      () =>
          FileDialogs.throughPicked((g) => g.write(source, 'x'), read: source),
      fails('permission-missing'),
    );
    expect(File(source).readAsStringSync(), 'picked');
  });

  test('a new file is created, without reaching the files beside it', () {
    final target = p.join(folder.path, 'new.txt');
    FileDialogs.throughPicked(
      (g) => g.copy(source, target),
      read: source,
      write: target,
    );
    expect(File(target).readAsStringSync(), 'picked');
    expect(
      () => FileDialogs.throughPicked(
        (g) => g.write(other, 'x'),
        write: p.join(folder.path, 'another.txt'),
      ),
      fails('permission-missing'),
    );
    expect(File(other).readAsStringSync(), 'not picked');
  });

  test('a copy saved as a new file keeps the mark of a download', () {
    File(
      '$source:Zone.Identifier',
    ).writeAsStringSync('[ZoneTransfer]\r\nZoneId=3\r\n');
    final target = p.join(folder.path, 'saved.txt');
    FileDialogs.throughPicked(
      (g) {
        g.copy(source, target);
        carryWebMark(g, source, target);
      },
      read: source,
      write: target,
    );
    expect(
      File('$target:Zone.Identifier').readAsStringSync(),
      contains('ZoneId=3'),
    );

    // An unmarked file stays so.
    final plain = p.join(folder.path, 'plain.txt');
    FileDialogs.throughPicked(
      (g) {
        g.copy(other, plain);
        carryWebMark(g, other, plain);
      },
      read: other,
      write: plain,
    );
    expect(File('$plain:Zone.Identifier').existsSync(), isFalse);
  }, testOn: 'windows');

  test('a file the user chose to replace is replaced', () {
    FileDialogs.throughPicked((g) => g.write(other, 'replaced'), write: other);
    expect(File(other).readAsStringSync(), 'replaced');
    expect(
      () => FileDialogs.throughPicked((g) => g.deleteFile(other), write: other),
      fails('permission-missing'),
    );
  });
}
