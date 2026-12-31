# shellcheck shell=bash
# turn a ReShade preset (.ini text) into a vkBasalt config; missing effect files
# are fetched from the package that lists them. Can't be carried over:
# - effects that read the depth buffer (vkBasalt has none),
# - a technique that isn't the first one of its file (vkBasalt runs only that),
# - vector values whose components differ (vkBasalt sets every component of a
#   uniform to one value) — those keep the shader's default.
fx_convert() {   # preset.ini out.conf → report JSON on stdout
    local ini="$1" out="$2" techs name file path first pk skipped="[]" partial="[]" opts="" fxlist="" n=0
    local -a t=() used=()
    techs="$(tr -d '\r' < "$ini" | grep -m1 -E '^Techniques=' | cut -d= -f2-)"
    [[ -n "$techs" ]] || { err "not a ReShade preset (no Techniques= line); it only says: $(tr -d '\r' < "$ini" | head -c 120)"; return 4; }
    local pkgs=""
    IFS=',' read -ra t <<<"$techs"
    for name in "${t[@]}"; do
        [[ "$name" == *@* ]] || continue
        file="${name#*@}"; name="${name%@*}"
        path="$(fx_find "$file")"
        if [[ -z "$path" ]]; then
            [[ -n "$pkgs" ]] || pkgs="$(fx_packages)"
            pk="$(jq -r --arg f "$file" '[.[] | select(.files | index($f)) | .idx] | first // empty' <<<"$pkgs")"
            [[ -n "$pk" ]] && fx_install_pkg "$pk" >&2 && pkgs="$(fx_packages)"
            path="$(fx_find "$file")"
        fi
        if [[ -z "$path" ]]; then
            skipped="$(jq -c --arg n "$name" --arg f "$file" '. + [{effect:$n, file:$f, why:"shader not found in any known package"}]' <<<"$skipped")"; continue
        fi
        if grep -qE 'ReShade::(GetLinearizedDepth|DepthBuffer)|GetLinearizedDepth\(|DepthBufferTex|SV_Depth' "$path"; then
            skipped="$(jq -c --arg n "$name" --arg f "$file" '. + [{effect:$n, file:$f, why:"uses the depth buffer, which vkBasalt can'\''t read"}]' <<<"$skipped")"; continue
        fi
        first="$(grep -oE '^[[:space:]]*technique[[:space:]]+[A-Za-z0-9_]+' "$path" | head -1 | awk '{ print $2 }')"
        if [[ -n "$first" && "$first" != "$name" ]]; then
            skipped="$(jq -c --arg n "$name" --arg f "$file" --arg x "$first" '. + [{effect:$n, file:$f, why:"vkBasalt only runs the first technique of \($f) (\($x))"}]' <<<"$skipped")"; continue
        fi
        n=$((n + 1)); fxlist+="${fxlist:+:}fx$n"; opts+="fx$n = \"$path\""$'\n'
        used+=("$file")
    done
    # values of the effects kept: [File.fx] sections, key=value
    local vals
    vals="$(tr -d '\r' < "$ini" | awk -v keep="$(printf '%s\n' "${used[@]}")" '
        BEGIN { n = split(keep, k, "\n"); for (i = 1; i <= n; i++) if (k[i] != "") want[k[i]] = 1 }
        /^\[/ { sec = substr($0, 2, length($0) - 2); next }
        sec != "" && (sec in want) && index($0, "=") { i = index($0, "="); print sec "\t" substr($0, 1, i - 1) "\t" substr($0, i + 1) }')"
    local sec k v seen="" first_v
    while IFS=$'\t' read -r sec k v; do
        [[ -n "$k" && "$k" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
        if [[ "$v" == *,* ]]; then
            first_v="${v%%,*}"
            if [[ -n "$(tr ',' '\n' <<<"$v" | grep -vxF -- "$first_v")" ]]; then
                partial="$(jq -c --arg f "$sec" --arg k "$k" '. + [{file:$f, value:$k}]' <<<"$partial")"; continue
            fi
            v="$first_v"
        fi
        [[ "$v" =~ ^-?[0-9]+(\.[0-9]+)?$ ]] || continue
        [[ "$seen" == *$'\n'"$k"$'\n'* ]] && continue      # one namespace for all effects: first wins
        seen+=$'\n'"$k"$'\n'
        opts+="$k = $v"$'\n'
    done <<<"$vals"
    if (( n == 0 )); then
        jq -nc --argjson s "$skipped" '{applied:0, effects:[], skipped:$s, partial:[]}'; return 5
    fi
    {
        echo "# written by Gaming Deck from a ReShade preset — edits are overwritten"
        echo "effects = $fxlist"
        echo "reshadeTexturePath = \"$FX_DIR/Textures\""
        echo "reshadeIncludePath = \"$FX_DIR/Shaders\""
        echo "depthCapture = off"
        echo "toggleKey = $(fx_key)"
        echo "enableOnLaunch = True"
        printf '%s' "$opts"
    } > "$out"
    jq -nc --argjson s "$skipped" --argjson p "$partial" --args '{applied:($ARGS.positional | length), effects:$ARGS.positional, skipped:$s, partial:$p}' "${used[@]}"
}

# built-in looks: vkBasalt's own effects, no downloads
fx_builtin() {   # name out.conf
    local body
    case "$1" in
        sharpen)    body=$'effects = cas\ncasSharpness = 0.5' ;;
        sharpen-aa) body=$'effects = smaa:cas\ncasSharpness = 0.4\nsmaaEdgeDetection = luma\nsmaaThreshold = 0.05\nsmaaMaxSearchSteps = 32\nsmaaMaxSearchStepsDiag = 16\nsmaaCornerRounding = 25' ;;
        fxaa)       body=$'effects = fxaa\nfxaaQualitySubpix = 0.75\nfxaaQualityEdgeThreshold = 0.125\nfxaaQualityEdgeThresholdMin = 0.0312' ;;
        clarity)    body=$'effects = dls\ndlsSharpness = 0.5\ndlsDenoise = 0.17' ;;
        test)       # black and white (SweetFX Monochrome, a ReShade shader): can't be missed
                    local mono; mono="$(fx_find Monochrome.fx)"
                    [[ -n "$mono" ]] || return 3
                    body="effects = monochrome"$'\n'"monochrome = \"$mono\""$'\n'"reshadeTexturePath = \"$FX_DIR/Textures\""$'\n'"reshadeIncludePath = \"$FX_DIR/Shaders\"" ;;
        *) return 2 ;;
    esac
    printf '# written by Gaming Deck (built-in look: %s)\n%s\ntoggleKey = %s\nenableOnLaunch = True\n' "$1" "$body" "$(fx_key)" > "$2"
}

