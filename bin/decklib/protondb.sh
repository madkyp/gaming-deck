# shellcheck shell=bash
# --- ProtonDB --------------------------------------------------------------------
# Only the public per-game summary (tier, score, report count) is used, one
# request per game, cached for a day. Launch-option advice is NOT available
# from it, so the deck never invents any: it links to the game's page.
PROTONDB_API="${GAMING_DECK_PROTONDB_API:-https://www.protondb.com/api/v1/reports/summaries}"
PROTONDB_CACHE="$CACHE_HOME/gaming-deck/protondb"

protondb_one() {
    local id="$1" f="$PROTONDB_CACHE/$1.json" data
    mkdir -p "$PROTONDB_CACHE"
    if [[ -f "$f" ]] && (( $(date +%s) - $(stat -c %Y "$f") < 86400 )); then cat "$f"; return; fi
    if data="$(curl -fsS --max-time 8 -A "gaming-deck (+https://github.com/madkyp/gaming-deck)" "$PROTONDB_API/$id.json" 2>/dev/null)" \
       && jq -e '.tier' <<<"$data" >/dev/null 2>&1; then
        printf '%s' "$data" > "$f"; printf '%s' "$data"
    elif [[ -f "$f" ]]; then cat "$f"                   # stale beats nothing
    else echo '{"tier":"unknown"}'; fi
}

# protondb <appid…> → {"<appid>": {tier, trendingTier, score, total, confidence}}
cmd_protondb() {
    local id
    for id in "$@"; do
        [[ "$id" =~ ^[0-9]+$ ]] || continue
        printf '%s\n%s\n' "$id" "$(protondb_one "$id" | jq -c .)"
    done | jq -Rn '[inputs] as $l | [range(0; $l|length; 2) as $i | {key:$l[$i], value:($l[$i+1]|fromjson)}] | from_entries'
}

# --- launch-option suggestions from ProtonDB's open data -------------------------
# ProtonDB publishes monthly dumps of every report (github.com/bdefore/protondb-data,
# ODbL). `pdbindex update` streams the newest one — never unpacked to disk, a few
# MB of RAM — into a small local index of the reports that list launch options,
# for EVERY game, so a game installed later gets suggestions without another
# download. `gsuggest` turns that into per-game statistics; nothing is applied
# automatically.
PDB_REPO_API="${GAMING_DECK_PDB_REPO_API:-https://api.github.com/repos/bdefore/protondb-data/contents/reports}"
PDB_RAW="${GAMING_DECK_PDB_RAW:-https://raw.githubusercontent.com/bdefore/protondb-data/master/reports}"
PDB_INDEX="$PROTONDB_CACHE/launch-index.jsonl"
PDB_META="$PROTONDB_CACHE/launch-index.meta"

# jq: GPU model string → "vendor:generation" (an ordinal, so "±1 generation" is
# a simple difference). GTX 16 = Turing like RTX 20; Steam Deck = RDNA2 like RX 6000.
JQ_GPU_GEN='def gpu_gen: ascii_downcase
    | if test("(rtx|gtx|gt|mx)\\s*-?\\s*[0-9]{3,4}") then
        (capture("(?:rtx|gtx|gt|mx)\\s*-?\\s*(?<n>[0-9]{3,4})").n | tonumber) as $n
        | ({"7":0,"9":1,"10":2,"16":3,"20":3,"30":4,"40":5,"50":6}[($n / 100 | floor | tostring)]) as $o
        | if $o == null then "" else "nvidia:\($o)" end
      elif test("rx\\s*[0-9]{4}") then
        ({"5":2,"6":3,"7":4,"9":5}[capture("rx\\s*(?<n>[0-9])[0-9]{3}").n]) as $o
        | if $o == null then "" else "amd:\($o)" end
      elif test("rx\\s*[0-9]{3}") then "amd:0"
      elif test("vega") then "amd:1"
      elif test("steam deck|vangogh|van gogh") then "amd:3"
      elif test("arc") then "intel:1"
      else "" end;'

# "reports_sep1_2026.tar.gz" → epoch of that date
pdb_dump_epoch() {
    local n="${1#reports_}"; n="${n%.tar.gz}"
    [[ "$n" =~ ^([a-z]+)([0-9]+)_([0-9]{4})$ ]] || { echo 0; return; }
    date -d "${BASH_REMATCH[1]} ${BASH_REMATCH[2]} ${BASH_REMATCH[3]}" +%s 2>/dev/null || echo 0
}

pdb_latest_dump() {
    local n best="" bestt=0 t
    while IFS= read -r n; do
        t="$(pdb_dump_epoch "$n")"; (( t > bestt )) && { best="$n"; bestt=$t; }
    done < <(curl -fsS --max-time 15 -H 'Accept: application/vnd.github+json' "$PDB_REPO_API" | jq -r '.[].name' 2>/dev/null)
    [[ -n "$best" ]] && echo "$best"
}

# the GPU vendor games will run on (a discrete NVIDIA/AMD card wins over Intel)
gpu_vendor() {
    [[ -n "${GAMING_DECK_GPU_VENDOR:-}" ]] && { echo "$GAMING_DECK_GPU_VENDOR"; return; }
    local v all=""
    for v in /sys/class/drm/card[0-9]*/device/vendor; do [[ -f "$v" ]] && all+=" $(cat "$v")"; done
    case "$all" in
        *0x10de*) echo nvidia ;; *0x1002*) echo amd ;; *0x8086*) echo intel ;; *) echo "" ;;
    esac
}

