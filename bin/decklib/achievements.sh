# shellcheck shell=bash
# --- in-game panel (F6): achievements, guides, notes -----------------------------
# A Quickshell layer over the game, like TEMPS: nothing is loaded into the
# game's process, so it is the same for games with anti-cheat (EAC, BattlEye…).
# Achievements come from the files the Steam client itself keeps up to date in
# appcache/stats (no Web API key); global rarity from Steam's public, keyless
# GetGlobalAchievementPercentagesForApp. Guides: the game's Fandom wiki through
# its MediaWiki API (text under CC BY-SA, shown with its source), and links
# that open in the browser (EliteGuías, Steam guides): their content is never
# copied, as their terms ask.
PANEL_QML="${GAMING_DECK_PANEL_QML:-$HOME/.config/quickshell/gaming-deck-panel/shell.qml}"
PANEL_SETTINGS="$GAMING_DIR/panel.json"
NOTES_DIR="$GAMING_DIR/notes"
ACH_CACHE="$CACHE_HOME/gaming-deck/ach"
WIKI_CACHE="$CACHE_HOME/gaming-deck/wiki"
WIKI_MAP="$GAMING_DIR/wiki.json"
STEAM_API="${GAMING_DECK_STEAM_API:-https://api.steampowered.com}"
FANDOM_FMT="${GAMING_DECK_FANDOM_FMT:-https://%s.fandom.com}"
DECK_UA="GamingDeck/1 (+https://github.com/madkyp/gaming-deck)"
PANEL_MARK_BEGIN="gaming-deck panel: managed by 'gaming-deck panel key'"
PANEL_MARK_END="end of gaming-deck panel"

panel_setting() {   # name default → value
    local v; v="$(jq -r --arg k "$1" 'if has($k) then .[$k] | tostring else empty end' "$PANEL_SETTINGS" 2>/dev/null)"   # (// would drop false)
    echo "${v:-$2}"
}
panel_setting_set() {   # name json-value
    mkdir -p "$GAMING_DIR"
    local cur='{}'; [[ -f "$PANEL_SETTINGS" ]] && cur="$(cat "$PANEL_SETTINGS")"
    jq --arg k "$1" --argjson v "$2" '.[$k] = $v' <<<"$cur" > "$PANEL_SETTINGS.tmp" && mv "$PANEL_SETTINGS.tmp" "$PANEL_SETTINGS"
}

# the Steam account (32-bit id) signed in: MostRecent in loginusers.vdf, else
# the one that signed in last (newer clients don't always write MostRecent)
steam_account() {
    local f s; f="$(steam_root)/config/loginusers.vdf"
    [[ -f "$f" ]] || return 0
    s="$(awk '/^\t"[0-9]+"$/ { gsub(/[\t"]/, ""); id = $0 }
              /"MostRecent"[ \t]+"1"/ { mr = id }
              /"Timestamp"/ { gsub(/[^0-9]/, "", $2); if ($2 + 0 >= ts) { ts = $2 + 0; last = id } }
              END { print (mr != "" ? mr : last) }' "$f")"
    [[ "$s" =~ ^[0-9]{17}$ ]] && echo $(( s - 76561197960265728 ))
    return 0
}
game_name() {   # appid → name from its manifest
    steam_games | awk -v i="$1" 'NR % 5 == 1 { x = $0 } NR % 5 == 2 && x == i { print; exit }'
}

# ingame → {"appid","name","pid"} of the Steam game being played ({} when none):
# the focused window's game when it is one, else the newest running game
cmd_ingame() {
    local id="" pid="" w
    if have hyprctl; then
        w="$(hyprctl activewindow -j 2>/dev/null | jq -r '.pid // empty' 2>/dev/null)"
        if [[ "$w" =~ ^[0-9]+$ && -r "${PROC_ROOT:-/proc}/$w/environ" ]]; then
            id="$(tr '\0' '\n' < "${PROC_ROOT:-/proc}/$w/environ" 2>/dev/null | sed -n 's/^SteamAppId=\([0-9]*\)$/\1/p' | head -1)"
            [[ "$id" == 0 ]] && id=""; [[ -n "$id" ]] && pid="$w"
        fi
    fi
    if [[ -z "$id" ]]; then
        read -r id pid < <(running_games | sort -t$'\t' -k2,2n | tail -1 | tr '\t' ' ')
    fi
    [[ -n "$id" ]] || { echo '{}'; return 0; }
    local since=0; [[ -d "${PROC_ROOT:-/proc}/$pid" ]] && since="$(stat -c %Y "${PROC_ROOT:-/proc}/$pid" 2>/dev/null || echo 0)"
    jq -nc --arg id "$id" --arg n "$(game_name "$id")" --argjson pid "${pid:-0}" --argjson since "${since:-0}" \
        '{appid:$id, name:(if $n == "" then null else $n end), pid:$pid, since:(if $since > 0 then $since else null end)}'
}

