# shellcheck shell=bash
# --- while playing: quiet notifications, a lighter Hyprland ---------------------
# playing.json {quiet, lite}. Both apply when the first game starts and are
# undone when the last one ends; only what the deck changed is undone.
PLAYING_SETTINGS="$GAMING_DIR/playing.json"
playing_on() { [[ "$(jq -r --arg k "$1" '.[$k] == true' "$PLAYING_SETTINGS" 2>/dev/null)" == true ]]; }
notifier() {   # the notification daemon that can be paused: dunst | swaync | ""
    # every call has a 2 s limit: a client that can't reach D-Bus waits forever otherwise,
    # and this runs at game launch and every few seconds in STATUS
    if have dunstctl && timeout 2 dunstctl is-paused >/dev/null 2>&1; then echo dunst
    elif have swaync-client && timeout 2 swaync-client -D >/dev/null 2>&1; then echo swaync; fi
}
# hyprctl from a game launched by Steam: find the instance if the env lacks it
hypr() {
    if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
        local s; s="$(ls -t "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr" 2>/dev/null | head -1)"
        [[ -n "$s" ]] && export HYPRLAND_INSTANCE_SIGNATURE="$s"
    fi
    hyprctl "$@"
}
hypr_ok() { have hyprctl && hypr version >/dev/null 2>&1; }
LITE_OPTIONS=(animations:enabled decoration:blur:enabled decoration:shadow:enabled)
quiet_begin() {   # pause notifications (they wait and show when the game ends)
    local n; n="$(notifier)"
    case "$n" in
        dunst)  [[ "$(timeout 2 dunstctl is-paused)" == false ]] && timeout 2 dunstctl set-paused true && echo dunst > "$1" ;;
        swaync) [[ "$(timeout 2 swaync-client -D)" == false ]] && timeout 2 swaync-client -dn >/dev/null && echo swaync > "$1" ;;
    esac
}
quiet_end() {
    case "$(cat "$1")" in
        dunst)  timeout 2 dunstctl set-paused false ;;
        swaync) timeout 2 swaync-client -df >/dev/null ;;
    esac
}
# set a Hyprland option: Lua config (0.55+, `eval`), else the legacy `keyword`
hypr_set() {   # a:b:c true|false
    local o lua="$2" k; IFS=: read -ra o <<<"$1"
    for (( k = ${#o[@]} - 1; k >= 1; k-- )); do lua="{ ${o[k]} = $lua }"; done
    [[ "$(hypr eval "hl.config({ ${o[0]} = $lua })" 2>/dev/null)" == ok ]] && return 0
    [[ "$(hypr keyword "$1" "$([[ "$2" == true ]] && echo 1 || echo 0)" 2>/dev/null)" == ok ]]
}
lite_begin() {   # animations, blur and shadows off; the ones we turned off are kept to restore
    hypr_ok || return 0
    local o v off=()
    for o in "${LITE_OPTIONS[@]}"; do
        v="$(hypr getoption -j "$o" 2>/dev/null | jq -r 'if has("bool") then .bool elif has("int") then (.int != 0) else empty end' 2>/dev/null)"
        [[ "$v" == true ]] && hypr_set "$o" false && off+=("$o")
    done
    (( ${#off[@]} )) && printf '%s\n' "${off[@]}" > "$1"
    return 0
}
lite_end() {
    local o
    while IFS= read -r o; do [[ -n "$o" ]] && hypr_set "$o" true; done < "$1"
}
