import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import 'design/design.dart';
import 'features/google/google_client_controller.dart';
import 'features/reminders/reminder_scheduler.dart';
import 'features/reminders/reminder_settings_section.dart';
import 'features/shell/task_links.dart';
import 'features/settings/language_controller.dart';
import 'features/shell/app_shell.dart';
import 'features/sync/nextcloud_account.dart';
import 'features/sync/sync_controller.dart';
import 'features/tasks/data/task_store.dart';
import 'features/tasks/ui/task_view_controller.dart';
import 'features/widget/home_widget.dart';
import 'l10n/app_localizations.dart';
import 'platform/open_url.dart';
import 'platform/wallpaper_backdrop.dart';
import 'platform/window_chrome.dart';

/// The app's name, the same in every language, like any product name.
const appName = 'Tasks';

/// Root widget: localization, theme, window chrome and the app shell.
class TodoApp extends StatelessWidget {
  const TodoApp({
    super.key,
    required this.store,
    required this.themeController,
    required this.languageController,
    this.accountController,
    this.googleClient,
    this.syncController,
    this.reminderSettings,
    this.notificationPermission,
    this.taskLinks,
    this.view,
    this.windowControls,
    this.systemBackdropAvailable = false,
    this.wallpaper,
    this.openLink = openUrl,
  });

  final TaskStore store;
  final ThemeController themeController;
  final LanguageController languageController;

  /// Null where the account cannot be stored safely; see [AppShell].
  final AccountController? accountController;
  final GoogleClientController? googleClient;
  final SyncController? syncController;

  /// Null where reminders are not supported; see [AppShell].
  final ReminderSettingsController? reminderSettings;
  final NotificationPermission? notificationPermission;
  final TaskLinks? taskLinks;

  /// See [AppShell.view].
  final TaskViewController? view;

  /// Set when the app draws its own title bar.
  final WindowControls? windowControls;

  /// Whether the window can show Mica; see [AppThemeHost].
  final bool systemBackdropAvailable;

  /// What Mica shows; without it Mica is a plain tint.
  final WallpaperBackdrop? wallpaper;

  /// Opens links in task titles and notes.
  final Future<void> Function(Uri url) openLink;

  @override
  Widget build(BuildContext context) {
    final controls = windowControls;
    return ListenableBuilder(
      listenable: languageController,
      builder: (context, _) => _app(controls),
    );
  }

  Widget _app(WindowControls? controls) {
    return CupertinoApp(
      debugShowCheckedModeBanner: false,
      // Null follows the system.
      locale: languageController.locale,
      title: appName,
      scrollBehavior: const AppScrollBehavior(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // The theme is applied in builder rather than via `theme:` because it
      // depends on MediaQuery (system brightness, reduced motion), which only
      // exists below CupertinoApp.
      builder: (context, child) {
        // Above the navigator so toasts and caption buttons stay visible and
        // usable over modals.
        Widget content = AppLinkOpener(
          open: openLink,
          child: AppToastHost(child: child ?? const SizedBox.shrink()),
        );
        if (controls != null) {
          content = WindowChrome(
            controls: controls,
            child: Stack(
              children: [
                Positioned.fill(child: content),
                const PositionedDirectional(
                  top: 0,
                  end: 0,
                  child: WindowCaptionButtons(),
                ),
              ],
            ),
          );
        }
        return AppThemeHost(
          controller: themeController,
          systemBackdropAvailable: systemBackdropAvailable,
          // Phones: status and navigation bar icons that read on the
          // app's background, which runs under the transparent bars.
          child: Builder(
            builder: (context) => AnnotatedRegion<SystemUiOverlayStyle>(
              value:
                  (context.tokens.brightness == Brightness.dark
                          ? SystemUiOverlayStyle.light
                          : SystemUiOverlayStyle.dark)
                      .copyWith(
                        statusBarColor: const Color(0x00000000),
                        systemNavigationBarColor: const Color(0x00000000),
                        systemNavigationBarContrastEnforced: false,
                      ),
              child: content,
            ),
          ),
        );
      },
      home: Builder(
        builder: (context) {
          final tokens = context.tokens;
          // Needs the theme and localizations for its labels and colours.
          final shell = HomeWidgetSnapshot(
            store: store,
            child: AppShell(
              store: store,
              themeController: themeController,
              languageController: languageController,
              accountController: accountController,
              googleClient: googleClient,
              syncController: syncController,
              reminderSettings: reminderSettings,
              notificationPermission: notificationPermission,
              taskLinks: taskLinks,
              view: view,
              systemBackdropAvailable: systemBackdropAvailable,
            ),
          );
          if (!tokens.hasSystemBackdrop) {
            return ColoredBox(color: tokens.colors.canvas, child: shell);
          }
          // The backdrop shows where the panes leave the window uncovered:
          // behind the sidebar.
          final wallpaper = this.wallpaper;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (wallpaper == null)
                const AppWallpaperBackdrop(image: null, region: null)
              else
                ListenableBuilder(
                  listenable: wallpaper,
                  builder: (context, _) => AppWallpaperBackdrop(
                    image: wallpaper.image,
                    region: wallpaper.region,
                    active: wallpaper.active,
                  ),
                ),
              shell,
            ],
          );
        },
      ),
    );
  }
}