# global unlock percentages, cached a day (public endpoint, no key)
ach_rarity() {   # appid → path of the cached JSON (empty when unavailable)
    local f="$ACH_CACHE/$1-global.json"
    mkdir -p "$ACH_CACHE"
    if [[ ! -s "$f" || -n "$(find "$f" -mmin +1440 2>/dev/null)" ]]; then
        curl -fsSL -m 6 -A "$DECK_UA" "$STEAM_API/ISteamUserStats/GetGlobalAchievementPercentagesForApp/v2/?gameid=$1" -o "$f.tmp" 2>/dev/null \
            && jq -e '.achievementpercentages.achievements' "$f.tmp" >/dev/null 2>&1 && mv "$f.tmp" "$f"
        rm -f "$f.tmp"
    fi
    [[ -s "$f" ]] && echo "$f"
    return 0
}

# ach <appid> → this account's achievements for the game (JSON)
cmd_ach() {
    local id="$1" acc stats lang
    [[ "$id" =~ ^[0-9]+$ ]] || { err "use: ach <appid>"; return 2; }
    have python3 || { echo '{"error":"python"}'; return 0; }
    stats="$(steam_root)/appcache/stats"; acc="$(steam_account)"
    lang="english"; [[ "$(cmd_uilang)" == es ]] && lang="spanish"
    python3 - "$stats" "${acc:-}" "$id" "$lang" "$(ach_rarity "$id")" <<'PY'
import json, os, struct, sys, glob
stats, acc, app, lang, rar = sys.argv[1:6]

def kv(b, i=0):
    # Steam's binary KeyValues: type byte, NUL-terminated key, value; 8 closes a block
    d = {}
    while i < len(b):
        t = b[i]; i += 1
        if t == 8: return d, i
        j = b.index(0, i); k = b[i:j].decode('utf-8', 'replace'); i = j + 1
        if t == 0: v, i = kv(b, i)
        elif t == 1: j = b.index(0, i); v = b[i:j].decode('utf-8', 'replace'); i = j + 1
        elif t in (2, 4, 6): v = struct.unpack_from('<i', b, i)[0]; i += 4
        elif t == 3: v = struct.unpack_from('<f', b, i)[0]; i += 4
        elif t in (7, 10): v = struct.unpack_from('<Q', b, i)[0]; i += 8
        else: raise ValueError('type %d' % t)
        d[k] = v
    return d, i

def load(p):
    with open(p, 'rb') as f: return kv(f.read())[0]

schema_f = os.path.join(stats, 'UserGameStatsSchema_%s.bin' % app)
if not os.path.isfile(schema_f):
    print(json.dumps({'appid': app, 'error': 'noschema'})); sys.exit()
user_f = os.path.join(stats, 'UserGameStats_%s_%s.bin' % (acc, app)) if acc else ''
if not (user_f and os.path.isfile(user_f)):
    # no account found: the newest stats file of this game
    c = sorted(glob.glob(os.path.join(stats, 'UserGameStats_*_%s.bin' % app)), key=os.path.getmtime)
    user_f = c[-1] if c else user_f
try:
    sch = load(schema_f)[app]
    user = load(user_f).get('cache', {}) if user_f and os.path.isfile(user_f) else {}
except Exception as e:
    print(json.dumps({'appid': app, 'error': 'parse', 'detail': str(e)})); sys.exit()
pct = {}
if rar:
    try:
        for a in json.load(open(rar))['achievementpercentages']['achievements']:
            pct[a['name']] = float(a['percent'])
    except Exception: pass

def txt(d, k):
    v = (d or {}).get(k)
    if isinstance(v, dict): return v.get(lang) or v.get('english') or ''
    return v or ''

items = []
for bid, blk in sch.get('stats', {}).items():
    bits = blk.get('bits') if isinstance(blk, dict) else None
    if not isinstance(bits, dict): continue
    ub = user.get(bid, {}) if isinstance(user.get(bid), dict) else {}
    data = ub.get('data', 0) & 0xFFFFFFFF
    times = ub.get('AchievementTimes', {}) or {}
    for b, a in bits.items():
        disp = a.get('display', {}) or {}
        got = bool(data >> int(b) & 1)
        icon = disp.get('icon' if got else 'icon_gray') or disp.get('icon') or ''
        items.append({
            'id': a.get('name', ''), 'name': txt(disp, 'name'), 'desc': txt(disp, 'desc'),
            'nameEn': (disp.get('name') or {}).get('english', '') if isinstance(disp.get('name'), dict) else txt(disp, 'name'),
            'hidden': bool(int(disp.get('hidden', 0) or 0)), 'unlocked': got,
            'time': int(times.get(b, 0) or 0) if got else 0,
            'icon': ('https://cdn.fastly.steamstatic.com/steamcommunity/public/images/apps/%s/%s' % (app, icon)) if icon else '',
            'rarity': pct.get(a.get('name', '')),
        })
n = len(items); u = sum(1 for i in items if i['unlocked'])
print(json.dumps({'appid': app, 'game': sch.get('gamename', ''), 'lang': lang, 'total': n, 'unlocked': u,
                  'percent': round(100.0 * u / n, 1) if n else 0, 'hasRarity': bool(pct),
                  'statsFile': user_f, 'items': items}, ensure_ascii=False))
PY
}
