# shellcheck shell=bash
# ReShade's screenshots (PrtSc) go to ~/Pictures/ReShade/<game>, not the game folder
reshade_shots_dir() {   # key → folder
    local name pics
    case "$1" in
        steam:*)  name="$(steam_games | awk -v i="${1#steam:}" 'NR % 5 == 1 { x = $0 } NR % 5 == 2 && x == i { print; exit }')" ;;
        umbral:*) name="$(umbral_game_name "$1")" ;;
    esac
    name="${name:-${1//:/_}}"; name="${name//\//-}"; name="${name//[:*?\"<>|]/}"
    pics="${GAMING_DECK_PICTURES:-$(xdg-user-dir PICTURES 2>/dev/null)}"; [[ -d "$pics" ]] || pics="$HOME/Pictures"
    echo "$pics/ReShade/$name"
}
reshade_set_shots() {   # key ini
    local d; d="$(reshade_shots_dir "$1")"
    mkdir -p "$d" && ini_set "$2" SCREENSHOT SavePath "$(winpath "$d")"
}

reshade_state() { local f; f="$(fx_key_dir "$1")/reshade.json"; [[ -s "$f" ]] && cat "$f"; }
# effects that didn't build the last time the game ran (its ReShade.log is rewritten at every start)
# → {at:<log time>, errors:[{file, why}]}; why = the first reason ReShade gives
reshade_log_errors() {   # key
    local st log; st="$(reshade_state "$1")" || { echo null; return; }
    log="$(jq -r .dir <<<"$st")/ReShade.log"; [[ -s "$log" ]] || { echo null; return; }
    tr -d '\r' < "$log" | awk '
        /\| ERROR \| Failed to compile / {
            f = $0; sub(/.*Failed to compile .*[\\\/]/, "", f); sub(/'"'"':?$/, "", f)
            if (!(f in seen)) { seen[f] = 1; order[++n] = f; want = f } else want = ""; next }
        /^[0-9][0-9]:[0-9][0-9]:/ { want = ""; next }
        want != "" && !(want in why) && /error/ { w = $0; sub(/^.*\([0-9]+, ?[0-9]+\): ?/, "", w); why[want] = w }
        END { for (i = 1; i <= n; i++) printf "%s\t%s\n", order[i], why[order[i]] }' \
    | jq -Rsc --argjson at "$(stat -c %Y "$log")" --arg tech "$(grep -m1 '^Techniques=' "$(fx_key_dir "$1")/ReShadePreset.ini" 2>/dev/null)" '
        ($tech | ascii_downcase) as $t
        | {at:$at, errors:[split("\n")[] | select(. != "") | split("\t")
                           | . as $r | {file:$r[0], why:($r[1] // ""), inLook:($t | contains("@" + ($r[0] | ascii_downcase)))}]}'
}

# fx reshade on <key> [exe path] [dxgi|d3d9|opengl32]
cmd_reshade_on() {
    local key="$1" exe="${2:-}" api="${3:-}" cand dir arch
    [[ "$key" == steam:* || "$key" == umbral:* ]] || { err "only Steam and Umbral games"; return 2; }
    [[ -n "$(reshade_version)" && -f "$RESHADE_BIN/d3dcompiler_47.dll.64" ]] || { cmd_reshade_install || return 4; }
    cand="$(cmd_fx_exes "$key")" || return 4
    [[ -n "$exe" ]] || exe="$(jq -r '.[0].path // empty' <<<"$cand")"
    [[ -n "$exe" ]] || { err "no game .exe found"; return 4; }
    jq -e --arg e "$exe" 'any(.[]; .path == $e)' <<<"$cand" >/dev/null || { err "not one of this game's executables: $exe"; return 2; }
    arch="$(jq -r --arg e "$exe" '.[] | select(.path == $e) | .arch' <<<"$cand")"
    [[ -n "$api" ]] || api="$(jq -r --arg e "$exe" '.[] | select(.path == $e) | .api' <<<"$cand")"
    case "$api" in
        dxgi|d3d9|opengl32) ;;
        vulkan) err "this game renders with Vulkan: ReShade's DLL can't hook it — use vkBasalt"; return 3 ;;
        gdi)    err "this is a 2D game drawn with GDI (RPG Maker): no shader tool can hook it"; return 3 ;;
        *) err "couldn't tell which graphics API the game uses: pick DXGI (DirectX 10–12), D3D9 or OPENGL"; return 3 ;;
    esac
    [[ "$arch" == 32 || "$arch" == 64 ]] || { err "unknown .exe architecture"; return 4; }
    dir="$(dirname "$exe")"
    studio_core reshade "$key" "$exe" "$api" "$arch" "$(reshade_shots_dir "$key")" \
        "$(fx_vk "$(fx_key)")" "$(fx_vk "$(fx_effects_key)")" "$(fx_vk "$(fx_shot_key)")" || return $?
    history_add "reshade on" gaming "$key $api" 0
    log "✔ ReShade on: ${exe#"$(dirname "$dir")"/} ($arch-bit, $api.dll). In game, $(fx_key) opens its menu."
}

# fx reshade off <key> — remove only what we put there
cmd_reshade_off() {
    local preserve=""
    [[ "${2:-}" == --keep-profile ]] && preserve=keep
    studio_core reshade "$1" "" "$preserve" || return $?
    log "✔ ReShade removed from the game folder."
}

# a preset's effect files, fetching the official package of each missing one
reshade_need_files() {   # preset.ini → report JSON {applied, effects, skipped}
    local techs name file pk pkgs="" used=() skipped="[]"
    techs="$(tr -d '\r' < "$1" | grep -m1 -E '^Techniques=' | cut -d= -f2-)"
    local -a t=(); IFS=',' read -ra t <<<"$techs"
    for name in "${t[@]}"; do
        [[ "$name" == *@* ]] || continue
        file="${name#*@}"; name="${name%@*}"
        if [[ -z "$(fx_find "$file")" ]]; then
            [[ -n "$pkgs" ]] || pkgs="$(fx_packages)"
            pk="$(jq -r --arg f "$file" '[.[] | select(.files | index($f)) | .idx] | first // empty' <<<"$pkgs")"
            [[ -n "$pk" ]] && fx_install_pkg "$pk" >&2 && pkgs="$(fx_packages)"
        fi
        if [[ -n "$(fx_find "$file")" ]]; then used+=("$file")
        else skipped="$(jq -c --arg n "$name" --arg f "$file" '. + [{effect:$n, file:$f, why:"shader not found in any known package"}]' <<<"$skipped")"; fi
    done
    jq -nc --argjson s "$skipped" --args '{applied:($ARGS.positional | unique | length), effects:($ARGS.positional | unique), skipped:$s, partial:[]}' "${used[@]}"
}

# built-in looks as ReShade presets (SweetFX effects from the standard packages)
reshade_builtin() {   # name out.ini
    local t
    case "$1" in
        sharpen)    t="ContrastAdaptiveSharpen@CAS.fx" ;;
        sharpen-aa) t="SMAA@SMAA.fx,ContrastAdaptiveSharpen@CAS.fx" ;;
        fxaa)       t="FXAA@FXAA.fx" ;;
        clarity)    t="LumaSharpen@LumaSharpen.fx,Vibrance@Vibrance.fx" ;;
        test)       t="Monochrome@Monochrome.fx" ;;     # black and white: the effects are obviously on
        *) return 2 ;;
    esac
    printf 'Techniques=%s\nTechniqueSorting=%s\n' "$t" "$t" > "$2"
}
