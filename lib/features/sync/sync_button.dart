import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import 'dav_client.dart';
import 'sync_controller.dart';

/// The sync state in words, for the sidebar button and the settings.
String syncStatusText(AppLocalizations l10n, SyncController sync) {
  final last = sync.lastSynced;
  return switch (sync.status) {
    SyncStatus.off => '',
    SyncStatus.syncing => l10n.syncStatusSyncing,
    SyncStatus.offline => l10n.syncStatusOffline,
    SyncStatus.failed => switch (sync.failure) {
      SyncFailure.unauthorized => l10n.syncErrorUnauthorized,
      SyncFailure.certificate => l10n.syncErrorCertificate,
      _ => l10n.syncErrorServer,
    },
    SyncStatus.idle =>
      last == null ? l10n.syncStatusNever : l10n.syncStatusSynced(last),
  };
}

/// Sidebar button that shows the sync state and syncs when pressed.
class SyncButton extends StatelessWidget {
  const SyncButton({super.key, required this.sync});

  final SyncController sync;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final status = sync.status;
        if (status == SyncStatus.off) return const SizedBox.shrink();
        return AppIconButton(
          icon: switch (status) {
            SyncStatus.offline => AppIcons.offline,
            SyncStatus.failed => AppIcons.warning,
            _ => AppIcons.sync,
          },
          busy: status == SyncStatus.syncing,
          danger: status == SyncStatus.failed,
          semanticLabel: '${l10n.syncNow}. ${syncStatusText(l10n, sync)}',
          onPressed: sync.syncNow,
        );
      },
    );
  }
}
