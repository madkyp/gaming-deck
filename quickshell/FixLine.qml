import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

RowLayout {
    property string cmd
    spacing: 6
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: fixTxt.implicitHeight + 10
        radius: 4; color: pal.logBg; border.color: pal.border; border.width: 1
        Text {
            id: fixTxt
            anchors.fill: parent; anchors.margins: 5
            text: cmd === "reboot" ? win.t("Restart the PC") : "$ " + cmd
            wrapMode: Text.WrapAnywhere
            color: pal.sky; font.family: win.mono; font.pixelSize: 10
        }
    }
    Chip {
        visible: cmd !== "reboot"
        label: win.copiedFix === cmd ? win.t("COPIED ✓") : win.t("COPY")
        tint: pal.ok; active: win.copiedFix === cmd
        onClicked: {
            jobs.fixCopyProc.command = ["wl-copy", "--", cmd];
            jobs.fixCopyProc.running = true;
            win.copiedFix = cmd; jobs.copiedTimer.restart();
        }
    }
}
