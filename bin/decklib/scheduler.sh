# shellcheck shell=bash
# --- CPU scheduler (sched-ext via scx_loader) ------------------------------------
# scxctl talks to scx_loader over D-Bus; polkit (org.scx.loader.manage-schedulers,
# auth_admin_keep) asks for the password. The boot default lives in
# /etc/scx_loader.toml (default_sched = "scx_<name>", default_mode = "<Mode>").
SCHED_SETTINGS="$GAMING_DIR/sched.json"
SCX_TOML="${GAMING_DECK_SCX_TOML:-/etc/scx_loader.toml}"
SCX_POLKIT_RULE="${GAMING_DECK_SCX_RULE:-/etc/polkit-1/rules.d/49-gaming-deck-scx.rules}"
# the same rule as Control Deck wrote it (before the split): still counts, and NO PASSWORD off removes it too
SCX_POLKIT_RULE_OLD="${GAMING_DECK_SCX_RULE_OLD:-/etc/polkit-1/rules.d/49-control-deck-scx.rules}"
sched_setting() { jq -r --arg k "$1" '.[$k] // empty' "$SCHED_SETTINGS" 2>/dev/null; }
sched_running() { [[ "$(cat "$SYSFS/kernel/sched_ext/state" 2>/dev/null)" == enabled ]]; }

cmd_sched_status() {
    local ops def mode
    ops="$(cat "$SYSFS/kernel/sched_ext/root/ops" 2>/dev/null)"
    def="$(awk -F'"' '/^[[:space:]]*default_sched[[:space:]]*=/ { print $2 }' "$SCX_TOML" /etc/scx_loader/config.toml 2>/dev/null | head -1)"
    mode="$(awk -F'"' '/^[[:space:]]*default_mode[[:space:]]*=/ { print $2 }' "$SCX_TOML" /etc/scx_loader/config.toml 2>/dev/null | head -1)"
    jq -nc --argjson have "$(have scxctl && echo true || echo false)" \
        --argjson loader "$(systemctl is-active --quiet scx_loader 2>/dev/null && echo true || echo false)" \
        --argjson running "$(sched_running && echo true || echo false)" --arg ops "$ops" \
        --arg def "$def" --arg mode "$mode" --arg playing "$(sched_setting whilePlaying)" \
        --argjson rule "$([[ -f "$SCX_POLKIT_RULE" || -f "$SCX_POLKIT_RULE_OLD" ]] && echo true || echo false)" \
        '{scxctl:$have, loader:$loader, running:$running, current:(if $ops == "" then null else ($ops | sub("_[0-9].*$"; "")) end),
          bootDefault:(if $def == "" then null else ($def | sub("^scx_"; "")) end), bootMode:(if $mode == "" then null else $mode end),
          whilePlaying:(if $playing == "" then null else $playing end), noPassword:$rule}'
}

# sched start <name> [mode] | stop | playing <name:mode|off> | boot <name|none> [mode] | nopassword on|off
cmd_sched() {
    local sub="${1:-}"; shift 2>/dev/null
    have scxctl || { err "scxctl isn't installed (scx-tools)"; return 4; }
    case "$sub" in
        status) cmd_sched_status ;;
        start)
            local s="${1:-lavd}" m="${2:-gaming}"
            [[ "$s" =~ ^[a-z0-9_]+$ && "$m" =~ ^[a-z]+$ ]] || { err "bad scheduler or mode"; return 2; }
            if sched_running; then scxctl switch --sched "$s" --mode "$m" || { err "scxctl switch failed (cancelled?)"; return 4; }
            else scxctl start --sched "$s" --mode "$m" || { err "scxctl start failed (cancelled?)"; return 4; }; fi
            log "✔ scx_$s running in $m mode." ;;
        stop)
            sched_running || { log "No sched-ext scheduler is running."; return 0; }
            scxctl stop || { err "scxctl stop failed (cancelled?)"; return 4; }
            log "✔ Back to the kernel's default scheduler." ;;
        playing)
            local v="${1:-}"; mkdir -p "$GAMING_DIR"
            [[ "$v" == off || "$v" =~ ^[a-z0-9_]+:[a-z]+$ ]] || { err "use: sched playing <name:mode|off>"; return 2; }
            jq -n --arg v "$([[ "$v" == off ]] || echo "$v")" '{whilePlaying:$v}' > "$SCHED_SETTINGS"
            if [[ "$v" == off ]]; then log "✔ While playing: the scheduler is left alone."
            else log "✔ While playing: scx_${v%%:*} (${v#*:} mode), stopped when the game ends."; fi ;;
        boot)
            local s="${1:-}" m="${2:-Gaming}"
            [[ "$s" == none || "$s" =~ ^[a-z0-9_]+$ ]] && [[ "$m" =~ ^[A-Za-z]+$ ]] || { err "use: sched boot <name|none> [Mode]"; return 2; }
            log "→ pkexec: default scheduler in $SCX_TOML"
            # shellcheck disable=SC2016
            pkexec sh -c 'f="$1"; s="$2"; m="$3"; touch "$f"
                sed -i "/^[[:space:]]*#\{0,1\}[[:space:]]*default_sched[[:space:]]*=/d; /^[[:space:]]*#\{0,1\}[[:space:]]*default_mode[[:space:]]*=/d" "$f"
                if [ "$s" != none ]; then printf "default_sched = \"scx_%s\"\ndefault_mode = \"%s\"\n" "$s" "$m" | cat - "$f" > "$f.new" && mv "$f.new" "$f"; fi' \
                sh "$SCX_TOML" "$s" "$m" || { err "couldn't write $SCX_TOML"; return 4; }
            log "✔ At boot: ${s/none/kernel default}${s:+ }$([[ "$s" != none ]] && echo "($m)")" ;;
        nopassword)
            case "${1:-}" in
                on)
                    log "→ pkexec: polkit rule so $(id -un) can switch schedulers without a password"
                    # shellcheck disable=SC2016
                    pkexec sh -c 'printf "%s\n" "// Gaming Deck: let $2 switch sched-ext schedulers (scxctl) without a password" \
                        "polkit.addRule(function (action, subject) {" \
                        "    if (action.id == \"org.scx.loader.manage-schedulers\" && subject.user == \"$2\" && subject.local && subject.active)" \
                        "        return polkit.Result.YES;" "});" > "$1" && chmod 644 "$1"' sh "$SCX_POLKIT_RULE" "$(id -un)" \
                        || { err "couldn't write the polkit rule"; return 4; }
                    log "✔ No password needed to switch schedulers." ;;
                off)
                    [[ -f "$SCX_POLKIT_RULE" || -f "$SCX_POLKIT_RULE_OLD" ]] || { log "No rule installed."; return 0; }
                    pkexec rm -f "$SCX_POLKIT_RULE" "$SCX_POLKIT_RULE_OLD" || { err "couldn't remove the rule"; return 4; }
                    log "✔ Rule removed: switching schedulers asks for the password again." ;;
                *) err "use: sched nopassword on|off"; return 2 ;;
            esac ;;
        *) err "use: sched status | start <name> [mode] | stop | playing <name:mode|off> | boot <name|none> [Mode] | nopassword on|off"; return 2 ;;
    esac
}
