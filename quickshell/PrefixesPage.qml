import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    Layout.fillWidth: true; Layout.fillHeight: true
    visible: win.gameView === "prefixes"
    spacing: 8

    Hint {
        text: !win.pfx.prefixes ? "" : win.pfx.prefixes.length + win.t(" prefixes · ") + win.human(win.pfx.total)
              + ((win.pfx.orphanBytes || 0) > 0 ? " · " + win.human(win.pfx.orphanBytes) + win.t(" in orphans (no game uses them)") : "")
              + " · " + win.pfxBackups.length + win.t(" backups in ~/gaming-deck-backups/prefixes")
    }
    Rectangle {
        Layout.fillWidth: true; Layout.fillHeight: true
        radius: 8; color: pal.panel; border.color: pal.border; border.width: 1; clip: true
        EmptyHint {
            visible: !win.pfx.prefixes || win.pfx.prefixes.length === 0
            title: jobs.pfxProc.running ? win.t("LOOKING FOR PREFIXES…") : win.t("NO WINE/PROTON PREFIXES FOUND")
        }
        ListView {
            id: pfxList
            anchors.fill: parent; anchors.margins: 4
            clip: true; spacing: 3
            model: win.pfx.prefixes || []
            ScrollBar.vertical: ScrollBar {}
            delegate: Rectangle {
                required property var modelData
                width: pfxList.width - 8; height: 52; radius: 8
                color: pal.card; border.width: 1
                border.color: modelData.orphan ? pal.amber : (modelData.running ? pal.ok : pal.border)
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        RowLayout {
                            spacing: 8
                            Text { text: modelData.owner.toUpperCase(); color: win.srcColor(modelData.owner === "steam" ? "flatpak" : "aur")
                                   font.family: win.mono; font.pixelSize: 8; font.bold: true; font.letterSpacing: 1 }
                            Text { text: win.t(modelData.name); color: pal.text; font.family: win.mono; font.pixelSize: 12; font.bold: true
                                   elide: Text.ElideRight; Layout.maximumWidth: 300 }
                            Text { text: win.human(modelData.size); color: pal.amber; font.family: win.mono; font.pixelSize: 10 }
                            Text { visible: modelData.orphan; text: win.t("ORPHAN"); color: pal.amber; font.family: win.mono; font.pixelSize: 8; font.bold: true }
                            Text { visible: modelData.running; text: win.t("IN USE"); color: pal.ok; font.family: win.mono; font.pixelSize: 8; font.bold: true }
                            Text { visible: modelData.kind === "tool" || modelData.kind === "shared"; text: modelData.kind === "tool" ? win.t("TOOL") : win.t("SHARED")
                                   color: pal.dim; font.family: win.mono; font.pixelSize: 8; font.bold: true }
                        }
                        Text {
                            Layout.fillWidth: true; elide: Text.ElideMiddle
                            color: pal.dim; font.family: win.mono; font.pixelSize: 9
                            text: (modelData.version || "?") + "  ·  " + modelData.arch + win.t("  ·  used ") + win.dateOfEpoch(modelData.lastUsed)
                                  + "  ·  " + modelData.path.replace(win.home, "~")
                        }
                    }
                    MiniBtn { width: Math.max(64, implicitWidth); label: win.t("BACKUP"); primary: false; on: !win.gameBusy && !modelData.running
                              onClicked: win.runGame(["prefix", "backup", modelData.path], win.t("BACKING UP…")) }
                    MiniBtn { width: Math.max(60, implicitWidth); label: win.t("CLONE"); primary: false; on: !win.gameBusy && !modelData.running
                              onClicked: win.runGame(["prefix", "clone", modelData.path], win.t("CLONING…")) }
                    MiniBtn {
                        width: Math.max(80, implicitWidth); tint: pal.bad
                        property string key: "pfx:" + modelData.path
                        // stands out only where deleting is the suggestion (orphans) or being confirmed
                        primary: modelData.orphan || win.confirmShader === key
                        label: win.confirmShader === key ? win.t("CONFIRM?") : win.t("DELETE")
                        on: !win.gameBusy && !modelData.running && modelData.kind !== "tool" && modelData.kind !== "shared"
                        onClicked: win.shaderAction(["prefix", "delete", modelData.path], key, win.t("BACKING UP + DELETING…"))
                    }
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true; spacing: 8
        Hint {
            text: win.t("DELETE always makes a backup first (a Steam game's prefix is recreated on its next launch — saves kept only in the prefix would be lost without it). CLONE copies the Wine prefix to ~/Games/prefixes (instant on Btrfs). Restore a backup: gaming-deck prefix restore <backup> <folder>.")
        }
        MiniBtn { width: Math.max(100, implicitWidth); label: win.t("BACKUPS ↗"); primary: false; onClicked: jobs.pfxOpenProc.running = true }
    }
}
