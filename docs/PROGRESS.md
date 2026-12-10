# Progress

_Last updated: 2026-12-10 · v0.4.0 released; Android background sync, setup exe, Linux and CI (v0.5.0)_

## Where we are

The app is released on GitHub for each version (`tool/release.ps1`: Windows zip and setup exe, arm64
APK); publishing a release makes `.github/workflows/desktop.yml` attach Windows x64, Linux x64 and Linux
arm64 builds. On top of lists, subtasks, details, drag & drop, Mica/Glass and CalDAV sync it has:
- Google Tasks import and JSON backups (Settings → Data);
- time reminders on Windows and Android, also while the app is closed;
- background sync on Windows (Task Scheduler) and Android (WorkManager), none on Linux yet;
- attachments uploaded to Nextcloud, location reminders on Android, an Android home-screen widget;
- Linux: account password in the Secret Service keyring; no reminders yet.

## Next step

1. **User tests** on Windows, the phone and Linux: background sync with the app closed (Android), a
   file dropped on a task, the widget, a location reminder.
2. **Windows widgets** need package identity (MSIX or a signed sparse package) and a COM widget
   provider from the Windows App SDK; asked the user whether the install may change for that.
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

## Verification state (2026-12-10)

- `flutter analyze`: no issues. `flutter test`: 249 passed, 2 skipped (the shader tests, which need
  `--enable-impeller`). New this round:
  - VTODO ATTACH and Apple location VALARM, read from a foreign task and written back losslessly;
  - attachment service against the fake server (now with WebDAV files): copy in, upload into a
    folder per task without overwriting, download once then cache, no password to foreign hosts,
    removing keeps the server file;
  - file drop on a task row through simulated platform messages (hover, leave, drop, miss);
  - migrations v1, v3 → v4, and a v4 database set back to 3 by an older app;
  - merge keeps files waiting for upload; backups carry links and places but not local copies;
  - golden `app_details_attachments_light.png` (location row read-only, pending PDF, remote image
    with save disabled without an account), reviewed.
- Builds: `flutter build windows --release` OK; `flutter build apk --release --target-platform
  android-arm64` OK (20.8 MB, includes lintVital) with the Kotlin widget, geofencing and FileOpener.
- v0.3.0 released with both assets after fixing the Android build tools.
- **Not verified**: anything on a real phone (reminders, geofences and the held-until-unlocked path,
  widget, place search, opening files), a real Nextcloud upload, OLE drag in/out with a real mouse in
  the built app (the drop path is covered by the simulated test only), toast click with the app
  closed.

---

## Log

### 2026-12-10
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
