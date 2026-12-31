import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: frb
    property bool armed: false
    implicitWidth: frbRow.implicitWidth + 22; implicitHeight: 28
    radius: 6; color: armed ? Qt.rgba(0.98, 0.44, 0.52, 0.18) : "transparent"
    border.width: 1; border.color: pal.bad
    opacity: win.gameBusy ? 0.4 : 1.0
    Timer { id: frbDisarm; interval: 4000; onTriggered: frb.armed = false }
    RowLayout {
        id: frbRow; anchors.centerIn: parent; spacing: 6
        Text { text: "\uf1f8"; color: pal.bad; font.family: win.mono; font.pixelSize: 12 }
        Text {
            text: frb.armed ? win.t("SURE? CLICK AGAIN") : win.t("REMOVE SHADERS")
            color: pal.bad; font.family: win.mono; font.pixelSize: 8; font.bold: true; font.letterSpacing: 1
        }
    }
    MouseArea {
        id: frbMa; anchors.fill: parent; enabled: !win.gameBusy; hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (!frb.armed) { frb.armed = true; frbDisarm.restart(); return; }
            frb.armed = false;
            win.runGame(["fx", "set", win.selGame, "off"], win.t("TURNING OFF…"));
        }
    }
    Tip { visible: frbMa.containsMouse && !frb.armed; text: win.t("Remove the shaders from this game") }
}
