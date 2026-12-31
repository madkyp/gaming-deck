# shellcheck shell=bash
# --- Steam -------------------------------------------------------------------
steam_root() { echo "${GAMING_DECK_STEAM_ROOT:-$HOME/.local/share/Steam}"; }

steam_running() {
    if [[ -n "${GAMING_DECK_STEAM_RUNNING:-}" ]]; then [[ "$GAMING_DECK_STEAM_RUNNING" == 1 ]]; return; fi
    pgrep -x steam >/dev/null 2>&1
}

# library folders (the Steam root is always one)
steam_libs() {
    local r; r="$(steam_root)"
    { echo "$r"; grep -oP '"path"\s+"\K[^"]+' "$r/steamapps/libraryfolders.vdf" 2>/dev/null; } | awk '!seen[$0]++'
}

# the logged-in user's localconfig.vdf (most recently written one)
steam_localconfig() {
    ls -t "$(steam_root)"/userdata/*/config/localconfig.vdf 2>/dev/null | head -1
}

LOCALCONFIG_APPS="UserLocalConfigStore/Software/Valve/Steam/apps"
COMPAT_MAPPING="InstallConfigStore/Software/Valve/Steam/CompatToolMapping"

# tools, runtimes and redistributables are not games
steam_is_tool() {
    case "$2" in
        Proton*|"Steam Linux Runtime"*|"Steamworks Common Redistributables"|SteamVR*) return 0 ;;
    esac
    [[ "$1" == 228980 ]]
}

# appid<US>name<US>installdir<US>size<US>library for every installed game
steam_games() {
    local lib m id name dir size
    while IFS= read -r lib; do
        for m in "$lib"/steamapps/appmanifest_*.acf; do
            [[ -f "$m" ]] || continue
            id="$(vdf_get "$m" AppState appid)"; name="$(vdf_get "$m" AppState name)"
            dir="$(vdf_get "$m" AppState installdir)"; size="$(vdf_get "$m" AppState SizeOnDisk)"
            steam_is_tool "$id" "$name" && continue
            printf '%s\n' "$id" "$name" "$dir" "${size:-0}" "$lib"
        done
    done < <(steam_libs)
}

# games Steam has an update for, from their manifests → {appid: {state, done, total}}
#   StateFlags bits: 2 update required · 256 update running · 512 paused · 1024 update started;
#   TargetBuildID (when set) differs from buildid while the new build isn't in.
# Steam only learns about updates while it runs: with it closed this is what it last knew.
steam_updates_json() {
    local lib m out=()
    while IFS= read -r lib; do
        for m in "$lib"/steamapps/appmanifest_*.acf; do
            [[ -f "$m" ]] || continue
            out+=("$(awk -F'"' '
                $2 == "appid" { id = $4 } $2 == "StateFlags" { fl = $4 + 0 } $2 == "buildid" { b = $4 }
                $2 == "TargetBuildID" { tb = $4 } $2 == "BytesToDownload" { tot = $4 + 0 } $2 == "BytesDownloaded" { dn = $4 + 0 }
                END {
                    st = ""
                    if (int(fl / 512) % 2) st = "paused"
                    else if (int(fl / 256) % 2 || int(fl / 1024) % 2) st = "downloading"
                    else if (int(fl / 2) % 2 || (tb != "" && tb != "0" && tb != b)) st = "pending"
                    if (st != "" && id != "") printf "{\"%s\":{\"state\":\"%s\",\"done\":%d,\"total\":%d}}\n", id, st, dn, tot
                }' "$m")")
        done
    done < <(steam_libs)
    printf '%s\n' "${out[@]}" | jq -sc 'map(select(. != null)) | add // {}' 2>/dev/null || echo '{}'
}

gaming_deck_bin() {
    if [[ -x "$HOME/.local/bin/gaming-deck" ]]; then echo "$HOME/.local/bin/gaming-deck"; else echo "$DECK_ENTRY"; fi
}
