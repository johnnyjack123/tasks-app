import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../tasks/domain/models.dart';
import 'reminder_plan.dart';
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
                  controller.settings = ReminderSettings(
                    enabled: on,
                    allDayAt: allDayAt,
                  );
                  if (on) permission?.request();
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
                        controller.settings = ReminderSettings(
                          enabled: settings.enabled,
                          allDayAt: DayTime.fromMinutes(value.inMinutes),
                        ),
                  ),
                  SizedBox(width: spacing.sm),
                  AppSwitch(
                    value: allDayAt != null,
                    semanticLabel: l10n.remindersAllDay,
                    onChanged: settings.enabled
                        ? (on) => controller.settings = ReminderSettings(
                            enabled: true,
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

/// Whether the system lets the app show notifications, as far as it tells.
abstract class NotificationPermission extends ChangeNotifier {
  bool? get granted;

  /// Asks the user, where the system has a dialog for it.
  Future<void> request();
}
