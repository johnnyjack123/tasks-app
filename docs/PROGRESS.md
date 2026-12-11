# Progress

_Last updated: 2026-12-11 · v0.7.1: settings as pages, phone details page, quick add, long-press flags_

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
- settings, Nextcloud sign-in and Google import as pages with grouped rows (`AppFormSection`), version
  shown; links in titles and notes clickable; an undo toast after ticking; flagged tasks first;
- on phones: iOS-sized type and controls, page turns by swiping, a row swiped toward the start pulls in
  its details page, a long press flags, a + button opens a Google-Tasks-style quick add sheet with
  Android's date and clock pickers, menus are bottom sheets.

## Next step

1. **User tests** on the phone: details page by swipe, long-press flag, + button and pickers, menu
   sheets, settings pages; on the laptop: scrolling through completed tasks (lag/jump fix).
2. Fix what the user reports. Next release: bump the version, commit, then
   `tool\release.ps1 -NotesFile <notes>`; GitHub Actions builds and publishes.

## In flight / half-finished

Nothing.

## Decisions made this session

- **"Settings in their own window" = their own page in the same window** (`AppPageRoute`), as on
  iOS/macOS System Settings; a second OS window would need multi-window support Flutter lacks here.
- **Phone details are the page turn one level deeper**: `_DetailsPage` in `app_shell.dart` wraps the
  list in a second `AppPageTurn` (`canTurnForward: false`); a row's drag calls
  `AppPageTurn.maybeOf(context).startForward()` and feeds it the drag, so the page follows the finger.
  Swipe actions (Details/Flag/Delete) are gone; delete lives on the details page.
- **Sheets complete after their exit animation** (`showAppSheet` returns `route.completed`) and the quick
  add and touch menus apply their change then: a row added or removed while a modal route was closing
  tripped Flutter's debug semantics assertion `'node.built'`.
- **Material pickers only on touch**; the desktop keeps the inline `AppCalendar` and `AppTimeField`.
  `uses-material-design: true` for their icon font; the theme comes from the tokens (`_materialTheme`).
- **The FAB and quick add are touch-only**; the desktop keeps the inline "New task" row.
- **On touch every dialog is a bottom sheet**: `showAppModal` delegates to `showAppSheet` there and
  `AppModalPanel` drops its own surface inside it, so list info and the place picker match the menus.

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
  swipe toward the end goes back, toward the start forward to the last list (or, over a row, to its
  details). `AppDirectionalDrag` lets a row pass a swipe toward the end on to the page.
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
- `AppSwipeActions` is no longer used by the task list (kept in the design system and gallery).
- A re-imported Takeout whose series moved on to a newer open occurrence would add that occurrence as a
  second repeating task (ids follow Google's occurrences).
- **Goldens** only compare on Windows ARM64.

## Verification state (2026-12-11)

- `flutter analyze`: no issues. `flutter test --concurrency=4`: 362 passed, 2 skipped (shader tests).
  Each of the three feature commits (06ba23a, 315312e, d719281) analyzed and tested on its own in a
  worktree.
- Goldens regenerated and looked at: settings (light top, dark scrolled with the bar title, a menu with
  the check), account page with an error, Google import, reminders, desktop details (grouped cards),
  phone list with flags and +, details page while turning and settled, quick add sheet, Android's
  calendar and clock dial (Material icons load in tests now), a menu and list info as bottom sheets,
  the gallery.
- v0.7.0 released by run 48842294840, v0.7.1 by run 48843590750 (all jobs green, 7 assets each).
- Repo made public on 2026-12-11 after auditing all history (noreply identity only, no keys or
  personal data); Actions minutes are free for public repos.
- **Not verified**: anything on a real phone (swipe feel, pickers, keyboard with the sheet), the scroll
  fix on the user's laptop, plus the older items: Android background run, Linux desktop, setup exe end
  to end, real Nextcloud, toast click with the app closed.

---

## Log

### 2026-12-11
- v0.7.0: version in settings, clickable links, settings/account/import as pages, undo toast, flagged
  first, scroll lag fix, phone details page by swipe, long-press flag, + button and quick add sheet,
  Material pickers, menus as sheets on touch. v0.7.1: dialogs (list info, place) as sheets on touch.
- CI: release.yml builds and publishes everything on GitHub's runners; ci.yml tests main.
- Phone tokens (larger, bolder, deeper greys), page turns by swiping, swipe-to-close details.
- Repeating tasks (RRULE, schema v5), running Takeout series imported as repeating tasks.

### Earlier
- 2026-12-10: swipe actions, Takeout cleanup (v0.6.0); Android background sync, setup exe, Linux
  keyring and packaging (v0.5.0); Google import, backups (v0.2.0); reminders, Windows background sync
  (v0.3.0); attachments, location reminders, Android widget, schema v4.
- 2026-12-09: CalDAV sync, app icon, rename to "Tasks", touch drag and menu, Android glass/Keystore/
  back button; strike-through and completed section, drag animations, language setting, Nextcloud
  account, install scripts, self-drawn Mica, native ARM64 toolchain, settings, custom title bar.
- 2026-12-08: design system primitives, tasks UI (selection, keyboard, details, undo, drag & drop),
  Drift persistence with per-field dirty bits.
