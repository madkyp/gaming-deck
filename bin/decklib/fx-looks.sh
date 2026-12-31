# shellcheck shell=bash
# --- MY LOOKS: every preset applied to a game is kept, to switch back with one click ---
# <game dir>/looks/<slug>/{preset.ini, look.json}; the shaders an import brought stay in
# Shaders/imported, so a kept look works without its archive.
fx_look_slug() {   # report → a stable id for "this preset"
    jq -r 'if .source == "sfx" then "sfx-\(.id)" else "file-" + ((.name // "") + "|" + (.archive // "")) end' <<<"$1" \
        | { read -r s; if [[ "$s" == sfx-* ]]; then echo "$s"; else echo "file-$(printf '%s' "${s#file-}" | sha1sum | cut -c1-12)"; fi; }
}
fx_look_keep() {   # key report
    local key="$1" rep="$2" d slug l now; d="$(fx_key_dir "$key")"
    [[ -s "$d/preset.ini" ]] || return 0
    slug="${FX_LOOK_SLUG:-$(fx_look_slug "$rep")}"; l="$d/looks/$slug"; now="$(date +%s)"
    mkdir -p "$l" && cp -f -- "$d/preset.ini" "$l/preset.ini"
    jq -c --arg slug "$slug" --argjson now "$now" --argjson old "$(cat "$l/look.json" 2>/dev/null || echo '{}')" \
        '{slug:$slug, name, source, id, url, sfxGame, archive, effects:.applied, savedAt:($old.savedAt // $now), usedAt:$now}
         | with_entries(select(.value != null))' <<<"$rep" > "$l/look.json"
}
# fx looks <key> → [{slug, name, source, effects, usedAt, current}] (last used first)
cmd_fx_looks() {
    local key="$1" d cur=""; d="$(fx_key_dir "$key")"
    [[ -s "$d/report.json" ]] && cur="$(fx_look_slug "$(cat "$d/report.json")")"
    # the look already on (applied before this list existed) joins it
    if [[ -n "$cur" && ! -e "$d/looks/$cur" ]] && jq -e '.source == "sfx" or .source == "file"' "$d/report.json" >/dev/null 2>&1; then
        fx_look_keep "$key" "$(cat "$d/report.json")"
    fi
    if compgen -G "$d/looks/*/look.json" >/dev/null; then
        jq -sc --arg cur "$cur" 'map(. + {current:(.slug == $cur)}) | sort_by((if .current then 0 else 1 end), -.usedAt)' "$d"/looks/*/look.json
    else echo '[]'; fi
}
# fx look use|rm <key> <slug>
cmd_fx_look() {
    local sub="$1" key="$2" slug="$3" d l meta
    [[ "$slug" =~ ^(sfx|file)-[A-Za-z0-9]+$ ]] || { err "use: fx look use|rm <key> <slug>"; return 2; }
    d="$(fx_key_dir "$key")"; l="$d/looks/$slug"
    [[ -s "$l/look.json" ]] || { err "no such look for $(game_label "$key")"; return 2; }
    case "$sub" in
        rm) rm -rf -- "$l"; log "✔ Removed from your looks: $(jq -r .name "$l/look.json" 2>/dev/null || echo "$slug")" ;;
        use)
            meta="$(cat "$l/look.json")"; cp -f -- "$l/preset.ini" "$d/look.keep"
            # a SweetFX DB preset goes through its page again (its link and name stay right);
            # offline, or for an import, the kept file is enough
            if [[ "$(jq -r .source <<<"$meta")" == sfx ]] && FX_LOOK_SLUG="$slug" FX_SFX_GAME="$(jq -r '.sfxGame // ""' <<<"$meta")" \
                    cmd_fx_set "$key" "sfx:$(jq -r .id <<<"$meta")" 2>/dev/null; then :
            else
                FX_LOOK_SLUG="$slug" FX_IMPORT_NAME="$(jq -r .name <<<"$meta")" FX_IMPORT_ARCHIVE="$(jq -r '.archive // ""' <<<"$meta")" \
                    cmd_fx_set "$key" "file:$d/look.keep" || { rm -f "$d/look.keep"; return 4; }
            fi
            rm -f "$d/look.keep" ;;
        *) err "use: fx look use|rm <key> <slug>"; return 2 ;;
    esac
}

# fx mode <key> reshade [exe] [api] | vkbasalt — switch route, keep the look
cmd_fx_mode() {
    local key="$1" mode="$2" d look=""
    [[ "$key" == steam:* || "$key" == umbral:* ]] || { err "only Steam and Umbral games"; return 2; }
    d="$(fx_key_dir "$key")"
    if [[ "$mode" == vkbasalt && -s "$d/reshade.json" && -s "$d/report.json" && -s "$d/ReShadePreset.ini" ]]; then
        local check; check="$(mktemp)" || return 4
        if ! fx_convert "$d/ReShadePreset.ini" "$check" >/dev/null; then
            rm -f "$check"; err "The look cannot be converted to vkBasalt. ReShade is unchanged."; return 3
        fi
        rm -f "$check"
    fi
    if [[ "$mode" == reshade && -s "$d/reshade.json" && -s "$d/ReShadePreset.ini" ]]; then
        cmd_reshade_on "$key" "${3:-}" "${4:-}"
        return $?
    fi
    if [[ -s "$d/reshade.json" && -s "$d/ReShadePreset.ini" && -s "$d/report.json" ]]; then
        cp -f "$d/ReShadePreset.ini" "$d/preset.keep" || return 4
        look="file:$d/preset.keep"
        export FX_IMPORT_NAME; FX_IMPORT_NAME="$(jq -r .name "$d/report.json")"
    elif [[ -s "$d/report.json" ]]; then
        look="$(jq -r --arg p "$d/preset.ini" 'if .source == "sfx" then "sfx:\(.id)" elif .source == "file" then "file:\($p)" else "builtin:\(.name)" end' "$d/report.json")"
        if [[ "$look" == file:* ]]; then cp -f "$d/preset.ini" "$d/preset.keep"; look="file:$d/preset.keep"
            export FX_IMPORT_NAME; FX_IMPORT_NAME="$(jq -r .name "$d/report.json")"; fi
    fi
    case "$mode" in
        reshade)
            cmd_reshade_on "$key" "${3:-}" "${4:-}" || return $?
            rm -f "$d/vkBasalt.conf" ;;
        vkbasalt)
            if [[ -n "$(reshade_state "$key")" ]]; then cmd_reshade_off "$key" --keep-profile >/dev/null || return $?; fi
            profile_write "$key" '{"fxMode":"vkbasalt"}' ;;
        *) err "use: fx mode <key> reshade [exe] [dxgi|d3d9|opengl32] | vkbasalt"; return 2 ;;
    esac
    if [[ -n "$look" ]]; then cmd_fx_set "$key" "$look" || return $?; rm -f "$d/preset.keep"
    elif [[ "$mode" == vkbasalt ]]; then profile_write "$key" '{"fx":false}'; fi
    log "✔ $(game_label "$key") now uses $mode."
}

# Publish a Studio look only after its launch settings and Crisol profile succeeded.
cmd_studio_finish() {
    local key="$1" d rep
    valid_game_key "$key" && [[ "$key" == steam:* || "$key" == umbral:* ]] || return 2
    d="$(fx_key_dir "$key")"
    rep="$(jq -ce . "$d/report.json")" || return 4
    fx_look_keep "$key" "$rep" || return 4
    # Steam may still be open. The GUI checks the actual wrapping state separately.
    fx_ensure_wrapped "$key" || log "Use USE IN STEAM to finish setup."
}
