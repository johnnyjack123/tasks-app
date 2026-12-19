# Tasks

A calm to-do app in the spirit of Apple Reminders, for Windows, Android and Linux. It works offline
and syncs with your own Nextcloud over CalDAV, so your tasks stay on your devices and your server.

![Tasks on Windows: the Today list](docs/screenshots/today-light.png)

## Features

- **Lists and smart lists**: Today, Scheduled, All and Flagged, plus your own lists with colours and icons.
- **Tasks as you know them**: subtasks, notes, flags, due dates with or without a time, repeating tasks,
  drag and drop, and an undo for every tick and delete.
- **Offline first**: everything is saved on the device at once; syncing happens in the background.
- **Nextcloud sync**: tasks are plain CalDAV to-dos, so Nextcloud Tasks, Thunderbird or iOS show them too.
  Settings and saved places follow you to every device.
- **Reminders** at a time, ahead of a deadline written in a task ("due by March 3"), or when you arrive at
  or leave a place (Android and Windows).
- **Attachments**: drop files on a task; they are stored in your Nextcloud.
- **Keyboard first on the desktop**: `Ctrl+N` for a new task, `Space` to complete, `Ctrl+I` for details,
  arrow keys to move around.
- **Android widget** with quick add, and a quick add sheet on every platform.
- **At home on Windows 11**: Mica, light and dark mode, an optional Liquid Glass look.
- **Backups and imports**: export to a JSON file, import from Google Tasks.
- English and German.

![A list with the details panel, dark](docs/screenshots/details-dark.png)

| | |
|---|---|
| ![Adding a task with a date](docs/screenshots/quick-add-light.png) | ![The context menu of a task, dark](docs/screenshots/menu-dark.png) |

## Install

Download the latest build from [Releases](https://github.com/johnnyjack123/tasks-app/releases/latest):

- **Windows** (x64 and ARM64): run `Tasks-<version>-windows-<arch>-setup.exe`. It installs for your user
  without administrator rights. The app is not signed, so Windows asks first: choose *More info*, then
  *Run anyway*.
- **Android**: open `Tasks-<version>-android-arm64.apk` on the phone and allow installing from that source.
- **Linux** (x64 and ARM64, glibc 2.35 or newer): unpack `Tasks-<version>-linux-<arch>.tar.gz` and run
  `./install.sh`.

Updates install over the earlier version and keep your tasks.

## Sync with Nextcloud

Open Settings → Nextcloud → **Connect…**, enter your server's address and choose **Sign In with Browser**. The app gets
an app password of its own, so two-factor sign-in works and your password never reaches it. Each list
becomes a calendar of to-dos on the server; existing task calendars show up as lists.

To import from a Google account, the app needs an OAuth client of your own;
[the developer notes](docs/DEVELOPMENT.md#backups-and-imports) explain how to make one. A Google Takeout
export works without one.

## Build from source

With [Flutter](https://flutter.dev) installed:

```sh
flutter run -d windows   # or: -d linux, or a connected Android phone
flutter test --exclude-tags golden   # the goldens are made on Windows on ARM64
```

[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) covers how the app is built, synced, tested and released.

## License

[MIT](LICENSE). The patched copy of `flutter_local_notifications_windows` in `packages/` keeps its
own BSD license.
