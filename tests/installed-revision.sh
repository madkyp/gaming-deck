#!/usr/bin/env bash
# A checkout can move independently of the files loaded by the desktop.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" XDG_DATA_HOME="$tmp/home/.local/share"
mkdir -p "$HOME" "$tmp/src"
cp -r "$root"/{bin,icons,quickshell,install.sh,gaming-deck.desktop} "$tmp/src/"
cd "$tmp/src"
git init -q -b main
git config user.name Fixture
git config user.email fixture@example.invalid
git add .
git commit -qm base
first="$(git rev-parse HEAD)"
./install.sh --no-deps >/dev/null
cli="$HOME/.local/bin/gaming-deck"
echo '// update' >> quickshell/Chip.qml
git commit -qam change
second="$(git rev-parse HEAD)"
check() { "$cli" version | grep -Fx "COMMIT=$1"; }
check "$first"
cp quickshell/Chip.qml "$HOME/.config/quickshell/gaming-deck/"
check "$second"
echo '# local edit' >> "$HOME/.local/bin/deckstudio/editor.py"
check "$first"
