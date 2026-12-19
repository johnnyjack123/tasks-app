# Progress

_Last updated: 2026-12-19 · v0.16.0: widget strike-through and rows moving up at once, quick add after its window, MIT license_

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
  across devices (`ACKNOWLEDGED`); places saved under names (also added in Settings → Saved Places) and
  synced as files in `Tasks/data/places`;
- appearance, language, folded subtasks, all-day time and deadline settings synced in
  `Tasks/data/settings.json`;
- deadlines written into a task ("bis 24. Dezember") remind ahead, lead and frequency settable;
- an Android home-screen widget: "+" opens the quick add sheet with the keyboard; ticks play out as in
  the app from Android 12 on (fill, strike-through, 800 ms linger, the rows below moving up);
- a public `README.md` with rendered screenshots, MIT license; the handbook is `docs/DEVELOPMENT.md`;
- settings pages with grouped rows; an undo toast after ticking; flagged tasks first; new tasks at the
  top; rows cut after two lines with a fade; a flag pops on and the task glides up; haptics on phones;
- on phones: page turns by swiping, double tap flags, a long press opens the menu or drags, sheets;
  on desktops: a time list below the time field, pickers in popovers, a touchpad rubber band.

## Next step

The user tests 0.16.0 on the phone (confirmed in 0.15.0: theme sync, places, the place row, the tick
in general): the widget's "+" opening the keyboard every time (it did only once after placing the
widget), its backdrop fading rather than moving, the strike-through on a tick and back on a second
tap, the rows below moving up at once. Fix what they report.
Still unconfirmed from 0.12.0: widget chevron/+/tick, no false arrival after airplane mode, a dated place
reminding only after its time; from before: browser sign-in against the real Nextcloud, Mark as done on a
Windows toast with the app closed, haptic strength, the flag glide, the notification icon.

## In flight / half-finished

Nothing.

## Decisions made this session

- **Proxy-compressed ETags** (0.15.0): the user's Apache (mod_deflate, behind openresty) gives a gzip
  answer the ETag `"…-gzip"`, so every `If-Match` after the first write got 412. `DavClient.get` asks
  for `identity`; `FakeCalDav.compressesLikeApache` (default on) keeps the tests honest. A synced key
  missing from the file takes its default (`applyThemeSettings`), except the per-device backdrop.
- **Widget rows from Android 12** (0.15.0): the widget's own views (`addStableView` by task id,
  `animateLayoutChanges`), a `CheckBox` with an animated selector; `WidgetTickReceiver` holds the row
  800 ms (`goAsync`), then `WidgetTickWorker`; `completing`/`gone` stamps keep stale snapshots from
  bringing rows back. Cost: no scrolling (at most 25 rows). Before 12 the old `ListView`.
- **Widget "+"**: the sheet opens after `QuickAddActivity.onEnterAnimationComplete` (channel
  `todo_app/quick_add`, 800 ms fallback): the activity is a task of its own, whose window Android 12+
  animates its own way (`overridePendingTransition` is ignored across tasks), so the backdrop moved
  with it, and a keyboard asked for during it was lost (it worked once, on a cold start, when the sheet
  came after the animation). Then `TextInput.show` once more after the sheet's 320 ms, and on
  `onResume`. `main.dart` gives the draft its id and puts it into the widget snapshot first.
- **Widget strike-through and leaving (0.16.0)**: only the CheckBox changes in the launcher without a
  round trip; everything else is an update. A widget cannot clip an animating view, so the struck
  title lies under an opaque cover (`@color/widget_background`) with the unstruck one; the cover
  translates to the end while its title translates back (two `ViewFlipper`s), a wipe from start to
  end. Flippers animate whenever told a child, so they are told only on change (`Tick`). A leaving row
  is set GONE with a quick fade (row flipper) rather than removed; an empty view with a new stable id
  is added first, so LayoutTransition sets the others up with CHANGE_APPEARING (no delay) rather than
  CHANGE_DISAPPEARING (300 ms delay; the first change of an update wins); updates wait `SETTLE_MS`.
