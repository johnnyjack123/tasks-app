# Progress

_Last updated: 2026-12-19 · v0.12.0: saved places, places from the task's time, checked arrivals, widget +/tick/list choice_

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
- attachments uploaded to Nextcloud (a clip in the row); location reminders on Android, shown in the
  row with their action, counting from the task's time if it has one, places saved under names;
- an Android home-screen widget: list chosen from its name, "+" opens the quick add sheet over the home
  screen, its circles tick tasks off;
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

Wait for the user's feedback on 0.12.0 on the phone: the widget's chevron, "+" (sheet over the home
screen, keyboard, task arriving in the app) and ticking; no false arrival after airplane mode; a place
with a date reminding only after it; subtasks staying above the keyboard. Then the user's answer on syncing
places and Windows location reminders (open questions). Still unconfirmed from before: the browser sign-in against their real Nextcloud, Mark as
done on a Windows toast with the app closed, haptic strength, the flag glide, the notification icon.

## In flight / half-finished

Nothing.

## Decisions made this session

- **A place with a date reminds only at the place, from that time on** (user, 2026-12-19): the due time,
  or the start of the day for a date alone (`placeCountsFrom`). `wantedReminders` skips tasks with a
  place on every platform, so desktops stay quiet for them too: the time means "from then", not
  "remind then". Android registers a gated fence from an exact alarm (`GeofenceArmReceiver`); a newly
  armed arrival uses `INITIAL_TRIGGER_DWELL`, so being there already at that time counts. Waiting
  repeating tasks are registered ahead with their next date; subtasks hidden only with a parent are not.
  `key()` appends notBefore only when present, so places fired before 0.12.0 do not fire again.
- **False arrivals** (user: fired after a night in airplane mode): Android's geofences count a position
  as inside when the place is within its accuracy circle. Now arrival = DWELL 2 min; every transition is
  checked against `triggeringLocation` (NO when clearly outside, UNSURE when accuracy >
  max(radius, 100 m)), unsure ones against a fresh high-accuracy fix, then up to 5 rechecks 2 min apart
  (`GeofenceCheckReceiver`). Arrival reminders come about 2 minutes later than before.
- **Saved places stay on the device** (`places.saved` in the settings table): CalDAV has no field for
  them; a task takes the saved name as its place title, which syncs. A place within 50 m of a saved one
  shows under the saved name (`SavedPlacesController.placeOf`).
- **Widget actions**: rows have one tap template, so both taps go through `WidgetClickActivity`
  (Theme.NoDisplay trampoline). A tick removes the task from the snapshot at once, then
  `WidgetTickWorker` (WorkManager, unique `widget-tick`, APPEND_OR_REPLACE) runs `widgetTickInBackground`.
  "+" is `QuickAddActivity`, a transparent `FlutterActivity` running `widgetQuickAdd`, which only reads
  the database (WAL allows it beside the app) and hands the task on like a tick (`DatabaseLease`
  'add' message, `forwardNewTask`/`onAdd`; `changeTasksInBackground` otherwise).
- **Keyboard**: pages end above the keyboard (outer `Padding` by `viewInsets.bottom`) instead of padding
  their content, which kept `showOnScreen` from scrolling the focused field into view. Text fields ask for
  sentence capitals, except passwords and URLs (`AppTextField.plain`).
- **Earlier sessions, in short** (README has the details): Linux uses `tasks_agent` from XDG autostart
  (whole plan via `NotificationBackend.settle`), not systemd timers; login name and user id are separate
  (`NextcloudAccount.user`/`.userId`), browser passwords are withdrawn at sign-out; `-Embedding` marks a
  toast start on Windows (window hidden until the click says what it wants); `packages/engine_channels`
  gives every Android engine the app's channels; double tap flags, a long press holds then opens the menu
  (`_HoldThenDrag`); new tasks go to the top; touchpad rubber band integrated per pixel
  (`DesktopBouncingScrollPhysics`), pages use `AppScrollView`; flag glide pinned for
  `AppMotion.flagLinger`; `AppHaptics` (`vibrate` is Android's strongest click); ticked repeats show in
  Scheduled and undone ones catch up (`TaskStore.catchUpRepeats`, `follows` replaces the shown
  notification); touch pickers are Material grid + Cupertino wheels, desktop ones popovers; no real Liquid
  Glass on Windows (user, do not raise again); hidden repeats are marked (`Task.hiddenUntilDue`, synced);
  Android reminder buttons run in the plugin's engine and forward to the app's `DatabaseLease`; sheets
  complete after their exit animation (`route.completed`).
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

- **Sync saved places? Location reminders on Windows?** (asked 2026-12-19): proposed one JSON file per
  place in the user's Nextcloud files over WebDAV, with ETag and `If-Match` like CalDAV (no SQLite file,
  no own server); Windows only while the app or its 15-minute task runs, with Wi-Fi positions, and
  `ACKNOWLEDGED` on the alarm so phone and laptop do not both remind. Waiting for the user's choice.

