# shellcheck shell=bash
# --- the panel itself ---
panel_env() {   # Steam starts games without these sometimes, and its libraries break Qt
    if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
        local s; for s in "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/wayland-[0-9]; do
            [[ -S "$s" ]] && { export WAYLAND_DISPLAY="${s##*/}"; break; }
        done
    fi
}
panel_launch() {   # show(1)|hidden(0)
    [[ -f "$PANEL_QML" ]] || { err "panel not installed ($PANEL_QML): run install.sh"; return 4; }
    have qs || { err "quickshell (qs) is needed for the panel"; return 4; }
    panel_env; mkdir -p "$STATE_DIR/logs"
    # without the game's SteamAppId: the panel (and what it runs) must not look like the game
    env -u LD_LIBRARY_PATH -u LD_PRELOAD -u SteamAppId -u SteamGameId -u SteamOverlayGameId CD_PANEL_SHOW="$1" CD_PANEL_BIN="$DECK_ENTRY" \
        setsid -f "$(deck_qs_bin)" -n -p "$PANEL_QML" >"$STATE_DIR/logs/panel.log" 2>&1 </dev/null
}
panel_ipc() { panel_env; env -u LD_LIBRARY_PATH -u LD_PRELOAD "$(deck_qs_bin)" ipc -p "$PANEL_QML" call panel "$1" >/dev/null 2>&1; }
panel_shown() { panel_env; env -u LD_LIBRARY_PATH -u LD_PRELOAD "$(deck_qs_bin)" ipc -p "$PANEL_QML" call panel state 2>/dev/null | jq -e '.shown == true' >/dev/null 2>&1; }

