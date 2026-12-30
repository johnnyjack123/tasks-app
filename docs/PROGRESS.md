# Progress

_Last updated: 2026-12-30 · v0.26.1: all 25 findings of the second audit fixed; next 1.0.0_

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
  `.tasks-app`, with a `README.txt`), named in a notice after signing in, its state (set up, not yet,
  could not be, no files) on the account page and a failed lookup also as a warning on the sync button
  and in the settings; `FileGuard` keeps every file
  request inside it; on the device every file goes through fsguard (`AppFiles`, picked files,
  Linux agent, Windows wallpaper), kept so by fsguard's scanner in CI and its strict analysis;
- deadlines written into a task ("bis 24. Dezember") remind ahead, lead and frequency settable;
- an Android home-screen widget whose rows scroll: "+" opens the quick add sheet with the keyboard;
  ticks play out as in the app from Android 12 on (fill, strike-through, 800 ms linger, fade);
- a public `README.md` with rendered screenshots, MIT license; the handbook is `docs/DEVELOPMENT.md`;
- settings pages with grouped rows; an undo toast after ticking; flagged tasks first; new tasks at the
  top; rows cut after two lines with a fade; a flag pops on and the task glides up; haptics on phones;
- on phones: page turns by swiping, double tap flags, a long press opens the menu or drags, sheets;
  on desktops: a time list below the time field, pickers in popovers, a touchpad rubber band.

## Next step

1. Watch the 0.26.1 release run: the first with the APK signed in a job of its own (`sign-android`),
   actions pinned by commit and Flutter checked against `FLUTTER_COMMIT` after each clone. If a pin
   or the signer check fails, fix the workflow, not the check.
2. Then 1.0.0 (the user asked for it, 2026-12-30): both audits are done; version bump and release.
3. On the phone, what goes through fsguard there, untested upstream on Android: the app starts and
   syncs, a file added to a task opens and saves, a backup or To Do import reads. And the account
   page shows "Ordner der App in Nextcloud: Tasks".
4. The user tests 0.24.x–0.26.x on their devices: backups and restore, the To Do import, place
   reminders (0.21.0 list), a background sync with the app open (Android), the widget at midnight,
   Windows toasts leaving the Action Center.
5. Later, maybe: a To Do import through Microsoft Graph (user, 2026-12-29: "vielleicht später"); the
   Linux agent's C++ through fsguard's C++ binding; Renovate needs its GitHub app on the repo to open
   PRs (`renovate.json` is in); Gradle's dependency verification.
Still unconfirmed from earlier versions: widget row tap/ticks, attachment cleanup after 14 days,
browser sign-in against the real Nextcloud, Mark as done on a Windows toast with the app closed.

## In flight / half-finished

Nothing.

## Decisions made this session

