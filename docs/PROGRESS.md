# Progress

_Last updated: 2026-12-16 · v0.11.2: the Linux install script no longer misses libsecret; Debian 12 works_

## Where we are

Every version is built, tested and published by GitHub Actions (`.github/workflows/release.yml`, on a
pushed `v*` tag from `tool/release.ps1`): tests on Windows on ARM, Windows arm64/x64, Linux x64/arm64
and the arm64 APK in parallel, then the release. `ci.yml` tests every push to main. On top of lists,
subtasks, details, drag & drop, Mica/Glass and CalDAV sync it has:
- Google Tasks import (running Takeout series become repeating tasks) and JSON backups;
- repeating tasks (RRULE, Apple-style completion with a done copy), schema v6; ticked ones hidden
  until their next date (synced) except in Scheduled; undone ones move on to the latest date that
  came, their reminder replaced in place;
- time reminders (also with the app closed) with a Mark as done button, on Windows, Android and Linux;
- background sync on Windows (Task Scheduler), Android (WorkManager) and Linux (`tasks_agent`);
- Nextcloud sign-in in the browser (Login Flow v2) or with an app password;
- attachments uploaded to Nextcloud, location reminders on Android, an Android home-screen widget;
- settings, Nextcloud sign-in and Google import as pages with grouped rows; links clickable; an undo
  toast after ticking; flagged tasks first;
- new tasks at the top (inline field above the list, + button on every platform); rows cut after two
  lines with a fade; a tapped title is edited in full; a flag pops on and the task glides up after
  0.5 s; haptics on phones (`AppHaptics`);
- on phones: page turns by swiping, details page by a swipe toward the start, double tap flags, a long
  press opens the menu or (moved on) drags, compact date grid and time wheels, menus as sheets;
- on desktops: a time list below the time field, pickers in popovers, a rubber band built for
  touchpads.

## Next step

Nothing requested beyond 0.11.0, which the user asked for after confirming 0.10.1. Wait for their
feedback: the browser sign-in against their real Nextcloud, Mark as done on a Windows toast with the app
closed (no window may show), the widget right after a tick from the notification, reminders on their
Linux laptop (below). Still unconfirmed from before: haptic strength, the flag glide, the notification icon, an
undone repeat's notification moving to the next date.

## In flight / half-finished

Nothing.

## Decisions made this session

- **Linux: `tasks_agent` instead of systemd timers.** Started from `~/.config/autostart`, because
  notification buttons only reach a process that is still there, which a timer's would have to be anyway,
  and not every distribution has a systemd user session. It gets the whole plan
  (`NotificationBackend.settle`), not changes, so a lost file repairs itself. Dart only starts at `main`
  and with a view there (`fl_engine_start` is private), hence the never shown window in `background.cc`.
- **Login name and user id are two things** (`NextcloudAccount.user` / `.userId`): an app password only
  works with the name it was made for, paths need the id. Passwords from the browser are withdrawn at
  sign-out (`fromBrowser`), typed ones never.
- **`-Embedding` marks a start by a toast on Windows**; the window stays hidden until the click says what
  it wants. If ticking off fails, the app opens, as a hidden process would block every later start.
- **`packages/engine_channels`** (Android, Java): Flutter registers plugins with every engine, the only
  way into the one flutter_local_notifications starts.
- **Double tap flags, a long press holds** (user, 2026-12-14): a single tap waits
  `TaskRow.doubleTapWindow` (250 ms; Android counts 300) for a second one, then opens the title for
  editing. A long press lifts nothing until the finger moves (`_HoldThenDrag`, own recognizer in
  `app_drag.dart`); let go in place, it opens the task's or list's menu as on iOS.
- **The title field asks for focus** (`_editFocus.requestFocus()`; autofocus lost to the list) and
  wraps. **Two-line rows** fade only the last line's end (`AppTextEndFade`). **New tasks at the top**:
  the new-task row as a drop target means "first"; `_EndEntry` takes "end of list".
- **Touchpad rubber band** (`DesktopBouncingScrollPhysics`; user: lists fine, settings not):
  Flutter brakes a drag step only by the overscroll already there, so Windows' 30–60 px touchpad
  steps went past the end almost whole; now integrated per pixel, a fling hands at most 400 px/s to
  the spring, a flick let go past an end returns on a stiffer spring. 0.10.1: a held pull in the
  settings jumped back because `SingleChildScrollView` clamps its offset on every layout, and a row
  lighting up under the resting pointer lays the page out. Pages (`ShellPage`, details pane) use
  `AppScrollView` (sliver viewport) instead; shrink-wrapped menus, modals and sheets keep theirs.
- **Flag glide**: a flag change is pinned for `AppMotion.flagLinger` (500 ms, kept under reduced
  motion) in `TaskPane._flagPins`, then the row flies as a plain row (`_fly`, zero padding) from its
  old to its new rect while the old place shrinks and the new grows on complementary curves.
