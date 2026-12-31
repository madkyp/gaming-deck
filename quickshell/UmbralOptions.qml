import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    Layout.fillWidth: true
    visible: win.selGameSource === "umbral"
    implicitHeight: umbCol.implicitHeight + 20
    radius: 8; color: pal.card; border.color: pal.border; border.width: 1
    ColumnLayout {
        id: umbCol
        anchors.fill: parent; anchors.margins: 10; spacing: 4
        Text {
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            color: pal.text; font.family: win.mono; font.pixelSize: 11
            text: (win.selGameObj.umbralKind === "battlenet" ? win.t("Battle.net client")
                   : win.selGameObj.umbralKind === "blizzard" ? win.t("Battle.net game")
                   : win.selGameObj.umbralKind === "emulator" ? win.t("ROM (emulator)")
                   : win.selGameObj.umbralKind === "scummvm" ? win.t("ScummVM game") : win.t("Own game"))
                  // emulators and ScummVM run natively: no Wine prefix
                  + (win.selGameObj.prefixName ? "  ·  " + win.selGameObj.prefixName + " prefix (" + (win.selGameObj.compat || "?") + ")" : "")
                  + "  ·  " + win.playtimeText(win.selGameObj.playtime)
                  + (win.selGameObj.lastPlayed ? win.t("  ·  last ") + String(win.selGameObj.lastPlayed).substring(0, 10) : "")
        }
        Text {
            Layout.fillWidth: true; elide: Text.ElideMiddle; visible: !!win.selGameObj.exe
            color: pal.dim; font.family: win.mono; font.pixelSize: 9
            text: String(win.selGameObj.exe || "").replace(win.home, "~")
        }
        Text {
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            color: pal.dim; font.family: win.mono; font.pixelSize: 9
            text: win.uopts.effective
                  ? win.t("Saved in Umbral itself (it applies them at once if it's open). A · means it comes from the prefix; Battle.net's options are its prefix's.")
                  : win.t("Launch options are set in Umbral. Gaming Deck adds TEMPS and shaders when Umbral 0.10.0+ starts the game.")
        }
        // Umbral 0.12+: its options, edited here (umbral --set)
        RowLayout {
            visible: !!win.uopts.effective; spacing: 6
            Repeater {
                model: [["gamemode", "GAMEMODE"], ["mangohud", "MANGOHUD"], ["wayland", "WAYLAND"]]
                delegate: Chip {
                    required property var modelData
                    property var own: (win.uopts.options || {})[modelData[0]]
                    property bool eff: (win.uopts.effective || {})[modelData[0]] === true
                    label: modelData[1] + (own === null && eff ? " ·" : "")
                    tint: pal.ok; active: eff; on: !win.gameBusy
                    tip: own === null ? win.t("Inherited from the prefix. Click to set it on this game.") : win.t("Set on this game. Click to switch it.")
                    onClicked: win.uset([modelData[0] + "=" + (eff ? "off" : "on")])
                }
            }
            Item { Layout.fillWidth: true }
            Text { text: win.t("FPS LIMIT"); color: pal.dim; font.family: win.mono; font.pixelSize: 9 }
            Repeater {
                model: [0, 60, 120, 144]
                delegate: Chip {
                    required property var modelData
                    property var cur: (win.uopts.effective || {}).fps_limit
                    label: modelData === 0 ? win.t("NONE") : String(modelData)
                    active: modelData === 0 ? !cur : cur === modelData; on: !win.gameBusy
                    onClicked: win.uset(["fps_limit=" + (modelData === 0 ? "default" : modelData)])
                }
            }
        }
        RowLayout {
            visible: !!win.uopts.effective; spacing: 6; Layout.fillWidth: true
            Text { text: "ENV"; Layout.preferredWidth: 30; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Field {
                id: uEnv; Layout.fillWidth: true; font.pixelSize: 11
                placeholderText: win.t("VAR=value VAR2=value (this game)")
                property string loaded: Object.keys(win.uopts.env || {}).map(function (k) { return k + "=" + win.uopts.env[k]; }).join(" ")
                onLoadedChanged: text = loaded
            }
            MiniBtn {
                label: win.t("SAVE"); on: !win.gameBusy && win.uenvArgs(uEnv.text).length > 0
                onClicked: win.uset(win.uenvArgs(uEnv.text))
            }
        }
        RowLayout {
            spacing: 6
            Chip {
                label: "TEMPS"; tint: pal.ok; active: win.gp.overlay === true; on: !win.gameBusy
                tip: win.t("CPU · GPU temperature line at the top right while the game runs")
                onClicked: win.runGame(["gprofile", "set", win.selGame, "overlay=" + !(win.gp.overlay === true)], win.t("SAVING…"))
            }
            Chip {
                label: "FX"; tint: pal.ok; active: win.gp.fx === true
                tip: win.t("Visual shaders (ReShade / vkBasalt) for this game")
                onClicked: win.openFx()
            }
        }
    }
}
