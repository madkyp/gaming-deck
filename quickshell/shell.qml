import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "es.js" as I18n

ShellRoot {
    FloatingWindow {
        id: win
        title: "Gaming Deck"
        implicitWidth: 1180
        implicitHeight: 820
        color: pal.bg
        // closing the window ends the process: a windowless instance would
        // reopen its window on every reload (each install/update of shell.qml).
        // A reload also closes the old window, but destroys this timer with it.
        onClosed: quitTimer.start()
        Timer { id: quitTimer; interval: 1500; onTriggered: Qt.quit() }

        // ---- palette (GAMING DECK): deep blue-black, cyan → violet accent ----
        QtObject {
            id: pal
            readonly property color bg:       "#07080d"
            readonly property color panel:    "#0c0e16"
            readonly property color side:     "#090b12"
            readonly property color card:     "#11141f"
            readonly property color cardHi:   "#172036"
            readonly property color border:   "#1f2638"
            readonly property color accent:   "#5eead4"
            readonly property color accentHi: "#99f6e4"
            readonly property color violet:   "#a78bfa"
            readonly property color pink:     "#f0abfc"
            readonly property color text:     "#e2e8f0"
            readonly property color dim:      "#94a3b8"
            readonly property color ok:       "#4ade80"
            readonly property color bad:      "#fb7185"
            readonly property color sky:      "#38bdf8"
            readonly property color amber:    "#fbbf24"
            readonly property color logBg:    "#05060a"
        }
        readonly property string mono: "JetBrainsMono Nerd Font"
        readonly property string home: Quickshell.env("HOME")
        property string scriptPath: Quickshell.env("GAMING_DECK_BIN") || (home + "/.local/bin/gaming-deck")
        // UI language: "en" or "es" (ESP/ENG in the sidebar); saved by the backend
        property string lang: "en"
        function t(s) {
            if (lang !== "es" || typeof s !== "string") return s;
            if (I18n.ES[s] !== undefined) return I18n.ES[s];
            for (var i = 0; i < I18n.PATTERNS.length; i++)
                if (I18n.PATTERNS[i][0].test(s)) return s.replace(I18n.PATTERNS[i][0], I18n.PATTERNS[i][1]);
            var m = /^([0-9][0-9\/]*)( .*)$/.exec(s);             // "6 GAMES", "2/3 READY"
            if (m && I18n.ES[m[2]] !== undefined) return m[1] + I18n.ES[m[2]];
            for (var k in I18n.ES)                                 // "REVIEWING foo…", "FAILED · 3"
                if (/[ #:·] ?$/.test(k) && k.length > 3 && s.indexOf(k) === 0) return I18n.ES[k] + s.slice(k.length);
            return s;
        }
        // GAMING_DECK_VIEW=fx|status|health|… opens straight on a section
        Component.onCompleted: {
            var v = Quickshell.env("GAMING_DECK_VIEW");
            if (v) gameView = v;
            jobs.versionProc.running = true; jobs.selfcheckProc.running = true;
            openGaming();
        }
        // the sidebar's sections: [key, glyph, label]
        readonly property var sections: [
            ["library",  "", "LIBRARY"],
            ["fx",       "", "FX"],
            ["overlay",  "\uf091", "OVERLAY"],
            ["status",   "", "STATUS"],
            ["health",   "", "HEALTH"],
            ["shaders",  "", "SHADERS"],
            ["bench",    "", "BENCH"],
            ["prefixes", "", "PREFIXES"],
            ["maint",    "", "MAINTENANCE"]]
        function tagTone(tone) { return tone === "ok" ? pal.ok : (tone === "bad" ? pal.bad : (tone === "warn" ? pal.amber : pal.sky)); }
        // "Advanced Micro Devices, Inc. [AMD/ATI] Navi 48 [Radeon RX 9070/9070 XT/9070 GRE]" → "Radeon RX 9070/9070 XT/9070 GRE"
        function shortGpu(n) {
            n = String(n || "");
            var m = /\[(Radeon[^\]]*)\]/.exec(n);
            if (m) return m[1];
            return n.replace(/^(NVIDIA Corporation|Advanced Micro Devices, Inc\.( \[AMD\/ATI\])?|Intel Corporation)\s*/, "");
        }
        function sectionTitle(k) {
            var s = sections.filter(function (x) { return x[0] === k; })[0];
            return k === "game" ? selGameName : (s ? win.t(s[2]) : "");
        }
        function goSection(k) {
            if (k === "fx") openFx(); else gameView = k;
        }
        // Gaming Deck itself: installed version, a newer one on GitHub
        property string deckVersion: ""
        property var    deckNew: ({})
        // MAINTENANCE: GE-Proton, game clean-up, backup
        property var    proton: ({})
        property var    gclean: []
        property string confirmClean: ""


        function srcColor(s) {
            switch (s) {
                case "repo":     return pal.accent;
                case "aur":      return pal.pink;
                case "flatpak":  return pal.sky;
                case "github":   return pal.amber;
                case "appimage": return pal.ok;
                case "deck":     return pal.accentHi;
                case "proton":   return pal.bad;
                default:         return pal.dim;
            }
        }
        function riskColor(r) { return r === "high" ? pal.bad : (r === "medium" ? pal.amber : pal.ok); }
        function expandHome(p) { return p.charAt(0) === "~" ? home + p.substring(1) : p; }
        function human(b) {
            if (!b) return "";
            var u = ["B", "KB", "MB", "GB", "TB"], i = 0;
            while (b >= 1024 && i < u.length - 1) { b /= 1024; i++; }
            return (i === 0 ? b : b.toFixed(b < 10 ? 1 : 0)) + " " + u[i];
        }


        // ---- gaming state -----------------------------------------------
        property string gameView: "library"
        onGameViewChanged: loadGameView()
        function loadGameView() {
            if (gameView === "status") jobs.gstatProc.running = true;
            else if (gameView === "shaders") jobs.shaderProc.running = true;
            else if (gameView === "bench") { if (selGame && fxGame) jobs.benchProc.running = true; }
            else if (gameView === "prefixes") { jobs.pfxProc.running = true; jobs.pfxBakProc.running = true; }
            else if (gameView === "health") jobs.healthProc.running = true;
            else if (gameView === "overlay") { jobs.ovStatusProc.running = true; if (!ovGames.length) jobs.ovGamesProc.running = true; }
            else if (gameView === "fx" && !jobs.fxStatProc.running) openFx();
            else if (gameView === "maint") { jobs.protonProc.running = true; jobs.gcleanProc.running = true; jobs.selfcheckProc.running = true; }
        }
        property var    games: []
        property var    ioInfo: ({})        // the selected game's disk + I/O scheduler (IO PRIORITY)
        property var    mods: ({})          // the selected game's mods in Crisol ({} = no Crisol / not there)
        property string modsProfileSel: ""  // profile picked in the MODS card ("" = the active one)
        property var    modsCheck: ({})     // last LOOK FOR UPDATES answer for this game
        property var    modsList: []        // the game's mods (name, version, on/off), in load order
        onModsChanged: modsProfileSel = ""
        property var    uopts: ({})         // an Umbral game's options (Umbral 0.12+: umbral --get); {} = read-only
        function uset(args) { runGame(["uset", selGame].concat(args), "SAVING…"); }
        // the variables of an Umbral game as "A=1 B=2" ↔ the env.X=… arguments that turn one into the other
        function uenvArgs(text) {
            var want = {}, args = [];
            text.trim().split(/\s+/).forEach(function (w) { var i = w.indexOf("="); if (i > 0) want[w.substring(0, i)] = w.substring(i + 1); });
            var have = uopts.env || {};
            Object.keys(have).forEach(function (k) { if (!(k in want)) args.push("env." + k + "="); });
            Object.keys(want).forEach(function (k) { if (have[k] !== want[k]) args.push("env." + k + "=" + want[k]); });
            return args;
        }
        property var    gstat: ({})
        property var    pdb: ({})           // ProtonDB summaries by appid
        property var    tools: []           // Proton versions Steam can use
        property var    gp: ({})            // profile being edited
        property var    gameArgs: []
        property string gameLog: ""
        // the last EXPORT / IMPORT result, shown in the BACKUP card ({} = nothing yet)
        property var    bkResult: ({})
        property string gameStatus: ""
        property string selGame: ""
        property string selGameId: ""
        property string selGameName: ""
        property string selGameSource: ""
        property string selGameLaunch: ""
        property string selGameCompat: ""
        property bool   selGameWrapped: false
        property var    selGameObj: ({})
        property bool   confirmJoin: false
        property var    sug: ({})           // launch options players use (ProtonDB open data)
        property var    tips: ({})          // suggestion count per appid
        property var    pdbStat: ({})       // local ProtonDB index status
        property var    shaders: ({})       // shader caches (per game + driver)
        property var    health: ({})        // gaming health checks
        property var    ups: ({})           // upscaler upgrades for the selected game
        property var    gaudit: ({})        // profiles vs this PC
        property var    fx: ({})            // visual shaders: install state + selected game
        property var    fxGames: []         // SweetFX DB games matching the search
        property string fxGameId: ""
        property var    fxPresets: []
        property string fxMsg: ""
        property string fxConfirm: ""       // anti-cheat games: second click applies
        property bool   fxActive: !!fx.current && !!win.gp.fx
        property bool   fxAnticheat: !!fx.online && fx.online.level === "anticheat"
        property var    fxCur: fx.current || ({})   // the applied look, never undefined while fx reloads
        property bool   fxReshade: fx.mode === "reshade"
        property bool   fxGame: selGameSource === "steam" || selGameSource === "umbral"
        property bool   fxUmbral: selGameSource === "umbral"
        property var    fxRsGame: fx.reshade ? fx.reshade.game : null
        property bool   fxReady: fxReshade ? (!!fx.reshade && fx.reshade.ready === true) : (fx.vkbasalt === true && fx.shadersInstalled === true)
        function openFx() {
            gameView = "fx"; fxConfirm = ""; fxTopFor = "";
            if (selGameSource === "steam" || selGameSource === "umbral") {
                jobs.fxStatProc.running = true;
                if (effectsPage.query === "" || fxLastGame !== selGame) { effectsPage.query = selGameName; fxLastGame = selGame; fxSearch(selGameName); }
            }
        }
        property string fxLastGame: ""
        property string fxScope: "game"     // game | library
        property string fxImportFile: ""    // archive picked for IMPORT
        property bool   fxGuideOpen: false  // FX: all steps listed (otherwise only the pending ones / a summary)
        property bool   fxDetails: false    // FX: executable, API and keys (advanced)
        property bool   fxAddLink: false    // FX: the win.t("save a preset page") field is open
        property string fxTopFor: ""
        function fxToTop() { effectsPage.contentItem.contentY = 0; }
        // the FX steps, from the game's real state: [done, title, how]
        property var    fxSteps: {
            var key = (fx.key || "Home").toUpperCase(), rs = fxReshade;
            return [
                [(rs ? "reshade" : "vkbasalt") === fx.recommended,
                 (rs ? "reshade" : "vkbasalt") === fx.recommended ? win.t("Route: ") + (rs ? "ReShade" : "vkBasalt")
                                                                  : win.t("Switch to ") + (fx.recommended === "reshade" ? "ReShade" : "vkBasalt"),
                 ((rs ? "reshade" : "vkbasalt") === fx.recommended ? win.t("The recommended one for this game. ") : win.t("Recommended here: ") + (fx.recommended === "reshade" ? "ReShade" : "vkBasalt") + ". ")
                 + win.t(((fx.advice || {}).reasons || [""])[0])],
                [fxReady, win.t("Install ") + (rs ? "ReShade" : "vkBasalt + shaders"),
                 rs ? win.t("Downloaded from reshade.me into your user folder, no password.") : win.t("From chaotic-aur (asks for your password) plus the standard shaders.")],
                fxUmbral
                ? [fx.wrapped === true, win.t("Launch it from Umbral"),
                   fx.wrapped ? win.t("Umbral asks the deck for the shaders/TEMPS each time it starts the game.")
                              : win.t("Needs Umbral 0.10.0 or newer (it asks the deck before launching): update Umbral.")]
                : [fx.wrapped === true, win.t("Launch it through Gaming Deck"),
                 fx.wrapped ? win.t("Its Steam launch options go through the deck, which loads the shaders.")
                            : (fx.steamRunning ? win.t("Close Steam, then USE IN STEAM.") : win.t("USE IN STEAM puts the deck in its launch options."))],
                [fxActive, win.t("Pick a look"),
                 fxActive ? win.t("Active: ") + fxCur.name + win.t(". Change it any time below.")
                          : ((fx.links || []).length
                             ? win.t("Your saved preset: ") + fx.links[0].label + win.t(" — open it, download the file, then IMPORT…")
                               + (fx.links[0].notes ? win.t(" Its guide, mapped to the deck, is under SAVED below.") : "")
                             : win.t("Below: a QUICK LOOK, a SweetFX DB preset (APPLY), or one from Nexus: SEARCH NEXUS → download it → IMPORT…"))],
                [fxActive && fx.wrapped === true && fxReady, win.t("Play and tweak"),
                 rs ? win.t("Launch the game and press ") + key + win.t(": ReShade's menu, tick/untick effects and move sliders (saved to this game). ")
                      + ((fx.effectsKey || "End") !== "None" ? (fx.effectsKey || "End").toUpperCase() + win.t(" switches all effects on/off. ") : "")
                      + win.t("Turn on Performance Mode once you like it. Screenshots (PRINT SCREEN): ") + (fx.shotsDir || "~/Pictures/ReShade") + "."
                    : win.t("Launch the game; ") + key + win.t(" turns the effects on/off to compare.")]
            ];
        }
        property int    fxStepsDone: fxSteps.filter(function (s) { return s[0]; }).length
        property var    fxLooks: []         // MY LOOKS: the presets this game has had (fx looks)
        property string fxLookRm: ""        // a look waiting for its second click to be removed
        property bool   lookCostConfirm: false   // the bench has results: preparing a new one clears them, second click
        // prepares BENCH to measure the look on: A without effects, B with it
        function lookCost() {
            var r = bench.results || {};
            if (benchLoadedFor === selGame && (r.A || r.B) && !lookCostConfirm) { lookCostConfirm = true; return; }
            lookCostConfirm = false;
            runGame(["bench", "lookcost", selGame, win.t("No effects")], win.t("PREPARING…"));
        }
        property var    fxImportList: []    // its presets, when there's more than one
        property var    fxScan: []          // fx scan: every game's best preset / compatibility
        property var    fxScanByKey: { var m = {}; fxScan.forEach(function (r) { m[r.key] = r; }); return m; }
        property int    fxEligible: fxScan.filter(function (r) { return r.eligible && !r.current; }).length
        function fxSearch(q) {
            if (!q || jobs.fxSearchProc.running) return;
            fxGames = []; fxPresets = []; fxGameId = ""; fxMsg = "";
            jobs.fxSearchProc.command = [scriptPath, "fx", "search", q]; jobs.fxSearchProc.running = true;
        }
        // preset list order: "new" (as SweetFX DB lists them), "downloads", "best" (downloads weighed by the review)
        property string fxSort: "new"
        function fxSorted(list, reviews, how) {
            if (how === "new") return list;
            var w = { light: 1.3, moderate: 1.0, strong: 0.6, empty: 0, old: 0 };
            function score(p) {
                if (p.shader && p.shader !== "ReShade") return -1;
                var r = reviews[p.id], d = p.downloads || 0;
                if (how === "downloads") return d;
                return d * (r ? (w[r.verdict] !== undefined ? w[r.verdict] : 0.6) : 0.8);
            }
            return list.slice().sort(function (a, b) { return score(b) - score(a) || (b.downloads || 0) - (a.downloads || 0); });
        }
        function fxLoadPresets(id) {
            fxGameId = id; fxPresets = []; fxReviews = {}; fxMsg = "Loading presets…";
            jobs.fxPresetsProc.command = [scriptPath, "fx", "presets", id]; jobs.fxPresetsProc.running = true;
        }
        // what each listed preset does (fx reviews: the most downloaded ones, cached)
        property var fxReviews: ({})
        function verdictTone(v) { return v === "light" ? "ok" : (v === "moderate" || v === "empty" || v === "old" ? "warn" : "bad"); }
        function verdictLabel(v) { return v === "light" ? win.t("LIGHT") : v === "moderate" ? win.t("MODERATE") : v === "empty" ? win.t("EMPTY") : v === "old" ? win.t("OLD FORMAT") : win.t("STRONG"); }
        function fxApply(k, label, cmd) {
            if (fxAnticheat && fxConfirm !== k) { fxConfirm = k; return; }
            fxConfirm = "";
            runGame(cmd || ["fx", "set", selGame, k], label);
        }
        property string copiedFix: ""       // fix command just copied (for feedback)
        property string confirmShader: ""   // target awaiting a second click
        property var    bench: ({})         // A/B benchmark of the selected game
        property string benchLoadedFor: ""  // game whose variants are in the editors (unsaved edits survive refreshes)
        property string pendingRun: ""      // "A"/"B": run right after the variants are saved
        property var    pfx: ({})           // Wine/Proton prefixes
        property var    pfxBackups: []
        property bool   sugExpanded: false
        property var    sugRecommended: (sug.suggestions || []).filter(function (x) { return x.recommended; })
        property var    sugOthers: (sug.suggestions || []).filter(function (x) { return x.foryou && !x.recommended; })
        property bool   gameBusy: jobs.gamesProc.running || jobs.gameProc.running || jobs.gprofProc.running

        function tierColor(t) {
            switch (t) {
                case "platinum": return "#b4c7dc";
                case "gold":     return pal.amber;
                case "silver":   return "#a6a6a6";
                case "bronze":   return "#cd7f32";
                case "borked":   return pal.bad;
                default:         return pal.dim;
            }
        }
        function gameName(id) {
            var g = games.filter(function (x) { return x.id === String(id); })[0];
            return g ? g.name : "app " + id;
        }
        function openGaming() {
            visual.refresh()
            jobs.gamesProc.running = true; jobs.gstatProc.running = true; jobs.toolsProc.running = true; jobs.pdbStatProc.running = true;
            loadGameView();
        }
        function selectGame(g) {
            steamPending = null; wrapAfterSave = false;
            selGame = g.key; selGameId = g.id; selGameName = g.name; selGameSource = g.source;
            selGameLaunch = g.launch; selGameCompat = g.compat; selGameWrapped = g.wrapped; selGameObj = g;
            gameLog = ""; if (g.source === "steam" || g.source === "umbral") jobs.gprofProc.running = true;
            ups = {}; if (g.source === "steam") jobs.upsProc.running = true;
            ioInfo = {}; if (g.source === "steam" || g.source === "umbral") { jobs.ioProc.command = [scriptPath, "iosched", g.key]; jobs.ioProc.running = true; }
            uopts = {}; if (g.source === "umbral") jobs.uoptsProc.running = true;
            mods = {}; modsCheck = {}; modsList = []; modsAsk = ""; if (g.source === "steam" || g.source === "umbral") jobs.modsProc.running = true;
            sug = {}; sugExpanded = false; if (g.source === "steam") jobs.sugProc.running = true;
            if (g.new) { jobs.seenProc.command = [scriptPath, "gseen", g.key]; jobs.seenProc.running = true; }
            fx = {}; fxConfirm = ""; if (gameView === "fx") openFx();
        }
        // is a suggestion already part of the profile being edited?
        // WINEDLLOVERRIDES is a ;-list (ReShade and loaders share it): an entry counts on its own
        function dllOverrides() { var v = envValue("WINEDLLOVERRIDES"); return v === null ? [] : String(v).split(";").filter(function (e) { return e; }); }
        function sugApplied(x) {
            if (x.kind === "env" && x.token.indexOf("WINEDLLOVERRIDES=") === 0) {
                var have = dllOverrides();
                return x.token.substring(17).split(";").every(function (e) { return have.indexOf(e) >= 0; });
            }
            if (x.kind === "env") return (" " + details.envText + " ").indexOf(" " + x.token + " ") >= 0;
            if (x.kind === "arg") return (" " + details.argsText + " ").indexOf(" " + x.token + " ") >= 0;
            if (x.token === "gamemoderun") return gp.gamemode === true;
            if (x.token === "mangohud") return gp.mangohud === true;
            return (" " + details.prefixText + " ").indexOf(" " + x.token + " ") >= 0;
        }
        // value this profile already gives to a suggested env var ("" if unset)
        // add or remove a set of VAR=value in the ENV field (saved with SAVE / PLAY)
        function toggleEnvSet(set, on) {
            var names = Object.keys(set || {});
            var rest = details.envText.split(/\s+/).filter(function (e) { return e && names.indexOf(e.split("=")[0]) < 0; });
            if (!on) names.forEach(function (n) { rest.push(n + "=" + set[n]); });
            details.envText = rest.join(" ");
        }
        // add/remove VAR=1 in the ENV field (saved with SAVE / PLAY)
        function toggleEnv(name) {
            var rest = details.envText.split(/\s+/).filter(function (e) { return e && e.split("=")[0] !== name; });
            if (envValue(name) !== "1") rest.push(name + "=1");
            details.envText = rest.join(" ");
        }
        function envValue(name) {
            var hit = details.envText.split(/\s+/).filter(function (e) { return e.split("=")[0] === name; })[0];
            return hit === undefined ? null : hit.substring(name.length + 1);
        }
        function sugLabel(x, applied, mark) {
            // Gaming Deck's own suggestions have no player share: they say whose they are
            var l = (applied ? "✓ " : mark) + x.token + "  " + (x.deck ? "· GAMING DECK" : x.pct + "%");
            if (x.installed === false) return l + win.t(" · NOT INSTALLED");
            if (x.kind === "env" && !applied) {
                var mine = envValue(x.var);
                if (mine !== null) l += win.t(" · you =") + mine;
            }
            return l;
        }
        function sugTip(x, applied) {
            if (x.deck) return (x.what ? win.t(x.what) + "\n\n" : "") + win.t(x.why) + "." + (x.needs ? "\n⚠ " + win.t(x.needs) + "." : "")
                               + (applied ? win.t(". Already in the profile.").substring(1) : win.t(". Click to add, then SAVE.").substring(1));
            var t = x.pct + win.t("% of ") + (x.basis === "similar" ? win.t("players with a GPU like yours") : (x.basis === "vendor" ? win.t("players with your GPU vendor") : "players"))
                    + win.t(" who say it works use it (") + x.n + win.t(" reports)");
            if (x.kind === "env" && x.unset !== undefined) t += "; " + x.unset + win.t("% leave it at the default");
            if (x.adapted) t += win.t("; value adapted to this PC");
            t += applied ? win.t(". Already in the profile.") : win.t(". Click to add, then SAVE.");
            // what the option does first, then how many players use it
            if (x.installed === false)
                t = win.t("Not installed on this PC: install it first, or the game won't start with it.") + "\n\n" + t.replace(win.t(". Click to add, then SAVE."), ".");
            return x.what ? win.t(x.what) + "\n\n" + t : t;
        }
        // add a suggestion to the editor (saved with SAVE, never automatically)
        function applySug(x) {
            if (sugApplied(x) || x.installed === false) return;
            if (x.kind === "env" && x.token.indexOf("WINEDLLOVERRIDES=") === 0) {
                // merged into what's there: an entry for the same DLL is replaced, the others stay
                var add = x.token.substring(17).split(";"), dlls = add.map(function (e) { return e.split("=")[0]; });
                var merged = dllOverrides().filter(function (e) { return dlls.indexOf(e.split("=")[0]) < 0; }).concat(add);
                var others = details.envText.split(/\s+/).filter(function (e) { return e && e.split("=")[0] !== "WINEDLLOVERRIDES"; });
                details.envText = others.concat(["WINEDLLOVERRIDES=" + merged.join(";")]).join(" ");
                return;
            }
            if (x.kind === "env") {
                var name = x.token.split("=")[0];
                var rest = details.envText.split(/\s+/).filter(function (e) { return e && e.split("=")[0] !== name; });
                details.envText = rest.concat([x.token]).join(" ");
            } else if (x.kind === "arg") {
                details.argsText = (details.argsText.trim() + " " + x.token).trim();
            } else if (x.token === "gamemoderun") { gpSet("gamemode", true); }
            else if (x.token === "mangohud") { gpSet("mangohud", true); }
            else { details.prefixText = (details.prefixText.trim() + " " + (x.token === "gamescope" ? "gamescope -f --" : x.token)).trim(); }
        }
        property var stHist: ({ gpuLoad: [], gpuTemp: [], cpuTemp: [], ram: [], vram: [] })
        property string confirmSched: ""    // scheduler changes that touch /etc: second click
        function durationText(sec) {
            var h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60);
            return h > 0 ? h + " h " + m + " min" : (m > 0 ? m + " min" : sec + " s");
        }
        // STATUS is live while it's on screen
        Timer {
            interval: 3000; repeat: true
            running: win.visible && win.gameView === "status"
            onTriggered: if (!jobs.gstatProc.running) jobs.gstatProc.running = true
        }
        function playtimeText(sec) {
            if (!sec) return win.t("never played");
            var h = Math.floor(sec / 3600), m = Math.round((sec % 3600) / 60);
            return (h > 0 ? h + " h " : "") + m + win.t(" min played");
        }
        function gpSet(k, v) { var o = Object.assign({}, gp); o[k] = v; gp = o; }
        function envString(e) {
            return Object.keys(e || {}).map(function (k) { return k + "=" + e[k]; }).join(" ");
        }
        function runGame(args, label) {
            // one action at a time: starting another would leave it undone and read the first one's result as its own
            if (jobs.gameProc.running) { gameStatus = "BUSY — WAIT FOR THE CURRENT ACTION"; return false; }
            gameArgs = args; gameLog = ""; gameStatus = label; confirmShader = ""; jobs.gameProc.running = true;
            return true;
        }
        // destructive shader actions need a second click on the same button
        function shaderAction(args, key, label) {
            if (confirmShader !== key) { confirmShader = key; return; }
            runGame(args, label);
        }
        function loadBench() {
            [benchmark.variantA, benchmark.variantB].forEach(function (w) {
                var x = bench[w.v] || {};
                w.label = x.label || w.v; w.env = x.env || ""; w.args = x.args || "";
                w.gm = x.gamemode || ""; w.proton = x.proton || ""; w.fxv = x.fx || "";
            });
        }
        function saveBench(extra) {
            var a = ["bench", "set", selGame];
            [benchmark.variantA, benchmark.variantB].forEach(function (w) {
                a = a.concat([w.v, "label=" + w.label.trim(), "env=" + w.env.trim(), "args=" + w.args.trim(),
                              "gamemode=" + w.gm, "proton=" + w.proton, "fx=" + w.fxv]);
            });
            runGame(a.concat(extra || []), win.t("SAVING…"));
        }
        function runBench(v) { pendingRun = v; saveBench([]); }
        function pct(v) { return v === undefined || v === null ? "" : (v > 0 ? "+" : "") + v + "%"; }
        function dateOfEpoch(e) { return e ? new Date(e * 1000).toISOString().substring(0, 10) : "?"; }
        property bool pendingPlay: false
        function playGame() {
            if (selGameSource === "steam") { pendingPlay = true; saveGameProfile(); }
            else runGame(["gplay", selGame], win.t("LAUNCHING…"));
        }
        // what needs Steam closed (launch options, Proton) goes through steamapply; with Steam open it's
        // kept here and the game page offers CLOSE STEAM AND APPLY
        property var steamPending: null     // {args, label}
        // a Steam update waiting: the game isn't started from here until Steam has it in
        property var selUpdate: (selGameObj || {}).update || null
        property var gamesToUpdate: games.filter(function (g) { return !!g.update; })
        // Steam updated a game after its mods were applied: PLAY asks first (a mod made for the old
        // version can crash it or break the save)
        readonly property bool deploymentWithoutList: mods.applied === true && mods.mods === 0
        property bool modsStale: mods.game_updated === true && mods.applied === true
                                 && ((mods.enabled !== undefined && mods.enabled !== null ? mods.enabled : mods.mods || 0) > 0)
        property string modsAsk: ""    // "play" | "mods": the PLAY waiting for an answer
        function launchChecked(kind, force) {
            if (modsStale && !force) { modsAsk = kind; return; }
            modsAsk = "";
            if (kind === "temporary") { details.runOnce(); return; }
            if (kind === "quick") { runGame(["gplay", selGame], win.t("LAUNCHING…")); return; }
            if (kind === "mods") runGame(["mplay", selGame], win.t("LAUNCHING…")); else playGame();
        }
        function agoText(e) {
            var m = Math.max(0, Math.floor((Date.now() / 1000 - e) / 60));
            var n = m < 60 ? m : m < 2880 ? Math.floor(m / 60) : Math.floor(m / 1440);
            return m < 2 ? win.t("just now")
                 : win.t(m < 60 ? "%1 min ago" : m < 2880 ? "%1 h ago" : "%1 days ago").replace("%1", n);
        }
        function updateText(u) {
            if (!u) return "";
            var pct = u.total > 0 ? Math.floor(u.done * 100 / u.total) : 0;
            return u.state === "downloading" ? win.t("updating in Steam") + " · " + pct + " %"
                 : u.state === "paused" ? win.t("update paused in Steam") + " · " + pct + " %"
                 : win.t("update waiting in Steam");
        }
        function steamDo(args, label) { steamPending = null; runGame(["steamapply", selGameId].concat(args), label); }
        // Steam updates games on its own: look again now and then while the deck is open (a quick read of its manifests)
        Timer { interval: 120000; repeat: true; running: win.visible && (win.gameView === "library" || win.gameView === "game")
                onTriggered: if (!jobs.gamesProc.running) jobs.gamesProc.running = true }
        function openSteamPage() { Qt.openUrlExternally("steam://nav/games/details/" + selGameId); }
        function saveGameProfile() {
            runGame(["gprofile", "set", selGame,
                     "gamemode=" + (gp.gamemode === true), "mangohud=" + (gp.mangohud === true),
                     "overlay=" + (gp.overlay === true), "ionice=" + (gp.ionice === true), "nice=" + (gp.nice || 0),
                     "env=" + details.envText.trim(), "prefix=" + details.prefixText.trim(), "args=" + details.argsText.trim()],
                    win.t("SAVING…"));
            // a profile only works if Steam launches the game through the deck
            if (selGameSource === "steam" && !selGameWrapped && !pendingPlay) wrapAfterSave = true;
        }
        property bool wrapAfterSave: false


        Process {
            id: studioProc
            property string gameKey: ""
            onExited: (code, status) => {
                if (gameKey !== win.selGame) return;
                details.reloadHub(); jobs.modsProc.running=true; visual.refresh()
                if (details.dirty) return
                jobs.gprofProc.running = true;
                if (win.gameView === "fx") jobs.fxStatProc.running = true;
                if (code !== 0) win.gameStatus = "FX Studio · python / pyside6";
            }
        }
        function studio(page) {
            if (studioProc.running || !fxGame) return;
            studioProc.gameKey = selGame;
            studioProc.command = [scriptPath, "studio", selGame, selGameName, String(page === undefined ? 1 : page)];
            studioProc.running = true;
        }

        // OVERLAY: the in-game panel's settings and each game's achievements / wiki
        property var    ovStatus: ({})
        property var    ovGames: []
        property string ovMsg: ""
        property string ovWikiFor: ""
        function ovRun(args, reloadGames) { jobs.ovRunProc.reload = !!reloadGames; jobs.ovRunProc.command = [win.scriptPath].concat(args); jobs.ovRunProc.running = true; }
        function ovDone() {
            if (jobs.ovRunProc.done < 0) return;
            var code = jobs.ovRunProc.done, e = jobs.ovRunProc.err; jobs.ovRunProc.done = -1;
            var args = jobs.ovRunProc.command.slice(1);
            if (code !== 0) {
                var m = /already used in Hyprland \((.*)\)/.exec(e);
                win.ovMsg = "✗ " + (m ? win.t("That key is already used in Hyprland: ") + m[1]
                                  : e.indexOf("not a key") >= 0 ? win.t("Not a key (e.g. F6, SUPER + G)")
                                  : e.indexOf("Fandom wiki address") >= 0 ? win.t("Use a Fandom wiki address, e.g. https://eldenring.fandom.com")
                                  : e.replace(/^ERROR: /, ""));
            } else if (args[0] === "panel" && args[1] === "key")
                win.ovMsg = "✔ " + (args[2] === "off" ? win.t("Key removed from Hyprland's config.") : win.t("Saved in Hyprland's config (a backup of it is kept)."));
            else if (args[0] === "gopen") win.ovMsg = "✔ " + win.t("Opened in your browser.");
            jobs.ovStatusProc.running = true;
            if (jobs.ovRunProc.reload) { win.ovWikiFor = ""; jobs.ovGamesProc.running = true; }
        }
        LibraryInfo { id: visual }
        DeckBackend { id: jobs }
        Image {
            visible: win.gameView === "library" && source.toString() !== ""
            anchors.fill: parent
            source: visual.artwork ? "file://" + visual.artwork : ""
            asynchronous: true; sourceSize.width: 24; smooth: true
            fillMode: Image.PreserveAspectCrop
            opacity: status === Image.Ready ? 0.19 : 0
            Behavior on opacity { NumberAnimation { duration: visual.motion ? 200 : 0 } }
        }

        // ---- layout: sidebar · content -----------------------------------
        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ---- sidebar ----
            DeckSidebar {}

            // ---- content ----
            ColumnLayout {
                Layout.fillWidth: true; Layout.fillHeight: true
                Layout.margins: 24
                spacing: 14
                // section title
                RowLayout {
                    Layout.fillWidth: true; spacing: 12
                    visible: win.gameView !== "game"
                    Text {
                        text: win.sectionTitle(win.gameView); color: pal.text
                        font.family: "Inter"; font.pixelSize: 23; font.bold: true; font.letterSpacing: 2
                    }
                    Rectangle {
                        Layout.preferredWidth: 46; Layout.preferredHeight: 3; radius: 2; Layout.alignment: Qt.AlignVCenter
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: pal.accent }
                            GradientStop { position: 1.0; color: pal.violet }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: win.t(win.gameStatus); color: pal.dim; font.family: win.mono
                        font.pixelSize: 11; font.letterSpacing: 2; elide: Text.ElideLeft
                    }
                }

                // Steam is open, and it rewrites its config when it exits: close it (cleanly), apply, start it again
                Rectangle {
                    Layout.fillWidth: true
                    visible: win.steamPending !== null
                    implicitHeight: spRow.implicitHeight + 18; radius: 8
                    color: Qt.rgba(0.98, 0.75, 0.14, 0.08); border.color: pal.amber; border.width: 1
                    RowLayout {
                        id: spRow; anchors.fill: parent; anchors.margins: 9; spacing: 10
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.WordWrap; color: pal.amber; font.family: win.mono; font.pixelSize: 11
                            text: win.t("⚠ Steam is open: it would undo this change when it closes. Gaming Deck can close Steam, apply it and open Steam again (not while a game is running).")
                        }
                        MiniBtn {
                            width: Math.max(170, implicitWidth); height: 30; label: win.t("CLOSE STEAM AND APPLY"); tint: pal.amber
                            on: !win.gameBusy
                            onClicked: { var p = win.steamPending; win.steamPending = null;
                                         win.runGame(["steamapply", win.selGameId].concat(p.args).concat(["--close"]), win.t("CLOSING STEAM…")); }
                        }
                        MiniBtn { width: Math.max(90, implicitWidth); height: 30; label: win.t("CANCEL"); primary: false; onClicked: win.steamPending = null }
                    }
                }

                // ---- LIBRARY ----
                // Steam has updates waiting: those games aren't started from here until they're in
                Rectangle {
                    Layout.fillWidth: true
                    visible: win.gameView === "library" && win.gamesToUpdate.length > 0
                    implicitHeight: updLibTxt.implicitHeight + 18; radius: 8
                    color: Qt.rgba(0.98, 0.75, 0.14, 0.08); border.color: pal.amber; border.width: 1
                    Text {
                        id: updLibTxt; anchors.fill: parent; anchors.margins: 9; wrapMode: Text.WordWrap
                        color: pal.amber; font.family: win.mono; font.pixelSize: 11
                        text: "\uf021 " + win.gamesToUpdate.length + win.t(" game(s) with an update in Steam: ")
                              + win.gamesToUpdate.map(function (g) { return g.name; }).join(", ")
                              + win.t(". Update them there before playing.")
                    }
                }
                // profiles that don't fit this PC (moved from the other one via BACKUP)
                Rectangle {
                    Layout.fillWidth: true
                    visible: win.gameView === "library" && (win.gaudit.issues || []).length > 0
                    implicitHeight: auditCol.implicitHeight + 16
                    radius: 8; color: "#1a150c"; border.color: pal.amber; border.width: 1
                    ColumnLayout {
                        id: auditCol
                        anchors.fill: parent; anchors.margins: 8; spacing: 4
                        RowLayout {
                            Layout.fillWidth: true; spacing: 8
                            Text {
                                Layout.fillWidth: true; wrapMode: Text.WordWrap
                                color: pal.amber; font.family: win.mono; font.pixelSize: 11; font.bold: true
                                text: win.t("CHECK FOR THIS PC — ") + (win.gaudit.issues || []).length + win.t(" setting(s) don't fit this ")
                                      + String(win.gaudit.vendor || "").toUpperCase() + win.t(" GPU or aren't set up here yet")
                            }
                            MiniBtn {
                                width: Math.max(90, implicitWidth); height: 28; label: win.t("FIX ALL"); on: !win.gameBusy
                                onClicked: win.runGame(["gaudit", "fix", "all"], win.t("ADJUSTING PROFILES…"))
                            }
                        }
                        Repeater {
                            model: win.gaudit.issues || []
                            delegate: Text {
                                required property var modelData
                                Layout.fillWidth: true; elide: Text.ElideRight
                                color: pal.text; font.family: win.mono; font.pixelSize: 10
                                text: "· " + win.gameName(String(modelData.key).replace(/^[a-z]+:/, "")) + ": "
                                      + (modelData.kind === "env" ? modelData.var + win.t(" is ") + (modelData.vendor === "mesa" ? "Mesa" : modelData.vendor.toUpperCase()) + win.t("-only → remove")
                                         : modelData.kind === "reshade" ? win.t("ReShade isn't installed in its folder on this PC → set it up")
                                         : modelData.kind === "shader" ? modelData.file + (modelData.pack ? win.t(" is missing here → install ") + modelData.pack.name
                                                                                                          : win.t(" is missing and isn't in any known pack → import the preset again"))
                                         : modelData.kind === "gamemode" ? win.t("GAMEMODE is on but GameMode isn't installed → install it")
                                         : win.t("vkBasalt isn't installed here → FX → INSTALL"))
                            }
                        }
                    }
                }
                // all the games, as covers (Steam's artwork; Umbral's own covers)
                RowLayout {
                    visible: win.gameView === "library"
                    Layout.fillWidth: true; spacing: 8
                    Field {
                        id: librarySearch
                        Layout.fillWidth: true; Layout.preferredHeight: 34
                        placeholderText: win.lang === "es" ? "Buscar juego…" : "Find a game…"
                        Keys.onEscapePressed: clear()
                    }
                    Repeater {
                        model: win.lang === "es" ? ["Todos", "Recientes", "★ Favoritos"] : ["All", "Recent", "★ Favorites"]
                        delegate: Chip {
                            required property int index
                            required property string modelData
                            label: modelData; active: library.mode === index
                            onClicked: library.mode = index
                        }
                    }
                    Chip { label: "−"; on: visual.tile > 150; onClicked: visual.tile -= 28 }
                    Chip { label: "+"; on: visual.tile < 262; onClicked: visual.tile += 28 }
                }
                GameLibrary { id: library; query: librarySearch.text }

                // ---- GAME PAGE: the game's banner, then its profile ----
                GameDetails { id: details }


                // ---- PREFIXES ----
                PrefixesPage {}

                // ---- BENCH (A/B) ----
                BenchmarkPage { id: benchmark }

                // ---- FX (visual shaders) ----
                // FX: this game / my whole library (fixed above the scrolling part)
                RowLayout {
                    Layout.fillWidth: true; spacing: 6
                    visible: win.gameView === "fx"
                    Chip {
                        label: studioProc.running ? "FX STUDIO  ●" : "✦  FX STUDIO  ↗"
                        tint: pal.accent; active: true; visible: win.fxGame
                        on: !win.gameBusy && !studioProc.running
                        onClicked: win.studio()
                    }
                    Chip { label: win.t("THIS GAME"); active: win.fxScope === "game"; onClicked: win.fxScope = "game" }
                    Chip {
                        label: win.t("MY LIBRARY") + (win.fxEligible > 0 ? "  ·  " + win.fxEligible + win.t(" to set up") : "")
                        active: win.fxScope === "library"
                        onClicked: { win.fxScope = "library"; if (win.fxScan.length === 0 && !jobs.fxScanProc.running) { jobs.fxScanProc.cached = false; jobs.fxScanProc.running = true; } }
                    }
                    Item { Layout.fillWidth: true }
                }

                FxPage { id: effectsPage }

                // ---- HEALTH ----
                HealthPage {}

                // ---- OVERLAY: the in-game panel (key, pop-ups) and what it knows of each game ----
                OverlayPage {}

                // ---- SHADERS ----
                ShaderCachePage {}

                // ---- STATUS ----
                StatusPage {}

                LogBox {
                    Layout.fillWidth: true; base: 150
                    visible: win.gameLog !== ""
                    content: win.gameLog
                }

                // ---- MAINTENANCE: GE-Proton · game clean-up · backup · Gaming Deck itself ----
                MaintenancePage {}

            }
        }
    }
}
