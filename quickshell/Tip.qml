import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ToolTip {
    id: tipc
    delay: 450
    padding: 7
    width: Math.min(380, tipText.implicitWidth + leftPadding + rightPadding)
    contentItem: Text {
        id: tipText
        text: tipc.text; wrapMode: Text.WordWrap
        color: pal.text; font.family: win.mono; font.pixelSize: 10
    }
    background: Rectangle { color: pal.cardHi; border.color: pal.accent; border.width: 1; radius: 6 }
}
