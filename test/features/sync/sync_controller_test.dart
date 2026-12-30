import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/sync/app_folder.dart';
import 'package:todo_app/features/sync/dav_client.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:todo_app/features/sync/sync_button.dart';
import 'package:todo_app/features/sync/sync_controller.dart';

import '../../helpers/test_app.dart';

final _account = NextcloudAccount(
  server: Uri.parse('https://cloud.example.com'),
  user: 'anna',
  password: 'secret',
);

void main() {
  late AccountController accounts;
  late ValueNotifier<int> edits;
  late List<Completer<void>> runs;
  late SyncController sync;

  setUp(() {
    accounts = AccountController();
    edits = ValueNotifier(0);
    runs = [];
    sync = SyncController(
      accounts: accounts,
      localEdits: edits,
      run: (_) {
        final run = Completer<void>();
        runs.add(run);
        return run.future;
      },
      clock: () => DateTime(2026, 12, 9, 14, 2),
    );
  });

  testWidgets('the app folder a sync set up starts no other sync', (
    tester,
  ) async {
    sync.start();
    accounts.account = _account;
    expect(runs, hasLength(1));
    accounts.account = _account.withFolder('Tasks');
    runs.last.complete();
    await tester.pump(const Duration(seconds: 10));
    expect(runs, hasLength(1));
    expect(sync.status, SyncStatus.idle);

    // Another folder is another account, though.
    accounts.account = _account.withFolder('Tasks (2)');
    expect(runs, hasLength(2));
    runs.last.complete();
    await tester.pump();
    sync.dispose();
  });

  testWidgets('signed out during a run, sync stays off', (tester) async {
    sync.start();
    accounts.account = _account;
    expect(sync.status, SyncStatus.syncing);
    accounts.account = null;
    runs.single.completeError(const DavException(SyncFailure.offline));
    await tester.pump();
    expect(sync.status, SyncStatus.off);
    expect(sync.failure, isNull);
    sync.dispose();
  });

  testWidgets('syncs once an account is set, then shortly after edits', (
    tester,
  ) async {
    sync.start();
    expect(sync.status, SyncStatus.off);
    edits.value++;
    await tester.pump(const Duration(seconds: 3));
    expect(runs, isEmpty);

    accounts.account = _account;
    expect(runs, hasLength(1));
    expect(sync.status, SyncStatus.syncing);
    runs.last.complete();
    await tester.pump();
    expect(sync.status, SyncStatus.idle);
    expect(sync.lastSynced, DateTime(2026, 12, 9, 14, 2));

    edits.value++;
    await tester.pump(const Duration(seconds: 1));
    edits.value++;
    await tester.pump(const Duration(seconds: 1));
    expect(runs, hasLength(1), reason: 'typing waits for a pause');
    await tester.pump(const Duration(seconds: 2));
    expect(runs, hasLength(2));
    runs.last.complete();
    await tester.pump();
    sync.dispose();
  });

  testWidgets('runs never overlap; a request during a run follows it', (
    tester,
  ) async {
    sync.start();
    accounts.account = _account;
    unawaited(sync.syncNow());
    unawaited(sync.syncNow());
    expect(runs, hasLength(1));

    runs.last.complete();
    await tester.pump();
    expect(runs, hasLength(2));
    runs.last.complete();
    await tester.pump();
    expect(runs, hasLength(2));
    sync.dispose();
  });

  testWidgets('tells offline from a refused sign-in', (tester) async {
    sync.start();
    accounts.account = _account;
    runs.last.completeError(const DavException(SyncFailure.offline));
    await tester.pump();
    expect(sync.status, SyncStatus.offline);

    unawaited(sync.syncNow());
    runs.last.completeError(const DavException(SyncFailure.unauthorized));
    await tester.pump();
    expect(sync.status, SyncStatus.failed);
    expect(sync.failure, SyncFailure.unauthorized);

    accounts.account = null;
    expect(sync.status, SyncStatus.off);
    sync.dispose();
  });

  testWidgets('the sidebar button shows the state and syncs when pressed', (
    tester,
  ) async {
    sync.start();
    await pumpTestApp(
      tester,
      accountController: accounts,
      syncController: sync,
    );
    // Hidden without an account.
    expect(
      find.descendant(
        of: find.byType(SyncButton),
        matching: find.byType(AppIconButton),
      ),
      findsNothing,
    );

    accounts.account = _account;
    await tester.pump();
    expect(
      find.bySemanticsLabel(RegExp('Wird synchronisiert')),
      findsOneWidget,
    );

    runs.last.completeError(const DavException(SyncFailure.unauthorized));
    await tester.pump();
    expect(
      find.bySemanticsLabel(RegExp('Nextcloud hat die Anmeldung abgelehnt')),
      findsOneWidget,
    );
    final button = find.byWidgetPredicate(
      (w) => w is AppIconButton && w.danger,
    );
    expect(button, findsOneWidget);
    expect(tester.widget<AppIconButton>(button).icon, AppIcons.warning);

    await tester.tap(button);
    await tester.pump();
    expect(runs, hasLength(2));
    runs.last.complete();
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('Synchronisiert um 14:02')),
      findsOneWidget,
    );
    sync.dispose();
  });

  testWidgets('a sync that could not set up the app folder warns', (
    tester,
  ) async {
    sync.start();
    await pumpTestApp(
      tester,
      accountController: accounts,
      syncController: sync,
    );
    accounts.account = _account;
    await tester.pump();
    accounts.folderProblem = AppFolderProblem.failed;
    runs.last.complete();
    await tester.pump();

    expect(sync.status, SyncStatus.idle);
    expect(
      find.bySemanticsLabel(
        RegExp('Synchronisiert um 14:02, ohne den Ordner der App'),
      ),
      findsOneWidget,
    );
    // A warning, not a failure: the tasks did sync.
    final button = find.descendant(
      of: find.byType(SyncButton),
      matching: find.byType(AppIconButton),
    );
    expect(tester.widget<AppIconButton>(button).icon, AppIcons.warning);
    expect(tester.widget<AppIconButton>(button).danger, isFalse);

    // Found by the next sync.
    accounts.account = _account.withFolder('Tasks');
    await tester.pump();
    expect(accounts.folderProblem, isNull);
    expect(tester.widget<AppIconButton>(button).icon, AppIcons.sync);
    expect(
      find.bySemanticsLabel(RegExp(r'Synchronisiert um 14:02\.?$')),
      findsOneWidget,
    );
    sync.dispose();
  });

  test('no files on the server is no warning; the account page says it', () {
    accounts.account = _account;
    accounts.folderProblem = AppFolderProblem.noFiles;
    expect(missesAppFolder(sync), isFalse);
  });
}