# name of the GPU games run on (nvidia-smi, else lspci)
gpu_name() {
    [[ -n "${GAMING_DECK_GPU_NAME:-}" ]] && { echo "$GAMING_DECK_GPU_NAME"; return; }
    have nvidia-smi && nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1 && return
    lspci -mm 2>/dev/null | grep -E '"(VGA|3D|Display)' | sed -E 's/^[^"]*"[^"]*" "([^"]*)" "([^"]*)".*/\1 \2/' \
        | sort -r | head -1
}
# focused monitor resolution "WxH" (Hyprland), empty if unknown
screen_res() {
    [[ -n "${GAMING_DECK_SCREEN+set}" ]] && { echo "$GAMING_DECK_SCREEN"; return; }   # set, even empty = override
    have hyprctl && hyprctl monitors -j 2>/dev/null | jq -r 'map(select(.focused)) | first // empty | "\(.width)x\(.height)"'
}

# focused monitor refresh rate (rounded Hz), empty if unknown
screen_hz() {
    [[ -n "${GAMING_DECK_SCREEN_HZ+set}" ]] && { echo "$GAMING_DECK_SCREEN_HZ"; return; }
    have hyprctl && hyprctl monitors -j 2>/dev/null | jq -r 'map(select(.focused)) | first // empty | .refreshRate | round'
}

