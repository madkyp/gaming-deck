# shellcheck shell=bash
# --- GE-Proton: offered in UPDATES when a GE build is installed ------------------
# Releases of GloriousEggroll/proton-ge-custom: <tag>-x86_64.tar.gz (older ones:
# <tag>.tar.gz) plus its .sha512sum; unpacks to one folder in Steam's
# compatibilitytools.d. Old builds stay: CLEAN → Unused Proton versions.
GE_REPO="GloriousEggroll/proton-ge-custom"

ge_installed() {   # newest GE-Proton folder name in Steam's compatibilitytools.d
    local d; for d in "$(steam_root)"/compatibilitytools.d/GE-Proton*/; do [[ -d "$d" ]] && basename "$d"; done | sort -V | tail -1
}
ge_latest_json() {   # cached 6 h
    local f="$FX_CACHE/ge-latest.json"; mkdir -p "$FX_CACHE"
    if [[ -s "$f" ]] && (( $(date +%s) - $(stat -c %Y "$f") < 21600 )); then cat "$f"; return; fi
    local j; j="$(gh_api "repos/$GE_REPO/releases/latest" 2>/dev/null)" && jq -e .tag_name <<<"$j" >/dev/null 2>&1 \
        && { printf '%s' "$j" > "$f"; printf '%s' "$j"; return; }
    [[ -s "$f" ]] && cat "$f"
}

upd_proton() {
    local cur tag
    cur="$(ge_installed)"; [[ -n "$cur" ]] || return 0      # only for people who use GE
    tag="$(ge_latest_json | jq -r '.tag_name // empty')"; [[ -n "$tag" ]] || return 0
    [[ -d "$(steam_root)/compatibilitytools.d/$tag-x86_64" || -d "$(steam_root)/compatibilitytools.d/$tag" ]] && return 0
    printf '%s\n' proton "$tag" "GE-Proton" "${cur%-x86_64}" "$tag"
}

# proton install [tag] — latest when no tag
# proton status — GE-Proton here and the latest release: {installed, latest, update}
cmd_proton_status() {
    local cur tag
    cur="$(ge_installed)"; tag="$(ge_latest_json | jq -r '.tag_name // empty')"
    # what else there is: Steam's other Protons, and a GE-Proton that only Umbral has (Steam can't use that one)
    local others umb
    others="$(cmd_compattools 2>/dev/null | jq -c '[.[] | .display // .name | select(test("GE-Proton") | not)]' 2>/dev/null)"; [[ -n "$others" ]] || others='[]'
    umb="$(find "$DATA_HOME/umbral/runners" -maxdepth 1 -type d -name 'GE-Proton*' -printf '%f\n' 2>/dev/null | sort -V | tail -1)"
    jq -nc --arg c "${cur%-x86_64}" --arg l "$tag" --argjson u "$([[ -n "$(upd_proton)" ]] && echo true || echo false)" \
        --argjson o "$others" --arg umb "$umb" \
        '{installed:(if $c == "" then null else $c end), latest:(if $l == "" then null else $l end), update:$u,
          steamOthers:$o, umbralOnly:(if $umb == "" then null else $umb end)}'
}
cmd_proton_install() {
    local tag="${1:-}" rel asset sum dir tmp top
    if [[ -n "$tag" ]]; then
        [[ "$tag" =~ ^GE-Proton[0-9A-Za-z._-]+$ ]] || { err "not a GE-Proton tag: $tag"; return 2; }
        rel="$(gh_api "repos/$GE_REPO/releases/tags/$tag")" || { err "release $tag not found"; return 4; }
    else rel="$(ge_latest_json)"; tag="$(jq -r .tag_name <<<"$rel")"; fi
    asset="$(jq -r --arg t "$tag" '.assets[] | select(.name == ($t + "-x86_64.tar.gz") or .name == ($t + ".tar.gz")) | .browser_download_url' <<<"$rel" | head -1)"
    sum="$(jq -r --arg t "$tag" '.assets[] | select(.name == ($t + "-x86_64.sha512sum") or .name == ($t + ".sha512sum")) | .browser_download_url' <<<"$rel" | head -1)"
    [[ -n "$asset" && -n "$sum" ]] || { err "no x86_64 build or checksum in $tag"; return 4; }
    dir="$(steam_root)/compatibilitytools.d"; mkdir -p "$dir"
    tmp="$(mktemp -d)"
    log "→ downloading $tag ($(jq -r --arg u "$asset" '.assets[] | select(.browser_download_url == $u) | .size' <<<"$rel" | numfmt --to=iec 2>/dev/null)B)"
    curl -fsSL --max-time 1800 -o "$tmp/${asset##*/}" "$asset" && curl -fsSL --max-time 60 -o "$tmp/sum" "$sum" \
        || { rm -rf "$tmp"; err "download failed"; return 4; }
    ( cd "$tmp" && sha512sum -c --status sum ) || { rm -rf "$tmp"; err "checksum mismatch: not installed"; return 4; }
    log "→ SHA-512 verified"
    top="$(bsdtar -tzf "$tmp/${asset##*/}" 2>/dev/null | head -1 | cut -d/ -f1)"
    [[ "$top" == GE-Proton* ]] || { rm -rf "$tmp"; err "unexpected archive layout"; return 4; }
    [[ -e "$dir/$top" ]] && { rm -rf "$tmp"; log "✔ $top is already installed."; return 0; }
    bsdtar -xzf "$tmp/${asset##*/}" -C "$dir" || { rm -rf "${dir:?}/${top:?}" "$tmp"; err "extract failed"; return 4; }
    rm -rf "$tmp"
    rm -f "$FX_CACHE/tools.json"
    history_add "proton install" steam "$top" 0
    log "✔ $top installed in ${dir/#$HOME/\~}. Restart Steam to see it; pick it per game in LIBRARY → PROTON."
    log "  Older GE builds no game uses show up in SYSTEM → CLEAN → Unused Proton versions."
}
