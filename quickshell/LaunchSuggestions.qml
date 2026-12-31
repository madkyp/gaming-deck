import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    Layout.fillWidth: true
    visible: win.selGameSource === "steam"
    implicitHeight: sugCol.implicitHeight + 20
    radius: 8; color: pal.card; border.color: pal.border; border.width: 1
    ColumnLayout {
        id: sugCol
        anchors.fill: parent; anchors.margins: 10; spacing: 8
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Text { text: win.t("★ SUGGESTED FOR THIS PC"); color: pal.amber; font.family: win.mono; font.pixelSize: 9; font.bold: true; font.letterSpacing: 1 }
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                color: pal.dim; font.family: win.mono; font.pixelSize: 9
                text: !win.sug.index || !win.sug.reports ? "" :
                      (win.sug.gpuName || "") + " · " + (win.sug.similarReports > 0 ? win.sug.similarReports + win.t(" similar players")
                      : (win.sug.vendorReports > 0 ? win.sug.vendorReports + " " + String(win.sug.vendor).toUpperCase() + win.t(" players") : win.sug.reports + win.t(" players")))
            }
            Chip {
                visible: win.sugOthers.length > 0
                label: win.sugExpanded ? win.t("LESS ▴") : "+" + win.sugOthers.length + win.t(" MORE ▾")
                onClicked: win.sugExpanded = !win.sugExpanded
            }
            Chip {
                visible: win.pdbStat.present !== true || win.pdbStat.stale === true
                label: win.pdbStat.present === true ? win.t("UPDATE DATA") : win.t("GET DATA (70 MB)")
                on: !win.gameBusy; tint: pal.amber; active: true
                tip: win.t("ProtonDB's open data (every game's reported launch options), indexed locally to ≈5 MB")
                onClicked: win.runGame(["pdbindex", "update"], win.t("INDEXING PROTONDB DATA…"))
            }
        }
        Flow {
            Layout.fillWidth: true; spacing: 6
            visible: win.sugRecommended.length > 0
            Repeater {
                model: win.sugRecommended
                delegate: Chip {
                    required property var modelData
                    property bool applied: win.sugApplied(modelData)
                    label: win.sugLabel(modelData, applied, "★ ")
                    tint: pal.amber; active: true; opacity: modelData.installed === false ? 0.4 : (applied ? 0.55 : 1.0)
                    tip: win.sugTip(modelData, applied)
                    onClicked: win.applySug(modelData)
                }
            }
        }
        Flow {
            Layout.fillWidth: true; spacing: 6
            visible: win.sugExpanded && win.sugOthers.length > 0
            Repeater {
                model: win.sugOthers
                delegate: Chip {
                    required property var modelData
                    property bool applied: win.sugApplied(modelData)
                    label: win.sugLabel(modelData, applied, "+ ")
                    tint: pal.ok; active: applied; opacity: modelData.installed === false ? 0.4 : 1.0
                    tip: win.sugTip(modelData, applied)
                    onClicked: win.applySug(modelData)
                }
            }
        }
        Text {
            Layout.fillWidth: true; elide: Text.ElideRight
            color: pal.dim; font.family: win.mono; font.pixelSize: 9
            text: win.pdbStat.present !== true ? win.t("Get the data once to see what players with hardware like yours use.")
                  : (!win.sug.index ? "" : (win.sug.reports === 0 ? win.t("No ProtonDB report with launch options for this game yet.")
                     : (win.sugRecommended.length + win.sugOthers.length === 0 ? win.t("Players don't agree on any launch option for this game.")
                        : (win.sugRecommended.length === 0 ? win.t("Nothing is used by enough similar players to recommend it. ") : "")
                          + win.t("Click to add, then SAVE · % of players who say it works · ProtonDB (ODbL) ") + win.pdbStat.date)))
        }
    }
}
