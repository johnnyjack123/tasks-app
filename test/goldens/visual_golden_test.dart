@Tags(['golden'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/design/gallery/design_gallery.dart';
import 'package:todo_app/features/attachments/attachment_service.dart';
import 'package:todo_app/features/backup/auto_backup.dart';
import 'package:todo_app/features/backup/backup.dart';
import 'package:todo_app/features/backup/backup_folder.dart';
import 'package:todo_app/features/reminders/geofences.dart';
import 'package:todo_app/features/reminders/reminder_scheduler.dart';
import 'package:todo_app/features/reminders/reminder_settings_section.dart';
import 'package:todo_app/features/reminders/saved_places.dart';
import 'package:todo_app/features/settings/language_controller.dart';
import 'package:todo_app/features/shell/shell_page.dart';
import 'package:todo_app/features/shell/task_services.dart';
import 'package:todo_app/features/sync/nextcloud_account.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/features/tasks/ui/task_row.dart';
import 'package:todo_app/platform/app_files.dart';
import 'package:todo_app/platform/wallpaper_backdrop.dart';

import '../helpers/memory_backup_folder.dart';
import '../helpers/test_app.dart';

/// Renders the gallery and the app with real fonts for visual review.
///
/// Regenerate with `flutter test --update-goldens --tags golden`. Font
/// rasterization differs between operating systems, so goldens are only
/// comparable on the OS that generated them (currently Windows).
void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  setUpAll(loadAppFonts);

  // flutter_test draws shadows without blur by default; goldens are for
  // judging the design, so render them as the app does. The flag must be
  // restored before the test ends.
  void testGolden(
    String description,
    WidgetTesterCallback body, {
    TargetPlatformVariant? variant,
  }) {
    testWidgets(description, (tester) async {
      debugDisableShadows = false;
      try {
        await body(tester);
      } finally {
        debugDisableShadows = true;
      }
    }, variant: variant ?? windows);
  }

  for (final config in const [
    AppThemeConfig(),
    AppThemeConfig(
      density: AppDensity.compact,
      separation: AppSeparation.hairline,
      shape: AppShape.subtle,
    ),
  ]) {
    final name =
        '${config.density.name}_${config.separation.name}_${config.shape.name}';

    testGolden('gallery $name', (tester) async {
      tester.view.physicalSize = const Size(1500, 8400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        CupertinoApp(
          debugShowCheckedModeBanner: false,
          home: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: DesignGalleryPane(
                  brightness: Brightness.light,
                  config: config,
                ),
              ),
              Expanded(
                child: DesignGalleryPane(
                  brightness: Brightness.dark,
                  config: config,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(Row).first,
        matchesGoldenFile('gallery_$name.png'),
      );
    });
  }

  for (final mode in [AppThemeMode.light, AppThemeMode.dark]) {
    testGolden('app today ${mode.name}', (tester) async {
      await pumpTestApp(tester, mode: mode);
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('app_today_${mode.name}.png'),
      );
    });

    testGolden('app details ${mode.name}', (tester) async {
      await pumpTestApp(tester, mode: mode);
      await tapSidebar(tester, 'Privat');
      final row = find.ancestor(
        of: find.text('Steuererklärung 2025 abschließen'),
        matching: find.byType(TaskRow),
      );
      await tester.tapAt(tester.getRect(row).center);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('app_details_${mode.name}.png'),
      );
    });

    testGolden('app list ${mode.name}', (tester) async {
      await pumpTestApp(tester, mode: mode);
      await tapSidebar(tester, 'Privat');
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('app_list_${mode.name}.png'),
      );
    });
  }

  testGolden('app scheduled narrow', (tester) async {
    await pumpTestApp(tester, size: const Size(390, 760));
    await tapSidebar(tester, 'Geplant');
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('app_scheduled_narrow.png'),
    );
  });

  testGolden('app context menu', (tester) async {
    await pumpTestApp(tester);
    await tapSidebar(tester, 'Arbeit');
    await tester.tap(
      find.text('Feedback zum Konzept geben'),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('app_context_menu.png'),
    );
  });

  Future<void> openSettings(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  testGolden('settings in English, light', (tester) async {
    await pumpTestApp(
      tester,
      languageController: LanguageController(locale: const Locale('en')),
      accountController: AccountController(
        account: NextcloudAccount(
          server: Uri.parse('https://cloud.example.com'),
          user: 'anna',
          password: 'secret',
        ),
      ),
    );
    await openSettings(tester);
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('settings_en_light.png'),
    );
  });

  testGolden('settings scrolled down, the title in the bar, dark', (
    tester,
  ) async {
    await pumpTestApp(tester, mode: AppThemeMode.dark);
    await openSettings(tester);
    await tester.ensureVisible(find.text('Daten'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('settings_data_dark.png'),
    );
  });

  testGolden('a settings menu, light', (tester) async {
    await pumpTestApp(tester);
    await openSettings(tester);
    await tester.tap(find.text('Dichte'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('settings_menu_light.png'),
    );
  });

  testGolden('Google import page, light', (tester) async {
    await pumpTestApp(tester);
    await openSettings(tester);
    await tester.ensureVisible(find.text('Aus Google Tasks importieren'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aus Google Tasks importieren'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('google_import_light.png'),
    );
  });

  testGolden('reminder settings, blocked by the system, dark', (tester) async {
    await pumpTestApp(
      tester,
      mode: AppThemeMode.dark,
      reminderSettings: ReminderSettingsController(),
      notificationPermission: _DeniedPermission(),
    );
    await openSettings(tester);
    await tester.ensureVisible(find.text('Erinnerungen'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('reminder_settings_dark.png'),
    );
  });

  testGolden('account page, light', (tester) async {
    await pumpTestApp(tester, accountController: AccountController());
    await openSettings(tester);
    await tester.tap(find.text('Mit Nextcloud verbinden'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('account_light.png'),
    );
  });

  testGolden('account page with an error, dark', (tester) async {
    await pumpTestApp(
      tester,
      mode: AppThemeMode.dark,
      accountController: AccountController(
        check: (_) async =>
            (result: ConnectionResult.unauthorized, userId: null),
      ),
    );
    await openSettings(tester);
    await tester.tap(find.text('Mit Nextcloud verbinden'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(ShellPage).last,
      matching: find.byType(CupertinoTextField),
    );
    await tester.enterText(fields.at(0), 'http://cloud.example.com');
    await tester.enterText(fields.at(1), 'anna');
    await tester.enterText(fields.at(2), 'wrong');
    await tester.tap(find.text('Verbinden'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('account_error_dark.png'),
    );
  });

  // Where the app's files went, right after signing in.
  Future<void> signIn(WidgetTester tester) async {
    await openSettings(tester);
    await tester.tap(find.text('Mit Nextcloud verbinden'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(ShellPage).last,
      matching: find.byType(CupertinoTextField),
    );
    await tester.enterText(fields.at(0), 'https://cloud.example.com');
    await tester.enterText(fields.at(1), 'anna');
    await tester.enterText(fields.at(2), 'app-password');
    await tester.ensureVisible(find.text('Verbinden'));
    await tester.tap(find.text('Verbinden'));
    await tester.pumpAndSettle();
  }

  AccountController connecting(String folder) => AccountController(
    check: (_) async => (result: ConnectionResult.connected, userId: 'anna'),
    setUpFolder: (_) async => folder,
  );

  testGolden('app folder notice after signing in, light', (tester) async {
    final accounts = connecting('Tasks');
    await pumpTestApp(tester, accountController: accounts);
    await signIn(tester);
    expect(accounts.account?.folder, 'Tasks');
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('app_folder_notice_light.png'),
    );
  });

  testGolden(
    'app folder notice on a phone, a numbered folder, dark',
    (tester) async {
      await pumpTestApp(
        tester,
        mode: AppThemeMode.dark,
        size: const Size(390, 760),
        accountController: connecting('Tasks (2)'),
      );
      await signIn(tester);
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('app_folder_notice_phone_dark.png'),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testGolden('app details attachments light', (tester) async {
    final dir = Directory.systemTemp.createTempSync('golden_attachments');
    addTearDown(() => dir.deleteSync(recursive: true));
    final pdf = File('${dir.path}${Platform.pathSeparator}Belege.pdf')
      ..writeAsBytesSync(List.filled(48213, 0));
    final store = testStore()
      ..updateTask(
        't2',
        attachments: [
          Attachment(
            name: 'Belege.pdf',
            pendingPath: pdf.path,
            mimeType: 'application/pdf',
            size: 48213,
          ),
          Attachment(
            name: 'Spendenquittung Rotes Kreuz 2025.jpg',
            url: Uri.parse('https://cloud.example.com/f/quittung.jpg'),
            mimeType: 'image/jpeg',
            size: 1834000,
          ),
        ],
        location: const TaskLocation(
          title: 'Finanzamt, Hauptstraße 12',
          latitude: 52.5,
          longitude: 13.4,
        ),
      );
    await pumpTestApp(
      tester,
      size: const Size(1100, 1200),
      store: store,
      wrap: (app) => TaskServices(
        attachments: AttachmentService(
          store: store,
          files: AppFiles(AppFileRoots(dir.path)),
        ),
        child: app,
      ),
    );
    await tapSidebar(tester, 'Privat');
    final row = find.ancestor(
      of: find.text('Steuererklärung 2025 abschließen'),
      matching: find.byType(TaskRow),
    );
    await tester.tapAt(tester.getRect(row).center);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('app_details_attachments_light.png'),
    );
  });

  testGolden('app list editor dark', (tester) async {
    await pumpTestApp(tester, mode: AppThemeMode.dark);
    await tapSidebar(tester, 'Urlaub Portugal');
    await tester.tap(find.bySemanticsLabel('Listeninfo …'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('app_list_editor_dark.png'),
    );
  });

  // Rows one finger tall with the title level with its circle, and the
  // buttons a swipe toward the start uncovers.
  testGolden(
    'app list on a phone, flags in view and the + button',
    (tester) async {
      await pumpTestApp(tester, size: const Size(390, 760));
      await tapSidebar(tester, 'Privat');
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('app_list_phone.png'),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  // Long titles and notes stop after two lines, the end of the second
  // fading out; the title opened for editing shows all of it.
  testGolden(
    'long titles on a phone, cut after two lines, one opened in full',
    (tester) async {
      final store = await pumpTestApp(tester, size: const Size(390, 760));
      store.updateTask(
        't4',
        title:
            'Fahrrad zur Inspektion bringen, vorher Luft aufpumpen und die '
            'Kette ölen, sonst nimmt die Werkstatt es nicht an',
        notes:
            'Termin am Vormittag, Rechnung vom letzten Mal mitnehmen, nach '
            'dem Licht vorne fragen und ob die Bremsen neue Beläge brauchen',
      );
      const opened =
          'Geburtstagsgeschenk für Anna, am besten etwas zum Lesen oder '
          'Karten für das Konzert im Frühjahr, wenn es die noch gibt';
      store.updateTask('t3', title: opened);
      await tapSidebar(tester, 'Privat');
      final row = find.ancestor(
        of: find.text(opened),
        matching: find.byType(TaskRow),
      );
      await tester.tapAt(tester.getRect(row).center);
      await tester.pump(TaskRow.doubleTapWindow);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('long_titles_phone.png'),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testGolden(
    'details page coming in under the finger on a phone',
    (tester) async {
      await pumpTestApp(tester, size: const Size(390, 760));
      await tapSidebar(tester, 'Privat');
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Fahrrad zur Inspektion bringen')),
      );
      for (var i = 0; i < 16; i++) {
        await gesture.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('app_details_phone_turning.png'),
      );
      await gesture.up();
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testGolden(
    'details page on a phone',
    (tester) async {
      await pumpTestApp(tester, size: const Size(390, 760));
      await tapSidebar(tester, 'Privat');
      await tester.timedDragFrom(
        tester.getCenter(find.text('Fahrrad zur Inspektion bringen')),
        const Offset(-250, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('app_details_phone.png'),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  group('saved places on a phone', () {
    const geofences = MethodChannel('todo_app/geofences');
    final android = TargetPlatformVariant.only(TargetPlatform.android);
    SavedPlacesController saved() => SavedPlacesController(const [
      SavedPlace(
        name: 'Zuhause',
        latitude: 51.0504,
        longitude: 13.7373,
        address: 'Altmarkt 1, 01067 Dresden',
      ),
      SavedPlace(
        name: 'Büro',
        latitude: 51.0459,
        longitude: 13.7380,
        address: 'Prager Straße 10, 01069 Dresden',
      ),
    ]);

    Future<TaskStore> pumpWithPlaces(
      WidgetTester tester, {
      AppThemeMode mode = AppThemeMode.light,
    }) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(geofences, (call) async {
            return switch (call.method) {
              'hasPermission' => true,
              'search' => [
                {
                  'title': 'Wochenmarkt, Altmarkt 3, 01067 Dresden',
                  'latitude': 51.0502,
                  'longitude': 13.7381,
                },
              ],
              _ => null,
            };
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(geofences, null),
      );
      final store = testStore();
      await pumpTestApp(
        tester,
        size: const Size(390, 760),
        mode: mode,
        store: store,
        wrap: (app) => TaskServices(
          places: GeofenceScheduler(store: store, body: (list, task) => ''),
          savedPlaces: saved(),
          child: app,
        ),
      );
      return store;
    }

    for (final (mode, placed) in [
      (AppThemeMode.light, true),
      (AppThemeMode.dark, false),
    ]) {
      final name = placed ? 'place' : 'no_place';
      testGolden(
        'a row like the others in the details: $name, ${mode.name}',
        (tester) async {
          final store = await pumpWithPlaces(tester, mode: mode);
          if (placed) {
            final task = store.taskById('t12')!;
            store.updateTask(
              task.id,
              location: saved().places.first.toLocation(),
            );
          }
          await tapSidebar(tester, 'Einkaufen');
          await tester.timedDragFrom(
            tester.getCenter(find.text('Tomaten')),
            const Offset(-250, 0),
            const Duration(milliseconds: 300),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.text(placed ? 'Bei Ankunft: Zuhause' : 'Ort'),
          );
          await tester.pumpAndSettle();
          await expectLater(
            find.byType(CupertinoApp),
            matchesGoldenFile('details_${name}_phone_${mode.name}.png'),
          );
        },
        variant: android,
      );
    }

    testGolden('choosing a place, a found one about to be saved, light', (
      tester,
    ) async {
      await pumpWithPlaces(tester);
      await tapSidebar(tester, 'Einkaufen');
      await tester.timedDragFrom(
        tester.getCenter(find.text('Tomaten')),
        const Offset(-250, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Ort'));
      await tester.tap(find.text('Ort'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(CupertinoTextField, 'Adresse oder Ort'),
        'Wochenmarkt',
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wochenmarkt, Altmarkt 3, 01067 Dresden'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ort speichern'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(CupertinoTextField, 'z. B. Zuhause'),
        'Markt',
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('location_saving_phone.png'),
      );
    }, variant: android);

    testGolden('in the settings, dark', (tester) async {
      await pumpWithPlaces(tester, mode: AppThemeMode.dark);
      await tester.tap(find.bySemanticsLabel('Einstellungen'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Büro'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('saved_places_phone_dark.png'),
      );
    }, variant: android);

    testGolden('a new one from the settings, light', (tester) async {
      await pumpWithPlaces(tester);
      await tester.tap(find.bySemanticsLabel('Einstellungen'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Ort hinzufügen'));
      await tester.tap(find.text('Ort hinzufügen'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(CupertinoTextField, 'Adresse oder Ort'),
        'Wochenmarkt',
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wochenmarkt, Altmarkt 3, 01067 Dresden'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(CupertinoTextField, 'z. B. Zuhause'),
        'Markt',
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('place_new_phone.png'),
      );
    }, variant: android);
  });

  testGolden(
    'quick add sheet on a phone, dark',
    (tester) async {
      await pumpTestApp(
        tester,
        size: const Size(390, 760),
        mode: AppThemeMode.dark,
      );
      await tapSidebar(tester, 'Privat');
      await tester.tap(find.bySemanticsLabel('Neue Aufgabe'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, 'Fenster putzen');
      await tester.tap(find.bySemanticsLabel('Notizen hinzufügen'));
      await tester.tap(find.bySemanticsLabel('Markieren').last);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('quick_add_phone_dark.png'),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testGolden('the times below the time field in the details, light', (
    tester,
  ) async {
    final store = await pumpTestApp(tester);
    store.updateTask('t1', dueDate: testNow, dueTime: const DayTime(14, 30));
    await tapSidebar(tester, 'Privat');
    final row = find.ancestor(
      of: find.text(store.taskById('t1')!.title),
      matching: find.byType(TaskRow),
    );
    await tester.tapAt(tester.getRect(row).center);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(AppTimeField));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AppTimeField));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('time_list_light.png'),
    );
  });

  testGolden('quick add dialog on a desktop with the calendar below its '
      'button, dark', (tester) async {
    await pumpTestApp(tester, mode: AppThemeMode.dark);
    await tapSidebar(tester, 'Privat');
    await tester.tap(find.bySemanticsLabel('Neue Aufgabe').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'Fenster putzen');
    await tester.tap(find.bySemanticsLabel('Datum festlegen'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('quick_add_desktop_dark.png'),
    );
  });

  testGolden(
    "Android's date picker in the quick add, light",
    (tester) async {
      await pumpTestApp(tester, size: const Size(390, 760));
      await tapSidebar(tester, 'Privat');
      await tester.tap(find.bySemanticsLabel('Neue Aufgabe'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Datum festlegen'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('date_picker_phone.png'),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testGolden(
    "Android's time wheels in the quick add, dark",
    (tester) async {
      await pumpTestApp(
        tester,
        size: const Size(390, 760),
        mode: AppThemeMode.dark,
      );
      await tapSidebar(tester, 'Privat');
      await tester.tap(find.bySemanticsLabel('Neue Aufgabe'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Datum festlegen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Uhrzeit'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('time_picker_phone_dark.png'),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testGolden(
    'a menu as a sheet on a phone',
    (tester) async {
      await pumpTestApp(tester, size: const Size(390, 760));
      final privat = find.text('Privat');
      final finger = await tester.startGesture(tester.getCenter(privat));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await finger.up();
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('menu_sheet_phone.png'),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testGolden(
    'list info as a sheet on a phone, dark',
    (tester) async {
      await pumpTestApp(
        tester,
        size: const Size(390, 760),
        mode: AppThemeMode.dark,
      );
      final privat = find.text('Privat');
      final finger = await tester.startGesture(tester.getCenter(privat));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await finger.up();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Listeninfo …'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('list_editor_phone_dark.png'),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  // Phones get their own type scale and greys; the sidebar is the start page.
  testGolden(
    'app sidebar on a phone',
    (tester) async {
      await pumpTestApp(tester, size: const Size(390, 760));
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('app_sidebar_phone.png'),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testGolden(
    'app list on a phone, dark',
    (tester) async {
      await pumpTestApp(
        tester,
        size: const Size(390, 760),
        mode: AppThemeMode.dark,
      );
      await tapSidebar(tester, 'Privat');
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('app_list_phone_dark.png'),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  // Halfway back to the sidebar, held by the finger: the list slides off
  // over the sidebar, which drifts in from the start and brightens.
  testGolden(
    'app page turning on a phone',
    (tester) async {
      await pumpTestApp(tester, size: const Size(390, 760));
      await tapSidebar(tester, 'Privat');
      final gesture = await tester.startGesture(const Offset(120, 600));
      for (var i = 0; i < 16; i++) {
        await gesture.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('app_page_turn_phone.png'),
      );
      await gesture.up();
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testGolden('app details narrow', (tester) async {
    await pumpTestApp(tester, size: const Size(390, 760));
    await tapSidebar(tester, 'Einkaufen');
    await tester.tap(
      find.text('Kaffeebohnen'),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Details anzeigen'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('app_details_narrow.png'),
    );
  });

  testGolden('app completed section dark', (tester) async {
    await pumpTestApp(tester, mode: AppThemeMode.dark);
    await tapSidebar(tester, 'Privat');
    await tester.tap(find.bySemanticsLabel('2 erledigte Aufgaben'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('app_completed_dark.png'),
    );
  });

  testGolden('app drag gap light', (tester) async {
    await pumpTestApp(tester);
    await tapSidebar(tester, 'Arbeit');
    final target = tester.getRect(
      find.ancestor(
        of: find.text('Feedback zum Konzept geben'),
        matching: find.byType(TaskRow),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Reisekosten einreichen')),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, -8));
    await tester.pump();
    await gesture.moveTo(target.center + const Offset(-120, 0));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('app_drag_gap_light.png'),
    );
    await gesture.up();
    await tester.pumpAndSettle();
  });

  group('Mica', () {
    /// A colourful wallpaper, smooth as the real one is after its blur.
    WallpaperBackdrop wallpaper() {
      const size = Size(480, 270);
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            size.bottomRight(Offset.zero),
            const [
              Color(0xFFE0457B),
              Color(0xFF6A5ACD),
              Color(0xFF1E90FF),
              Color(0xFF20B2AA),
            ],
            const [0, 0.35, 0.7, 1],
          ),
      );
      final image = recorder.endRecording().toImageSync(480, 270);
      return WallpaperBackdrop(
        image: image,
        region: const Rect.fromLTWH(40, 30, 330, 216),
      );
    }

    for (final mode in [AppThemeMode.light, AppThemeMode.dark]) {
      testGolden('sidebar over the wallpaper, ${mode.name}', (tester) async {
        await pumpTestApp(
          tester,
          themeController: ThemeController(
            mode: mode,
            config: const AppThemeConfig(backdrop: AppWindowBackdrop.system),
          ),
          systemBackdropAvailable: true,
          wallpaper: wallpaper(),
        );
        await expectLater(
          find.byType(CupertinoApp),
          matchesGoldenFile('mica_${mode.name}.png'),
        );
      });
    }
  });

  group('Liquid Glass', () {
    ThemeController glass(AppThemeMode mode) => ThemeController(
      mode: mode,
      config: const AppThemeConfig(material: AppMaterial.glass),
    );

    testGolden('context menu over the sidebar', (tester) async {
      await pumpTestApp(tester, themeController: glass(AppThemeMode.light));
      await tester.tap(
        find.text('Einkaufen').first,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('glass_menu_light.png'),
      );
    });

    testGolden('floating details and toast, dark', (tester) async {
      await pumpTestApp(
        tester,
        size: const Size(390, 760),
        themeController: glass(AppThemeMode.dark),
      );
      await tapSidebar(tester, 'Einkaufen');
      await tester.tap(
        find.text('Kaffeebohnen'),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Details anzeigen'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('glass_details_dark.png'),
      );
    });

    testGolden('toast over the list, light', (tester) async {
      await pumpTestApp(tester, themeController: glass(AppThemeMode.light));
      await tapSidebar(tester, 'Arbeit');
      await tester.tap(
        find.text('Feedback zum Konzept geben'),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aufgabe löschen'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('glass_toast_light.png'),
      );
    });
  });

  group('automatic backups', () {
    Future<(TaskStore, AutoBackup)> pumpWithBackups(
      WidgetTester tester, {
      AppThemeMode mode = AppThemeMode.light,
    }) async {
      final store = testStore();
      final folder = MemoryFolder();
      final backups = AutoBackup(
        store: store,
        folderFor: (_) => folder,
        settings: const AutoBackupSettings(enabled: true),
        clock: () => testNow,
      );
      for (final (days, beforeRestore) in [(9, false), (2, true), (1, false)]) {
        final at = testNow.subtract(Duration(days: days, hours: days * 3));
        folder.files[BackupEntry.at(at, beforeRestore: beforeRestore).name] =
            exportBackup(store, now: at);
      }
      await pumpTestApp(
        tester,
        size: const Size(390, 760),
        mode: mode,
        store: store,
        wrap: (app) => TaskServices(backups: backups, child: app),
      );
      await tester.tap(find.bySemanticsLabel('Einstellungen'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Automatische Backups'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Automatische Backups'));
      await tester.pumpAndSettle();
      return (store, backups);
    }

    testGolden('their page, light', (tester) async {
      await pumpWithBackups(tester);
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('backups_phone_light.png'),
      );
    });

    testGolden('what a restore changes, dark', (tester) async {
      final (store, _) = await pumpWithBackups(tester, mode: AppThemeMode.dark);
      final home = store.lists.first;
      final [first, second, third, ...] = store.tasksOf(home.id);
      store
        ..addTask(listId: home.id, title: 'Neu seit dem Backup')
        ..deleteTask(first.id)
        ..renameTask(second.id, 'Umbenannt')
        ..setCompleted(third.id, true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gestern, 07:00'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CupertinoApp),
        matchesGoldenFile('restore_phone_dark.png'),
      );
    });
  });
}

class _DeniedPermission extends NotificationPermission {
  @override
  bool? get granted => false;

  @override
  Future<void> request() async {}
}
