import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter_test/flutter_test.dart';
import 'package:fsguard/fsguard.dart' show FsGuardError;
import 'package:todo_app/features/attachments/attachment_service.dart';
import 'package:todo_app/features/attachments/nextcloud_files.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/platform/app_files.dart';

import '../../helpers/fake_caldav.dart';

void main() {
  const list = TaskList(
    id: 'l',
    name: 'Home',
    color: ListColor.blue,
    icon: ListIcon.house,
    sortOrder: 0,
  );
  late Directory temp;
  late FakeCalDav server;
  late TaskStore store;
  late AttachmentService service;
  late AppFiles files;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('attachments_test');
    server = await FakeCalDav.start();
    store = TaskStore(
      lists: const [list],
      tasks: const [
        Task(
          id: 'task-1234-5678',
          listId: 'l',
          title: 'Tax: 2026',
          sortOrder: 0,
        ),
      ],
      clock: () => DateTime(2026, 12, 10),
    );
    files = AppFiles(AppFileRoots('${temp.path}/data'));
    service = AttachmentService(
      store: store,
      files: files,
      accounts: AccountController(account: server.account),
    );
  });

  tearDown(() async {
    files.close();
    await server.close();
    await temp.delete(recursive: true);
  });

  Future<File> fileNamed(String name, String text) async =>
      File('${temp.path}/$name')..writeAsStringSync(text);

  Task task() => store.taskById('task-1234-5678')!;

  test('a dropped file is copied and waits for the next sync', () async {
    final original = await fileNamed('receipt.pdf', 'pdf bytes');
    await service.addFiles(task().id, [original.path, '${temp.path}/gone.txt']);

    final [attachment] = task().attachments;
    expect(attachment.name, 'receipt.pdf');
    expect(attachment.mimeType, 'application/pdf');
    expect(attachment.size, 9);
    expect(attachment.isUploaded, isFalse);
    // A copy: the original may be moved or deleted.
    expect(attachment.pendingPath, isNot(original.path));
    await original.delete();
    expect(File(attachment.pendingPath!).readAsStringSync(), 'pdf bytes');
  });

  test('a file whose name the copy cannot carry is attached all the same, '
      'and one that cannot be read is named', () async {
    // 100 characters Windows takes, but 300 bytes in UTF-8, beyond what
    // fsguard allows anywhere.
    final name = '${'文' * 100}.pdf';
    final original = await fileNamed(name, 'pdf bytes');
    // Locked by another program: Windows refuses to read it.
    final locked = await fileNamed('locked.txt', 'text');
    final lock = locked.openSync(mode: FileMode.append)
      ..lockSync(FileLock.exclusive);
    addTearDown(lock.closeSync);
    final folder = Directory('${temp.path}/folder')..createSync();

    await expectLater(
      service.addFiles(task().id, [original.path, locked.path, folder.path]),
      throwsA(
        isA<AttachmentsNotAdded>().having((e) => e.names, 'names', [
          'locked.txt',
        ]),
      ),
    );
    // The others are attached; a folder is no file to attach.
    final [attachment] = task().attachments;
    expect(attachment.name, name);
    expect(File(attachment.pendingPath!).readAsStringSync(), 'pdf bytes');
    // The failed copy left no folder behind.
    final pending = Directory('${temp.path}/data/attachments/pending');
    expect(pending.listSync(), hasLength(1));
  }, testOn: 'windows');

  test('uploads into a folder per task, keeping existing files', () async {
    server.files['Tasks/'] = const [];
    server.files['Tasks/Tax 2026 (task1234)/'] = const [];
    server.files['Tasks/Tax 2026 (task1234)/photo.jpg'] = utf8.encode('older');
    await service.addFiles(task().id, [
      (await fileNamed('photo.jpg', 'new photo')).path,
    ]);

    final remote = NextcloudFiles(server.account);
    await service.uploadPending(remote);
    remote.close();

    final [attachment] = task().attachments;
    expect(attachment.isUploaded, isTrue);
    expect(attachment.pendingPath, isNull);
    expect(
      Uri.decodeFull(attachment.url!.path),
      '${FakeCalDav.filesHome}Tasks/Tax 2026 (task1234)/photo (2).jpg',
    );
    expect(
      utf8.decode(server.files['Tasks/Tax 2026 (task1234)/photo (2).jpg']!),
      'new photo',
    );
    expect(
      utf8.decode(server.files['Tasks/Tax 2026 (task1234)/photo.jpg']!),
      'older',
    );
    // The uploaded bytes stay as this device's copy: no download needed.
    expect(
      File(service.localPathNow(attachment)!).readAsStringSync(),
      'new photo',
    );
  });

  test(
    'downloads a file from another device once, then reads the cache',
    () async {
      server.files['Tasks/'] = const [];
      server.files['Tasks/notes.txt'] = utf8.encode('from the phone');
      final url = NextcloudFiles(server.account).urlOf('Tasks/notes.txt');
      store.updateTask(
        task().id,
        attachments: [Attachment(name: 'notes.txt', url: url)],
      );
      final [attachment] = task().attachments;
      expect(service.localPathNow(attachment), isNull);
      expect(service.canDownload(attachment), isTrue);

      final path = await service.localPath(attachment);
      expect(File(path).readAsStringSync(), 'from the phone');
      server.requests.clear();
      await service.localPath(attachment);
      expect(server.requests, isEmpty);
    },
  );

  test('a name from elsewhere never leads out of the cache', () async {
    server.files['Tasks/'] = const [];
    server.files['Tasks/x.txt'] = utf8.encode('text');
    final url = NextcloudFiles(server.account).urlOf('Tasks/x.txt');
    final cache = Directory(files.roots.attachments).absolute.path;
    for (final name in [r'..\..\..\Startup\x.bat', '../../x.sh', '..']) {
      store.updateTask(
        task().id,
        attachments: [Attachment(name: name, url: url)],
      );
      final file = File(await service.localPath(task().attachments.single));
      expect(file.absolute.path, startsWith(cache), reason: name);
      expect(file.readAsStringSync(), 'text');
      await service.forgetCached(url);
    }
    expect(File('${temp.path}/x.sh').existsSync(), isFalse);
  });

  test(
    'every downloaded file is marked as from the internet, as browsers do',
    () async {
      server.files['Tasks/'] = const [];
      server.files['Tasks/run.bat'] = utf8.encode('echo hi');
      server.files['Tasks/notes.txt'] = utf8.encode('text');
      final remote = NextcloudFiles(server.account);
      final script = Attachment(
        name: 'run.bat',
        url: remote.urlOf('Tasks/run.bat'),
      );
      final text = Attachment(
        name: 'notes.txt',
        url: remote.urlOf('Tasks/notes.txt'),
      );
      remote.close();
      store.updateTask(task().id, attachments: [script, text]);

      final bat = File(await service.localPath(script));
      final txt = File(await service.localPath(text));
      String? zone(File file) {
        final stream = File('${file.path}:Zone.Identifier');
        return stream.existsSync() ? stream.readAsStringSync() : null;
      }

      expect(zone(bat), contains('ZoneId=3'));
      expect(zone(txt), contains('ZoneId=3'));
    },
    skip: !Platform.isWindows,
  );

  test('a dropped file from the internet stays marked', () async {
    final original = await fileNamed('invoice.docm', 'macros');
    File(
      '${original.path}:Zone.Identifier',
    ).writeAsStringSync('[ZoneTransfer]\r\nZoneId=3\r\n');
    await service.addFiles(task().id, [original.path]);
    final copy = task().attachments.single.pendingPath!;
    expect(
      File('$copy:Zone.Identifier').readAsStringSync(),
      contains('ZoneId=3'),
    );
  }, skip: !Platform.isWindows);

  test('links to other servers are not fetched with the password', () async {
    final foreign = Attachment(
      name: 'x.pdf',
      url: Uri.parse('https://elsewhere.example/x.pdf'),
    );
    expect(service.canDownload(foreign), isFalse);
    await expectLater(service.localPath(foreign), throwsStateError);
  });

  test('an uploaded copy goes once its link is stored; copies no task links '
      'to go a week later', () async {
    server.files['Tasks/'] = const [];
    var now = DateTime.now();
    String? pending;
    bool? copyThereWhenStored;
    final service = AttachmentService(
      store: store,
      files: files,
      accounts: AccountController(account: server.account),
      stored: () async => copyThereWhenStored = File(pending!).existsSync(),
      clock: () => now,
    );
    final remote = NextcloudFiles(server.account);
    addTearDown(remote.close);

    // The copy of a file whose task let go of it before it went up.
    await service.addFiles(task().id, [
      (await fileNamed('old.txt', 'old')).path,
    ]);
    final orphan = File(task().attachments.single.pendingPath!).parent;
    store.updateTask(task().id, attachments: const []);
    await service.uploadPending(remote);
    expect(orphan.existsSync(), isTrue);

    now = now.add(const Duration(days: 8));
    await service.addFiles(task().id, [
      (await fileNamed('new.txt', 'new')).path,
    ]);
    pending = task().attachments.single.pendingPath;
    await service.uploadPending(remote);

    expect(orphan.existsSync(), isFalse);
    expect(task().attachments.single.isUploaded, isTrue);
    expect(copyThereWhenStored, isTrue);
    expect(File(pending!).existsSync(), isFalse);
  });

  test('past the time a run has, the file under way is given up and the '
      'others wait', () async {
    // Takes what is sent, but never answers an upload.
    final slow = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => slow.close(force: true));
    final puts = <String>[];
    slow.listen((request) async {
      await request.drain<void>();
      if (request.method == 'PUT') {
        puts.add(request.uri.pathSegments.last);
        return;
      }
      request.response.statusCode = 405;
      await request.response.close();
    });
    await service.addFiles(task().id, [
      (await fileNamed('a.txt', 'a')).path,
      (await fileNamed('b.txt', 'b')).path,
    ]);

    final watch = Stopwatch()..start();
    await service.uploadPendingFor(
      NextcloudAccount(
        server: Uri.parse('http://127.0.0.1:${slow.port}'),
        user: 'anna',
        password: 'x',
        folder: 'Tasks',
      ),
      within: const Duration(milliseconds: 300),
    );

    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    expect(puts, ['a.txt']);
    expect(task().attachments.map((a) => a.isUploaded), [false, false]);
  });

  test('removing a file not uploaded yet deletes its copy', () async {
    await service.addFiles(task().id, [
      (await fileNamed('draft.txt', 'draft')).path,
    ]);
    final copy = File(task().attachments.single.pendingPath!);
    await service.remove(task().id, task().attachments.single);
    expect(copy.existsSync(), isFalse);
    expect(copy.parent.existsSync(), isFalse);
    expect(File('${temp.path}/draft.txt').existsSync(), isTrue);
  });

  test(
    'a copy outside the app\'s folder is neither read nor deleted',
    () async {
      // A path in a task names any file, from a backup of another device,
      // say; only the app's own copies are uploaded or cleaned up.
      final elsewhere = await fileNamed('private.txt', 'not for upload');
      store.updateTask(
        task().id,
        attachments: [
          Attachment(name: 'private.txt', pendingPath: elsewhere.path),
        ],
      );
      expect(service.localPathNow(task().attachments.single), isNull);
      await expectLater(
        service.localPath(task().attachments.single),
        throwsStateError,
      );
      // Nor the app's database, which its guard may read.
      final database = Attachment(
        name: 'tasks.sqlite',
        pendingPath: files.roots.database,
      );
      File(files.roots.database)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('the database');
      expect(service.localPathNow(database), isNull);
      await expectLater(service.localPath(database), throwsStateError);
      server.files['Tasks/'] = const [];
      final remote = NextcloudFiles(server.account);
      await service.uploadPending(remote);
      remote.close();
      expect(task().attachments, isEmpty);
      expect(elsewhere.readAsStringSync(), 'not for upload');
      expect(server.files.keys, isNot(contains(endsWith('private.txt'))));
    },
  );

  test(
    'a file the guard cannot check waits, and the tasks still sync',
    () async {
      // The app's folder below a file: no guard can be built for it.
      final blocked = await fileNamed('blocked', '');
      final broken = AppFiles(AppFileRoots('${blocked.path}/data'));
      final pending = '${broken.roots.attachments}/pending/x/a.txt';
      store.updateTask(
        task().id,
        attachments: [Attachment(name: 'a.txt', pendingPath: pending)],
      );
      final reported = <Object>[];
      final onError = FlutterError.onError;
      FlutterError.onError = (details) => reported.add(details.exception);
      addTearDown(() => FlutterError.onError = onError);
      server.files['Tasks/'] = const [];

      await AttachmentService(
        store: store,
        files: broken,
      ).uploadPendingFor(server.account.withFolder('Tasks'));
      expect(task().attachments.single.pendingPath, pending);
      expect(reported.single, isA<FsGuardError>());
    },
  );

  test('removing an attachment leaves the file in Nextcloud', () async {
    server.files['Tasks/'] = const [];
    server.files['Tasks/keep.txt'] = utf8.encode('keep');
    final url = NextcloudFiles(server.account).urlOf('Tasks/keep.txt');
    store.updateTask(
      task().id,
      attachments: [Attachment(name: 'keep.txt', url: url)],
    );
    await service.remove(task().id, task().attachments.single);
    expect(task().attachments, isEmpty);
    expect(server.files, contains('Tasks/keep.txt'));
  });

  test('folder names are safe and unique per task', () {
    expect(
      remoteFolderOf(
        const Task(
          id: 'abcdef12-3456',
          listId: 'l',
          title: 'a/b: c?',
          sortOrder: 0,
        ),
      ),
      'a b c (abcdef12)',
    );
    expect(
      remoteFolderOf(
        const Task(id: 'abc', listId: 'l', title: '   ', sortOrder: 0),
      ),
      'abc',
    );
  });
}