# the activation key, written into Hyprland's config between two marker lines
panel_hypr_conf() {
    local d="${GAMING_DECK_HYPR_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/hypr}"
    if [[ -f "$d/hyprland.lua" ]]; then echo "$d/hyprland.lua"; elif [[ -f "$d/hyprland.conf" ]]; then echo "$d/hyprland.conf"; fi
}
panel_key_mods() {   # "SUPER + SHIFT + G" → modmask · key
    local m=0 k="" p
    IFS='+' read -ra parts <<<"$1"
    for p in "${parts[@]}"; do
        p="$(tr -d ' ' <<<"$p")"
        case "${p^^}" in
            SUPER|WIN|MOD4) m=$(( m | 64 )) ;; SHIFT) m=$(( m | 1 )) ;; CTRL|CONTROL) m=$(( m | 4 )) ;; ALT|MOD1) m=$(( m | 8 )) ;;
            *) k="$p" ;;
        esac
    done
    echo "$m $k"
}
panel_key() {   # KEY | off
    local key="$1" conf bin tmp m k other
    conf="$(panel_hypr_conf)"; [[ -n "$conf" ]] || { err "Hyprland's config not found (~/.config/hypr/hyprland.lua or .conf)"; return 3; }
    if [[ "$key" != off ]]; then
        [[ "$key" =~ ^[A-Za-z0-9_]+([[:space:]]*\+[[:space:]]*[A-Za-z0-9_]+)*$ ]] || { err "not a key: $key (e.g. F6, SUPER + G)"; return 2; }
        read -r m k <<<"$(panel_key_mods "$key")"
        [[ -n "$k" ]] || { err "not a key: $key"; return 2; }
        # a bind already on that key (not ours) wins: say which
        if have hyprctl; then
            other="$(hyprctl binds -j 2>/dev/null | jq -r --argjson m "$m" --arg k "$k" \
                '.[] | select(.modmask == $m and (.key | ascii_downcase) == ($k | ascii_downcase))
                 | select(((.arg // "") | test("gaming-deck panel")) or (.description // "") == "Gaming Deck: in-game panel" | not)
                 | if (.description // "") != "" then .description else "\(.dispatcher) \(.arg // "")" end' 2>/dev/null | head -1)"
            [[ -n "$other" ]] && { err "$key is already used in Hyprland ($other): choose another key"; return 3; }
        fi
    fi
    bin="$(gaming_deck_bin)"
    [[ -f "$conf.gaming-deck.bak" ]] || cp -p "$conf" "$conf.gaming-deck.bak"
    tmp="$(mktemp)"
    awk -v b="$PANEL_MARK_BEGIN" -v e="$PANEL_MARK_END" 'index($0, b) { skip = 1 } !skip { print } index($0, e) { skip = 0 }' "$conf" > "$tmp"
    if [[ "$key" != off ]]; then
        if [[ "$conf" == *.lua ]]; then
            printf -- '-- %s\nhl.bind("%s", hl.dsp.exec_cmd("%s panel"), { description = "Gaming Deck: in-game panel" })\n-- %s\n' \
                "$PANEL_MARK_BEGIN" "$key" "$bin" "$PANEL_MARK_END" >> "$tmp"
        else
            local mods=""; [[ "$key" == *+* ]] && mods="$(sed -E 's/[[:space:]]*\+[[:space:]]*[^+]*$//; s/[[:space:]]*\+[[:space:]]*/ /g' <<<"$key")"
            printf '# %s\nbind = %s, %s, exec, %s panel\n# %s\n' "$PANEL_MARK_BEGIN" "$mods" "$k" "$bin" "$PANEL_MARK_END" >> "$tmp"
        fi
    fi
    replace_file "$tmp" "$conf"; rm -f "$tmp"
    panel_setting_set key "$(jq -n --arg k "$key" '$k')"
    if [[ "$key" == off ]]; then log "✔ In-game panel key removed from ${conf/#$HOME/\~}."
    else log "✔ In-game panel on $key (${conf/#$HOME/\~}; Hyprland reloads it by itself)."; fi
}

# panel [toggle|show|hide|start|key <KEY|off>|toast on|off|status]
cmd_panel() {
    case "${1:-toggle}" in
        toggle|show|hide)
            # the key hides whatever is on screen (a guide tab or the panel) and
            # brings back the same thing, as it was, the next time
            case "${1:-toggle}" in
                hide) web_shown && cmd_web hide; panel_ipc close; return 0 ;;
                toggle)
                    if web_shown; then cmd_web hide; panel_ipc close; echo web > "$OVERLAY_LAST"; return 0; fi
                    if panel_shown; then panel_ipc close; echo panel > "$OVERLAY_LAST"; return 0; fi
                    if [[ "$(cat "$OVERLAY_LAST" 2>/dev/null)" == web ]] && web_running; then cmd_web show; return 0; fi ;;
                show) web_shown && cmd_web hide ;;
            esac
            local fn="${1:-toggle}"; fn="${fn/show/open}"; fn="${fn/hide/close}"
            panel_ipc "$fn" && return 0
            [[ "${1:-toggle}" == hide ]] && return 0
            panel_launch 1 ;;
        start) panel_ipc ping || panel_launch 0 ;;     # hidden: only watches for achievements
        key) need "${2:-}" "use: panel key <KEY|off>"; panel_key "$2" ;;
        toast)
            case "${2:-}" in on) panel_setting_set toast true ;; off) panel_setting_set toast false ;; *) err "use: panel toast on|off"; return 2 ;; esac
            log "✔ Achievement pop-ups: $2." ;;
        status)
            jq -nc --arg k "$(panel_setting key "")" --argjson t "$(panel_setting toast true)" \
                --argjson inst "$([[ -f "$PANEL_QML" ]] && echo true || echo false)" \
                --argjson run "$(panel_ipc ping && echo true || echo false)" \
                '{key:(if $k == "" then null else $k end), toast:$t, installed:$inst, running:$run}' ;;
        *) err "use: panel [toggle|show|hide|start|key <KEY|off>|toast on|off|status]"; return 2 ;;
    esac
}
# anti-cheat a game folder ships → JSON list
game_ac_files() {
    [[ -d "$1" ]] || { echo '[]'; return 0; }
    find "$1" -maxdepth 4 \( -iname 'EasyAntiCheat*' -o -iname 'BattlEye' -o -iname 'BEService*' -o -iname 'vgc.exe' \) 2>/dev/null \
        | awk '{ l = tolower($0) } l ~ /easyanticheat/ { print "Easy Anti-Cheat" } l ~ /battleye|beservice/ { print "BattlEye" } l ~ /vgc\.exe/ { print "Vanguard" }' \
        | jq -Rsc 'split("\n") | map(select(. != "")) | unique'
}
# ovgames → every installed Steam game with its achievements and wiki, for OVERLAY
cmd_ovgames() {
    local id name dir size lib a w ac
    {
        while IFS= read -r id && IFS= read -r name && IFS= read -r dir && IFS= read -r size && IFS= read -r lib; do
            a="$(cmd_ach "$id" | jq -c 'if .error then null else {unlocked, total, percent} end' 2>/dev/null)"
            w="$(wiki_get "$id")"; ac="$(fx_online "$id" | jq -c '.anticheats' 2>/dev/null)"
            # …and what the game's own folder ships (AreWeAntiCheatYet misses some, e.g. Lords of the Fallen)
            ac="$(jq -c --argjson f "$(game_ac_files "$lib/steamapps/common/$dir")" '. + $f | unique' <<<"${ac:-[]}")"
            # anti-cheat: shown so it's clear why the panel never goes into the game
            jq -nc --arg id "$id" --arg n "$name" --argjson a "${a:-null}" --argjson w "${w:-"{}"}" --argjson ac "${ac:-[]}" \
                '{appid:$id, name:$n, ach:$a, wiki:$w, anticheats:$ac}'
        done < <(steam_games)
    } | jq -sc 'sort_by(.name | ascii_downcase)'
}

# run/session: the panel watches for achievements while the game runs
panel_autostart() {
    [[ "$(panel_setting toast true)" == true && -f "$PANEL_QML" ]] && have qs || return 0
    cmd_panel start >/dev/null 2>&1 || true
}
