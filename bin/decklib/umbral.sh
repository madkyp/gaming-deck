# shellcheck shell=bash
# --- Umbral (github.com/madkyp/umbral-project) ---------------------------------------
# Umbral is the user's launcher for Battle.net and games from no store. Its
# library lives in ~/.config/umbral/config.json ({prefixes:[…], games:[…]});
# games start with `umbral --launch <id>`. Read-only here: launch options of
# Umbral games are Umbral's business.
UMBRAL_CONFIG="${GAMING_DECK_UMBRAL_CONFIG:-$CONFIG_HOME/umbral/config.json}"

umbral_json() { if [[ -s "$UMBRAL_CONFIG" ]]; then cat "$UMBRAL_CONFIG"; else echo '{}'; fi; }

# JSON list of Umbral's (non-hidden) games, in the same shape as cmd_games entries
umbral_games() {
    [[ -s "$UMBRAL_CONFIG" ]] || { echo '[]'; return; }
    local g sizes="" exe kind pfx d
    # size of each game's folder (the .exe's directory); the Battle.net client: its
    # own folder in the prefix (the games it installs are listed on their own)
    # \x1f between fields: with tabs, read would merge the empty .exe of Battle.net
    while IFS=$'\x1f' read -r g exe kind pfx; do
        d=""
        if [[ -n "$exe" && -f "$exe" ]]; then d="$(dirname "$exe")"
        elif [[ -n "$exe" && -d "$exe" ]]; then d="$exe"          # ScummVM: Umbral keeps the game's folder
        elif [[ "$kind" == battlenet && -n "$pfx" ]]; then d="$pfx/drive_c/Program Files (x86)/Battle.net"; fi
        [[ -n "$d" && -d "$d" ]] && sizes+="$g"$'\t'"$(dir_bytes "$d")"$'\n'
    done < <(jq -r '(.prefixes // []) as $px | .games[]? | select(.hidden != true) | . as $g
                    | [.id, (.exe // ""), (.kind // ""), (($px | map(select(.id == $g.prefix_id)) | first // {}).path // "")] | join("\u001f")' "$UMBRAL_CONFIG")
    jq -c --arg sizes "$sizes" '
        ($sizes | split("\n") | map(select(. != "") | split("\t") | {key:.[0], value:(.[1]|tonumber)}) | from_entries) as $sz
        | (.prefixes // []) as $px
        | [.games[]? | select(.hidden != true) | . as $g
           | ($px | map(select(.id == $g.prefix_id)) | first // {}) as $p
           | {key:("umbral:" + .id), source:"umbral", id:.id, name:.name, umbralKind:.kind,
              installdir:(if .exe != "" then (.exe | sub("/[^/]*$"; "")) else "" end), exe:.exe,
              size:($sz[.id] // 0), library:"", launch:"", wrapped:false,
              compat:($p.runner // ""), prefix:(($p.path // "") != ""), prefixPath:($p.path // ""),
              prefixName:($p.name // ""), playtime:(.playtime // 0), lastPlayed:(.last_played // ""),
              cover:(.cover // "")}]' "$UMBRAL_CONFIG"
}

# Umbral ≥ 0.11 writes the games it runs to $XDG_RUNTIME_DIR/umbral/running.json,
# with their exact pids (from the process tree it launched) and each pid's start
# time (field 22 of /proc/<pid>/stat), so a reused pid isn't taken for the game.
UMBRAL_RUNNING="${GAMING_DECK_UMBRAL_RUNNING:-${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/umbral/running.json}"
pid_starttime() {   # pid → its start time in clock ticks since boot
    local s a
    s="$(cat "${PROC_ROOT:-/proc}/$1/stat" 2>/dev/null)" || return 1
    s="${s##*) }"; read -ra a <<<"$s"     # after "(comm) ": field 3 onwards
    echo "${a[19]}"
}
# the running games from that file, each with a live pid → [{key, pid, proton, started, launchedBy}]
umbral_running_file() {
    [[ -s "$UMBRAL_RUNNING" ]] && jq -e '.version == 1' "$UMBRAL_RUNNING" >/dev/null 2>&1 || return 1
    local id pid st proton started by live x pids rows=()
    while IFS=$'\x1f' read -r id proton started by pids; do
        live=""
        for x in $pids; do
            pid="${x%:*}"; st="${x#*:}"
            [[ "$pid" =~ ^[0-9]+$ && "$(pid_starttime "$pid")" == "$st" ]] && { live="$pid"; break; }
        done
        [[ -n "$live" ]] && rows+=("$(jq -nc --arg k "umbral:$id" --argjson p "$live" --arg pr "$proton" --arg s "$started" --arg b "$by" \
            '{key:$k, pid:$p, proton:($pr | select(. != "")), started:($s | tonumber? // null), launchedBy:$b}')")
    done < <(jq -r '.games[]? | [.id, (.proton // ""), (.started // "" | tostring), (.launched_by // ""),
                     ([(.game_pids // [])[] | "\(.pid):\(.starttime)"] + ["\(.pid):\(.pid_starttime)"] | join(" "))] | join("\u001f")' "$UMBRAL_RUNNING")
    printf '%s\n' "${rows[@]}" | jq -sc 'map(select(. != null))'
}

# Umbral games running now: from Umbral's running.json when there is one;
# older Umbral: a process with the game's .exe as an argument (read in bash —
# no grep/pgrep with the name in its own command line, which would find itself).
umbral_running() {
    local rf; rf="$(umbral_running_file)" && { jq -r '.[] | "\(.key)\t\(.pid)"' <<<"$rf"; return 0; }
    local list f pid a id exe
    list="$(jq -r '.games[]? | select((.exe // "") != "") | [.id, (.exe | split("/") | last)] | @tsv' "$UMBRAL_CONFIG" 2>/dev/null)"
    [[ -n "$list" ]] || return 0
    declare -A want=() found=()
    while IFS=$'\t' read -r id exe; do want["$exe"]="$id"; done <<<"$list"
    for f in "${PROC_ROOT:-/proc}"/[0-9]*/cmdline; do
        pid="${f%/cmdline}"; pid="${pid##*/}"
        while IFS= read -r -d '' a; do
            a="${a##*[/\\]}"
            if [[ -n "${want[$a]:-}" && -z "${found[$a]:-}" ]]; then
                found["$a"]=1; printf 'umbral:%s\t%s\n' "${want[$a]}" "$pid"
            fi
        done < "$f" 2>/dev/null
    done
}

# uopts umbral:<id> — the game's options in Umbral (≥ 0.12: `umbral --get`):
# {options (set on the game), env, effective (used at launch, prefix included), effective_env}
cmd_uopts() {
    local key="$1" out
    [[ "$key" == umbral:* ]] || { err "use: uopts umbral:<id>"; return 2; }
    have umbral || { err "Umbral is not installed"; return 4; }
    out="$(umbral --get "${key#umbral:}" 2>/dev/null)"
    jq -e '.effective' <<<"$out" >/dev/null 2>&1 || { err "this Umbral can't share a game's options (needs 0.12 or newer)"; return 4; }
    jq -c '{options, env, effective, effective_env, prefix}' <<<"$out"
}
# uset umbral:<id> key=value … — change them (all or nothing, checked by Umbral too)
cmd_uset() {
    local key="$1" a out rc; shift
    [[ "$key" == umbral:* && $# -gt 0 ]] || { err "use: uset umbral:<id> key=value …"; return 2; }
    for a in "$@"; do
        [[ "$a" =~ ^([a-z_]+|env\.[A-Za-z_][A-Za-z0-9_]*)=.*$ ]] || { err "not an Umbral option: $a"; return 2; }
    done
    have umbral || { err "Umbral is not installed"; return 4; }
    out="$(umbral --set "${key#umbral:}" "$@" 2>&1)"; rc=$?
    case $rc in
        0) log "✔ Umbral: $*"; history_add "umbral options" umbral "$key" 0 ;;
        *) err "${out:-Umbral refused the change}"; return "$(( rc == 1 ? 3 : 2 ))" ;;
    esac
}
