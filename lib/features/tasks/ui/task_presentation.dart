/// Maps domain values onto design-system roles and localized labels.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../../design/design.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/models.dart';

AppHue hueOf(ListColor color) => AppHue.values.byName(color.name);

/// Date formats by skeleton and locale. Making one looks up and parses its
/// pattern, which rows and day titles would do for each task on every
/// build; a format holds no state, so one serves them all.
final _formats = <(String, String), DateFormat>{};

DateFormat _format(String skeleton, String locale) => _formats.putIfAbsent((
  skeleton,
  locale,
), () => DateFormat(skeleton, locale));

IconData iconOf(ListIcon icon) => switch (icon) {
  ListIcon.list => AppIcons.listGeneric,
  ListIcon.house => AppIcons.listHome,
  ListIcon.briefcase => AppIcons.listWork,
  ListIcon.cart => AppIcons.listShopping,
  ListIcon.airplane => AppIcons.listTravel,
  ListIcon.lightbulb => AppIcons.listIdea,
  ListIcon.book => AppIcons.listBook,
  ListIcon.gift => AppIcons.listGift,
  ListIcon.heart => AppIcons.listHeart,
  ListIcon.star => AppIcons.listStar,
};

/// Icon, hue and label of a smart list.
@immutable
class SmartListStyle {
  const SmartListStyle(this.icon, this.hue, this.label);

  final IconData icon;
  final AppHue hue;
  final String label;

  factory SmartListStyle.of(SmartList kind, AppLocalizations l10n) =>
      switch (kind) {
        SmartList.today => SmartListStyle(
          AppIcons.today,
          AppHue.blue,
          l10n.smartToday,
        ),
        SmartList.scheduled => SmartListStyle(
          AppIcons.scheduled,
          AppHue.red,
          l10n.smartScheduled,
        ),
        SmartList.all => SmartListStyle(
          AppIcons.all,
          AppHue.graphite,
          l10n.smartAll,
        ),
        SmartList.flagged => SmartListStyle(
          AppIcons.flagFilled,
          AppHue.orange,
          l10n.smartFlagged,
        ),
      };
}

String _localeTag(BuildContext context) =>
    Localizations.localeOf(context).toLanguageTag();

/// Short due-date label for a task row: "Heute", "Morgen", "Mi., 10. Dez.".
String shortDueLabel(
  BuildContext context,
  DateTime due,
  DateTime today, {
  DayTime? time,
}) => shortDueText(AppLocalizations.of(context), due, today, time: time);

/// [shortDueLabel] without a widget tree, e.g. in a background run.
String shortDueText(
  AppLocalizations l10n,
  DateTime due,
  DateTime today, {
  DayTime? time,
}) {
  final day = _shortDayLabel(l10n, due, today);
  if (time == null) return day;
  return l10n.dueWithTime(
    day,
    _format(DateFormat.HOUR24_MINUTE, l10n.localeName).format(time.on(due)),
  );
}

String _shortDayLabel(AppLocalizations l10n, DateTime due, DateTime today) {
  final days = calendarDaysBetween(today, due);
  if (days == 0) return l10n.today;
  if (days == 1) return l10n.tomorrow;
  if (days == -1) return l10n.yesterday;
  final locale = l10n.localeName;
  return due.year == today.year
      ? _format(DateFormat.ABBR_MONTH_WEEKDAY_DAY, locale).format(due)
      : _format(DateFormat.YEAR_ABBR_MONTH_WEEKDAY_DAY, locale).format(due);
}

/// The name of a repeat: "Täglich", "Alle 3 Wochen", or "Benutzerdefiniert"
/// for a rule from another app that the picker has no entry for.
String repeatLabel(AppLocalizations l10n, Recurrence repeat, DateTime anchor) {
  if (repeat.presetFor(anchor) case final preset?) {
    return presetLabel(l10n, preset);
  }
  if (!repeat.isPlain) return l10n.repeatCustom;
  final n = repeat.interval;
  return switch (repeat.frequency!) {
    RepeatFrequency.daily => l10n.repeatEveryDays(n),
    RepeatFrequency.weekly => l10n.repeatEveryWeeks(n),
    RepeatFrequency.monthly => l10n.repeatEveryMonths(n),
    RepeatFrequency.yearly => l10n.repeatEveryYears(n),
  };
}

String presetLabel(AppLocalizations l10n, RepeatPreset preset) =>
    switch (preset) {
      RepeatPreset.daily => l10n.repeatDaily,
      RepeatPreset.weekdays => l10n.repeatWeekdays,
      RepeatPreset.weekly => l10n.repeatWeekly,
      RepeatPreset.biweekly => l10n.repeatBiweekly,
      RepeatPreset.monthly => l10n.repeatMonthly,
      RepeatPreset.yearly => l10n.repeatYearly,
    };

/// Section title in the scheduled view: "Heute", "Morgen",
/// "Mittwoch, 10. Dezember".
String longDayLabel(BuildContext context, DateTime day, DateTime today) {
  final l10n = AppLocalizations.of(context);
  final days = calendarDaysBetween(today, day);
  if (days == 0) return l10n.today;
  if (days == 1) return l10n.tomorrow;
  final locale = _localeTag(context);
  return day.year == today.year
      ? _format(DateFormat.MONTH_WEEKDAY_DAY, locale).format(day)
      : _format(DateFormat.YEAR_MONTH_WEEKDAY_DAY, locale).format(day);
}

/// Display text of a keyboard shortcut, e.g. "Strg+I" or "⌘I" on macOS.
String shortcutLabel(
  AppLocalizations l10n,
  String key, {
  bool control = true,
  bool shift = false,
}) {
  if (defaultTargetPlatform == TargetPlatform.macOS) {
    return '${shift ? '⇧' : ''}${control ? '⌘' : ''}$key';
  }
  return [if (control) l10n.keyCtrl, if (shift) l10n.keyShift, key].join('+');
}
