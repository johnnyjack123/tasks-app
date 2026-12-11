# Progress

_Last updated: 2026-12-11 · v0.6.0 released via CI: phone sizes, page turns, repeating tasks_

## Where we are

Every version is built, tested and published by GitHub Actions (`.github/workflows/release.yml`, on a
pushed `v*` tag from `tool/release.ps1`): tests on Windows on ARM, Windows arm64/x64, Linux x64/arm64
and the arm64 APK in parallel, then the release. `ci.yml` tests every push to main. On top of lists,
subtasks, details, drag & drop, Mica/Glass and CalDAV sync it has:
- Google Tasks import (running Takeout series become repeating tasks) and JSON backups;
- repeating tasks (RRULE, Apple-style completion with a done copy), schema v5;
- time reminders on Windows and Android, also while the app is closed;
- background sync on Windows (Task Scheduler) and Android (WorkManager), none on Linux yet;
- attachments uploaded to Nextcloud, location reminders on Android, an Android home-screen widget;
- Linux: account password in the Secret Service keyring; no reminders yet;
- on phones: iOS-sized type and controls, page turns by swiping, swipe actions toward the start.

## Next step

1. **User tests** on the phone: sizes and greys, page turns, row swipes, repeating tasks, re-importing
   the Takeout file (removes 429 missed occurrences, adds 2 running series).
2. Fix what the user reports. Next release: bump the version, commit, then
   `tool\release.ps1 -NotesFile <notes>`; GitHub Actions builds and publishes.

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
- **Builds run on GitHub, not locally** (the user's request: the machine ran out of memory). Each job
  on a runner of its own architecture (`windows-11-arm` for arm64 and for the tests, since goldens are
  made on ARM64). The tag's annotation is the release notes (`git tag --cleanup=verbatim`).
- **The APK stays signed with the user's debug key** (certificate SHA-256 `553f7e5c…`), from the secret
  `ANDROID_DEBUG_KEYSTORE`, whose path `build.gradle.kts` takes from `TASKS_SIGNING_KEYSTORE`: on the
  runner AGP looked elsewhere for its default key and made a new one, which shipped in the first v0.6.0
  APK (replaced by a correctly signed one within the hour). The workflow now checks the certificate.
  I may not read the keystore (deny rule); the user set the secret.
- **Phones get their own tokens** (`AppThemeData.isTouch`): 17 pt body in w500, 34 pt large title,
  24 px circle; dark canvas black, light sidebar `E9E9EE` with secondary/danger/accent text darkened
  (contrast test covers the phone palettes). Touch rows drop the hidden hover buttons' width.
- **Page turns** (`AppPageTurn`): both pages stay in the tree (Offstage when hidden) so state survives;
  swipe toward the end goes back, toward the start forward to the last list. Row swipe actions open
  only toward the start now (the leading "done" swipe is gone, as in Apple Reminders), and
  `AppDirectionalDrag` lets a closed row pass a swipe in the other direction to the page.
- **Repeats follow Apple**: ticking off makes a completed copy (new id) and moves the task to the first
  date after both its due date and today (no catching up on missed days); DTSTART = DUE, moved
  together; COUNT decremented. Own RRULE engine (`Recurrence`) for DAILY/WEEKLY/MONTHLY/YEARLY with
  INTERVAL, BYDAY (ordinals), BYMONTHDAY, BYMONTH, COUNT, UNTIL; other rules are kept verbatim, shown as
  custom, and complete normally. Subtasks of a repeating task are left as they are. Clearing the due
  date drops the repeat (an RRULE needs DTSTART).
- **The pane shows a ticked repeating task for `completionLinger` before moving it on** (`_ticking`), so
  it does not vanish from Today mid-tick; leaving the view commits pending ticks.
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
- Per-monitor wallpapers, snap layouts, persisting collapsed subtasks; gallery entries for
  `AppDragFlight`, `AppPageTurn` and `AppSwipeDismiss` are missing.
- A re-imported Takeout whose series moved on to a newer open occurrence would add that occurrence as a
  second repeating task (ids follow Google's occurrences).
- **Goldens** only compare on Windows ARM64.

## Verification state (2026-12-11)

- `flutter analyze`: no issues. `flutter test --concurrency=4`: 339 passed, 2 skipped (shader tests).
  New: 18 recurrence engine tests, 14 repeating-task tests (store, VTODO, merge, backup, v4→v5
  migration, details picker + tick + undo), 4 Takeout series tests, 4 page-turn tests, contrast for
  the phone palettes, goldens `app_sidebar_phone`, `app_list_phone_dark`, `app_page_turn_phone`
  (looked at: half-turned page with parallax, dim and edge shadow), details goldens with the Repeat row.
- GitHub Actions run 48604518007 (release.yml dispatched on main 929c31e): test on windows-11-arm
  (goldens compare there), Windows arm64/x64, Linux x64/arm64 (keyring tests), Android all green; the
  release job skipped as intended without a tag. CI run 48601409018 green.
- The user's Takeout through the new import (probe test, deleted): 14 series, 2 running (weekly
  WE+SA, weekly TU) come in as series tasks due 2026-12-12 and 12-15; only rules and counts printed.
- v0.6.0 released by run 48755892833 (all jobs green); its APK replaced after the signing fix, the
  published APK checked locally with apksigner: certificate `553f7e5c…`, same as v0.5.0. Run
  48759776378 (main) passed the new certificate check.
- **Not verified**: anything on a real phone (sizes, page turns, swipes, repeats), a tagged release run
  (needs the secret), plus the older items: Android background run, Linux desktop, setup exe end to
  end, real Nextcloud, toast click with the app closed.

---

## Log

### 2026-12-11
- CI: release.yml builds and publishes everything on GitHub's runners; ci.yml tests main.
- Phone tokens (larger, bolder, deeper greys), page turns by swiping, swipe-to-close details.
- Repeating tasks (RRULE, schema v5), running Takeout series imported as repeating tasks.

### 2026-12-10
- Swipe actions on touch, touch row layout fix, Takeout missed repeats skipped and cleaned up; v0.6.0.
- Android background sync (WorkManager), Windows setup exe, Linux keyring and packaging, GitHub
  Actions for Windows x64 and Linux x64/arm64; v0.5.0.
- Google Tasks import, JSON backups, release script; v0.2.0.
- Reminders (Windows toasts, Android alarms), Windows background sync, single instance; v0.3.0
  (Android build tools updated for it).
- Attachments (Nextcloud WebDAV, drop in/out on Windows), location reminders and place picker
  (Android), home-screen widget (Android); schema v4.


### Earlier
- 2026-12-09: CalDAV sync, app icon, rename to "Tasks", touch drag and menu, Android glass/Keystore/
  back button; strike-through and completed section, drag animations, language setting, Nextcloud
  account, install scripts, self-drawn Mica, native ARM64 toolchain, settings, custom title bar.
- 2026-12-08: design system primitives, tasks UI (selection, keyboard, details, undo, drag & drop),
  Drift persistence with per-field dirty bits.