- **Flutter 3.50.4 locally and in CI** (user, 2026-12-29: "stelle gern um auf die neuste Flutter
  Version"): one version ends analyzers that disagree (0.25.0) and tests failing only here. Cupertino
  and Material come from `cupertino_ui`/`material_ui` (flutter.dev; the SDK's libraries are deprecated
  since 3.47); gen-l10n takes its delegates from `material_ui`, which include Cupertino's. Goldens
  were drawn again (barriers and blurs, at most 0.2%, the user accepted "nicht pixelgenau").
- **The app folder's state is shown** (user, 2026-12-29: one would not notice it otherwise):
  `withAppFolder(onProblem:)` → `AccountController.folderProblem`, cleared when the account changes.
  A failed lookup warns (icon, not the red of a failed sync, as the tasks did sync); no files on the
  server only on the account page, since it stays so and a lasting warning teaches to ignore it.
- **fsguard for every local file (0.25.0/0.25.1)**, the user's request: one gate, `AppFiles` (support folder
  read/create/modify, `attachments` also rename/delete, no name patterns as attachments keep the
  user's names); picked files, the Linux agent and Windows' wallpaper/toast icon get guards of their
  own that reach one file or folder. Not fail-closed where that would cost the tasks: the database
  path check passes a guard that does not load (reported), the attachments' guard is built on first
  use, and their upload before a sync passes local failures (0.24.1's lesson). A pending file the
  guard cannot check is kept, never dropped. fsguard's strict analysis adopted (46 dropped futures
  marked `unawaited`, all fire and forget); its scanner runs in CI and releases; `renovate.json` and
  `fsguard-update.yml` from its templates. Native code (Kotlin, the agent's C++) stays outside.
- **Sync outage (0.24.1)**: no device had uploaded since 2026-12-23. Found with read-only probes from a
  copy of the PC's database against the real server (writes refused, password never printed; kept in
  the scratchpad `probes/`, never committed): accounts saved before `userId`/`folder` existed look the
  folder up every sync; up to 0.22.0 two folder names in the user's files threw an `ArgumentError`
  there (decoded twice, fixed in 0.23.0), outside `withAppFolder`'s `DavException`, so every sync
  failed. 0.24.0 would then have taken `Tasks` for shared (owner id differs in case from the typed
  name) and made `Tasks (2)`. Now owners compare ignoring case and any lookup error only defers the
  folder. `Tasks` holds `data/settings.json` but no marker: no device ever finished the set-up.
- **Automatic backups (0.23.0)**, the user's request: per device (settings keys not synced), restore =
  replace with an exact preview (which tasks go, come back, change) and a backup of the current state
  first; the user chose a visible folder. Lists of a backup from another device are matched by name
  (`matchListsByName`), as their ids differ per device. Each computer gets its own subfolder, as
  OneDrive syncs Documents between PCs.
- **Audits**: the first (2026-12-28, five independent agents: logic, sync, desktop, security,
  Android) found 32 issues fixed in 0.23.0, the rest in 0.24.0 at the user's request ("alles, auch das
  kleine"), one commit each with a test that fails without it where Dart can test it. The second
  (2026-12-30, `v0.23.0..v0.26.0`, three agents: sync/Nextcloud, files, Android/release) found 25,
  all fixed in 0.26.1 the same way: 2 high (a held place reminder dropped before the unlock; a move
  undone by a run cut short), 11 medium, 12 low. Its notable choices: a moved task's old copy is kept
  with what it held (`StaleCopy.base`), so only what changed in it comes along; `FileGuard` takes the
  redirect rule (`keepsCredentials`: host and port, http only up to TLS); every download gets
  Windows' internet mark and copies carry it, as fsguard copies no streams; a background run's upload
  has a time budget; an attachment copy goes only once its link is stored, and unlinked copies a week
  after.
- **CI pinned by commit (0.26.1)**: every action by SHA with its tag as a comment, Flutter's clone
  checked against `FLUTTER_COMMIT`, build jobs without persisted git credentials, and the APK signed
  in a job of its own (`sign-android`) that never runs the build's code; the release checks the
  signer always.
- **Earlier sessions, in short** (docs/DEVELOPMENT.md has the details): `DavClient.get` asks for
  `identity`; places one JSON file each, settings three-way; Linux `tasks_agent` from XDG autostart;
  `packages/engine_channels` for every Android engine; no real Liquid Glass on Windows (user, do not
  raise again); Task Scheduler sync behind named mutexes; no Windows widgets (user declined).
- **Place checks (0.21.0)**, the user's wish: a fix measured anew (`maxUpdateAge` 0) decides each
  report, Android's own position only confirms (precise, ≤ 5 min); rechecks over ~65 min; geofences
  registered incrementally (`KEY_REGISTERED`), fully after boot/update/lost permission/weekly. Polling
  GPS every 15 min declined (Android throttles it, battery). Places Android is wrong about are re-added
  (`startOver`, once per 30 min); retries back off to 12 h; accuracy limit capped at 200 m.
- **0.17–0.22, in short**: location log (`PlaceLog.kt`, distances only, `noBackupFilesDir`, saved via
  the document picker); performance per docs/DEVELOPMENT.md "Performance"; a departure needs a
  confirmed stay (`KEY_PRESENT`); widget rows from `RemoteCollectionItems`, ticks via
  `WidgetClickActivity`; attachments go 14 days after their last link (`attachments.cleanup`), only
  inside the app folder; Gradle cache keyed by Flutter version + Gradle files + `pubspec.lock`.
- **App folder and guard (0.19.0)**, the user's design: never reuse a `Tasks` of the user's, as it may
  be cluttered unnoticed or shared, leaking private attachments; take `Tasks`, else `Tasks (2)`, … (files
  of the name count as taken; MKCOL's 405 skips to the next name). A hidden marker lets a second device
  find the folder instead of numbering one more; a `Tasks` with `data/settings.json` or `data/places`
  (every install before 0.19.0) is taken over and marked, so no data moves. Set up at sign-in, then a
  notice (`_AppFolderNotice`, the toast only after it, as it covered the button on a phone), else by
  the next sync (`withAppFolder` in `SyncController.forPersistence` and `runBackgroundSync`; a found
  folder starts no extra sync). `FileGuard` is the one gate (`DavClient.send`, every redirect hop and a
  MOVE destination; `NextcloudFiles._request`); it tells the server by host and port (0.26.1).
- **Builds run on GitHub, not locally** (the user's request: the machine ran out of memory). Each job
  on a runner of its own architecture (`windows-11-arm` for arm64 and for the tests, since goldens are
  made on ARM64). The tag's annotation is the release notes (`git tag --cleanup=verbatim`).
- **Release key since 0.26.0** (user, 2026-12-29, after asking what a real release key changes): the
  debug key's password is public, so its file alone could sign updates. PKCS12, alias `tasks`, RSA
  4096, `CN=Tasks` (no name: the certificate is public), certificate SHA-256 `e3c127cf…` (was
  `553f7e5c…`). The user made it with keytool and set `ANDROID_RELEASE_KEYSTORE`/`_PASSWORD`; file
  and password are in their password manager; I may not read keystores (deny rule). Signed by
  apksigner in a step of its own after the build, as the build runs dependencies' code; Gradle keeps
  the debug key as a stand-in. Expiry (~2054) does not matter: Android does not check it. The old
  secret `ANDROID_DEBUG_KEYSTORE` was deleted on 2026-12-30 (user's OK). GitHub can decrypt secrets to
  hand them to runners; the user accepted that (2026-12-30: "das passt so"), no environment.
- **Page turns** keep both pages in the tree (Offstage); **repeats follow Apple** (a completed copy,
  the task moves to the first date after due date and today; own RRULE engine, other rules verbatim).

## Open questions for the user

None.

## Known issues / debt

- **Debug builds only**: rows of the list on screen leaving while a sheet or dialog covers it (a sync
  deleting tasks under the "+" sheet, say) trip Flutter's semantics assertion `node.built` once the
  sheet closes. Not from the departure animation (off under a modal, still trips); a minimal app with
  a keyed `ListView` behind a `RawDialogRoute` does not reproduce it. Probe test kept in the session's
  scratchpad only. Release builds are unaffected.
- **Backups**: Android keeps them in `Download/Tasks-Backups`; after a reinstall the app no longer owns
  them and lists none (Android's design, audit A14), "Aus Datei wiederherstellen" reads them, as the
  footer says.
- **Gradle dependency verification** is not on (audit 2, A6): the actions and Flutter are pinned,
  Maven artifacts only by version. A `verification-metadata.xml` would need regenerating at each
  dependency update.
- **Stale copies before 0.26.1** were stored without their content; a change made to one elsewhere
  still comes along whole, as before (`adoptEditsOf` without a base).
- **fsguard on Android** is untested upstream and ran there first in 0.25.0; native code (Kotlin,
  `linux/runner/agent.cc`) does not go through it.

- **Tests under Flutter 3.50**: fonts load once per file from `setUpAll(loadAppFonts)` (each loaded
  font sends a late "fontsChange" that leaves a frame scheduled in a test that has widgets); a file
  with any `testWidgets` gets a binding that answers every real HTTP request with 400, so tests
  against `FakeCalDav` live in files without widget tests (`app_folder_test.dart`).
- **Real Nextcloud**: reads (PROPFIND, REPORT, GET) ran against it on 2026-12-29; writes only against
  `test/helpers/fake_caldav.dart`. The user runs the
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

- 0.26.1: analyze clean; 669 passed, 2 skipped, goldens included; kotlinc type check of all app
  Kotlin exit 0; fsguard scan of `lib` clean; `dart format` unchanged. Each Dart fix has a test that
  failed without it (checked by stashing the fix). The workflow changes parsed (YAML, `bash -n`) but
  run first with this release.
- 0.26.0: Flutter 3.50.4 analyze clean (no infos left); 644 passed, 2 skipped,
  goldens included; fsguard scan of `lib` clean; the account page and settings row looked at in light,
  dark and phone size. CI run 52619884169 and release run 52619890855 (Flutter 3.50.4, Kotlin 2.4.20,
  AGP 9.3.1, Gradle 9.5.0) all green, 7 assets; the APK "Signed by e3c127cf…", the release key.
  Read-only probe against the real server: the PC's account has `Tasks` saved, the folder holds
  `.tasks-app`, `README.txt`, `data/settings.json` and places, and there is no `Tasks (2)`.
- 0.25.1: CI run 52542653878 and release run 52542661950 (Flutter 3.44.2) green, 7 assets; the
  v0.25.0 tag has no release (CI's analyze stopped it; its builds, run 52541486794, were green).
  0.24.1: runs 52533836488/52533844517; 0.24.0: 619 passed, kotlinc type check of all app Kotlin,
  MSVC `/Zs` of the Windows C++, run 52405133115; 0.23.0: 596, run 52301320545; 0.17–0.22: 510–536,
  all released by CI. Kotlin type-checked with kotlinc (android-37, Play services jars from the
  Gradle transforms cache), never unit-tested.
- Repo public since 2026-12-11 (history audited: noreply identity only, no keys or personal data).
- **Not verified on devices**: haptic strength, the flag glide, the touchpad band, a follow-up
  notification replacing a shown one, the notification icon, the Android background run, setup exe end
  to end, real Nextcloud, toast click with the app closed.

---

## Log

### 2026-12-30
- v0.26.1: the second audit (three agents) and all its 25 findings fixed: sync (moves, zones, old
  copies, the same account signing in anew, odd names, ports), attachments (names, internet mark,
  stalled uploads, copies only once stored), Android (held place reminders, two background runs,
  long quick adds), the release (actions and Flutter pinned, signing apart from the build).

### 2026-12-29
- v0.26.0: Flutter 3.50.4 everywhere (`cupertino_ui`/`material_ui`, fonts in tests, goldens,
  Kotlin/AGP/Gradle), one formatting commit, the app folder's state on the account page, and the
  release key (signed by apksigner apart from the build).
- v0.24.1: sync outage diagnosed against the real server and fixed (folder lookup, owner case).
- v0.25.1 (the v0.25.0 tag stopped at CI's analyze): every local file behind fsguard, fsguard's strict
  analysis, its scanner in CI.

### 2026-12-28 (2)
- v0.24.0: the rest of the audit (sync moves and zones, limits and redirects, shared folders, Android
  background runs and widget, Windows toasts and location, reminders at midnight).

### 2026-12-27/28
- v0.23.0: automatic backups per device with restore preview; Microsoft To Do import; first
  independent audit (five agents), 32 findings fixed, the rest listed under Known issues.

### Earlier
- 2026-12-21/19: v0.22.0 location log, batched sync writes; v0.21.0 fresh-fix place checks; v0.20.0
  confirmed stays; v0.19.0 app folder + `FileGuard`; v0.18.0 attachment cleanup; v0.12–v0.17 places,
  deadlines, synced settings, widget, README, MIT.
- 2026-12-16/15: v0.11.x, Linux reminders, background sync and agent, browser sign-in, Mark as done
  without a window. 2026-12-14: v0.10.0/v0.9.0 flag glide, haptics, touchpad band, tasks at the top.
- 2026-12-13/11: v0.8.0 hidden repeats (schema v6), database lease; v0.7.x settings pages, CI releases,
  repeating tasks. 2026-12-10: v0.2–v0.6 imports, backups, reminders, background sync, attachments,
  location reminders, Android widget.
- 2026-12-09/08: CalDAV sync, Mica, title bar, ARM64 toolchain, design system, tasks UI, Drift.
