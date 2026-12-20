import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/attachments/attachment_cleanup.dart';
import 'package:todo_app/features/attachments/nextcloud_files.dart';
import 'package:todo_app/features/sync/dav_client.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

import '../../helpers/fake_caldav.dart';

void main() {
  const list = TaskList(
    id: 'l',
    name: 'Home',
    color: ListColor.blue,
    icon: ListIcon.house,
    sortOrder: 0,
  );
  const id = 'task-1234-5678';
  const folder = 'Tasks/Tax 2026 (task1234)/';
  const receipt = '${folder}receipt.pdf';
  const photo = '${folder}photo.jpg';
  late FakeCalDav server;
  late NextcloudFiles files;
  late TaskStore store;
  late DateTime now;
  String? state;
  late List<Uri> forgotten;
  late AttachmentCleanup cleanup;

  Attachment linkTo(String path) =>
      Attachment(name: path.split('/').last, url: files.urlOf(path));

  Task task(String taskId, List<String> paths) => Task(
    id: taskId,
    listId: 'l',
    title: 'Tax 2026',
    sortOrder: 0,
    attachments: [for (final path in paths) linkTo(path)],
  );

  void put(String path) {
    final parts = path.split('/');
    for (var i = 1; i < parts.length; i++) {
      server.files.putIfAbsent('${parts.take(i).join('/')}/', () => const []);
    }
    server.putFile(path, path);
  }

  Iterable<String> deletes() =>
      server.requests.where((r) => r.startsWith('DELETE'));

  setUp(() async {
    server = await FakeCalDav.start();
    files = NextcloudFiles(server.account);
    put(receipt);
    put(photo);
    store = TaskStore(
      lists: const [list],
      tasks: [
        task(id, [receipt, photo]),
      ],
      clock: () => DateTime(2026, 12, 10),
    );
    now = DateTime(2026, 12, 10, 9);
    state = null;
    forgotten = [];
    cleanup = AttachmentCleanup(
      store: store,
      loadState: () async => state,
      saveState: (saved) async => state = saved,
      forgetCached: (url) async => forgotten.add(url),
      clock: () => now,
    );
  });

  tearDown(() async {
    files.close();
    await server.close();
  });

  test("a deleted task's files go 14 days later, with their folder", () async {
    await cleanup.run(files);
    store.deleteTask(id);
    await cleanup.run(files);

    now = now.add(const Duration(days: 13, hours: 23));
    await cleanup.run(files);
    expect(server.fileText(receipt), receipt);
    expect(deletes(), isEmpty);

    now = now.add(const Duration(hours: 1));
    await cleanup.run(files);
    expect(server.files.keys.where((p) => p.startsWith(folder)), isEmpty);
    expect(server.files.keys, contains('Tasks/'));
    expect(
      forgotten,
      unorderedEquals([files.urlOf(receipt), files.urlOf(photo)]),
    );

    // Done: nothing is tried twice.
    server.requests.clear();
    now = now.add(const Duration(days: 30));
    await cleanup.run(files);
    expect(server.requests, isEmpty);
  });

  test('a task that comes back within the 14 days keeps its files', () async {
    await cleanup.run(files);
    final removed = store.deleteTask(id);
    await cleanup.run(files);

    now = now.add(const Duration(days: 10));
    store.restoreTasks(removed);
    await cleanup.run(files);
    now = now.add(const Duration(days: 10));
    await cleanup.run(files);

    expect(server.fileText(receipt), receipt);
    expect(server.fileText(photo), photo);
    expect(deletes(), isEmpty);
  });

  test('a removed attachment goes alone; its folder stays', () async {
    await cleanup.run(files);
    store.updateTask(id, attachments: [linkTo(photo)]);
    await cleanup.run(files);

    now = now.add(const Duration(days: 14));
    await cleanup.run(files);
    expect(server.files.containsKey(receipt), isFalse);
    expect(server.fileText(photo), photo);
    expect(server.files.containsKey(folder), isTrue);
  });

  test('a folder holding a file put there by hand stays', () async {
    put('${folder}notes.txt');
    await cleanup.run(files);
    store.deleteTask(id);
    await cleanup.run(files);

    now = now.add(const Duration(days: 14));
    await cleanup.run(files);
    expect(server.files.containsKey(receipt), isFalse);
    expect(server.fileText('${folder}notes.txt'), '${folder}notes.txt');
    expect(server.files.containsKey(folder), isTrue);
  });

  test('a file another task still links to stays', () async {
    final copy = store.addTask(listId: 'l', title: 'Done copy');
    store.updateTask(copy.id, attachments: [linkTo(receipt)]);
    await cleanup.run(files);
    store.deleteTask(id);
    await cleanup.run(files);

    now = now.add(const Duration(days: 14));
    await cleanup.run(files);
    expect(server.fileText(receipt), receipt);
    expect(server.files.containsKey(photo), isFalse);
  });

  test('never deletes a file the app did not upload', () async {
    const others = [
      'Documents/contract.pdf',
      'Tasks/data/settings.json',
      'Tasks/Receipts/scan.pdf',
      'Tasks/loose.pdf',
    ];
    others.forEach(put);
    final elsewhere = [
      Uri.parse(
        'https://other.example/remote.php/dav/files/anna/Tasks/A (abcd1234)/a.pdf',
      ),
      // Another user whose name starts alike.
      files
          .urlOf('')
          .replace(
            path: '${files.urlOf('').path}belle/Tasks/A (abcd1234)/a.pdf',
          ),
    ];
    store.updateTask(
      id,
      attachments: [
        for (final path in others) linkTo(path),
        for (final url in elsewhere) Attachment(name: 'a.pdf', url: url),
      ],
    );
    await cleanup.run(files);
    store.deleteTask(id);
    await cleanup.run(files);

    now = now.add(const Duration(days: 30));
    await cleanup.run(files);
    for (final path in others) {
      expect(server.fileText(path), path);
    }
    expect(deletes(), isEmpty);
  });

  test('files of tasks deleted before the first run stay', () async {
    put('Tasks/Old (abcd1234)/old.pdf');
    store.deleteTask(id);
    await cleanup.run(files);

    now = now.add(const Duration(days: 30));
    await cleanup.run(files);
    expect(server.fileText('Tasks/Old (abcd1234)/old.pdf'), isNotNull);
    expect(server.fileText(receipt), receipt);
    expect(deletes(), isEmpty);
  });

  test('a refused sign-in ends the run; the next one goes on', () async {
    await cleanup.run(files);
    store.deleteTask(id);
    await cleanup.run(files);

    now = now.add(const Duration(days: 14));
    final account = server.account;
    final refused = NextcloudFiles(
      NextcloudAccount(
        server: account.server,
        user: account.user,
        password: 'changed',
        folder: account.folder,
      ),
    );
    await expectLater(
      cleanup.run(refused),
      throwsA(
        isA<DavException>().having(
          (e) => e.failure,
          'failure',
          SyncFailure.unauthorized,
        ),
      ),
    );
    refused.close();
    expect(server.fileText(receipt), receipt);

    await cleanup.run(files);
    expect(server.files.keys.where((p) => p.startsWith(folder)), isEmpty);
  });
}
