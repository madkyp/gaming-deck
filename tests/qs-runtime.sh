#!/usr/bin/env bash
# Exercise launcher selection without opening a window or touching the desktop.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" PATH="$tmp:$PATH"
private="$HOME/.local/lib/gaming-deck/quickshell-0.3.2-qt6.12.1"
mkdir -p "${private%/*}"
cat > "$tmp/qs" <<'STUB'
#!/usr/bin/env bash
if [[ $1 == --version ]]; then
    echo "Quickshell: 0.3.2 (revision test)"
    echo "Qt: $QT_PAIR"
else
    echo "${0##*/} $*"
fi
STUB
chmod +x "$tmp/qs"
check_ui() {
    [[ "$("$root/bin/gaming-deck" ui -n)" == "$1 -c gaming-deck -n" ]]
}
export QT_PAIR='6.12.1 (built against 6.12.0)'
check_ui qs
cp "$tmp/qs" "$private"
check_ui "${private##*/}"
QT_PAIR='6.12.1 (built against 6.12.1)' check_ui qs
QT_PAIR='6.12.2 (built against 6.12.0)' check_ui qs
echo "Quickshell selection OK"
