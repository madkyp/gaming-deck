# shellcheck shell=bash
# --- profiles ----------------------------------------------------------------
GAMING_DIR="$STATE_DIR/gaming"
PROFILES="$GAMING_DIR/profiles.json"
DEFAULT_PROFILE='{"gamemode":true,"mangohud":false,"overlay":false,"fx":false,"fxMode":"vkbasalt","ionice":false,"nice":0,"env":{},"prefix":"","args":""}'

profiles_json() { if [[ -s "$PROFILES" ]]; then cat "$PROFILES"; else echo '{}'; fi; }

# effective profile of a game: built-in default ← user "default" ← game
profile_get() {
    profiles_json | jq -c --arg k "$1" --argjson d "$DEFAULT_PROFILE" \
        '. as $all | $d + ($all.default // {}) + ($all[$k] // {}) + {custom: ($all | has($k))}' 2>/dev/null \
        || echo "$DEFAULT_PROFILE"
}

profile_write() (   # profile_write <key> <json object to merge>; "null" deletes it
    mkdir -p "$GAMING_DIR"
    exec 9>"$PROFILES.lock" && flock -x 9 || return 1
    local key="$1" tmp; tmp="$(mktemp "$PROFILES.XXXXXX")" || return 1
    if [[ "$key" == steam:* || "$key" == umbral:* ]]; then
        local previous; previous="$(profile_get "$key")"
        if ! jq -e --argjson patch "$2" '($patch != null) and (. + $patch == .)' <<<"$previous" >/dev/null; then
            hub_cli "$key" record <<<"$previous" >/dev/null 2>&1 || true
        fi
    fi
    profiles_json | jq --arg k "$1" --argjson p "$2" \
        'if $p == null then del(.[$k]) else .[$k] = ((.[$k] // {}) + $p) end' > "$tmp" \
        && mv "$tmp" "$PROFILES" || { rm -f "$tmp"; return 1; }
)

valid_game_key() { [[ "$1" =~ ^(default|steam:[0-9]+|[a-z]+:[A-Za-z0-9._:-]+)$ ]]; }

# gprofile get <key> | set <key> FIELD=VALUE… | reset <key>
cmd_gprofile() {
    local sub="$1" key="$2"; shift 2 2>/dev/null
    valid_game_key "$key" || { err "not a game key: $key (e.g. steam:1422450 or default)"; return 2; }
    case "$sub" in
        get) profile_get "$key" ;;
        reset) profile_write "$key" null; log "✔ Profile of $(game_label "$key") reset to the default." ;;
        set)
            local patch='{}' kv f v e
            for kv in "$@"; do
                f="${kv%%=*}"; v="${kv#*=}"
                case "$f" in
                    gamemode|mangohud|overlay|ionice|metrics|pauseFx)
                        [[ "$v" == true || "$v" == false ]] || { err "$f must be true or false"; return 2; }
                        patch="$(jq -c --arg f "$f" --argjson v "$v" '.[$f] = $v' <<<"$patch")" ;;
                    nice)
                        [[ "$v" =~ ^-?[0-9]+$ ]] && (( v >= -10 && v <= 0 )) || { err "nice must be between -10 and 0"; return 2; }
                        patch="$(jq -c --argjson v "$v" '.nice = $v' <<<"$patch")" ;;
                    env)
                        # "VAR=value VAR2=value" — names checked, values without spaces
                        local obj='{}'
                        for e in $v; do
                            [[ "$e" =~ ^[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*$ ]] || { err "bad environment variable: $e"; return 2; }
                            obj="$(jq -c --arg k "${e%%=*}" --arg x "${e#*=}" '.[$k] = $x' <<<"$obj")"
                        done
                        patch="$(jq -c --argjson o "$obj" '.env = $o' <<<"$patch")" ;;
                    prefix|args|name)
                        [[ "$v" != *[\`\$\;\&\|\<\>]* && "$v" != *$'\n'* ]] || { err "shell syntax refused"; return 2; }
                        if [[ "$f" == prefix || "$f" == args ]]; then studio_core split "$v" >/dev/null || return 2; fi
                        patch="$(jq -c --arg f "$f" --arg v "$v" '.[$f] = $v' <<<"$patch")" ;;
                    *) err "unknown profile field: $f"; return 2 ;;
                esac
            done
            profile_write "$key" "$patch" || return 4
            log "✔ Profile of $(game_label "$key") saved."
            history_add "game profile" "${key%%:*}" "$key" 0 ;;
        *) err "use: gprofile get|set|reset <key> …"; return 2 ;;
    esac
}
