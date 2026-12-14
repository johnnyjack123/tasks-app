/// Repeating tasks: an iCalendar RRULE (RFC 5545 §3.3.10) and the dates it
/// produces.
library;

import 'package:flutter/foundation.dart';

/// The repeats the app offers to pick; other rules come from other apps and
/// are kept as they are.
enum RepeatPreset { daily, weekdays, weekly, biweekly, monthly, yearly }

enum RepeatFrequency { daily, weekly, monthly, yearly }

/// One BYDAY entry: a weekday ([DateTime.monday] … [DateTime.sunday]),
/// for monthly and yearly rules optionally the [ordinal]th of the period
/// (negative counts from the end).
@immutable
class RepeatWeekday {
  const RepeatWeekday(this.weekday, [this.ordinal]);

  final int weekday;
  final int? ordinal;

  @override
  bool operator ==(Object other) =>
      other is RepeatWeekday &&
      other.weekday == weekday &&
      other.ordinal == ordinal;

  @override
  int get hashCode => Object.hash(weekday, ordinal);
}

/// The repeat rule of a task, kept as the RRULE text it was read or made
/// from, so a rule from another app goes back to the server unchanged.
///
/// The task's due date is the rule's start (DTSTART): the app writes both
/// the same, and moves both on when an occurrence is ticked off.
@immutable
class Recurrence {
  Recurrence._(this.rule, this._parts) : _parsed = _Parsed.of(_parts);

  /// Reads an RRULE value such as `FREQ=WEEKLY;BYDAY=MO`; null when it is
  /// empty or names no frequency.
  static Recurrence? tryParse(String? rule) {
    if (rule == null) return null;
    final parts = <(String, String)>[];
    for (final part in rule.trim().split(';')) {
      final eq = part.indexOf('=');
      if (eq <= 0) continue;
      parts.add((
        part.substring(0, eq).trim().toUpperCase(),
        part.substring(eq + 1).trim().toUpperCase(),
      ));
    }
    if (!parts.any((p) => p.$1 == 'FREQ')) return null;
    return Recurrence._(_join(parts), parts);
  }

  factory Recurrence.preset(RepeatPreset preset) => tryParse(switch (preset) {
    RepeatPreset.daily => 'FREQ=DAILY',
    RepeatPreset.weekdays => 'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR',
    RepeatPreset.weekly => 'FREQ=WEEKLY',
    RepeatPreset.biweekly => 'FREQ=WEEKLY;INTERVAL=2',
    RepeatPreset.monthly => 'FREQ=MONTHLY',
    RepeatPreset.yearly => 'FREQ=YEARLY',
  })!;

  /// The RRULE value, without the `RRULE:` name.
  final String rule;
  final List<(String, String)> _parts;
  final _Parsed? _parsed;

  /// Whether the app can work out the dates of this rule. Others (hourly
  /// rules, BYSETPOS, week numbers …) are kept, but ticking such a task off
  /// completes it like any other.
  bool get isSupported => _parsed != null;

  RepeatFrequency? get frequency => _parsed?.frequency;
  int get interval => _parsed?.interval ?? 1;

  /// Only a frequency and an interval: "every 3 weeks".
  bool get isPlain =>
      isSupported &&
      _parts.every((p) => const {'FREQ', 'INTERVAL', 'WKST'}.contains(p.$1));

  /// The preset this rule is, for a task due on [anchor]; null for any
  /// other rule.
  RepeatPreset? presetFor(DateTime anchor) {
    final p = _parsed;
    if (p == null ||
        p.count != null ||
        p.until != null ||
        p.byMonth.isNotEmpty ||
        p.byMonthDay.isNotEmpty) {
      return null;
    }
    final days = p.byDay;
    final onAnchorDay =
        days.isEmpty ||
        days.length == 1 && days.single == RepeatWeekday(anchor.weekday);
    final weekdays = {
      RepeatWeekday(DateTime.monday),
      RepeatWeekday(DateTime.tuesday),
      RepeatWeekday(DateTime.wednesday),
      RepeatWeekday(DateTime.thursday),
      RepeatWeekday(DateTime.friday),
    };
    return switch ((p.frequency, p.interval)) {
      (RepeatFrequency.daily, 1) when days.isEmpty => RepeatPreset.daily,
      (RepeatFrequency.daily, 1) when setEquals(days.toSet(), weekdays) =>
        RepeatPreset.weekdays,
      (RepeatFrequency.weekly, 1) when setEquals(days.toSet(), weekdays) =>
        RepeatPreset.weekdays,
      (RepeatFrequency.weekly, 1) when onAnchorDay => RepeatPreset.weekly,
      (RepeatFrequency.weekly, 2) when onAnchorDay => RepeatPreset.biweekly,
      (RepeatFrequency.monthly, 1) when days.isEmpty => RepeatPreset.monthly,
      (RepeatFrequency.yearly, 1) when days.isEmpty => RepeatPreset.yearly,
      _ => null,
    };
  }

