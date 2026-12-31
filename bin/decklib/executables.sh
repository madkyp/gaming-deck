# shellcheck shell=bash
steam_game_dir() {   # appid → install folder
    steam_games | awk -v i="$1" 'NR % 5 == 1 { id = $0 } NR % 5 == 3 { d = $0 } NR % 5 == 0 && id == i { print $0 "/steamapps/common/" d; exit }'
}

# iosched <key> — the disk a game lives on and its I/O scheduler. IO PRIORITY
# (ionice best-effort level 0) only changes anything under BFQ: mq-deadline and
# kyber honour the class but not the level, none ignores priorities.
cmd_iosched() {
    local key="$1" dir dev disk s
    valid_game_key "$key" || { err "not a game key: $key"; return 2; }
    case "$key" in
        steam:*)  dir="$(steam_game_dir "${key#steam:}")" ;;
        umbral:*) dir="$(umbral_game_exe "$key")"; dir="${dir%/*}"
                  [[ -d "$dir" ]] || dir="$(umbral_json | jq -r --arg i "${key#umbral:}" '(.games[]? | select(.id == $i) | .prefix_id) as $p | .prefixes[]? | select(.id == $p) | .path' | head -1)" ;;
    esac
    [[ -d "$dir" ]] || { jq -nc '{disk:null, scheduler:null, levels:null}'; return 0; }
    dev="$(df --output=source "$dir" 2>/dev/null | tail -1)"
    disk="$(lsblk -sno NAME,TYPE "$dev" 2>/dev/null | awk '$2 == "disk" { gsub(/^[^[:alnum:]]+/, "", $1); print $1; exit }')"
    s="$(sed -n 's/.*\[\(.*\)\].*/\1/p' "$SYSFS/block/$disk/queue/scheduler" 2>/dev/null)"
    jq -nc --arg d "$disk" --arg s "$s" '{disk:($d | select(. != "")), scheduler:($s | select(. != "")), levels:(if $s == "" then null else $s == "bfq" end)}'
}

# fx exes <key> → the game's .exe candidates, best first, with arch and the API
# ReShade should hook (from the imports of the .exe and of the DLLs beside it)
# an Umbral game's .exe (from Umbral's config)
umbral_game_exe() { umbral_json | jq -r --arg i "${1#umbral:}" '.games[]? | select(.id == $i) | .exe // empty'; }
umbral_game_name() { umbral_json | jq -r --arg i "${1#umbral:}" '.games[]? | select(.id == $i) | .name // empty'; }
# a game key as people read it: its name (the key itself if the game is unknown)
game_label() {
    local n=""
    case "$1" in
        steam:*)  n="$(steam_games | awk -v i="${1#steam:}" 'NR % 5 == 1 { x = $0 } NR % 5 == 2 && x == i { print; exit }')" ;;
        umbral:*) n="$(umbral_game_name "$1")" ;;
    esac
    echo "${n:-$1}"
}

