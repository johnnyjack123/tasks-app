/// Core task model, shaped after iCalendar VTODO (RFC 5545) so that the
/// CalDAV mapping is a field-by-field translation.
library;

import 'dart:math';

import 'package:flutter/foundation.dart';

import 'attachment.dart';
import 'recurrence.dart';
import 'task_location.dart';

export 'attachment.dart';
export 'recurrence.dart';
export 'task_location.dart';
export 'task_order.dart';

/// Colour of a list. Stored as a name so it survives palette changes.
enum ListColor {
  red,
  orange,
  yellow,
  green,
  mint,
  teal,
  cyan,
  blue,
  indigo,
  purple,
  pink,
  brown,
  graphite,
}

enum ListIcon {
  list,
  house,
  briefcase,
  cart,
  airplane,
  lightbulb,
  book,
  gift,
  heart,
  star,
}

/// Virtual lists computed from all tasks.
enum SmartList { today, scheduled, all, flagged }

/// Gap between neighbouring sort orders.
///
/// Gaps let a moved item take the midpoint between its new neighbours, so a
/// drag and drop usually rewrites one task instead of renumbering (and
/// re-uploading) the whole list.
const int sortOrderStep = 1024;

const Object _unset = Object();

/// A wall-clock time of day, for due dates that have one.
@immutable
class DayTime implements Comparable<DayTime> {
  const DayTime(this.hour, this.minute)
    : assert(hour >= 0 && hour < 24),
      assert(minute >= 0 && minute < 60);

  /// [minutes] after midnight, wrapped into one day.
  factory DayTime.fromMinutes(int minutes) {
    final wrapped = minutes % (24 * 60);
    return DayTime(wrapped ~/ 60, wrapped % 60);
  }

  final int hour;
  final int minute;

  int get minutes => hour * 60 + minute;

  /// This time on the local calendar day of [date].
  DateTime on(DateTime date) =>
      DateTime(date.year, date.month, date.day, hour, minute);

  @override
  int compareTo(DayTime other) => minutes.compareTo(other.minutes);

  @override
  bool operator ==(Object other) =>
      other is DayTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => minutes;

  @override
  String toString() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

/// A task list; maps to one CalDAV calendar collection.
@immutable
class TaskList {
  const TaskList({
    required this.id,
    required this.name,
    required this.color,
    required this.icon,
    required this.sortOrder,
  });

  final String id;
  final String name;
  final ListColor color;
  final ListIcon icon;
  final int sortOrder;

