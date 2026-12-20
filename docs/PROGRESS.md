# Progress

_Last updated: 2026-12-20 · v0.20.0: no departure reminder without a stay first; README in the app folder_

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
- attachments uploaded to Nextcloud (a clip in the row), deleted there 14 days after no task links to
  them; location reminders on Android and (opt-in, Wi-Fi, 5/15 min) Windows, from the task's time if it
  has one, once across devices; places saved under names, synced in `data/places` of the app folder;
- appearance, language, folded subtasks, all-day time and deadline settings synced in its
  `data/settings.json`;
- an app folder of its own in Nextcloud (`Tasks`, numbered when the name is taken, marked
  `.tasks-app`, with a `README.txt`), named in a notice after signing in; `FileGuard` keeps every file
  request inside it;
- deadlines written into a task ("bis 24. Dezember") remind ahead, lead and frequency settable;
- an Android home-screen widget whose rows scroll: "+" opens the quick add sheet with the keyboard;
  ticks play out as in the app from Android 12 on (fill, strike-through, 800 ms linger, fade);
- a public `README.md` with rendered screenshots, MIT license; the handbook is `docs/DEVELOPMENT.md`;
- settings pages with grouped rows; an undo toast after ticking; flagged tasks first; new tasks at the
  top; rows cut after two lines with a fade; a flag pops on and the task glides up; haptics on phones;
- on phones: page turns by swiping, double tap flags, a long press opens the menu or drags, sheets;
  on desktops: a time list below the time field, pickers in popovers, a touchpad rubber band.

## Next step

The user tests 0.20.0: a leaving reminder for a place far away stays quiet (0.19.0 reminded of one
the phone had never been near); one set while at the place reminds on leaving after two minutes there.
`README.txt` appears in their `Tasks` (taken over by 0.19.0, `.tasks-app` in it); the notice shows
after a new sign-in. Also open from 0.17.2/0.18.0: a tapped
widget row opening the task, ticks smooth through `WidgetClickActivity`; the attachment cleanup shows
only 14 days after a deletion. Fix what they report.
Still unconfirmed from 0.12.0: widget chevron/+/tick, no false arrival after airplane mode, a dated place
reminding only after its time; from before: browser sign-in against the real Nextcloud, Mark as done on a
Windows toast with the app closed, haptic strength, the flag glide, the notification icon.

## In flight / half-finished

Nothing.

## Decisions made this session

- **Widget rows from Android 12 (0.17.0)**: a `ListView` filled by `RemoteCollectionItems` (stable
  ids), as the user wants to scroll; 0.15/0.16's `animateLayoutChanges` rows jumped anyway. One tap
  template per list, `WidgetClickActivity` for ticks too. The row's `CheckBox` is `focusable="false"`
  (0.17.2): a list skips item clicks on rows holding a focusable view (`AbsListView.isItemClickable`).
  The linger is a `Handler` post (`TasksWidget.tick`), never a held broadcast (they queue per app);
  `completing`/`gone` stamps keep stale snapshots from bringing rows back.
- **Widget "+"** opens the sheet after `QuickAddActivity.onEnterAnimationComplete` (800 ms fallback),
  `TextInput.show` again after 320 ms and on `onResume`. **Strike-through**: an opaque cover slides off
  the struck title (two `ViewFlipper`s), told to animate only as a tick plays (`Tick.STRIKING`).
- **0.12–0.16, in short**: `DavClient.get` asks for `identity`, as the user's Apache gzips and tags
  `"…-gzip"`; README screenshots from `tool/screenshots/`, MIT under the GitHub name; deadlines need a
  keyword plus a date with a month (`<task>#deadline:<date>`); places one JSON file each (later
  `modified` wins, a change beats a removal), settings three-way against `sync.settings.base` (per
  device: reminders on/off, backdrop, `places.watchHere`, account, Google client); Windows place
  reminders over an own C++/WinRT channel (opt-in, 250 m accuracy limit); `ACKNOWLEDGED` on the
  location VALARM; arrivals need DWELL plus a fresh fix.
