import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/file_dialogs.dart';
import 'geofences.dart';

/// Saves the record of what Android reported about places (PlaceLog.kt),
/// as a section of the settings page on Android: location reminders go
/// wrong out and about, where nothing else shows what happened.
class PlaceLogSection extends StatelessWidget {
  const PlaceLogSection({super.key, required this.places});

  final GeofenceScheduler places;

  Future<void> _save(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final log = await places.log();
    if (!context.mounted) return;
    if (log == null) {
      AppToastHost.show(context, message: l10n.placeLogFailed);
      return;
    }
    final day = DateTime.now().toIso8601String().substring(0, 10);
    final bool saved;
    try {
      saved = await FileDialogs.saveText(
        log,
        suggestedName: 'tasks-location-log-$day.txt',
        kind: textFiles,
      );
    } on SaveFailedException {
      if (context.mounted) {
        AppToastHost.show(context, message: l10n.saveFailed);
      }
      return;
    }
    if (saved && context.mounted) {
      AppToastHost.show(context, message: l10n.placeLogSaved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppFormSection(
      footer: l10n.placeLogFooter,
      children: [
        AppFormRow(
          leading: AppIconBadge(
            icon: AppIcons.exportFile,
            accent: context.tokens.colors.hue(AppHue.blue),
            square: true,
          ),
          title: l10n.placeLogSave,
          onPressed: () => _save(context),
        ),
      ],
    );
  }
}
