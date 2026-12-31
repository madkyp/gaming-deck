# shellcheck shell=bash
# --- upscaler upgrades (GE-Proton / Proton-CachyOS) -----------------------------
# Their `proton` reads PROTON_FSR4_UPGRADE (amdxcffx64.dll 4.x: a game's FSR 3.1
# DX12 runs as FSR 4 — RDNA4; GE also has PROTON_FSR4_RDNA3_UPGRADE),
# PROTON_DLSS_UPGRADE (newest nvngx_dlss*) and PROTON_XESS_UPGRADE (newest
# libxess*), downloading the DLLs from the proton-upscalers manifest. Only DLLs a
# game ships can be swapped: FSR 2/3.0 built into the .exe can't.
compat_tool_dir() {   # internal tool name → folder with its `proton`
    local r f
    for r in "$(steam_root)/compatibilitytools.d" "$HOME/.steam/root/compatibilitytools.d" /usr/share/steam/compatibilitytools.d; do
        for f in "$r"/*/compatibilitytool.vdf; do
            [[ -f "$f" ]] || continue
            [[ "$(compat_tool_name "$f")" == "$1" ]] && { dirname "$f"; return 0; }
        done
    done
    return 1
}

# upscale <steam:id> → what the game ships, what this GPU/Proton allow, what's on
cmd_upscale() {
    local key="$1" id dir cfg tool tdir="" vars="" gen name p
    [[ "$key" == steam:* ]] || { err "use: upscale steam:<appid>"; return 2; }
    id="${key#steam:}"; dir="$(steam_game_dir "$id")"
    cfg="$(steam_root)/config/config.vdf"
    tool="$( [[ -f "$cfg" ]] && vdf_get "$cfg" "$COMPAT_MAPPING/$id" name)"
    [[ -z "$tool" && -f "$cfg" ]] && tool="$(vdf_get "$cfg" "$COMPAT_MAPPING/0" name)"
    [[ -n "$tool" ]] && tdir="$(compat_tool_dir "$tool")"
    [[ -n "$tdir" && -f "$tdir/proton" ]] && vars="$(grep -oE 'PROTON_(FSR4_UPGRADE|FSR4_RDNA3_UPGRADE|DLSS_UPGRADE|XESS_UPGRADE|FSR4_INDICATOR|DLSS_INDICATOR|USE_OPTISCALER)' "$tdir/proton" | sort -u | paste -sd ' ')"
    name="$(gpu_name)"; gen="$(jq -rn --arg g "$name" "$JQ_GPU_GEN"' $g | gpu_gen')"
    p="$(profile_get "$key")"
    jq -nc --arg tool "$tool" --arg vars "$vars" --arg gpu "$name" --arg gen "$gen" --arg vendor "$(gpu_vendor)" \
        --argjson env "$(jq -c '.env // {}' <<<"$p")" --argjson online "$(fx_online "$id" 2>/dev/null || echo null)" \
        --argjson ships "$(
            # any of the names given (FidelityFX SDK 1: amd_fidelityfx_dx12.dll; SDK 2, FSR 3.1.4+:
            # amd_fidelityfx_upscaler_dx12.dll + amd_fidelityfx_loader_dx12.dll — KCD2 ships these)
            f() { [[ -d "$dir" ]] || { echo false; return; }
                  local n a=(); for n in "$@"; do a+=(-o -iname "$n"); done
                  find "$dir" -maxdepth 12 -type f \( "${a[@]:1}" \) 2>/dev/null | grep . >/dev/null && echo true || echo false; }
            jq -nc --argjson fsrdx "$(f amd_fidelityfx_dx12.dll amd_fidelityfx_upscaler_dx12.dll amd_fidelityfx_loader_dx12.dll)" \
                   --argjson fsrvk "$(f amd_fidelityfx_vk.dll amd_fidelityfx_upscaler_vk.dll amd_fidelityfx_loader_vk.dll)" \
                   --argjson dlss "$(f 'nvngx_dlss*.dll')" --argjson xess "$(f 'libxess*.dll')" --argjson fsr2 "$(f 'ffx_fsr2_api*.dll')" \
                   '{fsr31dx12:$fsrdx, fsr31vk:$fsrvk, dlss:$dlss, xess:$xess, fsr2:$fsr2}')" '
        ($vars | split(" ")) as $v
        | ($gpu | ascii_downcase | test("rtx")) as $rtx
        | {proton:{tool:(if $tool == "" then null else $tool end),
                   supports:($v | map(select(endswith("_UPGRADE")) | sub("^PROTON_"; "") | sub("_UPGRADE$"; "") | ascii_downcase))},
           gpu:{name:$gpu, vendor:$vendor, gen:$gen}, ships:$ships}
        | .options = [
            {id:"fsr4", var:"PROTON_FSR4_UPGRADE", label:"FSR 4",
             why:(if (.ships.fsr31dx12 | not) and .ships.fsr31vk then "The game ships FSR 3.1 for Vulkan; the FSR 4 upgrade is DirectX 12 only."
                  elif (.ships.fsr31dx12 | not) then "The game doesn'"'"'t ship FSR 3.1 as a DLL (FSR 2/3.0 inside the .exe can'"'"'t be swapped)."
                  elif $vendor != "amd" then "FSR 4 runs on AMD Radeon RX 9000 (RDNA4) — not on this GPU."
                  elif ($gen == "amd:4") and ($v | index("PROTON_FSR4_RDNA3_UPGRADE") | not) then "RX 7000 (RDNA3) needs GE-Proton'"'"'s RDNA3 variant."
                  elif ($gen != "amd:5" and $gen != "amd:4") then "FSR 4 needs a Radeon RX 9000 (RDNA4) or RX 7000 with GE-Proton."
                  elif ($v | index("PROTON_FSR4_UPGRADE") | not) then "This game'"'"'s Proton can'"'"'t do it: pick GE-Proton or Proton-CachyOS in PROTON."
                  else null end)},
            {id:"optifsr4", var:"PROTON_USE_OPTISCALER", label:"FSR 4 via OptiScaler",
             why:(if (.ships | (.dlss or .xess or .fsr31dx12 or .fsr31vk or .fsr2) | not) then "OptiScaler needs the game to offer DLSS, XeSS or FSR 2/3.1 to take over — none found."
                  elif $vendor != "amd" or $gen != "amd:5" then "FSR 4 through OptiScaler is offered on Radeon RX 9000 (RDNA4)."
                  elif (($online // {}).level // "none") == "anticheat" then "Online game with anti-cheat: OptiScaler hooks the game, not worth a ban."
                  elif ($v | index("PROTON_USE_OPTISCALER") | not) or ($v | index("PROTON_FSR4_UPGRADE") | not) then "This game'"'"'s Proton can'"'"'t do it: pick GE-Proton or Proton-CachyOS in PROTON."
                  else null end)},
            {id:"dlss", var:"PROTON_DLSS_UPGRADE", label:"DLSS (newest)",
             why:(if (.ships.dlss | not) then "The game doesn'"'"'t ship DLSS."
                  elif ($rtx | not) then "DLSS needs an NVIDIA RTX card."
                  elif ($v | index("PROTON_DLSS_UPGRADE") | not) then "This game'"'"'s Proton can'"'"'t do it: pick GE-Proton or Proton-CachyOS in PROTON."
                  else null end)},
            {id:"xess", var:"PROTON_XESS_UPGRADE", label:"XeSS (newest)",
             why:(if (.ships.xess | not) then "The game doesn'"'"'t ship XeSS."
                  elif ($v | index("PROTON_XESS_UPGRADE") | not) then "This game'"'"'s Proton can'"'"'t do it: pick GE-Proton or Proton-CachyOS in PROTON."
                  else null end)}]
        | .options |= map(. + {available:(.why == null),
                               var:(if .id == "fsr4" and $gen == "amd:4" then "PROTON_FSR4_RDNA3_UPGRADE" else .var end)}
                          # what the chip writes to the profile ENV
                          | . + {set:(if .id == "optifsr4" then
                                        {PROTON_USE_OPTISCALER:"1", PROTON_FSR4_UPGRADE:"1",
                                         PROTON_OPTISCALER_CONFIG:"Upscalers.Dx12Upscaler=fsr31;Upscalers.Dx11Upscaler=fsr31_12;Upscalers.VulkanUpscaler=fsr31_12"}
                                      else {(.var):"1"} end)}
                          | . + {on:($env[.var] == "1")})
        | .preferDirect = ((.options[] | select(.id == "fsr4") | .available) and (.options[] | select(.id == "optifsr4") | .available))
        | .indicators = {fsr4:($v | index("PROTON_FSR4_INDICATOR") != null), dlss:($v | index("PROTON_DLSS_INDICATOR") != null)}'
}
