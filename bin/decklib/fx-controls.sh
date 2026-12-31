# shellcheck shell=bash
# --- saved preset links per game (e.g. a Nexus page to download and IMPORT) ----
# Keyed by Steam app id, so a link can be saved before the game is installed.
FX_LINKS="$GAMING_DIR/fx-links.json"
fx_links_json() { if [[ -s "$FX_LINKS" ]]; then cat "$FX_LINKS"; else echo '{}'; fi; }
# fx link add <key> <https url> [label] | note <key> <url> <text> | rm <key> <url> | get <key>
cmd_fx_link() {
    local sub="$1" key="$2" url="${3:-}" label="${4:-}" tmp
    [[ "$key" =~ ^steam:[0-9]+$ ]] || { err "use: fx link add|rm|get steam:<appid> …"; return 2; }
    case "$sub" in
        get) fx_links_json | jq -c --arg k "$key" '.[$k] // []' ;;
        add)
            [[ "$url" =~ ^https://[^[:space:]\"\'\`]+$ ]] || { err "a https link is needed"; return 2; }
            if [[ -z "$label" && "$url" =~ nexusmods\.com/([a-z0-9]+)/mods/([0-9]+) ]]; then label="Nexus #${BASH_REMATCH[2]}"; fi
            mkdir -p "$GAMING_DIR"; tmp="$(mktemp)"
            fx_links_json | jq --arg k "$key" --arg u "$url" --arg l "${label:-$url}" \
                '.[$k] = ((.[$k] // []) | map(select(.url != $u)) + [{url:$u, label:$l}])' > "$tmp" && replace_file "$tmp" "$FX_LINKS"; rm -f "$tmp"
            log "✔ Saved for $(game_label "$key"): ${label:-$url}" ;;
        note)
            [[ -n "$url" ]] || { err "use: fx link note <key> <url> <text>"; return 2; }
            fx_links_json | jq -e --arg k "$key" --arg u "$url" '(.[$k] // []) | any(.url == $u)' >/dev/null \
                || { err "that link isn't saved for $key"; return 2; }
            mkdir -p "$GAMING_DIR"; tmp="$(mktemp)"
            fx_links_json | jq --arg k "$key" --arg u "$url" --arg n "$label" \
                '.[$k] |= map(if .url == $u then .notes = $n else . end)' > "$tmp" && replace_file "$tmp" "$FX_LINKS"; rm -f "$tmp"
            log "✔ Notes saved." ;;
        rm)
            mkdir -p "$GAMING_DIR"; tmp="$(mktemp)"
            fx_links_json | jq --arg k "$key" --arg u "$url" '.[$k] = ((.[$k] // []) | map(select(.url != $u))) | with_entries(select(.value | length > 0))' \
                > "$tmp" && replace_file "$tmp" "$FX_LINKS"; rm -f "$tmp"
            log "✔ Removed." ;;
        *) err "use: fx link add|rm|get steam:<appid> …"; return 2 ;;
    esac
}

# fx review <key> | sfx:<preset id> — what a preset does and what may make it look worse
cmd_fx_review() {
    local w="$1" f d
    case "$w" in
        sfx:*) [[ "${w#sfx:}" =~ ^[0-9]+$ ]] || { err "bad preset id"; return 2; }
               f="$FX_CACHE/sfx-preset-${w#sfx:}.ini"
               fx_cached "sfx-preset-${w#sfx:}.ini" 2592000 "$SFX_URL/games/preset/${w#sfx:}/download/" >/dev/null
               [[ -s "$f" ]] && tr -d '\r' < "$f" | grep -E '^Techniques=' >/dev/null || { err "couldn't read that preset"; return 4; } ;;
        *)     valid_game_key "$w" || { err "use: fx review <key> | sfx:<id>"; return 2; }
               d="$(fx_key_dir "$w")"; f="$d/preset.orig.ini"; [[ -s "$f" ]] || f="$d/preset.ini"
               [[ -s "$f" ]] || { err "no imported/downloaded preset on this game"; return 3; } ;;
    esac
    fx_review "$f"
}

