# Progress

_Last updated: 2026-12-19 · v0.14.0: settings synced via Nextcloud files; v0.13.0 deadlines, places sync, Windows place reminders_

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
- attachments uploaded to Nextcloud (a clip in the row); location reminders on Android and (opt-in,
  Wi-Fi, every 5/15 min) Windows, shown in the row, counting from the task's time if it has one, once
  across devices (`ACKNOWLEDGED`); places saved under names and synced as files in `Tasks/data/places`;
- appearance, language, folded subtasks, all-day time and deadline settings synced in
  `Tasks/data/settings.json`;
- deadlines written into a task ("bis 24. Dezember") remind ahead, lead and frequency settable;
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

The user tests 0.13.0/0.14.0 now ("Danach teste ich alles mal"): a deadline in a real task reminding at
the all-day time; saved places and `settings.json` appearing in `Tasks/data` and on the other device; on
Windows, "Check places on this PC" reminding on arrival (Settings → Privacy → Location must allow desktop
apps) and the phone staying quiet afterwards. Fix what they report.
Still unconfirmed from 0.12.0: widget chevron/+/tick, no false arrival after airplane mode, a dated place
reminding only after its time; from before: browser sign-in against the real Nextcloud, Mark as done on a
Windows toast with the app closed, haptic strength, the flag glide, the notification icon.

## In flight / half-finished

Nothing.

## Decisions made this session

- **Deadlines from text** (user, 2026-12-19): a keyword (bis, spätestens, Frist, fällig, Abgabe, by,
  until, due, ...) plus a date with a month; day-only dates are left out (they would recur monthly).
  Reminders at the all-day time (09:00 without one), keyed `<task>#deadline:<date>` beside the task's
  own; default 3 days ahead, daily. `Reminder.key` made the diff key separate from the task id.
