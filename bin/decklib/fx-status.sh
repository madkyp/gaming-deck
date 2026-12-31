# shellcheck shell=bash
# --- Nexus: the game's own search page ----------------------------------------
# Nexus's public list of games (id, name, domain_name), cached a week; no API key.
NEXUS_GAMES_URL="${GAMING_DECK_NEXUS_GAMES_URL:-https://data.nexusmods.com/file/nexus-data/games.json}"
NEXUS_GAMES="$CACHE_HOME/gaming-deck/nexus-games.json"
# Steam ids whose name alone picks the wrong Nexus game
NEXUS_STEAM_DOMAINS='{"1501750":"lordsofthefallen2023"}'
nexus_games() {
    if [[ ! -s "$NEXUS_GAMES" ]] || { [[ -n "$(find "$NEXUS_GAMES" -mmin +10080 2>/dev/null)" ]] && net_retry_ok "$NEXUS_GAMES"; }; then
        local tmp; mkdir -p "${NEXUS_GAMES%/*}"; tmp="$(mktemp "$NEXUS_GAMES.XXXXXX")"
        if curl -fsSL --connect-timeout 5 --max-time 20 -A "$FX_UA" "$NEXUS_GAMES_URL" -o "$tmp" 2>/dev/null && jq -e 'type == "array"' "$tmp" >/dev/null 2>&1; then
            jq -c 'map({n:(.name | ascii_downcase | gsub("[^a-z0-9]"; "")), d:.domain_name})' "$tmp" > "$tmp.n" && mv "$tmp.n" "$NEXUS_GAMES"
            rm -f "$NEXUS_GAMES.fail"
        else net_failed "$NEXUS_GAMES"; fi
        rm -f "$tmp" "$tmp.n"
    fi
    [[ -s "$NEXUS_GAMES" ]] && cat "$NEXUS_GAMES" || echo '[]'
}
# nexus_domain <key> <name> → "eldenring" (empty when Nexus has no such game)
nexus_domain() {
    local key="$1" name="$2"
    nexus_games | jq -r --arg id "${key#steam:}" --argjson fixed "$NEXUS_STEAM_DOMAINS" --arg name "$name" '
        def norm: ascii_downcase | gsub("[™®©]"; "") | gsub("[^a-z0-9]"; "");
        . as $g
        | ($fixed[$id] // (
            [$name, ($name | gsub("\\s*[(\\[].*?[)\\]]"; "")), ($name | gsub("\\s*[(\\[].*?[)\\]]"; "") | split(":")[0])]
            | map(norm) | map(. as $c | [$g[] | select(.n == $c) | .d][0]) | map(select(. != null)) | first)) // ""'
}
# nexus_reshade_url <key> <name> → the game's Nexus search for ReShade, or a web search when Nexus doesn't have it
nexus_reshade_url() {
    local d; d="$(nexus_domain "$1" "$2")"
    if [[ -n "$d" ]]; then printf 'https://www.nexusmods.com/games/%s/search?keyword=RESHADE' "$d"
    else printf 'https://duckduckgo.com/?q=%s' "$(jq -rn --arg q "site:nexusmods.com $2 reshade preset" '$q | @uri')"; fi
}

