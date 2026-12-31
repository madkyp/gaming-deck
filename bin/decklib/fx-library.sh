# shellcheck shell=bash
# ------------------------------------------------------ 2.14 visual shaders ----
# vkBasalt (a Vulkan layer) runs ReShade FX shaders and its own CAS/SMAA/FXAA on
# any game that draws through Vulkan: native Vulkan, and D3D9–12 under Proton
# (DXVK / VKD3D). Same on AMD and NVIDIA. Shaders come from the packages the
# official ReShade installer lists (EffectPackages.ini); per-game presets from
# the SweetFX Settings DB are converted to a vkBasalt config (see fx_convert for
# what can't be carried over). The wrapper turns it on with ENABLE_VKBASALT=1.
FX_DIR="$DATA_HOME/gaming-deck/reshade"               # Shaders/ Textures/ packages.json
FX_PROFILES="$GAMING_DIR/fx"                            # <key>/vkBasalt.conf, preset.ini, report.json
FX_CACHE="$CACHE_HOME/gaming-deck/fx"
FX_PACKAGES_URL="${GAMING_DECK_FX_PACKAGES_URL:-https://raw.githubusercontent.com/crosire/reshade-shaders/list/EffectPackages.ini}"
SFX_URL="${GAMING_DECK_SFX_URL:-https://sfx.thelazy.net}"
AWACY_URL="${GAMING_DECK_AWACY_URL:-https://raw.githubusercontent.com/AreWeAntiCheatYet/AreWeAntiCheatYet/master/games.json}"
STEAM_STORE_API="${GAMING_DECK_STEAM_STORE_API:-https://store.steampowered.com/api/appdetails}"
FX_UA="gaming-deck (+https://github.com/madkyp/gaming-deck)"

fx_key_dir() { echo "$FX_PROFILES/${1//:/_}"; }

# the key that opens ReShade's menu / toggles vkBasalt (one for every game)
FX_SETTINGS="$GAMING_DIR/fx.json"
fx_key() { local k; k="$(jq -r '.key // empty' "$FX_SETTINGS" 2>/dev/null)"; echo "${k:-Home}"; }
fx_vk() {   # key name → Windows virtual-key code (ReShade.ini)
    case "$1" in Home) echo 36 ;; End) echo 35 ;; Insert) echo 45 ;; PrtSc) echo 44 ;; F8) echo 119 ;; F9) echo 120 ;; F10) echo 121 ;; F11) echo 122 ;; F12) echo 123 ;; None) echo 0 ;; *) echo 36 ;; esac
}
# one setting of fx.json changed, the others kept
fx_settings_set() {   # name value
    local cur; cur="$(jq -c 'objects' "$FX_SETTINGS" 2>/dev/null)"; [[ -n "$cur" ]] || cur='{}'
    mkdir -p "$GAMING_DIR"
    jq -n --argjson c "$cur" --arg k "$1" --arg v "$2" '$c + {($k): $v}' > "$FX_SETTINGS"
}
# ReShade's screenshot key (KeyScreenshot). PrtSc by default, but desktops often take
# it for their own screenshots (HyDE/Hyprland binds Print), so the game never sees it.
fx_shot_key() { local k; k="$(jq -r '.shotKey // empty' "$FX_SETTINGS" 2>/dev/null)"; echo "${k:-PrtSc}"; }
# fx shotkey <PrtSc|F8|F10|F11> — saved and pushed to every game set up with ReShade
cmd_fx_shotkey() {
    local k="$1" f dir
    [[ "$k" =~ ^(PrtSc|F8|F10|F11)$ ]] || { err "use: fx shotkey PrtSc|F8|F10|F11"; return 2; }
    [[ "$k" == "$(fx_key)" || "$k" == "$(fx_effects_key)" ]] && { err "$k is already the menu or the on/off key"; return 2; }
    fx_settings_set shotKey "$k"
    for f in "$FX_PROFILES"/*/reshade.json; do
        [[ -f "$f" ]] || continue
        dir="$(jq -r .dir "$f")"
        [[ -f "$dir/ReShade.ini" ]] && ini_set "$dir/ReShade.ini" INPUT KeyScreenshot "$(fx_vk "$k"),0,0,0"
    done
    log "✔ ReShade screenshot key: $k (a game already open keeps the old one until it restarts)"
}
# ReShade's effects on/off switch (KeyEffects); End by default, "None" = no key
fx_effects_key() { local k; k="$(jq -r '.effectsKey // empty' "$FX_SETTINGS" 2>/dev/null)"; echo "${k:-End}"; }
# fx key <Home|Insert|F10|F11|F12> — saved and pushed to every game already set up
cmd_fx_key() {
    local k="$1" f st dir
    [[ "$k" =~ ^(Home|Insert|F10|F11|F12)$ ]] || { err "use: fx key Home|Insert|F10|F11|F12"; return 2; }
    fx_settings_set key "$k"
    for f in "$FX_PROFILES"/*/vkBasalt.conf; do
        [[ -f "$f" ]] && sed -i "s/^toggleKey = .*/toggleKey = $k/" "$f"
    done
    for f in "$FX_PROFILES"/*/reshade.json; do
        [[ -f "$f" ]] || continue
        dir="$(jq -r .dir "$f")"
        [[ -f "$dir/ReShade.ini" ]] && ini_set "$dir/ReShade.ini" INPUT KeyOverlay "$(fx_vk "$k"),0,0,0"
    done
    log "✔ In-game shader key: $k (a game already open keeps the old one until it restarts)"
}

# fx effectskey <End|F9|None> — ReShade's "all effects on/off" key, every game
cmd_fx_effectskey() {
    local k="$1" f dir
    [[ "$k" =~ ^(End|F9|None)$ ]] || { err "use: fx effectskey End|F9|None"; return 2; }
    fx_settings_set effectsKey "$k"
    for f in "$FX_PROFILES"/*/reshade.json; do
        [[ -f "$f" ]] || continue
        dir="$(jq -r .dir "$f")"
        [[ -f "$dir/ReShade.ini" ]] && ini_set "$dir/ReShade.ini" INPUT KeyEffects "$(fx_vk "$k"),0,0,0"
    done
    log "✔ Effects on/off key: $k (a game already open keeps the old one until it restarts)"
}

