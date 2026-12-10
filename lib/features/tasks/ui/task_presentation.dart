/// Maps domain values onto design-system roles and localized labels.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../../design/design.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/models.dart';

AppHue hueOf(ListColor color) => AppHue.values.byName(color.name);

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
}) {
  final l10n = AppLocalizations.of(context);
  final day = _shortDayLabel(context, due, today);
  if (time == null) return day;
  return l10n.dueWithTime(
    day,
    DateFormat.Hm(_localeTag(context)).format(time.on(due)),
  );
}

String _shortDayLabel(BuildContext context, DateTime due, DateTime today) {
  final l10n = AppLocalizations.of(context);
  final days = calendarDaysBetween(today, due);
  if (days == 0) return l10n.today;
  if (days == 1) return l10n.tomorrow;
  if (days == -1) return l10n.yesterday;
  final locale = _localeTag(context);
  return due.year == today.year
      ? DateFormat.MMMEd(locale).format(due)
      : DateFormat.yMMMEd(locale).format(due);
}

/// Section title in the scheduled view: "Heute", "Morgen",
/// "Mittwoch, 10. Dezember".
String longDayLabel(BuildContext context, DateTime day, DateTime today) {
  final l10n = AppLocalizations.of(context);
  final days = calendarDaysBetween(today, day);
  if (days == 0) return l10n.today;
  if (days == 1) return l10n.tomorrow;
  final locale = _localeTag(context);
  return day.year == today.year
      ? DateFormat.MMMMEEEEd(locale).format(day)
      : DateFormat.yMMMMEEEEd(locale).format(day);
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
