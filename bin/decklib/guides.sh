# shellcheck shell=bash
# --- wiki (Fandom, MediaWiki API) ---
# the wiki candidates for a game name, and how well a wiki's name fits it
wiki_candidates() {   # name → subdomains, best guess first
    python3 - "$1" <<'PY'
import re, sys, unicodedata
n = unicodedata.normalize('NFKD', sys.argv[1]).encode('ascii', 'ignore').decode().lower()
def slugs(s):
    w = re.findall(r'[a-z0-9]+', s)
    while w and re.fullmatch(r'(i{1,3}|iv|v|vi{1,3}|\d+)', w[-1]): w = w[:-1]
    return [''.join(w), '-'.join(w)] if w else []
out = []
parts = [p for p in re.split(r'\s*[:\-–—]\s+', n) if p]
for s in [n] + parts[:1] + parts[1:][-1:] + [re.sub(r'^the\s+', '', n)]:
    for c in slugs(s):
        if c and c not in out: out.append(c)
print('\n'.join(out[:8]))
PY
}
wiki_score() {   # game name · wiki name → 0..100 (share of the game's words found in the wiki's name)
    python3 - "$1" "$2" <<'PY'
import re, sys, unicodedata
a = lambda s: unicodedata.normalize('NFKD', s).encode('ascii', 'ignore').decode().lower()
stop = {'the', 'of', 'and', 'a', 'an', 'de', 'la', 'el', 'wiki', 'ii', 'iii', 'iv', 'remastered', 'edition', 'definitive', 'goty'}
w = [x for x in re.findall(r'[a-z0-9]+', a(sys.argv[1])) if len(x) > 1 and x not in stop and not x.isdigit()]
site = ''.join(re.findall(r'[a-z0-9]+', a(sys.argv[2])))
print(int(100 * sum(1 for x in w if x in site) / len(w)) if w else 0)
PY
}
wiki_get() {   # appid → {"base","name","articles"} or {} (looked up once a week when nothing fits)
    local id="$1" name map='{}' e best="" bs=0 ba=0 c info url sn arts sc
    [[ -f "$WIKI_MAP" ]] && map="$(cat "$WIKI_MAP")"
    e="$(jq -c --arg i "$id" '.[$i] // empty' <<<"$map")"
    if [[ -n "$e" ]]; then
        if [[ "$(jq -r '.base // ""' <<<"$e")" != "" || $(( $(date +%s) - $(jq -r '.checked // 0' <<<"$e") )) -lt 604800 ]]; then
            jq -c 'if .base == "" then {} else {base, name, articles} end' <<<"$e"; return 0
        fi
    fi
    name="$(game_name "$id")"; [[ -z "$name" ]] && { echo '{}'; return 0; }
    have python3 || { echo '{}'; return 0; }
    while IFS= read -r c; do
        [[ -n "$c" ]] || continue
        # -L: Fandom redirects old names (liesofp → lies-of-p); the final address is the wiki's
        info="$(curl -fsSL -m 6 -A "$DECK_UA" -w '\n%{url_effective}' \
                "$(printf "$FANDOM_FMT" "$c")/api.php?action=query&meta=siteinfo&siprop=general%7Cstatistics&format=json" 2>/dev/null)" || continue
        url="$(tail -1 <<<"$info")"; url="${url%%/api.php*}"
        sn="$(sed '$d' <<<"$info" | jq -r '.query.general.sitename // empty' 2>/dev/null)"
        arts="$(sed '$d' <<<"$info" | jq -r '.query.statistics.articles // 0' 2>/dev/null)"
        [[ -n "$sn" && "${arts:-0}" -ge 10 ]] || continue
        sc="$(wiki_score "$name" "$sn")"
        if (( sc >= 60 && (sc > bs || (sc == bs && arts > ba)) )); then best="$(jq -nc --arg b "$url" --arg n "$sn" --argjson a "$arts" '{base:$b, name:$n, articles:$a}')"; bs=$sc; ba=$arts; fi
    done < <(wiki_candidates "$name")
    mkdir -p "$GAMING_DIR"
    jq --arg i "$id" --argjson e "${best:-"{\"base\":\"\"}"}" --argjson t "$(date +%s)" '.[$i] = ($e + {checked:$t, manual:false})' <<<"$map" > "$WIKI_MAP.tmp" && mv "$WIKI_MAP.tmp" "$WIKI_MAP"
    echo "${best:-"{}"}"
}
# wiki <appid> [search <text> | page <title> | set <url> | clear]
cmd_wiki() {
    local id="$1" act="${2:-}" w base f map='{}'
    [[ "$id" =~ ^[0-9]+$ ]] || { err "use: wiki <appid> [search <text>|page <title>|set <url>|clear]"; return 2; }
    [[ -f "$WIKI_MAP" ]] && map="$(cat "$WIKI_MAP")"
    case "$act" in
        set)
            [[ "${3:-}" =~ ^https://[A-Za-z0-9.-]+\.fandom\.com(/[a-z-]+)?/?$ ]] || { err "use a Fandom wiki address, e.g. https://eldenring.fandom.com"; return 2; }
            mkdir -p "$GAMING_DIR"; base="${3%/}"
            jq --arg i "$id" --arg b "$base" --argjson t "$(date +%s)" '.[$i] = {base:$b, name:($b | sub("^https://"; "")), articles:0, checked:$t, manual:true}' <<<"$map" > "$WIKI_MAP.tmp" && mv "$WIKI_MAP.tmp" "$WIKI_MAP"
            log "✔ Wiki for $id: $base"; return 0 ;;
        clear)
            [[ -f "$WIKI_MAP" ]] && jq --arg i "$id" 'del(.[$i])' <<<"$map" > "$WIKI_MAP.tmp" && mv "$WIKI_MAP.tmp" "$WIKI_MAP"
            return 0 ;;
    esac
    w="$(wiki_get "$id")"; base="$(jq -r '.base // empty' <<<"$w")"
    case "$act" in
        "") echo "$w" ;;
        search)
            [[ -n "$base" ]] || { echo '[]'; return 0; }
            curl -fsSL -m 8 -A "$DECK_UA" -G "$base/api.php" --data-urlencode "srsearch=${3:-}" \
                --data-urlencode "action=query" --data-urlencode "list=search" --data-urlencode "srlimit=12" --data-urlencode "format=json" 2>/dev/null \
                | jq -c '[.query.search[]? | {title}]' 2>/dev/null || echo '{"error":"net"}' ;;
        page)
            [[ -n "$base" && -n "${3:-}" ]] || { echo '{}'; return 0; }
            mkdir -p "$WIKI_CACHE/$id"
            f="$WIKI_CACHE/$id/$(printf '%s' "$3" | md5sum | cut -c1-16).json"
            if [[ ! -s "$f" || -n "$(find "$f" -mmin +10080 2>/dev/null)" ]]; then
                curl -fsSL -m 10 -A "$DECK_UA" -G "$base/api.php" --data-urlencode "page=$3" --data-urlencode "action=parse" \
                    --data-urlencode "prop=text" --data-urlencode "redirects=1" --data-urlencode "disabletoc=1" --data-urlencode "format=json" 2>/dev/null \
                    | wiki_text "$base" "$(jq -r '.name // ""' <<<"$w")" > "$f.tmp" && jq -e '.text' "$f.tmp" >/dev/null 2>&1 && mv "$f.tmp" "$f"
                rm -f "$f.tmp"
            fi
            if [[ -s "$f" ]]; then cat "$f"; else echo '{"error":"net"}'; fi ;;
        *) err "use: wiki <appid> [search <text>|page <title>|set <url>|clear]"; return 2 ;;
    esac
}
# MediaWiki parse JSON (stdin) → {"title","url","text","source","license"}: readable
# text only (infoboxes, tables, navigation and references left out)
wiki_text() {   # base · wiki name
    python3 -c '
import html.parser, json, re, sys, urllib.parse
base, site = sys.argv[1], sys.argv[2]
d = json.load(sys.stdin)["parse"]
SKIP = {"aside", "table", "script", "style", "figure", "sup", "nav", "noscript", "gallery"}
VOID = {"br", "img", "hr", "input", "meta", "link", "wbr", "source", "col", "area"}
SKIPCLS = ("toc", "mw-editsection", "navbox", "reference", "gallery", "noprint", "printfooter", "mw-empty-elt", "wds-tabs", "portable-infobox", "quote")
class P(html.parser.HTMLParser):
    def __init__(s): super().__init__(); s.out = []; s.skip = 0; s.stack = []
    def handle_startendtag(s, t, a):
        if t == "br" and not s.skip: s.out.append("\n")
    def handle_starttag(s, t, a):
        cls = dict(a).get("class") or ""
        sk = t in SKIP or any(c in cls for c in SKIPCLS)
        if t in VOID:
            if t == "br" and not s.skip: s.out.append("\n")
            return
        s.stack.append(sk)
        if sk: s.skip += 1
        if s.skip: return
        if t in ("h2", "h3", "h4"): s.out.append("\n\n§ ")
        elif t == "li": s.out.append("\n• ")
        elif t in ("p", "div", "dd", "dl", "ul", "ol"): s.out.append("\n")
    def handle_endtag(s, t):
        if t in VOID or not s.stack: return
        if s.stack.pop(): s.skip -= 1; return
        if not s.skip and t in ("h2", "h3", "h4"): s.out.append("\n")
    def handle_data(s, x):
        if not s.skip: s.out.append(x)
p = P(); p.feed(d["text"]["*"])
t = re.sub(r"[ \t\r\f\v]+", " ", "".join(p.out))
t = re.sub(r" *\n *", "\n", t); t = re.sub(r"\n{3,}", "\n\n", t).strip()
if len(t) > 24000: t = t[:24000].rsplit("\n", 1)[0] + "\n…"
title = d.get("title", "")
print(json.dumps({"title": title, "url": base + "/wiki/" + urllib.parse.quote(title.replace(" ", "_")),
                  "text": t, "source": site or base, "license": "CC BY-SA 3.0"}, ensure_ascii=False))
' "$1" "$2"
}