- **Places sync through files, not CalDAV** (user: "in /Tasks/data/places, falls wir mal noch anderes
  syncen"; Nextcloud-only is fine): one pretty JSON per place, file named after the place for reading,
  identity = `id` inside. `PlacesState` keeps file name/ETag per id, changed ids and tombstones;
  `SavedPlacesController.applySync` keeps edits made during a sync. The later `modified` wins; a local
  change beats a remote removal; same-named never-synced places merge; a missing folder re-uploads all.
- **Windows place reminders** (user: "baue gleich beides"): own runner channel over
  `Windows.Devices.Geolocation` (C++/WinRT, library `runner_location` with C++20 + exceptions), since
  geolocator_windows downloads NuGet at build time. Opt-in (`places.watchHere`), 5 min in the app,
  15 min in the background task (also without an account). Accuracy limit 250 m (this PC: 106 m by
  Wi-Fi; Android keeps 100 m). Transition between looks, like Android's; a dated arrival fires if
  already there. No search on Windows (no geocoder; Bing Maps is gone): saved places + current position.
- **`ACKNOWLEDGED` on the location VALARM** (RFC 9074): set by whichever device reminded;
  `wantedGeofences` skips reminded places unless a repeating task's next date is later. Android reports
  fired fences via `takeFired` before the background sync, so the mark syncs in the same run.
  `TaskLocation.copyWith` drops it, so a changed place reminds again.
- **Settings sync** (user: everything suggested except the Google client id): one file, entries with
  ISO `modified`; three-way against `sync.settings.base`; local change times noted by
  `AppSettingsStore.save` (`sync.changed.<key>`, not for `fromSync`); a never-synced device takes the
  file's values; collapsed = an entry per task id (ids are CalDAV UIDs, the same everywhere). Kept per
  device: `reminders.enabled`, `theme.backdrop`, `places.watchHere`, account, Google client.
  `ThemeController.update` applies mode and config with one notification, else the listener would store
  the old rest in between.
- **0.12.0, in short**: a place with a date counts only from then (`placeCountsFrom`; gated fences
  armed by an exact alarm, `INITIAL_TRIGGER_DWELL` when fresh); arrivals need DWELL 2 min and a position
  that bears them out (fresh fix, up to 5 rechecks) against false arrivals after airplane mode. A task
  takes a saved place's name as its title; within 50 m a place shows under the saved name.
- **Widget and keyboard (0.12.0)**: both row taps go through `WidgetClickActivity`; ticks run in
  `WidgetTickWorker`; "+" is the transparent `QuickAddActivity` handing tasks on like a tick. Pages end
  above the keyboard (outer `Padding`), so `showOnScreen` scrolls fields into view.
- **Earlier sessions, in short** (docs/DEVELOPMENT.md has the details): Linux uses `tasks_agent` from XDG autostart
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
- **Older, in short** (docs/DEVELOPMENT.md): Task Scheduler background sync behind named mutexes; attachments copied
  in, uploaded before the sync, never overwritten or deleted remotely; Apple's location alarm format;
  WorkManager on Android; IExpress setup; Secret Service on Linux; no Windows widgets (user declined).
- **Touch rows**: the check circle takes taps over gutter and gap (`AppPressable.hitPadding`).
- **Builds run on GitHub, not locally** (the user's request: the machine ran out of memory). Each job
  on a runner of its own architecture (`windows-11-arm` for arm64 and for the tests, since goldens are
  made on ARM64). The tag's annotation is the release notes (`git tag --cleanup=verbatim`).
- **The APK stays signed with the user's debug key** (certificate SHA-256 `553f7e5c…`), from the secret
  `ANDROID_DEBUG_KEYSTORE`, whose path `build.gradle.kts` takes from `TASKS_SIGNING_KEYSTORE`: on the
  runner AGP looked elsewhere for its default key and made a new one, which shipped in the first v0.6.0
  APK (replaced by a correctly signed one within the hour). The workflow now checks the certificate.
  I may not read the keystore (deny rule); the user set the secret.
- **Page turns** keep both pages in the tree (Offstage); **repeats follow Apple** (a completed copy,
  the task moves to the first date after due date and today; own RRULE engine, other rules verbatim).

## Open questions for the user

None.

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
- **0.13.0 untested on devices**: the Windows location channel compiled locally (MSVC, /W4 /WX) and a
  probe got a 106 m fix with the coroutine back on the STA thread, but the runner itself is built only by
  CI; places sync only against the fake server; two devices may both remind within the sync delay.

- 0.14.0: `flutter analyze` no issues; `flutter test` 493 passed, 2 skipped. New `settings_sync_test.dart`
  (8: first upload and a new device, different settings and folding merged, later change wins either
  order, missing/unreadable file, file or setting changed during a sync, change marks, controllers
  without echo, against `FakeCalDav`); background run syncs settings. Golden `settings_en_light.png`
  (footer under Nextcloud). Released by run 50513980055 (7 assets, all jobs green first time); CI green.
- 0.13.0: 485 passed (deadlines 16, places sync 11, place watch 11); `location.cpp` compiled locally with
  MSVC; released by run 50510716629 (Linux arm64 `app_test.py` flaky once, green on rerun).
- 0.12.0: 446 passed; released by run 50494925950 (7 assets), CI on main green.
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
- v0.14.0: appearance, language, folded subtasks, all-day time and deadline settings synced.
- v0.13.0: deadline reminders from text; saved places synced through `Tasks/data/places`; place
  reminders on Windows (opt-in) and `ACKNOWLEDGED` so only one device reminds.
- v0.12.0: places saved under names; place and attachments shown in rows; a place with a date counts
  from then; arrivals checked against the position (false arrival after airplane mode); fields stay
  above the keyboard; sentence capitals; widget list choice, "+" and ticking.
- hyprshell (the user's Hyprland config on the laptop): 15 commits rewritten to the noreply address
  (dates kept, repo-local `user.email` set) and pushed to github.com/johnnyjack123/hyprland (private).

### Earlier
- 2026-12-16/15: v0.11.x, Linux reminders, background sync and agent, browser sign-in, Mark as done
  without a window. 2026-12-14: v0.10.0/v0.9.0 flag glide, haptics, touchpad band, tasks at the top.
- 2026-12-13/11: v0.8.0 hidden repeats (schema v6), database lease; v0.7.x settings pages, CI releases,
  repeating tasks. 2026-12-10: v0.2–v0.6 imports, backups, reminders, background sync, attachments,
  location reminders, Android widget.
- 2026-12-09/08: CalDAV sync, Mica, title bar, ARM64 toolchain, design system, tasks UI, Drift.
