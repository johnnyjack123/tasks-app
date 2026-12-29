import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:todo_app/app.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/reminders/reminder_scheduler.dart';
import 'package:todo_app/features/reminders/reminder_settings_section.dart';
import 'package:todo_app/features/settings/language_controller.dart';
import 'package:todo_app/features/shell/task_links.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:todo_app/features/sync/sync_controller.dart';
import 'package:todo_app/features/tasks/data/sample_data.dart';
import 'package:todo_app/features/shell/sidebar.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/platform/wallpaper_backdrop.dart';
import 'package:todo_app/platform/window_chrome.dart';

/// Fixed "now" so date labels and smart lists are deterministic.
final DateTime testNow = DateTime(2026, 12, 8, 10);

/// Loads the real fonts; the test default (Ahem) renders boxes, which makes
/// goldens useless for judging the design. Once per test file, from
/// `setUpAll`.
///
/// Since Flutter 3.50 every font loaded announces itself a moment later
/// with a system fonts message; text on screen by then schedules a relayout
/// frame, which a test that ends after its last pump leaves running ("An
/// animation is still running"). So the fonts load before any widget
/// exists, and the messages arrive while nothing listens.
Future<void> loadAppFonts() => _appFonts ??= _loadAppFonts();

Future<void>? _appFonts;

Future<void> _loadAppFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<ByteData> asset(String path) => rootBundle.load(path);

  final inter = FontLoader('Inter')
    ..addFont(asset('assets/fonts/inter/Inter-Regular.ttf'))
    ..addFont(asset('assets/fonts/inter/Inter-Medium.ttf'))
    ..addFont(asset('assets/fonts/inter/Inter-SemiBold.ttf'))
    ..addFont(asset('assets/fonts/inter/Inter-Bold.ttf'));
  await inter.load();

  final icons = FontLoader('packages/cupertino_icons/CupertinoIcons')
    ..addFont(asset('packages/cupertino_icons/assets/CupertinoIcons.ttf'));
  await icons.load();

  // Android's date and time pickers draw Material's icons.
  final material = FontLoader('MaterialIcons')
    ..addFont(asset('fonts/MaterialIcons-Regular.otf'));
  await material.load();

  // A timer runs after the messages' handlers, which take microtasks only.
  await Future<void>.delayed(Duration.zero);
}

TaskStore testStore({DateTime Function()? clock}) =>
    createSampleStore(clock: clock ?? () => testNow);

/// Pumps the full app at [size] in German.
Future<TaskStore> pumpTestApp(
  WidgetTester tester, {
  Size size = const Size(1100, 720),
  AppThemeMode mode = AppThemeMode.light,
  ThemeController? themeController,
  LanguageController? languageController,
  AccountController? accountController,
  SyncController? syncController,
  ReminderSettingsController? reminderSettings,
  NotificationPermission? notificationPermission,
  TaskLinks? taskLinks,
  WindowControls? windowControls,
  bool systemBackdropAvailable = false,
  WallpaperBackdrop? wallpaper,
  DateTime Function()? clock,

  /// Receives the links the app opens; by default they open nowhere.
  void Function(Uri url)? openLink,

  /// Puts widgets around the app, e.g. services it reads from the tree.
  Widget Function(Widget app)? wrap,
  TaskStore? store,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);

  // A fixed version, so the settings look the same whatever the release.
  PackageInfo.setMockInitialValues(
    appName: 'Tasks',
    packageName: 'todo_app',
    version: '1.0.0',
    buildNumber: '1',
    buildSignature: '',
  );
  store ??= testStore(clock: clock);
  final app = TodoApp(
    store: store,
    themeController: themeController ?? ThemeController(mode: mode),
    languageController: languageController ?? LanguageController(),
    accountController: accountController,
    syncController: syncController,
    reminderSettings: reminderSettings,
    notificationPermission: notificationPermission,
    taskLinks: taskLinks,
    windowControls: windowControls,
    systemBackdropAvailable: systemBackdropAvailable,
    wallpaper: wallpaper,
    openLink: (url) async => openLink?.call(url),
  );
  await tester.pumpWidget(wrap == null ? app : wrap(app));
  await tester.pumpAndSettle();
  return store;
}

/// Taps a list or smart list in the sidebar (names also appear as section
/// headers in the content pane).
Future<void> tapSidebar(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(Sidebar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}
