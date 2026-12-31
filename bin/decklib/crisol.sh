# shellcheck shell=bash
CRISOL="${GAMING_DECK_CRISOL:-crisol}"   # the tests point it elsewhere: this PC may have the real one
# mods steam:<id>|umbral:<id> — the game's mods in Crisol (github.com/madkyp/crisol-app):
# {mods, enabled, profile, applied, pending_changes, updates, layout, loader}; {} without Crisol or that game
# Crisol's command line, never with Steam's runtime libraries (an old GLib there breaks it)
crisol_cli() { env -u LD_LIBRARY_PATH -u LD_PRELOAD "$CRISOL" "$@"; }
cmd_mods() {
    local key="$1"
    [[ "$key" == steam:* || "$key" == umbral:* ]] || { err "use: mods steam:<id>|umbral:<id>"; return 2; }
    have "$CRISOL" || { echo '{}'; return 0; }
    local result overlaps
    result="$(crisol_cli --list 2>/dev/null | jq -c --arg k "$key" \
        'first(.[] | select(.key == $k) | {mods, enabled, profile, profiles, applied, pending_changes, updates, updates_checked,
                                          game_updated, saves, layout, loader}) // {}' 2>/dev/null)" || result='{}'
    # Optional, read-only plan. Unknown layouts or Crisol versions retain the CLI response.
    if [[ "$(command -v "$CRISOL")" == /usr/bin/crisol && -f /usr/lib/crisol/crisol/manager.py ]] &&
        jq -e '(.enabled // 0) > 1' <<<"$result" >/dev/null &&
        overlaps="$(timeout 4 env -u LD_LIBRARY_PATH -u LD_PRELOAD python3 -IB "$STUDIO/conflicts.py" "$key" 2>/dev/null)" &&
        [[ "$overlaps" =~ ^[0-9]+$ ]]; then
        jq -c --argjson count "$overlaps" '.fileConflicts=$count' <<<"$result"
    else
        if [[ -n "$result" ]]; then echo "$result"; else echo '{}'; fi
    fi
}
# mlist key — the game's mods in Crisol, in load order: [{name, version, enabled}] (Crisol's --export)
cmd_mlist() {
    local key="$1"
    [[ "$key" == steam:* || "$key" == umbral:* ]] || { err "use: mlist steam:<id>|umbral:<id>"; return 2; }
    have "$CRISOL" || { echo '[]'; return 0; }
    # uid: Crisol ≥ 0.3.0-22 gives it, and only then can a mod be switched from here (mtoggle)
    crisol_cli --export "$key" 2>/dev/null | jq -c '[.mods[]? | {name, version:(.version // ""), enabled:(.enabled != false)}
        + (if .uid then {uid} else {} end)]' 2>/dev/null \
        || echo '[]'
}
# mtoggle key uid on|off — switch a mod on or off in the active profile (not applied: APPLY puts it in)
cmd_mtoggle() {
    local key="$1" uid="$2" on="$3" out rc
    [[ "$key" == steam:* || "$key" == umbral:* ]] && [[ -n "$uid" && "$uid" != -* ]] && [[ "$on" == on || "$on" == off ]] \
        || { err "use: mtoggle steam:<id>|umbral:<id> <mod uid> on|off"; return 2; }
    have "$CRISOL" || { err "Crisol is not installed"; return 4; }
    out="$(crisol_cli "$([[ "$on" == on ]] && echo --enable || echo --disable)" "$key" "$uid" 2>/dev/null)"; rc=$?
    case "$rc" in
        0) log "$(jq -r '(if .enabled then "✔ On: " else "✔ Off: " end) + (.name // "mod") + "  ·  APPLY to put it in the game"' <<<"$out" 2>/dev/null)" ;;
        2) err "Crisol doesn't have that mod for $(game_label "$key")"; return 2 ;;
        *) err "$(jq -r '.error // "Crisol could not change the mod"' <<<"$out" 2>/dev/null)"; return 1 ;;
    esac
}
# mapply key [profile] — apply the game's mods in Crisol (switching profile first); 3 = the game is open
cmd_mapply() {
    local key="$1" prof="${2:-}" out rc
    [[ "$key" == steam:* || "$key" == umbral:* ]] || { err "use: mapply steam:<id>|umbral:<id> [profile]"; return 2; }
    have "$CRISOL" || { err "Crisol is not installed"; return 4; }
    out="$(crisol_cli --apply "$key" ${prof:+--profile "$prof"} 2>/dev/null)"; rc=$?
    case "$rc" in
        0) log "✔ Mods applied$(jq -r '(if .profile then " · profile " + .profile else "" end)
                + (if .placed != null then " · \(.placed) file(s)" else "" end) + (if .method then " (\(.method))" else "" end)' <<<"$out" 2>/dev/null)"
           jq -r '.notes[]? // empty' <<<"$out" 2>/dev/null | sed 's/^/  /'
           history_add "apply mods" crisol "$key${prof:+ $prof}" 0 ;;
        2) err "Crisol has no profile named \"$prof\" for $(game_label "$key")"; return 2 ;;
        3) err "$(game_label "$key") is open: close it to apply the mods"; return 3 ;;
        *) err "$(jq -r '.error // empty' <<<"$out" 2>/dev/null || true)"; [[ -n "$out" ]] || err "Crisol could not apply the mods"; return 1 ;;
    esac
}
# mcheck key — ask Nexus (through Crisol) for newer versions of the game's mods → {"updates": N, "mods": [...]}
cmd_mcheck() {
    local key="$1" out
    [[ "$key" == steam:* || "$key" == umbral:* ]] || { err "use: mcheck steam:<id>|umbral:<id>"; return 2; }
    have "$CRISOL" || { echo '{"error":"Crisol is not installed"}'; return 4; }
    out="$(timeout 120 env -u LD_LIBRARY_PATH -u LD_PRELOAD "$CRISOL" --check-updates "$key" 2>/dev/null)"
    jq -c --arg k "$key" 'if .error then {error} else (.[$k] // {updates:0, mods:[]}) end' <<<"$out" 2>/dev/null \
        || echo '{"error":"no answer from Crisol"}'
}
# mopen key — open the game's page in Crisol; mplay key — play it with its mods (crisol --play)
cmd_mopen() {
    local key="$1"
    [[ "$key" == steam:* || "$key" == umbral:* ]] || { err "use: mopen steam:<id>|umbral:<id>"; return 2; }
    have "$CRISOL" || { err "Crisol is not installed"; return 4; }
    setsid -f env -u LD_LIBRARY_PATH -u LD_PRELOAD "$CRISOL" --game "$key" >/dev/null 2>&1
    log "▶ Crisol: $(game_label "$key")"
}
cmd_mplay() {
    local key="$1" out
    [[ "$key" == steam:* || "$key" == umbral:* ]] || { err "use: mplay steam:<id>|umbral:<id>"; return 2; }
    have "$CRISOL" || { err "Crisol is not installed"; return 4; }
    steam_update_blocks "$key" && return 6
    out="$(crisol_cli --play "$key" 2>&1)" || { err "${out:-Crisol could not start the game}"; return 3; }
    log "▶ Playing with mods: $(game_label "$key")"; history_add "play with mods" crisol "$key" 0
}