cmd_fx_exes() {
    local key="$1" dir main="" gname=""
    case "$key" in
        steam:*)
            dir="$(steam_game_dir "${key#steam:}")"
            gname="$(steam_games | awk -v i="${key#steam:}" 'NR % 5 == 1 { id = $0 } NR % 5 == 2 && id == i { print; exit }')" ;;
        umbral:*)
            main="$(umbral_game_exe "$key")"; [[ -f "$main" ]] || { err "this Umbral game has no .exe set"; return 4; }
            dir="$(dirname "$main")"; gname="$(umbral_game_name "$key")" ;;
        *) err "only Steam and Umbral games"; return 2 ;;
    esac
    [[ -d "$dir" ]] || { err "game folder not found"; return 4; }
    local exes=() f
    while IFS= read -r f; do exes+=("$f"); done < <(find "$dir" -maxdepth 5 -type f -iname '*.exe' -size +100k 2>/dev/null \
        | grep -viE '/(unins[^/]*|[^/]*crash[^/]*|[^/]*redist[^/]*|dxsetup|vc_?redist[^/]*|[^/]*setup[^/]*|[^/]*report[^/]*|[^/]*helper[^/]*|UnityCrashHandler[^/]*)\.exe$|/(_CommonRedist|Redist|redist|DirectX|Support)/')
    # the .exe Umbral launches counts even when it's tiny (RPG Maker's Game.exe)
    [[ -n "$main" ]] && ! printf '%s\n' "${exes[@]}" | grep -xF -- "$main" >/dev/null && exes+=("$main")
    ((${#exes[@]})) || { echo '[]'; return 0; }
    local rgss=false; compgen -G "$dir/RGSS*.dll" >/dev/null && rgss=true
    local dlls=() d
    while IFS= read -r d; do
        for f in "$d"/*.dll; do [[ -f "$f" ]] && dlls+=("$f"); done
    done < <(for f in "${exes[@]}"; do dirname "$f"; done | sort -u)
    pe_info "${exes[@]}" "${dlls[@]}" | jq -c --arg root "$dir" --arg game "$gname" --arg main "$main" --argjson rgss "$rgss" --argjson exes "$(printf '%s\n' "${exes[@]}" | jq -Rsc 'split("\n") | map(select(. != ""))')" \
        --argjson sizes "$(for f in "${exes[@]}"; do stat -c %s "$f"; done | jq -sc .)" '
        . as $pe
        | def dirof: sub("/[^/]*$"; "");
          def norm: ascii_downcase | gsub("[^a-z0-9]"; "");
          (($root | sub(".*/"; "")) | norm) as $idir | ($game | norm) as $gname |
          [range(0; $exes | length) as $i | $exes[$i] as $e
           | ([$pe | to_entries[] | select((.key | dirof) == ($e | dirof)) | .value.imports[]?] | unique) as $imp
           | {path:$e, rel:($e | ltrimstr($root + "/")), size:$sizes[$i], arch:($pe[$e].arch // 0),
              api:(if ($imp | map(select(test("^(d3d1[0-2]|d3d10_1|d3d10core|dxgi)\\.dll$"))) | length) > 0 then "dxgi"
                   elif ($imp | index("d3d9.dll")) then "d3d9"
                   elif ($imp | index("opengl32.dll")) then "opengl32"
                   elif ($imp | index("vulkan-1.dll")) then "vulkan"
                   elif $rgss then "gdi"
                   else "unknown" end)}
           | .score = (.size / 1048576
                       + (if (.rel | test("-Shipping\\.exe$"; "i")) then 1000 else 0 end)
                       + (if .api != "unknown" then 200 else 0 end)
                       - (if (.rel | test("launcher"; "i")) then 500 else 0 end)
                       - (if (.rel | test("console|editor|server|bench|config|settings|tool"; "i")) then 400 else 0 end)
                       + (if .path == $main then 5000 else 0 end)
                       + ((.rel | sub(".*/"; "") | sub("(-win64)?(-shipping)?\\.exe$"; ""; "i") | norm) as $stem
                          | if $stem != "" and (($idir | contains($stem)) or ($gname | contains($stem)) or ($stem | contains($idir))) then 300 else 0 end))]
        | sort_by(-.score)'
}

winpath() { local p="$1"; printf 'Z:%s' "${p//\//\\}"; }
# replace_file <new content> <target>: an atomic swap (a temp file beside the real target, then
# rename), so a game, Steam or Hyprland reading it never sees half a file. A symlinked target
# (dotfiles) stays a symlink and keeps its mode. /tmp is another filesystem: mv from there copies.
replace_file() {
    local src="$1" real t
    real="$(readlink -f -- "$2" 2>/dev/null)"; [[ -n "$real" ]] || real="$2"
    t="$(mktemp "$real.XXXXXX")" || return 1
    if cat -- "$src" > "$t" && { [[ ! -e "$real" ]] || chmod --reference="$real" "$t" 2>/dev/null || true; } && mv -f -- "$t" "$real"; then return 0; fi
    rm -f -- "$t"; return 1
}

# set/replace one key of an ini section in place (ReShade.ini)
ini_set() {   # file section key value
    local tmp; tmp="$(mktemp)"
    # the value goes through the environment: awk -v would eat its backslashes
    INI_S="[$2]" INI_K="$3" INI_V="$4" awk '
        BEGIN { S = ENVIRON["INI_S"]; K = ENVIRON["INI_K"]; V = ENVIRON["INI_V"]; done = 0 }
        { sub(/\r$/, "") }
        $0 == S { insec = 1; print; next }
        /^\[/ { if (insec && !done) { print K "=" V; done = 1 } insec = 0 }
        insec && index($0, K "=") == 1 { if (!done) print K "=" V; done = 1; next }
        { print }
        END { if (!done) { if (!insec) print S; print K "=" V } }' "$1" > "$tmp" && replace_file "$tmp" "$1"; rm -f "$tmp"
}

# does the game launch through the wrapper? (Steam launch options)
game_wrapped() {
    local lc; lc="$(steam_localconfig)"
    [[ -f "$lc" ]] && [[ "$(vdf_get "$lc" "$LOCALCONFIG_APPS/$1" LaunchOptions)" == *"gaming-deck run"* ]]
}
# FX only works through the wrapper: wrap the game now if Steam allows it
fx_ensure_wrapped() {
    if [[ "$1" == umbral:* ]]; then
        umbral_has_hook || log "⚠ Umbral $UMBRAL_HOOK_VERSION or newer is needed for shaders/TEMPS on its games (update Umbral)."
        return 0
    fi
    local id="${1#steam:}"
    game_wrapped "$id" && return 0
    if steam_running; then
        log "⚠ The game doesn't launch through Gaming Deck yet: close Steam and press USE IN STEAM (LIBRARY)."
    else
        cmd_steamwrap "$id" on >/dev/null && log "→ USE IN STEAM turned on (the game now launches through Gaming Deck)"
    fi
}
