# shellcheck shell=bash
# --- temperature overlay ------------------------------------------------------
# A one-line CPU/GPU temperature readout drawn on a Wayland overlay layer (top
# right, above fullscreen games, click-through). `run` starts it for games whose
# profile has overlay on; it closes itself when the game's process ends.
OVERLAY_QML="${GAMING_DECK_OVERLAY_QML:-$HOME/.config/quickshell/gaming-deck-overlay/shell.qml}"

# first temperature (°C, integer) of a hwmon chip whose label matches, else temp1
# GameMode present? (GAMING_DECK_GAMEMODE=0/1 pins it, for the tests)
gamemode_installed() {
    [[ -n "${GAMING_DECK_GAMEMODE:-}" ]] && { [[ "$GAMING_DECK_GAMEMODE" == 1 ]]; return; }
    have gamemoderun
}
# the AMD GPU to report: the one with the most VRAM (the dedicated card, not the
# CPU's integrated graphics, which is also amdgpu: Ryzen 7000/9000 have one)
amd_gpu_dev() {
    local c best="" bv=-1 v
    for c in "$SYSFS"/class/drm/card[0-9]*; do
        [[ ! "${c##*/}" =~ - && "$(cat "$c/device/vendor" 2>/dev/null)" == 0x1002 ]] || continue
        v="$(cat "$c/device/mem_info_vram_total" 2>/dev/null || echo 0)"
        (( v > bv )) && { bv=$v; best="$c/device"; }
    done
    [[ -z "$best" ]] || echo "$best"     # none: empty, not an error (callers run under set -e)
}
# its temperature ("edge"), from its own hwmon
amd_gpu_temp() {
    local d h t; d="$(amd_gpu_dev)"
    if [[ -n "$d" ]]; then
        for h in "$d"/hwmon/hwmon*; do
            for t in "$h"/temp*_input; do
                [[ -f "$t" ]] || continue
                [[ "$(cat "${t%_input}_label" 2>/dev/null)" == edge || ! -f "${t%_input}_label" ]] && { echo $(( $(cat "$t") / 1000 )); return 0; }
            done
        done
    fi
    hwmon_temp amdgpu edge     # no per-card sensor found: the first amdgpu one
}
hwmon_temp() {   # name regex · label regex
    local h t l
    for h in "$SYSFS"/class/hwmon/hwmon*; do
        [[ "$(cat "$h/name" 2>/dev/null)" =~ ^($1)$ ]] || continue
        for t in "$h"/temp*_input; do
            [[ -f "$t" ]] || continue
            l="$(cat "${t%_input}_label" 2>/dev/null)"
            [[ -z "$2" || "$l" =~ ^($2)$ ]] || continue
            echo $(( $(cat "$t") / 1000 )); return 0
        done
        [[ -f "$h/temp1_input" ]] && { echo $(( $(cat "$h/temp1_input") / 1000 )); return 0; }
    done
    return 1
}

# temps [pid] → CPU=<°C> GPU=<°C> (empty when unknown) and, with a pid, ALIVE=0|1
cmd_temps() {
    local cpu gpu=""
    # Intel package, AMD Tctl/Tdie (k10temp / zenpower), else ACPI
    cpu="$(hwmon_temp coretemp 'Package id 0' || hwmon_temp 'k10temp|zenpower' 'Tctl|Tdie' \
           || hwmon_temp 'cpu_thermal|acpitz' '')"
    case "$(gpu_vendor)" in
        nvidia) have nvidia-smi && gpu="$(nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -1 | tr -dc 0-9)" ;;
        amd)    gpu="$(amd_gpu_temp)" ;;
        intel)  gpu="$(hwmon_temp 'i915|xe' '')" ;;
    esac
    printf 'CPU=%s\nGPU=%s\n' "$cpu" "$gpu"
    [[ -n "${1:-}" ]] && printf 'ALIVE=%s\n' "$([[ -d "${PROC_ROOT:-/proc}/$1" ]] && echo 1 || echo 0)"
    return 0
}

# overlay [pid] — show the readout until <pid> exits (no pid: a 10 s preview)
cmd_overlay() {
    local pid="${1:-}"
    [[ -f "$OVERLAY_QML" ]] || { err "overlay not installed ($OVERLAY_QML): run install.sh"; return 4; }
    have qs || { err "quickshell (qs) is needed for the overlay"; return 4; }
    if [[ -z "$pid" ]]; then sleep 10 & pid=$!; disown; fi
    [[ "$pid" =~ ^[0-9]+$ ]] || { err "use: overlay [pid]"; return 2; }
    # Steam may start games without the session's Wayland socket in the environment
    if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
        local s; for s in "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/wayland-[0-9]; do
            [[ -S "$s" ]] && { export WAYLAND_DISPLAY="${s##*/}"; break; }
        done
    fi
    # Steam's LD_LIBRARY_PATH (its runtime's libcurl…) and overlay LD_PRELOAD
    # break Qt: qs dies before showing anything
    mkdir -p "$STATE_DIR/logs"
    env -u LD_LIBRARY_PATH -u LD_PRELOAD CD_OVERLAY_PID="$pid" CD_OVERLAY_BIN="$DECK_ENTRY" \
        setsid -f "$(deck_qs_bin)" -p "$OVERLAY_QML" >"$STATE_DIR/logs/overlay.log" 2>&1 </dev/null
}