## Known issues / debt

- **Not tested against a real Nextcloud** (only `test/helpers/fake_caldav.dart`), and nothing Android
  ran on a device yet: reminders, geofences, widget, file opening are built but unverified there.
- **Toast click while the app is closed** (Windows): COM registration checked, the click itself not.
- **Linux**: a reminder showed on the user's laptop (user, 2026-12-19; CachyOS, Hyprland with
  DankMaterialShell, gnome-keyring; `ssh linux-laptop`, login shell fish). The agent starts from
  `~/Dokumente/Programmieren/hyprshell/hyprland.lua` (`hl.on("hyprland.start", …)`), as that session runs
  no XDG autostart. A background sync with an account there is untested.
- **0.12.0's Android side is untested on a device and only compiled by CI**: widget chevron/+/tick,
  `QuickAddActivity` transparency and keyboard, gated fences and their alarms, DWELL and the rechecks.
  After an app update, `widgetQuickAdd` may be the first to open the database and run a migration
  without the lease; rare enough to leave.
- **Glass on Windows/Linux** stays an imitation, by the user's choice (see the decision above).
- Per-monitor wallpapers, snap layouts.
- **Goldens** only compare on Windows ARM64.

## Verification state (2026-12-19)

- 0.12.0: `flutter analyze` no issues; `flutter test` 446 passed, 2 skipped. New: saved places (match
  within 50 m, rename, persistence, saving from the place sheet), the row's place and clip, places gated
  by date and the time reminder skipped, the waiting repeat registered ahead, the lease's 'add', the
  widget's target and draft JSON, the widget's sheet handing back a task or nothing, capitals, subtasks
  above a 330 px keyboard (fails on the old details page: field at 685 px). New goldens:
  `location_saving_phone.png`, `saved_places_phone_dark.png`; `app_details_attachments_light.png` changed.
  Each of the four commits was checked on its own in a worktree. Released by run 50494925950 (7 assets,
  the Android build compiled the new Kotlin), CI on main green.
- Earlier: v0.11.2 run 49888505679, v0.11.0 run 49563527434 (released, CI green); the Linux install
  test and `test/linux/agent_test.py`/`app_test.py` passed (reminder on the minute with the app closed,
  its button ticked off without a window). v0.11.1 was tagged, never published (date-bound test).
- Repo public since 2026-12-11 (history audited: noreply identity only, no keys or personal data).
- **Not verified on devices**: haptic strength, the flag glide, the touchpad band on the laptop, a
  follow-up notification replacing a shown one (Windows and Android); the notification icon; older: the
  Android background run, Linux desktop, setup exe end to end, real Nextcloud, toast click with the app
  closed.

---

## Log

### 2026-12-19
- v0.12.0: places saved under names; place and attachments shown in rows; a place with a date counts
  from then; arrivals checked against the position (false arrival after airplane mode); fields stay
  above the keyboard; sentence capitals; widget list choice, "+" and ticking.
- hyprshell (the user's Hyprland config on the laptop): 15 commits rewritten to the noreply address
  (dates kept, repo-local `user.email` set) and pushed to github.com/johnnyjack123/hyprland (private).

### Earlier
- 2026-12-16: v0.11.2, Linux install script's false "libsecret missing"; agent without glibc 2.38.
- 2026-12-15: v0.11.0, Linux reminders/background sync/single instance, browser sign-in, Mark as done
  without a window; v0.10.1 pages keep the rubber band while held.
- 2026-12-14: v0.10.0 flag glide, haptics, touchpad band, repeats caught up; v0.9.0 tasks at the top,
  double tap flags, long press menu, two-line rows, pickers.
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
