# shellcheck shell=bash
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE_DIR="$DATA_HOME/gaming-deck"
HISTORY_FILE="$STATE_DIR/history.tsv"
DL_DIR="$CACHE_HOME/gaming-deck/downloads"
PACMAN_LOG="${GAMING_DECK_PACMAN_LOG:-/var/log/pacman.log}"
PACMAN_DB="${GAMING_DECK_PACMAN_DB:-/var/lib/pacman/local}"
SNAPPER_CONFIG="${GAMING_DECK_SNAPPER_CONFIG:-root}"
SNAPPER_CONFIG_DIR="${GAMING_DECK_SNAPPER_DIR:-/etc/snapper/configs}"
INSTALL_INFO="$STATE_DIR/install.env"     # written by install.sh


log()  { printf '%s\n' "$*"; }
err()  { printf 'ERROR: %s\n' "$*" >&2; }
have() { command -v "$1" >/dev/null 2>&1; }
# Only use a local rebuild for the exact mismatched package and Qt pair.
# A distro rebuild or Qt update automatically returns control to system qs.
deck_qs_bin() {
    local private="$HOME/.local/lib/gaming-deck/quickshell-0.3.2-qt6.12.1" info
    if [[ -x "$private" ]] && info="$(env -u LD_LIBRARY_PATH -u LD_PRELOAD qs --version -v 2>/dev/null)" &&
        [[ "$info" == *"Quickshell: 0.3.2 ("* && "$info" == *"Qt: 6.12.1 (built against 6.12.0)"* ]]; then
        printf '%s\n' "$private"
    else
        echo qs
    fi
}
human() { numfmt --to=iec --suffix=B "${1:-0}" 2>/dev/null || echo "${1:-0}B"; }
# desktop notification (no-op if notify-send is missing)
# the app's own logo (installed by install.sh), by path: more reliable than a theme lookup
deck_icon() {
    local f="$DATA_HOME/icons/hicolor/scalable/apps/gaming-deck.svg"
    if [[ -f "$f" ]]; then echo "$f"; else echo gaming-deck; fi
}
notify() {
    have notify-send || return 0
    notify-send -a "Gaming Deck" -i "$(deck_icon)" "$1" "$2" 2>/dev/null || true
}
# history_add <action> <source> <target> <rc>
history_add() {
    mkdir -p "$STATE_DIR"
    local res=ok; [[ "${4:-0}" -ne 0 ]] && res="error"
    printf '%s\t%s\t%s\t%s\t%s\n' "$(date '+%F %T')" "$1" "$2" "${3//$'\t'/ }" "$res" >> "$HISTORY_FILE"
}
# ---------------------------------------------------------------------------
# Snapshots before pacman changes. snap-pac already takes pre/post snapshots
# of every pacman transaction; only when it's missing (and snapper has a
# config) does the deck take one itself — inside the same pkexec call, so
# there's still a single password prompt.
# ---------------------------------------------------------------------------
snapper_ready()      { have snapper && [[ -f "$SNAPPER_CONFIG_DIR/$SNAPPER_CONFIG" ]]; }
snap_pac_installed() { pacman -Q snap-pac >/dev/null 2>&1; }
needs_snapshot()     { [[ -z "${GAMING_DECK_NO_SNAPSHOT:-}" ]] && snapper_ready && ! snap_pac_installed; }

pk_pacman() {
    if needs_snapshot; then
        log "→ taking a snapshot first (snap-pac is not installed)"
        # shellcheck disable=SC2016
        pkexec sh -c 'snapper -c "$1" create -c number -d "$2" -u important=yes \
                          || echo "⚠ snapshot failed, continuing" >&2
                      shift 2; exec pacman "$@"' \
            sh "$SNAPPER_CONFIG" "Gaming Deck: before pacman $*" "$@"
    else
        pkexec pacman "$@"
    fi
}

# --- fetch: download a URL into the cache, prints FILE=<path> ---------------
urldecode() { local s="${1//+/ }"; printf '%b' "${s//%/\\x}"; }

download() {
    local url="$1" name
    name="${url%%[?#]*}"; name="$(urldecode "${name##*/}")"
    [[ -z "$name" ]] && name="download"
    mkdir -p "$DL_DIR"
    log "→ Downloading $name…" >&2
    if curl -fL --retry 2 -sS -o "$DL_DIR/$name.part" "$url"; then
        mv -f "$DL_DIR/$name.part" "$DL_DIR/$name"
        log "→ Downloaded ($(human "$(stat -c %s "$DL_DIR/$name")"))" >&2
        echo "$DL_DIR/$name"
    else
        rm -f "$DL_DIR/$name.part"; err "could not download $url"; return 4
    fi
}

fix()   { printf 'FIX=%s|%s\n' "$1" "$2"; }
# --- pickfile: native file chooser (zenity), prints chosen path ------------
cmd_pickfile() {
    local title="${1:-Choose a file}" dir="${2:-$HOME}" filter="${3:-}"
    [[ "$dir" == @downloads ]] && dir="$(xdg-user-dir DOWNLOAD 2>/dev/null)"
    [[ -d "$dir" ]] || dir="$HOME"
    if have zenity; then
        zenity --file-selection --title="$title" --filename="$dir/" ${filter:+--file-filter="$filter"} 2>/dev/null
    elif have kdialog; then
        kdialog --getopenfilename "$dir" ${filter:+"${filter#*|}"} 2>/dev/null
    else
        err "no file chooser available (install zenity)"; return 1
    fi
}

# ===========================================================================
# GitHub releases
# ===========================================================================

# "https://github.com/o/r/releases" · "github.com/o/r" · "o/r"  →  "o/r"

gh_api() {
    local h=(-H 'Accept: application/vnd.github+json')
    [[ -n "$GITHUB_TOKEN" ]] && h+=(-H "Authorization: Bearer $GITHUB_TOKEN")
    curl -fsSL --max-time 15 "${h[@]}" "${GAMING_DECK_GH_API:-https://api.github.com}/$1"
}
