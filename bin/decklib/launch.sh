# shellcheck shell=bash
# --- run: the wrapper Steam (or Lutris/Heroic) calls around the game ---------
#   gaming-deck run [--profile <key>] [--] <command…>
cmd_minimal() {
    local key="$1" flag
    [[ "$key" =~ ^(steam:[0-9]+|umbral:[A-Za-z0-9._:-]+)$ ]] || return 2
    if [[ "$key" == steam:* ]] && ! game_wrapped "${key#steam:}"; then err "USE IN STEAM first"; return 3; fi
    rm -f -- "$GAMING_DIR/once/$key"
    flag="$GAMING_DIR/minimal/${key//:/_}"
    mkdir -p "$GAMING_DIR/minimal" && date +%s > "$flag" || return 4
    cmd_gplay "$key" || { rm -f "$flag"; return 4; }
}
take_minimal() {
    local flag="$GAMING_DIR/minimal/${1//:/_}" at
    [[ -s "$flag" ]] || return 1
    read -r at < "$flag"
    rm -- "$flag" || return 1
    [[ "$at" =~ ^[0-9]+$ ]] && (( $(date +%s) - at < 180 ))
}

cmd_run() {
    local key=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --profile) key="$2"; shift 2 ;;
            --) shift; break ;;
            *) break ;;
        esac
    done
    [[ $# -gt 0 ]] || { err "use: gaming-deck run [--profile KEY] -- <command>"; return 2; }
    if [[ -z "$key" ]]; then
        if [[ -n "${SteamAppId:-}" && "$SteamAppId" != 0 ]]; then key="steam:$SteamAppId"; else key=default; fi
    fi
    valid_game_key "$key" || key=default
    if take_minimal "$key"; then "$@"; return $?; fi
    # mods: a Steam game with an applied Crisol ME3 profile (FromSoftware games) starts through
    # Mod Engine 3. Steam's own part (launch wrapper and reaper) stays in front, so Steam still
    # tracks the game and Steam Input keeps working; only Proton + the .exe give way to ME3.
    local me3=() once baseline
    once="$(take_once "$key")"
    if [[ "$key" == steam:* && "$once" != *'"mode":"nome3"'* ]] && have "$CRISOL"; then
        # without Steam's runtime libraries: its old GLib breaks Crisol's GTK import (the game keeps them)
        local lcj; lcj="$(env -u LD_LIBRARY_PATH -u LD_PRELOAD timeout 10 "$CRISOL" --launch-command "$key" 2>/dev/null)" \
            && jq -e 'type == "array" and length > 1 and all(.[]; type == "string")' <<<"$lcj" >/dev/null 2>&1 \
            && mapfile -t me3 < <(jq -r '.[]' <<<"$lcj")
        ((${#me3[@]})) && [[ ! -x "${me3[0]}" ]] && me3=()
    fi
    if ((${#me3[@]})); then
        local i keep=()
        # keep "<steam-launch-wrapper> -- <reaper> SteamLaunch AppId=N --", drop what follows
        for ((i = 1; i <= $#; i++)); do
            if [[ "${!i}" == AppId=* ]]; then
                local j=$((i + 1)); [[ "${!j:-}" == -- ]] && keep=("${@:1:j}"); break
            fi
        done
        # only a launch by Steam (or one already going to ME3) is changed
        if ((${#keep[@]})) || [[ "${1##*/}" == me3 ]]; then set -- "${keep[@]}" "${me3[@]}"; else me3=(); fi
    fi

    local p pre=() extra=() name val
    baseline="$(profile_get "$key")"
    p="$baseline"
    if [[ -n "$once" ]]; then p="$(once_profile "$p" "$once")" || return 4; fi
    mkdir -p "$STATE_DIR/logs"
    local rlog="$STATE_DIR/logs/run.log"
    # it grows with every launch: past 256 KB only the last 2000 lines stay
    if [[ -f "$rlog" ]] && (( $(stat -c %s "$rlog" 2>/dev/null || echo 0) > 262144 )); then
        tail -n 2000 "$rlog" > "$rlog.cut" && replace_file "$rlog.cut" "$rlog"; rm -f "$rlog.cut"
    fi
    printf '%s  %s  %s\n' "$(date '+%F %T')" "$key" "$*" >> "$rlog"
    ((${#me3[@]})) && echo "  mods: started through Mod Engine 3 (Crisol's profile)" >> "$rlog"
    if [[ "$p" == *'"pauseFx":true'* ]]; then p="$(jq -c '.fx=false' <<<"$p")"; fi
    p="$(bench_overlay "$key" "$p" "$*")" || return 4
    # (runs in a subshell above, so the benchmark's MangoHud logging is exported here)
    if [[ "$p" == *'"metrics":true'* ]]; then p="$(record_metrics "$key" "$p" "$*")"; fi
    local mhc; mhc="$(jq -r '.mangohudConfig // empty' <<<"$p")"
    [[ -n "$mhc" ]] && export MANGOHUD_CONFIG="$mhc"

    while IFS=$'\t' read -r name val; do
        [[ -n "$name" ]] && export "$name=$val"
    done < <(jq -r '.env | to_entries[] | [.key, .value] | @tsv' <<<"$p")

    local n; n="$(jq -r '.nice' <<<"$p")"
    if [[ "$n" != 0 ]]; then
        renice -n "$n" -p $$ >/dev/null 2>&1 || echo "  nice $n not allowed (join the gamemode group)" >> "$rlog"
    fi
    if [[ "$(jq -r '.ionice' <<<"$p")" == true ]]; then
        ionice -c2 -n0 -p $$ >/dev/null 2>&1 || echo "  ionice failed" >> "$rlog"
    fi
    [[ "$(jq -r '.gamemode' <<<"$p")" == true ]] && { have gamemoderun && pre+=(gamemoderun) || echo "  gamemode not installed" >> "$rlog"; }
    [[ "$(jq -r '.mangohud' <<<"$p")" == true ]] && { have mangohud && pre+=(mangohud) || echo "  mangohud not installed" >> "$rlog"; }
    local words
    words="$(jq -r '.prefix' <<<"$p")"
    if [[ -n "$words" ]]; then mapfile -d "" -t extra < <(studio_core split "$words"); fi
    # a PREFIX whose program isn't installed would stop the game from starting (exit 127): start without it
    if ((${#extra[@]})) && [[ ! "${extra[0]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] && ! have "${extra[0]}" && [[ ! -x "${extra[0]}" ]]; then
        echo "  prefix skipped: ${extra[0]} not installed" >> "$rlog"
        notify "Gaming Deck" "$(game_label "$key"): ${extra[0]} isn't installed, so the game starts without its PREFIX (${extra[*]})."
        extra=()
    fi
    pre+=("${extra[@]}")
    words="$(jq -r '.args' <<<"$p")"; extra=()
    if [[ -n "$words" ]]; then mapfile -d "" -t extra < <(studio_core split "$words"); fi
    # OptiScaler loads as dxgi.dll unless told otherwise: with ReShade on dxgi
    # it goes to winmm.dll; its menu (Insert) moves to Page Down if Insert is ours
    if [[ "${PROTON_USE_OPTISCALER:-0}" == 1 ]]; then
        local rst; rst="$(reshade_state "$key")"
        if [[ -z "${PROTON_OPTISCALER_NAME:-}" && "$(jq -r '.fx' <<<"$p")" == true && "$(jq -r '.fxMode' <<<"$p")" == reshade \
              && -n "$rst" && "$(jq -r .api <<<"$rst")" == dxgi ]]; then
            export PROTON_OPTISCALER_NAME=winmm.dll
        fi
        [[ "$(fx_key)" == Insert ]] && export PROTON_OPTISCALER_CONFIG="${PROTON_OPTISCALER_CONFIG:+$PROTON_OPTISCALER_CONFIG;}Menu.ShortcutKey=0x22"
    fi
    # visual shaders: vkBasalt layer with this game's config
    if [[ "$(jq -r '.fx' <<<"$p")" == true ]]; then
        if [[ "$(jq -r '.fxMode // "vkbasalt"' <<<"$p")" == reshade ]]; then
            local rst api; rst="$(reshade_state "$key")"
            if [[ -n "$rst" ]]; then
                api="$(jq -r .api <<<"$rst")"
                export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}d3dcompiler_47=n;$api=n,b"
                [[ -f "$(jq -r .dir <<<"$rst")/ReShade.ini" ]] && ini_set "$(jq -r .dir <<<"$rst")/ReShade.ini" GENERAL SkipLoadingDisabledEffects 1
            else echo "  ReShade on but not installed in the game folder" >> "$rlog"; fi
        else
            local fxc; fxc="$(fx_key_dir "$key")/vkBasalt.conf"
            # vkBasalt's own log (it writes to the game's stderr otherwise, which Steam keeps)
            if [[ -s "$fxc" ]]; then mkdir -p "$STATE_DIR/logs"
                export ENABLE_VKBASALT=1 VKBASALT_CONFIG_FILE="$fxc" VKBASALT_LOG_LEVEL=info VKBASALT_LOG_FILE="$STATE_DIR/logs/vkbasalt-${key//[:\/]/_}.log"
            else echo "  visual shaders on but no config at $fxc" >> "$rlog"; fi
        fi
    fi
    # the game runs as our child: we stay alive exactly as long as it (the
    # overlay follows our pid) and see how it ended
    [[ "$(jq -r '.overlay' <<<"$p")" == true ]] && { cmd_overlay $$ || echo "  overlay not started" >> "$rlog"; }
    session_begin "$key" $$
    panel_autostart
    local t0 child rc rec=""
    t0="$(date +%s)"
    # Mod Engine 3 (mods of FromSoftware games, from Crisol) passes the game's own arguments after "--"
    if ((${#extra[@]})); then
        local a seen=false hasdd=false
        for a in "$@"; do
            if $seen; then [[ "$a" == -- ]] && hasdd=true; elif [[ "${a##*/}" == me3 ]]; then seen=true; fi
        done
        $seen && ! $hasdd && extra=(-- "${extra[@]}")
    fi
    "${pre[@]}" "$@" "${extra[@]}" &
    child=$!
    [[ "$key" != default ]] && rec="$(session_record_start "$key" "$child")"
    trap 'kill -TERM "$child" 2>/dev/null' TERM INT HUP
    wait "$child"; rc=$?
    # a signal interrupts wait: wait again for the real exit code
    while kill -0 "$child" 2>/dev/null; do wait "$child"; rc=$?; done
    trap - TERM INT HUP
    session_end $$
    if (( rc == 0 && $(date +%s) - t0 >= 60 )) && [[ -z "$once" && "$key" == steam:* && -z "$mhc" ]]; then
        hub_cli "$key" success <<<"$baseline" >/dev/null 2>&1 || true
    fi
    session_record_end "$key" "$rec" "$t0"
    printf '%s  %s  exit %s\n' "$(date '+%F %T')" "$key" "$rc" >> "$rlog"
    # 128+n = killed by a signal (Steam's STOP, Ctrl+C): not a crash
    if (( rc != 0 && rc < 128 )) && [[ "$key" == steam:* ]]; then game_crashed "$key" "$rc" "$t0"; fi
    return "$rc"
}

# A one-shot launch never rewrites profiles.json or redeploys a mod.
hub_cli() { env -u LD_LIBRARY_PATH -u LD_PRELOAD python3 -B "$STUDIO/hub.py" "$@"; }

cmd_once() {
    local key="$1" mode="$2" payload='{}' dir="$GAMING_DIR/once" file tmp mods
    [[ "$key" =~ ^(steam:[0-9]+|umbral:[A-Za-z0-9._:-]+)$ ]] || return 2
    if [[ "$key" == steam:* ]] && ! game_wrapped "${key#steam:}"; then err "USE IN STEAM first"; return 4; fi
    if [[ "$key" == umbral:* ]] && ! umbral_has_hook; then err "Umbral hook unavailable"; return 4; fi
    case "$mode" in
        nofx|benchmark) ;;
        nome3)
            mods="$(cmd_mods "$key")"
            [[ "$key" == steam:* ]] && jq -e '.applied and .layout=="me3"' <<<"$mods" >/dev/null || {
                err "Only ME3 can be skipped. Manage deployed files in Crisol."; return 4; } ;;
        profile) payload="$(hub_cli "$key" once "$3")" || return 4 ;;
        *) return 2 ;;
    esac
    mkdir -p "$dir" || return 4
    file="$dir/$key"
    tmp="$(mktemp "$dir/.request.XXXXXX")" || return 4
    jq -nc --arg mode "$mode" --argjson p "$payload" '{at:now,mode:$mode,profile:$p}' >"$tmp" &&
        mv -f "$tmp" "$file" || return 4
    rm -f -- "$GAMING_DIR/minimal/${key//:/_}"
    cmd_gplay "$key" || { rm -f -- "$file"; return 4; }
}

take_once() {
    local file="$GAMING_DIR/once/$1" claimed
    [[ -s "$file" ]] || return 0
    claimed="$file.$BASHPID"
    mv "$file" "$claimed" 2>/dev/null || return 0
    jq -c 'select(now >= .at and now - .at < 180)' "$claimed" 2>/dev/null
    rm -f -- "$claimed"
}

once_profile() {
    jq -c --argjson once "$2" 'if $once.mode=="nofx" then .pauseFx=true
        elif $once.mode=="benchmark" then .metrics=true | .mangohud=true
        elif $once.mode=="profile" then . + $once.profile else . end' <<<"$1"
}
