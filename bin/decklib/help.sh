# shellcheck shell=bash
# ---------------------------------------------------------------------------
usage() {
    cat <<EOF
gaming-deck — game profiles, visual shaders and gaming status for Steam and Umbral (Arch/CachyOS)
Usage: gaming-deck <command> [args]

  ui                            Open Gaming Deck

Maintain
  proton status | install [tag] GE-Proton here and the latest release · install it (checksum-verified)
  cleanscan / clean <id>        Game clean-up: shaders prefixes protons
  export [file]                 Backup of the game profiles, looks and settings
  history                       Operation history (JSON)
  pickfile <title> [filter]     File chooser (zenity)
  version / selfcheck / selfupdate   Installed version · newer one on GitHub? · update Gaming Deck itself
  migrate                       Bring the game data over from Control Deck and fix what pointed at it

Gaming
  games                         Installed games (Steam) with profile/launch/Proton state (JSON)
  studio <key> [title]          FX Studio, editor, comparisons and combined profiles
  minimal <key>                 skip Gaming Deck settings on the next launch
  gstatus                       gamemode, CPU governor, vm.max_map_count, running games (JSON)
  gprofile get|set|reset <key>  Per-game profile: gamemode mangohud overlay ionice nice env prefix args
  run [--profile <key>] -- cmd  Launch a game with its profile (Steam: "gaming-deck run %command%").
                                Steam games with a Crisol ME3 profile start through ME3 (crisol --launch-command)
  steamwrap <appid> on|off      Launch a Steam game through Gaming Deck (Steam must be closed)
  steamapply <appid> [wrap=on|off] [proton=<tool|default>] [--close]
                                Both at once; --close shuts Steam down for it and starts it again (never mid-game)
  compattools                   Proton versions Steam can use (JSON)
  steamcompat <appid> <tool|default>   Proton version for a game (Steam must be closed)
  protondb <appid…>             ProtonDB summary per game, cached 24 h (JSON)
  gamejoin                      Join the gamemode group (one-time, pkexec)
  pdbindex update [--force]|status   Index ProtonDB's open data (all games' launch options)
  gsuggest <appid>              Launch options players use for a game, with shares (JSON)
  gtips <appid…> / gseen <key>  Suggestion counts per game · mark a new game as seen
  gplay <key>                   Start a game (steam:<appid> via Steam, umbral:<id> via Umbral)
  shadercache                   Shader caches per game + driver caches, stale/orphan detection (JSON)
  shaderclean <target> [part]   steam:<appid> [driver|all] · orphans · stale · global:<id>
  bench get|set|run|restore|clear steam:<appid> …   A/B benchmark with MangoHud frame logs
  prefixes                      Wine/Proton prefixes (Steam, Heroic, Faugus, Bottles, standalone) (JSON)
  prefix backup|clone|delete <path> [dest|--no-backup] · prefix restore <backup> <dest> · prefix backups
  fx status [key] | install | packages | package <idx> | search <name> | presets <sfx id> | key <Home|Insert|F10|F11|F12>
  fx link add|note|rm|get steam:<appid> <url> [label|notes]   Save a preset page (Nexus…) for a game, even before installing it
  fx scan [--cached] / fx autoinstall [key…]   Every game: best preset + ReShade compatibility; set up ReShade for the eligible ones
     fx set <key> builtin:<sharpen|sharpen-aa|fxaa|clarity> | sfx:<preset id> | off   Visual shaders (vkBasalt)
  uilang [en|es]                The GUI's language (default: the system's)
  playing [quiet|lite on|off]   While playing: hold notifications · Hyprland without animations/blur/shadows
  iosched <key>                 The game's disk and I/O scheduler (does IO PRIORITY do anything there?)
  gstop umbral:<id>             Close an Umbral game (Umbral 0.11+)
  mods <game>                   The game's mods in Crisol (count, profile, applied, updates, loader)
  mopen <game> / mplay <game>   Open the game in Crisol / play it with its mods
  mapply <game> [profile]       Apply the game's mods in Crisol (switching profile first; 3 = the game is open)
  mcheck <game>                 Look for newer versions of its mods on Nexus (through Crisol)
  cover set <game> <image> | clear <game>   A cover of your own for the library (PNG, JPEG or WebP)
  mlist <game>                  Its mods in Crisol, in load order (name, version, on/off)
  mtoggle <game> <uid> on|off   Switch one of its mods on or off in Crisol's active profile (then mapply)
  mchecked <game>               The mods were checked after Steam updated the game: drop Crisol's warning
  uopts umbral:<id>             An Umbral game's options (Umbral 0.12+)
  uset umbral:<id> k=v …        Change them: gamemode=on fps_limit=120 env.NAME=value (env.NAME= removes)
  sessions [N|on|off]           Last game sessions (temps, load, power) · turn the end-of-game summary on/off
  upscale <steam:id>            FSR 4 / DLSS / XeSS upgrades this game, GPU and Proton allow (JSON)
  sched status|start|stop|playing|boot|nopassword …   CPU scheduler (sched-ext via scxctl): now, while playing, at boot
  gaming-import <backup.json>   Add the game profiles, looks and settings of a backup (only what's missing here)
  gaudit [fix <key|all>]        Check game profiles for this PC (other GPU vendor's variables, shaders not set up here)
  session <pid> <key>           For launchers like Umbral: TEMPS + scheduler while <pid> runs
  hook <umbral:id>              For Umbral: env (ReShade/vkBasalt) + TEMPS for a game it launches (JSON)
  temps [pid] / overlay [pid]   CPU/GPU °C · on-screen temperature line until <pid> exits (no pid: 10 s preview)
  panel [toggle|key <KEY|off>|toast on|off|status]   In-game panel (F6): achievements, guides, notes over the game
  ovgames                       Installed Steam games with achievements progress and wiki (JSON, for OVERLAY)
  ingame / ach <appid>          The Steam game being played · its achievements from Steam's own cache (JSON)
  wiki <appid> [search <text>|page <title>|set <url>|clear]   The game's Fandom wiki (MediaWiki API, CC BY-SA)
  guides <appid> / gopen <url>  Guide links (EliteGuías, Fextralife, Steam guides, wiki) · open one in the browser
  web open <https://…> [--slot S] [--fallback U] [--reuse] | show [S]|hide|toggle|close|state   Guides in a tabbed browser over the game
  notes <appid> [set <text>]    Your notes for a game
  health                        Gaming health: multilib, GPU driver, Vulkan, 32-bit libraries, with fix commands (JSON)
EOF
}

# run a subcommand and notify its outcome
with_notify() {
    local ok_title="$1" fail_title="$2" label="$3"; shift 3
    "$@"; local rc=$?
    if [[ $rc -eq 0 ]]; then notify "$ok_title" "$label"
    else notify "$fail_title" "$label"; fi
    return $rc
}

need() { [[ -n "$1" ]] || { err "$2"; exit 2; }; }
