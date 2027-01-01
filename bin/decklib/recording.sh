# shellcheck shell=bash
# --- session recording + summary ------------------------------------------------
# While a game runs, one line every 5 s: epoch cpu°C gpu°C gpu-load% gpu-W
# vram-MiB ram-MiB. At the end: a summary (notification + STATUS history).
SESSIONS_DB="$GAMING_DIR/sessions.json"
# the db as a JSON array; a damaged file (trailing junk) still gives its first value, never nothing
sessions_db_read() {
    local v=""
    [[ -s "$SESSIONS_DB" ]] && v="$(jq -c . "$SESSIONS_DB" 2>/dev/null | head -n 1)"
    if jq -e 'type == "array"' <<<"$v" >/dev/null 2>&1; then printf '%s\n' "$v"; else echo '[]'; fi
}
SESSION_SETTINGS="$GAMING_DIR/session.json"
session_summary_on() { [[ "$(jq -r 'if .summary == false then "off" else "on" end' "$SESSION_SETTINGS" 2>/dev/null)" != off ]]; }

session_sample() {
    local cpu gpu="" load="" pw="" vram="" ram
    cpu="$(hwmon_temp coretemp 'Package id 0' || hwmon_temp 'k10temp|zenpower' 'Tctl|Tdie' || echo "")"
    ram="$(awk '/^MemTotal:/ { t = $2 } /^MemAvailable:/ { a = $2 } END { printf "%d", (t - a) / 1024 }' "${PROCFS}/meminfo" 2>/dev/null)"
    case "$(gpu_vendor)" in
        nvidia)
            IFS=',' read -r gpu load pw vram < <(nvidia-smi --query-gpu=temperature.gpu,utilization.gpu,power.draw,memory.used \
                --format=csv,noheader,nounits 2>/dev/null | head -1) ;;
        amd)
            local dev h
            dev="$(amd_gpu_dev)"
            h="$(ls -d "$dev"/hwmon/hwmon* 2>/dev/null | head -1)"
            gpu="$(amd_gpu_temp || true)"; load="$(cat "$dev/gpu_busy_percent" 2>/dev/null)"
            pw="$(cat "$h/power1_average" 2>/dev/null || cat "$h/power1_input" 2>/dev/null)"; [[ -n "$pw" ]] && pw=$(( pw / 1000000 ))
            vram="$(cat "$dev/mem_info_vram_used" 2>/dev/null)"; [[ -n "$vram" ]] && vram=$(( vram / 1048576 )) ;;
    esac
    gpu="${gpu// /}"; load="${load// /}"; pw="${pw// /}"; vram="${vram// /}"
    local ticks="- -"
    if [[ -r "$PROCFS/stat" ]]; then
        ticks="$(awk 'NR==1 && $1=="cpu" {print $2+$3+$4+$5+$6+$7+$8+$9, $5+$6; exit}' "$PROCFS/stat")"
    fi
    printf '%s %s %s %s %s %s %s %s\n'  "$(date +%s)" "${cpu:--}" "${gpu:--}" "${load:--}" "${pw:--}" "${vram:--}" "${ram:--}" "$ticks"
}

# start recording next to <pid>; prints the recording file
session_record_start() {   # key pid
    session_summary_on || return 0
    local d="$STATE_DIR/sessions/rec" f; mkdir -p "$d"
    f="$d/$(date +%s)-${1//[:\/]/_}.tsv"
    ( while [[ -d "${PROC_ROOT:-/proc}/$2" ]]; do session_sample >> "$f"; sleep "${GAMING_DECK_SESSION_EVERY:-5}"; done ) </dev/null >/dev/null 2>&1 &
    disown
    echo "$f"
}

