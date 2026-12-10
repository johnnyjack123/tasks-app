import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../tasks/domain/models.dart';
import 'reminder_plan.dart';
import 'reminder_scheduler.dart';

/// The reminder settings: on or off, and when tasks without a time of day
/// remind.
class ReminderSettingsRows extends StatelessWidget {
  const ReminderSettingsRows({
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
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final typography = tokens.typography;
    final l10n = AppLocalizations.of(context);
    final permission = this.permission;

    return ListenableBuilder(
      listenable: Listenable.merge([controller, ?permission]),
      builder: (context, _) {
        final settings = controller.settings;
        final allDayAt = settings.allDayAt;
        final body = typography.body.copyWith(color: colors.textPrimary);
        final blocked = settings.enabled && permission?.granted == false;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.remindersNotify,
                        style: typography.body.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                      Text(
                        l10n.remindersNotifyHint,
                        style: typography.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: spacing.md),
                AppSwitch(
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
              ],
            ),
            if (blocked) ...[
              SizedBox(height: spacing.xs),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.remindersBlocked,
                      style: typography.caption.copyWith(
                        color: colors.textDanger,
                      ),
                    ),
                  ),
                  AppButton(
                    label: l10n.remindersAllow,
                    onPressed: permission!.request,
                  ),
                ],
              ),
            ],
            SizedBox(height: spacing.md),
            Row(
              children: [
                Expanded(child: Text(l10n.remindersAllDay, style: body)),
                SizedBox(width: spacing.sm),
                AppTimeField(
                  value: Duration(
                    minutes: (allDayAt ?? _allDayDefault).minutes,
                  ),
                  semanticLabel: l10n.remindersAllDay,
                  enabled: settings.enabled && allDayAt != null,
                  onChanged: (value) => controller.settings = ReminderSettings(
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
