import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    property string label
    property color tint: pal.accent
    width: 62; height: 20; radius: 4
    color: "transparent"
    border.color: tint; border.width: 1
    Text {
        anchors.centerIn: parent
        text: label.toUpperCase(); color: tint
        font.family: win.mono; font.pixelSize: 8; font.bold: true; font.letterSpacing: 1
    }
}