  /// The first date of the series started on [anchor] that is on or after
  /// [date]; for a newly picked rule whose start does not fit it, such as
  /// weekdays from a Saturday.
  DateTime? firstOnOrAfter(DateTime anchor, DateTime date) {
    final start = _day(anchor), from = _day(date);
    for (final day
        in _parsed?.dates(start, includeAnchor: false) ?? const <DateTime>[]) {
      if (!day.isBefore(from)) return day;
    }
    return null;
  }

  /// Ticking off the occurrence due on [anchor] on [today]: the next date
  /// the task is due, and the rule to go on with from there; null when the
  /// series ends here or the rule is not supported.
  ///
  /// The next date is the first one after both the due date and today, so
  /// a daily task ticked off three days late comes back tomorrow instead of
  /// three times for the days missed.
  ({DateTime due, Recurrence rule})? advance(DateTime anchor, DateTime today) {
    final p = _parsed;
    if (p == null) return null;
    final start = _day(anchor);
    final after = start.isAfter(_day(today)) ? start : _day(today);
    var index = 0;
    for (final day in p.dates(start, includeAnchor: true)) {
      // RFC 5545: DTSTART is the first occurrence, also for COUNT.
      if (p.count case final count? when index >= count) return null;
      if (p.until case final until? when day.isAfter(until)) return null;
      if (day.isAfter(after)) {
        final count = p.count;
        return (
          due: day,
          // COUNT counts from the start, which moves to [day].
          rule: count == null ? this : _withCount(count - index),
        );
      }
      index++;
    }
    return null;
  }

  /// The dates of the series due on [anchor] that follow it, as far as
  /// COUNT and UNTIL let it run; none when the rule is not supported.
  Iterable<DateTime> datesAfter(DateTime anchor) sync* {
    final p = _parsed;
    if (p == null) return;
    var index = 0;
    for (final day in p.dates(_day(anchor), includeAnchor: true)) {
      // RFC 5545: DTSTART is the first occurrence, also for COUNT.
      if (p.count case final count? when index >= count) return;
      if (p.until case final until? when day.isAfter(until)) return;
      if (index > 0) yield day;
      index++;
    }
  }

  /// Letting the occurrence due on [anchor], and any after it, pass
  /// unticked until [today]: the last date of the series on or before
  /// [today], and the rule to go on with from there; null when no date
  /// after [anchor] has come yet, or the rule is not supported.
  ///
  /// So a task not done keeps one place, at the date it is due now, rather
  /// than staying overdue since the first date it missed.
  ({DateTime due, Recurrence rule})? catchUp(DateTime anchor, DateTime today) {
    final p = _parsed;
    if (p == null) return null;
    final end = _day(today);
    DateTime? latest;
    var passed = 0;
    for (final day in datesAfter(anchor)) {
      if (day.isAfter(end)) break;
      latest = day;
      passed++;
    }
    if (latest == null) return null;
    final count = p.count;
    return (
      due: latest,
      // COUNT counts from the start, which moves to [latest].
      rule: count == null ? this : _withCount(count - passed),
    );
  }

  Recurrence _withCount(int count) {
    final parts = [
      for (final part in _parts)
        part.$1 == 'COUNT' ? ('COUNT', '$count') : part,
    ];
    return Recurrence._(_join(parts), parts);
  }

  static String _join(List<(String, String)> parts) =>
      parts.map((p) => '${p.$1}=${p.$2}').join(';');

  @override
  bool operator ==(Object other) => other is Recurrence && other.rule == rule;

  @override
  int get hashCode => rule.hashCode;