# cached download: fx_cached <file> <max age s> <url>  (stale copy beats nothing)
fx_cached() {
    local f="$FX_CACHE/$1" age="$2" url="$3" tmp
    mkdir -p "$FX_CACHE"
    if [[ -s "$f" ]] && (( $(date +%s) - $(stat -c %Y "$f") < age )); then cat "$f"; return 0; fi
    # offline: the stale copy, and no new wait for an hour (curl can hang up to 20 s on a dead
    # network). With no copy at all it always tries: there is nothing else to show.
    [[ -s "$f" ]] && ! net_retry_ok "$f" && { cat "$f"; return 0; }
    tmp="$(mktemp "$f.XXXXXX")"
    if curl -fsSL --connect-timeout 5 --max-time 20 -A "$FX_UA" "$url" -o "$tmp" 2>/dev/null && [[ -s "$tmp" ]]; then
        mv "$tmp" "$f"; rm -f "$f.fail"; cat "$f"
    else
        rm -f "$tmp"; net_failed "$f"; [[ -s "$f" ]] && cat "$f"
    fi
}
# a download that just failed isn't tried again for an hour: <cache file>.fail marks when
net_failed()   { : > "$1.fail" 2>/dev/null || true; }
net_retry_ok() { [[ ! -e "$1.fail" || -n "$(find "$1.fail" -mmin +60 2>/dev/null)" ]]; }

