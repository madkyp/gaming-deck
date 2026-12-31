# shellcheck shell=bash
# --- library -------------------------------------------------------------------
# JSON list of installed games with their profile / launch / Proton state
# a Steam game's artwork from Steam's own cache: <file> → path ("" if none). The
# images sit in librarycache/<appid>/ or a hashed subfolder of it.
steam_art() {   # appid name…
    local d; d="$(steam_root)/appcache/librarycache/$1"; shift
    [[ -d "$d" ]] || return 0
    local n f
    for n in "$@"; do
        f="$(find "$d" -maxdepth 2 -type f -name "$n" 2>/dev/null | head -1)"
        [[ -n "$f" ]] && { echo "$f"; return 0; }
    done
}

cmd_games() {
    local lc cfg id name dir size lib launch compat
    lc="$(steam_localconfig)"; cfg="$(steam_root)/config/config.vdf"
    local profs; profs="$(profiles_json)"
    steam_games | while IFS= read -r id && IFS= read -r name && IFS= read -r dir && IFS= read -r size && IFS= read -r lib; do
        launch=""; [[ -f "$lc" ]] && launch="$(vdf_get "$lc" "$LOCALCONFIG_APPS/$id" LaunchOptions)"
        compat=""; [[ -f "$cfg" ]] && compat="$(vdf_get "$cfg" "$COMPAT_MAPPING/$id" name)"
        printf '%s\n' "$id" "$name" "$dir" "$size" "$lib" "$launch" "$compat" \
            "$([[ -d "$lib/steamapps/compatdata/$id" ]] && echo 1 || echo 0)" \
            "$(steam_art "$id" library_600x900.jpg library_capsule.jpg)" "$(steam_art "$id" library_hero.jpg header.jpg library_header.jpg)" \
            "$(steam_art "$id" logo.png)"
    done | jq -Rn --argjson profs "$profs" --argjson known "$(known_games_json)" '[inputs] as $l | [range(0; $l|length; 11) as $i |
        {key:("steam:" + $l[$i]), source:"steam", id:$l[$i], name:$l[$i+1], installdir:$l[$i+2],
         size:($l[$i+3]|tonumber? // 0), library:$l[$i+4], launch:$l[$i+5],
         wrapped:($l[$i+5] | contains("gaming-deck run")), compat:$l[$i+6], prefix:($l[$i+7] == "1"),
         profile:($profs | has("steam:" + $l[$i])),
         cover:$l[$i+8], hero:$l[$i+9], logo:$l[$i+10],
         new:(($known != null) and (($known | index("steam:" + $l[$i])) == null))}]' \
    | jq -c --argjson u "$(umbral_games)" --argjson known "$(known_games_json)" --argjson own "$(covers_json)" \
            --argjson upd "$(steam_updates_json)" '
        map(if .source == "steam" and $upd[.id] then . + {update:$upd[.id]} else . end)
        + ($u | map(. as $g | $g + {profile:false, new:(($known != null) and (($known | index($g.key)) == null))}))
        # a cover the user picked wins over Steam'"'"'s and Umbral'"'"'s
        | map(if $own[.key] then . + {cover:$own[.key], ownCover:true} else . end)
        | sort_by(.name | ascii_downcase)' \
    | tee >(jq -r '.[].key' | known_games_init)
}

