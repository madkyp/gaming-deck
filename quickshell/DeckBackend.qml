import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    visible: false
    property alias gamesProc: gamesProcObject
    property alias gstatProc: gstatProcObject
    property alias toolsProc: toolsProcObject
    property alias gprofProc: gprofProcObject
    property alias gameProc: gameProcObject
    property alias sugProc: sugProcObject
    property alias pdbStatProc: pdbStatProcObject
    property alias seenProc: seenProcObject
    property alias pfxProc: pfxProcObject
    property alias pfxBakProc: pfxBakProcObject
    property alias pfxOpenProc: pfxOpenProcObject
    property alias benchProc: benchProcObject
    property alias upsProc: upsProcObject
    property alias healthProc: healthProcObject
    property alias fixCopyProc: fixCopyProcObject
    property alias ovStatusProc: ovStatusProcObject
    property alias ovGamesProc: ovGamesProcObject
    property alias ovRunProc: ovRunProcObject
    property alias langSaveProc: langSaveProcObject
    property alias steamOpenProc: steamOpenProcObject
    property alias modsProc: modsProcObject
    property alias modsCheckProc: modsCheckProcObject
    property alias uoptsProc: uoptsProcObject
    property alias ioProc: ioProcObject
    property alias fxStatProc: fxStatProcObject
    property alias fxPickProc: fxPickProcObject
    property alias fxImpListProc: fxImpListProcObject
    property alias fxScanProc: fxScanProcObject
    property alias fxSearchProc: fxSearchProcObject
    property alias fxReviewsProc: fxReviewsProcObject
    property alias fxPresetsProc: fxPresetsProcObject
    property alias copiedTimer: copiedTimerObject
    property alias shaderProc: shaderProcObject
    property alias versionProc: versionProcObject
    property alias selfcheckProc: selfcheckProcObject
    property alias protonProc: protonProcObject
    property alias gcleanProc: gcleanProcObject
    property alias coverPickProc: coverPickProcObject
    property alias importPickProc: importPickProcObject

    Process {
        id: gamesProcObject
        command: [win.scriptPath, "games"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.games = JSON.parse(text); } catch (e) { win.games = []; }
                // the open game's page follows a reload (e.g. a new cover)
                if (win.selGame) { var cur = win.games.filter(function (x) { return x.key === win.selGame; })[0]; if (cur) win.selGameObj = cur; }
                if (win.fxScan.length === 0 && !fxScanProc.running) { fxScanProc.cached = true; fxScanProc.running = true; }
                if (!gauditProc.running) gauditProc.running = true;
                win.gameStatus = win.games.length + " GAMES";
                // keep the selection in sync (launch options / Proton may have changed)
                var cur = win.games.filter(function (g) { return g.key === win.selGame; })[0];
                if (cur) { win.selGameLaunch = cur.launch; win.selGameCompat = cur.compat; win.selGameWrapped = cur.wrapped; }
                var ids = win.games.filter(function (g) { return g.source === "steam"; }).map(function (g) { return g.id; });
                if (ids.length > 0) {
                    pdbProc.command = [win.scriptPath, "protondb"].concat(ids); pdbProc.running = true;
                    tipsProc.command = [win.scriptPath, "gtips"].concat(ids); tipsProc.running = true;
                }
            }
        }
    }
    Process {
        id: pdbProc
        stdout: StdioCollector { onStreamFinished: { try { win.pdb = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: gstatProcObject
        command: [win.scriptPath, "gstatus"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.gstat = JSON.parse(text); } catch (e) { return; }
                // live history for the STATUS graphs (100 samples ≈ 5 min at 3 s)
                var h = win.stHist, g = win.gstat.gpu || {}, y = win.gstat.system || {};
                function push(a, v) { var b = a.concat([v == null ? 0 : v]); return b.length > 100 ? b.slice(b.length - 100) : b; }
                win.stHist = {
                    gpuLoad: push(h.gpuLoad, g.load), gpuTemp: push(h.gpuTemp, g.temp), cpuTemp: push(h.cpuTemp, y.temp),
                    ram: push(h.ram, y.memTotal ? 100 * y.memUsed / y.memTotal : 0),
                    vram: push(h.vram, g.vramTotal ? 100 * g.vramUsed / g.vramTotal : 0)
                };
            }
        }
    }
    Process {
        id: toolsProcObject
        command: [win.scriptPath, "compattools"]
        stdout: StdioCollector { onStreamFinished: { try { win.tools = JSON.parse(text); } catch (e) { win.tools = []; } } }
    }
    Process {
        id: gprofProcObject
        command: [win.scriptPath, "gprofile", "get", win.selGame]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.gp = JSON.parse(text); } catch (e) { win.gp = {}; }
                details.envText = win.envString(win.gp.env); details.prefixText = win.gp.prefix || ""; details.argsText = win.gp.args || ""; details.launchBaseline = details.signature();
            }
        }
    }
    Process {
        id: gameProcObject
        command: [win.scriptPath].concat(win.gameArgs)
        stdout: SplitParser { onRead: (l) => win.gameLog += l + "\n" }
        stderr: SplitParser { onRead: (l) => win.gameLog += l + "\n" }
        onExited: (c, s) => {
            win.gameStatus = c === 0 ? "DONE ✓" : (c === 3 ? "CLOSE STEAM FIRST" : "FAILED · " + c);
            if (win.gameArgs[0] === "export" || win.gameArgs[0] === "gaming-import") {
                var lines = win.gameLog.replace(/\x1b\[[0-9;]*m/g, "").trim().split("\n").filter(function (x) { return x.trim() !== ""; });
                var saved = /Backup saved to (.+)$/.exec(lines.join("\n").split("\n").filter(function (x) { return x.indexOf("Backup saved to") >= 0; })[0] || "");
                win.bkResult = { ok: c === 0, what: win.gameArgs[0] === "export" ? "export" : "import",
                                 file: saved ? saved[1].trim() : "", lines: lines.slice(-4) };
            }
            gamesProc.running = true; gstatProc.running = true; pdbStatProc.running = true;
            if (win.gameArgs[0] === "pdbindex" && win.selGameId) sugProc.running = true;
            if (win.gameArgs[0] === "shaderclean") shaderProc.running = true;
            // PLAY on a Steam game saves the editor first, then launches
            if (win.gameArgs[0] === "gprofile" && win.gameArgs[1] === "set" && win.pendingPlay) {
                win.pendingPlay = false;
                if (c === 0) { Qt.callLater(function () { win.runGame(["gplay", win.selGame], win.t("LAUNCHING…")); }); return; }
            }
            if (win.gameArgs[0] === "bench" && win.gameArgs[1] === "set" && win.pendingRun !== "") {
                var v = win.pendingRun; win.pendingRun = "";
                // started after this handler returns (restarting a Process from its own onExited is unsafe)
                if (c === 0) { Qt.callLater(function () { win.runGame(["bench", "run", win.selGame, v], win.t("RUN ") + v + "…"); }); return; }
            }
            if (win.gameArgs[0] === "bench" && win.gameArgs[1] === "lookcost" && c === 0) { win.benchLoadedFor = ""; win.gameView = "bench"; }
            if (win.gameArgs[0] === "bench") benchProc.running = true;
            if (win.gameArgs[0] === "prefix") { pfxProc.running = true; pfxBakProc.running = true; }
            if (win.gameArgs[0] === "steamcompat") upsProc.running = true;
            if ((win.gameArgs[0] === "uset" || win.gameArgs[0] === "gaudit") && win.selGameSource === "umbral") uoptsProc.running = true;
            if (win.gameArgs[0] === "fx" || (win.gameArgs[0] === "steamwrap" && win.gameView === "fx")) fxStatProc.running = true;
            if (win.gameArgs[0] === "fx" && win.fxScope === "library") { fxScanProc.cached = false; fxScanProc.running = true; }
            if (win.selGame && (!details.dirty || c === 0 && (["gprofile","steamapply"].includes(win.gameArgs[0]) || (win.gameArgs[0] === "hub" && ["apply","restore"].includes(win.gameArgs[2]))))) gprofProc.running = true;
            if (win.selGame) details.reloadHub()
            if (win.gameArgs[0]==="hub" && win.gameArgs[2]==="apply") modsProc.running=true
            if (["clean", "proton", "gaming-import", "export"].indexOf(win.gameArgs[0]) >= 0) { protonProc.running = true; gcleanProc.running = true; }
            if (["mtoggle", "mchecked", "gplay", "mplay"].indexOf(win.gameArgs[0]) >= 0 && win.selGame) modsProc.running = true;
            if (["mtoggle","gprofile","fx","mapply"].includes(win.gameArgs[0])) visual.refresh();
            if (win.gameArgs[0] === "gprofile" && win.gameArgs[1] === "set" && win.wrapAfterSave) {
                win.wrapAfterSave = false;
                if (c === 0) { Qt.callLater(function () { win.steamDo(["wrap=on"], win.t("WRAPPING…")); }); return; }
            }
            if (win.gameArgs[0] === "steamapply") {
                if (c === 3 && win.gameArgs.indexOf("--close") < 0) {
                    win.steamPending = { args: win.gameArgs.slice(2), label: win.gameStatus };
                    win.gameStatus = "STEAM IS OPEN";
                } else if (c === 5) win.gameStatus = "A GAME IS RUNNING";
                upsProc.running = true;
            }
            if (win.gameArgs[0] === "mapply") {
                modsProc.running = true;
                if (c === 3) win.gameStatus = "CLOSE THE GAME FIRST";
            }
            if (win.gameArgs[0] === "selfupdate") { versionProc.running = true; selfcheckProc.running = true; }
        }
    }
    Process {
        id: sugProcObject
        command: [win.scriptPath, "gsuggest", win.selGameId]
        stdout: StdioCollector { onStreamFinished: { try { win.sug = JSON.parse(text); } catch (e) { win.sug = {}; } } }
    }
    Process {
        id: tipsProc
        stdout: StdioCollector { onStreamFinished: { try { win.tips = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: pdbStatProcObject
        command: [win.scriptPath, "pdbindex", "status"]
        stdout: StdioCollector { onStreamFinished: { try { win.pdbStat = JSON.parse(text); } catch (e) { win.pdbStat = {}; } } }
    }
    Process { id: seenProcObject }
    Process {
        id: pfxProcObject
        command: [win.scriptPath, "prefixes"]
        stdout: StdioCollector { onStreamFinished: { try { win.pfx = JSON.parse(text); } catch (e) { win.pfx = {}; } } }
    }
    Process {
        id: pfxBakProcObject
        command: [win.scriptPath, "prefix", "backups"]
        stdout: StdioCollector { onStreamFinished: { try { win.pfxBackups = JSON.parse(text); } catch (e) { win.pfxBackups = []; } } }
    }
    Process {
        id: pfxOpenProcObject
        command: ["xdg-open", win.home + "/gaming-deck-backups/prefixes"]
    }
    Process {
        id: benchProcObject
        command: [win.scriptPath, "bench", "get", win.selGame]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.bench = JSON.parse(text); } catch (e) { win.bench = {}; }
                if (win.benchLoadedFor !== win.selGame) { win.loadBench(); win.benchLoadedFor = win.selGame; }
                benchmark.chart.requestPaint();
            }
        }
    }
    Process {
        id: upsProcObject
        command: [win.scriptPath, "upscale", win.selGame]
        stdout: StdioCollector { onStreamFinished: { try { win.ups = JSON.parse(text); } catch (e) { win.ups = {}; } } }
    }
    Process {
        id: gauditProc
        command: [win.scriptPath, "gaudit"]
        stdout: StdioCollector { onStreamFinished: { try { win.gaudit = JSON.parse(text); } catch (e) { win.gaudit = {}; } } }
    }
    Process {
        id: healthProcObject
        command: [win.scriptPath, "health"]
        stdout: StdioCollector { onStreamFinished: { try { win.health = JSON.parse(text); } catch (e) { win.health = {}; } } }
    }
    Process { id: fixCopyProcObject }
    Process {
        id: ovStatusProcObject
        command: [win.scriptPath, "panel", "status"]
        stdout: StdioCollector { onStreamFinished: { try { win.ovStatus = JSON.parse(text); } catch (e) { win.ovStatus = {}; } } }
    }
    Process {
        id: ovGamesProcObject
        command: [win.scriptPath, "ovgames"]
        stdout: StdioCollector { onStreamFinished: { try { win.ovGames = JSON.parse(text); } catch (e) { win.ovGames = []; } } }
    }
    Process {
        id: ovRunProcObject
        property bool reload: false
        property string err: ""
        stderr: StdioCollector { onStreamFinished: ovRunProc.err = text.trim() }
        onRunningChanged: if (running) { err = ""; win.ovMsg = ""; }
        onExited: function (code) { ovMsgTimer.restart(); ovRunProc.done = code; }
        property int done: -1
    }
    // the outcome once stderr is read too (it may come after the exit)
    Timer { id: ovMsgTimer; interval: 150; onTriggered: win.ovDone() }
    Process {
        id: langProc
        running: true
        command: [win.scriptPath, "uilang"]
        stdout: StdioCollector { onStreamFinished: { var l = text.trim(); if (l === "es" || l === "en") win.lang = l; } }
    }
    Process { id: langSaveProcObject }
    // the sidebar's STEAM button
    Process {
        id: steamOpenProcObject
        command: ["setsid", "-f", "steam"]
    }
    Process {
        id: modsProcObject
        command: [win.scriptPath, "mods", win.selGame]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.mods = JSON.parse(text); } catch (e) { win.mods = {}; }
                if (win.mods.mods) { modsListProc.command = [win.scriptPath, "mlist", win.selGame]; modsListProc.running = true; }
                else win.modsList = [];
            }
        }
    }
    Process {
        id: modsListProc
        stdout: StdioCollector { onStreamFinished: { try { win.modsList = JSON.parse(text); } catch (e) { win.modsList = []; } } }
    }
    // looking on Nexus takes seconds: its own process, the deck stays usable meanwhile
    Process {
        id: modsCheckProcObject
        property string forGame: ""
        command: [win.scriptPath, "mcheck", forGame]
        stdout: StdioCollector {
            onStreamFinished: {
                var r = {}; try { r = JSON.parse(text); } catch (e) { r = { error: "?" }; }
                if (modsCheckProc.forGame !== win.selGame) return;
                win.modsCheck = r; modsProc.running = true;
            }
        }
    }
    Process {
        id: uoptsProcObject
        command: [win.scriptPath, "uopts", win.selGame]
        stdout: StdioCollector { onStreamFinished: { try { win.uopts = JSON.parse(text); } catch (e) { win.uopts = {}; } } }
    }
    Process {
        id: ioProcObject
        stdout: StdioCollector { onStreamFinished: { try { win.ioInfo = JSON.parse(text); } catch (e) { win.ioInfo = {}; } } }
    }
    Process {
        id: fxStatProcObject
        command: [win.scriptPath, "fx", "status", win.selGame]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.fx = JSON.parse(text); } catch (e) { win.fx = {}; }
                fxLooksProc.command = [win.scriptPath, "fx", "looks", win.selGame]; fxLooksProc.running = true;
                // a new game (or the tab just opened) starts at the top: loading content can leave it scrolled
                if (win.fxTopFor !== win.selGame) { win.fxTopFor = win.selGame; Qt.callLater(win.fxToTop); }
            }
        }
    }
    Process {
        id: fxPickProcObject
        command: [win.scriptPath, "pickfile", win.t("Choose a downloaded ReShade preset"), "@downloads",
                  "ReShade preset (zip, 7z, rar, ini) | *.zip *.7z *.rar *.ini *.txt"]
        stdout: StdioCollector {
            onStreamFinished: {
                var f = text.trim(); if (!f) return;
                win.fxImportFile = f; win.fxImportList = []; win.fxMsg = "Reading " + f.replace(/^.*\//, "") + "…";
                fxImpListProc.command = [win.scriptPath, "fx", "importlist", f]; fxImpListProc.running = true;
            }
        }
    }
    Process {
        id: fxLooksProc
        stdout: StdioCollector { onStreamFinished: { try { win.fxLooks = JSON.parse(text); } catch (e) { win.fxLooks = []; } } }
    }
    Process {
        id: fxAddShadersProc
        stdout: StdioCollector {
            onStreamFinished: {
                var r = {}; try { r = JSON.parse(text); } catch (e) { }
                var all = (r.added || []).concat(r.had || []);
                if (all.length === 0) { win.fxMsg = "No ReShade preset in that file (it needs a Techniques= line)."; return; }
                win.fxMsg = win.t("No preset in that file, only shaders: ") + all.join(", ")
                          + ((r.added || []).length ? win.t(" (added).") : win.t(" (you already had them)."))
                          + win.t(" Download the mod's preset file (.ini) too and IMPORT it.");
            }
        }
    }
    Process {
        id: fxImpListProcObject
        stdout: StdioCollector {
            onStreamFinished: {
                var l = []; try { l = JSON.parse(text); } catch (e) { }
                // no preset: maybe a file of shaders only (e.g. a mod's "add this shader" download) — keep them and say so
                if (l.length === 0) { fxAddShadersProc.command = [win.scriptPath, "fx", "addshaders", win.fxImportFile]; fxAddShadersProc.running = true; return; }
                // an anti-cheat game asks for a second click: keep the preset on screen to give it
                if (l.length === 1 && !win.fxAnticheat) {
                    win.fxMsg = "";
                    win.fxApply("file:" + win.fxImportFile, win.t("IMPORTING PRESET…"), ["fx", "import", win.selGame, win.fxImportFile]);
                } else { win.fxImportList = l; win.fxMsg = l.length + " presets in this file: pick one"; }
            }
        }
    }
    Process {
        id: fxScanProcObject
        property bool cached: false
        command: [win.scriptPath, "fx", "scan"].concat(cached ? ["--cached"] : [])
        stdout: StdioCollector { onStreamFinished: { try { win.fxScan = JSON.parse(text); } catch (e) { } } }
    }
    Process {
        id: fxSearchProcObject
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.fxGames = JSON.parse(text); } catch (e) { win.fxGames = []; }
                if (win.fxGames.length === 0) win.fxMsg = "No game with that name on SweetFX Settings DB: try another name, or use a quick look.";
                else {
                    // the SweetFX game the active preset came from, when it's among the results
                    var g = win.fxGames.filter(function (x) { return x.id === win.fxCur.sfxGame; })[0];
                    win.fxLoadPresets((g || win.fxGames[0]).id);
                }
            }
        }
    }
    Process {
        id: fxReviewsProcObject
        stdout: StdioCollector { onStreamFinished: { try { win.fxReviews = JSON.parse(text); } catch (e) { win.fxReviews = {}; } } }
    }
    Process {
        id: fxPresetsProcObject
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.fxPresets = JSON.parse(text); } catch (e) { win.fxPresets = []; }
                win.fxMsg = win.fxPresets.length === 0 ? "This game has no presets yet." : win.fxPresets.length + " presets";
                Qt.callLater(win.fxToTop);
                if (win.fxPresets.length) { fxReviewsProc.command = [win.scriptPath, "fx", "reviews", win.fxGameId]; fxReviewsProc.running = true; }
            }
        }
    }
    Timer { id: copiedTimerObject; interval: 1800; onTriggered: win.copiedFix = "" }
    Process {
        id: shaderProcObject
        command: [win.scriptPath, "shadercache"]
        stdout: StdioCollector { onStreamFinished: { try { win.shaders = JSON.parse(text); } catch (e) { win.shaders = {}; } } }
    }

    Process {
        id: versionProcObject
        command: [win.scriptPath, "version"]
        stdout: StdioCollector { onStreamFinished: { var m = text.match(/^SHORT=(.*)$/m); win.deckVersion = m ? m[1] : ""; } }
    }
    Process {
        id: selfcheckProcObject
        command: [win.scriptPath, "selfcheck"]
        stdout: StdioCollector { onStreamFinished: { try { win.deckNew = JSON.parse(text); if (!versionProc.running) versionProc.running = true; } catch (e) { win.deckNew = {}; } } }
    }
    Process {
        id: protonProcObject
        command: [win.scriptPath, "proton", "status"]
        stdout: StdioCollector { onStreamFinished: { try { win.proton = JSON.parse(text); } catch (e) { win.proton = {}; } } }
    }
    Process {
        id: gcleanProcObject
        command: [win.scriptPath, "cleanscan"]
        stdout: StdioCollector { onStreamFinished: { try { win.gclean = JSON.parse(text); } catch (e) { win.gclean = []; } } }
    }
    Process {
        id: coverPickProcObject
        command: [win.scriptPath, "pickfile", win.t("Choose a cover image"), "@downloads", "Images | *.png *.jpg *.jpeg *.webp"]
        stdout: StdioCollector { onStreamFinished: { var p = text.trim(); if (p) win.runGame(["cover", "set", win.selGame, p], win.t("SAVING…")); } }
    }
    Process {
        id: importPickProcObject
        command: [win.scriptPath, "pickfile", win.t("Choose a Gaming Deck backup (.json)")]
        stdout: StdioCollector { onStreamFinished: { var p = text.trim(); if (p) win.runGame(["gaming-import", p], win.t("IMPORTING…")); } }
    }
}
