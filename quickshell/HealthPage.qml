import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    Layout.fillWidth: true; Layout.fillHeight: true
    visible: win.gameView === "health"
    spacing: 8

    // summary + everything missing in one command
    Rectangle {
        Layout.fillWidth: true
        visible: !!win.health.checks
        implicitHeight: hSum.implicitHeight + 20
        radius: 8; color: pal.card; border.width: 1
        border.color: win.health.fail > 0 ? pal.bad : (win.health.warn > 0 ? pal.amber : pal.ok)
        ColumnLayout {
            id: hSum
            anchors.fill: parent; anchors.margins: 10; spacing: 8
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Text {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    font.family: win.mono; font.pixelSize: 11; font.bold: true
                    color: win.health.fail > 0 ? pal.bad : (win.health.warn > 0 ? pal.amber : pal.ok)
                    text: win.health.fail > 0 || win.health.warn > 0
                          ? [win.health.fail > 0 ? win.health.fail + win.t(" problem") + (win.health.fail > 1 ? "s" : "") : "",
                             win.health.warn > 0 ? win.health.warn + win.t(" warning") + (win.health.warn > 1 ? "s" : "") : ""]
                            .filter(function (x) { return x; }).join(" · ")
                            + win.t("  —  nothing is changed from here: copy the command and run it in a terminal")
                          : win.t("✓ Everything games need is in place (") + (win.health.vendors || []).join(", ").toUpperCase() + ")"
                }
                Chip { label: jobs.healthProc.running ? win.t("CHECKING…") : win.t("RECHECK"); on: !jobs.healthProc.running; onClicked: jobs.healthProc.running = true }
            }
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                visible: (win.health.installAll || "") !== ""
                Text { text: win.t("ALL MISSING"); color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
                FixLine { Layout.fillWidth: true; cmd: win.health.installAll || "" }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true; Layout.fillHeight: true
        radius: 8; color: pal.panel; border.color: pal.border; border.width: 1; clip: true
        EmptyHint {
            visible: !win.health.checks
            title: jobs.healthProc.running ? win.t("CHECKING…") : win.t("NO DATA")
        }
        ListView {
            id: healthList
            anchors.fill: parent; anchors.margins: 6
            clip: true; spacing: 4
            model: win.health.checks || []
            ScrollBar.vertical: ScrollBar {}
            delegate: ColumnLayout {
                required property var modelData
                required property int index
                width: healthList.width - 12; spacing: 4
                property color stColor: modelData.status === "ok" ? pal.ok : (modelData.status === "fail" ? pal.bad
                                        : (modelData.status === "warn" ? pal.amber : pal.sky))
                Text {
                    visible: index === 0 || healthList.model[index - 1].group !== modelData.group
                    Layout.topMargin: index === 0 ? 2 : 8
                    text: ({ system: win.t("SYSTEM"), driver: win.t("GPU DRIVER"), vulkan: "VULKAN", libs: win.t("32-BIT LIBRARIES"), tools: win.t("GAMING TOOLS") })[modelData.group] || modelData.group.toUpperCase()
                    color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 2; font.bold: true
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: hRow.implicitHeight + 14
                    radius: 6; color: pal.card; border.width: 1
                    border.color: modelData.status === "ok" || modelData.status === "info" ? pal.border : stColor
                    ColumnLayout {
                        id: hRow
                        anchors.fill: parent; anchors.margins: 7; spacing: 5
                        RowLayout {
                            Layout.fillWidth: true; spacing: 8
                            Text {
                                text: ({ ok: "✓", fail: "✗", warn: "!", info: "i" })[modelData.status]
                                color: stColor; font.family: win.mono; font.pixelSize: 12; font.bold: true
                                Layout.preferredWidth: 12; horizontalAlignment: Text.AlignHCenter
                            }
                            Text {
                                text: win.t(modelData.label); color: pal.text
                                font.family: win.mono; font.pixelSize: 11
                                Layout.preferredWidth: Math.min(implicitWidth, 260); elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true; wrapMode: Text.WordWrap
                                text: win.t(modelData.detail)
                                color: modelData.status === "ok" ? pal.dim : pal.text
                                font.family: win.mono; font.pixelSize: 10
                            }
                        }
                        FixLine {
                            Layout.fillWidth: true; Layout.leftMargin: 20
                            visible: modelData.fix !== ""
                            cmd: modelData.fix
                        }
                    }
                }
            }
        }
    }
}