# Fextralife's wikis of souls-likes (checked by hand: their terms forbid automated
# lookups, so nothing is probed; the site is only opened, never read)
fextra_base() {   # appid → https://<x>.wiki.fextralife.com or nothing
    local s=""
    case "$1" in
        1245620) s=eldenring ;;          2622380) s=eldenringnightreign ;;
        374320)  s=darksouls3 ;;         570940)  s=darksouls ;;
        335300|236430) s=darksouls2 ;;   814380)  s=sekiroshadowsdietwice ;;
        1627720) s=liesofp ;;            1501750) s=lordsofthefallen ;;
        1282100) s=remnant2 ;;           1888160) s=armoredcore6 ;;
        1325200) s=nioh2 ;;              1110910) s=mortalshell ;;
    esac
    [[ -n "$s" ]] && echo "https://$s.wiki.fextralife.com"
    return 0
}

# EliteGuías' own addresses for a game (worked out from its name, nothing is
# fetched): guide /guias/<l>/<initials>/<name>.php, achievements /trucos/<l>/<name>.php
# "Kingdom Come: Deliverance II" → kingdom-come-deliverance-2 · kcd2
eg_slug() {   # name → "<slug> <initials>"
    local n w slug="" ini="" words last
    n="${1//[™®©]/}"     # before iconv, which spells them out ("(TM)")
    n="$(iconv -f utf-8 -t ascii//TRANSLIT <<<"$n" 2>/dev/null || echo "$n")"
    n="$(tr '[:upper:]' '[:lower:]' <<<"$n" | sed -E "s/[^a-z0-9&' ]+/ /g; s/['™®©]//g; s/&/ /g")"
    read -ra words <<<"$n"
    last=$(( ${#words[@]} - 1 ))
    if (( last > 0 )); then
        case "${words[$last]}" in ii) words[last]=2 ;; iii) words[last]=3 ;; iv) words[last]=4 ;; esac
    fi
    for w in "${words[@]}"; do
        slug+="${slug:+-}$w"
        if [[ "$w" =~ ^[0-9]+$ ]]; then ini+="$w"; else ini+="${w:0:1}"; fi
    done
    [[ -n "$slug" ]] && echo "$slug $ini"
    return 0
}

