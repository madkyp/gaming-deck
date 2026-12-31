# shellcheck shell=bash
# --- profile check for this PC (after moving profiles between PCs) ---------------
# Vendor-only variables (same classes as the ProtonDB suggestions) that do
# nothing on this GPU, and shaders that aren't set up on this PC yet.
env_vendor() {   # VAR → nvidia|amd|mesa|""
    case "$1" in
        __GL_*|__NV*|PROTON_ENABLE_NVAPI|DXVK_ENABLE_NVAPI|PROTON_ENABLE_NGX*|DXVK_NVAPI*|PROTON_DLSS_*) echo nvidia ;;
        RADV_*|AMD_*|ACO_*|RADEONSI*|PROTON_FSR4_*|PROTON_USE_OPTISCALER|PROTON_OPTISCALER_*) echo amd ;;
        MESA_*|ENABLE_LAYER_MESA*) echo mesa ;;
        *) echo "" ;;
    esac
}

cmd_gaudit() {
    local v; v="$(gpu_vendor)"
    local k var issues=()
    while IFS= read -r k; do
        [[ -n "$k" && "$k" != default ]] || continue
        local p; p="$(profile_get "$k")"
        while IFS= read -r var; do
            [[ -n "$var" ]] || continue
            local ven; ven="$(env_vendor "$var")"
            [[ -z "$ven" ]] && continue
            if [[ "$ven" == nvidia && "$v" != nvidia ]] || [[ "$ven" == amd && "$v" != amd ]] || [[ "$ven" == mesa && "$v" == nvidia ]]; then
                issues+=("$(jq -nc --arg k "$k" --arg var "$var" --arg ven "$ven" --arg val "$(jq -r --arg x "$var" '.env[$x]' <<<"$p")" \
                    '{key:$k, kind:"env", var:$var, value:$val, vendor:$ven, fix:"remove"}')")
            fi
        done < <(jq -r '.env | keys[]' <<<"$p")
        if [[ "$(jq -r .fx <<<"$p")" == true ]]; then
            if [[ "$(jq -r '.fxMode // "vkbasalt"' <<<"$p")" == reshade ]]; then
                local st ok=false; st="$(reshade_state "$k")"
                if [[ -n "$st" ]]; then
                    local l; l="$(jq -r '.dir + "/" + .api + ".dll"' <<<"$st")"
                    [[ -L "$l" && -e "$l" ]] && ok=true
                fi
                [[ $ok == true ]] || issues+=("$(jq -nc --arg k "$k" '{key:$k, kind:"reshade", fix:"setup"}')")
            elif [[ -z "$(pkg_ver vkbasalt)" ]]; then
                issues+=("$(jq -nc --arg k "$k" '{key:$k, kind:"vkbasalt", fix:"install"}')")
            fi
        fi
    done < <(profiles_json | jq -r 'keys[]')
    # Umbral games: the variables set on the game (Battle.net: on its prefix, which --set edits)
    local val
    while IFS=$'\x1f' read -r k var val; do
        [[ -n "$var" ]] || continue
        local ven; ven="$(env_vendor "$var")"
        [[ -z "$ven" ]] && continue
        if [[ "$ven" == nvidia && "$v" != nvidia ]] || [[ "$ven" == amd && "$v" != amd ]] || [[ "$ven" == mesa && "$v" == nvidia ]]; then
            issues+=("$(jq -nc --arg k "$k" --arg var "$var" --arg ven "$ven" --arg val "$val" \
                '{key:$k, kind:"env", var:$var, value:$val, vendor:$ven, fix:"remove", umbral:true}')")
        fi
    done < <(umbral_json | jq -r '(.prefixes // []) as $px | .games[]? | select(.hidden != true) | . as $g
        | (if .kind == "battlenet" then (($px | map(select(.id == $g.prefix_id)) | first // {}).options.env // {}) else (.options.env // {}) end)
        | to_entries[] | ["umbral:" + $g.id, .key, (.value | tostring)] | join("\u001f")' 2>/dev/null)
    # shader files a game's look needs that this PC doesn't have (looks travel in BACKUP, shaders don't)
    local rf pk pkgs=""
    for rf in "$FX_PROFILES"/*/report.json; do
        [[ -f "$rf" ]] || continue
        k="$(basename "$(dirname "$rf")")"; k="${k/_/:}"
        while IFS= read -r var; do
            [[ "$var" == *.fx && -z "$(fx_find "$var")" ]] || continue
            [[ -n "$pkgs" ]] || pkgs="$(fx_packages 2>/dev/null)"
            pk="$(jq -c --arg f "$var" '[.[] | select(.files | index($f))] | first // null | if . then {idx, name} else null end' <<<"${pkgs:-[]}")"
            issues+=("$(jq -nc --arg k "$k" --arg f "$var" --argjson p "${pk:-null}" \
                '{key:$k, kind:"shader", file:$f, pack:$p, fix:(if $p then "install" else "none" end)}')")
        done < <(jq -r '.effects[]?' "$rf")
    done
    # GameMode on in a profile but not installed here: the wrapper just skips it
    if ! gamemode_installed; then
        while IFS= read -r k; do
            [[ -n "$k" ]] && issues+=("$(jq -nc --arg k "$k" '{key:$k, kind:"gamemode", fix:"install"}')")
        done < <(profiles_json | jq -r 'to_entries[] | select(.key != "default" and .value.gamemode == true) | .key')
    fi
    printf '%s\n' "${issues[@]}" | jq -sc --arg v "$v" '{vendor:$v, issues:map(select(. != null))}'
}

# gaudit fix <key|all> — drop the other vendor's variables, set ReShade up here again
cmd_gaudit_fix() {
    local which="$1" a keys k n=0
    a="$(cmd_gaudit)"
    if [[ "$which" == all ]]; then keys="$(jq -r '[.issues[].key] | unique[]' <<<"$a")"
    else valid_game_key "$which" || { err "not a game key: $which"; return 2; }; keys="$which"; fi
    while IFS= read -r k; do
        [[ -n "$k" ]] || continue
        local drop; drop="$(jq -c --arg k "$k" '[.issues[] | select(.key == $k and .kind == "env") | .var]' <<<"$a")"
        if [[ "$drop" != "[]" && "$k" == umbral:* ]]; then
            local -a unset_args=(); mapfile -t unset_args < <(jq -r '.[] | "env." + . + "="' <<<"$drop")
            if cmd_uset "$k" "${unset_args[@]}" >/dev/null; then
                log "→ $(game_label "$k"): removed $(jq -r 'join(", ")' <<<"$drop") in Umbral (no effect on this $(jq -r .vendor <<<"$a") GPU)"; n=$((n + 1))
            else log "✗ $(game_label "$k"): Umbral couldn't remove $(jq -r 'join(", ")' <<<"$drop") (Umbral 0.12+ needed)"; fi
        elif [[ "$drop" != "[]" ]]; then
            local tmp; tmp="$(mktemp)"
            profiles_json | jq --arg k "$k" --argjson d "$drop" '.[$k].env |= (. // {} | with_entries(select(.key as $x | $d | index($x) | not)))' > "$tmp" \
                && replace_file "$tmp" "$PROFILES"; rm -f "$tmp"
            log "→ $(game_label "$k"): removed $(jq -r 'join(", ")' <<<"$drop") (no effect on this $(jq -r .vendor <<<"$a") GPU)"; n=$((n + 1))
        fi
        if jq -e --arg k "$k" 'any(.issues[]; .key == $k and .kind == "reshade")' <<<"$a" >/dev/null; then
            cmd_fx_mode "$k" reshade >/dev/null 2>&1 && log "→ $(game_label "$k"): ReShade set up on this PC" || log "✗ $(game_label "$k"): ReShade couldn't be set up here (see FX)"
            n=$((n + 1))
        fi
        local pk
        while IFS= read -r pk; do
            [[ -n "$pk" ]] || continue
            fx_install_pkg "$pk" >/dev/null 2>&1 && log "→ $(game_label "$k"): shaders installed ($pk)" || log "✗ $(game_label "$k"): couldn't install shader pack $pk"
            n=$((n + 1))
        done < <(jq -r --arg k "$k" '[.issues[] | select(.key == $k and .kind == "shader" and .pack != null) | .pack.idx] | unique[]' <<<"$a")
        jq -r --arg k "$k" '.issues[] | select(.key == $k and .kind == "shader" and .pack == null) | .file' <<<"$a" \
            | while IFS= read -r f; do log "  $(game_label "$k"): $f isn't in any known pack — import the preset's own archive again"; done
        jq -e --arg k "$k" 'any(.issues[]; .key == $k and .kind == "vkbasalt")' <<<"$a" >/dev/null \
            && log "  $(game_label "$k"): vkBasalt isn't installed here — FX → INSTALL"
    done <<<"$keys"
    if jq -e --arg w "$which" 'any(.issues[]; .kind == "gamemode" and ($w == "all" or .key == $w))' <<<"$a" >/dev/null; then
        log "→ pkexec: installing GameMode (gamemode, lib32-gamemode)"
        if pk_pacman -S --needed --noconfirm -- gamemode lib32-gamemode; then log "✔ GameMode installed"; n=$((n + 1))
        else log "✗ GameMode couldn't be installed (cancelled?)"; fi
    fi
    log "✔ $n change(s)."
}
