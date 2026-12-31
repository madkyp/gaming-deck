# shellcheck shell=bash
# uilang [en|es] — the GUI's language (ESP/ENG in the header); first time: the system's
UI_SETTINGS="$STATE_DIR/ui.json"
cmd_uilang() {
    case "${1:-}" in
        en|es) mkdir -p "$STATE_DIR"; jq -n --arg l "$1" '{lang:$l}' > "$UI_SETTINGS"; echo "$1" ;;
        "") local l; l="$(jq -r '.lang // empty' "$UI_SETTINGS" 2>/dev/null)"
            # the first locale that names a language: games' wrappers often set LC_ALL=C
            if [[ -z "$l" ]]; then
                local v; l=en
                for v in "${LC_ALL:-}" "${LC_MESSAGES:-}" "${LANG:-}"; do
                    case "$v" in ""|C|C.*|POSIX) continue ;; es*) l=es ;; esac; break
                done
            fi
            echo "$l" ;;
        *) err "use: uilang [en|es]"; return 2 ;;
    esac
}