# EffectPackages.ini → JSON [{idx,name,desc,url,repo,sub,files:[…],deny:[…],default}]
fx_packages() {
    fx_cached EffectPackages.ini 604800 "$FX_PACKAGES_URL" | tr -d '\r' | awk '
        function flush() { if (sec != "") print sec "\t" en "\t" nm "\t" ds "\t" u "\t" rp "\t" ip "\t" ef "\t" dn }
        /^\[/ { flush(); sec = substr($0, 2, length($0) - 2); en = ""; nm = ""; ds = ""; u = ""; rp = ""; ip = ""; ef = ""; dn = ""; next }
        { i = index($0, "="); if (!i) next; k = substr($0, 1, i - 1); v = substr($0, i + 1) }
        k == "Enabled" { en = v } k == "Required" { en = v } k == "PackageName" { nm = v }
        k == "PackageDescription" { ds = v } k == "DownloadUrl" { u = v } k == "RepositoryUrl" { rp = v }
        k == "InstallPath" { ip = v } k == "EffectFiles" { ef = v } k == "DenyEffectFiles" { dn = v }
        END { flush() }' \
    | jq -Rsc --slurpfile inst <(fx_installed_json) --argjson extra "$(fx_extra_packages)" \
          --argjson dirs "$(find "$FX_DIR/Shaders" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | jq -Rsc 'split("\n") | map(select(. != ""))')" '
        [split("\n")[] | select(. != "") | split("\t")
         | {idx:.[0], default:(.[1] == "1"), name:.[2], desc:.[3], url:.[4], repo:.[5],
            sub:(.[6] | sub("^\\.\\\\reshade-shaders\\\\Shaders\\\\?"; "") | gsub("\\\\"; "/")),
            files:(.[7] | split(",") | map(select(. != ""))), deny:(.[8] | split(",") | map(select(. != "")))}]
        + $extra
        # installed: recorded by fx_install_pkg, or its own folder already there (put by hand)
        | map(.sub as $s | . + {installed:((($inst[0][.idx] // null) != null) or ($s != "" and ($dirs | index($s)) != null))})'
}
fx_installed_json() { if [[ -s "$FX_DIR/packages.json" ]]; then cat "$FX_DIR/packages.json"; else echo '{}'; fi; }

# free shader packs that presets use but ReShade's installer doesn't list; same shape
# as fx_packages, merged into it. Checked by hand: repo, license, folder layout, files.
FX_EXTRA_PACKAGES='[
  {"idx":"x-niceguy", "default":false, "extra":true, "name":"NiceGuy-Shaders by Ehsan2077 (community)",
   "desc":"NGLighting (ray traced GI), lamps, volumetric fog, rim light… CC0.",
   "url":"https://github.com/mj-ehsan/NiceGuy-Shaders/archive/refs/heads/main.zip",
   "repo":"https://github.com/mj-ehsan/NiceGuy-Shaders", "sub":"NiceGuy-Shaders",
   "files":["NGLighting.fx","NiceGuy_Lamps.fx","DynamicRaindrops.fx","FastSharp.fx","HoleFiller.fx","Rim.fx","Scatter.fx","SlowSharp.fx","Volumetric Fog V2.0.fx","VolumetricFog.fx"],
   "deny":[]}]'
fx_extra_packages() { if [[ -n "${GAMING_DECK_FX_EXTRA_PACKAGES:-}" ]]; then cat "$GAMING_DECK_FX_EXTRA_PACKAGES"; else echo "$FX_EXTRA_PACKAGES"; fi; }

# download one package and merge it: shaders keep the package's sub-folder,
# textures are flattened (vkBasalt takes a single texture folder)
fx_install_pkg() {
    local idx="$1" p url sub tmp top shd tex f n=0
    p="$(fx_packages | jq -c --arg i "$idx" '.[] | select(.idx == $i)')"
    [[ -n "$p" ]] || { err "unknown shader package: $idx"; return 2; }
    url="$(jq -r .url <<<"$p")"; sub="$(jq -r .sub <<<"$p")"
    [[ "$url" == https://github.com/* || "$url" == file://* ]] || { err "unexpected download URL: $url"; return 4; }
    log "→ $(jq -r .name <<<"$p")  ($url)"
    tmp="$(mktemp -d)"
    if ! curl -fsSL --max-time 300 -A "$FX_UA" "$url" -o "$tmp/p.zip" || ! bsdtar -xf "$tmp/p.zip" -C "$tmp"; then
        rm -rf "$tmp"; err "download failed: $url"; return 4
    fi
    top="$(find "$tmp" -mindepth 1 -maxdepth 1 -type d | head -1)"
    shd="$(find "$top" -type d -iname Shaders | awk '{ print length, $0 }' | sort -n | head -1 | cut -d' ' -f2-)"
    tex="$(find "$top" -type d -iname Textures | awk '{ print length, $0 }' | sort -n | head -1 | cut -d' ' -f2-)"
    mkdir -p "$FX_DIR/Shaders/$sub" "$FX_DIR/Textures"
    if [[ -n "$shd" ]]; then cp -Rf "$shd"/. "$FX_DIR/Shaders/$sub/"
    else find "$top" -type f \( -name '*.fx' -o -name '*.fxh' \) -exec cp -f {} "$FX_DIR/Shaders/$sub/" \; ; fi
    [[ -n "$tex" ]] && find "$tex" -type f -exec cp -f {} "$FX_DIR/Textures/" \;
    while IFS= read -r f; do
        [[ -n "$f" ]] && find "$FX_DIR/Shaders/$sub" -type f -name "$f" -delete
    done < <(jq -r '.deny[]' <<<"$p")
    n="$(find "$FX_DIR/Shaders/$sub" -name '*.fx' | wc -l)"
    rm -rf "$tmp"
    local cur; cur="$(fx_installed_json)"
    jq --arg i "$idx" --arg n "$(jq -r .name <<<"$p")" --argjson t "$(date +%s)" '.[$i] = {name:$n, installed:$t}' \
        <<<"$cur" > "$FX_DIR/packages.json"
    log "  ✔ installed ($n effects in Shaders/${sub:-.})"
}

# the .fx file for an effect name, searched like ReShade does (recursively)
fx_find() { find "$FX_DIR/Shaders" -type f -iname "$1" 2>/dev/null | head -1; }

# is this game known to use anti-cheat / to be online? → JSON
# Umbral games: AreWeAntiCheatYet by name — an entry whose name starts the
# game's name counts ("World of Warcraft" → "World of Warcraft: Forever (beta)")
fx_online_by_name() {
    local n; n="$(fx_norm "$1")"
    fx_cached awacy.json 604800 "$AWACY_URL" | jq -c --arg n "$n" '
        def norm: ascii_downcase | gsub("[™®©]"; "") | gsub("[^a-z0-9]+"; "");
        [.[] | (.name | norm) as $a | select(($a | length) >= 8 and ($n | startswith($a))) | select(.anticheats | length > 0)]
        | sort_by(-(.name | length)) | first
        | if . then {anticheats, multiplayer:true, awacyStatus:.status, level:"anticheat"}
          else {anticheats:[], multiplayer:false, awacyStatus:null, level:"none"} end' 2>/dev/null \
        || echo '{"anticheats":[],"multiplayer":false,"awacyStatus":null,"level":"none"}'
}

fx_online() {
    local id="$1" aw cats
    aw="$(fx_cached awacy.json 604800 "$AWACY_URL" | jq -c --arg id "$id" \
          '[.[] | select((.storeIds.steam // "") == $id)] | first // null | if . then {anticheats, status} else null end' 2>/dev/null)"
    cats="$(fx_cached "store-$id.json" 604800 "$STEAM_STORE_API?appids=$id&filters=categories&l=english" \
            | jq -c --arg id "$id" '[.[$id].data.categories[]? | .id]' 2>/dev/null)"
    jq -nc --argjson aw "${aw:-null}" --argjson c "${cats:-[]}" '
        ($c | index(8) != null) as $vac
        | ([$c[] | select(. == 1 or . == 9 or . == 27 or . == 36 or . == 38 or . == 49)] | length > 0) as $mp
        | {anticheats:((($aw // {}).anticheats // []) + (if $vac then ["VAC"] else [] end) | unique),
           multiplayer:$mp, awacyStatus:(($aw // {}).status // null)}
        | .level = (if (.anticheats | length) > 0 then "anticheat" elif .multiplayer then "online" else "none" end)'
}

# can vkBasalt reach this game? → JSON {ok, route, reason}
fx_route() {
    local key="$1" p env
    p="$(profile_get "$key")"; env="$(jq -r '.env | to_entries | map("\(.key)=\(.value)") | join(" ")' <<<"$p")"
    if [[ "$key" == umbral:* ]]; then
        jq -nc '{ok:true, route:"vulkan", reason:"Umbral runs it with umu-Proton: D3D9–12 goes through DXVK/VKD3D (Vulkan). A 2D game drawn with GDI (RPG Maker XP…) takes no shaders at all."}'
    elif [[ "$key" != steam:* ]]; then
        jq -nc '{ok:false, route:"none", reason:"Only Steam and Umbral games can get shaders."}'
    elif [[ "$env" =~ PROTON_USE_WINED3D=1 ]]; then
        jq -nc '{ok:false, route:"wined3d", reason:"PROTON_USE_WINED3D=1 draws with OpenGL: vkBasalt only works on Vulkan. Remove it from ENV."}'
    else
        jq -nc '{ok:true, route:"vulkan", reason:"Under Proton, D3D9–12 is drawn through DXVK/VKD3D (Vulkan), so vkBasalt applies; a native Linux game only if it renders with Vulkan (not OpenGL)."}'
    fi
}

# fx status [key] → install state, GPU, and (with a key) route, online risk, current preset
# which route suits a game, and why: {pick: reshade|vkbasalt|none, reasons:[…]}
# Anti-cheat games whose anti-cheat accepts plain ReShade (the build without add-ons, which is what
# "fx reshade install" gets): Steam app id → why we know. Only games where it is established.
FX_RESHADE_AC_OK='{"1245620":"Elden Ring: popular ReShade presets (e.g. Nexus \"Unreal ReShade\") are played online with Easy Anti-Cheat on"}'
fx_advice() {   # key exes-json online-json report-json
    local key="$1" exes="$2" online="$3" cur="$4" native=""
    if [[ "$(jq length <<<"$exes")" == 0 && "$key" == steam:* ]]; then
        # no .exe: a native Linux build — Vulkan or OpenGL decides
        local dir f; dir="$(steam_game_dir "${key#steam:}")"
        if [[ -d "$dir" ]]; then
            native=opengl
            while IFS= read -r f; do
                [[ "$(head -c 4 "$f" 2>/dev/null)" == $'\x7fELF' ]] || continue
                grep -qa 'libvulkan\.so' "$f" && { native=vulkan; break; }
            done < <(find "$dir" -maxdepth 3 -type f -size +500k \( -perm -u+x -o -name '*.so*' \) 2>/dev/null | head -40)
        fi
    fi
    jq -nc --argjson exes "$exes" --argjson online "${online:-null}" --argjson cur "${cur:-null}" --arg native "$native" \
        --argjson acok "$FX_RESHADE_AC_OK" --arg id "${key#steam:}" '
        ($exes[0].api // "unknown") as $api
        | (($online // {}).level // "none") as $risk
        | $acok[$id] as $acwhy
        | ([($cur // {}).skipped[]? | select(.why | test("depth"))] | length) as $depth
        | if $native == "vulkan" then {pick:"vkbasalt", reasons:["Native Linux build that draws with Vulkan: vkBasalt is the only one that can hook it (ReShade needs a Windows game)."]}
          elif $native == "opengl" then {pick:"none", reasons:["Native Linux build that draws with OpenGL: neither vkBasalt (Vulkan only) nor ReShade (Windows only) can hook it."]}
          elif $api == "gdi" then {pick:"none", reasons:["2D game drawn with GDI (RPG Maker style): no shader tool can hook it."]}
          elif $api == "vulkan" then {pick:"vkbasalt", reasons:["The game renders with Vulkan: ReShade'"'"'s DLL can'"'"'t hook it here, vkBasalt can."]}
          elif $risk == "anticheat" and $acwhy != null then {pick:"reshade", reasons:[
                "Anti-cheat (\(($online.anticheats // []) | join(", "))) that accepts plain ReShade: \($acwhy).",
                "Use Gaming Deck'"'"'s ReShade (no add-ons build) and IMPORT the preset; skip the DLL some presets ship.",
                "vkBasalt is not recommended here: with converted presets this game can stay on a white screen."]}
          elif $risk == "anticheat" then {pick:"vkbasalt", reasons:[
                "Online game with anti-cheat (\(($online.anticheats // []) | join(", "))): neither is safe there.",
                "If you use one anyway, vkBasalt is the lighter touch: a Vulkan layer, no DLL or files in the game folder."]}
          else {pick:"reshade", reasons:(
                ["\(if $api == "dxgi" then "DirectX 10–12" elif $api == "d3d9" then "DirectX 9" elif $api == "opengl32" then "OpenGL" else "A Windows game" end) under Proton: ReShade itself runs presets exactly as made, depth effects included, with its in-game menu to tweak them."]
                + (if $depth > 0 then ["Your current preset has \($depth) depth effect(s) vkBasalt has to skip."] else [] end)
                + (if $risk == "online" then ["Has online modes without anti-cheat: fine for single-player; check the game'"'"'s rules online."] else [] end)
                + ["vkBasalt also works (via DXVK/VKD3D) if you prefer nothing in the game folder; presets get converted and lose depth effects."])}
          end'
}
