import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: ab
    property string glyph
    property string label
    property bool boxed: false
    property bool on: true
    signal clicked
    Layout.fillWidth: true
    implicitHeight: col.implicitHeight
    opacity: on ? 1.0 : 0.3

    ColumnLayout {
        id: col
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 6
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 40; implicitHeight: 40; radius: 8
            color: ab.boxed && ab.on ? pal.cardHi : "transparent"
            border.color: ab.boxed && ab.on ? pal.accent : "transparent"
            border.width: 1
            Text {
                anchors.centerIn: parent
                text: ab.glyph; font.family: win.mono; font.pixelSize: 18
                color: ab.boxed && ab.on ? pal.accentHi : pal.text
            }
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: ab.label; color: pal.dim; font.family: win.mono
            font.pixelSize: 10; font.letterSpacing: 2
        }
    }
    MouseArea {
        anchors.fill: parent
        enabled: ab.on
        cursorShape: Qt.PointingHandCursor
        onClicked: ab.clicked()
    }
}
