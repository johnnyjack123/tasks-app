import 'package:todo_app/features/backup/backup_folder.dart';

/// Backups in memory; [fail] makes every access fail as an unplugged
/// drive would.
class MemoryFolder implements BackupFolder {
  final files = <String, String>{};
  bool fail = false;
  int reads = 0;

  void _check() {
    if (fail) throw const BackupFolderException('io');
  }

  @override
  String get location => 'memory';

  @override
  Future<List<BackupEntry>> list() async {
    _check();
    return newestFirst([
      for (final name in files.keys) ?BackupEntry.parse(name),
    ]);
  }

  @override
  Future<String> read(BackupEntry entry) async {
    _check();
    reads++;
    return files[entry.name] ?? (throw const BackupFolderException('gone'));
  }

  @override
  Future<void> write(BackupEntry entry, String text) async {
    _check();
    if (files.containsKey(entry.name)) {
      throw const BackupFolderException('already-exists');
    }
    files[entry.name] = text;
  }

  @override
  Future<void> delete(BackupEntry entry) async {
    _check();
    files.remove(entry.name);
  }
}
