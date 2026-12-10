import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/features/sync/merge.dart';
import 'package:todo_app/features/tasks/data/task_database.dart';
import 'package:todo_app/features/tasks/domain/models.dart';

void main() {
  const base = Task(id: 't', listId: 'l', title: 'Parcel', sortOrder: 0);
  final onServer = Attachment(
    name: 'a.pdf',
    url: Uri.parse('https://cloud.example.com/f/a.pdf'),
  );
  const waiting = Attachment(name: 'b.jpg', pendingPath: r'C:.jpg');

  test('a pull keeps files that still wait for their upload', () {
    final merged = mergeTask(
      remote: base.copyWith(attachments: [onServer]),
      local: base.copyWith(attachments: [waiting]),
      dirty: 0,
    );
    expect(merged.attachments, [onServer, waiting]);
  });

  test('local edits to files and places win', () {
    const place = TaskLocation(title: 'Home', latitude: 1, longitude: 2);
    final merged = mergeTask(
      remote: base.copyWith(attachments: [onServer]),
      local: base.copyWith(attachments: const [], location: place),
      dirty: SyncField.maskOf([SyncField.attachments, SyncField.location]),
    );
    expect(merged.attachments, isEmpty);
    expect(merged.location, place);
  });

  test("the server's place wins when it was not edited here", () {
    const place = TaskLocation(title: 'Work', latitude: 3, longitude: 4);
    final merged = mergeTask(
      remote: base.copyWith(location: place),
      local: base,
      dirty: SyncField.title.bit,
    );
    expect(merged.location, place);
  });
}
