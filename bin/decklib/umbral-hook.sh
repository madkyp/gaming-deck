# shellcheck shell=bash
# Umbral calls `gaming-deck hook umbral:<id>` before launching (Umbral ≥ 0.10.0):
# the environment the deck's features need and whether to show TEMPS
UMBRAL_HOOK_VERSION="0.10.0"
umbral_has_hook() {
    local v; v="$(pkg_ver umbral)"; v="${v%-*}"
    [[ -n "$v" ]] && [[ "$(vercmp "$v" "$UMBRAL_HOOK_VERSION" 2>/dev/null)" -ge 0 ]]
}
cmd_hook() {
    local key="$1" p env='{}' st api fxc
    valid_game_key "$key" || { err "not a game key: $key"; return 2; }
    p="$(profile_get "$key")"
    if take_minimal "$key"; then echo '{"env":{},"overlay":false,"session":false}'; return 0; fi
    local explicit once
    explicit="$(profiles_json | jq -c --arg k "$key" '(.default // {}) + (.[$k] // {})')"
    once="$(take_once "$key")"
    if [[ -n "$once" ]]; then
        p="$(once_profile "$p" "$once")" || return 4
        explicit="$(once_profile "$explicit" "$once")" || return 4
    fi
    if [[ "$p" == *'"pauseFx":true'* ]]; then p="$(jq -c '.fx=false' <<<"$p")"; fi
    if [[ -s "$BENCH_ARMED" ]]; then p="$(bench_overlay "$key" "$p" umbral)" || return 4; fi
    p="$(record_metrics "$key" "$p" umbral)"
    if [[ "$(jq -r '.fx' <<<"$p")" == true ]]; then
        if [[ "$(jq -r '.fxMode // "vkbasalt"' <<<"$p")" == reshade ]]; then
            st="$(reshade_state "$key")"
            if [[ -n "$st" ]]; then api="$(jq -r .api <<<"$st")"
                env="$(jq -nc --arg o "d3dcompiler_47=n;$api=n,b" --argjson p "$p" \
                    '{WINEDLLOVERRIDES: ([$p.env.WINEDLLOVERRIDES, $o] | map(select(. != null and . != "")) | join(";"))}')"; fi
        else
            fxc="$(fx_key_dir "$key")/vkBasalt.conf"
            [[ -s "$fxc" ]] && { mkdir -p "$STATE_DIR/logs"; env="$(jq -nc --arg c "$fxc" --arg l "$STATE_DIR/logs/vkbasalt-${key//[:\/]/_}.log" '{ENABLE_VKBASALT:"1", VKBASALT_CONFIG_FILE:$c, VKBASALT_LOG_LEVEL:"info", VKBASALT_LOG_FILE:$l}')"; }
        fi
    fi
    jq -nc --argjson profile "$p" --argjson explicit "$explicit" --argjson env "$env" --argjson overlay "$(jq '.overlay == true' <<<"$p")" \
        --argjson session "$({ [[ "$(jq -r .overlay <<<"$p")" == true ]] || [[ -n "$(sched_setting whilePlaying)" ]] || session_summary_on || playing_on quiet || playing_on lite; } && echo true || echo false)" \
        '{env:($profile.env + $env), overlay:$overlay, session:$session}
        + (if ($profile.mangohudConfig or ($explicit | has("args") or has("prefix") or has("gamemode") or has("mangohud") or has("env"))) then
           {version:2, launch:{args:$profile.args,prefix:$profile.prefix,
             gamemode:(if ($profile.mangohudConfig or ($explicit|has("gamemode"))) then $profile.gamemode else null end),
             mangohud:(if ($profile.mangohudConfig or ($explicit|has("mangohud"))) then $profile.mangohud else null end),
             benchmark:$profile.mangohudConfig}} else {} end)'
}
