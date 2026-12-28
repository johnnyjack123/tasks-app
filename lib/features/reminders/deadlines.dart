/// Deadlines written into a task's text, such as "bis 24. Dezember" or
/// "due Dec 24", and when to remind of them ahead of time.
library;

import 'package:flutter/foundation.dart';

import '../../design/design.dart' show formatTimeOfDay;
import '../../l10n/app_localizations.dart';
import '../tasks/domain/models.dart';

/// A deadline found in a task's title or notes ([deadlineOf]).
@immutable
class Deadline {
  const Deadline(this.date, {this.time});

  /// Local calendar date.
  final DateTime date;

  /// Set when the text names a time too ("bis 24.12. um 18 Uhr").
  final DayTime? time;

  @override
  bool operator ==(Object other) =>
      other is Deadline && other.date == date && other.time == time;

  @override
  int get hashCode => Object.hash(date, time);

  @override
  String toString() => 'Deadline($date${time == null ? '' : ' $time'})';
}

/// How deadlines remind ahead of time.
@immutable
class DeadlineSettings {
  const DeadlineSettings({
    this.enabled = true,
    this.leadDays = 3,
    this.everyDays = 1,
  });

  final bool enabled;

  /// How many days before the deadline the first reminder comes; 0 for the
  /// day itself.
  final int leadDays;

  /// Days between the reminders from the first one on; 0 for the first only.
  final int everyDays;

  static const leadChoices = [0, 1, 2, 3, 7, 14];
  static const everyChoices = [0, 1, 2, 7];

  DeadlineSettings copyWith({bool? enabled, int? leadDays, int? everyDays}) =>
      DeadlineSettings(
        enabled: enabled ?? this.enabled,
        leadDays: leadDays ?? this.leadDays,
        everyDays: everyDays ?? this.everyDays,
      );

  @override
  bool operator ==(Object other) =>
      other is DeadlineSettings &&
      other.enabled == enabled &&
      other.leadDays == leadDays &&
      other.everyDays == everyDays;

  @override
  int get hashCode => Object.hash(enabled, leadDays, everyDays);
}

/// The days [settings] remind of [deadline] on: [DeadlineSettings.leadDays]
/// before it, then every [DeadlineSettings.everyDays] up to its day.
List<DateTime> deadlineReminderDays(
  Deadline deadline,
  DeadlineSettings settings,
) {
  final date = deadline.date;
  final days = <DateTime>[];
  for (
    var day = DateTime(date.year, date.month, date.day - settings.leadDays);
    !day.isAfter(date);
    day = DateTime(day.year, day.month, day.day + settings.everyDays)
  ) {
    days.add(day);
    if (settings.everyDays <= 0) break;
  }
  return days;
}

/// The line a deadline reminder starts with, [daysLeft] before the deadline
/// (at [time], if it has one): "Due in 3 days".
typedef DeadlineLine = String Function(int daysLeft, DayTime? time);

/// [DeadlineLine] in the language of [l10n].
DeadlineLine deadlineLineOf(AppLocalizations l10n) => (daysLeft, time) {
  final at = time == null
      ? null
      : formatTimeOfDay(Duration(minutes: time.minutes));
  return switch (daysLeft) {
    <= 0 => at == null ? l10n.deadlineToday : l10n.deadlineTodayAt(at),
    1 => at == null ? l10n.deadlineTomorrow : l10n.deadlineTomorrowAt(at),
    _ => l10n.deadlineInDays(daysLeft),
  };
};

/// The deadline [task] names in its title, else in its notes; null if it
/// names none.
Deadline? deadlineOf(Task task, {required DateTime today}) =>
    deadlineIn(task.title, today: today) ??
    deadlineIn(task.notes, today: today);

/// The first deadline in [text]: a date after a word such as "bis",
/// "spätestens", "Frist", "Abgabe", "by", "until" or "due". A date without
/// a year is taken in the year that puts it nearest to [today], so
/// "bis 3. November" written in October stays in the past in December
/// instead of jumping a year ahead.
///
/// A date alone is no deadline ("Termin am 24.12." is an appointment).
/// Weekdays, words such as "morgen" and a day without a month ("bis zum
/// 17.") are left alone: a task does not record when it was written, so
/// they would name another day every week or month and remind again.
Deadline? deadlineIn(String text, {required DateTime today}) {
  final day = dateOnly(today);
  for (final keyword in _keyword.allMatches(text)) {
    final found = _dateAt(text.substring(keyword.end), day);
    if (found != null) return found;
  }
  return null;
}

