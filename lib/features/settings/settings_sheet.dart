import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/file_dialogs.dart';
import '../backup/backup.dart';
import '../google/google_client_controller.dart';
import '../google/google_import_sheet.dart';
import '../reminders/reminder_scheduler.dart';
import '../reminders/reminder_settings_rows.dart';
import '../sync/account_sheet.dart';
import '../sync/nextcloud_account.dart';
import '../sync/sync_button.dart';
import '../sync/sync_controller.dart';
import '../tasks/data/task_store.dart';
import 'language_controller.dart';

/// Opens the settings; changes apply (and are saved) as they are made.
Future<void> showSettings(
  BuildContext context, {
  required TaskStore store,
  required GoogleClientController googleClient,
  required ThemeController controller,
  required LanguageController language,
  required bool systemBackdropAvailable,
  AccountController? account,
  SyncController? sync,
  ReminderSettingsController? reminders,
  NotificationPermission? notificationPermission,
}) {
  return showAppModal<void>(
    context: context,
    dismissLabel: AppLocalizations.of(context).done,
    builder: (_) => _SettingsSheet(
      store: store,
      googleClient: googleClient,
      controller: controller,
      language: language,
      account: account,
      sync: sync,
      reminders: reminders,
      notificationPermission: notificationPermission,
      systemBackdropAvailable: systemBackdropAvailable,
    ),
  );
}

/// The option that follows the system language.
const _systemLanguage = 'system';

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet({
    required this.store,
    required this.googleClient,
    required this.controller,
    required this.language,
    required this.account,
    required this.sync,
    required this.reminders,
    required this.notificationPermission,
    required this.systemBackdropAvailable,
  });

  final TaskStore store;
  final GoogleClientController googleClient;
  final ThemeController controller;
  final LanguageController language;

  /// Null where passwords cannot be stored safely yet, which hides the
  /// Nextcloud section.
  final AccountController? account;
  final SyncController? sync;

  /// Null where reminders are not supported, which hides their section.
  final ReminderSettingsController? reminders;
  final NotificationPermission? notificationPermission;
  final bool systemBackdropAvailable;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final spacing = tokens.spacing;
    final l10n = AppLocalizations.of(context);

    final account = this.account;
    return AppModalPanel(
      width: tokens.metrics.inspectorWidth,
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, language, ?account, ?sync]),
        builder: (context, _) {
          final config = controller.config;
          void update(AppThemeConfig next) => controller.config = next;
          final options = <Widget>[
            AppSectionHeader(label: l10n.language),
            AppSegmentedControl<String>(
              value: language.locale?.languageCode ?? _systemLanguage,
              options: {
                _systemLanguage: l10n.languageSystem,
                for (final MapEntry(key: locale, value: name)
                    in LanguageController.available.entries)
                  locale.languageCode: name,
              },
              onChanged: (code) => language.locale = code == _systemLanguage
                  ? null
                  : Locale(code),
            ),
            AppSectionHeader(label: l10n.appearance),
            AppSegmentedControl<AppThemeMode>(
              value: controller.mode,
              options: {
                AppThemeMode.system: l10n.appearanceSystem,
                AppThemeMode.light: l10n.appearanceLight,
                AppThemeMode.dark: l10n.appearanceDark,
              },
              onChanged: (mode) => controller.mode = mode,
            ),
            AppSectionHeader(label: l10n.density),
            AppSegmentedControl<AppDensity>(
              value: config.density,
              options: {
                AppDensity.comfortable: l10n.densityComfortable,
                AppDensity.compact: l10n.densityCompact,
              },
              onChanged: (density) => update(config.copyWith(density: density)),
            ),
            AppSectionHeader(label: l10n.separation),
            AppSegmentedControl<AppSeparation>(
              value: config.separation,
              options: {
                AppSeparation.shadow: l10n.separationShadow,
                AppSeparation.hairline: l10n.separationHairline,
              },
              onChanged: (separation) =>
                  update(config.copyWith(separation: separation)),
            ),
            AppSectionHeader(label: l10n.corners),
            AppSegmentedControl<AppShape>(
              value: config.shape,
              options: {
                AppShape.rounded: l10n.cornersRounded,
                AppShape.subtle: l10n.cornersSubtle,
              },
              onChanged: (shape) => update(config.copyWith(shape: shape)),
            ),
            SizedBox(height: spacing.lg),
            _SwitchRow(
              label: l10n.liquidGlass,
              hint: l10n.liquidGlassHint,
              value: config.material == AppMaterial.glass,
              onChanged: (on) => update(
                config.copyWith(
                  material: on ? AppMaterial.glass : AppMaterial.solid,
                ),
              ),
            ),
            if (systemBackdropAvailable) ...[
              SizedBox(height: spacing.md),
              _SwitchRow(
                label: l10n.mica,
                hint: l10n.micaHint,
                value: config.backdrop == AppWindowBackdrop.system,
                onChanged: (on) => update(
                  config.copyWith(
                    backdrop: on
                        ? AppWindowBackdrop.system
                        : AppWindowBackdrop.solid,
                  ),
                ),
              ),
            ],
            if (reminders case final reminders?) ...[
              AppSectionHeader(label: l10n.remindersSection),
              ReminderSettingsRows(
                controller: reminders,
                permission: notificationPermission,
              ),
            ],
            if (account != null) ...[
              AppSectionHeader(label: l10n.syncSection),
              _AccountRow(controller: account, sync: sync),
            ],
            AppSectionHeader(label: l10n.dataSection),
            _DataRows(store: store, googleClient: googleClient),
          ];
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.settings,
                  style: tokens.typography.headline.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              // Scrolls in short windows; title and button stay in view.
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: options,
                  ),
                ),
              ),
              SizedBox(height: spacing.xl),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: AppButton(
                  label: l10n.done,
                  variant: AppButtonVariant.filled,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The account's state, with the actions that fit it.
class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.controller, this.sync});

  final AccountController controller;
  final SyncController? sync;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    final l10n = AppLocalizations.of(context);
    final account = controller.account;
    void edit() => showAccountSheet(context, controller: controller);

    final sync = this.sync;
    final status = account == null || sync == null
        ? ''
        : syncStatusText(l10n, sync);
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsetsDirectional.only(start: tokens.spacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account == null
                      ? l10n.accountNotConnected
                      : l10n.accountSummary(account.user, account.server.host),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typography.body.copyWith(
                    color: account == null
                        ? colors.textSecondary
                        : colors.textPrimary,
                  ),
                ),
                if (status.isNotEmpty)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      status,
                      style: tokens.typography.caption.copyWith(
                        color: sync!.status == SyncStatus.failed
                            ? colors.textDanger
                            : colors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (account == null)
          AppButton(label: l10n.accountConnect, onPressed: edit)
        else ...[
          AppButton(label: l10n.accountEdit, onPressed: edit),
          AppButton(
            label: l10n.accountSignOut,
            variant: AppButtonVariant.destructive,
            onPressed: () => controller.account = null,
          ),
        ],
      ],
    );
  }
}