cmd_fx_status() {
    local key="${1:-}" v64 v32 n cur="null" route="null" online="null" d rs="null" exes="[]" mode="vkbasalt" wrapped=false
    v64="$(pkg_ver vkbasalt)"; v32="$(pkg_ver lib32-vkbasalt)"
    n="$(find "$FX_DIR/Shaders" -name '*.fx' 2>/dev/null | wc -l)"
    if [[ -n "$key" ]]; then
        valid_game_key "$key" || { err "not a game key: $key"; return 2; }
        d="$(fx_key_dir "$key")"
        if [[ -s "$d/report.json" ]]; then
            cur="$(cat "$d/report.json")"
            # which shader pack each effect comes from (the folder under Shaders/)
            local e fp packs="{}"
            while IFS= read -r e; do
                [[ -n "$e" ]] || continue
                fp="$(fx_find "$e")"; fp="${fp#"$FX_DIR/Shaders/"}"
                packs="$(jq -c --arg e "$e" --arg p "$([[ "$fp" == */* ]] && echo "${fp%%/*}")" '. + {($e): $p}' <<<"$packs")"
            done < <(jq -r '.effects[]?' <<<"$cur")
            cur="$(jq -c --argjson p "$packs" --arg ini "${d/#$HOME/\~}/ReShadePreset.ini" '. + {packs:$p, presetFile:$ini}' <<<"$cur")"
            # what the preset does (the whole downloaded/imported one, switched-off effects included)
            local rv; rv="$(cmd_fx_review "$key" 2>/dev/null)" && cur="$(jq -c --argjson r "$rv" '. + {review:$r}' <<<"$cur")"
        fi
        route="$(fx_route "$key")"
        if [[ "$key" == steam:* || "$key" == umbral:* ]]; then
            if [[ "$key" == steam:* ]]; then online="$(fx_online "${key#steam:}")"
            else online="$(fx_online_by_name "$(umbral_game_name "$key")")"; fi
            exes="$(cmd_fx_exes "$key" 2>/dev/null | jq -c '.[0:6] | map({path, rel, arch, api})')"; [[ -n "$exes" ]] || exes="[]"
            rs="$(reshade_state "$key")"
            if [[ -n "$rs" ]]; then rs="$(jq -c --arg v "$(reshade_version)" '. + {installedAtVersion:.version,version:$v}' <<<"$rs")"; else rs=null; fi
            mode="$(profile_get "$key" | jq -r '.fxMode // "vkbasalt"')"
            if [[ "$key" == steam:* ]]; then wrapped="$(game_wrapped "${key#steam:}" && echo true || echo false)"
            else wrapped="$(umbral_has_hook && echo true || echo false)"; fi
        fi
    fi
    jq -nc --arg v64 "$v64" --arg v32 "$v32" --argjson n "$n" --arg vendor "$(gpu_vendor)" --arg gpu "$(gpu_name)" \
        --argjson cur "$cur" --argjson route "$route" --argjson online "$online" \
        --argjson rs "$rs" --argjson exes "$exes" --arg mode "$mode" --argjson wrapped "$wrapped" --arg wrappedKey "${key%%:*}" \
        --argjson steamRunning "$(steam_running && echo true || echo false)" --arg key "$(fx_key)" --arg ekey "$(fx_effects_key)" --arg skey "$(fx_shot_key)" \
        --arg shots "$(if [[ -n "$key" ]]; then reshade_shots_dir "$key" | sed "s|^$HOME|~|"; fi)" \
        --argjson advice "$(if [[ -n "$key" ]]; then fx_advice "$key" "$exes" "$online" "$cur"; else echo null; fi)" \
        --argjson links "$(if [[ "$key" == steam:* ]]; then fx_links_json | jq -c --arg k "$key" --arg a "$(jq -r '.archive // ""' <<<"$cur" 2>/dev/null)" '
            # a Nexus file is named <name>-<mod id>-<version>-<time>: that link is the installed preset
            (.[$k] // []) | map(. + {installed:(($a != "") and ((.url | capture("nexusmods\\.com/[^/]+/mods/(?<id>[0-9]+)")? .id) as $id
                                                   | $id != null and ($a | test("-" + $id + "-"))))})'; else echo '[]'; fi)" \
        --arg nexus "$(if [[ -n "$key" ]]; then nexus_reshade_url "$key" "$(game_label "$key")"; fi)" \
        --argjson logErr "$(if [[ -n "$key" && "$mode" == reshade ]]; then reshade_log_errors "$key"; else echo null; fi)" \
        --arg rver "$(reshade_version | sed 's/^ReShade-//')" --arg rlatest "$(reshade_latest 2>/dev/null)" \
        --arg d3dc "$([[ -f "$RESHADE_BIN/d3dcompiler_47.dll.64" && -f "$RESHADE_BIN/d3dcompiler_47.dll.32" ]] && echo 1 || echo 0)" \
        --arg chaotic "$(grep -qE '^[[:space:]]*\[chaotic-aur\]' "$PACMAN_CONF" 2>/dev/null && echo 1 || echo 0)" '{
        nexusUrl:$nexus,
        logErrors:$logErr,
        vkbasalt:($v64 != ""), vkbasalt32:($v32 != ""), version:$v64, effects:$n, shadersInstalled:($n > 0),
        chaotic:($chaotic == "1"), vendor:$vendor, gpu:$gpu, current:$cur, route:$route, online:$online,
        installCmd:(if $v64 != "" and $v32 != "" then "" else "sudo pacman -S --needed vkbasalt lib32-vkbasalt" end),
        mode:$mode, wrapped:$wrapped, steamRunning:$steamRunning, key:$key, effectsKey:$ekey, shotKey:$skey, links:$links, shotsDir:$shots,
        reshade:{version:$rver, latest:$rlatest, ready:($rver != "" and $d3dc == "1"),
                 update:($rver != "" and $rlatest != "" and $rver != $rlatest), game:$rs, exes:$exes},
        recommended:(($advice // {}).pick // "reshade"), advice:$advice,
        source:(if $wrappedKey == "umbral" then "umbral" else "steam" end)}'
}

# fx install — vkBasalt (pkexec pacman, chaotic-aur) + the default shader packages
cmd_fx_install() {
    local miss=() p
    for p in vkbasalt lib32-vkbasalt; do [[ -n "$(pkg_ver "$p")" ]] || miss+=("$p"); done
    if ((${#miss[@]})); then
        pacman -Si vkbasalt >/dev/null 2>&1 || { err "vkbasalt isn't in your repositories (it comes from chaotic-aur): enable chaotic-aur or install it from the AUR"; return 4; }
        log "→ pkexec pacman -S --needed ${miss[*]}"
        pk_pacman -S --needed --noconfirm -- "${miss[@]}" || { err "pacman failed"; return 4; }
    fi
    local idx
    while IFS= read -r idx; do
        [[ -n "$idx" ]] && { fx_install_pkg "$idx" || return 4; }
    done < <(fx_packages | jq -r '.[] | select(.default and (.installed | not)) | .idx')
    history_add "shader install" gaming "vkBasalt + standard shaders" 0
    log "✔ Visual shaders ready: pick a preset for a game."
}

# SweetFX Settings DB: games matching a name → [{title, id}]
cmd_fx_search() {
    local q="$1" out
    [[ -n "$q" ]] || { err "use: fx search <game name>"; return 2; }
    out="$(curl -fsS --max-time 15 -A "$FX_UA" -G "$SFX_URL/games/game/search/" --data-urlencode "query=$q" 2>/dev/null)" \
        || { err "SweetFX Settings DB didn't answer"; return 4; }
    jq -c '[.Games[]? | {title, id:(.url | capture("/games/game/(?<i>[0-9]+)/").i)}]' <<<"$out"
}

# presets of a SweetFX DB game → [{id, name}] (newest first, as the site lists them)
cmd_fx_presets() {
    local g="$1" html
    [[ "$g" =~ ^[0-9]+$ ]] || { err "use: fx presets <sfx game id>"; return 2; }
    html="$(fx_cached "sfx-game-$g.html" 86400 "$SFX_URL/games/game/$g/")"
    [[ -n "$html" ]] || { err "couldn't load the game's presets"; return 4; }
    fx_sfx_rows <<<"$html" | jq -c 'unique_by(.id) | sort_by(-(.id | tonumber))'
}
