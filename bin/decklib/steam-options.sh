# shellcheck shell=bash
# --- Steam launch options ------------------------------------------------------
# turn an existing launch-options string into profile fields (JSON), so
# "VAR=1 mangohud gamemoderun %command% -novid" keeps working once wrapped
adopt_launch_options() {
    local s="$1" before after tok env='{}' gm=false mh=false prefix=() args=""
    if [[ "$s" == *%command%* ]]; then before="${s%%%command%*}"; after="${s#*%command%}"
    else before=""; after="$s"; fi
    for tok in $before; do
        case "$tok" in
            gamemoderun) gm=true ;;
            mangohud) mh=true ;;
            [A-Za-z_]*=*) [[ "$tok" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] && env="$(jq -c --arg k "${tok%%=*}" --arg v "${tok#*=}" '.[$k] = $v' <<<"$env")" || prefix+=("$tok") ;;
            *) prefix+=("$tok") ;;
        esac
    done
    args="$(sed -E 's/^[[:space:]]+|[[:space:]]+$//g' <<<"$after")"
    jq -cn --argjson env "$env" --argjson gm "$gm" --argjson mh "$mh" \
          --arg prefix "${prefix[*]}" --arg args "$args" \
          '{env:$env, gamemode:$gm, mangohud:$mh, prefix:$prefix, args:$args}'
}

wrapper_line() { printf '%s run %%command%%' "$(gaming_deck_bin)"; }

# steamwrap <appid> on|off — make Steam launch the game through the wrapper
# steamapply <appid> [wrap=on|off] [proton=<tool|default>] [--close] — what needs Steam closed, in one go.
# Steam rewrites its config when it exits, so with Steam open: exit 3, unless --close, which shuts Steam
# down cleanly (never while one of its games runs), applies, and starts it again.
cmd_steamapply() {
    local id="$1" a wrap="" proton="" close=false restart=false rc=0 i
    [[ "$id" =~ ^[0-9]+$ ]] || { err "use: steamapply <appid> [wrap=on|off] [proton=<tool|default>] [--close]"; return 2; }
    shift
    for a in "$@"; do
        case "$a" in
            wrap=on|wrap=off) wrap="${a#wrap=}" ;;
            proton=?*) proton="${a#proton=}" ;;
            --close) close=true ;;
            *) err "steamapply: unknown argument $a"; return 2 ;;
        esac
    done
    [[ -n "$wrap$proton" ]] || { err "steamapply: nothing to apply"; return 2; }
    if steam_running; then
        $close || { err "Steam is open: it rewrites its config when it exits"; return 3; }
        [[ -n "$(running_games 2>/dev/null)" ]] && { err "a Steam game is running: close it first"; return 5; }
        log "→ closing Steam…"
        steam -shutdown >/dev/null 2>&1 &
        for ((i = 0; i < 60; i++)); do
            [[ -n "${GAMING_DECK_STEAM_RUNNING:-}" ]] && export GAMING_DECK_STEAM_RUNNING=0   # tests: the stub is "closed" now
            steam_running || break; sleep 0.5
        done
        steam_running && { err "Steam didn't close in 30 s: close it by hand and try again"; return 4; }
        sleep 1; restart=true   # let it finish writing its files
    fi
    [[ -n "$wrap" ]] && { cmd_steamwrap "$id" "$wrap" || rc=$?; }
    [[ -n "$proton" ]] && { cmd_steamcompat "$id" "$proton" || rc=$?; }
    if $restart; then setsid -f steam >/dev/null 2>&1; log "→ Steam started again"; fi
    return "$rc"
}

