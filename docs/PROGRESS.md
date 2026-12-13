# Progress

_Last updated: 2026-12-13 · v0.8.0: repeating tasks hide until due, Mark as done in reminders, grey-row fix_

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
- ticked repeating tasks out of sight until their next date (synced); reminders with a Mark as done
  button (Android in the background, Windows in the app);
- on phones: iOS-sized type and controls, page turns by swiping, a row swiped toward the start pulls in
  its details page, a long press flags, a + button opens a Google-Tasks-style quick add sheet with
  Android's date and clock pickers, menus are bottom sheets.

## Next step

1. **User tests** on the phone: Mark as done in a reminder with the app closed and open, a ticked
   repeating task gone until its day (also on the other device after a sync), no grey rows after a
   drag; plus the 0.7 items (details page by swipe, + button, pickers, scrolling on the laptop).
2. Fix what the user reports. Next release: bump the version, commit, then
   `tool\release.ps1 -NotesFile <notes>`; GitHub Actions builds and publishes.

## In flight / half-finished

Nothing.

## Decisions made this session

- **No real Liquid Glass on Windows** (user, 2026-12-13): rustyfiles shows it is possible by capturing
  the screen without the own window (WGC exclusion list, 24H2) and drawing the glass with a D3D shader
  behind the UI, but the user does not want it. Do not bring it up again.
- **Hidden repeating tasks are marked, not derived**: `Task.hiddenUntilDue`, set only by a tick and
  cleared by a hand-picked date or repeat, so a new repeating task with a future date stays visible. It
  shares `SyncField.dueDate` (both change together) and syncs as `X-TASKS-HIDDEN-UNTIL-DUE`. Reminders
  still plan waiting tasks (`smartTasks(includeWaiting: true)`); geofences skip them.
- **Reminder buttons on Android run in the plugin's own engine**, which always handles a button without
  UI, also while the app runs. It forwards the tick to the app's `DatabaseLease` port when there is one
  (ping with a 500 ms answer timeout tells a live holder from a destroyed engine's leftover name).
  Kotlin's `BackgroundSync` flags only see the app and WorkManager runs, hence the Dart-level lease.
- **On touch a row is highlighted only while its details page is open**; the desktop keeps the
  selection for the keyboard.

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

- **Older, in short** (details in the README): Windows background sync is a Task Scheduler run
  guarded by named mutexes; scheduled toasts need one shown toast first (`install_windows.ps1`);
  attachments are copied in and uploaded before the next sync, never overwrite, never deleted remotely;
  places use Apple's `X-APPLE-STRUCTURED-LOCATION`; held place reminders re-check with a non-waking
  alarm every 3 s; the widget gets pushed JSON snapshots; Android background sync is WorkManager; the
  Windows setup is IExpress; CI builds on native runners; Linux keeps the password in the Secret
  Service; compileSdk 37 / AGP 9.1.1 / Gradle 9.3.1; no Windows widgets (user declined); Takeout's
  `PAST_HIDDEN` open tasks are skipped and cleaned up on re-import.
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

## Open questions for the user

None blocking.

## Known issues / debt

- **Not tested against a real Nextcloud** (only `test/helpers/fake_caldav.dart`), and nothing Android
  ran on a device yet: reminders, geofences, widget, file opening are built but unverified there.
- **Toast click while the app is closed** (Windows): COM registration checked, the click itself not.
- **Linux has no reminders and no background sync** (flutter_local_notifications cannot schedule on
  Linux; a systemd user timer plus a headless runner mode would do the sync).
- **Login Flow v2** would be friendlier than an app password.
- **Glass on Windows/Linux** stays an imitation, by the user's choice (see the decision above).
- Per-monitor wallpapers, snap layouts, persisting collapsed subtasks; gallery entries for
  `AppDragFlight`, `AppPageTurn` and `AppSwipeDismiss` are missing.
- `AppSwipeActions` is no longer used by the task list (kept in the design system and gallery).
- A task ticked from a reminder in the background (Android): the home-screen widget and a geofence of
  that task are updated only when the app or a background sync next runs (their channels exist only
  in those engines).
- On Windows, Mark as done on a toast while the app is closed starts the app with its window.
- A re-imported Takeout whose series moved on to a newer open occurrence would add that occurrence as a
  second repeating task (ids follow Google's occurrences).
- **Goldens** only compare on Windows ARM64.

## Verification state (2026-12-13)

- `flutter analyze`: no issues. `flutter test --concurrency=4`: 379 passed, 2 skipped. New: hidden
  repeating tasks (store, subtasks, hand-picked dates, reminders/geofences, VTODO, merge, backup, v5→v6
  migration, the pane closing the row and details, undo), reminder responses, ticks from reminders
  (guards, queue, background run with a new reminder for the next date), `DatabaseLease` (exclusion,
  forwarding, dead holder), the stuck highlight on phones.
- v0.8.0 released by run 49127578478 (all jobs green, 7 assets); the Android build includes the
  new action receiver.
- **Not verified on devices**: the button on a real Android notification (background engine, plugin
  receiver), on a Windows toast, and the day turn at midnight in the running app.
- v0.7.0 released by run 48842294840, v0.7.1 by run 48843590750 (all jobs green, 7 assets each).
- Repo made public on 2026-12-11 after auditing all history (noreply identity only, no keys or
  personal data); Actions minutes are free for public repos.
- **Not verified**: anything on a real phone (swipe feel, pickers, keyboard with the sheet), the scroll
  fix on the user's laptop, plus the older items: Android background run, Linux desktop, setup exe end
  to end, real Nextcloud, toast click with the app closed.

---

## Log

### 2026-12-13
- v0.8.0: ticked repeating tasks hidden until due (schema v6, synced), Mark as done in reminders,
  database lease between engines on Android, day ticker, no stuck grey rows on phones.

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
