import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../tasks/domain/models.dart';
import 'deadlines.dart';
import 'reminder_scheduler.dart';

/// The reminder settings, as a section of the settings page: on or off,
/// and when tasks without a time of day remind.
class ReminderSettingsSection extends StatelessWidget {
  const ReminderSettingsSection({
    super.key,
    required this.controller,
    this.permission,
  });

  final ReminderSettingsController controller;

  /// Whether the system lets the app notify; null where it always may.
  final NotificationPermission? permission;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context);
    final permission = this.permission;

    Widget badge(IconData icon, AppHue hue) =>
        AppIconBadge(icon: icon, accent: tokens.colors.hue(hue), square: true);

    return ListenableBuilder(
      listenable: Listenable.merge([controller, ?permission]),
      builder: (context, _) {
        final settings = controller.settings;
        final allDayAt = settings.allDayAt;
        final blocked = settings.enabled && permission?.granted == false;

        return AppFormSection(
          header: l10n.remindersSection,
          footer: blocked ? l10n.remindersBlocked : null,
          footerAlert: blocked,
          children: [
            AppFormRow(
              leading: badge(AppIcons.bell, AppHue.red),
              title: l10n.remindersNotify,
              subtitle: l10n.remindersNotifyHint,
              trailing: AppSwitch(
                value: settings.enabled,
                semanticLabel: l10n.remindersNotify,
                onChanged: (on) {
                  controller.settings = settings.copyWith(enabled: on);
                  if (on) unawaited(permission?.request());
                },
              ),
            ),
            if (blocked)
              AppFormRow(
                title: l10n.remindersAllow,
                accent: true,
                onPressed: permission!.request,
              ),
            AppFormRow(
              leading: badge(AppIcons.time, AppHue.orange),
              title: l10n.remindersAllDay,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppTimeField(
                    value: Duration(
                      minutes: (allDayAt ?? _allDayDefault).minutes,
                    ),
                    semanticLabel: l10n.remindersAllDay,
                    enabled: settings.enabled && allDayAt != null,
                    onChanged: (value) =>
                        controller.settings = settings.copyWith(
                          allDayAt: DayTime.fromMinutes(value.inMinutes),
                        ),
                  ),
                  SizedBox(width: spacing.sm),
                  AppSwitch(
                    value: allDayAt != null,
                    semanticLabel: l10n.remindersAllDay,
                    onChanged: settings.enabled
                        ? (on) => controller.settings = settings.copyWith(
                            allDayAt: on ? _allDayDefault : null,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

const _allDayDefault = DayTime(9, 0);

/// Reminders ahead of deadlines in the tasks' text, as a section of the
/// settings page below [ReminderSettingsSection]: on or off, how long ahead
/// and how often.
class DeadlineSettingsSection extends StatelessWidget {
  const DeadlineSettingsSection({super.key, required this.controller});

  final ReminderSettingsController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = AppLocalizations.of(context);

    Widget badge(IconData icon, AppHue hue) =>
        AppIconBadge(icon: icon, accent: tokens.colors.hue(hue), square: true);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final settings = controller.settings;
        final deadlines = settings.deadlines;
        final active = settings.enabled && deadlines.enabled;
        void update(DeadlineSettings value) =>
            controller.settings = settings.copyWith(deadlines: value);

        return AppFormSection(
          header: l10n.deadlinesSection,
          footer: l10n.deadlinesFooter,
          children: [
            AppFormRow(
              leading: badge(AppIcons.overdue, AppHue.purple),
              title: l10n.deadlinesDetect,
              subtitle: l10n.deadlinesDetectHint,
              trailing: AppSwitch(
                value: deadlines.enabled,
                semanticLabel: l10n.deadlinesDetect,
                onChanged: settings.enabled
                    ? (on) => update(deadlines.copyWith(enabled: on))
                    : null,
              ),
            ),
            AppFormChoiceRow<int>(
              leading: badge(AppIcons.calendarFill, AppHue.red),
              title: l10n.deadlinesLead,
              value: deadlines.leadDays,
              enabled: active,
              options: {
                for (final days in DeadlineSettings.leadChoices)
                  days: deadlineLeadLabel(l10n, days),
              },
              onChanged: (days) => update(deadlines.copyWith(leadDays: days)),
            ),
            AppFormChoiceRow<int>(
              leading: badge(AppIcons.repeat, AppHue.graphite),
              title: l10n.deadlinesEvery,
              value: deadlines.everyDays,
              enabled: active,
              options: {
                for (final days in DeadlineSettings.everyChoices)
                  days: deadlineEveryLabel(l10n, days),
              },
              onChanged: (days) => update(deadlines.copyWith(everyDays: days)),
            ),
          ],
        );
      },
    );
  }
}

/// "3 days before", "1 week before", "On the day".
String deadlineLeadLabel(AppLocalizations l10n, int days) => days == 0
    ? l10n.deadlineLeadSameDay
    : days % 7 == 0
    ? l10n.deadlineLeadWeeks(days ~/ 7)
    : l10n.deadlineLeadDays(days);

/// "Every day", "Every week", "No more".
String deadlineEveryLabel(AppLocalizations l10n, int days) => days == 0
    ? l10n.deadlineEveryOnce
    : days == 7
    ? l10n.deadlineEveryWeek
    : l10n.deadlineEveryDays(days);

/// Whether the system lets the app show notifications, as far as it tells.
abstract class NotificationPermission extends ChangeNotifier {
  bool? get granted;

  /// Asks the user, where the system has a dialog for it.
  Future<void> request();
}
