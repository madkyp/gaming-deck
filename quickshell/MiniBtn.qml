import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: mb
    property string label
    property bool on: true
    property bool primary: true
    property color tint: pal.accent
    activeFocusOnTab: on && visible
    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.onPressAction: if (on) clicked()
    Keys.onSpacePressed: if (on) clicked()
    Keys.onReturnPressed: if (on) clicked()
    signal clicked
    // never narrower than its text (Spanish labels are longer); a fixed width
    // given by a layout still fits: the text shrinks a little as a last resort
    implicitWidth: Math.max(76, mbTxt.implicitWidth + 18)
    width: implicitWidth; height: 30; radius: 6
    color: primary && on ? pal.cardHi : "transparent"
    border.color: activeFocus || hoverState.hovered ? pal.accentHi : primary && on ? tint : pal.border
    border.width: 1
    opacity: on ? 1.0 : 0.4
    Text {
        id: mbTxt
        anchors.centerIn: parent
        width: Math.min(implicitWidth, mb.width - 8)
        horizontalAlignment: Text.AlignHCenter
        fontSizeMode: Text.HorizontalFit; minimumPixelSize: 6
        text: mb.label
        color: mb.primary && mb.on ? pal.accentHi : pal.dim
        font.family: win.mono; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1
    }
    HoverHandler { id: hoverState; enabled: parent.on }
    Behavior on border.color { ColorAnimation { duration: visual.motion ? 150 : 0 } }
    MouseArea {
        anchors.fill: parent; enabled: mb.on
        cursorShape: Qt.PointingHandCursor
        onClicked: mb.clicked()
    }
}
