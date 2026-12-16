#!/usr/bin/env bash
# Installs Tasks for the current user from an unpacked release archive: the
# app in ~/.local/opt/tasks and a launcher in the applications menu. No root
# needed. Running it again updates the installation.
#
# The tasks themselves live in ~/.local/share/dev.todoapp.todo_app and are
# neither copied nor touched. The Nextcloud password goes into the desktop's
# keyring (GNOME Keyring, KWallet), which needs libsecret; GTK 3 is needed to
# run at all. Both come with common desktops.
#
# Reminders and the background sync come from a small program next to the app,
# tasks_agent, which the app itself sets to start with the desktop.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
data=${XDG_DATA_HOME:-$HOME/.local/share}
target=$HOME/.local/opt/tasks
app_id=dev.todoapp.todo_app

if [ ! -x "$here/app/todo_app" ]; then
  echo "No app folder next to this script; run it from the unpacked archive." >&2
  exit 1
fi

# A running copy keeps its files open; replacing them is safe on Linux, and
# the new version starts next time.
rm -rf "$target"
mkdir -p "$(dirname "$target")"
cp -r "$here/app" "$target"

# The reminder agent would stay on the old version until the next sign-in.
if pkill -u "$(id -u)" -x tasks_agent 2> /dev/null; then
  sleep 1 # Only one runs at a time.
  setsid "$target/tasks_agent" "$data/$app_id/agent" > /dev/null 2>&1 < /dev/null &
fi

install -D -m 644 "$here/app_icon.png" "$data/icons/hicolor/256x256/apps/$app_id.png"
# The file name matches the app id, so the window gets its icon on Wayland.
mkdir -p "$data/applications"
cat > "$data/applications/$app_id.desktop" << ENTRY
[Desktop Entry]
Type=Application
Name=Tasks
Comment=Tasks and reminders, synced with Nextcloud
Exec="$target/todo_app"
Icon=$app_id
Terminal=false
Categories=Office;ProjectManagement;
StartupWMClass=$app_id
ENTRY

# Menus pick the entry up by themselves on most desktops; these speed it up.
update-desktop-database "$data/applications" > /dev/null 2>&1 || true
gtk-update-icon-cache -q "$data/icons/hicolor" > /dev/null 2>&1 || true

# Read in full before searching: `grep -q` closes the pipe at its first match,
# and pipefail takes ldconfig's broken pipe for "not found" once the list is
# longer than a pipe holds. Debian keeps ldconfig off a user's PATH.
libraries=$(PATH=$PATH:/usr/sbin:/sbin ldconfig -p 2> /dev/null || true)
if [[ -n $libraries && $libraries != *libsecret-1.so.0* ]]; then
  echo "Note: libsecret is missing; install it to sync with Nextcloud"
  echo "  (Arch: libsecret, Debian and Ubuntu: libsecret-1-0)."
fi
echo "Installed Tasks in $target"
echo "  Menu entry: $data/applications/$app_id.desktop"