  @override
  String toString() => rule;
}

DateTime _day(DateTime value) => DateTime(value.year, value.month, value.day);

/// [base] plus [days] calendar days; day arithmetic on the date, not
/// durations, so daylight-saving switches do not shift it.
DateTime _addDays(DateTime base, int days) =>
    DateTime(base.year, base.month, base.day + days);

const _weekdayCodes = {
  'MO': DateTime.monday,
  'TU': DateTime.tuesday,
  'WE': DateTime.wednesday,
  'TH': DateTime.thursday,
  'FR': DateTime.friday,
  'SA': DateTime.saturday,
  'SU': DateTime.sunday,
};

/// The parts of a rule the app can follow.
class _Parsed {
  _Parsed({
    required this.frequency,
    required this.interval,
    required this.count,
    required this.until,
    required this.byDay,
    required this.byMonthDay,
    required this.byMonth,
  });

  final RepeatFrequency frequency;
  final int interval;
  final int? count;
  final DateTime? until;
  final List<RepeatWeekday> byDay;
  final List<int> byMonthDay;
  final List<int> byMonth;

  /// Periods searched for a date: about two centuries, enough for a daily
  /// task left for years and for leap days, but finite for rules that name
  /// no date at all (BYMONTHDAY=31 with BYMONTH=2).
  int get _maxPeriods =>
      switch (frequency) {
            RepeatFrequency.daily => 75000,
            RepeatFrequency.weekly => 11000,
            RepeatFrequency.monthly => 2500,
            RepeatFrequency.yearly => 250,
          } ~/
          interval +
      1;

  static _Parsed? of(List<(String, String)> parts) {
    RepeatFrequency? frequency;
    var interval = 1;
    int? count;
    DateTime? until;
    var byDay = <RepeatWeekday>[];
    var byMonthDay = <int>[];
    var byMonth = <int>[];
    for (final (key, value) in parts) {
      switch (key) {
        case 'FREQ':
          frequency = switch (value) {
            'DAILY' => RepeatFrequency.daily,
            'WEEKLY' => RepeatFrequency.weekly,
            'MONTHLY' => RepeatFrequency.monthly,
            'YEARLY' => RepeatFrequency.yearly,
            _ => null,
          };
          if (frequency == null) return null;
        case 'INTERVAL':
          final n = int.tryParse(value);
          if (n == null || n < 1) return null;
          interval = n;
        case 'COUNT':
          final n = int.tryParse(value);
          if (n == null || n < 1) return null;
          count = n;
        case 'UNTIL':
          if (value.length < 8) return null;
          final year = int.tryParse(value.substring(0, 4));
          final month = int.tryParse(value.substring(4, 6));
          final day = int.tryParse(value.substring(6, 8));
          if (year == null || month == null || day == null) return null;
          until = DateTime(year, month, day);
        case 'BYDAY':
          final days = <RepeatWeekday>[];
          for (final entry in value.split(',')) {
            final match = RegExp(
              r'^([+-]?\d{1,2})?([A-Z]{2})$',
            ).firstMatch(entry.trim());
            final weekday = _weekdayCodes[match?.group(2)];
            if (match == null || weekday == null) return null;
            final ordinal = match.group(1);
            days.add(
              RepeatWeekday(
                weekday,
                ordinal == null ? null : int.parse(ordinal),
              ),
            );
          }
          byDay = days;
        case 'BYMONTHDAY':
          final days = value.split(',').map(int.tryParse).toList();
          if (days.any((d) => d == null || d == 0 || d.abs() > 31)) {
            return null;
          }
          byMonthDay = days.cast<int>();
        case 'BYMONTH':
          final months = value.split(',').map(int.tryParse).toList();
          if (months.any((m) => m == null || m < 1 || m > 12)) return null;
          byMonth = months.cast<int>();
        // Only the start of the week, which is Monday for us as well.
        case 'WKST':
          break;
        default:
          return null;
      }
    }
    if (frequency == null) return null;
    final ordinals = byDay.any((d) => d.ordinal != null);
    // Ordinal weekdays need a month to count in; week numbers of the year
    // and days of a yearly rule without months are left to other apps.
    if (ordinals &&
        (frequency == RepeatFrequency.daily ||
            frequency == RepeatFrequency.weekly ||
            frequency == RepeatFrequency.yearly && byMonth.isEmpty)) {
      return null;
    }
    if (frequency == RepeatFrequency.weekly && byMonthDay.isNotEmpty) {
      return null;
    }
    return _Parsed(
      frequency: frequency,
      interval: interval,
      count: count,
      until: until,
      byDay: byDay,
      byMonthDay: byMonthDay,
      byMonth: byMonth,
    );
  }

