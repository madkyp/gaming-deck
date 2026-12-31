# shellcheck shell=bash
cmd_gstop() {
    local key="$1"
    [[ "$key" == umbral:* ]] || { err "only Umbral games can be stopped from here (use: gstop umbral:<id>)"; return 2; }
    have umbral || { err "Umbral is not installed"; return 4; }
    umbral --stop "${key#umbral:}" >/dev/null 2>&1
    case $? in
        0) log "■ Closing $(game_label "$key")"; history_add stop umbral "$key" 0 ;;
        1) log "$(game_label "$key") isn't running."; return 3 ;;
        *) err "this Umbral can't stop games (needs 0.11 or newer)"; return 4 ;;
    esac
}

# gplay <key> — start a game from its own launcher
# a Steam game with an update waiting isn't started from here: Steam updates it first (6)
steam_update_blocks() {   # key
    [[ "$1" == steam:* ]] || return 1
    local u; u="$(steam_updates_json | jq -c --arg i "${1#steam:}" '.[$i] // empty')"
    [[ -n "$u" ]] || return 1
    err "$(game_label "$1") has an update in Steam ($(jq -r .state <<<"$u")): update it there first"
    return 0
}
# before a launch from here: a game that plays with Crisol's mods gets its saves copied (Crisol keeps
# the last 5, at most one every 10 minutes; a launch from Steam gets it through --launch-command)
mods_save_backup() {
    have "$CRISOL" || return 0
    local r; r="$(timeout 120 env -u LD_LIBRARY_PATH -u LD_PRELOAD "$CRISOL" --backup-saves "$1" 2>/dev/null)" || return 0
    jq -e '.made == true' <<<"$r" >/dev/null 2>&1 && log "✔ Saves backed up before playing with mods (Crisol keeps the last 5)"
    return 0
}

cmd_gplay() {
    local key="$1"
    steam_update_blocks "$key" && return 6
    [[ "$key" =~ ^(steam:[0-9]+|umbral:[A-Za-z0-9._:-]+)$ ]] && mods_save_backup "$key"
    case "$key" in
        steam:*)
            [[ "${key#steam:}" =~ ^[0-9]+$ ]] || { err "bad Steam key"; return 2; }
            setsid -f steam "steam://rungameid/${key#steam:}" >/dev/null 2>&1 ;;
        umbral:*)
            have umbral || { err "Umbral is not installed"; return 4; }
            umbral_json | jq -e --arg i "${key#umbral:}" 'any(.games[]?; .id == $i)' >/dev/null || { err "Umbral has no game $key"; return 2; }
            setsid -f umbral --launch "${key#umbral:}" >/dev/null 2>&1 ;;
        *) err "use: gplay steam:<appid> | umbral:<id>"; return 2 ;;
    esac
    log "▶ Launching $(game_label "$key")"
    history_add play "${key%%:*}" "$key" 0
}
