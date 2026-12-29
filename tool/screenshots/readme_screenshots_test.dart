// Renders the screenshots of the README into docs/screenshots:
//
//   flutter test tool/screenshots/readme_screenshots_test.dart
//
// The app as on Windows, in English, with sample tasks of its own, framed
// as a window over a wallpaper that its Mica sidebar shows through. Not
// part of `flutter test`, which only runs test/: the pictures are made on
// purpose, when the look changed, not compared on every run.
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/design/design.dart';
import 'package:todo_app/features/settings/language_controller.dart';
import 'package:todo_app/features/tasks/data/task_store.dart';
import 'package:todo_app/features/tasks/domain/models.dart';
import 'package:todo_app/features/tasks/ui/task_row.dart';
import 'package:todo_app/platform/wallpaper_backdrop.dart';
import 'package:todo_app/platform/window_chrome.dart';

import '../../test/helpers/test_app.dart';

/// The window, in logical pixels, and the wallpaper around it.
const _window = Size(1200, 760);
const _margin = 56.0;
final _canvas = Size(_window.width + 2 * _margin, _window.height + 2 * _margin);

/// Pixels per logical pixel in the files, sharp on high-density screens.
const _pixelRatio = 2.0;

void main() {
  setUpAll(loadAppFonts);

  // Shadows as the app draws them, not without blur as flutter_test does;
  // the flag must be back before the test ends.
  void shot(String description, WidgetTesterCallback body) {
    testWidgets(description, (tester) async {
      debugDisableShadows = false;
      try {
        await body(tester);
      } finally {
        debugDisableShadows = true;
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }

  shot('today, light', (tester) async {
    await _pumpWindow(tester, AppThemeMode.light);
    await _save(tester, 'today-light.png');
  });

  shot('a list and a task in detail, dark', (tester) async {
    await _pumpWindow(tester, AppThemeMode.dark);
    await tapSidebar(tester, 'Personal');
    final row = find.ancestor(
      of: find.text('Finish the 2025 tax return'),
      matching: find.byType(TaskRow),
    );
    await tester.tapAt(tester.getRect(row).center);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await _save(tester, 'details-dark.png');
  });

  shot('quick add, light', (tester) async {
    await _pumpWindow(tester, AppThemeMode.light);
    await tapSidebar(tester, 'Groceries');
    await tester.tap(find.bySemanticsLabel('New Task').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'Bake bread');
    await tester.tap(find.bySemanticsLabel('Set date'));
    await tester.pumpAndSettle();
    await _save(tester, 'quick-add-light.png');
  });

  shot('the context menu, dark', (tester) async {
    await _pumpWindow(tester, AppThemeMode.dark);
    await tapSidebar(tester, 'Trip to Lisbon');
    // Beside the title, so the menu leaves it readable.
    final row = find.ancestor(
      of: find.text('Book a flat in Alfama'),
      matching: find.byType(TaskRow),
    );
    await tester.tapAt(
      tester.getRect(row).center,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await _save(tester, 'menu-dark.png');
  });
}

Future<void> _pumpWindow(WidgetTester tester, AppThemeMode mode) async {
  final wallpaper = _wallpaper();
  final dark = mode == AppThemeMode.dark;
  await pumpTestApp(
    tester,
    size: _canvas,
    store: _sampleStore(),
    languageController: LanguageController(locale: const Locale('en')),
    themeController: ThemeController(
      mode: mode,
      config: const AppThemeConfig(backdrop: AppWindowBackdrop.system),
    ),
    systemBackdropAvailable: true,
    wallpaper: WallpaperBackdrop(
      image: wallpaper,
      region: Offset(_margin, _margin) & _window,
    ),
    windowControls: _Window(),
    wrap: (app) => RepaintBoundary(
      key: _shot,
      child: Stack(
        textDirection: TextDirection.ltr,
        children: [
          Positioned.fill(
            child: RawImage(image: wallpaper, fit: BoxFit.fill),
          ),
          Positioned.fromRect(
            rect: Offset(_margin, _margin) & _window,
            child: DecoratedBox(
              // A Windows 11 window: small corners, a hairline, a shadow.
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x59000000),
                    blurRadius: 40,
                    offset: Offset(0, 16),
                  ),
                ],
              ),
              position: DecorationPosition.background,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: MediaQuery(
                  data: MediaQueryData.fromView(
                    tester.view,
                  ).copyWith(size: _window),
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: dark
                            ? const Color(0x33FFFFFF)
                            : const Color(0x1F000000),
                      ),
                    ),
                    child: app,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

final _shot = GlobalKey();

Future<void> _save(WidgetTester tester, String name) async {
  final boundary =
      tester.renderObject(find.byKey(_shot)) as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('docs/screenshots/$name');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
  });
}

/// A soft wallpaper, smooth as the real one is under Mica's blur.
ui.Image _wallpaper() {
  final size = _canvas;
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    Offset.zero & size,
    Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        size.bottomRight(Offset.zero),
        const [
          Color(0xFFF2A6C2),
          Color(0xFFA99BE8),
          Color(0xFF7FB4F0),
          Color(0xFF8ED8CF),
        ],
        const [0, 0.35, 0.7, 1],
      ),
  );
  return recorder.endRecording().toImageSync(
    size.width.round(),
    size.height.round(),
  );
}

class _Window implements WindowControls {
  @override
  final maximized = ValueNotifier(false);
  @override
  void minimize() {}
  @override
  void toggleMaximize() {}
  @override
  void close() {}
  @override
  void startDragging() {}
}

/// Sample lists and tasks in English, relative to the tests' day.
TaskStore _sampleStore() {
  final today = dateOnly(testNow);
  DateTime inDays(int days) =>
      DateTime(today.year, today.month, today.day + days);
  const personal = 'personal';
  const work = 'work';
  const groceries = 'groceries';
  const trip = 'trip';
  const projects = 'projects';
  var order = 0;
  Task task(
    String id,
    String listId,
    String title, {
    String? parent,
    String notes = '',
    DateTime? due,
    DayTime? time,
    bool flagged = false,
    bool done = false,
    TaskLocation? location,
  }) => Task(
    id: id,
    listId: listId,
    parentId: parent,
    title: title,
    notes: notes,
    dueDate: due,
    dueTime: time,
    priority: flagged ? 1 : 0,
    completedAt: done ? testNow : null,
    sortOrder: (order++) * sortOrderStep,
    location: location,
  );

  return TaskStore(
    clock: () => testNow,
    lists: [
      const TaskList(
        id: personal,
        name: 'Personal',
        color: ListColor.blue,
        icon: ListIcon.house,
        sortOrder: 0,
      ),
      const TaskList(
        id: work,
        name: 'Work',
        color: ListColor.orange,
        icon: ListIcon.briefcase,
        sortOrder: sortOrderStep,
      ),
      const TaskList(
        id: groceries,
        name: 'Groceries',
        color: ListColor.green,
        icon: ListIcon.cart,
        sortOrder: 2 * sortOrderStep,
      ),
      const TaskList(
        id: trip,
        name: 'Trip to Lisbon',
        color: ListColor.teal,
        icon: ListIcon.airplane,
        sortOrder: 3 * sortOrderStep,
      ),
      const TaskList(
        id: projects,
        name: 'Projects',
        color: ListColor.indigo,
        icon: ListIcon.lightbulb,
        sortOrder: 4 * sortOrderStep,
      ),
    ],
    tasks: [
      task(
        'p1',
        personal,
        'Book a dentist appointment',
        due: today,
        time: const DayTime(11, 30),
        flagged: true,
      ),
      task(
        'p2',
        personal,
        'Finish the 2025 tax return',
        due: inDays(-1),
        notes: 'Scan the receipts in the “Finance” folder',
      ),
      task('p2a', personal, 'Find the utility bill', parent: 'p2', done: true),
      task('p2b', personal, 'Collect donation receipts', parent: 'p2'),
      task('p2c', personal, 'Check the forms', parent: 'p2'),
      task(
        'p3',
        personal,
        'Birthday present for Anna',
        due: inDays(3),
        notes: 'A book or concert tickets?',
      ),
      task(
        'p4',
        personal,
        'Pick up the parcel',
        location: const TaskLocation(
          title: 'Post office',
          latitude: 51.0504,
          longitude: 13.7373,
        ),
      ),
      task('p5', personal, 'Take the bike in for a service'),
      task('p6', personal, 'Do the laundry', done: true),
      task(
        'w1',
        work,
        'Prepare the quarterly report',
        due: inDays(1),
        flagged: true,
        notes: 'Numbers from finance by Wednesday',
      ),
      task('w1a', work, 'Update the slide template', parent: 'w1'),
      task('w1b', work, 'Check the key figures', parent: 'w1'),
      task(
        'w2',
        work,
        'Give feedback on the concept',
        due: today,
        time: const DayTime(15, 0),
      ),
      task('w3', work, 'Plan one-on-ones with the team', due: inDays(5)),
      task('w4', work, 'Submit travel expenses'),
      task('g1', groceries, 'Oat milk'),
      task('g2', groceries, 'Coffee beans'),
      task('g3', groceries, 'Tomatoes'),
      task('g4', groceries, 'Basil'),
      task('g5', groceries, 'Olive oil', done: true),
      task('t1', trip, 'Book a flat in Alfama', due: inDays(10), flagged: true),
      task('t2', trip, 'Check the passports'),
      task('t3', trip, 'Compare rental cars'),
      task(
        'x1',
        projects,
        'Plant herbs on the balcony',
        notes: 'Thyme, rosemary, mint',
      ),
      task('x2', projects, 'Learn the first ten chords', flagged: true),
    ],
  );
}
