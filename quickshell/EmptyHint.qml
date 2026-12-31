import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    property string title
    property string sub: ""
    anchors.centerIn: parent
    spacing: 8
    Text {
        Layout.alignment: Qt.AlignHCenter
        text: "力"; color: "#141127"; font.pixelSize: 96; font.bold: true
    }
    Text {
        Layout.alignment: Qt.AlignHCenter
        text: title; color: pal.dim; font.family: win.mono; font.pixelSize: 12; font.letterSpacing: 2
    }
    Text {
        Layout.alignment: Qt.AlignHCenter
        visible: sub !== ""
        text: sub; color: pal.dim; font.family: win.mono; font.pixelSize: 10
    }
}
