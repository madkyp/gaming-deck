import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: lb
    property string content: ""
    property string placeholder: "// log output"
    property int base: 170
    property bool expanded: false
    Layout.preferredHeight: expanded ? Math.max(base * 2.5, 420) : base
    Layout.minimumHeight: 60
    radius: 8; color: pal.logBg
    border.color: pal.border; border.width: 1
    ScrollView {
        anchors.fill: parent
        anchors.margins: 8
        anchors.rightMargin: 30
        clip: true
        TextArea {
            readOnly: true
            text: lb.content || win.t(lb.placeholder)
            color: lb.content ? pal.text : pal.dim
            font.family: win.mono; font.pixelSize: 11
            wrapMode: TextArea.WordWrap
            background: null
            onTextChanged: cursorPosition = length
        }
    }
    // expand / shrink
    Rectangle {
        anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 6
        width: 22; height: 22; radius: 4
        color: expandMa.containsMouse ? pal.cardHi : "transparent"
        Text {
            anchors.centerIn: parent
            text: lb.expanded ? "" : ""
            color: pal.dim; font.family: win.mono; font.pixelSize: 11
        }
        MouseArea {
            id: expandMa
            anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: lb.expanded = !lb.expanded
        }
    }
}