# guides <appid> → guide sites: opened (in the overlay browser or yours), never copied.
# "search" is the address to append a search text to.
cmd_guides() {
    local id="$1" name w fx
    [[ "$id" =~ ^[0-9]+$ ]] || { err "use: guides <appid>"; return 2; }
    name="$(game_name "$id")"; w="$(wiki_get "$id")"; fx="$(fextra_base "$id")"
    local eg="" egt="" slug ini
    read -r slug ini <<<"$(eg_slug "$name")"
    if [[ -n "$slug" ]]; then
        eg="https://www.eliteguias.com/guias/${slug:0:1}/$ini/$slug.php"; egt="https://www.eliteguias.com/trucos/${slug:0:1}/$slug.php"
    fi
    jq -nc --arg id "$id" --arg n "$name" --argjson w "$w" --arg fx "$fx" --arg eg "$eg" --arg egt "$egt" --arg slug "${slug:-}" '
        ($n | @uri) as $q | ("https://www.eliteguias.com/buscar.php?q=" + $q) as $egq |
        # straight to the guide / achievements page of the game; its search when there is none
        [ {label:"EliteGuías", sub:"guide", url:(if $eg != "" then $eg else $egq end), fallback:$egq, search:($egq + "%20")},
          {label:"EliteGuías", sub:"achievements", url:(if $egt != "" then $egt else $egq + "%20logros" end), fallback:($egq + "%20logros")} ]
        + (if $fx != "" then [{label:"Fextralife", sub:"wiki", url:$fx, search:($fx + "/Special:Search?search=")}] else [] end)
        # Map Genie: the game page by name (its list of games when there is no map)
        + (if $slug != "" then [{label:"Map Genie", sub:"interactive map", url:("https://mapgenie.io/" + $slug), fallback:"https://mapgenie.io/"}] else [] end)
        + [
          {label:"Steam", sub:"community guides", url:("https://steamcommunity.com/app/" + $id + "/guides/")},
          {label:"Steam", sub:"global achievements", url:("https://steamcommunity.com/stats/" + $id + "/achievements/")} ]
        + (if ($w.base // "") != "" then [{label:"Wiki", sub:$w.name, url:$w.base}] else [] end)
        | if $n == "" then map(select(.label != "EliteGuías")) else . end'
}
# gopen <url> — open a guide in the browser (https and steam:// only)
cmd_gopen() {
    [[ "${1:-}" =~ ^(https://|steam://) ]] || { err "use: gopen <https://…>"; return 2; }
    have xdg-open || { err "xdg-open is missing"; return 4; }
    env -u LD_LIBRARY_PATH -u LD_PRELOAD setsid -f xdg-open "$1" >/dev/null 2>&1 </dev/null
    if [[ "$(cmd_uilang)" == es ]]; then notify "Abierto en el navegador" "Sal del juego (Alt+Tab) para leerlo."
    else notify "Opened in your browser" "Leave the game (Alt+Tab) to read it."; fi
}

# web open <https://…> [--slot S] [--fallback <https://…>] [--reuse] | web show [S] | hide | toggle | close | state
# Guides in a small tabbed browser over the game (bin/gaming-deck-web: GTK + WebKit
# on the overlay layer). One process keeps every page opened while playing, each in
# its tab ("slot"), so they stay where they were; without it, your browser.
WEB_PID="${GAMING_DECK_WEB_PID:-${XDG_RUNTIME_DIR:-/tmp}/gaming-deck-web.pid}"
WEB_STATE="${WEB_PID%.pid}.state"      # {"visible","current","slots":[…]}, written by the browser
WEB_CTL="${WEB_PID%.pid}.ctl"          # requests, one JSON per line (+ SIGUSR2)
OVERLAY_LAST="${WEB_PID%.pid}.last"    # what the key hid last: web | panel
web_helper() {
    [[ -n "${GAMING_DECK_WEB_HELPER:-}" ]] && { [[ -x "$GAMING_DECK_WEB_HELPER" ]] && echo "$GAMING_DECK_WEB_HELPER"; return 0; }
    local h; h="$DECK_DIR/gaming-deck-web"
    [[ -x "$h" ]] || h="$HOME/.local/bin/gaming-deck-web"
    [[ -x "$h" ]] && have python3 && python3 -c 'import gi; gi.require_version("WebKit2", "4.1"); gi.require_version("GtkLayerShell", "0.1")' 2>/dev/null \
        && echo "$h"
    return 0
}
web_running() { local p; p="$(cat "$WEB_PID" 2>/dev/null)"; [[ "$p" =~ ^[0-9]+$ ]] && [[ -d "${PROC_ROOT:-/proc}/$p" ]]; }
web_shown() { web_running && [[ "$(jq -r '.visible' "$WEB_STATE" 2>/dev/null)" == true ]]; }
web_send() {   # json → the running browser
    printf '%s\n' "$1" >> "$WEB_CTL" && kill -USR2 "$(cat "$WEB_PID")" 2>/dev/null
}
cmd_web() {
    local act="${1:-}"; shift 2>/dev/null
    case "$act" in
        close) web_running && kill "$(cat "$WEB_PID")" 2>/dev/null; rm -f "$WEB_CTL"; return 0 ;;
        toggle) web_running && kill -USR1 "$(cat "$WEB_PID")" 2>/dev/null; return 0 ;;
        hide) web_running && web_send '{"cmd":"hide"}'; return 0 ;;
        show) web_running || return 3; web_send "$(jq -nc --arg s "${1:-}" '{cmd:"show", slot:$s}')"; return 0 ;;
        state) if web_running && [[ -s "$WEB_STATE" ]]; then cat "$WEB_STATE"; else echo '{"visible":false,"slots":[]}'; fi; return 0 ;;
        open) ;;
        https://*) set -- "$act" "$@" ;;      # web <url> …: the old form, one "Web" tab
        *) err "use: web open <https://…> [--slot S] [--fallback <https://…>] [--reuse] | web show [S]|hide|toggle|close|state"; return 2 ;;
    esac
    local url="${1:-}" slot="Web" fb="" reuse=false; shift 2>/dev/null
    [[ "$url" =~ ^https:// ]] || { err "use: web open <https://…> [--slot S] [--fallback <https://…>] [--reuse]"; return 2; }
    while (( $# )); do
        case "$1" in
            --slot) slot="${2:-Web}"; shift ;;
            --fallback) [[ "${2:-}" =~ ^https:// ]] && fb="$2"; shift ;;
            --reuse) reuse=true ;;
        esac; shift
    done
    local req; req="$(jq -nc --arg u "$url" --arg s "$slot" --arg f "$fb" --argjson r "$reuse" '{cmd:"open", slot:$s, url:$u, fallback:$f, reuse:$r}')"
    if web_running; then web_send "$req"; return 0; fi
    local h; h="$(web_helper)"
    [[ -n "$h" ]] || { cmd_gopen "$url"; return; }     # webkit2gtk-4.1 / gtk-layer-shell missing
    panel_env; mkdir -p "$STATE_DIR/logs"; rm -f "$WEB_CTL"
    env -u LD_LIBRARY_PATH -u LD_PRELOAD -u SteamAppId -u SteamGameId -u SteamOverlayGameId GDK_BACKEND=wayland \
        CD_WEB_BIN="$DECK_ENTRY" GAMING_DECK_WEB_PID="$WEB_PID" \
        setsid -f "$h" --lang "$(cmd_uilang)" --request "$req" >"$STATE_DIR/logs/web.log" 2>&1 </dev/null
}

# notes <appid> [set <text>] — the player's own notes for a game
cmd_notes() {
    local id="$1" f
    [[ "$id" =~ ^[0-9]+$ ]] || { err "use: notes <appid> [set <text>]"; return 2; }
    f="$NOTES_DIR/$id.md"
    case "${2:-}" in
        "") [[ -f "$f" ]] && cat "$f"; return 0 ;;
        set) mkdir -p "$NOTES_DIR"; printf '%s' "${3:-}" > "$f.tmp" && mv "$f.tmp" "$f" ;;
        *) err "use: notes <appid> [set <text>]"; return 2 ;;
    esac
}
