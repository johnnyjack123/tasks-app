#!/usr/bin/env bash
# Runs the install script in a throwaway home, with a stand-in for ldconfig:
# what it says about libsecret must not depend on how many libraries there are.
set -euo pipefail

repo=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/archive/app" "$tmp/bin" "$tmp/home"
cp "$repo/tool/install_linux.sh" "$tmp/archive/install.sh"
printf '#!/bin/sh\n' > "$tmp/archive/app/todo_app"
chmod +x "$tmp/archive/app/todo_app"
touch "$tmp/archive/app_icon.png"
# A stand-in here too, or the test would restart the agent of a real install.
printf '#!/bin/sh\nexit 1\n' > "$tmp/bin/pkill"
# Line by line, as ldconfig writes: cat enlarges the pipe, and then never
# notices that its reader is gone.
cat > "$tmp/bin/ldconfig" << STUB
#!/usr/bin/env bash
while IFS= read -r line; do echo "\$line"; done < "$tmp/libraries"
STUB
chmod +x "$tmp/bin/pkill" "$tmp/bin/ldconfig"

# Prints what the script says; $1 goes before the other libraries.
install() {
  {
    echo "$1"
    for i in {1..5000}; do
      echo "	libother$i.so.0 (libc6,x86-64) => /usr/lib/libother$i.so.0"
    done
  } > "$tmp/libraries"
  env -u XDG_DATA_HOME HOME="$tmp/home" PATH="$tmp/bin:$PATH" \
    bash "$tmp/archive/install.sh"
}

said=$(install "	libsecret-1.so.0 (libc6,x86-64) => /usr/lib/libsecret-1.so.0")
if [[ $said == *"libsecret is missing"* ]]; then
  echo "FAILED: libsecret is there, but the script says: $said"
  exit 1
fi
[ -x "$tmp/home/.local/opt/tasks/todo_app" ]
[ -f "$tmp/home/.local/share/applications/dev.todoapp.todo_app.desktop" ]

said=$(install "")
if [[ $said != *"libsecret is missing"* ]]; then
  echo "FAILED: libsecret is missing, but the script only says: $said"
  exit 1
fi
echo "All well"