/// Words a deadline follows, with what may come between them and the date.
final _keyword = RegExp(
  r'(?<![\p{L}\p{N}])(?:'
  r'bis(?:\s+(?:spätestens|einschließlich))?(?:\s+(?:zum|zur|am))?'
  r'|spätestens(?:\s+(?:am|zum|bis(?:\s+zum)?))?'
  r'|frist(?:\s*:|\s+(?:bis(?:\s+zum)?|am))?'
  r'|deadline(?:\s*:|\s+(?:on|is|am))?'
  r'|fällig(?:\s+(?:am|bis(?:\s+zum)?))?'
  r'|abgabe(?:\s*:|\s+(?:am|bis(?:\s+zum)?))?'
  r'|by(?:\s+the)?|until(?:\s+the)?|till(?:\s+the)?'
  r'|due(?:\s*:|\s+(?:on|by)(?:\s+the)?)?'
  r'|no\s+later\s+than(?:\s+the)?'
  r')(?![\p{L}\p{N}])',
  caseSensitive: false,
  unicode: true,
);

const _months = {
  'januar': 1,
  'jänner': 1,
  'january': 1,
  'jan': 1,
  'februar': 2,
  'february': 2,
  'feb': 2,
  'märz': 3,
  'maerz': 3,
  'march': 3,
  'mär': 3,
  'mrz': 3,
  'mar': 3,
  'april': 4,
  'apr': 4,
  'mai': 5,
  'may': 5,
  'juni': 6,
  'june': 6,
  'jun': 6,
  'juli': 7,
  'july': 7,
  'jul': 7,
  'august': 8,
  'aug': 8,
  'september': 9,
  'sept': 9,
  'sep': 9,
  'oktober': 10,
  'october': 10,
  'okt': 10,
  'oct': 10,
  'november': 11,
  'nov': 11,
  'dezember': 12,
  'december': 12,
  'dez': 12,
  'dec': 12,
};

/// Longest names first, so "march" is not read as "mar" and a rest.
final _month =
    '(${(_months.keys.toList()..sort((a, b) => b.length - a.length)).join('|')})'
    r'\.?(?![\p{L}])';

/// "Freitag, den" or "Fri," before a date, which says nothing more.
const _weekday =
    r'(?:(?:mo(?:ntag)?|di(?:enstag)?|mi(?:ttwoch)?|do(?:nnerstag)?'
    r'|fr(?:eitag)?|sa(?:mstag)?|so(?:nntag)?|mon(?:day)?|tue(?:s(?:day)?)?'
    r'|wed(?:nesday)?|thu(?:r(?:s(?:day)?)?)?|fri(?:day)?|sat(?:urday)?'
    r'|sun(?:day)?)\.?,?\s+(?:(?:den|the)\s+)?)?';

RegExp _at(String pattern) =>
    RegExp('^\\s*$_weekday(?:$pattern)', caseSensitive: false, unicode: true);

const _year = r'(?:,?\s+(\d{4})(?!\d))?';

final _iso = _at(r'(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)');

/// 24.12., 24.12.2026, 24.12.26; never 1.5, a number.
final _numeric = _at(r'(\d{1,2})\.\s?(\d{1,2})\.(\d{4}|\d{2})?(?!\d)');
final _dayMonth = _at(
  '(\\d{1,2})(?:\\.|st|nd|rd|th)?\\s*(?:of\\s+)?$_month$_year',
);
final _monthDay = _at(
  '$_month\\s*(\\d{1,2})(?:st|nd|rd|th)?(?![\\p{L}\\d])$_year',
);
final _partOfMonth = _at(
  r'(ende|mitte|anfang|end\s+of|mid-?|middle\s+of|beginning\s+of'
  r'|start\s+of|early|late)\s*'
  '$_month$_year',
);

