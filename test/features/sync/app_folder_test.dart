import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/attachments/attachment_service.dart';
import 'package:todo_app/features/attachments/nextcloud_files.dart';
import 'package:todo_app/features/sync/app_folder.dart';
import 'package:todo_app/features/sync/dav_client.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:todo_app/features/sync/sync_button.dart';
import 'package:todo_app/features/sync/sync_controller.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/data/task_persistence.dart';

import '../../helpers/fake_caldav.dart';

void main() {
  group('file guard', () {
    final account = NextcloudAccount(
      server: Uri.parse('https://cloud.example.com/nextcloud'),
      user: 'anna',
      password: 'secret',
      folder: 'Tasks (2)',
    );
    bool allows(String path, {String method = 'GET', NextcloudAccount? as}) =>
        FileGuard(
          as ?? account,
        ).allows(method, Uri.parse('https://cloud.example.com$path'));
    const files = '/nextcloud/remote.php/dav/files/anna';

    test('lets in the app folder and what is in it', () {
      expect(allows('$files/Tasks%20(2)/'), isTrue);
      expect(allows('$files/Tasks%20(2)/data/settings.json'), isTrue);
      expect(
        allows('$files/Tasks%20(2)/Tax%20(abcd1234)/a.pdf', method: 'DELETE'),
        isTrue,
      );
    });

    test('keeps out the rest of the files', () {
      expect(allows('$files/Tasks/notes.txt'), isFalse);
      expect(allows('$files/Tasks%20(3)/a.pdf'), isFalse);
      expect(allows('$files/Documents/a.pdf', method: 'DELETE'), isFalse);
      expect(allows('$files/Tasks%20(2)%20old/a.pdf'), isFalse);
      // Into the folder and out again.
      expect(allows('$files/Tasks%20(2)/../Documents/a.pdf'), isFalse);
      expect(allows('$files/Tasks%20(2)/%2E%2E/Documents/a.pdf'), isFalse);
      // Slashes inside one segment, for a server that decodes them first.
      expect(allows('$files/Tasks%20(2)/..%2F..%2FDocuments%2Fa.pdf'), isFalse);
      expect(allows('$files/Tasks%20(2)/..%5CDocuments%5Ca.pdf'), isFalse);
    });

    test('a name that is not UTF-8 is refused, not a crash', () {
      expect(allows('$files/Tasks%20(2)/caf%E9.pdf'), isFalse);
    });

    test('lets the top of the files be listed, not changed', () {
      expect(allows('$files/', method: 'PROPFIND'), isTrue);
      expect(allows('$files/', method: 'DELETE'), isFalse);
      expect(allows('$files/', method: 'MKCOL'), isFalse);
    });

    test('keeps out other users and the other ways into files', () {
      expect(
        allows('/nextcloud/remote.php/dav/files/anne/Tasks%20(2)/a'),
        isFalse,
      );
      expect(allows('/nextcloud/remote.php/webdav/Tasks%20(2)/a'), isFalse);
      expect(allows('/nextcloud/remote.php/dav/trashbin/anna/trash'), isFalse);
      expect(allows('/nextcloud/remote.php/dav/versions/anna/1'), isFalse);
      expect(allows('/nextcloud/remote.php/dav/uploads/anna/1'), isFalse);
      expect(allows('/nextcloud/public.php/webdav/a'), isFalse);
      expect(
        FileGuard(account).allows(
          'GET',
          Uri.parse('https://other.example$files/Tasks%20(2)/a.pdf'),
        ),
        isFalse,
      );
    });

    test('keeps the password on the server: its port, and TLS', () {
      bool at(String server) => FileGuard(account).allows(
        'PROPFIND',
        Uri.parse('$server/nextcloud/remote.php/dav/calendars/anna/'),
      );
      expect(at('https://cloud.example.com'), isTrue);
      expect(at('https://cloud.example.com:443'), isTrue);
      expect(at('https://cloud.example.com:9999'), isFalse);
      expect(at('http://cloud.example.com'), isFalse);
      // A server without TLS may still be redirected to it.
      final plain = NextcloudAccount(
        server: Uri.parse('http://cloud.example.com/nextcloud'),
        user: 'anna',
        password: 'secret',
      );
      expect(
        FileGuard(plain).allows(
          'PROPFIND',
          Uri.parse('https://cloud.example.com/nextcloud/remote.php/dav/'),
        ),
        isTrue,
      );
    });

    test('lets in calendars and what is not files', () {
      expect(
        allows(
          '/nextcloud/remote.php/dav/calendars/anna/personal/',
          method: 'PROPFIND',
        ),
        isTrue,
      );
      expect(allows('/nextcloud/remote.php/dav/', method: 'PROPFIND'), isTrue);
      expect(
        allows('/nextcloud/ocs/v2.php/core/apppassword', method: 'DELETE'),
        isTrue,
      );
    });

    test('without an app folder, no file at all', () {
      final none = account.withFolder(null);
      expect(allows('$files/Tasks%20(2)/a.pdf', as: none), isFalse);
      expect(allows('$files/', method: 'PROPFIND', as: none), isTrue);
    });
  });

  group('requests', () {
    late FakeCalDav server;
    setUp(() async => server = await FakeCalDav.start());
    tearDown(() => server.close());

    test('one outside the app folder never reaches the server', () async {
      server.files['Documents/'] = const [];
      server.putFile('Documents/a.pdf', 'mine');
      final dav = DavClient(server.account);
      addTearDown(dav.close);
      final before = server.requests.length;
      await expectLater(
        dav.delete('${FakeCalDav.filesHome}Documents/a.pdf'),
        throwsA(isA<FileAccessDenied>()),
      );
      // Nor a move out of the folder.
      await expectLater(
        dav.move(
          '${FakeCalDav.filesHome}Tasks/a.pdf',
          '${FakeCalDav.filesHome}Documents/a.pdf',
        ),
        throwsA(isA<FileAccessDenied>()),
      );
      final files = NextcloudFiles(server.account);
      addTearDown(files.close);
      await expectLater(
        files.delete(files.urlOf('Documents/a.pdf')),
        throwsA(isA<FileAccessDenied>()),
      );
      expect(server.requests.length, before);
      expect(server.fileText('Documents/a.pdf'), 'mine');
    });

    test('a link outside the app folder is not the app\'s', () {
      final files = NextcloudFiles(server.account);
      addTearDown(files.close);
      expect(files.owns(files.urlOf('Tasks/A (abcd1234)/a.pdf')), isTrue);
      expect(files.owns(files.urlOf('Documents/a.pdf')), isFalse);
      // The folder itself is no file.
      expect(files.owns(files.urlOf('Tasks')), isFalse);
    });
  });

  group('setting up the app folder', () {
    late FakeCalDav server;
    late NextcloudAccount fresh;
    setUp(() async {
      server = await FakeCalDav.start();
      fresh = server.account.withFolder(null);
    });
    tearDown(() => server.close());

    void folder(String path) => server.files[path] = const [];

    test('makes "Tasks" and marks it', () async {
      expect(await setUpAppFolder(fresh), 'Tasks');
      expect(server.files, contains('Tasks/'));
      expect(server.fileText('Tasks/$appFolderMarker'), isNotNull);
    });

    test('leaves a "Tasks" of the user alone and numbers its own', () async {
      folder('Tasks/');
      server.putFile('Tasks/shopping.txt', 'milk');
      folder('Tasks (2)/');
      server.putFile('Tasks (4)', 'a file of that name');
      expect(await setUpAppFolder(fresh), 'Tasks (3)');
      expect(server.fileText('Tasks (3)/$appFolderMarker'), isNotNull);
      expect(server.fileText('Tasks/$appFolderMarker'), isNull);
      expect(server.files.keys.where((p) => p.startsWith('Tasks/')), [
        'Tasks/',
        'Tasks/shopping.txt',
      ]);
    });

    test('a % in a name at the top of the files is no trouble', () async {
      server.putFile('100% Rabatt.pdf', 'pdf');
      expect(await setUpAppFolder(fresh), 'Tasks');
      final top = await DavClient(
        server.account,
      ).folderContents(FakeCalDav.filesHome);
      expect(top!.files, contains('100% Rabatt.pdf'));
    });

    test(
      'never takes a Tasks folder another user shares in, even marked',
      () async {
        folder('Tasks/');
        server.putFile('Tasks/$appFolderMarker', 'Tasks');
        server.sharedFolders['Tasks/'] = 'bob';
        expect(await setUpAppFolder(fresh), 'Tasks (2)');
        expect(server.fileText('Tasks (2)/$appFolderMarker'), isNotNull);

        final top = await DavClient(
          server.account,
        ).folderContents(FakeCalDav.filesHome);
        expect(top!.shared, {'Tasks'});
      },
    );

    test(
      'knows its own folder when the server spells the user otherwise',
      () async {
        // An account saved before the app kept the server's id signs in as
        // typed ("anna"), while Nextcloud names the owner as made ("Anna").
        folder('Tasks/');
        server.putFile('Tasks/$appFolderMarker', 'Tasks');
        server.ownerId = 'Anna';
        expect(await setUpAppFolder(fresh), 'Tasks');
        expect(
          server.files.keys.where((p) => p.startsWith('Tasks (')),
          isEmpty,
        );
      },
    );

    test('takes no file of the name for a folder', () async {
      server.putFile('Tasks', 'a file');
      expect(await setUpAppFolder(fresh), 'Tasks (2)');
      expect(server.fileText('Tasks'), 'a file');
    });

    test('another device finds the folder by its mark', () async {
      folder('Tasks/');
      final first = await setUpAppFolder(fresh);
      expect(first, 'Tasks (2)');
      expect(await setUpAppFolder(fresh), first);
      expect(server.files.keys.where((p) => p.endsWith('/') && p != 'Tasks/'), [
        'Tasks (2)/',
      ]);
    });

    test('takes over "Tasks" with the app\'s data from before', () async {
      folder('Tasks/');
      folder('Tasks/data/');
      server.putFile('Tasks/data/settings.json', '{}');
      expect(await setUpAppFolder(fresh), 'Tasks');
      expect(server.fileText('Tasks/$appFolderMarker'), isNotNull);
    });

    test('a server without files leaves the account without', () async {
      final account = fresh.withUserId('someone-else');
      final problems = <AppFolderProblem>[];
      expect(
        await withAppFolder(account, setUpAppFolder, onProblem: problems.add),
        account,
      );
      expect(problems, [AppFolderProblem.noFiles]);
    });

    test(
      'a lookup that cannot read the answer leaves the tasks to sync',
      () async {
        // Up to 0.22.0 a folder name decoded twice threw here, and every
        // sync of an account without its folder stopped.
        final problems = <AppFolderProblem>[];
        expect(
          await withAppFolder(
            fresh,
            (_) async => throw ArgumentError('Illegal percent encoding in URI'),
            onProblem: problems.add,
          ),
          fresh,
        );
        expect(problems, [AppFolderProblem.failed]);
      },
    );

    test('a server failure is a failed lookup; offline is no answer', () async {
      final problems = <AppFolderProblem>[];
      expect(
        await withAppFolder(
          fresh,
          (_) async => throw const DavException(SyncFailure.server, '500'),
          onProblem: problems.add,
        ),
        fresh,
      );
      expect(problems, [AppFolderProblem.failed]);

      // Unknown yet rather than failed: the sync fails as a whole.
      await expectLater(
        withAppFolder(
          fresh,
          (_) async => throw const DavException(SyncFailure.offline),
          onProblem: problems.add,
        ),
        throwsA(isA<DavException>()),
      );
      expect(problems, [AppFolderProblem.failed]);
    });

    // A test without widgets: their binding answers every HTTP request with
    // 400.
    test('a sync without the folder syncs the tasks and says why', () async {
      Future<String> lookup(NextcloudAccount account) async =>
          throw ArgumentError('Illegal percent encoding in URI');
      var setUp = lookup;
      final db = TaskDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final accounts = AccountController(setUpFolder: (a) => setUp(a))
        ..account = fresh;
      final sync = SyncController.forPersistence(
        accounts: accounts,
        persistence: await TaskPersistence.open(db),
      );
      addTearDown(sync.dispose);

      await sync.syncNow();
      expect(sync.status, SyncStatus.idle);
      expect(accounts.account?.folder, isNull);
      expect(accounts.folderProblem, AppFolderProblem.failed);
      expect(missesAppFolder(sync), isTrue);

      setUp = setUpAppFolder;
      await sync.syncNow();
      expect(accounts.account?.folder, 'Tasks');
      expect(accounts.folderProblem, isNull);
      expect(missesAppFolder(sync), isFalse);
    });

    test('an account with its folder is not set up again', () async {
      var calls = 0;
      final account = await withAppFolder(server.account, (_) async {
        calls++;
        return 'Tasks (9)';
      });
      expect(account.folder, 'Tasks');
      expect(calls, 0);
    });
  });

  group('the note in the app folder', () {
    late FakeCalDav server;
    setUp(() async => server = await FakeCalDav.start());
    tearDown(() => server.close());

    test('goes in once, in every language', () async {
      server.files['Tasks/'] = const [];
      await ensureAppFolderReadme(server.account);
      final text = server.fileText('Tasks/$appFolderReadme')!;
      expect(text, contains('Dieser Ordner gehört zur App'));
      expect(text, contains('This folder belongs to the app'));
      // Not asked again in this run of the app.
      final before = server.requests.length;
      await ensureAppFolderReadme(server.account);
      expect(server.requests.length, before);
    });

    test('one there already stays as it is', () async {
      server.files['Tasks/'] = const [];
      server.putFile('Tasks/$appFolderReadme', 'my own notes');
      await ensureAppFolderReadme(server.account);
      expect(server.fileText('Tasks/$appFolderReadme'), 'my own notes');
    });

    test('nothing without an app folder, and no failure offline', () async {
      await ensureAppFolderReadme(server.account.withFolder(null));
      expect(server.requests, isEmpty);
      // The folder is missing, so the server refuses: tried again later.
      await ensureAppFolderReadme(server.account.withFolder('Gone'));
      expect(server.fileText('Gone/$appFolderReadme'), isNull);
    });
  });

  group('files on this device', () {
    final sep = Platform.pathSeparator;
    final base = '${Directory.systemTemp.path}${sep}tasks${sep}pending';

    test('only below the app\'s own folders count as its', () {
      expect(isInside('$base${sep}abc${sep}a.pdf', base), isTrue);
      expect(isInside(base, base), isFalse);
      expect(isInside('$base-other${sep}a.pdf', base), isFalse);
      expect(isInside('$base$sep..$sep..${sep}a.pdf', base), isFalse);
      expect(isInside(Directory.systemTemp.path, base), isFalse);
    });
  });
}
