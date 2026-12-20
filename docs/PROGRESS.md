# Progress

_Last updated: 2026-12-20 · v0.18.0: files no task links to are deleted from Nextcloud after 14 days_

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
  them any more; location reminders on Android and (opt-in,
  Wi-Fi, every 5/15 min) Windows, shown in the row, counting from the task's time if it has one, once
  across devices (`ACKNOWLEDGED`); places saved under names (also added in Settings → Saved Places) and
  synced as files in `Tasks/data/places`;
- appearance, language, folded subtasks, all-day time and deadline settings synced in
  `Tasks/data/settings.json`;
- deadlines written into a task ("bis 24. Dezember") remind ahead, lead and frequency settable;
- an Android home-screen widget whose rows scroll: "+" opens the quick add sheet with the keyboard;
  ticks play out as in the app from Android 12 on (fill, strike-through, 800 ms linger, fade);
- a public `README.md` with rendered screenshots, MIT license; the handbook is `docs/DEVELOPMENT.md`;
- settings pages with grouped rows; an undo toast after ticking; flagged tasks first; new tasks at the
  top; rows cut after two lines with a fade; a flag pops on and the task glides up; haptics on phones;
- on phones: page turns by swiping, double tap flags, a long press opens the menu or drags, sheets;
  on desktops: a time list below the time field, pickers in popovers, a touchpad rubber band.

## Next step

The user tests 0.17.2/0.18.0 on the phone (confirmed with 0.17.x: scrolling, a second tap keeping the
task, the fade, the keyboard every time, the strike-through over two lines; a tapped row opened nothing
in 0.17.0 and 0.17.1): a tapped row opening the task, ticks still smooth through `WidgetClickActivity`
(watch for an app-open animation or a flicker on a tick). The attachment cleanup shows only 14 days
after a deletion; the user may check `Tasks/` in Nextcloud then. Fix what they report.
Still unconfirmed from 0.12.0: widget chevron/+/tick, no false arrival after airplane mode, a dated place
reminding only after its time; from before: browser sign-in against the real Nextcloud, Mark as done on a
Windows toast with the app closed, haptic strength, the flag glide, the notification icon.

## In flight / half-finished

Nothing.

## Decisions made this session

- **Widget rows from Android 12 (0.17.0)**: a `ListView` again, filled by `RemoteCollectionItems` in
  the update (stable ids), as the user wants to scroll; RemoteViews have no ScrollView. 0.15/0.16 used
  the widget's own views with `animateLayoutChanges` so rows could slide up, but on the user's phone
  they jumped anyway (cause unknown, maybe the launcher inflating anew). One tap template per list,
  the windowless `WidgetClickActivity` for ticks too (0.17.1), as a receiver may start an activity
  only if the launcher lends it the right. A tapped row opened nothing in 0.17.0/0.17.1 for another
  reason: the template on a row's root goes through the list's item click, which a list skips for a
  row holding a focusable view (`AbsListView.isItemClickable`), here the `CheckBox`; it is
  `focusable="false"` since 0.17.2. The linger is a `Handler` post
  (`TasksWidget.tick`), never a held broadcast: manifest receivers get an app's broadcasts one at a
  time, so 0.16's `goAsync` made the untick wait until the row had gone. `completing`/`gone` stamps
  keep stale snapshots from bringing rows back; the tick's time tells a later tick of the same task
  apart.
- **Widget "+"**: the sheet opens after `QuickAddActivity.onEnterAnimationComplete` (channel
  `todo_app/quick_add`, 800 ms fallback; Android 12+ animates a task's window its own way, which moved
  the backdrop and lost a keyboard asked for meanwhile); `TextInput.show` again after 320 ms and on
  `onResume`.
- **Widget strike-through**: only the CheckBox changes in the launcher without a round trip. A widget
  cannot clip an animating view, so the struck title lies under an opaque cover with the unstruck one;
  the cover translates to the end while its title translates back (two `ViewFlipper`s). Flippers
  animate whenever told a child, and a list gives a row views another row had: so they are told only
  as a tick plays (`Tick.STRIKING`/`TAKEN_BACK`, then a plain update after `STRIKE_MS`), otherwise
  their children (ids in the layout) are shown or hidden directly. `ListView.setupChild` jumps the
  check box's drawable on views moved to another position, so a reused one does not animate.
