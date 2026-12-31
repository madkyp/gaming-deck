import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

TextField {
    placeholderTextColor: pal.dim
    color: pal.text; font.family: win.mono; font.pixelSize: 12; leftPadding: 10
    background: Rectangle { color: "transparent"; border.color: parent.activeFocus ? pal.accent : pal.border; border.width: 1; radius: 6 }
}