# mchecked <key> — the mods were checked after Steam updated the game: Crisol drops its warning
cmd_mchecked() {
    local key="$1" out
    [[ "$key" == steam:* || "$key" == umbral:* ]] || { err "use: mchecked steam:<id>|umbral:<id>"; return 2; }
    have "$CRISOL" || { err "Crisol is not installed"; return 4; }
    out="$(crisol_cli --mark-checked "$key" 2>&1)" && jq -e '.ok == true' <<<"$out" >/dev/null 2>&1 \
        || { err "${out:-Crisol could not mark it} (needs Crisol ≥ 0.3.0-24)"; return 3; }
    log "✔ $(game_label "$key"): mods marked as checked for this version"
}

# gstop umbral:<id> — close a game through Umbral (≥ 0.11), which also ends its wineserver

# One read per library refresh instead of one process per tile.
cmd_library_badges() {
    local mods='[]'
    if have "$CRISOL"; then
        mods="$(crisol_cli --list 2>/dev/null | jq -ce 'select(type=="array")')" || mods='[]'
    fi
    profiles_json | jq -c --argjson mods "$mods" '
        . as $profiles | reduce $mods[] as $m ({}; .[$m.key]={mods:($m.enabled // 0), applied:$m.applied})
        | reduce ($profiles | keys[]) as $key (.; .[$key].fx=($profiles[$key].fx == true and $profiles[$key].pauseFx != true))'
}