cmd_steamwrap() {
    local id="$1" mode="$2" lc cur orig key
    [[ "$id" =~ ^[0-9]+$ ]] || { err "use: steamwrap <appid> on|off"; return 2; }
    steam_running && { err "close Steam first: it rewrites its config when it exits"; return 3; }
    lc="$(steam_localconfig)"; [[ -f "$lc" ]] || { err "Steam user config not found"; return 4; }
    key="steam:$id"
    cur="$(vdf_get "$lc" "$LOCALCONFIG_APPS/$id" LaunchOptions)"
    cp -f "$lc" "$lc.gaming-deck.bak"
    case "$mode" in
        on)
            if [[ "$cur" == *"gaming-deck run"* ]]; then log "✔ Already launched through Gaming Deck."; return 0; fi
            if [[ "$cur" == *[\"\'\`\;\&\|]* ]]; then
                err "these launch options use quoting/shell syntax the deck won't rewrite: $cur"
                err "set them in the profile by hand, then try again"; return 3
            fi
            # what the game used is merged into its profile (even one saved before):
            # env adds up (the profile wins), prefix/args only fill empty fields,
            # gamemode/mangohud turn on if the old line used them
            if [[ -n "$cur" ]]; then
                profile_write "$key" "$(jq -cn --argjson a "$(adopt_launch_options "$cur")" --argjson p "$(profiles_json | jq -c --arg k "$key" '.[$k] // {}')" '
                    {env: ($a.env + ($p.env // {})),
                     prefix: (if ($p.prefix // "") == "" then $a.prefix else $p.prefix end),
                     args: (if ($p.args // "") == "" then $a.args else $p.args end)}
                    + (if $a.gamemode then {gamemode:true} else {} end)
                    + (if $a.mangohud then {mangohud:true} else {} end)')"
                log "→ Existing options merged into the profile: $cur"
            fi
            profile_write "$key" "$(jq -cn --arg o "$cur" '{original_launch:$o}')"
            vdf_set "$lc" "$LOCALCONFIG_APPS/$id" "LaunchOptions=$(wrapper_line)" || { err "could not write $lc"; return 4; }
            log "✔ Steam now launches $id through Gaming Deck: $(wrapper_line)" ;;
        off)
            orig="$(profiles_json | jq -r --arg k "$key" '.[$k].original_launch // ""')"
            if [[ -n "$orig" ]]; then vdf_set "$lc" "$LOCALCONFIG_APPS/$id" "LaunchOptions=$orig"
            else vdf_del "$lc" "$LOCALCONFIG_APPS/$id" LaunchOptions; fi
            log "✔ Steam launch options of $id restored${orig:+: $orig}" ;;
        *) err "use: steamwrap <appid> on|off"; return 2 ;;
    esac
    log "  (backup of the previous file: $lc.gaming-deck.bak)"
    history_add "steam launch $mode" steam "$id" 0
}

# --- Proton version per game ------------------------------------------------------
# JSON [{name, display}] of the compatibility tools Steam can use
cmd_compattools() {
    local r d f n disp; r="$(steam_root)"
    {
        [[ -d "$r/steamapps/common/Proton - Experimental" ]] && printf '%s\n' proton_experimental "Proton Experimental"
        for f in "$r"/compatibilitytools.d/*/compatibilitytool.vdf; do
            [[ -f "$f" ]] || continue
            # internal name = first block inside "compat_tools" (lines may carry // comments)
            n="$(sed 's|//.*||' "$f" | awk '/"compat_tools"/ { f = 1; next }
                  f && /"[^"]+"/ { match($0, /"[^"]*"/); print substr($0, RSTART + 1, RLENGTH - 2); exit }')"
            disp="$(grep -oP '"display_name"\s+"\K[^"]+' "$f" | head -1)"
            [[ -n "$n" ]] && printf '%s\n' "$n" "${disp:-$n}"
        done
    } | jq -Rn '[inputs] as $l | [range(0; $l|length; 2) as $i | {name:$l[$i], display:$l[$i+1]}]'
}

# steamcompat <appid> <tool name|default>
cmd_steamcompat() {
    local id="$1" tool="$2" cfg
    [[ "$id" =~ ^[0-9]+$ && -n "$tool" ]] || { err "use: steamcompat <appid> <tool|default>"; return 2; }
    steam_running && { err "close Steam first: it rewrites its config when it exits"; return 3; }
    cfg="$(steam_root)/config/config.vdf"; [[ -f "$cfg" ]] || { err "Steam config.vdf not found"; return 4; }
    if [[ "$tool" != default ]] && ! cmd_compattools | jq -e --arg t "$tool" 'any(.[]; .name == $t)' >/dev/null; then
        err "unknown compatibility tool: $tool"; return 2
    fi
    cp -f "$cfg" "$cfg.gaming-deck.bak"
    local previous; previous="$(vdf_get "$cfg" "$COMPAT_MAPPING/$id" name)"
    if [[ "$tool" == default ]]; then
        vdf_del "$cfg" "$COMPAT_MAPPING/$id"
        log "✔ $id uses Steam's default Proton again."
    else
        vdf_set "$cfg" "$COMPAT_MAPPING/$id" "name=$tool" "config=" "priority=250" || { err "could not write config.vdf"; return 4; }
        log "✔ $id will run with $tool."
    fi
    if [[ "${previous:-default}" != "$tool" ]]; then
        hub_cli "steam:$id" runner "${previous:-default}" >/dev/null 2>&1 || true
    fi
    history_add "proton $tool" steam "$id" 0
}