# summarise a recording, keep it in the history, notify
session_record_end() {   # key file started-epoch [name]
    local key="$1" f="$2" t0="$3" name="${4:-}" now dur sum
    [[ -n "$f" && -f "$f" ]] || return 0
    now="$(date +%s)"; dur=$(( now - t0 ))
    if (( dur < ${GAMING_DECK_SESSION_MIN:-60} )); then rm -f "$f"; return 0; fi
    if [[ -z "$name" ]]; then
        case "$key" in
            steam:*)  name="$(steam_games | awk -v i="${key#steam:}" 'NR % 5 == 1 { x = $0 } NR % 5 == 2 && x == i { print; exit }')" ;;
            umbral:*) name="$(umbral_game_name "$key")" ;;
        esac
    fi
    # numbers from awk, JSON from jq (names may hold quotes)
    sum="$(awk '
        function upd(i, v) { if (v == "-" || v == "") return; v += 0; s[i] += v; c[i]++; if (!(i in mx) || v > mx[i]) mx[i] = v }
        { upd(2, $2); upd(3, $3); upd(4, $4); upd(5, $5); upd(6, $6); upd(7, $7)
          if (NF>=9 && $8!="-" && $9!="-") {
              if (total && $8>total && $9>=idle && $9-idle<=$8-total) upd(8,100*(1-($9-idle)/($8-total)))
              total=$8; idle=$9
          }
          if (NR % 6 == 1) g = g (g == "" ? "" : ",") ($3 == "-" ? "null" : $3) }
        END {
          split("cpuTemp gpuTemp gpuLoad gpuPower vram ram cpuLoad", nm, " ")
          printf "{\"samples\":%d", NR
          for (i = 2; i <= 8; i++)
              printf ",\"%sMax\":%s,\"%sAvg\":%s", nm[i-1], (c[i] ? mx[i] : "null"), nm[i-1], (c[i] ? sprintf("%.1f", s[i] / c[i]) : "null")
          printf ",\"gpuTempLine\":[%s]}\n", g
        }' "$f" | jq -c --arg k "$key" --arg n "${name:-$key}" --argjson t0 "$t0" --argjson d "$dur" '. + {key:$k, name:$n, start:$t0, duration:$d}')"
    jq -e . <<<"$sum" >/dev/null 2>&1 || { rm -f "$f"; return 0; }
    mkdir -p "$GAMING_DIR"
    # one writer at a time (two games ending together left a torn file), temp unique and beside the db
    (
        flock -w 10 9 || exit 0
        t="$(mktemp "$SESSIONS_DB.XXXXXX")" || exit 0
        if sessions_db_read | jq --argjson s "$sum" '([$s] + .) | .[0:50]' > "$t" && mv -f -- "$t" "$SESSIONS_DB"; then exit 0; fi
        rm -f -- "$t"
    ) 9>"$SESSIONS_DB.lock"
    rm -f "$f"
    notify "$(jq -r '.name' <<<"$sum") · $(jq -r '.duration | (. / 3600 | floor) as $h | ((. % 3600) / 60 | floor) as $m | if $h > 0 then "\($h) h \($m) min" else "\($m) min" end' <<<"$sum")" \
        "$(jq -r '[(if .gpuTempMax then "GPU \(.gpuTempMax) °C max" else empty end), (if .cpuTempMax then "CPU \(.cpuTempMax) °C max" else empty end),
                    (if .gpuLoadAvg then "GPU load \(.gpuLoadAvg | floor) % avg" else empty end), (if .gpuPowerMax then "\(.gpuPowerMax | floor) W peak" else empty end)]
                   | join(" · ")' <<<"$sum")$(jq -r 'if (.gpuTempMax // 0) >= 85 or (.cpuTempMax // 0) >= 90 then " — ran hot" else "" end' <<<"$sum")"
}

# sessions [N] → last sessions (JSON) · session-summary on|off
cmd_sessions() {
    case "${1:-}" in
        on|off) mkdir -p "$GAMING_DIR"; jq -n --argjson v "$([[ "$1" == on ]] && echo true || echo false)" '{summary:$v}' > "$SESSION_SETTINGS"
                log "✔ Session summary $1." ;;
        *) sessions_db_read | jq -c --argjson n "${1:-10}" '.[0:$n]' ;;
    esac
}
