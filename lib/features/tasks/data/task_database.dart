import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../../platform/app_files.dart';

part 'task_database.g.dart';

/// Fields whose local edits have not reached the server yet, as bits of the
/// `dirty_fields` columns.
///
/// Tracking edits per field lets the sync merge a conflicting server version
/// field by field instead of letting one side win wholesale.
enum SyncField {
  title,
  notes,
  dueDate,
  priority,
  completed,
  parent,
  sortOrder,
  list,
  name,
  color,
  icon,
  // Appended: the mask is stored, so existing bits keep their meaning.
  attachments,
  location,
  recurrence;

  int get bit => 1 << index;

  static int maskOf(Iterable<SyncField> fields) =>
      fields.fold(0, (mask, field) => mask | field.bit);

  static Set<SyncField> fromMask(int mask) => {
    for (final field in values)
      if (mask & field.bit != 0) field,
  };
}

/// Task lists; one per CalDAV calendar collection once synced.
@DataClassName('ListRecord')
class ListRecords extends Table {
  @override
  String get tableName => 'lists';

  TextColumn get id => text()();
  TextColumn get name => text()();

  /// [ListColor] name.
  TextColumn get color => text()();

  /// [ListIcon] name.
  TextColumn get icon => text()();
  IntColumn get sortOrder => integer()();

  /// Collection URL on the server; null for lists that were never synced.
  TextColumn get remoteHref => text().nullable()();

  /// RFC 6578 sync token of the last successful pull.
  TextColumn get syncToken => text().nullable()();

  /// Bitmask of [SyncField]s edited since the last sync.
  IntColumn get dirtyFields => integer().withDefault(const Constant(0))();

  /// Tombstone: deleted locally, delete on the server at the next sync.
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Tasks; one VTODO resource each once synced.
@DataClassName('TaskRecord')
class TaskRecords extends Table {
  @override
  String get tableName => 'tasks';

  /// iCalendar UID.
  TextColumn get id => text()();
  TextColumn get listId => text()();
  TextColumn get parentId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// Date only, `YYYY-MM-DD`; maps to `DUE;VALUE=DATE`.
  TextColumn get dueDate => text().nullable()();

  /// Minutes after local midnight on [dueDate], for tasks due at a set
  /// time; then `DUE` is a date-time.
  IntColumn get dueTime => integer().nullable()();

  /// iCalendar PRIORITY, 0 (undefined) to 9.
  IntColumn get priority => integer().withDefault(const Constant(0))();

  /// Milliseconds since the epoch, UTC.
  IntColumn get completedAt => integer().nullable()();
  IntColumn get sortOrder => integer()();

  /// Milliseconds since the epoch, UTC; for CREATED and LAST-MODIFIED.
  IntColumn get createdAt => integer()();
  IntColumn get modifiedAt => integer()();

  /// Resource URL on the server; null until the task was first uploaded.
  TextColumn get href => text().nullable()();
  TextColumn get etag => text().nullable()();

  /// The iCalendar text last agreed with the server: the common ancestor
  /// for three-way merges, and the source of properties this app does not
  /// edit (alarms, categories, …) so they survive a round trip.
  TextColumn get baseIcs => text().nullable()();

  /// Bitmask of [SyncField]s edited since the last sync.
  IntColumn get dirtyFields => integer().withDefault(const Constant(0))();

  /// Tombstone: deleted locally, delete on the server at the next sync.
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  /// JSON list of `Attachment`s; null for none.
  TextColumn get attachments => text().nullable()();

  /// JSON `TaskLocation` of a location reminder.
  TextColumn get location => text().nullable()();

  /// RRULE value of a repeating task.
  TextColumn get recurrence => text().nullable()();

  /// A repeating task that a tick moved on, out of sight until it is due.
  BoolColumn get hiddenUntilDue =>
      boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// App preferences as key/value pairs; see `AppSettingsStore`.
@DataClassName('SettingRecord')
class SettingRecords extends Table {
  @override
  String get tableName => 'settings';

  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(tables: [ListRecords, TaskRecords, SettingRecords])
class TaskDatabase extends _$TaskDatabase {
  TaskDatabase(super.executor);

  /// Opens the database file in the app's support directory
  /// (`%APPDATA%` on Windows), not in the user's Documents, once the app's
  /// file guard allows it there.
  factory TaskDatabase.open() => TaskDatabase(
    driftDatabase(
      name: 'tasks',
      native: const DriftNativeOptions(databasePath: AppFiles.databasePath),
    ),
  );

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // v2 adds the settings table, v3 due times, v4 attachments and
      // location reminders, v5 repeats, v6 repeating tasks hidden until
      // their next date.
      if (from < 2) await m.createTable(settingRecords);
      if (from < 3) await _addMissing(m, [taskRecords.dueTime]);
      if (from < 4) {
        await _addMissing(m, [taskRecords.attachments, taskRecords.location]);
      }
      if (from < 5) await _addMissing(m, [taskRecords.recurrence]);
      if (from < 6) await _addMissing(m, [taskRecords.hiddenUntilDue]);
    },
    beforeOpen: (details) async {
      // Write-ahead logging keeps the frequent small writes (every
      // keystroke in the notes) cheap and readers unblocked.
      await customStatement('PRAGMA journal_mode = WAL');
      // With WAL, NORMAL syncs to disk at checkpoints instead of on every
      // commit. It cannot corrupt the database; a power cut (not an app
      // crash) may lose the last moments' edits.
      await customStatement('PRAGMA synchronous = NORMAL');
    },
  );

  /// Adds the task [columns] the table lacks. An older app opening a newer
  /// database (the scheduled background sync of a previous install) sets
  /// the version back without dropping columns; adding them again would
  /// fail.
  Future<void> _addMissing(
    Migrator m,
    List<GeneratedColumn<Object>> columns,
  ) async {
    final existing = {
      for (final row in await customSelect('PRAGMA table_info(tasks)').get())
        row.read<String>('name'),
    };
    for (final column in columns) {
      if (!existing.contains(column.name)) {
        await m.addColumn(taskRecords, column);
      }
    }
  }
}
