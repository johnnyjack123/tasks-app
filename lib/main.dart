import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app.dart';
import 'design/design.dart';
import 'features/google/google_client_controller.dart';
import 'features/settings/app_settings_store.dart';
import 'features/settings/language_controller.dart';
import 'features/sync/nextcloud_account.dart';
import 'features/sync/sync_controller.dart';
import 'features/tasks/data/sample_data.dart';
import 'features/tasks/data/task_database.dart';
import 'features/tasks/data/task_persistence.dart';
import 'features/tasks/data/task_store.dart';
import 'features/tasks/domain/models.dart';
import 'l10n/app_localizations.dart';
import 'platform/desktop_window.dart';
import 'platform/secret_cipher.dart';
import 'platform/wallpaper_backdrop.dart';

/// Starts with the built-in sample data instead of the database, for demos
/// and screenshots: `flutter run --dart-define=DEMO=true`.
const bool _demo = bool.fromEnvironment('DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Before the first frame, so glass panels never switch rims mid-way.
  await AppGlassShader.load();
  // Android before 15 keeps the app out from under the system bars unless
  // asked; the panes pad themselves (MediaQuery.padding).
  if (defaultTargetPlatform == TargetPlatform.android) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  final themeController = ThemeController();
  final languageController = LanguageController();
  final cipher = SecretCipher.forPlatform();
  final accountController = cipher == null ? null : AccountController();
  final googleClient = GoogleClientController();

  final db = _demo ? null : TaskDatabase.open();
  if (db != null) {
    final settings = AppSettingsStore(db);
    await settings.bindTheme(themeController);
    await settings.bindLanguage(languageController);
    if (cipher != null) {
      await settings.bindAccount(accountController!, cipher);
    }
    await settings.bindGoogleClient(googleClient);
  }

  final window = await DesktopWindow.initialize(
    title: appName,
    size: const Size(1100, 720),
    minimumSize: const Size(360, 480),
  );
  final wallpaper = window == null ? null : WindowsWallpaperBackdrop.create();

  TodoApp app(TaskStore store, {SyncController? sync}) => TodoApp(
    store: store,
    syncController: sync,
    themeController: themeController,
    languageController: languageController,
    accountController: accountController,
    googleClient: googleClient,
    windowControls: window,
    systemBackdropAvailable: wallpaper != null,
    wallpaper: wallpaper,
  );

  if (db == null) {
    runApp(app(createSampleStore()));
    return;
  }

  final persistence = await TaskPersistence.open(db);
  final store = persistence.createStore();
  if (store.lists.isEmpty) {
    final l10n = lookupAppLocalizations(
      languageController.resolve(PlatformDispatcher.instance.locales),
    );
    store.addList(name: l10n.defaultListName, color: ListColor.blue);
  }

  // The demo data above never syncs; only the real database does.
  final sync = accountController == null
      ? null
      : (SyncController.forPersistence(
          accounts: accountController,
          persistence: persistence,
        )..start());

  runApp(
    _FlushOnExit(
      persistence: persistence,
      child: app(store, sync: sync),
    ),
  );
}

/// Makes sure pending writes reach the disk before the window closes or the
/// app goes to the background.
class _FlushOnExit extends StatefulWidget {
  const _FlushOnExit({required this.persistence, required this.child});

  final TaskPersistence persistence;
  final Widget child;

  @override
  State<_FlushOnExit> createState() => _FlushOnExitState();
}

class _FlushOnExitState extends State<_FlushOnExit> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onExitRequested: () async {
        await widget.persistence.flush();
        return AppExitResponse.exit;
      },
      onHide: widget.persistence.flush,
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
