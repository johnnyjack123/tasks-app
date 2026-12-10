# Progress

_Last updated: 2026-12-10 · v0.3.0 released; attachments, location reminders and the Android widget built (v0.4.0)_

## Where we are

The app is released on GitHub for each version (`tool/release.ps1`: Windows zip with installer and an
arm64 APK); v0.2.0 and v0.3.0 are out. On top of lists, subtasks, details, drag & drop, Mica/Glass and
CalDAV sync it now has:
- Google Tasks import and JSON backups (Settings → Data);
- time reminders on Windows and Android, also while the app is closed;
- background sync on Windows through Task Scheduler (`--background-sync`, ~0.5 s per run);
- attachments: files dropped on a task upload to Nextcloud on the next sync, the task keeps the link;
  previews, open, save, drag out to Explorer;
- location reminders on Android (geofences, held until the phone is unlocked), synced Apple-style;
- an Android home-screen widget showing one list.

## Next step

1. **User tests v0.4.0** on Windows and the phone: drop a file on a task with a Nextcloud account,
   check it in Nextcloud Files; place a widget; set a location reminder and walk out of the radius.
2. **Android background sync** (WorkManager running the `backgroundSync` entry point headless). Until
   then Android syncs only while the app is open; geofences and the widget work without it.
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
- **Android build tools**: compileSdk 37, AGP 9.1.1, Gradle 9.3.1, required by
  flutter_local_notifications 23 (androidx.core 1.19).

## Open questions for the user

None blocking.

## Known issues / debt

- **Not tested against a real Nextcloud** (only `test/helpers/fake_caldav.dart`), and nothing Android
  ran on a device yet: reminders, geofences, widget, file opening are built but unverified there.
- **Toast click while the app is closed** (Windows): COM registration checked, the click itself not.
- **Android has no background sync yet** (see Next step).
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
