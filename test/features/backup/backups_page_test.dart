import 'package:flutter/widgets.dart';
import 'package:todo_app/design/design.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/backup/auto_backup.dart';
import 'package:todo_app/features/backup/backup_folder.dart';
import 'package:todo_app/features/shell/task_services.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';

import '../../helpers/memory_backup_folder.dart';
import '../../helpers/test_app.dart';

void main() {
  Future<(TaskStore, AutoBackup, MemoryFolder)> openBackups(
    WidgetTester tester, {
    AutoBackupSettings settings = const AutoBackupSettings(),
  }) async {
    final store = testStore();
    final folder = MemoryFolder();
    final backups = AutoBackup(
      store: store,
      folderFor: (_) => folder,
      settings: settings,
      clock: () => store.now(),
    );
    await pumpTestApp(
      tester,
      size: const Size(390, 760),
      store: store,
      wrap: (app) => TaskServices(backups: backups, child: app),
    );
    await tester.tap(find.bySemanticsLabel('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Automatische Backups'));
    await tester.pumpAndSettle();
    expect(find.text(settings.enabled ? 'Täglich' : 'Aus'), findsOneWidget);
    await tester.tap(find.text('Automatische Backups'));
    await tester.pumpAndSettle();
    return (store, backups, folder);
  }

  testWidgets('backing up by hand, then restoring that state after a '
      'deletion, with the state before kept', (tester) async {
    final (store, backups, folder) = await openBackups(tester);
    expect(find.text('Noch keine Backups in diesem Ordner.'), findsOneWidget);

    await tester.tap(find.text('Jetzt sichern'));
    await tester.pumpAndSettle();
    expect(folder.files, hasLength(1));
    expect(find.text('Heute, 10:00'), findsOneWidget);

    final task = store.allTasks.firstWhere(
      (t) => t.parentId == null && !store.hasChildren(t.id),
    );
    store.deleteTask(task.id);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Heute, 10:00'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Heute, 10:00'));
    await tester.pumpAndSettle();
    expect(find.text('Aufgaben, die wiederkommen (1)'), findsOneWidget);
    expect(find.text(task.title), findsOneWidget);

    await tester.ensureVisible(find.text('Diesen Stand wiederherstellen'));
    await tester.tap(find.text('Diesen Stand wiederherstellen'));
    await tester.pumpAndSettle();
    expect(store.taskById(task.id), isNotNull);
    expect(find.text('Stand wiederhergestellt: Heute, 10:00'), findsOneWidget);
    // Back on the list of backups, with the state before the restore.
    expect(find.text('Vor einer Wiederherstellung gesichert'), findsOneWidget);
    expect([
      for (final name in folder.files.keys) BackupEntry.parse(name)!,
    ], contains(predicate<BackupEntry>((e) => e.beforeRestore)));
  });

  testWidgets('turned on, the frequency and the time to keep show and are '
      'stored in the settings of the backups', (tester) async {
    final (_, backups, _) = await openBackups(tester);
    expect(find.text('Häufigkeit'), findsNothing);
    await tester.tap(find.byType(AppSwitch));
    await tester.pumpAndSettle();
    expect(backups.settings.enabled, isTrue);
    expect(find.text('Häufigkeit'), findsOneWidget);
    expect(find.text('Aufbewahren'), findsOneWidget);
  });
}
