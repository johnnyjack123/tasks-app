# Progress

_Last updated: 2026-12-10 · v0.6.0: swipe actions on touch, touch row layout, Takeout repeats fixed_

## Where we are

The app is released on GitHub for each version (`tool/release.ps1`: Windows zip and setup exe, arm64
APK); publishing a release makes `.github/workflows/desktop.yml` attach Windows x64, Linux x64 and Linux
arm64 builds. On top of lists, subtasks, details, drag & drop, Mica/Glass and CalDAV sync it has:
- Google Tasks import and JSON backups (Settings → Data);
- time reminders on Windows and Android, also while the app is closed;
- background sync on Windows (Task Scheduler) and Android (WorkManager), none on Linux yet;
- attachments uploaded to Nextcloud, location reminders on Android, an Android home-screen widget;
- Linux: account password in the Secret Service keyring; no reminders yet;
- on touch: iOS-style swipe actions on task rows (done/reopen; details, flag, delete).

## Next step

1. **User tests** on the phone: swipes, the row layout, re-importing the Takeout file (should remove
   the 429 missed repeats an earlier import added), background sync with the app closed, widget,
   location reminder.
2. **Repeating tasks** (RRULE in the VTODO) would let Google's running series come over; today only
   their past, done occurrences do. Not requested yet.
3. Fix what the user reports.

## In flight / half-finished

Nothing.

## Decisions made this session

- **Background sync on Windows is a scheduled task, not a tray process**: zero memory between runs.
  Two named mutexes keep the app and a background run from writing at the same time.
- **Scheduled toasts need a registered sender**: `install_windows.ps1` shows one silent toast, because
  Windows drops scheduled toasts from an AUMID that never showed one.
- **Attachments are copied in at once and uploaded before the next sync** (`AttachmentService`), so a
  drop works offline. Uploads never overwrite (`If-None-Match: *`, numbered names). Removing an
  attachment never deletes the file in Nextcloud. A file the server refuses stays pending and does not
  block the sync.
- **Locations use Apple's VALARM** (`X-APPLE-STRUCTURED-LOCATION`), not RFC 9074, because that is what
  iOS reads and writes.
- **Held location reminders** re-check with an exact *non-waking* RTC alarm every 3 s, which only runs
  while the screen is on: Android 12+ stretches inexact windows to 10 minutes.
- **Widget data is pushed** by the app as a JSON snapshot of every source; the widget never runs Dart
  and has no update period.
- **Android background sync is WorkManager**, not an alarm or a foreground service: Android batches
  the job with others and defers it in Doze. A run starts a headless engine on `backgroundSync`; the
  app and a run never hold the database together (`BackgroundSync.kt`: a run skips while the app's
  engine lives, the app's `main` awaits `awaitIdle` before opening the database).
- **The Windows setup is IExpress** (part of Windows, `asInvoker`, native stub per architecture)
  around the same zip; no installer toolchain to install. IExpress fails silently on a quoted SED path.
- **CI builds on native runners** (x64 and arm64 Ubuntu, x64 Windows) from a Flutter git checkout,
  because Flutter's Linux archives are x64 only.
- **Linux keeps the password in the Secret Service** via libsecret over FFI (variadic calls), on a
  helper isolate since a locked keyring blocks until the user unlocks it.
- **Android build tools**: compileSdk 37, AGP 9.1.1, Gradle 9.3.1, required by
  flutter_local_notifications 23 (androidx.core 1.19).
- **No Windows widgets**: the user declined (they need MSIX/package identity and a COM provider).
- **Takeout's `visibility: PAST_HIDDEN` open tasks are skipped** (missed occurrences of repeating
  tasks Google no longer shows); a re-import deletes the ones an earlier import added if still open.
  Done hidden occurrences stay, as history.
- **Touch rows have no padding of their own**: the first line is 44 px and the check circle takes taps
  over gutter and gap (`AppPressable.hitPadding`), instead of a centred 44 px square that made rows
  taller with the title stuck at the top. Desktop layout is pixel-identical (goldens unchanged).
- **Swipes only with touch** (`AppSwipeActions`): with a mouse a drag moves the row. One row open at a
  time via a static slot that only a finger claims (a closing row must not re-claim it).
- **Real Liquid Glass over the desktop is not possible natively either**: `HostBackdropBrush` only
  takes composition effects, and `DisplacementMapEffect`/`PixelShaderEffect` are NoComposition.

## Open questions for the user

None blocking.

