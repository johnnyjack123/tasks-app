# Progress

_Last updated: 2026-12-21 · v0.22.0: location log to save from the settings; performance pass (sync writes, counts, keyboard)_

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

The user tests 0.21.0/0.22.0 on the phone over the coming days (they cannot walk about now): no
reminder for a place far away; an arrival still reminds when the app is opened right after arriving;
one reached indoors reminds within the hour of rechecks; a leaving reminder set at the place reminds on
leaving after two minutes there. When one misbehaves they save the location log (Settings → "Standort-
Protokoll sichern") and hand it over: read its header (permissions, location, Wi-Fi scanning, standby
bucket) and the lines around the time, see "Location log" in docs/DEVELOPMENT.md.
If nothing more comes up, the independent audit before 1.0.0 is next (agreed 2026-12-21).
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

- **Widget rows from Android 12 (0.17.0)**: a `ListView` from `RemoteCollectionItems`, one tap template,
  `WidgetClickActivity` for ticks; the `CheckBox` is not focusable (0.17.2, else item clicks are skipped);
  the linger is a `Handler` post, never a held broadcast.
- **Widget "+"** opens the sheet after `QuickAddActivity.onEnterAnimationComplete`; the strike-through
  is an opaque cover sliding off the struck title (`Tick.STRIKING`).
- **0.12–0.16, in short**: `DavClient.get` asks for `identity` (the user's Apache gzips); deadlines
  need a keyword plus a date with a month; places one JSON file each (later `modified` wins), settings
  three-way against `sync.settings.base`; Windows place reminders over an own C++/WinRT channel
  (opt-in, 250 m accuracy limit); `ACKNOWLEDGED` on the location VALARM.
- **Earlier sessions, in short** (docs/DEVELOPMENT.md has the details): Linux `tasks_agent` from XDG
  autostart; `NextcloudAccount.user`/`.userId` differ; `packages/engine_channels` for every Android
  engine; no real Liquid Glass on Windows (user, do not raise again); reminder buttons forward to
  `DatabaseLease`; Task Scheduler sync behind named mutexes; no Windows widgets (user declined).
- **Place checks (0.21.0)**, the user's wish: whenever Android reports a place, a fix measured anew
  (`maxUpdateAge` 0) decides; Android's own position may only confirm, if precise and ≤ 5 min old,
  when no fresh fix comes (background apps get few). Rechecks over ~65 min (2, 3, 5, 10, 15, 30). Found
  meanwhile: each app start removed and re-added every geofence, which loses an arrival in its first
  two minutes; registration is incremental now (`KEY_REGISTERED`), full after boot/update/location
  off/missing permission/a lost `PendingIntent`/weekly. Polling GPS every 15 min was the user's idea
  against missed arrivals; declined, as Android throttles background positions and it costs battery.
  An agent review (two rounds) added: presence dropped whenever Android lost the places; a place
  Android is wrong about is re-added (`startOver`, once per 30 min); retries back off to 12 h; exact
  check alarms; accuracy limit capped at 200 m.
- **Audit before 1.0.0** (user, 2026-12-20/21): an independent multi-agent audit once all features are
  in; none done yet apart from that focused review of `GeofenceReminders.kt` and the 0.22.0
  performance review. `/code-review ultra` reviews a diff, not a whole repo; the local `/code-review`
  takes a path.
- **Location log (0.22.0)**, the user's idea: `PlaceLog.kt` writes distances only, never coordinates,
  to `noBackupFilesDir` (2 × 256 KB); saved by the user through the document picker.
- **Performance (0.22.0)**: two agent reviews (data/sync, rendering); what was done and what was left,
  with reasons, is in docs/DEVELOPMENT.md "Performance". Goldens stayed pixel-identical.
- **Departures (0.20.0)**: the user got a leaving reminder for a place kilometres away they had not
  been to (a coarse "inside", then EXIT). A departure needs a confirmed stay (`KEY_PRESENT`). Kotlin
  logic needs Android's Context and Play services: only type-checked with kotlinc.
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
- **Attachment cleanup (0.18.0)**, as the user asked: after each sync, links diffed against the last
  run's (`attachments.cleanup`); a file goes 14 days after its link, only inside the app folder
  (`isDeletable`); the first run only records.
- **Gradle cache in release.yml**: keyed by Flutter version + Gradle files + `pubspec.lock` (a fixed key
  refetched artifacts; Maven Central answered 429).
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

- **Not tested against a real Nextcloud** (only `test/helpers/fake_caldav.dart`). The user runs the
  APK, but the Kotlin code is only type-checked here (kotlinc), never unit-tested.
- **Place reports (0.21.0)**: whether `getCurrentLocation` with `maxUpdateAge` 0 gets a fix in a
  background receiver within 20 s is untested; without one, Android's precise position or the rechecks
  decide.
- **Toast click while the app is closed** (Windows): COM registration checked, the click itself not.
- **Linux**: a reminder showed on the user's laptop (user, 2026-12-19; CachyOS, Hyprland with
  DankMaterialShell, gnome-keyring; `ssh linux-laptop`, login shell fish). The agent starts from
  `~/Dokumente/Programmieren/hyprshell/hyprland.lua` (`hl.on("hyprland.start", …)`), as that session runs
  no XDG autostart. A background sync with an account there is untested.
