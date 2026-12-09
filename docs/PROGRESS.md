# Progress

_Last updated: 2026-12-09 · Steps 1–4 done: CalDAV sync, Android build with shader Liquid Glass, app renamed to "Tasks"_

## Where we are

On Windows the app is installed as "Tasks" (`tool/install_windows.ps1` → `%LOCALAPPDATA%\Programs\Tasks`, own
icon) and runs on the user's database. It has:
- lists, smart lists, subtasks, the details panel and full keyboard control;
- drag & drop with mouse and touch;
- Mica, Liquid Glass, and German/English.

With a Nextcloud account (Settings → Nextcloud), tasks and lists sync over CalDAV:
- at start, 2 s after an edit, every 5 min, on resume, and from the sidebar's sync button;
- the button shows the state.

A release APK for arm64 phones builds (`build/app/outputs/flutter-apk/app-release.apk`). On Android:
- the glass rim is a real fragment shader;
- the password is sealed with the Android Keystore;
- the back button and system bars are handled.

## Next step

1. **User tests the APK on the phone:** glass look, touch drag, sync with the real Nextcloud. Fix
   what they report.
2. **First run against the real Nextcloud.** Read the sync button state. If it fails, the error kind
   is in `SyncController.failure`. Check how Nextcloud Tasks shows subtasks and order written by the
   app.
3. Then one of the proposals from the debt list (attachments, location reminders, Login Flow v2), as
   the user chooses.

## In flight / half-finished

Nothing.

## Decisions made this session

- **The name is "Tasks" in every language** (`appName` in `lib/app.dart`, not an ARB key). `ProductName`
  in `Runner.rc` stays `todo_app`, because path_provider derives the data folder
  (`%APPDATA%\dev.todoapp\todo_app`) from it.
- **Sync without conflicts** is a field-level merge: local dirty fields win, everything else comes from
  the server.
  - A 412 on PUT leads to pull, merge and retry.
  - A remote delete of a locally edited task re-uploads it, so no edit is lost.
  - Unknown ICS properties are kept (`baseIcs`).
  - Details are in the README, section Sync.
- **Lists match calendars by name** on first sync, so an existing Nextcloud setup is not duplicated.
  Icon and order stay local, because CalDAV has no standard place for them.
- **Signing in to another account resets the sync state** (`sync.account`). Otherwise the hrefs and
  etags of the old server would be used against the new one.
- **Liquid Glass on Impeller:**
  - The rim is bent by `shaders/liquid_glass.frag`, with its own tokens `lensBand` (20) and
    `lensRefraction` (18) and a dispersion of 0.12.
  - Order: bend, then blur. The reverse showed a hard seam between the sharp rim and the frosted middle
    (checked in renders).
  - Skia (Windows/Linux) cannot filter the backdrop with a shader and keeps the ring imitation.
- **`SecretCipher` is async** so that the Android Keystore can be reached over a method channel
  (`todo_app/secrets` → `SecretBox.kt`). It is AES-GCM with a non-exportable key and needs no plugin.
- **Touch:**
  - a long press lifts a task or list;
  - holding without moving opens the menu (`AppDraggable.onHeld`);
  - on touch the drag card rises above the finger (`AppDragFeedback.rises`).

## Open questions for the user

- How the glass looks on the phone (strength of the rim: `AppGlass.lensRefraction`/`lensBand`).
- Attachments and location reminders: build the proposed versions? (see debt)

## Known issues / debt

- **Not tested against a real Nextcloud**, only against `test/helpers/fake_caldav.dart`.
- **Attachments**: CalDAV allows `ATTACH`, but Nextcloud Tasks does not show them. The proposal is
  upload to Nextcloud Files (WebDAV) plus a link in `ATTACH;VALUE=URI`. Not built.
- **Location reminders (Android)**: geofencing API with background location permission. Sync via the
  RFC 9074 `VALARM` with `PROXIMITY` / Apple's `X-APPLE-STRUCTURED-LOCATION`. Not built.
- **Login Flow v2** (sign in through the browser) would be friendlier than entering an app password.
- **Sync progress is all-or-nothing per round.** A failed item is retried next round; there is no
  per-item backoff.
- **Glass on Windows/Linux** stays an imitation until Flutter uses Impeller there.
- Per-monitor wallpapers, snap layouts on the maximize button, glass under animated transforms,
  `AppDragFlight` gallery entry, persisting collapsed subtasks: unchanged from before.
- **Goldens** only compare on Windows ARM64.

## Verification state (2026-12-09)

- `flutter analyze`: no issues.
- `flutter test`: 193 passed and 2 skipped. The skipped ones are the shader tests, which pass with
  `--enable-impeller` (2/2). New this round:
  - ICS round-trip (13);
  - sync engine against the fake CalDAV server (17);
  - sync controller (4);
  - spin and danger of the icon button;
  - touch drag and menu (4);
  - Android back button;
  - system bar insets.
- Shader renders at 1× and 2.5× were reviewed:
  - red beyond the left edge wraps into the rim, with a soft fringe;
  - no seam.
- Builds:
  - `flutter build apk --debug`: OK (first build 307 s, later 40 s);
  - `flutter build apk --release --target-platform android-arm64`: OK, 19.9 MB, 165 s;
  - `flutter build windows --release`: OK, 78 s.
- Installed build:
  - the old "Aufgaben" install was removed (its data kept), then `install_windows.ps1` ran;
  - launched from the Start menu shortcut `Tasks.lnk`, the window title is "Tasks";
  - the exe icon is the new blue check;
  - 88 MB private bytes.
  - A screenshot was not possible: the session was locked.
- **Not verified**: the app on a real phone, sync with a real Nextcloud, touch on a real device.

---

## Log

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