- **0.15–0.16, in short**: the user's Apache gzips answers and tags them `"…-gzip"`, so `DavClient.get`
  asks for `identity` (`FakeCalDav.compressesLikeApache`); README with screenshots from
  `tool/screenshots/`, MIT license under the GitHub name; `showPlaceSaver` for places in the settings.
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
- **Attachment cleanup (0.18.0)**, as the user asked ("delayed by two weeks or so, in case I restore
  it"): `AttachmentCleanup` runs after each sync (app `afterSync`, `runBackgroundSync`), diffing the
  links of all tasks against the last run's (`attachments.cleanup`, per device), and deletes a file 14
  days after its link went, then its folder if empty (PROPFIND). Only `Tasks/<title> (<id>)/<file>` in
  the account's own files (`isDeletable`), never `Tasks/data`; the first run only records, so files of
  tasks deleted before stay. A diff, not a hook on deletion, so deletions from other devices and
  removed attachments count too. The app has no "recently deleted" list; a task comes back by undo or
  from Nextcloud's trash. `NextcloudFiles.owns` now needs the slash after the user's root.
- **Gradle cache in release.yml**: keyed by Flutter version + Gradle files + `pubspec.lock` with
  `restore-keys`; the old key never changed, so newer plugin artifacts were fetched every build and
  Maven Central answered 429 twice on 2026-12-20 (rerun of the failed job fixed it).
- **Older, in short** (docs/DEVELOPMENT.md): Task Scheduler background sync behind named mutexes; attachments copied
  in, uploaded before the sync, never overwritten remotely; Apple's location alarm format;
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
- **0.17.2's widget** is untested on a device: `TasksWidget.kt` and `WidgetActions.kt` were
  type-checked locally (kotlinc 2.2.20 from the Gradle cache against android-37, the Flutter embedding
  and WorkManager jars, with stubs) and the resources linked with aapt2; the real build is CI's. Rows
  close up without animation; at most the snapshot's 50 tasks (`HomeWidgetSnapshot.taskLimit`). A tick
  starts a windowless activity, as before 0.15; a launcher may animate that like an app opening.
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

- 0.18.0: `flutter analyze` no issues; `flutter test -j 3` 510 passed, 2 skipped, with 8 new
  `attachment_cleanup_test.dart` cases (14-day delay, restore, folder kept with a hand-put file, a
  second link, nothing outside `Tasks/<title> (<id>)/`, first run, refused sign-in). Against a real
  Nextcloud: not run.
- 0.17.0–0.17.2: widget Kotlin type-checked (kotlinc) and resources linked (aapt2) locally; 0.17.2's
  cause read in the SDK's android-36 sources (`AbsListView.onTouchUp`, `RemoteViews`
  `SetOnClickResponse`). Runs 50616939302, 50628631013 and 50637678706 (the last two after one rerun
  of the APK job, Maven Central 429), 7 assets each. On the phone, 0.17.0/0.17.1: scrolling, untick
  and fade fine, a tapped row opened nothing; 0.17.2 not yet tried.
- 0.16.0: `flutter analyze` clean, 502 passed, 2 skipped, run 50545820199; 0.15.0: 500 passed (the
  sync test fails without the `identity` fix), new place goldens reviewed, run 50539379505.
- 0.14.0: 493 passed, released by run 50513980055; 0.13.0: 485 passed, run 50510716629; 0.12.0: 446,
  run 50494925950; v0.11.x runs 49888505679/49563527434 with the Linux install and agent tests green.
- Repo public since 2026-12-11 (history audited: noreply identity only, no keys or personal data).
- **Not verified on devices**: haptic strength, the flag glide, the touchpad band on the laptop, a
  follow-up notification replacing a shown one (Windows and Android); the notification icon; older: the
  Android background run, Linux desktop, setup exe end to end, real Nextcloud, toast click with the app
  closed.

---

## Log

### 2026-12-20
- v0.18.0: files no task links to are deleted from Nextcloud after 14 days; the Gradle cache follows
  the packages.
- v0.17.2: the widget row's check box is not focusable, so a tapped row opens its task.
- v0.17.1: widget rows tap through `WidgetClickActivity` again, so a tapped row opens its task.
- v0.17.0: the widget's rows scroll on Android 12+ too; a second tap takes a tick back (the receiver
  held the broadcast); a ticked row fades before it goes.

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
