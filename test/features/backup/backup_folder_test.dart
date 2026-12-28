import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fsguard/fsguard.dart';
import 'package:fsguard/testing.dart';
import 'package:todo_app/features/backup/backup_folder.dart';
import 'package:todo_app/features/backup/auto_backup.dart';

void main() {
  group('names', () {
    test('a backup is named after the second it was written, and read back '
        'from that name', () {
      final entry = BackupEntry.at(DateTime(2026, 12, 28, 9, 5, 7, 123));
      expect(entry.name, 'Tasks-Backup-2026-12-28-090507.json');
      final parsed = BackupEntry.parse(entry.name)!;
      expect(parsed.time, DateTime(2026, 12, 28, 9, 5, 7));
      expect(parsed.beforeRestore, isFalse);

      final before = BackupEntry.at(
        DateTime(2026, 1, 2, 23, 59, 59),
        beforeRestore: true,
      );
      expect(before.name, 'Tasks-Backup-2026-01-02-235959-before-restore.json');
      expect(BackupEntry.parse(before.name)!.beforeRestore, isTrue);
    });

    test('other files are no automatic backups, so they are never deleted', () {
      for (final name in [
        // Exported by hand.
        'Tasks-Backup-2026-12-10.json',
        'Tasks-Backup-2026-13-01-120000.json',
        'Tasks-Backup-2026-02-30-120000.json',
        'Tasks-Backup-2026-12-28-250000.json',
        'Tasks-Backup-2026-12-28-120000.json.bak',
        'notes.txt',
        '../Tasks-Backup-2026-12-28-120000.json',
      ]) {
        expect(BackupEntry.parse(name), isNull, reason: name);
      }
    });

    test('newest first', () {
      final a = BackupEntry.at(DateTime(2026, 12, 1));
      final b = BackupEntry.at(DateTime(2026, 12, 3));
      final c = BackupEntry.at(DateTime(2026, 12, 2));
      expect(newestFirst([a, b, c]), [b, c, a]);
    });
  });

  group('a folder on a PC', () {
    late Directory temp;
    late String path;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('backups');
      path = '${temp.path}${Platform.pathSeparator}Tasks-Backups';
    });
    tearDown(() => temp.deleteSync(recursive: true));

    test(
      'the default is a folder per computer, made with its parents',
      () async {
        final sep = Platform.pathSeparator;
        final nested = await defaultPcBackupFolder(
          documents: () async => temp,
          hostName: 'Anna/PC 1',
        );
        expect(nested, '${temp.path}${sep}Tasks-Backups${sep}Anna_PC_1');
        final entry = BackupEntry.at(DateTime(2026, 12, 28, 8));
        await GuardedBackupFolder(nested!).write(entry, 'text');
        expect(await GuardedBackupFolder(nested).read(entry), 'text');
      },
    );

    test('without the documents, the home folder\'s Documents', () async {
      final folder = await defaultPcBackupFolder(
        documents: () => throw StateError('no xdg-user-dir'),
        hostName: 'pc',
      );
      final home = Platform.environment['HOME'];
      expect(folder, home == null ? isNull : startsWith(home));
    });

    test('is made on the first backup, then lists, reads and deletes its '
        'backups, newest first', () async {
      final folder = GuardedBackupFolder(path);
      final older = BackupEntry.at(DateTime(2026, 12, 27, 8));
      final newer = BackupEntry.at(DateTime(2026, 12, 28, 8));
      await folder.write(older, 'older');
      await folder.write(newer, 'newer');
      // Neither listed nor touched: not an automatic backup.
      File(
        '$path${Platform.pathSeparator}Tasks-Backup-2026-12-01.json',
      ).writeAsStringSync('by hand');

      expect(await folder.list(), [newer, older]);
      expect(await folder.read(older), 'older');

      await folder.delete(older);
      expect(await folder.list(), [newer]);
      expect(
        File(
          '$path${Platform.pathSeparator}Tasks-Backup-2026-12-01.json',
        ).existsSync(),
        isTrue,
      );
    });

    test('never replaces a backup', () async {
      final folder = GuardedBackupFolder(path);
      final entry = BackupEntry.at(DateTime(2026, 12, 28, 8));
      await folder.write(entry, 'first');
      await expectLater(
        folder.write(entry, 'second'),
        throwsA(isA<BackupFolderException>()),
      );
      expect(await folder.read(entry), 'first');
    });

    test('an unreachable folder fails with a code, not a crash', () async {
      // A file where the folder should be.
      File(path).writeAsStringSync('');
      await expectLater(
        GuardedBackupFolder(path).list(),
        throwsA(isA<BackupFolderException>()),
      );
    });

    test('the guard reaches nothing outside the folder', () {
      Directory(path).createSync();
      final guard = GuardedBackupFolder.guardFor(path);
      addTearDown(guard.close);
      assertConfined(guard);

      final outside = '${temp.path}${Platform.pathSeparator}other.txt';
      File(outside).writeAsStringSync('mine');
      expect(
        () => guard.deleteFile(outside),
        throwsA(
          isA<FsGuardError>().having((e) => e.code, 'code', 'outside-roots'),
        ),
      );
      expect(
        () => guard.readText(
          '$path${Platform.pathSeparator}..${Platform.pathSeparator}other.txt',
        ),
        throwsA(
          isA<FsGuardError>().having((e) => e.code, 'code', 'outside-roots'),
        ),
      );
      // Backups are written new, never changed in place.
      final inside = '$path${Platform.pathSeparator}a.json';
      guard.write(inside, 'one', overwrite: false);
      expect(
        () => guard.write(inside, 'two'),
        throwsA(
          isA<FsGuardError>().having(
            (e) => e.code,
            'code',
            'permission-missing',
          ),
        ),
      );
      expect(File(outside).readAsStringSync(), 'mine');
    });
  });
}
