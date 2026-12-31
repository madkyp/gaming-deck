import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    Layout.fillWidth: true; spacing: 8
    visible: win.fxScope === "library"
    RowLayout {
        Layout.fillWidth: true; spacing: 8
        Text {
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            color: pal.dim; font.family: win.mono; font.pixelSize: 10
            text: win.t("Every Steam game: the most downloaded ReShade preset on SweetFX Settings DB, the ReShade compatibility list (PCGamingWiki, which reshade.me links) and online/anti-cheat risk. SET UP installs ReShade with that preset — or SHARPEN + AA when there's none — and the depth settings the list gives. Anti-cheat games and games where ReShade is banned are never touched.")
        }
        Chip { label: jobs.fxScanProc.running ? win.t("SCANNING…") : win.t("SCAN"); on: !jobs.fxScanProc.running; onClicked: { jobs.fxScanProc.cached = false; jobs.fxScanProc.running = true; } }
        MiniBtn {
            width: Math.max(150, implicitWidth); height: 32; label: win.t("SET UP ALL (") + win.fxEligible + ")"
            on: !win.gameBusy && win.fxEligible > 0
            onClicked: win.runGame(["fx", "autoinstall"].concat(win.fxScan.filter(function (r) { return r.eligible && !r.current; }).map(function (r) { return r.key; })), win.t("SETTING UP ") + win.fxEligible + win.t(" GAME(S)…"))
        }
    }
    Repeater {
        model: win.fxScan
        delegate: Rectangle {
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: libCol.implicitHeight + 16
            radius: 8; color: pal.card; border.width: 1
            border.color: modelData.blocked || (modelData.online && modelData.online.level === "anticheat") ? pal.bad
                          : (modelData.current ? pal.ok : pal.border)
            ColumnLayout {
                id: libCol
                anchors.fill: parent; anchors.margins: 8; spacing: 4
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Text { Layout.fillWidth: true; elide: Text.ElideRight; text: modelData.name; color: pal.text; font.family: win.mono; font.pixelSize: 12; font.bold: true }
                    Text {
                        visible: !!modelData.advice
                        text: !modelData.advice ? "" : (modelData.advice.pick === "none" ? win.t("no shaders possible")
                              : "★ " + (modelData.advice.pick === "reshade" ? "ReShade" : "vkBasalt"))
                        color: modelData.advice && modelData.advice.pick === "none" ? pal.dim : pal.amber
                        font.family: win.mono; font.pixelSize: 10
                        MouseArea { id: advMa; anchors.fill: parent; hoverEnabled: true }
                        Tip { visible: advMa.containsMouse && !!modelData.advice; text: modelData.advice ? modelData.advice.reasons.map(win.t).join("\n") : "" }
                    }
                    Text {
                        visible: !!modelData.current
                        text: modelData.current ? "● " + (modelData.current.mode === "reshade" ? "ReShade" : "vkBasalt") + " · " + modelData.current.name : ""
                        color: pal.ok; font.family: win.mono; font.pixelSize: 10; elide: Text.ElideRight; Layout.maximumWidth: 260
                    }
                    MiniBtn {
                        width: Math.max(70, implicitWidth); height: 28; primary: false; label: win.t("OPEN")
                        onClicked: {
                            var g = win.games.filter(function (x) { return x.key === modelData.key; })[0];
                            if (g) { win.selectGame(g); win.fxScope = "game"; win.openFx(); }
                        }
                    }
                    MiniBtn {
                        width: Math.max(80, implicitWidth); height: 28; label: win.t("SET UP")
                        visible: modelData.eligible
                        on: !win.gameBusy
                        onClicked: win.runGame(["fx", "autoinstall", modelData.key], win.t("SETTING UP ") + modelData.name.toUpperCase() + "…")
                    }
                }
                Text {
                    Layout.fillWidth: true; elide: Text.ElideRight
                    font.family: win.mono; font.pixelSize: 10
                    color: modelData.sfx && modelData.sfx.count > 0 ? pal.text : pal.dim
                    visible: modelData.eligible || (modelData.sfx && modelData.sfx.count > 0)
                    text: modelData.sfx && modelData.sfx.count > 0
                          ? "★ " + modelData.sfx.count + win.t(" presets · best: ") + modelData.sfx.best.name + " (" + modelData.sfx.best.downloads + win.t(" downloads)")
                          : win.t("No ReShade presets on SweetFX DB → SET UP uses SHARPEN + AA")
                }
                Text {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    visible: !!modelData.pcgw
                    font.family: win.mono; font.pixelSize: 9; color: modelData.blocked ? pal.bad : pal.dim
                    text: modelData.pcgw ? "PCGamingWiki: " + modelData.pcgw.status + " · " + modelData.pcgw.api
                          + (modelData.defines.length ? win.t(" · depth: ") + modelData.defines.join(", ") + win.t(" (set automatically)") : "")
                          + (modelData.pcgw.notes ? " — " + modelData.pcgw.notes : "") : ""
                    maximumLineCount: 3; elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    visible: modelData.blocked || (!!modelData.online && modelData.online.level !== "none")
                    font.family: win.mono; font.pixelSize: 9
                    color: modelData.blocked || modelData.online.level === "anticheat" ? pal.bad : pal.amber
                    text: modelData.blocked ? win.t("✗ ReShade is banned or blocked in this game (PCGamingWiki): not touched")
                          : (modelData.online.level === "anticheat" ? win.t("✗ Anti-cheat (") + modelData.online.anticheats.join(", ") + win.t("): not touched")
                             : win.t("⚠ Has online multiplayer/co-op: fine for single-player, check the game's rules online"))
                }
                RowLayout {
                    spacing: 6
                    Chip {
                        visible: !!modelData.sfx
                        label: "PRESETS ↗"; onClicked: Qt.openUrlExternally("https://sfx.thelazy.net/games/game/" + modelData.sfx.id + "/")
                    }
                    Chip { label: win.t("SEARCH NEXUS ↗"); tip: win.t("Web search for ReShade presets of this game on Nexus Mods"); onClicked: Qt.openUrlExternally(modelData.nexus) }
                    Chip {
                        visible: !!modelData.pcgw
                        label: "PCGW ↗"; onClicked: Qt.openUrlExternally("https://www.pcgamingwiki.com/wiki/ReShade#Compatibility_list")
                    }
                }
            }
        }
    }
    EmptyHint {
        Layout.alignment: Qt.AlignHCenter; Layout.topMargin: 30; anchors.centerIn: undefined
        visible: win.fxScan.length === 0
        title: jobs.fxScanProc.running ? win.t("SCANNING YOUR LIBRARY…") : win.t("PRESS SCAN")
    }
}