final _time = RegExp(
  r'^\s*,?\s*(?:(?:um|at|gegen)\s+)?(?:'
  r'(\d{1,2})[:.](\d{2})(?:\s*(?:uhr|h))?'
  r'|(\d{1,2})\s*(?:uhr|h)'
  r'|(\d{1,2})(?::(\d{2}))?\s*([ap])\.?m\.?'
  r')(?![\p{L}\d])',
  caseSensitive: false,
  unicode: true,
);

Deadline? _dateAt(String rest, DateTime today) {
  int number(String? text) => int.parse(text!);
  final DateTime? date;
  final int end;
  if (_iso.firstMatch(rest) case final m?) {
    date = _exact(number(m[1]), number(m[2]), number(m[3]));
    end = m.end;
  } else if (_numeric.firstMatch(rest) case final m?) {
    date = _inYear(today, m[3], (year) {
      return _exact(year, number(m[2]), number(m[1]));
    });
    end = m.end;
  } else if (_dayMonth.firstMatch(rest) case final m?) {
    final month = _monthNamed(m[2]!);
    date = month == null
        ? null
        : _inYear(today, m[3], (year) => _exact(year, month, number(m[1])));
    end = m.end;
  } else if (_monthDay.firstMatch(rest) case final m?) {
    final month = _monthNamed(m[1]!);
    date = month == null
        ? null
        : _inYear(today, m[3], (year) => _exact(year, month, number(m[2])));
    end = m.end;
  } else if (_partOfMonth.firstMatch(rest) case final m?) {
    final part = m[1]!.toLowerCase();
    final month = _monthNamed(m[2]!);
    if (month == null) return null;
    date = _inYear(today, m[3], (year) {
      if (part.startsWith('end') || part == 'late') {
        // Day 0 of the next month is the last of this one.
        return DateTime(year, month + 1, 0);
      }
      return DateTime(year, month, part.startsWith('mi') ? 15 : 1);
    });
    end = m.end;
  } else {
    return null;
  }
  if (date == null) return null;
  return Deadline(date, time: _timeAt(rest.substring(end)));
}

/// The month called [name], or null. The patterns match without case by
/// Unicode, which also lets in a long s (`ſept`) or the Kelvin sign, neither
/// of which lower-cases into a key here.
int? _monthNamed(String name) => _months[name.toLowerCase()];

/// [dateIn] in [year] if one was written (two digits for 20xx), else in the
/// year around [today] that comes nearest.
DateTime? _inYear(
  DateTime today,
  String? year,
  DateTime? Function(int year) dateIn,
) {
  if (year != null) {
    final number = int.parse(year);
    return dateIn(year.length == 2 ? 2000 + number : number);
  }
  return _nearest(today, [
    for (final year in [today.year - 1, today.year, today.year + 1])
      dateIn(year),
  ]);
}

/// The candidate nearest to [today]; the later one of two as near.
DateTime? _nearest(DateTime today, Iterable<DateTime?> candidates) {
  DateTime? best;
  var bestDistance = 0;
  for (final candidate in candidates.nonNulls) {
    final distance = calendarDaysBetween(today, candidate).abs();
    if (best == null ||
        distance < bestDistance ||
        (distance == bestDistance && candidate.isAfter(best))) {
      best = candidate;
      bestDistance = distance;
    }
  }
  return best;
}

/// The date, if it exists: no 31 April.
DateTime? _exact(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  return date.month == month && date.day == day ? date : null;
}

DayTime? _timeAt(String rest) {
  final m = _time.firstMatch(rest);
  if (m == null) return null;
  int? hour;
  var minute = 0;
  if (m[1] != null) {
    hour = int.parse(m[1]!);
    minute = int.parse(m[2]!);
  } else if (m[3] != null) {
    hour = int.parse(m[3]!);
  } else {
    final twelve = int.parse(m[4]!);
    if (twelve < 1 || twelve > 12) return null;
    minute = m[5] == null ? 0 : int.parse(m[5]!);
    hour = twelve % 12 + (m[6]!.toLowerCase() == 'p' ? 12 : 0);
  }
  if (hour > 23 || minute > 59) return null;
  return DayTime(hour, minute);
}