- **README**: short and public, screenshots rendered by `tool/screenshots/` with English sample tasks;
  the handbook is `docs/DEVELOPMENT.md`; MIT license (holder: the GitHub name, not a real name).
- **Places in the settings**: `showPlaceSaver` (`_LocationSheet(onlySaving: true)`).
- **0.12–0.14, in short**: deadlines need a keyword plus a date with a month, remind at the all-day
  time under `<task>#deadline:<date>`; places sync as one JSON file each in `Tasks/data/places` (later
  `modified` wins, a change beats a removal), settings in `Tasks/data/settings.json` (three-way against
  `sync.settings.base`, change times in `sync.changed.<key>`; per device: reminders on/off, backdrop,
  `places.watchHere`, account, Google client); Windows place reminders over an own C++/WinRT channel
  (opt-in, 5/15 min, 250 m accuracy limit, no search); `ACKNOWLEDGED` on the location VALARM so one
  device reminds; a place with a date counts from then, arrivals need DWELL plus a fresh fix; widget
  taps go through `WidgetClickActivity`, "+" is the transparent `QuickAddActivity`.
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
- **0.16.0's widget** is untested on a device: `TasksWidget.kt` and `QuickAddActivity` were
  type-checked locally (kotlinc 2.2.20 from the Gradle cache against android-37 and the Flutter
  embedding jar, with stubs) and the resources linked with aapt2; the real build is CI's. The rows'
  movement is Android's (300 ms, decelerating), not the app's 220 ms.
- **0.12.0's Android side is untested on a device and only compiled by CI**: widget chevron/+/tick,
  `QuickAddActivity` transparency and keyboard, gated fences and their alarms, DWELL and the rechecks.
  After an app update, `widgetQuickAdd` may be the first to open the database and run a migration
  without the lease; rare enough to leave.
- **Glass on Windows/Linux** stays an imitation, by the user's choice (see the decision above).
- Per-monitor wallpapers, snap layouts.
- **Goldens** only compare on Windows ARM64.
- **0.13.0 untested on devices**: the Windows location channel compiled locally (MSVC, /W4 /WX) and a
  probe got a 106 m fix with the coroutine back on the STA thread, but the runner itself is built only by
  CI; two devices may both remind within the sync delay.

## Verification state

- 0.16.0: `flutter analyze` no issues; `flutter test -j 3` 502 passed, 2 skipped; the new keyboard
  test fails without the second request. Widget Kotlin and resources checked locally as noted above.
  Released by run 50545820199 (7 assets, all jobs green, the APK included); CI green.
- 0.15.0: `flutter analyze` no issues; `flutter test -j 3` 500 passed, 2 skipped. The sync test
  fails without the `identity` fix (`Expected: contains '"light"'`), the keyboard test without its
  listener. New goldens for the place row and place sheet, reviewed. Widget Kotlin and resources checked
  locally as noted above; not run on a device. Released by run 50539379505 (7 assets, all jobs green
  first time, the APK included); CI green.
- 0.14.0: 493 passed, released by run 50513980055; 0.13.0: 485 passed, run 50510716629; 0.12.0: 446,
  run 50494925950; v0.11.x runs 49888505679/49563527434 with the Linux install and agent tests green.
- Repo public since 2026-12-11 (history audited: noreply identity only, no keys or personal data).
- **Not verified on devices**: haptic strength, the flag glide, the touchpad band on the laptop, a
  follow-up notification replacing a shown one (Windows and Android); the notification icon; older: the
  Android background run, Linux desktop, setup exe end to end, real Nextcloud, toast click with the app
  closed.

---

## Log

### 2026-12-19
- v0.16.0: widget strike-through and rows moving up at once; quick add opens after its window
  (keyboard, backdrop); MIT license.
- v0.15.0: settings and places write through compressing proxies; places added in the settings; place
  row like the others; widget "+" with keyboard and instant task; widget tick animation (Android 12+);
  public README with screenshots.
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