- **Widget**: rows close up without animation; at most 50 tasks (`HomeWidgetSnapshot.taskLimit`).
- **Attachment cleanup (0.18.0) and the app folder (0.19.0)** ran only against `FakeCalDav`; a real
  Nextcloud's PROPFIND of the files root and DELETE on a folder are untested. Files of tasks deleted
  before 0.18.0 stay. A device still on 0.18 or older writes to `Tasks` whatever the folder is: update
  all devices before signing in a new account.
- After an app update, `widgetQuickAdd` may be the first to open the database and run a migration
  without the lease; rare enough to leave.
- Glass stays an imitation (user's choice); per-monitor wallpapers, snap layouts; goldens compare only
  on Windows ARM64.
- **0.13.0**: the Windows location runner is built only by CI (a local probe got a fix); two devices
  may both remind within the sync delay.

## Verification state

- 0.22.0: kotlinc type check of `GeofenceReminders.kt` + `PlaceLog.kt`; analyze clean; 536 passed, 2
  skipped; run 50868698047 all green, 7 assets; goldens unchanged by the performance work (two
  updated for the log's row). Not run on a phone.
- 0.21.0: kotlinc type check of `GeofenceReminders.kt` after each review round; analyze clean;
  532 passed, 2 skipped; run 50682622388 all green, 7 assets. Not run on a phone.
- 0.20.0: kotlinc type check of `GeofenceReminders.kt` (android-37, Play services jars from the Gradle
  transforms cache), README tests; 532 passed, run 50676420944. 0.19.0: 529 passed with
  `app_folder_test.dart` (guard, numbered folder, marker, takeover) and the notice goldens, run
  50651004715. 0.18.0: 510 passed, run 50638957856. 0.17.x: widget Kotlin checked with kotlinc and
  aapt2, runs 50616939302/50628631013/50637678706. Real Nextcloud: never run.
- 0.12.0–0.16.0: 446/485/493/500/502 passed, all released by CI; v0.11.x Linux tests green.
- Repo public since 2026-12-11 (history audited: noreply identity only, no keys or personal data).
- **Not verified on devices**: haptic strength, the flag glide, the touchpad band, a follow-up
  notification replacing a shown one, the notification icon, the Android background run, setup exe end
  to end, real Nextcloud, toast click with the app closed.

---

## Log

### 2026-12-21
- v0.22.0: location log (Android) to save from the settings; sync writes batched in transactions,
  counts cached, keyboard no longer rebuilds the list, fewer requests per sync.

### 2026-12-20
- v0.21.0: every Android place report checked with a fresh fix, rechecked for an hour; places added
  and removed only as they change, so opening the app on arrival no longer loses the arrival.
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