# fx reviews <sfx game id> — a short review of the game's most downloaded presets
# (the list shows first; each preset file is downloaded once, cached 30 days)
cmd_fx_reviews() {
    local g="$1" id r out="{}"
    [[ "$g" =~ ^[0-9]+$ ]] || { err "use: fx reviews <sfx game id>"; return 2; }
    while IFS= read -r id; do
        # no Techniques= line: SweetFX or ReShade 1/2 era, can't be applied
        r="$(cmd_fx_review "sfx:$id" 2>/dev/null)" || { out="$(jq -c --arg i "$id" '. + {($i): {verdict:"old", effects:0, flags:[]}}' <<<"$out")"; continue; }
        out="$(jq -c --arg i "$id" --argjson r "$r" '. + {($i): {verdict:$r.verdict, effects:($r.effects | length), flags:[$r.flags[] | {t, tone, why}]}}' <<<"$out")"
    done < <(cmd_fx_presets "$g" 2>/dev/null | jq -r 'sort_by(-.downloads) | .[0:10][] | .id')
    echo "$out"
}

# fx toggle <key> <effect file> on|off — switch one effect of the game's preset
# (the downloaded/imported one is kept as preset.orig.ini; applies at the next launch)
fx_reapply_without() {   # key disabled-json
    local key="$1" dis="$2" d orig prev tmp rc
    d="$(fx_key_dir "$key")"; orig="$d/preset.orig.ini"
    if [[ -s "$d/reshade.json" && -s "$d/ReShadePreset.ini" ]]; then
        local active="$d/ReShadePreset.ini"
        if [[ ! -s "$orig" ]]; then cp -- "$active" "$orig" || return 4
        else
            awk 'NR==FNR {if (/^(Techniques|TechniqueSorting)=/) a[$1]=$0; next}
                 /^(Techniques|TechniqueSorting)=/ && ($1 in a) {$0=a[$1]} {print}' FS='=' "$orig" "$active" > "$orig.new" && mv "$orig.new" "$orig" || return 4
        fi
    else [[ -s "$orig" ]] || cp -- "$d/preset.ini" "$orig"; fi
    prev="$(cat "$d/report.json")"
    tmp="$(mktemp)"
    tr -d '\r' < "$orig" | jq -Rr --argjson dis "$dis" '
        if test("^(Techniques|TechniqueSorting)=") then
            (split("=")[0]) as $k | ((. | sub("^[^=]*="; "")) | split(",") | map(select((split("@")[1] // "") as $f | ($dis | index($f)) | not)) | join(",")) as $v
            | $k + "=" + $v
        else . end' > "$tmp"
    FX_TOGGLING=1 FX_IMPORT_NAME="$(jq -r .name <<<"$prev")" cmd_fx_set "$key" "file:$tmp" >/dev/null; rc=$?
    rm -f "$tmp"
    (( rc == 0 )) || return $rc
    printf '%s\n' "$dis" > "$d/disabled.json"
    # keep where the look came from (an SFX preset stays one), and what's off
    jq -c --argjson p "$prev" --argjson dis "$dis" \
        '. + ($p | {source, name, id, url, sfxGame, archive, bundled, importedAt} | with_entries(select(.value != null))) + {disabled:$dis}' \
        "$d/report.json" > "$d/report.json.new" && mv "$d/report.json.new" "$d/report.json"
}
cmd_fx_toggle() {
    local key="$1" file="$2" st="$3" d dis
    valid_game_key "$key" && [[ "$file" =~ ^[^/]+\.fx$ && "$st" =~ ^(on|off)$ ]] || { err "use: fx toggle <key> <file.fx> on|off"; return 2; }
    d="$(fx_key_dir "$key")"
    [[ -s "$d/preset.ini" || -s "$d/preset.orig.ini" ]] || { err "only a downloaded or imported preset has effects to switch"; return 3; }
    dis="$(jq -c '.' "$d/disabled.json" 2>/dev/null || echo '[]')"
    dis="$(jq -c --arg f "$file" --arg s "$st" 'if $s == "off" then (. + [$f] | unique) else map(select(. != $f)) end' <<<"$dis")"
    fx_reapply_without "$key" "$dis" || return $?
    log "✔ ${file%.fx} $([[ "$st" == off ]] && echo off || echo on) in $(game_label "$key") — applies the next time the game starts"
}
# fx lighter <key> — switch off what the review flags (extra sharpeners, gamma tools, film effects)
cmd_fx_lighter() {
    local key="$1" d dis r
    valid_game_key "$key" || { err "use: fx lighter <key>"; return 2; }
    d="$(fx_key_dir "$key")"
    r="$(cmd_fx_review "$key")" || return $?
    dis="$(jq -c --argjson s "$(jq -c .suggestOff <<<"$r")" '. + $s | unique' "$d/disabled.json" 2>/dev/null || jq -c .suggestOff <<<"$r")"
    [[ "$dis" != "[]" ]] || { log "Nothing flagged to switch off in this preset."; return 0; }
    fx_reapply_without "$key" "$dis" || return $?
    log "✔ Lighter: $(jq -r 'map(sub("\\.fx$"; "")) | join(", ")' <<<"$dis") off in $(game_label "$key") — applies the next time the game starts"
}

cmd_fx() {
    local sub="$1"; shift 2>/dev/null
    case "$sub" in
        status)   cmd_fx_status "$@" ;;
        install)  cmd_fx_install ;;
        packages) fx_packages ;;
        package)  [[ -n "${1:-}" ]] || { err "use: fx package <idx>"; return 2; }; fx_install_pkg "$1" ;;
        search)   cmd_fx_search "$*" ;;
        presets)  cmd_fx_presets "${1:-}" ;;
        set)      FX_SFX_GAME="${3:-}" cmd_fx_set "${1:-}" "${2:-}" ;;
        importlist) cmd_fx_importlist "${1:-}" ;;
        looks)    cmd_fx_looks "${1:-}" ;;
        look)     cmd_fx_look "${1:-}" "${2:-}" "${3:-}" ;;
        addshaders) cmd_fx_addshaders "${1:-}" ;;
        link)     cmd_fx_link "$@" ;;
        import)   cmd_fx_import "${1:-}" "${2:-}" "${3:-}" ;;
        mode)     cmd_fx_mode "${1:-}" "${2:-}" "${3:-}" "${4:-}" ;;
        exes)     cmd_fx_exes "${1:-}" ;;
        key)      cmd_fx_key "${1:-}" ;;
        screenshots) local f k; for f in "$FX_PROFILES"/*/reshade.json; do
                         [[ -f "$f" ]] || continue
                         k="$(jq -r '.key // empty' "$f")"; [[ -n "$k" ]] || { k="$(basename "$(dirname "$f")")"; k="${k/_/:}"; }
                         [[ -f "$(jq -r .dir "$f")/ReShade.ini" ]] && reshade_set_shots "$k" "$(jq -r .dir "$f")/ReShade.ini" \
                             && log "→ $(game_label "$k"): screenshots to $(reshade_shots_dir "$k" | sed "s|^$HOME|~|")"
                     done ;;
        effectskey) cmd_fx_effectskey "${1:-}" ;;
        shotkey)  cmd_fx_shotkey "${1:-}" ;;
        review)   cmd_fx_review "${1:-}" ;;
        reviews)  cmd_fx_reviews "${1:-}" ;;
        toggle)   cmd_fx_toggle "${1:-}" "${2:-}" "${3:-}" ;;
        lighter)  cmd_fx_lighter "${1:-}" ;;
        scan)     if [[ "${1:-}" == --cached ]]; then
                      if [[ -s "$FX_CACHE/scan.json" ]]; then cat "$FX_CACHE/scan.json"; else echo '[]'; fi
                  else cmd_fx_scan; fi ;;
        autoinstall) cmd_fx_autoinstall "$@" ;;
        reshade)  case "${1:-}" in
                      install) cmd_reshade_install ;;
                      off)     cmd_reshade_off "${2:-}" ;;
                      *) err "use: fx reshade install | off <key>"; return 2 ;;
                  esac ;;
        *) err "use: fx status [key] | install | packages | package <idx> | search <name> | presets <id> | set <key> <look> | mode <key> reshade|vkbasalt | exes <key> | key <name> | scan | autoinstall [key…] | reshade install|off"; return 2 ;;
    esac
}
