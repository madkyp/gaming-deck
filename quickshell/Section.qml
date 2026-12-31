import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

RowLayout {
    property string label
    property string info: ""
    spacing: 9
    Rectangle { width: 7; height: 7; color: pal.accent; Layout.alignment: Qt.AlignVCenter }
    Text {
        text: label
        color: pal.text; font.family: win.mono
        font.pixelSize: 12; font.letterSpacing: 4; font.bold: true
    }
    Text {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        visible: info !== ""
        text: info; elide: Text.ElideLeft
        color: pal.dim; font.family: win.mono
        font.pixelSize: 12; font.letterSpacing: 2
    }
}
