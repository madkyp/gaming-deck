# shellcheck shell=bash
# --- ReShade (real, DLL) under Proton -------------------------------------------
# For D3D9–12 / OpenGL games: ReShade's own DLL next to the game's .exe, named
# after the API it hooks (dxgi.dll for D3D10–12, d3d9.dll, opengl32.dll), loaded
# through WINEDLLOVERRIDES=<dll>=n,b; it then chains to Proton's DXVK/VKD3D.
# Unlike vkBasalt it runs presets as they are (depth effects included) and has
# its in-game menu (HOME). Files come from their official sources:
#  - ReShade_Setup_<v>.exe from reshade.me (a zip: ReShade64/32.dll inside),
#  - d3dcompiler_47.dll, which ReShade needs to compile shaders on D3D9–11, from
#    Mozilla's Firefox 62.0.3 installer, checked by SHA-256 (same as winetricks).
# Nothing is copied into the game folder: symlinks to ~/.local/share, removed
# on OFF; ReShade.ini is written only when the game had none.
RESHADE_URL="${GAMING_DECK_RESHADE_URL:-https://reshade.me}"
FF_D3DC_URL="${GAMING_DECK_FF_D3DC_URL:-https://download-installer.cdn.mozilla.net/pub/firefox/releases/62.0.3}"
declare -A FF_D3DC_SHA=(
    [64]=721977f36c008af2b637aedd3f1b529f3cfed6feb10f68ebe17469acb1934986
    [32]=d6edb4ff0a713f417ebd19baedfe07527c6e45e84a6c73ed8c66a33377cc0aca
)
[[ -n "${GAMING_DECK_FF_D3DC_SHA64:-}" ]] && FF_D3DC_SHA[64]="$GAMING_DECK_FF_D3DC_SHA64"
[[ -n "${GAMING_DECK_FF_D3DC_SHA32:-}" ]] && FF_D3DC_SHA[32]="$GAMING_DECK_FF_D3DC_SHA32"
RESHADE_BIN="$FX_DIR/bin"

reshade_latest() {
    fx_cached reshade-home.html 86400 "$RESHADE_URL/" \
        | grep -oE '/downloads/ReShade_Setup_[0-9][0-9.]*[0-9]\.exe' | head -1 \
        | sed -E 's|.*ReShade_Setup_([0-9.]+)\.exe|\1|'
}
reshade_version() { [[ -L "$RESHADE_BIN/current" ]] && basename "$(readlink "$RESHADE_BIN/current")"; }