cmd_pdbindex() {
    case "${1:-status}" in
        update)
            local dump url tmp n
            dump="${GAMING_DECK_PDB_DUMP:-$(pdb_latest_dump)}"
            [[ -n "$dump" ]] || { err "could not list ProtonDB's data dumps on GitHub"; return 4; }
            if [[ -f "$PDB_META" && "$(sed -n 's/^DUMP=//p' "$PDB_META")" == "$dump" && "$2" != --force ]]; then
                log "✔ The index is already built from $dump."; return 0
            fi
            mkdir -p "$PROTONDB_CACHE"; tmp="$PDB_INDEX.tmp"
            url="$PDB_RAW/$dump"
            log "→ Downloading and indexing $dump (about 70 MB, ~1 min)…"
            # stream: download → gunzip/untar → one report at a time
            if ! curl -fsSL --max-time 900 "$url" | tar xzO | jq -cn --stream "$JQ_GPU_GEN"'
                    fromstream(1 | truncate_stream(inputs))
                    | select((.responses.launchOptions? // "") | length > 0)
                    | [(.app.steam.appId // ""), (.timestamp // 0), (.responses.verdict // ""),
                       ((.systemInfo.gpu // "") | ascii_downcase
                        | if test("nvidia|geforce|rtx|gtx|quadro") then "nvidia"
                          elif test("amd|radeon|\\brx ") then "amd" elif test("intel") then "intel" else "" end),
                       .responses.launchOptions, ((.systemInfo.gpu // "") | gpu_gen)]' > "$tmp"; then
                rm -f "$tmp"; err "download or indexing failed"; return 4
            fi
            n="$(wc -l < "$tmp")"
            (( n > 0 )) || { rm -f "$tmp"; err "the dump had no usable reports"; return 4; }
            mv -f "$tmp" "$PDB_INDEX"
            printf 'DUMP=%s\nDATE=%s\nBUILT=%s\nREPORTS=%s\nGAMES=%s\n' "$dump" "$(pdb_dump_epoch "$dump")" \
                "$(date +%s)" "$n" "$(cut -d'"' -f2 "$PDB_INDEX" | sort -u | wc -l)" > "$PDB_META"
            log "✔ Indexed $n reports with launch options ($(sed -n 's/^GAMES=//p' "$PDB_META") games). Data: ProtonDB, ODbL."
            history_add "protondb data" steam "$dump" 0 ;;
        status)
            if [[ -f "$PDB_META" && -s "$PDB_INDEX" ]]; then
                jq -n --arg d "$(sed -n 's/^DUMP=//p' "$PDB_META")" --argjson t "$(sed -n 's/^DATE=//p' "$PDB_META")" \
                      --argjson r "$(sed -n 's/^REPORTS=//p' "$PDB_META")" --argjson g "$(sed -n 's/^GAMES=//p' "$PDB_META")" \
                      --argjson now "$(date +%s)" \
                    '{present:true, dump:$d, date:($t | strftime("%Y-%m-%d")), reports:$r, games:$g,
                      stale:(($now - $t) > 35 * 86400)}'
            else echo '{"present":false}'; fi ;;
        *) err "use: pdbindex update [--force] | status"; return 2 ;;
    esac
}

# gsuggest <appid> — what players who say the game works put in their launch options
# what each suggested option does, for the hover text (the name before "="; _kind = fallback)
SUG_WHAT="$(cat <<'EOF'
{
  "PROTON_FSR4_UPGRADE": "Replaces the game's FSR 3.1 with FSR 4 (much sharper upscaling). Needs a Radeon RX 9000 (RDNA 4) and a Proton that supports it (GE, CachyOS).",
  "PROTON_FSR4_RDNA3_UPGRADE": "FSR 4 on a Radeon RX 7000 (RDNA 3) through a slower emulated path. Not needed on an RX 9000.",
  "PROTON_ENABLE_WAYLAND": "Runs the game as a native Wayland window instead of through XWayland: can lower latency and fix scaling; some games, overlays or launchers don't like it.",
  "PROTON_ENABLE_HDR": "Lets the game output HDR. Needs an HDR monitor and Wayland (PROTON_ENABLE_WAYLAND) or gamescope.",
  "DXVK_HDR": "Lets DirectX games running through DXVK see HDR. Needs an HDR monitor and Wayland or gamescope.",
  "ENABLE_HDR_WSI": "Turns on the Vulkan HDR layer (vk-hdr-layer) so HDR works on a Wayland desktop without gamescope.",
  "WINEDLLOVERRIDES": "Which DLLs Wine takes from the game folder instead of its own. dwmapi=n,b loads UE4SS (the Unreal mod loader), which comes as a dwmapi.dll beside the game.",
  "SDL_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT": "The game (through Wine/SDL) only sees Steam's virtual controller, the one Steam Input drives, and ignores the pad's own device: no double or mixed-up controller (e.g. a DualSense with mods).",
  "SteamDeck": "Makes the game believe it runs on a Steam Deck: some games then pick Deck settings, a controller layout or skip their launcher.",
  "MANGOHUD": "Shows the MangoHud overlay (FPS, frame time, temperatures) in the game.",
  "PROTON_USE_NTSYNC": "Uses the kernel's NTSYNC driver for Windows-style synchronisation: smoother frame times in some games. Needs a kernel with /dev/ntsync.",
  "PROTON_NO_ESYNC": "Turns esync off: a fallback for games that hang or crash with it.",
  "PROTON_NO_FSYNC": "Turns fsync off: a fallback for games that hang or crash with it.",
  "PROTON_USE_SDL": "Proton reads controllers through SDL instead of its own code: fixes some controllers that aren't detected or are mapped wrong.",
  "PROTON_USE_WINED3D": "Draws DirectX through OpenGL (WineD3D) instead of Vulkan: a fallback for old games with graphics glitches; usually slower.",
  "STAGING_SHARED_MEMORY": "A Wine-staging memory option that lowers CPU overhead in some games.",
  "STAGING_WRITE_COPY": "A Wine-staging memory option some games or anti-cheats need to start.",
  "VKD3D_CONFIG": "Options for VKD3D-Proton (DirectX 12 → Vulkan), e.g. dxr to turn ray tracing on.",
  "VKD3D_FEATURE_LEVEL": "Which DirectX 12 feature level is reported to the game: for games that refuse to start without a newer one.",
  "VKD3D_SHADER_MODEL": "Which DirectX 12 shader model is reported to the game: for games that check for a newer one.",
  "WINE_CPU_TOPOLOGY": "How many CPU cores the game sees: fixes games that stutter or crash with many cores.",
  "RADV_PERFTEST": "Experimental options of the AMD Vulkan driver (RADV): can help a game or make it worse.",
  "__GL_SHADER_DISK_CACHE_SIZE": "Size of the NVIDIA shader cache: a bigger one means less stutter from recompiling shaders.",
  "DXVK_ASYNC": "Compiles shaders in the background (older DXVK forks only): less stutter, possible brief glitches.",
  "gamemoderun": "GameMode: raises CPU priority and switches to the performance governor while you play.",
  "mangohud": "Shows the MangoHud overlay (FPS, frame time, temperatures) in the game.",
  "game-performance": "CachyOS script: switches the power profile to performance while the game runs.",
  "gamescope": "Valve's compositor around the game: fixed resolution, upscaling, FPS limit or HDR; adds a little latency.",
  "taskset": "Pins the game to some CPU cores only: for games that run badly on many cores.",
  "env": "Only sets variables before the game starts (the variables are the useful part).",
  "er-patcher": "Elden Ring tool (installed separately) that removes the 60 FPS cap and adds ultrawide and camera options.",
  "python": "Starts a Python script before the game (e.g. a game patcher): only useful if you have that script.",
  "-dx12": "Makes the game use DirectX 12.",
  "-dx11": "Makes the game use DirectX 11: sometimes more stable or faster under Proton.",
  "-devmode": "The game's developer mode (in Kingdom Come: the developer console).",
  "-skipintro": "Skips the intro videos.",
  "_env": "An environment variable for Proton, the driver or the game.",
  "_arg": "A launch option passed to the game itself: what it does depends on the game.",
  "_wrapper": "A program that starts the game (a launcher, tool or script)."
}
EOF
)"
cmd_gsuggest() {
    local id="$1" vendor since
    [[ "$id" =~ ^[0-9]+$ ]] || { err "use: gsuggest <appid>"; return 2; }
    [[ -s "$PDB_INDEX" ]] || { echo '{"index":false}' | sug_add_deck "$id"; return 0; }
    local gen cores res
    vendor="$(gpu_vendor)"; since=$(( $(date +%s) - 3 * 365 * 86400 ))
    local gname; gname="$(gpu_name)"
    gen="$(jq -Rr "$JQ_GPU_GEN"' gpu_gen' <<<"$gname")"
    cores="$(nproc 2>/dev/null || echo 0)"; res="$(screen_res)"; local hz; hz="$(screen_hz)"
    grep -F "[\"$id\"," "$PDB_INDEX" | jq -sc --arg v "$vendor" --argjson since "$since" --argjson what "$SUG_WHAT" \
        --arg gen "$gen" --arg gname "$gname" --argjson cores "${cores:-0}" --arg res "$res" --arg hz "$hz" '
        # hardware-dependent values are grouped and rewritten for this PC
        def adapt:
            ($res | split("x")) as $wh |
            if test("^-(threads|numthreads) [0-9]+$") then
                (if $cores > 0 then {key:"-threads #", token:("-" + (capture("^-(?<f>[a-z]+)").f) + " \($cores)"), adapted:true} else null end)
            elif test("^-(w|width|screen-width) [0-9]+$") then
                (if ($wh | length) == 2 then {key:"-w #", token:((split(" ")[0]) + " " + $wh[0]), adapted:true} else null end)
            elif test("^-(h|height|screen-height) [0-9]+$") then
                (if ($wh | length) == 2 then {key:"-h #", token:((split(" ")[0]) + " " + $wh[1]), adapted:true} else null end)
            elif test("^[-+](fps_max|fpsmax|maxfps|fps-max) [0-9]+$") then
                (if $hz != "" then {key:((split(" ")[0]) + " #"), token:((split(" ")[0]) + " " + $hz), adapted:true}
                 else {key:((split(" ")[0]) + " #"), token:., adapted:false} end)
            elif test("^[-+][A-Za-z0-9_]+ [0-9.]+$") then
                # same option, different numbers: grouped, the most common value is shown
                {key:((split(" ")[0]) + " #"), token:., adapted:false}
            else {key:., token:., adapted:false} end;
        # "RTX 20 / GTX 16 ±1" style label of the generations counted as similar
        def gen_label:
            if . == "" then "" else
            (split(":")[0]) as $vd | (split(":")[1] | tonumber) as $o
            | ({nvidia:["GTX 700","GTX 900","GTX 10","RTX 20 / GTX 16","RTX 30","RTX 40","RTX 50"],
                amd:["RX 400/500","Vega","RX 5000","RX 6000","RX 7000","RX 9000"], intel:["","Arc"]}[$vd] // []) as $names
            | [range([$o - 1, 0] | max; [$o + 2, ($names | length)] | min) | $names[.]] | map(select(. != "")) | join(", ")
            end;
        def similar($g): ($gen != "" and $g != null and $g != "")
            and (($g | split(":")[0]) == ($gen | split(":")[0]))
            and ((($g | split(":")[1] | tonumber) - ($gen | split(":")[1] | tonumber)) | fabs <= 1);
        def vendor_of: if test("^(RADV_|AMD_|ACO_|RADEONSI|ENABLE_LAYER_MESA|MESA_)") then "amd"
                       elif test("^(__GL_|__NV|PROTON_ENABLE_NVAPI|DXVK_ENABLE_NVAPI|PROTON_ENABLE_NGX|DXVK_NVAPI)") then "nvidia"
                       else null end;
        # one report → unique suggestion tokens: env VAR=value, wrapper, argument (+cvar value / -flag value)
        def tokens:
            [scan("(?:[^\\s\"]+|\"[^\"]*\")+")] as $t
            | ($t | index("%command%")) as $c
            | (if $c == null then [] else $t[:$c] end) as $pre
            | (if $c == null then $t else $t[$c+1:] end) as $post
            | ([$pre[] | select(test("^[A-Za-z_][A-Za-z0-9_]*="))
                 | gsub("\""; "") | {token:., kind:"env", vendor:(vendor_of)}]
               + [$pre[] | select(test("^[a-z][a-z0-9_.-]*$") and (test("^[0-9.]+$") | not))
                 | {token:., kind:"wrapper", vendor:null}]
               + [foreach range(0; $post | length) as $i ({skip:false, out:null};
                     if .skip then {skip:false, out:null}
                     else ($post[$i]) as $a | ($post[$i+1] // null) as $b
                        | if ($a | test("^[-+]")) then
                            (if $b != null and ($b | test("^[-+]") | not) then {skip:true, out:($a + " " + $b)}
                             else {skip:false, out:$a} end)
                          else {skip:false, out:null} end
                     end; .out) | select(. != null) | {token:., kind:"arg", vendor:null}])
            | map(select(.token | test("[/~$`;|&<>]") | not))
            | map(. as $x | ($x.token | adapt) as $a | select($a != null) | $x + $a)
            | unique_by(.key);
        map(select(.[2] == "yes")) as $works
        | ($works | map(select(.[1] >= $since))) as $recent
        | (if ($recent | length) >= 8 then {r:$recent, window:"3y"} else {r:$works, window:"all"} end) as $w
        | ($w.r | length) as $n
        | ($w.r | map(select(.[3] == $v)) | length) as $nv
        | ($w.r | map(select(similar(.[5]))) | length) as $ns
        | [$w.r[] | .[3] as $gpu | .[5] as $g | (.[4] | tokens[]) | . + {gpu:$gpu, sim:similar($g)}]
        | group_by(.key)
        | map({token:(group_by(.token) | max_by(length) | .[0].token), key:.[0].key, adapted:.[0].adapted,
               kind:.[0].kind, vendor:.[0].vendor, count:length,
               share:((length * 100 / ([$n,1]|max)) | floor),
               vcount:(map(select(.gpu == $v)) | length), scount:(map(select(.sim)) | length)}
              | .vshare = (if $nv > 0 then (.vcount * 100 / $nv | floor) else null end)
              | .sshare = (if $ns >= 5 then (.scount * 100 / $ns | floor) else null end))
        # judged within the players whose hardware is closest to this PC:
        # same GPU generation (±1) when there are enough of them, else same vendor
        | map(. + (if .sshare != null then {basis:"similar", pct:.sshare, n:.scount}
                   elif .vshare != null then {basis:"vendor", pct:.vshare, n:.vcount}
                   else {basis:"all", pct:.share, n:.count} end))
        | map(select(.count >= 2 and .pct >= 5))
        | map(. + {foryou:(.vendor == null or .vendor == $v)})
        # env vars: share of those players who do not set the variable at all
        # (i.e. keep the default) — "not setting it" is a choice too
        | map(if .kind == "env" then
                (.token | split("=")[0]) as $var
                | ((if .basis == "similar" then [$w.r[] | select(similar(.[5]))]
                    elif .basis == "vendor" then [$w.r[] | select(.[3] == $v)] else $w.r end)) as $c
                | . + {var:$var, unset:(([$c[] | select(.[4] | test("(^|\\s)" + $var + "=") | not)] | length) * 100 / ([$c | length, 1] | max) | floor)}
              else . end)
        # RECOMMENDED: ≥ 20 % of those players use it (at least 5 reports); an env var
        # must also be set by more players than leave it at its default
        | map(. + {recommended:(.foryou and .pct >= 20 and .n >= 5 and (.kind != "env" or .pct > .unset))})
        | sort_by(-(if .foryou then 1 else 0 end), -(if .recommended then 1 else 0 end), -.pct, -.count)
        | {index:true, vendor:$v, gpuGen:$gen, gpuName:$gname, similarLabel:($gen | gen_label),
           cores:$cores, screen:$res, window:$w.window,
           reports:$n, vendorReports:$nv, similarReports:(if $ns >= 5 then $ns else 0 end),
           suggestions:(.[:16] | map(. + {what:($what[.token | split("=")[0]] // $what["_" + .kind] // "")}))}' \
        | sug_mark_installed | sug_add_deck "$id"
}
# Gaming Deck's own suggestions, first and ★, for what this PC's setup needs (not from ProtonDB)
sug_add_deck() {   # appid; ProtonDB suggestions JSON on stdin
    local j tips="[]" m="" up; j="$(cat)"
    have "$CRISOL" && m="$(cmd_mods "steam:$1" 2>/dev/null)"
    # FSR 4: the game ships FSR 3.1 (DX12) and this Radeon can run FSR 4 — the same rules as UPSCALE.
    # When only the Proton is missing, the tip says to pick one that can.
    up="$(cmd_upscale "steam:$1" 2>/dev/null)"
    if jq -e '.ships.fsr31dx12 == true and .gpu.vendor == "amd" and (.gpu.gen == "amd:5" or .gpu.gen == "amd:4")
              and ((.options[] | select(.id == "fsr4") | .why) as $w | $w == null or ($w | test("Proton can")))' <<<"$up" >/dev/null 2>&1; then
        tips="$(jq -c --argjson up "$up" --argjson what "$SUG_WHAT" '
            ($up.options[] | select(.id == "fsr4")) as $o
            | ($o.var // "PROTON_FSR4_UPGRADE") as $var
            | . + [{token:($var + "=1"), key:($var + "=1"), var:$var, kind:"env", deck:true, foryou:true, recommended:true,
                    what:($what[$var] // $what["PROTON_FSR4_UPGRADE"]),
                    why:"This game ships FSR 3.1 and your Radeon runs FSR 4"}
                   + (if $o.why != null then {needs:"First pick Proton-CachyOS (or GE-Proton) in PROTON: Steam'"'"'s default can'"'"'t"} else {} end)]' <<<"$tips")"
    fi
    # UE4SS (Unreal mod loader) comes as dwmapi.dll in the game folder: Wine needs telling to use it
    if [[ "$(jq -r '.loader.name // ""' <<<"${m:-{\}}" 2>/dev/null)" == UE4SS ]]; then
        tips="$(jq -c --argjson what "$SUG_WHAT" '. + [{token:"WINEDLLOVERRIDES=dwmapi=n,b", key:"WINEDLLOVERRIDES=dwmapi=n,b", var:"WINEDLLOVERRIDES",
            kind:"env", deck:true, foryou:true, recommended:true, what:$what["WINEDLLOVERRIDES"],
            why:"Its mod loader in Crisol is UE4SS, which loads through dwmapi.dll"}]' <<<"$tips")"
    fi
    # mods in Crisol: a game started through a mod loader can see the controller twice (raw + Steam's)
    if [[ "$(jq -r '.mods // 0' <<<"${m:-{\}}" 2>/dev/null)" -gt 0 ]]; then
        tips="$(jq -c --argjson what "$SUG_WHAT" '. + [{token:"SDL_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT=0x28DE/0x0000",
            key:"SDL_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT=0x28DE/0x0000", var:"SDL_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT",
            kind:"env", deck:true, foryou:true, recommended:true,
            what:$what["SDL_GAMECONTROLLER_IGNORE_DEVICES_EXCEPT"],
            why:"This game has mods in Crisol: started through a mod loader it can see the controller twice"}]' <<<"$tips")"
    fi
    jq -c --argjson t "$tips" 'if ($t | length) > 0 then .suggestions = ($t + (.suggestions // [])) else . end' <<<"$j"
}
# wrappers (gamescope, er-patcher…) get installed:true/false — adding a missing one would stop the game
sug_mark_installed() {
    local j w miss=()
    j="$(cat)"
    while IFS= read -r w; do
        [[ -n "$w" ]] && ! have "$w" && miss+=("$w")
    done < <(jq -r '.suggestions[]? | select(.kind == "wrapper") | .token | split(" ")[0]' <<<"$j" 2>/dev/null | sort -u)
    jq -c --args '($ARGS.positional) as $m | if .suggestions then .suggestions |= map(if .kind == "wrapper" then . + {installed:((.token | split(" ")[0]) as $c | ($m | index($c)) == null)} else . end) else . end' "${miss[@]}" <<<"$j"
}
