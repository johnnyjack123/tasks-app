# Progress

_Last updated: 2026-12-14 · v0.9.0: tasks added at the top, double tap to flag, compact pickers, desktop time list_

## Where we are

Every version is built, tested and published by GitHub Actions (`.github/workflows/release.yml`, on a
pushed `v*` tag from `tool/release.ps1`): tests on Windows on ARM, Windows arm64/x64, Linux x64/arm64
and the arm64 APK in parallel, then the release. `ci.yml` tests every push to main. On top of lists,
subtasks, details, drag & drop, Mica/Glass and CalDAV sync it has:
- Google Tasks import (running Takeout series become repeating tasks) and JSON backups;
- repeating tasks (RRULE, Apple-style completion with a done copy), schema v6; ticked ones hidden
  until their next date (synced);
- time reminders on Windows and Android (also with the app closed) with a Mark as done button;
- background sync on Windows (Task Scheduler) and Android (WorkManager), none on Linux yet;
- attachments uploaded to Nextcloud, location reminders on Android, an Android home-screen widget;
- settings, Nextcloud sign-in and Google import as pages with grouped rows; links clickable; an undo
  toast after ticking; flagged tasks first;
- new tasks at the top (inline field above the list, + button on every platform); rows cut after two
  lines with a fade; a tapped title is edited in full;
- on phones: page turns by swiping, details page by a swipe toward the start, double tap flags, a long
  press opens the menu or (moved on) drags, compact date grid and time wheels, menus as sheets;
- on desktops: a time list below the time field, pickers in popovers, a stiffer rubber band.

## Next step

1. **User tests** of 0.9.0: double tap / tap to edit / long press on the phone, the two-line rows, the
   compact pickers, the notification icon in the status bar; on the laptop the settings scrolling
   (if it still rocks, ask whether it is the touchpad), the + button dialog and the time list.
2. Fix what the user reports, then release as before (`tool\release.ps1 -NotesFile <notes>`).

## In flight / half-finished

Nothing.

## Decisions made this session

- **Double tap flags, a long press holds** (user, 2026-12-14): a single tap waits
  `TaskRow.doubleTapWindow` (250 ms; Android counts 300) for a second one, then opens the title for
  editing. A long press lifts nothing until the finger moves (`_HoldThenDrag`, own recognizer in
  `app_drag.dart`); let go in place, it opens the task's or list's menu as on iOS.
- **The title field asks for focus** (`_editFocus.requestFocus()`): autofocus did nothing, because
  selecting the row had just focused the list, so a tapped title showed a dead one-line field on every
  platform. It now wraps (`wrap: true`) to show the whole title.
- **Two lines per title and notes, the end fading** (`AppTextEndFade`): a `ShaderMaskLayer` drawn over
  only the end of the last line, so the lines above stay whole.
- **New tasks at the top**: the inline field moved above the open tasks; the + button exists on
  desktops too (a dialog there). The new-task row as a drop target means "first"; `_EndEntry` below the
  open tasks takes "end of list".
- **Desktop scrolling** (`AppScrollBehavior`): stiffer rubber band and no outward fling when let go past
  an end. The rocking the user saw in the settings could not be reproduced in tests; this is the likely
  cause, not a proven one.
- **Pickers**: touch → Material month grid without header and a Cupertino wheel, each in a small dialog;
  desktop → `AppCalendar`/`AppTimeList` in `showAppPopover` below the pressed button, and `AppTimeField`
  as a combobox (typing works, arrows walk the list, Enter/click take, Escape reverts).
- **Notification small icon** is `res/drawable/ic_notification.xml` (white check circle filling the
  frame), kept from resource shrinking by `res/raw/keep.xml`; the launcher icon shrank to a dot there.
- **No real Liquid Glass on Windows** (user, 2026-12-13); do not bring it up again.
- **Hidden repeating tasks are marked, not derived** (`Task.hiddenUntilDue`, set only by a tick, synced
  as `X-TASKS-HIDDEN-UNTIL-DUE`); reminders still plan them, geofences skip them.
- **Reminder buttons on Android run in the plugin's own engine**, which forwards to the app's
  `DatabaseLease` port when the app runs.
- **On touch a row is highlighted only while its details page is open.**
- **Sheets complete after their exit animation** (`showAppSheet` returns `route.completed`): a row
  added or removed while a modal route was closing tripped the debug semantics assertion `'node.built'`.
- **On touch every dialog is a bottom sheet** (`showAppModal` delegates to `showAppSheet`).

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
- **Page turns** (`AppPageTurn`): both pages stay in the tree (Offstage when hidden) so state survives;
  swipe toward the end goes back, toward the start forward to the last list (or, over a row, to its
  details). `AppDirectionalDrag` lets a row pass a swipe toward the end on to the page.
- **Repeats follow Apple**: ticking off makes a completed copy (new id) and moves the task to the first
  date after both its due date and today (no catching up on missed days); DTSTART = DUE, moved
  together; COUNT decremented. Own RRULE engine (`Recurrence`) for DAILY/WEEKLY/MONTHLY/YEARLY with
  INTERVAL, BYDAY (ordinals), BYMONTHDAY, BYMONTH, COUNT, UNTIL; other rules are kept verbatim, shown as
  custom, and complete normally. Subtasks of a repeating task are left as they are. Clearing the due
  date drops the repeat (an RRULE needs DTSTART).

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

## Verification state (2026-12-14)

- `flutter analyze`: no issues. `flutter test --concurrency=4`: all passed (see the release run). New:
  double tap, tap to edit with focus and wrap, long press menu and drag, desktop title click, add at the
  top and the end strip, desktop + dialog with popovers, time list keys and clicks, desktop scroll
  spring-back; goldens for the time list, the desktop quick add, long titles on a phone, pickers.
- v0.9.0 released by run 49336878970 (all jobs green, 7 assets), CI on main green too. Earlier:
  v0.8.0 run 49127578478, v0.7.0 run 48842294840.
- Repo public since 2026-12-11 (history audited: noreply identity only, no keys or personal data).
- **Not verified on devices**: everything touch on a real phone (double tap timing, the hold, the
  pickers), the notification icon (built by CI only), the scroll fix on the user's laptop; older: the
  Android background run, Linux desktop, setup exe end to end, real Nextcloud, toast click with the app
  closed.

---

## Log

### 2026-12-14
- v0.9.0: tasks added at the top, + button on desktops, double tap flags, tap edits the whole title,
  long press opens the menu or drags, two-line rows with a fade, compact Android pickers, desktop time
  list and popovers, calmer desktop rubber band, full-size notification icon.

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
