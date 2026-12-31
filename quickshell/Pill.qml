import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    property string label
    property color tint: pal.accent
    implicitWidth: pillTxt.implicitWidth + 12; implicitHeight: 16; radius: 8
    color: Qt.rgba(tint.r, tint.g, tint.b, 0.16); border.width: 1; border.color: Qt.rgba(tint.r, tint.g, tint.b, 0.55)
    Text {
        id: pillTxt; anchors.centerIn: parent; text: parent.label; color: parent.tint
        font.family: win.mono; font.pixelSize: 8; font.bold: true; font.letterSpacing: 1
    }
}
