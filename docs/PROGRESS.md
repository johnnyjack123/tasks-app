# Progress

_Last updated: 2026-12-28 · v0.23.0: automatic backups, Microsoft To Do import, first independent audit and its fixes_

## Where we are

Every version is built, tested and published by GitHub Actions (`.github/workflows/release.yml`, on a
pushed `v*` tag from `tool/release.ps1`): tests on Windows on ARM, Windows arm64/x64, Linux x64/arm64
and the arm64 APK in parallel, then the release. `ci.yml` tests every push to main. On top of lists,
subtasks, details, drag & drop, Mica/Glass and CalDAV sync it has:
- Google Tasks import (running Takeout series become repeating tasks), Microsoft To Do import (the
  list as text: name line, then one task per line) and JSON backups;
- automatic backups per device (hourly/daily/weekly, kept a week to a year, only when changed): PC in a
  chosen folder behind fsguard (default `Documents/Tasks-Backups/<computer>`), Android in
  `Download/Tasks-Backups` (MediaStore); restore replaces after an exact preview and backs up first;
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

1. The user tests 0.23.0 when they can: automatic backups (Settings → Daten → Automatische Backups;
   a restore with its preview), the To Do import (Settings → Importieren), and the place reminders as
   listed for 0.21.0/0.22.0 (no reminder far away; arrival when opening the app right after arriving;
   indoors within the hour; leaving after two minutes there). A misbehaving place: they save the
   location log and hand it over (docs/DEVELOPMENT.md "Location log").
2. Ask how they made the To Do text (`Data.txt`, deleted after reading): To Do has no export of its own
   beyond Outlook's PST; the importer reads the shape of that file. Adjust if theirs came otherwise.
3. Before 1.0.0: decide which deferred audit findings (Known issues, "Audit 2026-12-28") to fix; A1
   (Android background sync skipped while the app is open) and Y5/Y6 (moving a task between lists)
   matter most. Then a second, shorter audit of what changed.
Still unconfirmed from earlier versions: widget row tap/ticks, attachment cleanup after 14 days,
browser sign-in against the real Nextcloud, Mark as done on a Windows toast with the app closed.

## In flight / half-finished

Nothing.

## Decisions made this session

- **Automatic backups (0.23.0)**, the user's request: per device (settings keys not synced), restore =
  replace with an exact preview (which tasks go, come back, change) and a backup of the current state
  first; the user chose a visible folder. Lists of a backup from another device are matched by name
  (`matchListsByName`), as their ids differ per device. Each computer gets its own subfolder, as
  OneDrive syncs Documents between PCs.
- **Audit 2026-12-28**: five independent agents (logic, sync, desktop, security, Android) read the
  whole repository; triage fixed 32 findings in 0.23.0 (one commit each, tests that fail without the
  fix where it could be tested), the rest is under Known issues. Android's Kotlin is type-checked with
  kotlinc, the Windows runner syntax-checked with MSVC; the Linux C++ only by CI.
- **Widget (0.17.0)**: rows from `RemoteCollectionItems`, ticks via `WidgetClickActivity`, the
  `CheckBox` not focusable; "+" opens after `onEnterAnimationComplete`.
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
- **Location log (0.22.0)**, the user's idea: `PlaceLog.kt` writes distances only, never coordinates,
  to `noBackupFilesDir` (2 × 256 KB); saved by the user through the document picker.
- **Performance (0.22.0)**: two agent reviews (data/sync, rendering); what was done and what was left,
  with reasons, is in docs/DEVELOPMENT.md "Performance". Goldens stayed pixel-identical.
- **Departures (0.20.0)**: a false leaving reminder far away; a departure needs a confirmed stay
  (`KEY_PRESENT`).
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
- **Attachment cleanup (0.18.0)**: links diffed per sync (`attachments.cleanup`); a file goes 14 days
  after its link, only inside the app folder.