# fx set <key> builtin:<name> | sfx:<preset id> | off — applied through the
# game's mode: vkBasalt (converted config) or ReShade (the preset as it is)
cmd_fx_set() {
    local key="$1" what="$2" d rep name mode
    valid_game_key "$key" && [[ "$key" != default ]] || { err "not a game key: $key"; return 2; }
    d="$(fx_key_dir "$key")"
    studio_core revision "$key" preset || return 4
    # another look: the effects switched off in the previous one don't apply

    mode="$(profile_get "$key" | jq -r '.fxMode // "vkbasalt"')"
    case "$what" in
        off)
            if [[ -n "$(reshade_state "$key")" ]]; then cmd_reshade_off "$key" --keep-profile >/dev/null || return $?; fi
            rm -f "$d/vkBasalt.conf" "$d/preset.ini" "$d/report.json"
            profile_write "$key" '{"fx":false}'
            log "✔ Visual shaders off for $(game_label "$key")."; return 0 ;;
        builtin:*)
            name="${what#builtin:}"; mkdir -p "$d"
            if [[ "$mode" == reshade ]]; then
                [[ -n "$(reshade_state "$key")" ]] || { cmd_reshade_on "$key" || return $?; }
                reshade_builtin "$name" "$d/ReShadePreset.ini.new" || { rm -f "$d/ReShadePreset.ini.new"; err "unknown built-in look: $name"; return 2; }
                rep="$(reshade_need_files "$d/ReShadePreset.ini.new")"; mv "$d/ReShadePreset.ini.new" "$d/ReShadePreset.ini"
                rep="$(jq -c --arg n "$name" '. + {source:"builtin", name:$n}' <<<"$rep")"
            else
                local brc=0; fx_builtin "$name" "$d/vkBasalt.conf.new" || brc=$?
                if (( brc )); then
                    rm -f "$d/vkBasalt.conf.new"
                    if (( brc == 3 )); then err "this look needs the shaders: FX → INSTALL"; return 3; fi
                    err "unknown built-in look: $name"; return 2
                fi
                mv "$d/vkBasalt.conf.new" "$d/vkBasalt.conf"
                rep="$(jq -nc --arg n "$name" '{source:"builtin", name:$n, applied:1, effects:[$n], skipped:[], partial:[]}')"
            fi
            rm -f "$d/preset.ini" ;;
        sfx:*|file:*)
            local id="" tmp r rc=0
            mkdir -p "$d"; tmp="$(mktemp)"
            if [[ "$what" == file:* ]]; then
                cp -- "${what#file:}" "$tmp" 2>/dev/null || { rm -f "$tmp"; err "can't read ${what#file:}"; return 4; }
            else
                id="${what#sfx:}"
                [[ "$id" =~ ^[0-9]+$ ]] || { rm -f "$tmp"; err "bad preset id"; return 2; }
                curl -fsSL --max-time 20 -A "$FX_UA" "$SFX_URL/games/preset/$id/download/" -o "$tmp" \
                    || { rm -f "$tmp"; err "couldn't download the preset"; return 4; }
            fi
            if ! tr -d '\r' < "$tmp" | grep -E '^Techniques=' >/dev/null; then
                err "not a ReShade preset (no Techniques= line); it only says: $(tr -d '\r' < "$tmp" | head -c 120)"; rm -f "$tmp"; return 4
            fi
            name="$(tr -d '\r' < "$tmp" | head -1 | sed -E 's/^-->[[:space:]]*//' | cut -c1-80)"
            [[ "$name" == Techniques=* || "$name" == \[* || "$name" == *=* ]] && name="preset $id"
            [[ -n "${FX_IMPORT_NAME:-}" ]] && name="$FX_IMPORT_NAME"
            if [[ "$mode" == reshade ]]; then
                [[ -n "$(reshade_state "$key")" ]] || { cmd_reshade_on "$key" || { rc=$?; rm -f "$tmp"; return $rc; }; }
                r="$(reshade_need_files "$tmp")"
                tr -d '\r' < "$tmp" | grep -vE '^-->' > "$d/ReShadePreset.ini.new" && mv "$d/ReShadePreset.ini.new" "$d/ReShadePreset.ini" || return 4
            else
                [[ "$(find "$FX_DIR/Shaders" -name '*.fx' 2>/dev/null | head -1)" ]] || { rm -f "$tmp"; err "install the shaders first (fx install)"; return 3; }
                r="$(fx_convert "$tmp" "$d/vkBasalt.conf.new")" || rc=$?
                if (( rc != 0 )); then
                    rm -f "$tmp" "$d/vkBasalt.conf.new"
                    if [[ -n "$r" ]]; then
                        jq -r '.skipped[] | "  ✗ \(.effect): \(.why)"' <<<"$r"
                        err "nothing in this preset works with vkBasalt"
                    fi
                    return "$rc"
                fi
                mv "$d/vkBasalt.conf.new" "$d/vkBasalt.conf"
            fi
            mv "$tmp" "$d/preset.ini"
            if [[ -n "$id" ]]; then
                # the SweetFX game it's listed under, so FX opens that list again (names can repeat: a 2014 and a 2023 game)
                local sg="${FX_SFX_GAME:-}"; [[ "$sg" =~ ^[0-9]+$ ]] || sg=""
                [[ -z "$sg" && -s "$d/report.json" ]] && sg="$(jq -r --arg id "$id" 'if .id == $id then .sfxGame // "" else "" end' "$d/report.json" 2>/dev/null)"
                # the file often has no name in it: the one it's listed with on SweetFX DB
                if [[ -n "$sg" && ( -z "$name" || "$name" == "preset $id" ) ]]; then
                    local ln; ln="$(cmd_fx_presets "$sg" 2>/dev/null | jq -r --arg id "$id" '.[] | select(.id == $id) | .name' | head -1)"
                    [[ -n "$ln" ]] && name="$ln"
                fi
                rep="$(jq -c --arg n "${name:-preset $id}" --arg id "$id" --arg url "$SFX_URL/games/preset/$id/" --arg sg "$sg" \
                       '. + {source:"sfx", name:$n, id:$id, url:$url} + (if $sg != "" then {sfxGame:$sg} else {} end)' <<<"$r")"
            else
                # where it came from: set by IMPORT; kept when the same preset is applied again
                local prev="{}"; [[ -s "$d/report.json" ]] && prev="$(jq -c 'if .source == "file" then {archive, bundled, importedAt} else {} end' "$d/report.json" 2>/dev/null || echo '{}')"
                rep="$(jq -c --arg n "${name:-imported preset}" --arg a "${FX_IMPORT_ARCHIVE:-}" --arg b "${FX_IMPORT_BUNDLED:-0}" \
                       --argjson prev "$prev" --argjson now "$(date +%s)" \
                       '. + {source:"file", name:$n}
                        + (if $a != "" then {archive:$a, bundled:($b | tonumber), importedAt:$now} else ($prev | with_entries(select(.value != null))) end)' <<<"$r")"
            fi ;;
        *) err "use: fx set <key> builtin:<sharpen|sharpen-aa|fxaa|clarity> | sfx:<preset id> | off"; return 2 ;;
    esac
    [[ -n "${FX_TOGGLING:-}" ]] || rm -f "$d/preset.orig.ini" "$d/disabled.json"
    rep="$(jq -c --arg m "$mode" '. + {mode:$m}' <<<"$rep")"
    printf '%s\n' "$rep" > "$d/report.json.new" && mv "$d/report.json.new" "$d/report.json" || return 4
    profile_write "$key" '{"fx":true,"pauseFx":false}' || return 4
    log "✔ $(jq -r '.name' <<<"$rep") → $(game_label "$key") via $mode ($(jq -r '.applied' <<<"$rep") effect(s))"
    if [[ "${GAMING_DECK_STUDIO_STAGE:-}" != 1 && ( "$key" == steam:* || "$key" == umbral:* ) ]]; then fx_ensure_wrapped "$key"; fi
    jq -r '.skipped[]? | "  ✗ \(.effect): \(.why)"' <<<"$rep"
    [[ "$(jq '.partial | length' <<<"$rep")" != 0 ]] && log "  ~ $(jq '.partial | length' <<<"$rep") colour value(s) kept at the shader's default (vkBasalt can't set vectors)"
    history_add "visual shaders" gaming "$key $(jq -r '.name' <<<"$rep") ($mode)" 0
    [[ "${GAMING_DECK_STUDIO_STAGE:-}" != 1 && ( "$what" == sfx:* || "$what" == file:* ) ]] && fx_look_keep "$key" "$rep"
    return 0
}