  TaskList copyWith({
    String? name,
    ListColor? color,
    ListIcon? icon,
    int? sortOrder,
  }) {
    return TaskList(
      id: id,
      name: name ?? this.name,
      color: color ?? this.color,
      icon: icon ?? this.icon,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TaskList &&
      other.id == id &&
      other.name == name &&
      other.color == color &&
      other.icon == icon &&
      other.sortOrder == sortOrder;

  @override
  int get hashCode => Object.hash(id, name, color, icon, sortOrder);
}

/// A single task; maps to one VTODO resource.
@immutable
class Task {
  const Task({
    required this.id,
    required this.listId,
    required this.title,
    required this.sortOrder,
    this.parentId,
    this.notes = '',
    this.dueDate,
    this.dueTime,
    this.priority = 0,
    this.completedAt,
    this.attachments = const [],
    this.location,
    this.recurrence,
    this.hiddenUntilDue = false,
  }) : assert(dueTime == null || dueDate != null);

  /// Becomes the iCalendar UID, so it is generated on the client and never
  /// changes, even when the task moves to another list.
  final String id;
  final String listId;

  /// Parent task for subtasks (`RELATED-TO;RELTYPE=PARENT`).
  final String? parentId;
  final String title;
  final String notes;

  /// Local calendar date without time (`DUE;VALUE=DATE`).
  final DateTime? dueDate;

  /// Time of day on [dueDate], if the task is due at a set time; then the
  /// app reminds of it at that time.
  final DayTime? dueTime;

  /// The moment the task is due, for tasks with a [dueTime].
  DateTime? get dueAt {
    final date = dueDate, time = dueTime;
    return date == null || time == null ? null : time.on(date);
  }

  /// RFC 5545 PRIORITY: 0 undefined, 1 highest … 9 lowest.
  final int priority;
  final DateTime? completedAt;

  /// Manual order among siblings (`X-APPLE-SORT-ORDER`).
  final int sortOrder;

  /// Files that belong to the task, in the order they were added.
  final List<Attachment> attachments;

  /// Where the task reminds, besides or instead of its due time.
  final TaskLocation? location;

  /// How the task repeats (`RRULE`), from its [dueDate]; ignored without
  /// one.
  final Recurrence? recurrence;

  /// Whether ticking the task off moves it on to a next date.
  bool get repeats => recurrence != null && dueDate != null;

  /// Set when ticking off a repeating task moved it on: it then stays out
  /// of sight until its next [dueDate], as Google Tasks does, instead of
  /// waiting in the list with a date far ahead. Stored with the due date
  /// (`X-TASKS-HIDDEN-UNTIL-DUE`), so every device hides it alike.
  final bool hiddenUntilDue;

  /// Whether the task is out of sight on [today], see [hiddenUntilDue].
  bool waitsOn(DateTime today) {
    final due = dueDate;
    return hiddenUntilDue && due != null && due.isAfter(today);
  }

  bool get isCompleted => completedAt != null;

  /// Flagged means high priority (1–4), which is what Nextcloud Tasks shows
  /// as a star, so the flag round-trips with other CalDAV clients.
  bool get flagged => priority >= 1 && priority <= 4;

  /// Nullable fields use a sentinel default so `null` can clear them.
  Task copyWith({
    String? listId,
    Object? parentId = _unset,
    String? title,
    String? notes,
    Object? dueDate = _unset,
    Object? dueTime = _unset,
    int? priority,
    Object? completedAt = _unset,
    int? sortOrder,
    List<Attachment>? attachments,
    Object? location = _unset,
    Object? recurrence = _unset,
    bool? hiddenUntilDue,
  }) {
    final date = identical(dueDate, _unset)
        ? this.dueDate
        : dueDate as DateTime?;
    return Task(
      id: id,
      listId: listId ?? this.listId,
      parentId: identical(parentId, _unset)
          ? this.parentId
          : parentId as String?,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      dueDate: date,
      // A time without a date means nothing; clearing the date clears it.
      dueTime: date == null
          ? null
          : identical(dueTime, _unset)
          ? this.dueTime
          : dueTime as DayTime?,
      priority: priority ?? this.priority,
      completedAt: identical(completedAt, _unset)
          ? this.completedAt
          : completedAt as DateTime?,
      sortOrder: sortOrder ?? this.sortOrder,
      attachments: attachments ?? this.attachments,
      location: identical(location, _unset)
          ? this.location
          : location as TaskLocation?,
      recurrence: identical(recurrence, _unset)
          ? this.recurrence
          : recurrence as Recurrence?,
      hiddenUntilDue: hiddenUntilDue ?? this.hiddenUntilDue,
    );
  }

  /// Sets or clears the flag while keeping a more specific priority that
  /// another client may have set.
  Task withFlag(bool flag) {
    if (flag == flagged) return this;
    return copyWith(priority: flag ? 1 : 0);
  }

  @override
  bool operator ==(Object other) =>
      other is Task &&
      other.id == id &&
      other.listId == listId &&
      other.parentId == parentId &&
      other.title == title &&
      other.notes == notes &&
      other.dueDate == dueDate &&
      other.dueTime == dueTime &&
      other.priority == priority &&
      other.completedAt == completedAt &&
      other.sortOrder == sortOrder &&
      listEquals(other.attachments, attachments) &&
      other.location == location &&
      other.recurrence == recurrence &&
      other.hiddenUntilDue == hiddenUntilDue;

  @override
  int get hashCode => Object.hash(
    id,
    listId,
    parentId,
    title,
    notes,
    dueDate,
    dueTime,
    priority,
    completedAt,
    sortOrder,
    Object.hashAll(attachments),
    location,
    recurrence,
    hiddenUntilDue,
  );
}

/// [value] without its microseconds, as the database keeps times.
DateTime truncateToMilliseconds(DateTime value) =>
    value.subtract(Duration(microseconds: value.microsecond));

/// Strips the time of day, keeping the local calendar date.
DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

/// Whole calendar days from [from] to [to].
///
/// Computed in UTC because local midnights are 23 or 25 hours apart across a
/// daylight-saving switch, which would make `Duration.inDays` off by one.
int calendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

final Random _random = Random.secure();

/// A random RFC 4122 version 4 UUID.
String newUid() {
  final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// Sort order for an item inserted between [before] and [after] (either may
/// be null at the ends). Returns null when there is no integer gap left and
/// the siblings must be renumbered first.
int? sortOrderBetween(int? before, int? after) {
  if (before == null && after == null) return 0;
  if (before == null) return after! - sortOrderStep;
  if (after == null) return before + sortOrderStep;
  if (after - before < 2) return null;
  return before + (after - before) ~/ 2;
}
