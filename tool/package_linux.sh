#!/usr/bin/env bash
# Packs the Linux release build (`flutter build linux --release`) into
# Tasks-<version>-linux-<arch>.tar.gz: the app folder, its icon, install.sh
# and uninstall.sh. Prints the path of the archive.
# Used by .github/workflows/desktop.yml.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
out=${1:-$root/build/release}
version=$(sed -n 's/^version:[[:space:]]*\([^+[:space:]]*\).*/\1/p' "$root/pubspec.yaml")
case $(uname -m) in
  x86_64) arch=x64 ;;
  aarch64 | arm64) arch=arm64 ;;
  *) echo "Unknown architecture $(uname -m)" >&2; exit 1 ;;
esac

bundle=$root/build/linux/$arch/release/bundle
if [ ! -x "$bundle/todo_app" ]; then
  echo "No Linux release build in $bundle" >&2
  exit 1
fi

name=Tasks-$version-linux-$arch
stage=$out/$name
rm -rf "$stage"
mkdir -p "$stage"
cp -r "$bundle" "$stage/app"
cp "$root/linux/runner/resources/app_icon.png" "$stage/app_icon.png"
install -m 755 "$root/tool/install_linux.sh" "$stage/install.sh"
install -m 755 "$root/tool/uninstall_linux.sh" "$stage/uninstall.sh"
tar -czf "$out/$name.tar.gz" -C "$out" "$name"
echo "$out/$name.tar.gz"
