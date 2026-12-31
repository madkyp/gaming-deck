# shellcheck shell=bash
# --- status: gamemode, governor, running games ---------------------------------------
# games running now, found through the SteamAppId variable Steam sets
# (one grep over every readable environ; other users' processes are skipped)
# The runtime client can outlive the game while waiting for our panel.
# Filter before deduplication so a real game with a higher PID still wins.
steam_game_pids() {
    local id pid exe
    while IFS=$'\t' read -r id pid; do
        exe="$(readlink "${PROC_ROOT:-/proc}/$pid/exe" 2>/dev/null)" || exe=""
        [[ ${exe##*/} == steam-runtime-launch-client ]] && continue
        printf '%s\t%s\n' "$id" "$pid"
    done
}
running_games() {
    grep -aoH 'SteamAppId=[0-9]\+' "${PROC_ROOT:-/proc}"/[0-9]*/environ 2>/dev/null \
        | sed -E 's|^.*/([0-9]+)/environ:SteamAppId=([0-9]+)$|\2\t\1|' \
        | awk -F'\t' '$1 != 0' | sort -t$'\t' -k1,1 -k2,2n | steam_game_pids | awk -F'\t' '!seen[$1]++'
}

cmd_gstatus() {
    local gm_inst=false gm_active=false ingroup=false added=false gov drv mmc run
    have gamemoded && gm_inst=true
    [[ $gm_inst == true ]] && gamemoded -s 2>/dev/null | grep 'is active' >/dev/null && gm_active=true
    id -nG | tr ' ' '\n' | grep -x gamemode >/dev/null && ingroup=true
    # in the group database but not in this session yet (needs a new login)
    id -nG "$(id -un)" | tr ' ' '\n' | grep -x gamemode >/dev/null && added=true
    gov="$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)"
    drv="$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver 2>/dev/null)"
    mmc="$(cat /proc/sys/vm/max_map_count 2>/dev/null || echo 0)"
    run="$( { running_games | sed 's/^/steam:/'; umbral_running; } | while IFS=$'\t' read -r key pid; do
            printf '%s\n%s\n' "$key" "$pid"; done | jq -Rn '[inputs] as $l | [range(0; $l|length; 2) as $i |
              {key:$l[$i], id:($l[$i] | sub("^[a-z]+:"; "")), pid:($l[$i+1]|tonumber)}]')"
    # details of each running game (uptime, Proton, shaders)
    local r det=() k pid
    while IFS=$'\t' read -r k pid; do
        [[ -n "$k" ]] && det+=("$(gs_running_detail "$k" "$pid" | jq -c --arg k "$k" '. + {key:$k}')")
    done < <(jq -r '.[] | [.key, (.pid | tostring)] | @tsv' <<<"$run")
    run="$(jq -c --argjson d "$(printf '%s\n' "${det[@]}" | jq -sc 'map({(.key): .}) | add // {}')" 'map(. + ($d[.key] // {}))' <<<"$run")"
    jq -n --argjson gi "$gm_inst" --argjson ga "$gm_active" --argjson grp "$ingroup" --argjson add "$added" \
          --arg gov "$gov" --arg drv "$drv" --argjson mmc "${mmc:-0}" --argjson run "$run" \
          --argjson sys "$(gs_system)" --argjson gpu "$(gs_gpu)" --argjson displays "$(gs_displays)" --argjson tools "$(gs_tools)" \
          --argjson library "$(gs_library)" \
          --argjson sched "$(if have scxctl; then cmd_sched_status; else echo null; fi)" \
          --argjson sessions "$(cmd_sessions 8)" --argjson summary "$(session_summary_on && echo true || echo false)" \
          --argjson playing "$(cmd_playing)" \
          --argjson mh "$(have mangohud && echo true || echo false)" \
          --argjson gs "$(have gamescope && echo true || echo false)" \
        '{gamemode:{installed:$gi, active:$ga, ingroup:$grp, pending:($add and ($grp | not))}, governor:$gov, cpufreq_driver:$drv,
          max_map_count:$mmc, max_map_count_ok:($mmc >= 1048576), mangohud:$mh, gamescope:$gs, running:$run,
          system:$sys, gpu:$gpu, displays:$displays, tools:$tools, library:$library, sched:$sched,
          sessions:$sessions, sessionSummary:$summary, playing:$playing}'
}

# join the gamemode group: lets gamemode switch the CPU governor without a
# password (its polkit rule) and allows nice down to -10 (limits.d). One-time.
cmd_gamejoin() {
    getent group gamemode >/dev/null || { err "the gamemode group doesn't exist (install gamemode)"; return 4; }
    id -nG | tr ' ' '\n' | grep -x gamemode >/dev/null && { log "✔ You are already in the gamemode group."; return 0; }
    if id -nG "$(id -un)" | tr ' ' '\n' | grep -x gamemode >/dev/null; then
        log "✔ You were already added: log out of your desktop session (or reboot) to activate it."; return 0
    fi
    log "→ pkexec usermod -aG gamemode $USER"
    pkexec usermod -aG gamemode "$USER" || { err "usermod failed"; return 4; }
    log "✔ Added to the gamemode group. Log out and back in for it to take effect."
    history_add "gamemode group" system "$USER" 0
}
