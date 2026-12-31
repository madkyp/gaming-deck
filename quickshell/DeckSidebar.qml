import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: rail
    property bool folded: visual.compact || win.width < 1020
    Layout.fillHeight: true; Layout.preferredWidth: folded ? 82 : 214
    color: pal.side
    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: pal.border }
    ColumnLayout {
        anchors.fill: parent; anchors.margins: 18; spacing: 5
        // brand
        RowLayout {
            spacing: 12
            Image {
                source: "file://" + win.home + "/.local/share/icons/hicolor/scalable/apps/gaming-deck.svg"
                sourceSize.width: 88; sourceSize.height: 88
                Layout.preferredWidth: 44; Layout.preferredHeight: 44
            }
            ColumnLayout {
                visible: !rail.folded; spacing: 0
                Text { text: "GAMING"; color: pal.accent; font.family: win.mono; font.pixelSize: 14; font.bold: true; font.letterSpacing: 5 }
                Text { text: "DECK"; color: pal.text; font.family: win.mono; font.pixelSize: 14; font.bold: true; font.letterSpacing: 5 }
            }
        }
        RowLayout {
            Chip { label: rail.folded ? "»" : "«"; on: win.width >= 1020; onClicked: visual.compact = !visual.compact }
            Chip { visible: !rail.folded; label: win.lang === "es" ? "Animación" : "Motion"; active: visual.motion; onClicked: visual.motion = !visual.motion }
        }
        Repeater {
            model: win.sections
            delegate: Rectangle {
                required property var modelData
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: win.t(modelData[2])
                Keys.onReturnPressed: win.goSection(modelData[0])
                border.color: activeFocus ? pal.accent : "transparent"
                property bool sel: win.gameView === modelData[0] || (modelData[0] === "library" && win.gameView === "game")
                Layout.fillWidth: true; Layout.preferredHeight: 40; radius: 10
                color: sel ? pal.cardHi : (navMa.containsMouse ? pal.card : "transparent")
                Behavior on color { ColorAnimation { duration: visual.motion ? 180 : 0 } }
                Rectangle {
                    visible: parent.sel; width: 3; height: 20; radius: 2
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: pal.accent }
                        GradientStop { position: 1.0; color: pal.violet }
                    }
                }
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 10; spacing: 12
                    Text {
                        text: modelData[1]; color: parent.parent.sel ? pal.accent : pal.dim
                        font.family: win.mono; font.pixelSize: 15
                        Layout.preferredWidth: 20; horizontalAlignment: Text.AlignHCenter
                    }
                    Text {
                        visible: !rail.folded; Layout.fillWidth: true; elide: Text.ElideRight
                        text: win.t(modelData[2]); color: parent.parent.sel ? pal.text : pal.dim
                        font.family: win.mono; font.pixelSize: 11; font.bold: true; font.letterSpacing: 2
                    }
                }
                Tip { visible: rail.folded && navMa.containsMouse; text: win.t(modelData[2]) }
                MouseArea {
                    id: navMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: win.goSection(modelData[0])
                }
            }
        }
        Item { Layout.fillHeight: true }
        // a newer Gaming Deck on GitHub
        Rectangle {
            visible: !rail.folded && !!win.deckNew.new
            Layout.fillWidth: true; Layout.preferredHeight: 34; radius: 10
            color: Qt.rgba(pal.amber.r, pal.amber.g, pal.amber.b, 0.10); border.width: 1; border.color: pal.amber
            Text {
                anchors.centerIn: parent; text: win.t("● NEW VERSION"); color: pal.amber
                font.family: win.mono; font.pixelSize: 10; font.bold: true; font.letterSpacing: 2
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.gameView = "maint" }
        }
        RowLayout {
            visible: !rail.folded; Layout.fillWidth: true; spacing: 6
            MiniBtn {
                Layout.fillWidth: true; height: 32; label: "STEAM"; primary: false
                onClicked: jobs.steamOpenProc.running = true
            }
            MiniBtn {
                width: 38; height: 32; label: ""; primary: false; on: !win.gameBusy
                onClicked: { win.gameLog = ""; win.openGaming(); }
            }
        }
        RowLayout {
            visible: !rail.folded; Layout.fillWidth: true; spacing: 8
            // ESP | ENG
            Row {
                spacing: 0
                Repeater {
                    model: [["es", "ESP"], ["en", "ENG"]]
                    delegate: Rectangle {
                        required property var modelData
                        width: langTxt.implicitWidth + 14; height: 20; radius: 4
                        color: win.lang === modelData[0] ? pal.accent : "transparent"
                        border.color: pal.border; border.width: win.lang === modelData[0] ? 0 : 1
                        Text {
                            id: langTxt; anchors.centerIn: parent; text: modelData[1]
                            color: win.lang === modelData[0] ? pal.bg : pal.dim
                            font.family: win.mono; font.pixelSize: 9; font.bold: true; font.letterSpacing: 1
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: if (win.lang !== modelData[0]) { win.lang = modelData[0]; jobs.langSaveProc.command = [win.scriptPath, "uilang", modelData[0]]; jobs.langSaveProc.running = true; }
                        }
                    }
                }
            }
            Item { Layout.fillWidth: true }
            Text { text: win.deckVersion; color: pal.dim; font.family: win.mono; font.pixelSize: 9 }
        }
    }
}
