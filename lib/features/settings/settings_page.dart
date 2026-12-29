import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/file_dialogs.dart';
import '../backup/backup.dart';
import '../backup/backups_page.dart';
import '../google/google_client_controller.dart';
import '../google/google_import_page.dart';
import '../microsoft/microsoft_todo.dart';
import '../reminders/reminder_scheduler.dart';
import '../reminders/reminder_settings_section.dart';
import '../reminders/place_watch_section.dart';
import '../reminders/geofences.dart';
import '../reminders/place_log_section.dart';
import '../reminders/saved_places.dart';
import '../reminders/saved_places_section.dart';
import '../reminders/windows_places.dart';
import '../shell/shell_page.dart';
import '../shell/task_services.dart';
import '../sync/account_page.dart';
import '../sync/nextcloud_account.dart';
import '../sync/sync_button.dart';
import '../sync/sync_controller.dart';
import '../tasks/data/task_store.dart';
import 'language_controller.dart';

/// Opens the settings as a page of their own; changes apply (and are saved)
/// as they are made.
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
  return pushAppPage<void>(
    context,
    (_) => _SettingsPage(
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

class _SettingsPage extends StatelessWidget {
  const _SettingsPage({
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
    final l10n = AppLocalizations.of(context);
    final account = this.account;
    final reminders = this.reminders;

    return ListenableBuilder(
      listenable: Listenable.merge([controller, language]),
      builder: (context, _) {
        final config = controller.config;
        void update(AppThemeConfig next) => controller.config = next;
        final languages = {
          _systemLanguage: l10n.languageSystem,
          for (final MapEntry(key: locale, value: name)
              in LanguageController.available.entries)
            locale.languageCode: name,
        };

        return ShellPage(
          title: l10n.settings,
          children: [
            if (account != null)
              _AccountSection(controller: account, sync: sync),
            AppFormSection(
              header: l10n.settingsGeneral,
              children: [
                _ChoiceRow<String>(
                  icon: AppIcons.language,
                  hue: AppHue.blue,
                  title: l10n.language,
                  value: language.locale?.languageCode ?? _systemLanguage,
                  options: languages,
                  onChanged: (code) => language.locale = code == _systemLanguage
                      ? null
                      : Locale(code),
                ),
              ],
            ),
            AppFormSection(
              header: l10n.settingsDisplay,
              children: [
                AppFormRow(
                  leading: _badge(AppIcons.appearance, AppHue.indigo),
                  title: l10n.appearance,
                  below: AppSegmentedControl<AppThemeMode>(
                    value: controller.mode,
                    options: {
                      AppThemeMode.system: l10n.appearanceSystem,
                      AppThemeMode.light: l10n.appearanceLight,
                      AppThemeMode.dark: l10n.appearanceDark,
                    },
                    onChanged: (mode) => controller.mode = mode,
                  ),
                ),
                _ChoiceRow<AppDensity>(
                  icon: AppIcons.density,
                  hue: AppHue.teal,
                  title: l10n.density,
                  value: config.density,
                  options: {
                    AppDensity.comfortable: l10n.densityComfortable,
                    AppDensity.compact: l10n.densityCompact,
                  },
                  onChanged: (density) =>
                      update(config.copyWith(density: density)),
                ),
                _ChoiceRow<AppSeparation>(
                  icon: AppIcons.separation,
                  hue: AppHue.purple,
                  title: l10n.separation,
                  value: config.separation,
                  options: {
                    AppSeparation.shadow: l10n.separationShadow,
                    AppSeparation.hairline: l10n.separationHairline,
                  },
                  onChanged: (separation) =>
                      update(config.copyWith(separation: separation)),
                ),
                _ChoiceRow<AppShape>(
                  icon: AppIcons.corners,
                  hue: AppHue.orange,
                  title: l10n.corners,
                  value: config.shape,
                  options: {
                    AppShape.rounded: l10n.cornersRounded,
                    AppShape.subtle: l10n.cornersSubtle,
                  },
                  onChanged: (shape) => update(config.copyWith(shape: shape)),
                ),
                _SwitchRow(
                  icon: AppIcons.glass,
                  hue: AppHue.cyan,
                  title: l10n.liquidGlass,
                  subtitle: l10n.liquidGlassHint,
                  value: config.material == AppMaterial.glass,
                  onChanged: (on) => update(
                    config.copyWith(
                      material: on ? AppMaterial.glass : AppMaterial.solid,
                    ),
                  ),
                ),
                if (systemBackdropAvailable)
                  _SwitchRow(
                    icon: AppIcons.window,
                    hue: AppHue.graphite,
                    title: l10n.mica,
                    subtitle: l10n.micaHint,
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
            ),
            if (reminders != null) ...[
              ReminderSettingsSection(
                controller: reminders,
                permission: notificationPermission,
              ),
              DeadlineSettingsSection(controller: reminders),
            ],
            // Where places can be picked, or some were saved there.
            if (TaskServices.maybeOf(context) case TaskServices(
              :final savedPlaces?,
              :final places,
            ) when places != null || savedPlaces.places.isNotEmpty)
              SavedPlacesSection(controller: savedPlaces, places: places),
            if (TaskServices.maybeOf(context)?.places
                case final WindowsPlaces places)
              PlaceWatchSection(places: places),
            if (TaskServices.maybeOf(context)?.places
                case final GeofenceScheduler places)
              PlaceLogSection(places: places),
            _DataSection(store: store),
            AppFormSection(
              header: l10n.importSection,
              footer: l10n.importSectionFooter,
              children: [
                AppFormRow(
                  leading: _badge(AppIcons.importFile, AppHue.yellow),
                  title: l10n.googleImportTitle,
                  chevron: true,
                  onPressed: () => showGoogleImport(
                    context,
                    store: store,
                    client: googleClient,
                  ),
                ),
                AppFormRow(
                  leading: _badge(AppIcons.importFile, AppHue.blue),
                  title: l10n.microsoftImportTitle,
                  onPressed: () => _importMicrosoft(context, store),
                ),
              ],
            ),
            AppFormSection(
              header: l10n.settingsAbout,
              children: const [_VersionRow()],
            ),
          ],
        );
      },
    );
  }
}

Future<void> _importMicrosoft(BuildContext context, TaskStore store) async {
  final l10n = AppLocalizations.of(context);
  final text = await FileDialogs.openText(textFiles);
  if (text == null || !context.mounted) return;
  final lists = parseMicrosoftTodo(text);
  AppToastHost.show(
    context,
    message: lists.isEmpty
        ? l10n.microsoftNothingFound
        : importMessage(
            l10n,
            importMicrosoftTodo(store, lists, now: store.now()),
          ),
  );
}

Widget _badge(IconData icon, AppHue hue) => Builder(
  builder: (context) => AppIconBadge(
    icon: icon,
    accent: context.tokens.colors.hue(hue),
    square: true,
  ),
);

/// A setting with a few options, shown by name and chosen from a menu.
class _ChoiceRow<T extends Object> extends StatelessWidget {
  const _ChoiceRow({
    required this.icon,
    required this.hue,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final IconData icon;
  final AppHue hue;
  final String title;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => AppFormChoiceRow<T>(
    leading: _badge(icon, hue),
    title: title,
    value: value,
    options: options,
    onChanged: onChanged,
  );
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.hue,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final AppHue hue;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return AppFormRow(
      leading: _badge(icon, hue),
      title: title,
      subtitle: subtitle,
      trailing: AppSwitch(
        value: value,
        onChanged: onChanged,
        semanticLabel: title,
      ),
    );
  }
}

/// The Nextcloud account, leading to its own page.
class _AccountSection extends StatelessWidget {
  const _AccountSection({required this.controller, this.sync});

  final AccountController controller;
  final SyncController? sync;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sync = this.sync;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, ?sync]),
      builder: (context, _) {
        final account = controller.account;
        final status = account == null || sync == null
            ? null
            : syncStatusText(l10n, sync);
        return AppFormSection(
          header: l10n.syncSection,
          footer: account == null
              ? null
              : account.folder == null
              ? l10n.syncFooter
              : l10n.syncFooterFolder(account.folder!),
          children: [
            AppFormRow(
              leading: _badge(AppIcons.cloud, AppHue.blue),
              title: account == null
                  ? l10n.accountTitle
                  : l10n.accountSummary(account.user, account.server.host),
              subtitle: account == null
                  ? l10n.accountNotConnected
                  : (status == null || status.isEmpty ? null : status),
              alert:
                  sync != null &&
                  (sync.status == SyncStatus.failed || missesAppFolder(sync)),
              chevron: true,
              onPressed: () => showAccountPage(context, controller: controller),
            ),
          ],
        );
      },
    );
  }
}

/// Backups to and from a file.
class _DataSection extends StatelessWidget {
  const _DataSection({required this.store});

  final TaskStore store;

  Future<void> _export(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final now = store.now();
    final places = TaskServices.maybeOf(context)?.savedPlaces;
    final bool saved;
    try {
      saved = await FileDialogs.saveText(
        exportBackup(store, now: now, places: places?.places),
        suggestedName: backupFileName(now),
        kind: jsonFiles,
      );
    } on SaveFailedException {
      if (context.mounted) {
        AppToastHost.show(context, message: l10n.saveFailed);
      }
      return;
    }
    if (saved && context.mounted) {
      AppToastHost.show(context, message: l10n.backupSaved);
    }
  }

  Future<void> _import(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final places = TaskServices.maybeOf(context)?.savedPlaces;
    final text = await FileDialogs.openText(jsonFiles);
    if (text == null || !context.mounted) return;
    AppToastHost.show(context, message: _importFrom(text, l10n, places));
  }

  String _importFrom(
    String text,
    AppLocalizations l10n,
    SavedPlacesController? places,
  ) {
    try {
      return importMessage(
        l10n,
        importBackup(store, parseBackup(text), places: places),
      );
    } on BackupTooNewException {
      return l10n.backupTooNew;
    } on FormatException {
      return l10n.backupNotReadable;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final backups = TaskServices.maybeOf(context)?.backups;
    return AppFormSection(
      header: l10n.dataSection,
      footer: l10n.backupHint,
      children: [
        if (backups != null)
          ListenableBuilder(
            listenable: backups,
            builder: (context, _) => AppFormRow(
              leading: _badge(AppIcons.backups, AppHue.teal),
              title: l10n.autoBackupTitle,
              value: autoBackupValue(l10n, backups.settings),
              chevron: true,
              onPressed: () => showBackups(context, backups: backups),
            ),
          ),
        AppFormRow(
          leading: _badge(AppIcons.exportFile, AppHue.green),
          title: l10n.backupExport,
          onPressed: () => _export(context),
        ),
        AppFormRow(
          leading: _badge(AppIcons.importFile, AppHue.green),
          title: l10n.backupImport,
          onPressed: () => _import(context),
        ),
      ],
    );
  }
}

/// The app's version, as the platform reports it.
class _VersionRow extends StatefulWidget {
  const _VersionRow();

  @override
  State<_VersionRow> createState() => _VersionRowState();
}

class _VersionRowState extends State<_VersionRow> {
  // PackageInfo caches the answer itself, so asking per page costs nothing.
  late final Future<String?> _version = PackageInfo.fromPlatform()
      .then<String?>(
        (info) => info.buildNumber.isEmpty
            ? info.version
            : '${info.version} (${info.buildNumber})',
      )
      // Shown without a version rather than failing where the platform
      // cannot tell, e.g. in a test without a mock.
      .catchError((Object _) => null);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder<String?>(
      future: _version,
      builder: (context, snapshot) => AppFormRow(
        leading: _badge(AppIcons.about, AppHue.graphite),
        title: l10n.settingsVersion,
        value: snapshot.data ?? '',
      ),
    );
  }
}