- **Gradle cache**: keyed by Flutter version + Gradle files + `pubspec.lock` (Maven Central's 429).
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

- **Audit 2026-12-28, deferred** (low or needing a design): Y5 a move plus an edit elsewhere may
  revert; Y6 a move's PUT+DELETE has no recovery if the DELETE fails; Y9 servers refusing DTSTART
  without DUE (415); Y10 a tombstone racing a re-add; Y11 unknown TZIDs read as UTC; Y12 multiget
  answers missing hrefs; S7 a shared app folder; S8 redirects to another port; no response size limits;
  D5 the background run may take toast clicks; D7 toasts removed without identity; D11 the Windows
  location coroutine at exit; A1 Android background sync skipped while the activity lives; A6 widget
  at midnight; A7 lease 500 ms; A8 splash wait; A9 ticks dropped after 60 s; A10/A11 held reminders and
  lock-screen alarms; A12 widget tick 800 ms; A14 after a reinstall; L5 notification at midnight; L11
  debug notify. Found while fixing: in debug builds, tasks vanishing behind an open sheet trip a
  Flutter semantics assertion (`node.built`); release builds are unaffected.
- **Backups**: Android keeps them in `Download/Tasks-Backups`; after a reinstall the app no longer owns
  them and lists none, "Aus Datei wiederherstellen" reads them. fsguard guards only the PC backup
  folder, not the rest of the app's files.

- **Not tested against a real Nextcloud** (only `test/helpers/fake_caldav.dart`). The user runs the
  APK, but the Kotlin code is only type-checked here (kotlinc), never unit-tested.
- **Place reports (0.21.0)**: whether `getCurrentLocation` with `maxUpdateAge` 0 gets a fix in a
  background receiver within 20 s is untested; without one, Android's precise position or the rechecks
  decide.
- **Toast click while the app is closed** (Windows): COM registration checked, the click itself not.
- **Linux**: a reminder showed on the user's laptop (2026-12-19; Hyprland, gnome-keyring; `ssh
  linux-laptop`, fish). The agent starts from their `hyprland.lua`, as that session runs no XDG
  autostart. A background sync with an account there is untested.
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

- 0.23.0: analyze clean; `flutter test -j 3` 596 passed, 2 skipped, goldens unchanged; kotlinc type checks of `GeofenceReminders.kt` and
  `DocumentSaver.kt`; MSVC `/Zs` of `windows/runner/main.cpp`. Release run 52301320545 all green
  (Linux C++ built, keyring test against gnome-keyring passed), 7 assets. Not run on a device.

- 0.22.0: 536 passed, run 50868698047; 0.21.0: 532, run 50682622388; 0.17–0.20: 510–532 passed, all
  released by CI, Kotlin type-checked with kotlinc (android-37, Play services jars from the Gradle
  transforms cache). Real Nextcloud: never run.
- Repo public since 2026-12-11 (history audited: noreply identity only, no keys or personal data).
- **Not verified on devices**: haptic strength, the flag glide, the touchpad band, a follow-up
  notification replacing a shown one, the notification icon, the Android background run, setup exe end
  to end, real Nextcloud, toast click with the app closed.

---

## Log

### 2026-12-27/28
- v0.23.0: automatic backups per device with restore preview; Microsoft To Do import; first
  independent audit (five agents), 32 findings fixed, the rest listed under Known issues.

### 2026-12-21
- v0.22.0: location log (Android) to save from the settings; sync writes batched in transactions,
  counts cached, keyboard no longer rebuilds the list, fewer requests per sync.

### 2026-12-20
- v0.21.0 place reports checked with a fresh fix, incremental geofences; v0.20.0 departures need a
  confirmed stay; v0.19.0 own app folder + `FileGuard`; v0.18.0 attachment cleanup; v0.17.x widget rows.

### 2026-12-19
- v0.12.0–v0.16.0: named and synced places, deadlines, synced settings, widget "+" and ticks, README,
  MIT. hyprshell commits rewritten to the noreply address (github.com/johnnyjack123/hyprland, private).

### Earlier
- 2026-12-16/15: v0.11.x, Linux reminders, background sync and agent, browser sign-in, Mark as done
  without a window. 2026-12-14: v0.10.0/v0.9.0 flag glide, haptics, touchpad band, tasks at the top.
- 2026-12-13/11: v0.8.0 hidden repeats (schema v6), database lease; v0.7.x settings pages, CI releases,
  repeating tasks. 2026-12-10: v0.2–v0.6 imports, backups, reminders, background sync, attachments,
  location reminders, Android widget.
- 2026-12-09/08: CalDAV sync, Mica, title bar, ARM64 toolchain, design system, tasks UI, Drift.