# fx reshade install — ReShade (latest from reshade.me) + d3dcompiler_47 (32/64)
cmd_reshade_install() {
    local v tmp a
    v="$(reshade_latest)"; [[ -n "$v" ]] || { err "couldn't read the current ReShade version from $RESHADE_URL"; return 4; }
    mkdir -p "$RESHADE_BIN"
    if [[ ! -f "$RESHADE_BIN/ReShade-$v/ReShade64.dll" ]]; then
        log "→ ReShade $v  ($RESHADE_URL/downloads/ReShade_Setup_$v.exe)"
        tmp="$(mktemp -d)"
        curl -fsSL --max-time 120 -A "$FX_UA" "$RESHADE_URL/downloads/ReShade_Setup_$v.exe" -o "$tmp/setup.exe" \
            || { rm -rf "$tmp"; err "download failed"; return 4; }
        [[ "$(head -c 2 "$tmp/setup.exe")" == MZ ]] || { rm -rf "$tmp"; err "that isn't the ReShade installer"; return 4; }
        mkdir -p "$tmp/x"
        bsdtar -xf "$tmp/setup.exe" -C "$tmp/x" ReShade64.dll ReShade32.dll 2>/dev/null
        [[ -f "$tmp/x/ReShade64.dll" && -f "$tmp/x/ReShade32.dll" ]] || { rm -rf "$tmp"; err "ReShade64/32.dll not found in the installer"; return 4; }
        mkdir -p "$RESHADE_BIN/ReShade-$v"; mv "$tmp/x/ReShade64.dll" "$tmp/x/ReShade32.dll" "$RESHADE_BIN/ReShade-$v/"
        rm -rf "$tmp"
    fi
    ln -sfn "ReShade-$v" "$RESHADE_BIN/current"
    for a in 64 32; do
        [[ -f "$RESHADE_BIN/d3dcompiler_47.dll.$a" ]] && continue
        log "→ d3dcompiler_47.dll ($a-bit) from Mozilla's Firefox 62.0.3 installer"
        tmp="$(mktemp -d)"
        curl -fsSL --max-time 300 -A "$FX_UA" "$FF_D3DC_URL/win$a/ach/Firefox%20Setup%2062.0.3.exe" -o "$tmp/ff.exe" \
            || { rm -rf "$tmp"; err "download failed"; return 4; }
        [[ "$(sha256sum "$tmp/ff.exe" | cut -d' ' -f1)" == "${FF_D3DC_SHA[$a]}" ]] \
            || { rm -rf "$tmp"; err "Firefox installer checksum mismatch: not using it"; return 4; }
        bsdtar -xf "$tmp/ff.exe" -C "$tmp" core/d3dcompiler_47.dll 2>/dev/null \
            && mv "$tmp/core/d3dcompiler_47.dll" "$RESHADE_BIN/d3dcompiler_47.dll.$a" \
            || { rm -rf "$tmp"; err "d3dcompiler_47.dll not found in the installer"; return 4; }
        rm -rf "$tmp"
    done
    # the standard shaders too (same folders vkBasalt uses)
    local idx
    while IFS= read -r idx; do
        [[ -n "$idx" ]] && { fx_install_pkg "$idx" || return 4; }
    done < <(fx_packages | jq -r '.[] | select(.default and (.installed | not)) | .idx')
    history_add "reshade install" gaming "ReShade $v" 0
    log "✔ ReShade $v ready."
}

# PE header → {"arch":64|32, "imports":[…]} per file (Python; arch only without it)
pe_info() {
    if have python3; then
        python3 - "$@" <<'PY'
import json, mmap, struct, sys
def info(p):
    # mmap: only the pages of the headers and the import table get read
    with open(p, 'rb') as f:
        d = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
    if d[:2] != b'MZ': return None
    pe = struct.unpack_from('<I', d, 0x3C)[0]
    if d[pe:pe + 4] != b'PE\0\0': return None
    machine, nsec = struct.unpack_from('<HH', d, pe + 4)
    optsz = struct.unpack_from('<H', d, pe + 20)[0]
    opt = pe + 24
    ddir = opt + (112 if struct.unpack_from('<H', d, opt)[0] == 0x20b else 96)
    imp = struct.unpack_from('<I', d, ddir + 8)[0]
    secs = [struct.unpack_from('<IIII', d, pe + 24 + optsz + i * 40 + 8) for i in range(nsec)]
    def off(rva):
        for vsz, va, rsz, rp in secs:
            if va <= rva < va + max(vsz, rsz): return rva - va + rp
    names, o = [], (off(imp) if imp else None)
    while o is not None and o + 20 <= len(d):
        n = struct.unpack_from('<I', d, o + 12)[0]
        no = off(n) if n else None
        if no is None: break
        names.append(d[no:d.find(b'\0', no)].decode('ascii', 'replace').lower()); o += 20
    return {'arch': {0x8664: 64, 0x14c: 32}.get(machine, 0), 'imports': names}
out = {}
for p in sys.argv[1:]:
    try: out[p] = info(p)
    except Exception: out[p] = None
print(json.dumps(out))
PY
    else
        local f m o
        for f in "$@"; do
            o="$(od -An -tu4 -j60 -N4 "$f" | tr -d ' ')"
            m="$(od -An -tx2 -j$((o + 4)) -N2 "$f" | tr -d ' ')"
            jq -nc --arg f "$f" --arg m "$m" '{($f): {arch:(if $m == "8664" then 64 elif $m == "014c" then 32 else 0 end), imports:[]}}'
        done | jq -sc 'add // {}'
    fi
}
