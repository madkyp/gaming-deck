# shellcheck shell=bash
# --- game session: things that start with a game and end with it ---------------
# The first game starts them, the last one to end undoes them (a marker per game
# pid; markers of dead pids are dropped). The scheduler only if none runs yet:
# we stop what we started.
session_begin() {   # key pid
    local d="$STATE_DIR/sessions" want f
    mkdir -p "$d"
    for f in "$d"/[0-9]*; do [[ -e "$f" && ! -d "${PROC_ROOT:-/proc}/${f##*/}" ]] && rm -f "$f"; done
    if ! compgen -G "$d/[0-9]*" >/dev/null; then
        want="$(sched_setting whilePlaying)"
        if [[ -n "$want" ]] && have scxctl && ! sched_running; then
            scxctl start --sched "${want%%:*}" --mode "${want#*:}" >/dev/null 2>&1 && touch "$d/sched-owner"
        fi
        playing_on quiet && [[ ! -f "$d/quiet-owner" ]] && quiet_begin "$d/quiet-owner"
        playing_on lite && [[ ! -f "$d/lite-owner" ]] && lite_begin "$d/lite-owner"
    fi
    echo "$1" > "$d/$2"
}
session_end() {   # pid
    local d="$STATE_DIR/sessions" f
    rm -f "$d/$1"
    for f in "$d"/[0-9]*; do [[ -e "$f" && ! -d "${PROC_ROOT:-/proc}/${f##*/}" ]] && rm -f "$f"; done
    compgen -G "$d/[0-9]*" >/dev/null && return 0     # another game still running
    if [[ -f "$d/sched-owner" ]]; then rm -f "$d/sched-owner"; scxctl stop >/dev/null 2>&1 || true; fi
    if [[ -f "$d/quiet-owner" ]]; then quiet_end "$d/quiet-owner"; rm -f "$d/quiet-owner"; fi
    if [[ -f "$d/lite-owner" ]]; then lite_end "$d/lite-owner"; rm -f "$d/lite-owner"; fi
    return 0
}

# playing — status · playing quiet|lite on|off
cmd_playing() {
    case "${1:-}" in
        "")
            jq -nc --argjson q "$(playing_on quiet && echo true || echo false)" --argjson l "$(playing_on lite && echo true || echo false)" \
                --arg n "$(notifier)" --argjson h "$(hypr_ok && echo true || echo false)" \
                '{quiet:$q, lite:$l, notifier:$n, hyprland:$h}' ;;
        quiet|lite)
            [[ "${2:-}" == on || "${2:-}" == off ]] || { err "use: playing quiet|lite on|off"; return 2; }
            mkdir -p "$GAMING_DIR"
            local cur; cur="$(jq -c 'objects' "$PLAYING_SETTINGS" 2>/dev/null)"; [[ -n "$cur" ]] || cur='{}'
            jq -n --argjson c "$cur" --arg k "$1" --argjson v "$([[ "$2" == on ]] && echo true || echo false)" \
                '$c + {($k): $v}' > "$PLAYING_SETTINGS" || { err "couldn't save $PLAYING_SETTINGS"; return 4; }
            case "$1:$2" in
                quiet:on)  log "✔ While playing: notifications wait until the game ends." ;;
                quiet:off) log "✔ While playing: notifications show as usual." ;;
                lite:on)   log "✔ While playing: Hyprland animations, blur and shadows off." ;;
                lite:off)  log "✔ While playing: Hyprland left as it is." ;;
            esac ;;
        *) err "use: playing [quiet|lite on|off]"; return 2 ;;
    esac
}

# session <pid> <key> — for launchers that start the game themselves (Umbral):
# overlay if the profile asks, scheduler while playing, cleaned up at exit
cmd_session() {
    local pid="$1" key="$2"
    [[ "$pid" =~ ^[0-9]+$ ]] && valid_game_key "$key" || { err "use: session <pid> <key>"; return 2; }
    [[ "$(profile_get "$key" | jq -r .overlay)" == true ]] && cmd_overlay "$pid"
    session_begin "$key" "$pid"
    panel_autostart
    local rec t0; t0="$(date +%s)"; rec="$(session_record_start "$key" "$pid")"
    ( while [[ -d "${PROC_ROOT:-/proc}/$pid" ]]; do sleep 5; done
      session_end "$pid"; session_record_end "$key" "$rec" "$t0" ) </dev/null >/dev/null 2>&1 &
    disown
}

# a game that ended with an error: notify, with its Proton log when there is one
game_crashed() {   # key rc started(epoch)
    local key="$1" rc="$2" t0="$3" name log="" id="${1#steam:}"
    name="$(steam_games | awk -v i="$id" 'NR % 5 == 1 { x = $0 } NR % 5 == 2 && x == i { print; exit }')"
    [[ -f "$HOME/steam-$id.log" && "$(stat -c %Y "$HOME/steam-$id.log")" -ge "$t0" ]] && log="$HOME/steam-$id.log"
    notify "${name:-$key} closed with an error ✗" \
        "Exit code $rc. $([[ -n "$log" ]] && echo "Proton log: ${log/#$HOME/\~}" || echo "For a log next time, add PROTON_LOG=1 to its ENV (LIBRARY).")"
    history_add "game crashed" gaming "${name:-$key} (code $rc)" "$rc"
}