/// Backups and imports.
class _DataRows extends StatelessWidget {
  const _DataRows({required this.store, required this.googleClient});

  final TaskStore store;
  final GoogleClientController googleClient;

  Future<void> _export(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final now = store.now();
    final saved = await FileDialogs.saveText(
      exportBackup(store, now: now),
      suggestedName: backupFileName(now),
      kind: jsonFiles,
    );
    if (saved && context.mounted) {
      AppToastHost.show(context, message: l10n.backupSaved);
    }
  }

  Future<void> _import(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final text = await FileDialogs.openText(jsonFiles);
    if (text == null || !context.mounted) return;
    AppToastHost.show(context, message: _importFrom(text, l10n));
  }

  String _importFrom(String text, AppLocalizations l10n) {
    try {
      return importMessage(l10n, importBackup(store, parseBackup(text)));
    } on BackupTooNewException {
      return l10n.backupTooNew;
    } on FormatException {
      return l10n.backupNotReadable;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: tokens.spacing.xs,
          runSpacing: tokens.spacing.xs,
          children: [
            AppButton(
              label: l10n.backupExport,
              onPressed: () => _export(context),
            ),
            AppButton(
              label: l10n.backupImport,
              onPressed: () => _import(context),
            ),
          ],
        ),
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: tokens.spacing.sm,
            top: tokens.spacing.xxs,
          ),
          child: Text(
            l10n.backupHint,
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.textSecondary,
            ),
          ),
        ),
        SizedBox(height: tokens.spacing.sm),
        AppButton(
          label: l10n.googleImport,
          onPressed: () =>
              showGoogleImport(context, store: store, client: googleClient),
        ),
      ],
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = tokens.colors;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: tokens.typography.body.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              Text(
                hint,
                style: tokens.typography.caption.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: tokens.spacing.md),
        AppSwitch(value: value, onChanged: onChanged, semanticLabel: label),
      ],
    );
  }
}
