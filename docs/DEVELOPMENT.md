# Developing Tasks

How the app is built, run, released and put together; the [README](../README.md) introduces it.
Flutter, Windows first, Android second; macOS, Linux and iOS from the same code base.

Status: lists, subtasks, due dates with optional times, details panel, drag & drop (mouse and touch)
and keyboard control work and are stored in SQLite. Backups go to a JSON file, by hand or on a schedule,
and Google Tasks and Microsoft To Do can be imported (Settings → Data, Import). Completed tasks move into a collapsible "Completed" section at the end of each list,
flagged tasks lead their list, and a ticked task shows a toast with **Undo**. Links in titles and notes
open in the browser. New tasks go to the top, right under the "New task" field above the list. A row
shows at most two lines of title and of notes, the end of the second fading out (`AppTextEndFade`);
the title opened for editing shows all of it. On desktops a time is picked from a list of quarter hours
below the time field (`AppTimeField`, `AppTimeList`), which also takes a typed time, and the + button's
calendar and times open below their buttons (`showAppPopover`).
Tasks and lists sync with a Nextcloud account over CalDAV (see [Sync](#sync)). Custom title bar, Mica
(drawn by the app, see below) and an optional Liquid Glass material are in. The UI is in German and
English (Settings → Language); the app is called "Tasks" in every language. Files dropped on a task
upload to Nextcloud ([Attachments](#attachments)); on Android and Windows, tasks can remind at a place
([Location reminders](#location-reminders)), a deadline written into a task ("bis 24. Dezember") reminds
ahead of it ([Deadlines](#deadlines)), and on Android a home-screen widget shows a list
([Widget](#android-widget)).

## Run

Flutter 3.50.4 (stable), the version CI builds with (`FLUTTER_VERSION` in `.github/workflows/`); move
both together, with `FLUTTER_COMMIT`, the commit the tag names (`git ls-remote
https://github.com/flutter/flutter.git refs/tags/<version>`), which CI checks the clone against. The
workflows' actions are pinned by commit as well, with their version in a comment. Cupertino and
Material come from the packages `cupertino_ui` and `material_ui`, not from `package:flutter/…`,
which deprecates them since 3.47.

```sh
flutter run -d windows                    # debug, hot reload; empty database plus one list
flutter run -d windows --dart-define=DEMO=true  # built-in sample data, nothing is saved
flutter build windows --release           # build/windows/arm64/runner/Release/todo_app.exe on ARM64
flutter build apk --release --target-platform android-arm64  # build/app/outputs/flutter-apk/app-release.apk
```

A local release APK keeps the machine's debug key; released ones carry the app's release key (below).

### Releases

Every version people use is a GitHub release with all builds attached. Nothing is built locally:

```sh
# bump version: in pubspec.yaml, commit, then
powershell -ExecutionPolicy Bypass -File tool\release.ps1 [-NotesFile notes.md]
```

The script pushes, tags the commit `v<version>` with the notes as the tag message, and pushes the tag.
That starts `.github/workflows/release.yml`, whose jobs run in parallel, each on a runner of its own
architecture (nothing emulated): tests and analysis on Windows on ARM (where the goldens are made),
Windows arm64 and x64, Linux x64 and arm64 (with the keyring test against a real gnome-keyring), and
the arm64 APK. When all are green it publishes the release. The APK job keeps Gradle's downloads in a
cache keyed by the Flutter version, the Gradle files and `pubspec.lock`, so each set of packages is
downloaded once: fetched on every build, they ran into Maven Central's rate limit (HTTP 429, a failed
APK job; "Re-run failed jobs" helps). Started by hand from the Actions tab, it
builds a branch and keeps the files as run artifacts instead. `.github/workflows/ci.yml` runs analysis
and tests on every push to `main`. Both workflows read only; the release job alone may write, so build
code of a dependency in any other job cannot push or change a release.

The Windows build is packed (`tool/package_windows.ps1`) twice: a zip with `install.ps1` and a
double-clickable `Install.cmd`, and `Tasks-<version>-windows-<arch>-setup.exe`, the same as a
self-extracting IExpress package that installs and starts the app. A Flutter app is an exe plus its
engine DLL and data folder, so the exe alone cannot run; the setup is the one file to download.

Every APK from 0.26.0 on is signed with the app's **release key** (alias `tasks`, PKCS12, RSA 4096);
up to 0.25.1 it was a debug key, so 0.26.0 needed one uninstall on each phone. Android refuses an
update from another signer, so the key never changes: it is kept outside the repository, file and
password in the owner's password manager. The workflow takes it from the repository secrets
`ANDROID_RELEASE_KEYSTORE` (the file in base64) and `ANDROID_RELEASE_PASSWORD` in the job
`sign-android`, which signs the built APK with `apksigner` on a machine of its own: the build runs
the dependencies' code, which could leave something behind for later steps on its machine, and only
the APK comes over. For a release it always checks the certificate against `EXPECTED_SIGNER`.
Without the secrets it refuses to release.
Setting them (the password is asked for, not typed into the command):

```powershell
keytool -genkeypair -v -keystore tasks-release.p12 -storetype PKCS12 -alias tasks `
    -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Tasks"
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path .\tasks-release.p12))) |
    gh secret set ANDROID_RELEASE_KEYSTORE --repo johnnyjack123/tasks-app
gh secret set ANDROID_RELEASE_PASSWORD --repo johnnyjack123/tasks-app
```

### Install on Windows

```sh
flutter build windows --release
powershell -ExecutionPolicy Bypass -File tool\install_windows.ps1
```

Copies the build to `%LOCALAPPDATA%\Programs\Tasks`, adds "Tasks" to the Start menu and an entry
under Settings → Apps (which uninstalls it). No administrator rights. Run it again after a new build to
update; it closes a running copy first. `-Name` changes the Start menu name.

It also registers the task **"Tasks Sync"** in Task Scheduler (every 15 minutes and at sign-in, only
with a network) and the app as a notification sender; `uninstall_windows.ps1` removes both.

Only one copy of the app runs at a time: starting it again brings the open window to the front.

Data lives in `%APPDATA%\dev.todoapp\todo_app\tasks.sqlite` (tasks, lists, settings; WAL mode).
`CompanyName` and `ProductName` in `windows/runner/Runner.rc` determine that path; do not change them casually.

### Install on Linux

From a release: download `Tasks-<version>-linux-<x64|arm64>.tar.gz`, unpack it and run `./install.sh`.
It copies the app to `~/.local/opt/tasks` and adds "Tasks" to the applications menu; no root needed.
`uninstall.sh` removes both. Data lives in `~/.local/share/dev.todoapp.todo_app`. The app needs GTK 3,
and libsecret for the Nextcloud password; desktops have both. Reminders and background sync come from
`tasks_agent` next to the app, which starts with the desktop (see [Sync](#sync)). The builds
need glibc 2.35: Arch, Debian 12, Ubuntu 22.04 or newer.

Window managers such as Hyprland, Sway or i3 need a notification service (`mako`, `dunst` or a shell that
brings one) and do not read `~/.config/autostart`; have them start the agent themselves, or reminders
only come once the app was opened after signing in:

```sh
~/.local/opt/tasks/tasks_agent ~/.local/share/dev.todoapp.todo_app/agent
```

To build it yourself (`flutter build linux --release`), see the packages the workflow installs in
`.github/workflows/release.yml`; `tool/package_linux.sh` packs the build like a release.

### Shortcuts

| Keys | Action |
|---|---|
| `Ctrl+N` / `Ctrl+F` / `Ctrl+,` | new task / search / settings |
| `↑` `↓` | select task; `Ctrl+↑` `Ctrl+↓` move it |
| `Space` / `Enter` | complete / edit title |
| `Ctrl+I` | details panel |
| `Ctrl+Shift+F` / `Ctrl+T` | flag / due today |
| `Del` | delete (with undo) |
| `Tab` / `Shift+Tab` | indent / outdent (list views) |
| `→` `←` | expand / collapse subtasks |
| `Esc` | close details, deselect, clear search |

On touch screens, a tap on a task opens its title for editing, with the keyboard; a double tap flags
or unflags it (`TaskRow.doubleTapWindow`, 250 ms, which a single tap waits out). A long press holds a
task or list: let go without moving and its menu opens; move on and it lifts to be dragged
(`AppDraggable`). Menus and dialogs open as bottom sheets.
Android's back button closes the details, then returns from a list to the sidebar.

A flag pops on with a tilt, or dips as it goes off (`AppIconButton.pops`), and the task stays in its
place for half a second (`AppMotion.flagLinger`) before it glides to its new one, lifted and landed as in
a drag; flagged back within that time, it stays. Phones tap back (`AppHaptics`): firmly for a flag and
for ticking a task off, heavily as a long press holds, lightly as a held row lifts, with a click as a
drag's gap opens, the swipe actions snap open or a button is pressed, and a tick per step of the time
wheel. Desktops have no haptics.

The settings are a page of their own (`pushAppPage`, `ShellPage`) with grouped rows as on iOS
(`AppFormSection`): the Nextcloud account, language and display options chosen from menus, reminders,
backups, the imports and the app's version. Connecting Nextcloud, the automatic backups and the Google
import are pages too. Escape, the back button and, on touch, a swipe toward the end go back.

Pages run past their ends and spring back, as on iOS. On desktops the band is stiffer
(`DesktopBouncingScrollPhysics`) and built for a touchpad, which Windows reports in steps of 30 to 60
pixels: each step is braked as a finger's many small ones would be, a fling lands at an end with a small
bump, and a swipe let go past an end snaps back before the next one. A short page such as the settings,
which meets its end on nearly every swipe, so neither jumps out nor rocks further with each swipe.
Pages scroll in a sliver viewport (`AppScrollView`), never a `SingleChildScrollView`, which puts a page
held past its end back in range whenever it lays out: on a desktop the row sliding under the resting
pointer lights up and does that, so the band let go under the fingers.

On a phone (the narrow layout) the sidebar and the list are two pages (`AppPageTurn`): the list slides
in over the sidebar, and a sideways swipe anywhere turns the page with the finger, toward the end back to
the sidebar, toward the start forward to the last list; let go past halfway or flung, it turns, else it
springs back.

Swiping a task toward the start pulls its **details page** in under the finger, the same page turn one
level deeper (`AppPageTurn.maybeOf(context).startForward()`); a swipe toward the end, the back button or
Android's back sends it away. The details page has compact pickers for date and time, Android's month
grid without its header and a pair of wheels (`showAppDatePicker`, `showAppTimePicker`), and
**Delete task** at its end. A swipe toward the end over a
row turns the page instead: a drag recognizer that knows its direction (`AppDirectionalDrag`) passes it
on. Rows show only the flag button, no info button. With touch, task rows are one finger target (44 px)
tall: title and circle are centred in that first line, and the circle takes taps across the gutter and the
gap to the title.

The round **+** at the bottom end adds a task at the top of the list from a sheet in the style of Google
Tasks (`showQuickAdd`): title, notes, date and time, flag, **Save**. Smart lists fill in what they show
(Today and Scheduled a date, Flagged the flag). The task is added once the sheet has slid away. Desktops
have the + button too, opening the same form as a dialog, next to the inline "New task" field; their
details stay a docked or floating panel.

Touch platforms get their own type scale and sizes (`AppTypography.forPlatform`, `AppMetrics.of(…,
touch: true)`): iOS's 17 pt body and 34 pt large title in heavier weights, a 24 px circle, larger badges
and rows. Dark mode on a phone is black, as on iOS; light mode has a darker grouped grey behind the
sidebar tiles, with secondary text darkened to keep its contrast.

In debug builds the brush icon at the bottom of the sidebar opens the **design gallery**.

### Native ARM64 on Windows on ARM

`flutter build windows` targets the architecture of the Dart SDK that runs it. The SDK zip ships an x64
Dart, which runs emulated and therefore builds x64. To switch an existing SDK to native ARM64, delete
`bin\cache\engine-dart-sdk.stamp` and `bin\cache\flutter_tools.stamp` in the Flutter folder and run
`flutter --version`; it downloads the ARM64 Dart and engine. `dart --version` should then say `windows_arm64`.

## Tests

```sh
flutter test --exclude-tags golden          # logic, widgets, persistence, WCAG contrast of all tokens
flutter test --tags golden                  # compare visual goldens (Windows on ARM64 only)
flutter test --tags golden --update-goldens # regenerate after intended visual changes
flutter test --enable-impeller test/design/glass_shader_test.dart  # the Liquid Glass shader (skipped otherwise)
```

The README's screenshots are rendered, not taken: `flutter test tool/screenshots/readme_screenshots_test.dart`
draws the app as on Windows, in English with sample tasks of its own, over a wallpaper, into
`docs/screenshots/`. It lives outside `test/`, so the suite never runs it; run it after a visible change.

File access past fsguard ([Files on this device](#files-on-this-device)), as CI checks it:
`python tools/bypass_scan.py --lang dart lib`, run from fsguard's checkout (the pub cache has it
under `git/fsguard-<commit>/`).

HTTP tests (the CalDAV client and sync against `test/helpers/fake_caldav.dart`) live in files without
`testWidgets`: the widget test binding answers every HTTP request with 400.

## Structure

```
lib/
  design/               design system; feature code imports only design.dart
    tokens/             colours, typography, spacing/metrics/radii, motion, elevation, glass, icons
    theme/              AppThemeData (resolves tokens per brightness, density, separation, shape,
                        material, window backdrop)
    components/         primitives built only from semantic tokens
    gallery/            every component in every state, light and dark side by side
  features/
    tasks/domain/       Task and TaskList, shaped after iCalendar VTODO
    tasks/data/         TaskStore (in-memory source of truth), Drift database, TaskPersistence
                        (writes changes with per-field dirty bits for the sync)
    tasks/ui/           task list, rows, details panel/page, quick add sheet, list editor, drag & drop
    settings/           settings page, language choice, and their storage
    attachments/        files of tasks: Nextcloud WebDAV upload/download, drop targets, details section
    reminders/          time reminders, location reminders (geofences) and the place picker
    widget/             the snapshot the Android home-screen widget shows
    sync/               Nextcloud account and page; ics/ (lossless iCalendar, VTODO mapping),
                        dav_client, merge, sync_engine, sync_controller (when to sync), sync_button
    shell/              sidebar, layout, navigation, shortcuts, ShellPage (frame of a page)
  platform/             window chrome (title bar, caption buttons) behind an interface; the
                        wallpaper source for Mica and the password cipher (DPAPI via dart:ffi,
                        Android Keystore via a method channel)
  l10n/                 ARB files (de, en); generated by `flutter gen-l10n`
shaders/                liquid_glass.frag, the rim refraction on Impeller
tool/                   install scripts; app_icon/ draws the icon in Dart and writes .ico and
                        Android mipmaps: `flutter test tool/app_icon/generate_app_icon_test.dart`
```

After changing tables in `task_database.dart`, run `dart run build_runner build`, bump `schemaVersion`
and add a step to `onUpgrade`: databases from earlier versions exist on users' machines.

### Why Mica is drawn by the app

Windows composes its Mica material only where a window is transparent to DWM, and the Flutter
surface reaches DWM opaque: with Mica (`DWMWA_SYSTEMBACKDROP_TYPE`) set on the window it stays black.
So the app paints Mica itself, the way Windows builds it: the desktop wallpaper
(`%APPDATA%\Microsoft\Windows\Themes\TranscodedWallpaper`), heavily blurred, luminosity-blended
with the theme tint and veiled by it, cut to the window's position on its monitor
(`lib/platform/wallpaper_backdrop.dart`, `AppWallpaperBackdrop`). The runner reports every move and
resize on the `todo_app/window_events` channel. An inactive window shows the plain tint, as Mica does.
Other windows never show through; nothing in Flutter can see behind its own window.

### Sync

`SyncEngine.sync()` (`lib/features/sync/sync_engine.dart`) runs one round against the account's CalDAV home:

- **Lists ↔ calendars** that hold VTODOs. A new local list first claims an existing calendar of the same
  name, otherwise gets a new one (MKCALENDAR). Name and colour sync; icon and order stay local.
- **Tasks ↔ VTODO resources.** Unchanged calendars are skipped by their sync token (or ctag). Otherwise
  the etags are listed (calendar-query) and only changed resources fetched (calendar-multiget). A
  calendar's token is stored only once every resource asked for came back.
- **Read, then write:** every calendar is read before any is written, so a task moved on another device
  is found in its new calendar before its old one counts it as deleted.
- **No merge conflicts:** every local change marks its fields dirty (`TaskPersistence`). Pulling, the
  server's version is taken except for the fields changed here, which win. Pushing uses `If-Match`; a 412
  means the server changed meanwhile, so the task is pulled, merged the same way and pushed again.
- **Unknown properties survive:** each task keeps the server's ICS, and writing only replaces the
  properties the app owns, so alarms, categories or attachments set elsewhere are kept.
- **Deletions** go both ways. Exception: a task deleted on the server but edited here is uploaded again,
  so the edit is not lost. A task or list deleted while its first upload was under way keeps a deleted
  row with the server's href, so the next round deletes it there too.
- **Moves:** moving a task to another list is a PUT in the new calendar. The old copy is noted first
  (`TaskPersistence.staleCopies`, settings key `sync.staleCopies`) and deleted at the end of the round,
  again each round until that succeeds; meanwhile it never counts as the task. One changed elsewhere
  since (412) gives its changes to the task first (`adoptEditsOf`).
- **Times in a zone of their own** (`DUE;TZID=…`) are converted with the `VTIMEZONE` the calendar
  carries (`offsetIn` in `vtodo.dart`, its observances' onsets and yearly rules), without a time zone
  database; a zone the calendar leaves out is read as local time. A start date (`DTSTART`) another app
  set moves to the due date when it would no longer fit it (another kind, or after it), since Nextcloud
  refuses such a task.
- **Limits:** a CalDAV answer stops at 64 MB, a sign-in answer at 1 MB, an attachment download at 1 GB
  or its named size (`lib/features/sync/http_limits.dart`). A redirect keeps the credentials only on the
  same host and port (and from http to https between the default ports).
- **Failures:** offline, wrong password or an untrusted certificate end the round; any other error skips
  that item and is retried next round.
- **Repeating tasks** (**Repeat** in the details: daily, weekdays, weekly, every 2 weeks, monthly,
  yearly; a repeat needs a due date and sets today's if there is none, and clearing the date stops it)
  are an `RRULE` with `DTSTART` on the due date, as Apple Reminders writes them.
  Ticking one off works like Apple's: a completed copy (new UID) keeps the occurrence, and the task
  moves on to its next date, the first one after both its due date and today, so a daily task done three
  days late does not come back three times. `DTSTART` moves with it, and `COUNT` goes down by the
  occurrences used. The app follows daily, weekly, monthly and yearly rules with `INTERVAL`, `BYDAY`
  (also "2nd Tuesday"), `BYMONTHDAY`, `BYMONTH`, `COUNT` and `UNTIL` (`Recurrence`,
  `lib/features/tasks/domain/recurrence.dart`). Other rules from other apps (`BYSETPOS`, hourly …) are
  kept as they are and shown as "Custom", but ticking such a task off completes it.
  A task moved on by a tick stays **out of sight until its next date** (as in Google Tasks): it leaves
  every list, count and search except **Scheduled**, which shows it at that date and opens its details,
  and comes back on its day (`DayTicker` tells the store at midnight and when the app returns). It still
  reminds on that day. The mark goes with the due date as `X-TASKS-HIDDEN-UNTIL-DUE:TRUE`, so other
  devices with this app hide it too; other apps ignore it. A future date picked by hand stays in sight.
  A repeating task **left undone** moves on as its dates come (`TaskStore.catchUpRepeats`, at start, at
  midnight and when the app returns): it shows the latest date that has come rather than the first it
  missed, and nothing is added for the dates passed. Its reminder goes along: the notification of the
  missed date stays up until the next date's replaces it under the same id (`Reminder.follows`), also
  while the app is closed, so the task never shows two.

`SyncController` decides when: at start, 2 s after the last local edit, every 5 minutes, when the app
returns to the foreground, and from the button in the sidebar footer, which also shows the state.
Signing in to another account resets the sync state, so the new server is filled from the local data.

**While the app is closed (Windows):** Task Scheduler starts `todo_app.exe --background-sync`. The
runner (`windows/runner/main.cpp`) then starts a Flutter engine without a window on the Dart entry
`backgroundSync` (`lib/main.dart`), which syncs once, updates the reminders and ends the process: about
half a second and 50 MB, nothing resident in between. A named mutex held by the open app makes the
background run skip itself, since both keep the tasks in memory and would overwrite each other's edits.
The run takes no clicks on reminders (it registers no toast activator), so a click during it starts or
reaches the app, which ends the run.

**While the app is closed (Android):** WorkManager hands `SyncWorker` (`BackgroundSync.kt`) to Android's
job scheduler, about every 15 minutes (the shortest period Android allows) and only with a network.
Android batches it with other apps' jobs and defers it while the phone sleeps (Doze), so it is not an
alarm and keeps nothing running: a run starts a Flutter engine without a window on the same
`backgroundSync`, which also updates the watched places, then reports back and the engine is shut
down. It is scheduled while an account is set up or automatic backups are on. While the app is open,
the run asks it to sync (channel `todo_app/background`, "sync") and waits for that instead of
opening the database. An app started during a run asks the run to stop (`todo_app/runs`, "stop"): it
leaves the server for the next run but still writes reminders, widget and places, then hands over.
The database goes between engines through `DatabaseLease` (`lib/platform/database_lease.dart`): a holder
that misses two pings in a row (3 s each) counts as gone. A reminder button, widget tick or quick add
that cannot get the database in time is handed to a WorkManager job that retries (`WidgetTickWorker`,
up to 12 attempts). The widget redraws at midnight (an RTC alarm, `WidgetAlarmReceiver`), which also
asks for a run so that repeating tasks move on.

**While the app is closed (Linux):** no service for timed jobs or scheduled notifications works on every
desktop, so a small program does both: `tasks_agent` (`linux/runner/agent.cc`), next to the app in the
bundle. The app starts it and enters it in `~/.config/autostart` once there is a reminder or an account
(`LinuxAgent`, `lib/platform/linux_agent.dart`), and leaves it notes in the `agent` folder beside the
database. It links neither Flutter nor GTK, sleeps on a wall-clock timer until something is due, and ends
when there is nothing to wait for. Every 15 minutes it starts `todo_app --background-sync`. Flutter on
Linux only runs with a view and only starts at `main`, so such a run has a window that is never shown
(`background.cc`), and `main` looks at the arguments. It skips itself while the app is open (a lock file,
`data_lock.cc`) and while the keyring is locked, which would otherwise ask for its password out of nowhere.

### Reminders

Open tasks with a due time notify at that time; tasks with only a date at a settable time (09:00 by
default; Settings → Reminders). A task with a place reminds there instead ([Location
reminders](#location-reminders)). The system delivers them, also while the app is closed: scheduled toasts
on Windows, exact alarms on Android (rescheduled after a reboot). `ReminderScheduler` hands the platform
only the difference to what it holds, which is remembered in the settings (Linux gets the whole plan,
`NotificationBackend.settle`), and schedules at most the
60 soonest. A withdrawn reminder (task done, deleted or moved) also leaves the notification centre; on
Windows the patched plugin removes it by tag and app id, as the app has no package identity
(`packages/flutter_local_notifications_windows/PATCHED.md`). Clicking a reminder opens its task; its **Mark as done** button ticks it off (a repeating
task moves on, out of sight). On Android the button runs without opening the app, in an engine the
plugin starts (`reminderButtonInBackground` in `lib/main.dart`): it hands the tick to the app if the
app runs, otherwise it opens the database itself and updates the reminders. The app, a background
sync and the button never have the database open together (`DatabaseLease`, a port registered with
`IsolateNameServer`). On Windows a running app takes the button directly; a closed one is started with
its window hidden, ticks the task off and ends. On Linux `tasks_agent` shows the reminders through the
desktop's notification service and hands a click to the running app over D-Bus, or starts one: with
`--open-task <id>`, or without a window with `--complete-task <id>`. One that came due while the computer
was off shows after the next sign-in.

#### Deadlines

A deadline written into a task's title or notes reminds ahead of it (`lib/features/reminders/deadlines.dart`):
"Bis 24. Dezember", "Abgabe bis 20.12. um 18 Uhr", "spätestens Ende Januar", "due by March 3", ISO dates.
It needs a word for it ("bis", "spätestens", "Frist", "fällig", "by", "until", "due", ...) followed by a
date with a month; a day alone ("bis zum 17.") is not taken, as it would come round every month. A year-less
date is the nearest such day. Settings → Deadlines turns it off and sets the first reminder (the day itself
up to two weeks ahead) and how often after that (once, daily, every two days, weekly); they come at the
all-day time, each under a key of its own (`<task>#deadline:<date>`), only for open tasks, never twice on
the day of the task's own reminder, and only the latest past one stays shown. The details show the deadline
found and when it reminds.

Windows specifics: `flutter_local_notifications_windows` is vendored in `packages/` because upstream
needs ATL, which Visual Studio lacks for ARM64 (`PATCHED.md`). Windows silently drops scheduled toasts
of a sender that never showed one; `install_windows.ps1` shows one without a banner and removes it. A
clicked toast starts the app through a COM class the runner registers on every start.

### The app's folder in Nextcloud

Everything the app keeps in the user's Nextcloud files (attachments, saved places, settings) is in one
folder at the top of the files, the **app folder** (`lib/features/sync/app_folder.dart`). It is `Tasks`,
or `Tasks (2)`, `Tasks (3)`, … when a folder or file of that name is the user's own: a `Tasks` the user
made, perhaps shared with others, is never written to, so no private file lands in it unnoticed. The app
marks its folder with a hidden file, `.tasks-app`, by which every other device of the account finds the
same one instead of numbering another. A `Tasks` holding `data/settings.json` or `data/places` from
before 0.19.0, when the folder was always `Tasks`, is taken over and marked. The folder is set up right
after signing in, which then names it in a notice (don't rename, move or share it), or at the start of
the next sync if the server could not then; it is stored with the account (`account.folder`, per
device) and shown in the account page and the sync footer. Until it is known, nothing in the files is
read or written; the tasks sync regardless, whatever the lookup throws (`withAppFolder`: up to 0.22.0 a
misdecoded folder name stopped every sync of an account without its folder). Because the tasks syncing
would hide a folder that could not be set up, `withAppFolder` reports why
(`AccountController.folderProblem`): the account page's row *Ordner der App in Nextcloud* says "Noch
nicht eingerichtet" before the first try, "Konnte nicht eingerichtet werden" in the danger colour after
a failed one (tried again with every sync), or that the server keeps no files for the user. A failed
one also shows where the sync's state is (`missesAppFolder`): "Synchronisiert um …, ohne den Ordner der
App" in the danger colour in the settings, and a warning icon, not the red one, on the sync button. A folder another user
shares in (`oc:owner-id` someone else's, compared ignoring case, as an account saved before `userId`
existed keeps the name as typed; or `S` in `oc:permissions`) is never the app's. The first sync of each app start puts a `README.txt` into
the folder, in every language of the app (`appFolderReadme` in the ARB files), saying what it is and to
leave it be; one that is there already, perhaps edited, is never overwritten
(`ensureAppFolderReadme`).

**The guard:** every request to the server passes `FileGuard` (`DavClient.send` for each redirect hop
and a `MOVE`'s destination, `NextcloudFiles._request`). In the user's files it lets through the app
folder and what is in it, plus a `PROPFIND` of the top folder to find it; it refuses anything else
there, other users' files, the old `remote.php/webdav`, uploads, trash, versions, `public.php`, other
hosts and `.`/`..` segments, throwing `FileAccessDenied` before anything is sent. Calendars and the
rest of the server pass. So a mistake elsewhere in the app can at worst touch the app folder. Files on
the device have a guard of their own ([Files on this device](#files-on-this-device)).

### Attachments

Drop files from Explorer onto a task row or its details, or use "Add File" in the details. The file is
copied into the app's folder at once, so it is safe offline and the original may move; the next sync
uploads it to `<app folder>/<task title> (<id>)/` in the user's Nextcloud files (WebDAV, never
overwriting: a name that exists gets " (2)") and the task keeps only the link, as an iCalendar `ATTACH` with `FILENAME`,
`FMTTYPE` and `SIZE` (RFC 8607 parameters, as Nextcloud and Apple write them). Other devices download a
file when it is shown, into a cache; images preview in the details, decoded at display size. A click
opens the file in its app, the arrow saves a copy, and on Windows a file can be dragged out of the
details into Explorer (`windows/runner/file_drag.cpp`, OLE drag and drop). Links outside the app
folder, on other servers or elsewhere in the files, open in the browser and are never fetched with the
Nextcloud password.

A shared task list lets anyone who can edit it attach files, so names and links from elsewhere are
handled as untrusted: names are cut to their last segment and cleared of characters Windows refuses
(`safeFileName`), the cache path must stay in the cache folder, and a backup brings back only http(s)
links. On Windows every downloaded file gets the mark browsers give downloads (`Zone.Identifier`,
zone 3), so Windows asks before running a program or script and Office opens documents in Protected
View, macros off (`lib/platform/web_mark.dart`). fsguard copies bytes, not streams, so the app carries
the mark itself where it copies: a dropped file into the task, a file saved elsewhere.

A file no task links to any more, as its task was deleted (here or on another device) or the
attachment removed, is deleted from Nextcloud 14 days later, with its task's folder once that is empty
(`AttachmentCleanup`, after each sync, in the app and in background runs). Until then a task that comes
back, say from Nextcloud's trash, still finds its files; after that Nextcloud's own trash keeps them a
while. Each device notes after its syncs which links went (`attachments.cleanup` in its settings, not
synced), so it never deletes a file a task synced back meanwhile links to. Only files in a task's
folder, `<app folder>/<title> (<id>)/`, are deleted: never a link elsewhere, never `data`, never a
folder holding anything else, and not the files of tasks deleted before the device first ran this (it
never knew them).

### Files on this device

Every file the Dart code reads or writes goes through [fsguard](https://github.com/johnnyjack123/fsguard),
a guard that allows nothing until it is given folders (roots), each with its own permissions; a path
outside them, through `..` or a link leading out fails with `outside-roots`.

- **The app's files** (`lib/platform/app_files.dart`, `AppFiles`): the support folder (read, create,
  modify, never delete: the database and its journals) and `attachments` below it (also rename and
  delete: copies once uploaded, downloads into the cache, the mark on a download that runs code).
  No name patterns: fsguard applies every enclosing root's, and attachments keep the user's names, a
  `server.key` included; the app keeps no secret in a file. Work on large files runs in an isolate
  through a guard of the same roots (`AppFiles.run`), uploads and downloads stream in pieces.
- **The database:** sqlite opens its file itself, so `TaskDatabase.open` has the path checked first
  (`AppFiles.databasePath`). A guard that refuses (outside the roots, a bad path) stops the start;
  one that does not work at all (fails to load, finds a call unsupported, an I/O error) is reported
  and passed, as the path is the app's own and without it nothing works. The attachments'
  guard is built on first use for the same reason, and their upload before a sync passes local
  failures: a file the guard cannot check waits, the tasks sync (0.24.1's lesson).
- **Attachments:** a task's `pendingPath` is data, read from the database, and the attachments'
  guard reaches the whole data folder, the database included. So only a file exactly in
  `attachments/pending/<x>/` or `cache/<x>/` counts as the app's copy, to read, upload or delete, and
  even then the guard decides. A backup brings back uploaded files only, never a local path. Paths handed to code that opens files itself (a preview, the system's
  viewer, a drag, Android's save) are checked as readable first.
- **Picked files** (`FileDialogs.throughPicked`): a guard per call that reaches the file opened, or the
  file the user chose to replace, or the chosen folder only to create a file in.
- **Others:** the Linux agent's folder, plus its autostart entry only while it writes it
  (`LinuxAgent`); Windows' wallpaper and the toast icon, read one file at a time (`readingOnly`);
  the automatic backups on a PC ([Backups and imports](#backups-and-imports)).

Exceptions carry `// fsguard: allow(<reason>)`: the `Zone.Identifier` stream (fsguard has no
alternate data streams; the file itself is checked), `Image.file` of a checked path, and watching the
wallpaper's folder (fsguard has no change notifications). Native code stays outside: the Android side
writes through the media store and the system's document picker (`BackupFiles.kt`,
`DocumentSaver.kt`) and logs places into its own no-backup folder (`PlaceLog.kt`); the Linux agent
(`linux/runner/agent.cc`) reads what the app leaves in its folder. fsguard has no Kotlin binding; the
agent could take its C++ one.

Kept so by `analysis_options.yaml` (fsguard's strict analysis: no implicit `dynamic`, no future
dropped unseen) and by fsguard's scanner in CI (`fsguard-scan`, at the pinned commit). fsguard is
pinned by commit with its version as a comment (`pubspec.yaml`, block form, which `renovate.json` and
the weekly `fsguard-update.yml` read): Renovate opens a PR per release, and the check fails when a
newer release fixes a security issue. fsguard's own tests do not cover
Android. `app_files_test.dart`, `file_dialogs_test.dart` and `backup_folder_test.dart` prove the
confinement, asserting on fsguard's error codes.

### Location reminders

On Android and Windows a task can remind when arriving at or leaving a place (details → Location: on
Android search by address or take the current position; on Windows, which has no geocoder, pick a saved
place or take the current position). Android watches the places itself (Play services geofences,
`GeofenceReminders.kt`), also while the app is closed and after a reboot; it needs location access
"all the time". When a place is reached while the phone is locked or the screen is off, the reminder is
held and shown once the phone is unlocked: a non-waking alarm re-checks only while the screen is on, so
holding costs nothing while the phone sleeps. Each place reminds once until it is changed. Task rows
show the place and whether arriving or leaving reminds.

**With a date**, the place counts only from then: from the due time, or the start of the day for a
date alone, and the task gets no time reminder. Android registers the place when that time comes, from
an exact alarm, so this works with the app closed; a repeating task waiting for its next date is
registered ahead the same way.

**Against false arrivals:** Android counts a position as inside a place when the place lies within the
position's uncertainty, so a coarse fix from cell towers, as after a night in airplane mode, can
"arrive" kilometres away. An arrival therefore needs two minutes inside (`GEOFENCE_TRANSITION_DWELL`),
and since 0.21.0 every report from Android is checked with a fix the phone measures anew
(`getCurrentLocation`, high accuracy, `maxUpdateAge` 0, so never the very position Android reported).
Only where that cannot be had in 20 s or is too vague, the position Android reported may confirm, if it
is precise and at most five minutes old; it never denies. A check still unsure is made again after 2, 3,
5, 10, 15 and 30 minutes (about an hour, for places reached indoors; a position up to 60 s old will do
then) and then dropped. "Precise" means an accuracy within the place's radius, at least 100 m and at
most 200 m. Where the fix shows Android wrong, that place is given to Android anew (`startOver`), as
Android would otherwise keep believing the phone on the wrong side and miss the real arrival; at most
once per place in 30 minutes, as a phone lying near a place may have Android report a stay again and
again. The check alarms are exact (Android 12+ allows an app it rates as rarely used only one or two
inexact alarms an hour); a check missed by more than two hours, as the phone was off, is dropped.

**Against false departures (0.20.0):** such a coarse "inside" followed by the next good fix outside made
Android report leaving a place the phone had never been near, and the check, "is the phone outside
now?", agreed. A leaving place therefore reports stays too (`EXIT | DWELL`, and `INITIAL_TRIGGER_DWELL`
for when the phone is there already), and a departure reminds only after a stay of two minutes that a
precise position placed inside (`KEY_PRESENT` in `GeofenceReminders.kt`); a precise position clearly
elsewhere clears it. Windows already needed a look inside before one outside (`checkPlaces`).

**Against missed arrivals (0.21.0):** Android forgets which side of a place the phone is on, and how long
it has been there, whenever the place is added. The app used to remove and add every place on each start
and each change to a task with a place, so opening the app within two minutes of arriving (to look at the
shopping list, say) lost the arrival. Places are now added and removed only as they change
(`KEY_REGISTERED`, id → signature), and all anew after a reboot or an app update
(`GeofenceBootReceiver`), when their `PendingIntent` is gone (a force stop, which some battery savers
do), when location permission was missing, and once a week, as Play services loses them unnoticed when
its data is cleared. When location is turned off Play services drops them all
(`GEOFENCE_NOT_AVAILABLE`); the app then tries again after 30 minutes, as it does after any failed
registration, doubling the wait up to 12 hours while it keeps failing (it does for good with Google's
location accuracy off). Opening the app with location on and permission given adds what Android lacks
at once (`MainActivity.onResume`), so switching location back on, or giving the permission in the
system's settings, does not wait for that retry. Each time Android lost the places, the confirmed stays at leaving places go
too, since the phone may have left unseen. Android's reports can still come minutes late, more so while
the phone sleeps; polling the position instead would not help, as Android gives apps in the background a
new position only a few times an hour.

**Location log (Android):** `PlaceLog.kt` records each report from Android, each check with the own
fix and the one Android reported (distance to the centre, accuracy, age; never coordinates), each
verdict, reminder, registration and error, in `noBackupFilesDir` (two files of 256 KB, the older
dropped). Settings → "Save location log" (`PlaceLogSection`) saves it through the system's document
picker, headed by `GeofenceReminders.logReport`: Android version, permissions, location and Wi-Fi
scanning on, battery restriction, standby bucket, exact alarms and the state of each place. Ask the
user for it when a location reminder misbehaved.

**Saved places:** a place found or taken from the current position can be saved under a name such as
"Home" (in the place sheet, "Save Place"), or added in Settings → Saved Places → Add Place, where they are
also renamed or removed; they are listed first in the place sheet. A task picked from one takes its name, and any place within 50 m of a saved one
shows under the saved name. With a Nextcloud account they sync through the user's files
(`lib/features/reminders/places_sync.dart`), after the tasks: one readable JSON file per place in
`<app folder>/data/places/` (`Home.json`: id, name, latitude, longitude, address, modified), named after the
place, while the id inside says which place it is. Only files whose ETag changed are read; writes use
`If-Match`/`If-None-Match`, a rename is a WebDAV `MOVE`, a removal a `DELETE` with `If-Match`, so nothing
is overwritten unseen. Files are fetched uncompressed (`Accept-Encoding: identity`, `DavClient.get`):
Apache's mod_deflate gives a compressed answer the ETag `"…-gzip"`, which an `If-Match` never matches,
so every write after the first was refused with 412. Of a place changed on two devices the later change wins, a change wins over a
removal elsewhere, places saved under the same name on two devices before they synced become one, and a
deleted folder makes every device upload its places again. Locally they stay offline-first in the
settings table (`places.saved`, with what changed since the last sync).

**Settings** sync the same way, in one readable file beside the places, `<app folder>/data/settings.json`
(`lib/features/settings/settings_sync.dart`): the appearance (light/dark, density, separation, corners,
Liquid Glass), the language, folded subtasks (one entry per task, so folding on two devices merges), the
all-day reminder time and the deadline settings. Each entry carries when it changed; a sync compares with
the entries of the last one (`sync.settings.base`) to tell which side changed what, and of a setting changed
on both the later change wins (`AppSettingsStore.save` notes local changes as `sync.changed.<key>`). A
device that never synced takes on the file's settings. The account, whether a device notifies or checks
places, the window backdrop and the Google client stay on each device.

**On Windows** (Settings → Location Reminders on This PC, off by default) the app looks where the PC is
every 5 minutes, the background task every 15 while it is closed, through a runner channel over
`Windows.Devices.Geolocation` (`windows/runner/location.cpp`, C++/WinRT from the Windows SDK), which
locates by the Wi-Fi networks around, typically to about 100 m. A place reminds when the PC went in or
out between two looks (`lib/features/reminders/place_watch.dart`); positions vaguer than 250 m or the
place's radius decide nothing. Windows must allow "Let desktop apps access your location".

**Once across devices:** a place that reminded on one device is written into the task as the location
alarm's `ACKNOWLEDGED` (RFC 9074), and the other devices stop watching it once they sync; the next date
of a repeating task arms it again. Android hands its fired places to Dart (`takeFired`) in the app and
before each background sync, so the mark goes up in the same run. Within the sync delay two devices may
still both remind.

The place syncs as Apple Reminders stores it, a `VALARM` with `X-APPLE-PROXIMITY` (ARRIVE/DEPART) and
`X-APPLE-STRUCTURED-LOCATION` (`geo:` URI, radius, title), so iPhones show the same reminder. Linux shows
a synced place but cannot watch it.

### Android widget

Long-press the home screen → Widgets → Tasks, then choose a list or smart list; the name at the top
chooses again. The widget shows its open tasks with due dates; a tap opens the task, a tap on its
circle ticks it off, and "+" opens the app's quick add sheet over the home screen (`QuickAddActivity`,
a transparent activity running the Dart entry `widgetQuickAdd`), adding where the app's "+" would in
that list. That activity is a task of its own, so the app does not come up behind it, and Android 12+
animates a new task's window its own way whatever the app asks; the sheet therefore opens only once the
window has come in (`onEnterAnimationComplete`, channel `todo_app/quick_add`), so its dimmed backdrop
fades in place and the keyboard is not asked for during the window's animation, which dropped it.

The rows are a list that scrolls (`layout/widget_tasks.xml`), with at most the snapshot's 50 tasks.
From Android 12 on, the update carries the rows itself (`RemoteCollectionItems`, stable ids, so a row
keeps its views and the list its place), and a tick plays out as in the app
(`layout-v31/widget_task_row_check.xml`): the circle fills with the app's spring at once, in the
launcher; then the title is struck through. A widget cannot clip a view as it animates, so the struck
title lies under an opaque cover with the unstruck one, and the cover moves off to the end while its
title moves back as far (two `ViewFlipper`s): the line seems drawn from start to end, greying the title
behind it. The row stays for the app's 800 ms (a second tap takes it back, the cover returning), fades,
and goes; a list does not animate rows, so those below then move up at once. A list's rows share one
tap template: the activity `WidgetClickActivity` (no window, a task of its own), which opens a tapped
task or passes a tick on (`TasksWidget.tick`); an activity, as a receiver may start the app only if
the launcher lends it the right to. The row's check box is not focusable: a list ignores taps on a row
that holds a focusable view (`AbsListView.isItemClickable`), so with it a tapped row opened nothing
(0.17.0 and 0.17.1). The linger is a post in the process, never a held broadcast (`goAsync`):
Android hands an app's receivers one broadcast at a time, so a second tap would come only after the
row had gone. A list may give a row the views another row had, so the
flippers are only told what to show as a tick plays (they animate whenever told); otherwise their
children are shown or hidden directly. Before Android 12 a service hands out the rows, and the tick
leaves at once. Then a short-lived engine (`WidgetTickWorker`, Dart entry `widgetTickInBackground`) completes the task; like a new task from the sheet, it goes to the app if the
app holds the database (`DatabaseLease`), otherwise into the database directly. The app writes a snapshot of every list whenever tasks
change (`lib/features/widget/home_widget.dart`), so the widget needs no process of its own and never
wakes the phone. Windows has no equivalent for an unpackaged app: its widgets board only takes apps with
package identity (MSIX).

### Backups and imports

Settings → Data:

- **Export backup** writes every list and task to a JSON file (`lib/features/backup/backup.dart`), with
  attachment links and places, and the saved places (from 0.23.0; without their time of change, so the
  same state is the same text). Files not uploaded yet exist on this device only and are left out.
- **Import backup** adds what the file has and the app does not, by id, saved places too (not over one
  of the same name). Nothing is changed or deleted, so importing an old backup never undoes later
  edits, and importing twice adds nothing twice.
- **Automatic backups** (a page of their own, `backups_page.dart`), set up per device (`backups.auto`,
  not synced): hourly, daily or weekly, kept for a week, a month, three months or a year.
  - `AutoBackup` checks 20 s after the start, every 15 minutes and when the app is hidden; the
    background sync checks too (`_backUpIfDue`), so a closed app still backs up, though only with a
    Nextcloud account, as the platforms schedule that run only then. A backup is due when
    the newest is older than the interval (five minutes early, so the quarter-hour checks do not push
    an hourly one back), and written only if it differs from the newest (`backupWithoutTime`): a quiet
    week leaves one file. Older ones than the time to keep are deleted, never the newest.
  - Names carry the second (`Tasks-Backup-2026-12-28-143005.json`, `…-before-restore.json`); only
    such names are listed, read or deleted, so a backup exported by hand into the folder stays.
  - **PC:** a folder of the user's choice, by default `Tasks-Backups/<computer name>` in the documents
    (OneDrive syncs Windows' documents, and two PCs would take each other's backups for their own;
    without `xdg-user-dir` on Linux, `~/Documents`). Every access goes
    through [fsguard](https://github.com/johnnyjack123/fsguard) (`GuardedBackupFolder`): the folder is
    its only root, with read, create and delete, never modify; each call runs in a short-lived isolate,
    as fsguard works synchronously. `backup_folder_test.dart` checks the confinement, as for the
    rest of the app's files ([Files on this device](#files-on-this-device)).
  - **Android 10+:** `Download/Tasks-Backups` through the media store (`BackupFiles.kt`), which needs
    no permission and shows the app only its own files, so the backups stay when the app goes. After a
    reinstall the app no longer sees the older ones: **Restore from file** reads one through the
    document picker. Android 9 and older offer no automatic backups. Other apps with access to all
    files, and a computer on USB, can read the folder; the page says so.
- **Restore** replaces lists, tasks and saved places with a backup's (`TaskStore.replaceAll`,
  `SavedPlacesController.replaceAll`), unlike the import, which only adds. List ids are made per
  device (each names the calendars it finds), task ids are the server's UIDs: a backup list whose id
  is unknown here takes the list of the same name (`matchListsByName`, the import too), else a
  backup from another device would delete and remake every calendar. A preview first lists what
  comes back, goes and changes (`RestorePlan`): tasks of a list that comes back or goes count with it,
  a task that only moved shows in a count, and the preview is worked out again on every change while
  open. The restore backs up the current state first (`…-before-restore`), so it can be undone; if
  that fails, nothing changes. With Nextcloud the change reaches the other devices as any edit would,
  deletions included. A backup from before 0.23.0 holds no places and leaves them alone.
- **Import from Microsoft To Do** (`lib/features/microsoft/microsoft_todo.dart`) reads the text To Do
  gives a list as: its name on a line, then one line per task, `❏` open, `✔` done; more indented tasks
  are steps (subtasks), more indented plain lines notes; markdown boxes and other box characters are
  read too. A list of the same name (any case) takes the tasks, others become new lists; done tasks come
  in done as of the import, since the text has no date. Ids derive from list, title and how often the
  title came before, and a title the list already has is skipped, so importing twice adds nothing twice.
- **Import from Google Tasks** works the same way, only adding. Google lists whose name exists here (any
  case) fill that list; others become new lists. Two sources:
  - **Takeout** (no setup): at [takeout.google.com](https://takeout.google.com) select only "Tasks",
    unzip, and choose `Takeout/Tasks/Tasks.json`.
  - **Google account**: needs a one-time OAuth client of your own, since an app cannot ship one:
    1. In the [Google Cloud Console](https://console.cloud.google.com/) create a project.
    2. APIs & Services → Library → **Google Tasks API** → Enable.
    3. Google Auth Platform → Branding: app name and your e-mail. Audience: External, and add your own
       Google account as a test user (the app can stay in "Testing").
    4. Clients → Create client → type **Desktop app**. Copy the client ID and secret into the import
       dialog; they are remembered.
    5. Sign in. Google warns that the app is not verified; it is your own, so continue.

  The sign-in uses the system browser and a redirect to a local port with PKCE; the token is kept in
  memory for the one read (`tasks.readonly`) and never stored.

  The Tasks API gives due dates without a time of day
  ([reference](https://developers.google.com/workspace/tasks/reference/rest/v1/tasks)); Takeout may
  carry times (`scheduled_time`), which the import uses when present.

  Takeout also keeps every past occurrence of a repeating task, including the ones never done, which
  Google hides (`visibility: PAST_HIDDEN`); a daily series leaves hundreds. The import leaves those out,
  and importing again removes the ones an earlier version added if they are still open. The series
  themselves are in the list's `recurrences` (daily, weekly on given days, monthly on the nth weekday,
  an end date, `stopped`); the API has none of this. A series that still runs becomes one repeating
  task: its open occurrence, or, without one, a task due on its next date at the time the latest
  occurrence had. Done occurrences stay as history; stopped and ended series bring no repeat.

### Languages

Every UI text is a key in `lib/l10n/app_<code>.arb` (English is the template). To add a language, add
`app_<code>.arb` with every key, including `languageName` (the language's name in itself), and run
`flutter gen-l10n`; the language setting lists it by itself. `test/l10n/arb_parity_test.dart` fails if a
file lacks a key.

### Signing in to Nextcloud

Settings → Nextcloud → **Sign In with Browser** uses Nextcloud's Login Flow v2
(`lib/features/sync/nextcloud_login.dart`): the server names a page, the app opens it in the browser and
asks once a second whether access was granted there, for up to 20 minutes. It then gets an app password
of its own, so two-factor and single sign-on work and the app never sees the user's password. Addresses
the server names are only opened if they are web pages, and stay on https if the server was reached that
way. Signing out withdraws that password on the server. An app password made by hand works too and is left
alone. The user id in the server's paths may differ from the name someone signs in with (an email address,
say); the connection check asks the server for it (`NextcloudAccount.userId`).

### Account storage

The Nextcloud address and user name are stored in the settings table. The app password is sealed
(`lib/platform/secret_cipher.dart`), so a copied database does not reveal it:

- **Windows:** DPAPI, bound to the Windows user account; the same protection the Windows credential
  manager uses for its entries.
- **Android:** AES-GCM with a key in the Android Keystore (`android/.../SecretBox.kt`), which never leaves
  the device. A backup restored on another phone cannot open it; the app then asks for the password again.

- **Linux:** the desktop's keyring (GNOME Keyring, KWallet) through libsecret and the Secret Service
  (`lib/platform/secret_service_cipher.dart`); the password lives there, encrypted with the login
  password, and the database only names the keyring item. A new password is stored as a new item
  first; the old one is deleted (`SecretCipher.forget`) once the settings name the new one, and on
  signing out.

Editing the account with the password field left empty keeps the stored password only while the
address is the one it belongs to, so a typo or a look-alike host never receives it.

macOS and iOS need their own `SecretCipher` (Keychain) before the account settings show there.

### Liquid Glass

`AppSurface` builds the material from backdrop filters: blur, saturation, tint and sheen, plus a rim that
bends what lies beyond the panel's edge into it, like the lip of a lens.

- **Android and iOS (Impeller):** the rim is a fragment shader (`shaders/liquid_glass.frag`, passed to
  `ImageFilter.shader`). It moves every pixel smoothly along the edge's normal and bends red, green and
  blue slightly differently, the faint colour fringe of real glass.
- **Windows and Linux (Skia):** shader filters on the backdrop need Impeller, which Flutter does not use
  there yet. The rim is imitated with a few scaled copies of the backdrop, each clipped to a ring.

Only what the app itself draws can be refracted: Flutter cannot see behind its own window. Native code
would not change that on Windows: the compositor lends an app what lies behind its window only through
`HostBackdropBrush`, whose effect graph takes blur, tint, saturation and lighting but no displacement or
pixel shader ([Win2D: `DisplacementMapEffect` is NoComposition](https://microsoft.github.io/Win2D/WinUI2/html/T_Microsoft_Graphics_Canvas_Effects_DisplacementMapEffect.htm)),
so it can blur the desktop behind the window but not bend it.

### Performance

Reviewed by two agents for 0.22.0 (data and sync; rendering). What came of it, so it is not undone:

- **Writes:** local edits of one event-loop turn share a transaction (`TaskPersistence._write`); the
  sync's writes queued after each other share one too (`_enqueue`, closed by `flush` to keep the order).
  A task from the server is one upsert that keeps `createdAt`; unchanged lists and change tokens are
  not written. `PRAGMA synchronous = NORMAL` with WAL: no corruption, a power cut may lose the last
  moments.
- **Store notifications:** tasks pulled in one batch reach the store in one `applyRemote`
  (`_applyRemoteTask`), as every notification runs the sidebar's counts and the planners.
- **Counts:** `openCount`, `smartCount` and `subtaskCount` come from one pass cached until the next
  `notifyListeners` or day (`TaskStore._currentCounts`); every mutation ends in `notifyListeners`.
- **Keyboard:** the insets change on every frame of the keyboard's slide; only small Builders read
  them (`TaskPane`, `TaskInspector`), and the list and the form are built once outside them. Read
  `MediaQuery.*Of` aspects, never `MediaQuery.of`, in widgets with large subtrees.
- **Hidden pages:** `AppPageTurn` keeps the hidden page built (Offstage); the phone's details let go
  of their task once turned away (`onSettled`). Each page has its own layer while turning.
- **Text:** date formats are cached per skeleton and locale (`task_presentation.dart`);
  `AppTextEndFade` measures again only a paragraph that was cut, and ignores colour changes.
- **Startup:** the settings table is read once for all bindings in `main`; tasks are loaded without
  `baseIcs`, which only the sync reads (`syncSnapshot`).
- **Network:** the calendar home is remembered per process (`DavClient.calendarHome`, asked again
  when it fails); places and settings use the run's `DavClient`; hidden, the app syncs every 15
  minutes instead of 5.

Left for later, with the reason: parsing big multistatus responses in an isolate (only a first sync
of thousands of tasks stutters); `sync-collection` (RFC 6578) and push-only runs after an edit (new
error paths for a few requests); reading `baseIcs` lazily in the sync (the merge depends on it);
rebuilding only the two rows a drag passes (motion to be retested); one backdrop pass less for Liquid
Glass on Android (pixels to be compared on a phone).

### Design-token rules

- Components use semantic tokens only (`colors.textSecondary`, `spacing.md`, `motion.quick`), never literal values.
- Every theme axis is a token switch: light/dark, density (comfortable/compact), separation (shadow/hairline),
  shape (rounded/subtle), material (solid/Liquid Glass), window backdrop (solid/Mica), motion
  (standard/reduced, following the OS setting).
- Floating surfaces go through `AppSurface`, the one place where the material changes.
- `test/design/contrast_test.dart` enforces WCAG contrast for every foreground/background pairing, including
  text on glass over the app's own surfaces.
- New or changed components get an entry in the design gallery, checked in light and dark.