  /// The dates of the series started on [anchor], in order; with
  /// [includeAnchor] the anchor first, whether it fits the rule or not.
  Iterable<DateTime> dates(
    DateTime anchor, {
    required bool includeAnchor,
  }) sync* {
    if (includeAnchor) yield anchor;
    for (var period = 0; period < _maxPeriods; period++) {
      for (final day in _period(anchor, period * interval)) {
        if (day.isAfter(anchor) || !includeAnchor && day == anchor) {
          yield day;
        }
      }
    }
  }

  /// The dates in the [offset]th day, week, month or year from [anchor]'s,
  /// sorted.
  List<DateTime> _period(DateTime anchor, int offset) {
    switch (frequency) {
      case RepeatFrequency.daily:
        final day = _addDays(anchor, offset);
        return _fits(day) ? [day] : const [];
      case RepeatFrequency.weekly:
        final monday = _addDays(anchor, offset * 7 - (anchor.weekday - 1));
        final weekdays = byDay.isEmpty
            ? [anchor.weekday]
            : byDay.map((d) => d.weekday).toSet().toList();
        weekdays.sort();
        return [
          for (final weekday in weekdays)
            if (_monthFits(_addDays(monday, weekday - 1)))
              _addDays(monday, weekday - 1),
        ];
      case RepeatFrequency.monthly:
        final month = DateTime(anchor.year, anchor.month + offset);
        if (byMonth.isNotEmpty && !byMonth.contains(month.month)) {
          return const [];
        }
        return _inMonth(month.year, month.month, anchor.day);
      case RepeatFrequency.yearly:
        final year = anchor.year + offset;
        final months = byMonth.isEmpty ? [anchor.month] : [...byMonth]
          ..sort();
        return [
          for (final month in months) ..._inMonth(year, month, anchor.day),
        ];
    }
  }

  List<DateTime> _inMonth(int year, int month, int anchorDay) {
    final length = DateTime(year, month + 1, 0).day;
    final days = <int>{};
    if (byMonthDay.isNotEmpty) {
      for (final d in byMonthDay) {
        final day = d > 0 ? d : length + d + 1;
        if (day >= 1 && day <= length) days.add(day);
      }
    }
    if (byDay.isNotEmpty) {
      final matching = <int>{};
      for (final entry in byDay) {
        final all = [
          for (var day = 1; day <= length; day++)
            if (DateTime(year, month, day).weekday == entry.weekday) day,
        ];
        final ordinal = entry.ordinal;
        if (ordinal == null) {
          matching.addAll(all);
        } else {
          final i = ordinal > 0 ? ordinal - 1 : all.length + ordinal;
          if (i >= 0 && i < all.length) matching.add(all[i]);
        }
      }
      // RFC 5545: with BYMONTHDAY as well, BYDAY limits it.
      if (byMonthDay.isNotEmpty) {
        days.retainAll(matching);
      } else {
        days.addAll(matching);
      }
    }
    // Without either, the start's day of the month; months without it are
    // skipped (RFC 5545 §3.3.10), so the 31st repeats in long months only.
    if (byMonthDay.isEmpty && byDay.isEmpty && anchorDay <= length) {
      days.add(anchorDay);
    }
    return [
      for (final day in days.toList()..sort()) DateTime(year, month, day),
    ];
  }

  bool _fits(DateTime day) =>
      _monthFits(day) &&
      (byDay.isEmpty || byDay.any((d) => d.weekday == day.weekday)) &&
      (byMonthDay.isEmpty || _monthDayFits(day));

  bool _monthFits(DateTime day) =>
      byMonth.isEmpty || byMonth.contains(day.month);

  bool _monthDayFits(DateTime day) {
    final length = DateTime(day.year, day.month + 1, 0).day;
    return byMonthDay.any((d) => (d > 0 ? d : length + d + 1) == day.day);
  }
}