## Known issues / debt

- **Not tested against a real Nextcloud** (only `test/helpers/fake_caldav.dart`), and nothing Android
  ran on a device yet: reminders, geofences, widget, file opening are built but unverified there.
- **Toast click while the app is closed** (Windows): COM registration checked, the click itself not.
- **Linux has no reminders and no background sync** (flutter_local_notifications cannot schedule on
  Linux; a systemd user timer plus a headless runner mode would do the sync).
- **Login Flow v2** would be friendlier than an app password.
- **Glass on Windows/Linux** stays an imitation until Flutter uses Impeller there; a patched engine with
  a DirectComposition swapchain could let DWM blur behind the window, but not refract.
- Per-monitor wallpapers, snap layouts, `AppDragFlight` gallery entry, persisting collapsed subtasks.
- **Goldens** only compare on Windows ARM64.

## Verification state (2026-12-10, v0.6.0)

- `flutter analyze`: no issues. `flutter test --concurrency=4`: 256 passed, 2 skipped (shader tests,
  need `--enable-impeller`); new: 5 touch tests (row layout, swipe open/delete/undo, long swipe
  completes, one row open), 2 Takeout repeat tests, phone golden `app_list_phone.png`. Gallery goldens
  updated for the swipe section; all desktop app goldens unchanged.
- The user's real Takeout export (2915 tasks) through `planGoogleImport`: 132 open, 2340 completed,
  429 hidden left out (before: 561 open). Only counts were printed; the probe test was deleted.
- Intermediate commits 4c22980 and 6c78e9f analyzed and their tests run in a separate worktree.
- Earlier (v0.5.0): the default test concurrency hung while Gradle daemons held the RAM; use
  `gradlew --stop` and `--concurrency=4`.
- GitHub Actions run 48545347913 (dispatched on main, before the version bump): Windows x64, Linux
  x64 and Linux arm64 all green (2–4 min each). The keyring tests (3) passed against a real
  gnome-keyring on both Linux runners. Artifacts checked: x86-64 setup exe and zip, x86-64 and
  aarch64 ELF binaries with `libsqlite3.so` bundled.
- Local: `flutter build windows --release` and `flutter build apk --release` OK (APK 20.9 MB;
  `SyncWorker` kept by R8, work-runtime merged). `package_windows.ps1` built zip + setup; the setup
  is ARM64, `asInvoker`, and its payload unpacks with the system tar.
- **Not verified**: swipes and the row layout on a real phone (only widget tests and the golden),
  the Android background run on a device (WorkManager scheduling, the headless
  engine, the awaitIdle gate), the Linux app's window and keyring prompt on a real desktop (WSL could
  not start its VM), installing from the setup exe end to end (would replace the user's install),
  plus everything listed before: phone features, real Nextcloud upload, OLE drag with a real mouse,
  toast click with the app closed.

---

## Log

### 2026-12-10
- Swipe actions on touch, touch row layout fix, Takeout missed repeats skipped and cleaned up; v0.6.0.
- Android background sync (WorkManager), Windows setup exe, Linux keyring and packaging, GitHub
  Actions for Windows x64 and Linux x64/arm64; v0.5.0.
- Google Tasks import, JSON backups, release script; v0.2.0.
- Reminders (Windows toasts, Android alarms), Windows background sync, single instance; v0.3.0
  (Android build tools updated for it).
- Attachments (Nextcloud WebDAV, drop in/out on Windows), location reminders and place picker
  (Android), home-screen widget (Android); schema v4.


### 2026-12-09
- Round 3:
  - CalDAV sync (ICS, DAV client, merge, engine, controller, sync button);
  - own app icon;
  - rename to "Tasks";
  - touch drag and menu;
  - Android: shader glass, Keystore cipher, back button, system bars.
- Round 2:
  - faster strike;
  - drag lift/land/fly-back;
  - language setting;
  - Nextcloud account;
  - install scripts.
- Round 1:
  - animated strike-through and completed section;
  - drop gaps;
  - self-drawn Mica.
- Earlier: native ARM64 toolchain; settings table and sheet; custom title bar; Liquid Glass in `AppSurface`.

### 2026-12-08
- Design system: menus, toasts, modal, calendar, chips, switch, disclosure, text area, drag feedback.
- Tasks UI: selection, keyboard, details panel, list editor, undo, drag & drop, appear animations.
- Persistence: Drift/SQLite, `TaskPersistence` with per-field dirty bits, default list, flush on exit.