- **Haptics** (`AppHaptics`, Android constants checked in the engine's `PlatformPlugin.java`):
  `vibrate` is the strongest click there, `heavyImpact` is weaker than `mediumImpact`; desktops skip.
- **Ticked repeats show in Scheduled** (user): `smartTasks(SmartList.scheduled)` includes waiting
  tasks, and details stay open for them there (`_hasDetails` in `app_shell.dart`).
- **Undone repeats catch up** (user): `TaskStore.catchUpRepeats` (store creation, `dayMayHaveChanged`)
  moves them to `Recurrence.catchUp`, the latest series date on or before today, COUNT reduced. A
  reminder that went off for an open repeating task is planned at the next date with `follows`, which
  keeps the shown notification until the new one replaces it under the same id (Windows: no cancel
  first, which would remove the shown toast).
- **Pickers**: touch → Material month grid and a Cupertino wheel in small dialogs; desktop →
  `AppCalendar`/`AppTimeList` in popovers, `AppTimeField` as a combobox.
- **Notification small icon**: `res/drawable/ic_notification.xml`, kept by `res/raw/keep.xml`.
- **No real Liquid Glass on Windows** (user, 2026-12-13); do not bring it up again.
- **Hidden repeating tasks are marked, not derived** (`Task.hiddenUntilDue`, set only by a tick, synced
  as `X-TASKS-HIDDEN-UNTIL-DUE`); reminders still plan them, geofences skip them.
- **Reminder buttons on Android run in the plugin's own engine**, which forwards to the app's
  `DatabaseLease` port when the app runs.
- **Sheets complete after their exit animation** (`showAppSheet` returns `route.completed`): a row
  added or removed while a modal route was closing tripped the debug semantics assertion `'node.built'`.
  On touch every dialog is such a sheet.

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
  date after both its due date and today (no copies for missed days); DTSTART = DUE, moved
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
- **Linux**: tested on GitHub under Xvfb with a stand-in notification service, not on a real GNOME or
  KDE. A background sync with an account there is untested (without one it is). On the user's laptop
  (CachyOS, Hyprland with DankMaterialShell, gnome-keyring; `ssh linux-laptop`, login shell fish) the app
  ran once without a window; no reminder was shown there yet. That session runs no XDG autostart, so the
  agent needs a line in its Hyprland configuration (README, Install on Linux).
- **Glass on Windows/Linux** stays an imitation, by the user's choice (see the decision above).
- Per-monitor wallpapers, snap layouts.
- **Goldens** only compare on Windows ARM64.

## Verification state (2026-12-16)

- 0.11.2: `test/linux/install_test.sh` fails on the old script and passes on the new one (run on the
  laptop, whose library list of 260 KB showed the bug). The builds need glibc 2.34.
- v0.11.1 was tagged but never published: two migration tests used the real clock, and from 2026-12-16
  on their weekly task moved on by itself. Fixed; the suite also passed with the date shifted by 1, 45
  and 400 days.
- `flutter analyze`: no issues. `flutter test`: 429 passed, 2 skipped. New in 0.11.0: folded subtasks
  across runs, Google re-import of a moved-on series (fails on the old code), the widget snapshot without
  a widget tree, the sign-in against a local stand-in server and on the page, what the app writes for
  the agent. `test/linux/agent_test.py`: 10 passed in WSL (Ubuntu 24.04), gcc and clang without warnings.
- `test/linux/app_test.py` on both architectures: the built app planned a reminder, it showed on the
  minute with the app closed, its button ticked the task off without a window; second launch, a background
  sync without an account and ticking off through the open app worked too.
- v0.11.2 released by run 49888505679 (7 assets), CI on main green.
- v0.11.0 released by run 49563527434 (7 assets), CI on main green. The test job was re-run once: the
  stand-in server of the sign-in test failed on a cut-off request, about one run in twenty (fixed after
  the tag, 0932edf). Earlier: v0.10.1 run 49528562792, v0.10.0 run 49378704609.
- Repo public since 2026-12-11 (history audited: noreply identity only, no keys or personal data).
- **Not verified on devices**: haptic strength, the flag glide, the touchpad band on the laptop, a
  follow-up notification replacing a shown one (Windows and Android); the notification icon; older: the
  Android background run, Linux desktop, setup exe end to end, real Nextcloud, toast click with the app
  closed.

---

## Log

### 2026-12-16
- v0.11.2: false "libsecret is missing" (`ldconfig | grep -q` under pipefail; ldconfig off Debian's
  PATH); the agent needed glibc 2.38 through `atoi`, the release job now checks for 2.35.

### 2026-12-15
- v0.11.0: Linux reminders, background sync and single instance; browser sign-in; Mark as done without a
  window (Windows) and with the widget following (Android); folded subtasks kept; gallery complete.
- v0.10.1: pages (settings, account, Google import, details) keep the rubber band while held.

### 2026-12-14
- v0.10.0: flag pop and glide, more haptics, touchpad band without jumps, repeats in Scheduled and
  caught up. v0.9.0: tasks at the top, double tap flags, long press menu, two-line rows, pickers.

### Earlier
- 2026-12-13: v0.8.0, ticked repeats hidden until due (schema v6), Mark as done, database lease.
- 2026-12-11: v0.7.x, settings as pages, undo toast, phone details page, quick add, sheets on touch;
  CI builds and releases on GitHub; repeating tasks (schema v5), Takeout series imported.
- 2026-12-10: swipe actions, Takeout cleanup (v0.6.0); Android background sync, setup exe, Linux
  keyring and packaging (v0.5.0); Google import, backups (v0.2.0); reminders, Windows background sync
  (v0.3.0); attachments, location reminders, Android widget, schema v4.
- 2026-12-09: CalDAV sync, app icon, rename to "Tasks", touch drag and menu, Android glass/Keystore/
  back button; strike-through and completed section, drag animations, language setting, Nextcloud
  account, install scripts, self-drawn Mica, native ARM64 toolchain, settings, custom title bar.
- 2026-12-08: design system primitives, tasks UI (selection, keyboard, details, undo, drag & drop),
  Drift persistence with per-field dirty bits.
