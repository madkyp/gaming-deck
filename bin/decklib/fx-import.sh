# shellcheck shell=bash
# --- import a preset downloaded by hand (Nexus Mods…) ----------------------------
# A .ini/.txt, or an archive (zip/7z/rar: bsdtar reads them all). Presets are
# the files with a "Techniques=" line; any shaders/textures the archive brings
# go to Shaders/imported/<name> (a file name we already have is kept, not
# replaced) and Textures. ReShade.ini, DLLs and the like are ignored: the deck
# manages those.
fx_unpack() {   # file → dir with its content (a lone preset is copied in)
    local f="$1" t; t="$(mktemp -d)"
    case "${f,,}" in
        *.ini|*.txt) cp -f -- "$f" "$t/" ;;
        *) bsdtar -xf "$f" -C "$t" 2>/dev/null || { rm -rf "$t"; return 1; } ;;
    esac
    echo "$t"
}
fx_presets_in() {   # dir → preset files (relative), best first: most techniques
    local d="$1" f
    while IFS= read -r -d '' f; do
        [[ "$(basename "${f,,}")" == reshade.ini ]] && continue
        tr -d '\r' < "$f" | grep -E '^Techniques=[^[:space:]]' >/dev/null || continue
        printf '%s\t%s\n' "$(tr -d '\r' < "$f" | grep -m1 -E '^Techniques=' | tr ',' '\n' | grep -c @)" "${f#"$d"/}"
    done < <(find "$d" -type f \( -iname '*.ini' -o -iname '*.txt' \) -print0)
}

fx_import_slug() { local s="${1##*/}"; s="${s%.*}"; s="${s//[^A-Za-z0-9._-]/_}"; printf '%s' "${s:0:60}"; }
# copy the shaders (.fx/.fxh) this install lacks and the textures from an unpacked archive
# → {"added":[names], "had":[names]}
fx_take_shaders() {   # dir archive-file
    local d="$1" sub g added=() had=()
    sub="$FX_DIR/Shaders/imported/$(fx_import_slug "$2")"
    # the layout under the archive's Shaders folder is kept: includes like
    # "Include/Lib/Common.fxh" are relative to it. An effect (.fx) this install
    # already has is skipped (two copies would clash); headers (.fxh) always come
    # along, since another pack's "Common.fxh" is a different file.
    local rel
    while IFS= read -r -d '' g; do
        rel="${g#"$d"/}"
        if [[ "${rel,,}" == */shaders/* ]]; then rel="$(sed -E 's#^(.*/)?[Ss][Hh][Aa][Dd][Ee][Rr][Ss]/##' <<<"$rel")"; else rel="${g##*/}"; fi
        if [[ "${g,,}" == *.fx ]] && [[ -n "$(fx_find "$(basename "$g")")" ]]; then
            local prior; prior="$(fx_find "$(basename "$g")")"
            if ! cmp -s "$g" "$prior"; then studio_core variant Shaders "$g" "$prior" || return 4; fi
            had+=("$(basename "$g")"); continue; fi
        [[ -e "$sub/$rel" ]] && { [[ "${g,,}" == *.fx ]] && had+=("$(basename "$g")"); continue; }
        mkdir -p "$(dirname "$sub/$rel")"; cp -n -- "$g" "$sub/$rel"
        [[ "${g,,}" == *.fx ]] && added+=("$(basename "$g")")
    done < <(find "$d" -type f \( -iname '*.fx' -o -iname '*.fxh' \) -print0)
    while IFS= read -r -d '' g; do
        mkdir -p "$FX_DIR/Textures"
        local tex="$FX_DIR/Textures/${g##*/}"
        if [[ -f "$tex" ]] && ! cmp -s "$g" "$tex"; then studio_core variant Textures "$g" "$tex" || return 4
        else cp -n -- "$g" "$FX_DIR/Textures/"; fi
    done < <(find "$d" -type f -ipath '*/textures/*' \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.dds' -o -iname '*.bmp' -o -iname '*.tga' \) -print0)
    jq -nc '{added:$ARGS.named.a | split("\n") | map(select(. != "")), had:$ARGS.named.h | split("\n") | map(select(. != ""))}' \
        --arg a "$(printf '%s\n' "${added[@]}")" --arg h "$(printf '%s\n' "${had[@]}")"
}
# fx addshaders <file> — an archive with shaders but no preset: keep the shaders it brings
cmd_fx_addshaders() {
    local f="$1" d out
    [[ -f "$f" ]] || { err "not found: $f"; return 2; }
    d="$(fx_unpack "$f")" || { err "couldn't open $(basename "$f") (zip, 7z, rar, .ini or .txt)"; return 4; }
    out="$(fx_take_shaders "$d" "$f")"; rm -rf "$d"
    printf '%s\n' "$out"
    history_add "fx shaders" gaming "$(basename "$f")" 0
}

# fx importlist <file> → [{path, effects}]
cmd_fx_importlist() {
    local f="$1" d
    [[ -f "$f" ]] || { err "not found: $f"; return 2; }
    d="$(fx_unpack "$f")" || { err "couldn't open $(basename "$f") (zip, 7z, rar, .ini or .txt)"; return 4; }
    fx_presets_in "$d" | sort -t$'\t' -k1,1nr | jq -Rsc '[split("\n")[] | select(. != "") | split("\t") | {path:.[1], effects:(.[0] | tonumber)}]'
    rm -rf "$d"
}

# fx import <key> <file> [preset path inside the archive]
cmd_fx_import() {
    local key="$1" f="$2" pick="${3:-}" d list slug sub n=0 g
    [[ "$key" == steam:* || "$key" == umbral:* ]] || { err "only Steam and Umbral games"; return 2; }
    [[ -f "$f" ]] || { err "not found: $f"; return 2; }
    d="$(fx_unpack "$f")" || { err "couldn't open $(basename "$f") (zip, 7z, rar, .ini or .txt)"; return 4; }
    list="$(fx_presets_in "$d" | sort -t$'\t' -k1,1nr | cut -f2)"
    if [[ -z "$list" ]]; then rm -rf "$d"; err "no ReShade preset (a file with Techniques=) in $(basename "$f")"; return 4; fi
    [[ -n "$pick" ]] || pick="$(head -1 <<<"$list")"
    grep -qxF -- "$pick" <<<"$list" || { rm -rf "$d"; err "not a preset in that archive: $pick"; return 2; }
    # shaders and textures it brings
    n="$(fx_take_shaders "$d" "$f" | jq -r '.added | length')"; slug="$(fx_import_slug "$f")"
    ((n)) && log "→ $n shader file(s) from the archive → Shaders/imported/$slug"
    local keep; keep="$(mktemp)"; cp -- "$d/$pick" "$keep"; rm -rf "$d"
    local label="${pick##*/}"; label="${label%.*}"
    FX_IMPORT_NAME="$label" FX_IMPORT_ARCHIVE="${f##*/}" FX_IMPORT_BUNDLED="$n" cmd_fx_set "$key" "file:$keep"; local rc=$?
    rm -f "$keep"
    return $rc
}