# --- covers the user picks (LIBRARY → a game → CHANGE COVER) ---------------------
COVERS_DIR="$GAMING_DIR/covers"
COVERS_INDEX="$COVERS_DIR/index.json"   # {key: file}: keys like umbral:battlenet:wow_x don't map back from a file name
covers_json() {   # {key: path} of the picked covers that are still there
    [[ -s "$COVERS_INDEX" ]] || { echo '{}'; return; }
    local k f out=()
    while IFS=$'\t' read -r k f; do
        [[ -f "$COVERS_DIR/$f" ]] && out+=("$(jq -nc --arg k "$k" --arg f "$COVERS_DIR/$f" '{($k): $f}')")
    done < <(jq -r 'to_entries[] | [.key, .value] | @tsv' "$COVERS_INDEX" 2>/dev/null)
    if ((${#out[@]})); then printf '%s\n' "${out[@]}" | jq -sc 'add'; else echo '{}'; fi
}
# cover set <key> <image> | clear <key>
cmd_cover() {
    local sub="$1" key="$2" f="${3:-}" mime ext name old tmp
    valid_game_key "$key" && [[ "$key" != default ]] || { err "use: cover set <key> <image> | clear <key>"; return 2; }
    mkdir -p "$COVERS_DIR"
    old="$(jq -r --arg k "$key" '.[$k] // empty' "$COVERS_INDEX" 2>/dev/null)"
    case "$sub" in
        set)
            [[ -f "$f" ]] || { err "not found: $f"; return 2; }
            mime="$(file -b --mime-type -- "$f" 2>/dev/null)"
            case "$mime" in image/png) ext=png ;; image/jpeg) ext=jpg ;; image/webp) ext=webp ;;
                *) err "not a PNG, JPEG or WebP image: $(basename "$f")"; return 2 ;; esac
            # a new name each time: the GUI caches images by path
            name="$(printf '%s' "$key" | sha1sum | cut -c1-12)-$(date +%s).$ext"
            cp -- "$f" "$COVERS_DIR/$name" || { err "couldn't copy the image"; return 4; }
            tmp="$(mktemp)"
            { cat "$COVERS_INDEX" 2>/dev/null || echo '{}'; } | jq --arg k "$key" --arg n "$name" '. + {($k): $n}' > "$tmp" \
                && replace_file "$tmp" "$COVERS_INDEX"; rm -f "$tmp"
            [[ -n "$old" && "$old" != "$name" ]] && rm -f -- "$COVERS_DIR/$old"
            log "✔ New cover for $(game_label "$key")"; history_add "cover" gaming "$key" 0 ;;
        clear)
            tmp="$(mktemp)"
            { cat "$COVERS_INDEX" 2>/dev/null || echo '{}'; } | jq --arg k "$key" 'del(.[$k])' > "$tmp" && replace_file "$tmp" "$COVERS_INDEX"; rm -f "$tmp"
            [[ -n "$old" ]] && rm -f -- "$COVERS_DIR/$old"
            log "✔ $(game_label "$key") shows its own cover again" ;;
        *) err "use: cover set <key> <image> | clear <key>"; return 2 ;;
    esac
}

# games already seen by the user (null on the very first run: nothing is "new" then)
KNOWN_GAMES="$GAMING_DIR/known-games.txt"
known_games_json() { if [[ -f "$KNOWN_GAMES" ]]; then jq -Rsc 'split("\n") | map(select(. != ""))' "$KNOWN_GAMES"; else echo null; fi; }
known_games_init() { mkdir -p "$GAMING_DIR"; [[ -f "$KNOWN_GAMES" ]] && { cat >/dev/null; return; }; cat > "$KNOWN_GAMES"; }

# gseen <key> — the user opened this game: it's no longer "new"
cmd_gseen() {
    valid_game_key "$1" || { err "not a game key: $1"; return 2; }
    mkdir -p "$GAMING_DIR"; grep -qxF "$1" "$KNOWN_GAMES" 2>/dev/null || echo "$1" >> "$KNOWN_GAMES"
}

# gtips <appid…> → {"<appid>": number of options RECOMMENDED for this PC}
cmd_gtips() {
    local id
    for id in "$@"; do
        [[ "$id" =~ ^[0-9]+$ ]] || continue
        printf '%s\n%s\n' "$id" "$(cmd_gsuggest "$id" | jq '[.suggestions[]? | select(.recommended)] | length')"
    done | jq -Rn '[inputs] as $l | [range(0; $l|length; 2) as $i | {key:$l[$i], value:($l[$i+1]|tonumber)}] | from_entries'
}
