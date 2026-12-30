import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fsguard/fsguard.dart';
import 'package:fsguard/testing.dart';
import 'package:path/path.dart' as p;
import 'package:todo_app/platform/app_files.dart';

void main() {
  late Directory temp;
  late AppFiles files;
  late String outside;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('app_files_test');
    final data = Directory(p.join(temp.path, 'data'))..createSync();
    outside = (Directory(p.join(temp.path, 'outside'))..createSync()).path;
    File(p.join(outside, 'mine.txt')).writeAsStringSync('not the app\'s');
    files = AppFiles(AppFileRoots(data.path));
  });

  tearDown(() {
    files.close();
    temp.deleteSync(recursive: true);
  });

  Matcher fails(String code) =>
      throwsA(isA<FsGuardError>().having((e) => e.code, 'code', code));

  test('nothing escapes the roots', () {
    assertConfined(files.guard);
  });

  test('a path outside the roots is refused', () {
    final guard = files.guard;
    expect(
      () => guard.read(p.join(outside, 'mine.txt')),
      fails('outside-roots'),
    );
    expect(
      () => guard.write(p.join(outside, 'new.txt'), 'x'),
      fails('outside-roots'),
    );
  });

  test('".." does not lead out of a root', () {
    final escape = p.join(files.roots.attachments, '..', '..', 'outside');
    expect(
      () => files.guard.read(p.join(escape, 'mine.txt')),
      fails('outside-roots'),
    );
  });

  test('a link from a root to outside leads nowhere', () {
    // The guard makes its folders when first used.
    expect(files.guard.exists(files.roots.attachments), isTrue);
    // A junction on Windows, which needs no privilege; a symlink elsewhere.
    final link = Link(p.join(files.roots.attachments, 'away'))
      ..createSync(outside);
    expect(
      () => files.guard.read(p.join(link.path, 'mine.txt')),
      fails('outside-roots'),
    );
    expect(
      () => files.guard.write(p.join(link.path, 'new.txt'), 'x'),
      fails('outside-roots'),
    );
    expect(File(p.join(outside, 'new.txt')).existsSync(), isFalse);
  });

  test('each root allows only what the app does there', () {
    final guard = files.guard;
    File(files.roots.database).writeAsStringSync('db');
    expect(files.checkedDatabase(), files.roots.database);
    // The database's folder: sqlite writes, nothing deletes or moves.
    expect(
      () => guard.deleteFile(files.roots.database),
      fails('permission-missing'),
    );
    expect(
      () => guard.rename(files.roots.database, p.join(files.roots.data, 'x')),
      fails('permission-missing'),
    );
  });

  test('the attachments folder takes any name the user\'s files have', () {
    final path = p.join(files.roots.attachments, 'server.key');
    files.guard.write(path, 'a key the user attached');
    expect(files.guard.readText(path), 'a key the user attached');
  });

  test('a recursive delete stops at its limit and deletes nothing', () {
    final folder = p.join(files.roots.attachments, 'cache');
    files.guard.createDir(folder);
    for (var i = 0; i < 3; i++) {
      files.guard.write(p.join(folder, '$i.txt'), '$i');
    }
    expect(
      () => files.guard.deleteTree(folder, maxFiles: 2),
      fails('delete-limit-exceeded'),
    );
    expect(files.guard.listDir(folder), hasLength(3));
  });

  test('a system file is only read, and a folder not at all', () {
    final picked = p.join(outside, 'mine.txt');
    expect(
      readingOnly(picked, (guard) => guard.readText(picked)),
      'not the app\'s',
    );
    expect(
      () => readingOnly(picked, (guard) => guard.write(picked, 'x')),
      fails('permission-missing'),
    );
    expect(readingOnly(outside, (guard) => true), isNull);
    expect(readingOnly(p.join(outside, 'gone'), (guard) => true), isNull);
    // A path no file system takes: fsguard's own error, so null too.
    expect(readingOnly(p.join(outside, 'a\ud800'), (guard) => true), isNull);
  });

  test('files stream in and out in pieces', () async {
    final path = p.join(files.roots.attachments, 'big.bin');
    final bytes = List.generate(200 * 1024, (i) => i % 251);
    await files.writeChunks(
      path,
      Stream.fromIterable([bytes.sublist(0, 70000), bytes.sublist(70000)]),
    );
    final read = await files.readChunks(path).expand((c) => c).toList();
    expect(read, bytes);
    // A download never replaces a file.
    await expectLater(
      files.writeChunks(path, Stream.value(utf8.encode('x'))),
      throwsA(isA<FsGuardError>()),
    );
  });

  test('only a refusal stops the database, not a guard that fails', () {
    FsGuardError errorOf(void Function() call) {
      try {
        call();
      } on FsGuardError catch (error) {
        return error;
      }
      throw StateError('no error');
    }

    final outsideRoots = errorOf(
      () => files.guard.read(p.join(outside, 'mine.txt')),
    );
    final missing = errorOf(
      () => files.guard.read(p.join(files.roots.data, 'gone')),
    );
    expect(AppFiles.refuses(outsideRoots), isTrue);
    expect(AppFiles.refuses(missing), isFalse);
  });

  test('a guard that cannot be built fails its use, not the start', () {
    // A folder that cannot exist: its parent is a file.
    final broken = AppFiles(AppFileRoots(p.join(outside, 'mine.txt', 'data')));
    expect(() => broken.guard, throwsA(isA<FsGuardError>()));
    broken.close();
  });

  test('an isolate works through a guard of the same roots', () async {
    final picked = p.join(outside, 'mine.txt');
    final copy = p.join(files.roots.attachments, 'copy.txt');
    await files.run(
      (guard) => guard.copy(picked, copy),
      grants: {picked: Perms.read},
    );
    expect(File(copy).readAsStringSync(), 'not the app\'s');
    await expectLater(
      files.run((guard) => guard.read(picked)),
      throwsA(isA<FsGuardError>()),
    );
  });
}
