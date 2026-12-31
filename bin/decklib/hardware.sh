# shellcheck shell=bash
# --- STATUS: live system / GPU / display / tools info (polled every few s) ------
gs_system() {
    local mi st ops mhz
    mi="$(cat "${PROCFS}/meminfo" 2>/dev/null)"
    mhz="$(awk -F: '/^cpu MHz/ { s += $2; n++ } END { if (n) printf "%d", s / n }' "${PROCFS}/cpuinfo" 2>/dev/null)"
    st="$(cat "$SYSFS/kernel/sched_ext/state" 2>/dev/null)"; ops="$(cat "$SYSFS/kernel/sched_ext/root/ops" 2>/dev/null)"
    jq -nc --arg kernel "$(uname -r)" \
        --arg cpu "$(awk -F': ' '/^model name/ { print $2; exit }' "${PROCFS}/cpuinfo" 2>/dev/null)" \
        --argjson threads "$(nproc 2>/dev/null || echo 0)" --arg mhz "$mhz" \
        --arg temp "$(hwmon_temp coretemp 'Package id 0' || hwmon_temp 'k10temp|zenpower' 'Tctl|Tdie' || true)" \
        --arg load "$(cut -d' ' -f1 "${PROCFS}/loadavg" 2>/dev/null)" \
        --arg memTotal "$(awk '/^MemTotal:/ { print $2 * 1024 }' <<<"$mi")" \
        --arg memAvail "$(awk '/^MemAvailable:/ { print $2 * 1024 }' <<<"$mi")" \
        --arg swapTotal "$(awk '/^SwapTotal:/ { print $2 * 1024 }' <<<"$mi")" \
        --arg swapFree "$(awk '/^SwapFree:/ { print $2 * 1024 }' <<<"$mi")" \
        --argjson zram "$(swapon --show=NAME --noheadings 2>/dev/null | grep zram >/dev/null && echo true || echo false)" \
        --arg scx "$st" --arg scxOps "$ops" \
        --argjson scxLoader "$(systemctl is-active --quiet scx_loader 2>/dev/null && echo true || echo false)" '
        def n: (tonumber? // null);
        {kernel:$kernel, cpu:$cpu, threads:$threads, mhz:($mhz | n), temp:($temp | n), load:($load | n),
         memTotal:($memTotal | n), memUsed:((($memTotal | n) // 0) - (($memAvail | n) // 0)),
         swapTotal:($swapTotal | n), swapUsed:((($swapTotal | n) // 0) - (($swapFree | n) // 0)), zram:$zram,
         scx:{state:(if $scx == "" then null else $scx end), ops:(if $scxOps == "" then null else $scxOps end), loader:$scxLoader}}'
}

# NVIDIA clock-event reasons (NVML bitmask) → words
nv_reasons() {
    local v=$(( ${1:-0} )) why=()
    (( v & 0x1 ))   && why+=("idle")
    (( v & 0x2 ))   && why+=("app clocks")
    (( v & 0x4 ))   && why+=("power cap")
    (( v & 0x8 ))   && why+=("hw slowdown")
    (( v & 0x10 ))  && why+=("sync boost")
    (( v & 0x20 ))  && why+=("thermal (sw)")
    (( v & 0x40 ))  && why+=("thermal (hw)")
    (( v & 0x80 ))  && why+=("power brake")
    (( v & 0x100 )) && why+=("display clock")
    printf '%s\n' "${why[@]}" | jq -Rsc 'split("\n") | map(select(. != ""))'
}

gs_gpu() {
    local v; v="$(gpu_vendor)"
    case "$v" in
        nvidia)
            local q; q="$(nvidia-smi --query-gpu=name,driver_version,memory.used,memory.total,temperature.gpu,power.draw,power.limit,clocks.gr,clocks.max.gr,utilization.gpu,pstate,clocks_throttle_reasons.active --format=csv,noheader,nounits 2>/dev/null | head -1)"
            [[ -n "$q" ]] || { jq -nc --arg v "$v" --arg n "$(gpu_name)" '{vendor:$v, name:$n}'; return; }
            IFS=',' read -r name drv mu mt t pw pl clk clkmax util ps thr <<<"$q"
            jq -nc --arg name "${name# }" --arg drv "${drv# }" --arg mu "${mu# }" --arg mt "${mt# }" --arg t "${t# }" \
                --arg pw "${pw# }" --arg pl "${pl# }" --arg clk "${clk# }" --arg clkmax "${clkmax# }" --arg util "${util# }" \
                --arg ps "${ps# }" --argjson why "$(nv_reasons "${thr# }")" '
                def n: (tonumber? // null);
                {vendor:"nvidia", name:$name, driver:("NVIDIA " + $drv), vramUsed:(($mu | n) // 0) * 1048576, vramTotal:(($mt | n) // 0) * 1048576,
                 temp:($t | n), power:($pw | n), powerLimit:($pl | n), clock:($clk | n), clockMax:($clkmax | n),
                 load:($util | n), pstate:$ps, limits:$why}' ;;
        amd)
            local dev h
            dev="$(amd_gpu_dev)"
            h="$(ls -d "$dev"/hwmon/hwmon* 2>/dev/null | head -1)"
            jq -nc --arg name "$(gpu_name)" --arg mesa "$(pkg_ver mesa)" \
                --arg busy "$(cat "$dev/gpu_busy_percent" 2>/dev/null)" \
                --arg mu "$(cat "$dev/mem_info_vram_used" 2>/dev/null)" --arg mt "$(cat "$dev/mem_info_vram_total" 2>/dev/null)" \
                --arg t "$(amd_gpu_temp || true)" \
                --arg pw "$(cat "$h/power1_average" 2>/dev/null || cat "$h/power1_input" 2>/dev/null)" \
                --arg pl "$(cat "$h/power1_cap" 2>/dev/null)" --arg clk "$(cat "$h/freq1_input" 2>/dev/null)" '
                def n: (tonumber? // null);
                {vendor:"amd", name:$name, driver:("amdgpu · Mesa " + ($mesa | sub("-[^-]*$"; "") | sub("^[0-9]+:"; ""))),
                 vramUsed:($mu | n), vramTotal:($mt | n), temp:($t | n),
                 power:(if ($pw | n) then ($pw | n) / 1000000 else null end), powerLimit:(if ($pl | n) then ($pl | n) / 1000000 else null end),
                 clock:(if ($clk | n) then (($clk | n) / 1000000 | floor) else null end), clockMax:null, load:($busy | n), pstate:null, limits:[]}' ;;
        *) jq -nc --arg v "$v" --arg n "$(gpu_name)" '{vendor:$v, name:$n}' ;;
    esac
}

gs_displays() {
    have hyprctl || { echo '[]'; return; }
    local m; m="$(hypr monitors -j 2>/dev/null | jq -c '[.[] | {name, width, height, hz:(.refreshRate * 100 | round / 100), vrr, focused}]' 2>/dev/null)"
    echo "${m:-[]}"     # no answer (no Hyprland) → no JSON from jq: still valid
}

# versions change rarely: cached for a day
gs_tools() {
    local f="$FX_CACHE/tools.json"; mkdir -p "$FX_CACHE"
    if [[ ! -s "$f" ]] || (( $(date +%s) - $(stat -c %Y "$f") > 86400 )); then
        # from pacman's db: running the tools would start Vulkan (gamescope), which
        # also writes driver shader caches
        jq -nc --arg gm "$(pkg_ver gamemode)" --arg mh "$(pkg_ver mangohud)" --arg gs "$(pkg_ver gamescope)" \
            'def v: sub("-[^-]*$"; "") | sub("^[0-9]+:"; "");
             {gamemode:($gm | v), mangohud:($mh | v), gamescope:($gs | v)}' > "$f"
    fi
    jq -c --argjson steam "$(steam_running && echo true || echo false)" --argjson ntsync "$([[ -e "$NTSYNC_DEV" ]] && echo true || echo false)" \
        --arg rs "$(reshade_version | sed 's/^ReShade-//')" --arg vkb "$(pkg_ver vkbasalt)" \
        --argjson protons "$(cmd_compattools 2>/dev/null | jq length 2>/dev/null || echo 0)" \
        '. + {steam:$steam, ntsync:$ntsync, reshade:$rs, vkbasalt:$vkb, protons:$protons}' "$f"
}

# a running game's details: uptime, Proton build, shaders in use
gs_running_detail() {   # key pid → JSON
    local key="$1" pid="$2" id="${1#*:}" up proton="" fx="" p env
    up="$(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ')"
    if [[ "$key" == umbral:* ]]; then
        proton="$(umbral_running_file 2>/dev/null | jq -r --arg k "$key" '.[] | select(.key == $k) | .proton // empty' 2>/dev/null)"
    elif [[ "$key" == steam:* ]]; then
        for p in "${PROC_ROOT:-/proc}"/[0-9]*; do
            grep -qa "waitforexitandrun" "$p/cmdline" 2>/dev/null || continue
            grep -qa "SteamAppId=$id" "$p/environ" 2>/dev/null || continue
            proton="$(tr '\0' '\n' < "$p/cmdline" | grep -m1 -E '/proton$' | xargs -r -d '\n' dirname | xargs -r -d '\n' basename)"
            [[ -n "$proton" ]] && break
        done
    fi
    env="$(tr '\0' '\n' < "${PROC_ROOT:-/proc}/$pid/environ" 2>/dev/null)"
    grep -qx 'ENABLE_VKBASALT=1' <<<"$env" && fx="vkBasalt"
    grep -qE '^WINEDLLOVERRIDES=.*d3dcompiler_47=n;(dxgi|d3d9|opengl32)=n,b' <<<"$env" && fx="ReShade"
    jq -nc --arg up "$up" --arg proton "$proton" --arg fx "$fx" \
        '{uptime:($up | tonumber? // null), proton:(if $proton == "" then null else $proton end), fx:(if $fx == "" then null else $fx end)}'
}

# STATUS → library & storage. Disks are live; the rest (du of caches and
# prefixes, HEALTH, the games list) is cached for 10 minutes.
gs_library() {
    local f="$FX_CACHE/status-library.json" disks
    mkdir -p "$FX_CACHE"
    disks="$({ steam_libs; echo "$HOME"; } | while IFS= read -r d; do
                 [[ -d "$d" ]] && df -B1 --output=target,size,avail "$d" 2>/dev/null | tail -1
             done | awk '!seen[$1]++ { print $1 "\t" $2 "\t" $3 }' \
             | jq -Rsc '[split("\n")[] | select(. != "") | split("\t") | {mount:.[0], size:(.[1] | tonumber), free:(.[2] | tonumber)}]')"
    if [[ ! -s "$f" ]] || (( $(date +%s) - $(stat -c %Y "$f") > 600 )); then
        local games lc recent=() id name lp pt sc pf hl
        games="$(cmd_games 2>/dev/null)"; [[ -n "$games" ]] || games="[]"
        lc="$(steam_localconfig)"
        while IFS=$'\t' read -r id name; do
            [[ -n "$id" && -f "$lc" ]] || continue
            lp="$(vdf_get "$lc" "$LOCALCONFIG_APPS/$id" LastPlayed)"; pt="$(vdf_get "$lc" "$LOCALCONFIG_APPS/$id" Playtime)"
            [[ "$lp" =~ ^[0-9]+$ ]] && recent+=("$(jq -nc --arg n "$name" --argjson lp "$lp" --argjson pt "${pt:-0}" '{name:$n, last:$lp, minutes:$pt, source:"steam"}')")
        done < <(jq -r '.[] | select(.source == "steam") | [.id, .name] | @tsv' <<<"$games")
        while IFS=$'\t' read -r name lp pt; do
            [[ -n "$lp" ]] || continue
            recent+=("$(jq -nc --arg n "$name" --arg lp "$lp" --argjson pt "${pt:-0}" \
                '{name:$n, last:(($lp | sub("\\.[0-9]+"; "") | strptime("%Y-%m-%dT%H:%M:%S") | mktime) // null), minutes:(($pt / 60) | floor), source:"umbral"}' 2>/dev/null)")
        done < <(jq -r '.[] | select(.source == "umbral" and (.lastPlayed // "") != "") | [.name, .lastPlayed, (.playtime // 0 | tostring)] | @tsv' <<<"$games")
        sc="$(cmd_shadercache 2>/dev/null | jq -c '{total:(([.games[].total] + [.global[].size]) | add // 0), stale:(.staleBytes // 0), orphan:(.orphanBytes // 0)}')"
        pf="$(cmd_prefixes 2>/dev/null | jq -c '{total:([.prefixes[].size] | add // 0), count:(.prefixes | length), orphans:([.prefixes[] | select(.orphan)] | length)}')"
        hl="$(HEALTH_QUICK=1 cmd_health 2>/dev/null | jq -c '{fail, warn}')"
        jq -nc --argjson g "$games" --argjson recent "$(printf '%s\n' "${recent[@]}" | jq -sc 'map(select(. != null and .last != null)) | sort_by(-.last) | .[0:4]')" \
            --argjson sc "${sc:-null}" --argjson pf "${pf:-null}" --argjson hl "${hl:-null}" \
            --argjson fx "$(ls -d "$FX_PROFILES"/*/report.json 2>/dev/null | wc -l)" \
            --arg drv "$(last_driver_update 2>/dev/null)" --arg drvPkgs "$(driver_pkgs 2>/dev/null | cut -d' ' -f1 | paste -sd ' ')" '
            {games:{steam:([$g[] | select(.source == "steam")] | length), umbral:([$g[] | select(.source == "umbral")] | length),
                    wrapped:([$g[] | select(.wrapped)] | length), fx:$fx},
             recent:$recent, shaders:$sc, prefixes:$pf, health:$hl,
             driverUpdate:($drv | tonumber? // null), driverPkgs:$drvPkgs}' > "$f.tmp" && mv "$f.tmp" "$f"
    fi
    jq -c --argjson disks "$disks" '. + {disks:$disks}' "$f"
}
