import QtQuick
import QtCore
import Quickshell
import Quickshell.Io

Item {
    id: info
    visible: false
    Settings {
        id: prefs
        location: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || win.home + "/.config") + "/gaming-deck-visual.ini"
        property string stars: "[]"
        property int tile: 178
        property bool compact: false
        property bool motion: true
    }
    property alias compact: prefs.compact
    property alias motion: prefs.motion
    property alias tile: prefs.tile
    property var favorites: { try { return JSON.parse(prefs.stars) } catch(e) { return [] } }
    property var records: ({})
    property var badges: ({})
    property string artwork: ""
    function favorite(key) { return favorites.indexOf(key) >= 0 }
    function toggle(key) {
        prefs.stars = JSON.stringify(favorite(key) ? favorites.filter(x => x !== key) : favorites.concat([key]))
    }
    function refresh() {
        if (!sessionsJob.running) sessionsJob.running = true
        if (!badgeJob.running) badgeJob.running = true
    }
    Process {
        id: sessionsJob
        command: [win.scriptPath, "sessions", "50"]
        stdout: StdioCollector {
            onStreamFinished: {
                var stats = {}
                try {
                    JSON.parse(text).forEach(function(s) {
                        var r = stats[s.key] || {last: 0, seconds: 0, count: 0}
                        r.last = Math.max(r.last, Number(s.start || 0))
                        r.seconds += Number(s.duration || 0)
                        r.samples = (r.samples || []).concat([s])
                        if (!r.count) {r.gpu=s.gpuTempMax; r.cpu=s.cpuTempMax}
                        r.count++
                        stats[s.key] = r
                    })
                } catch(e) {}
                info.records = stats
            }
        }
    }
    Process {
        id: badgeJob
        command: [win.scriptPath, "library-badges"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { info.badges = JSON.parse(text) || {} } catch(e) { info.badges = {} }
            }
        }
    }
    // Quick play must never save an uninitialised launch form.
    function play(g) {
        if (win.gameBusy || checkJob.running) return
        if (g.update) { win.selectGame(g); win.gameView = "game"; return }
        checkJob.game = g
        checkJob.running = true
    }
    Process {
        id: checkJob
        property var game: ({})
        command: [win.scriptPath, "mods", game.key || ""]
        stdout: StdioCollector {
            onStreamFinished: {
                var g = checkJob.game
                if (win.gameView !== "library" || win.gameBusy) return
                var m
                try { m = JSON.parse(text) } catch(e) { m = null }
                if (!m || (m.applied && m.game_updated && (m.enabled ?? m.mods ?? 0) > 0)) {
                    win.selectGame(g); win.gameView = "game"
                    if (m) { win.mods = m; win.modsAsk = "quick" }
                    return
                }
                win.runGame(["gplay",g.key],win.t("LAUNCHING…"))
            }
        }
    }
}
