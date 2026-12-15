#!/usr/bin/env bash
# Removes what install.sh added. The tasks in
# ~/.local/share/dev.todoapp.todo_app and the password in the keyring stay,
# so installing again picks up where it left off.
set -euo pipefail

data=${XDG_DATA_HOME:-$HOME/.local/share}
app_id=dev.todoapp.todo_app

pkill -u "$(id -u)" -x tasks_agent 2> /dev/null || true
rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/autostart/$app_id.agent.desktop"
rm -rf "$HOME/.local/opt/tasks"
rm -f "$data/applications/$app_id.desktop" "$data/icons/hicolor/256x256/apps/$app_id.png"
update-desktop-database "$data/applications" > /dev/null 2>&1 || true
echo "Removed Tasks. Your tasks are still in $data/$app_id."