- **Earlier sessions, in short** (docs/DEVELOPMENT.md has the details): Linux `tasks_agent` from XDG
  autostart, not systemd timers; `NextcloudAccount.user`/`.userId` differ; `-Embedding` marks a toast
  start on Windows; `packages/engine_channels` for every Android engine; `_HoldThenDrag`,
  `DesktopBouncingScrollPhysics`, `AppScrollView`, `AppMotion.flagLinger`, `AppHaptics`;
  `TaskStore.catchUpRepeats`; no real Liquid Glass on Windows (user, do not raise again);
  `Task.hiddenUntilDue` synced; reminder buttons forward to `DatabaseLease`; `route.completed`; Task
  Scheduler sync behind named mutexes; IExpress setup; no Windows widgets (user declined).
- **Departures (0.20.0)**: the user got a leaving reminder for a place many kilometres away they had
  not been to. Android's "inside" can come from a fix kilometres wide (see the arrivals), and the
  departure check only asked whether the phone was outside now. A departure now needs a confirmed
  stay (DWELL plus a precise fix inside, `KEY_PRESENT`); an unsure stay counts as none. Not testable
  here: the logic needs Android's Context and Play services, only type-checked with kotlinc.
- **App folder and guard (0.19.0)**, the user's design: never reuse a `Tasks` of the user's, as it may
  be cluttered unnoticed or shared, leaking private attachments; take `Tasks`, else `Tasks (2)`, … (files
  of the name count as taken; MKCOL's 405 skips to the next name). A hidden marker lets a second device
  find the folder instead of numbering one more; a `Tasks` with `data/settings.json` or `data/places`
  (every install before 0.19.0) is taken over and marked, so no data moves. Set up at sign-in, then a
  notice (`_AppFolderNotice`, the toast only after it, as it covered the button on a phone), else by
  the next sync (`withAppFolder` in `SyncController.forPersistence` and `runBackgroundSync`; a found
  folder starts no extra sync). `FileGuard` is the one gate (`DavClient.send`, every redirect hop and a
  MOVE destination; `NextcloudFiles._request`); it tells the server by host only, as a redirect may
  switch to TLS or another path. Locally only `pendingPath` deletions needed a check (`isInside`).
- **Attachment cleanup (0.18.0)**, as the user asked ("delayed by two weeks or so, in case I restore
  it"): `AttachmentCleanup` runs after each sync (app `afterSync`, `runBackgroundSync`), diffing the
  links of all tasks against the last run's (`attachments.cleanup`, per device), and deletes a file 14
  days after its link went, then its folder if empty. Only `<app folder>/<title> (<id>)/<file>`
  (`isDeletable`); the first run only records. A diff, not a hook on deletion, so deletions from other
  devices and removed attachments count too.
- **Gradle cache in release.yml**: keyed by Flutter version + Gradle files + `pubspec.lock` with
  `restore-keys`; the old key never changed, so newer plugin artifacts were fetched every build and
  Maven Central answered 429 twice on 2026-12-20 (rerun of the failed job fixed it).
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
- **Widget (0.17.2)**: the tap fix is untested on a device (local check: kotlinc 2.2.20 from the
  Gradle cache against android-37 with stubs, aapt2). Rows close up without animation; at most 50 tasks
  (`HomeWidgetSnapshot.taskLimit`); a tick starts a windowless activity, which a launcher may animate.
- **Attachment cleanup (0.18.0) and the app folder (0.19.0)** ran only against `FakeCalDav`; a real
  Nextcloud's PROPFIND of the files root and DELETE on a folder are untested. Files of tasks deleted
  before 0.18.0 stay. A device still on 0.18 or older writes to `Tasks` whatever the folder is: update
  all devices before signing in a new account.
- **0.12.0's Android side is untested on a device and only compiled by CI**: widget chevron/+/tick,
  `QuickAddActivity` transparency and keyboard, gated fences and their alarms, DWELL and the rechecks.
  After an app update, `widgetQuickAdd` may be the first to open the database and run a migration
  without the lease; rare enough to leave.
- **Glass on Windows/Linux** stays an imitation, by the user's choice (see the decision above).
- Per-monitor wallpapers, snap layouts.
- **Goldens** only compare on Windows ARM64.
- **0.13.0**: the Windows location runner is built only by CI (a local probe got a fix); two devices
  may both remind within the sync delay.

## Verification state

- 0.20.0: `GeofenceReminders.kt` type-checked with kotlinc 2.2.20 against android-37 and the Play
  services jars from the Gradle transforms cache (resources linked with aapt2); README tests added to
  `app_folder_test.dart` (both languages, once per run, an existing one kept); 532 passed, 2 skipped.
  Released by run 50676420944 (7 assets, all green). Not run on a phone.
- 0.19.0: `flutter analyze` no issues; `flutter test -j 3` 529 passed, 2 skipped, with
  `test/features/sync/app_folder_test.dart` (guard rules, nothing sent for a refused request, numbered
  folder, a file of the name, second device by marker, takeover, no files), the background run setting
  up `Tasks (2)` beside a user's `Tasks`, no extra sync, the stored folder; goldens
  `app_folder_notice_light`/`_phone_dark` reviewed, footer goldens updated. Released by run
  50651004715 (7 assets, all green first time); CI green. Real Nextcloud: not run.
- 0.18.0: 510 passed, 8 new cleanup cases, run 50638957856. 0.17.x: widget Kotlin checked with kotlinc
  and aapt2 locally, the cause read in android-36's `AbsListView`; runs 50616939302, 50628631013,
  50637678706; on the phone 0.17.0/0.17.1 scrolled, unticked and faded, a tapped row opened nothing.
- 0.12.0–0.16.0: 446/485/493/500/502 passed, all released by CI; v0.11.x Linux tests green.
- Repo public since 2026-12-11 (history audited: noreply identity only, no keys or personal data).
- **Not verified on devices**: haptic strength, the flag glide, the touchpad band, a follow-up
  notification replacing a shown one, the notification icon, the Android background run, setup exe end
  to end, real Nextcloud, toast click with the app closed.

---

## Log

### 2026-12-20
- v0.20.0: a departure reminds only after a confirmed stay at the place; `README.txt` in the app folder.
- v0.19.0: the app's Nextcloud files in its own folder (`Tasks`, else numbered), a notice after
  signing in, `FileGuard` around every file request, local deletions only in the app's folders.
- v0.18.0: files no task links to are deleted from Nextcloud after 14 days; the Gradle cache follows
  the packages.
- v0.17.x: the widget's rows scroll on Android 12+ too, a second tap takes a tick back, a ticked row
  fades; a tapped row opens its task again (0.17.2: the check box was focusable).

### 2026-12-19
- v0.16.0 widget strike-through, quick add after its window, MIT; v0.15.0 compressing proxies, places
  in settings, widget "+" and tick animation, README; v0.14.0 synced settings; v0.13.0 deadlines,
  synced places, Windows place reminders; v0.12.0 named places, widget list choice, "+" and ticking.
- hyprshell (the user's Hyprland config on the laptop): 15 commits rewritten to the noreply address
  and pushed to github.com/johnnyjack123/hyprland (private).

### Earlier
- 2026-12-16/15: v0.11.x, Linux reminders, background sync and agent, browser sign-in, Mark as done
  without a window. 2026-12-14: v0.10.0/v0.9.0 flag glide, haptics, touchpad band, tasks at the top.
- 2026-12-13/11: v0.8.0 hidden repeats (schema v6), database lease; v0.7.x settings pages, CI releases,
  repeating tasks. 2026-12-10: v0.2–v0.6 imports, backups, reminders, background sync, attachments,
  location reminders, Android widget.
- 2026-12-09/08: CalDAV sync, Mica, title bar, ARM64 toolchain, design system, tasks UI, Drift.
