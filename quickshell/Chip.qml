import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: chip
    property string label
    property bool active: false
    property bool on: true
    property color tint: pal.accent
    property string tip: ""
    activeFocusOnTab: on && visible
    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.onPressAction: if (on) clicked()
    Keys.onSpacePressed: if (on) clicked()
    Keys.onReturnPressed: if (on) clicked()
    signal clicked
    implicitWidth: ct.implicitWidth + 16
    implicitHeight: 26
    radius: 5
    opacity: on ? 1.0 : 0.35
    color: active ? pal.cardHi : "transparent"
    border.color: activeFocus || hoverState.hovered ? pal.accentHi : active ? tint : pal.border
    border.width: 1
    Text {
        id: ct
        anchors.centerIn: parent
        text: chip.label; font.family: win.mono; font.pixelSize: 10
        font.bold: true; font.letterSpacing: 1
        color: chip.active ? chip.tint : pal.dim
    }
    HoverHandler { id: hoverState; enabled: parent.on }
    Behavior on border.color { ColorAnimation { duration: visual.motion ? 150 : 0 } }
    MouseArea {
        id: chipMa
        anchors.fill: parent; enabled: chip.on; hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
    Tip { visible: chip.tip !== "" && chipMa.containsMouse; text: chip.tip }
}
