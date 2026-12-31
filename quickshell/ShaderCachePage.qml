import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    Layout.fillWidth: true; Layout.fillHeight: true
    visible: win.gameView === "shaders"
    spacing: 8

    Hint {
        text: !win.shaders.drivers ? "" :
              win.t("Drivers: ") + win.shaders.drivers.map(function (d) { return d.name + " " + d.version; }).join(" · ")
              + (win.shaders.lastDriverUpdate ? win.t("  ·  last driver update ") + win.dateOfEpoch(win.shaders.lastDriverUpdate) : "")
    }
    // stale after a driver update / orphaned / Steam busy
    Rectangle {
        Layout.fillWidth: true
        visible: (win.shaders.staleBytes || 0) > 0 || (win.shaders.orphanBytes || 0) > 0 || win.shaders.steamProcessing === true
        implicitHeight: shBanner.implicitHeight + 16
        radius: 8; color: "#1a150c"; border.color: pal.amber; border.width: 1
        RowLayout {
            id: shBanner
            anchors.fill: parent; anchors.margins: 8; spacing: 8
            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                color: pal.amber; font.family: win.mono; font.pixelSize: 10
                text: (win.shaders.steamProcessing ? win.t("Steam is compiling shaders right now; cleaning waits until it finishes. ") : "")
                      + ((win.shaders.staleBytes || 0) > 0 ? win.human(win.shaders.staleBytes) + win.t(" of driver caches weren't used since the last driver update: they are stale. ") : "")
                      + ((win.shaders.orphanBytes || 0) > 0 ? win.human(win.shaders.orphanBytes) + win.t(" belong to games that are no longer installed.") : "")
            }
            MiniBtn {
                visible: (win.shaders.staleBytes || 0) > 0
                width: Math.max(104, implicitWidth); label: win.confirmShader === "stale" ? win.t("CONFIRM?") : win.t("CLEAN STALE")
                on: !win.gameBusy && !win.shaders.steamProcessing
                onClicked: win.shaderAction(["shaderclean", "stale"], "stale", win.t("CLEANING…"))
            }
            MiniBtn {
                visible: (win.shaders.orphanBytes || 0) > 0
                width: Math.max(112, implicitWidth); label: win.confirmShader === "orphans" ? win.t("CONFIRM?") : win.t("CLEAN ORPHANS")
                on: !win.gameBusy && !win.shaders.steamProcessing
                onClicked: win.shaderAction(["shaderclean", "orphans"], "orphans", win.t("CLEANING…"))
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true; Layout.fillHeight: true
        radius: 8; color: pal.panel; border.color: pal.border; border.width: 1; clip: true
        EmptyHint {
            visible: !win.shaders.games || (win.shaders.games.length === 0 && win.shaders.global.length === 0)
            title: jobs.shaderProc.running ? win.t("MEASURING CACHES…") : win.t("NO SHADER CACHES")
        }
        ListView {
            id: shaderList
            anchors.fill: parent; anchors.margins: 4
            clip: true; spacing: 3
            model: (win.shaders.games || []).concat((win.shaders.global || []).map(function (g) {
                return { global: true, id: g.id, name: g.label, total: g.size, stale: g.stale, path: g.path, installed: true };
            }))
            ScrollBar.vertical: ScrollBar {}
            delegate: Rectangle {
                required property var modelData
                width: shaderList.width - 8; height: 50; radius: 8
                color: pal.card; border.color: modelData.stale ? pal.amber : pal.border; border.width: 1
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        RowLayout {
                            spacing: 8
                            Text {
                                text: modelData.global ? win.t("DRIVER") : (modelData.installed ? "STEAM" : win.t("ORPHAN"))
                                color: modelData.global ? pal.sky : (modelData.installed ? pal.accent : pal.bad)
                                font.family: win.mono; font.pixelSize: 8; font.bold: true; font.letterSpacing: 1
                            }
                            Text {
                                text: modelData.name || (win.t("uninstalled app ") + modelData.id)
                                color: pal.text; font.family: win.mono; font.pixelSize: 12; font.bold: true; elide: Text.ElideRight
                                Layout.maximumWidth: 330
                            }
                            Text { text: win.human(modelData.total); color: pal.amber; font.family: win.mono; font.pixelSize: 10 }
                            Text { visible: modelData.stale === true; text: win.t("STALE"); color: pal.amber; font.family: win.mono; font.pixelSize: 8; font.bold: true }
                            Text { visible: modelData.running === true; text: win.t("RUNNING"); color: pal.ok; font.family: win.mono; font.pixelSize: 8; font.bold: true }
                        }
                        Text {
                            Layout.fillWidth: true; elide: Text.ElideRight
                            color: pal.dim; font.family: win.mono; font.pixelSize: 9
                            text: modelData.global ? modelData.path
                                  : ["pipelines " + (win.human(modelData.pipelines) || "0"),
                                     "driver " + (win.human(modelData.driver) || "0"),
                                     modelData.video > 0 ? "videos " + win.human(modelData.video) : "",
                                     modelData.dxvk > 0 ? "dxvk " + win.human(modelData.dxvk) : "",
                                     modelData.other > 0 ? win.t("other ") + win.human(modelData.other) : ""]
                                    .filter(function (x) { return x !== ""; }).join("  ·  ")
                        }
                    }
                    MiniBtn {
                        visible: !modelData.global && modelData.driver > 0
                        width: Math.max(92, implicitWidth); primary: false
                        property string key: "steam:" + modelData.id + ":driver"
                        label: win.confirmShader === key ? win.t("CONFIRM?") : win.t("DRIVER CACHE")
                        on: !win.gameBusy && !modelData.running && !win.shaders.steamProcessing
                        onClicked: win.shaderAction(["shaderclean", "steam:" + modelData.id, "driver"], key, win.t("CLEANING…"))
                    }
                    MiniBtn {
                        width: Math.max(70, implicitWidth); tint: pal.bad
                        property string key: (modelData.global ? "global:" + modelData.id : "steam:" + modelData.id + ":all")
                        label: win.confirmShader === key ? win.t("CONFIRM?") : (modelData.global ? win.t("CLEAN") : win.t("ALL"))
                        on: !win.gameBusy && !modelData.running && (modelData.global || !win.shaders.steamProcessing)
                        onClicked: win.shaderAction(modelData.global ? ["shaderclean", "global:" + modelData.id]
                                                                     : ["shaderclean", "steam:" + modelData.id, "all"], key, win.t("CLEANING…"))
                    }
                }
            }
        }
    }
    Hint {
        text: win.t("pipelines = Steam's Fossilize recordings (driver-independent, used to pre-compile) · driver = the GPU driver's compiled cache (NVIDIA nvidiav1 / Mesa for AMD-Intel), rebuilt after every driver update. DRIVER CACHE clears only that; ALL clears the game's whole folder. Either way the next launches stutter a little while caches rebuild.")
    }
}
