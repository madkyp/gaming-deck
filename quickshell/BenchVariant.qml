import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: bv
    property string v
    property color tint
    property alias label: bvLabel.text
    property alias env: bvEnv.text
    property alias args: bvArgs.text
    property string gm: ""        // "", "true", "false"
    property string fxv: ""       // "", "on", "off": the look on for this run, or not
    property string proton: ""    // "" = as is
    Layout.fillWidth: true
    implicitHeight: bvCol.implicitHeight + 16
    radius: 8; color: pal.card; border.width: 1; border.color: tint
    ColumnLayout {
        id: bvCol
        anchors.fill: parent; anchors.margins: 8; spacing: 6
        RowLayout {
            spacing: 6
            Text { text: bv.v; color: bv.tint; font.family: win.mono; font.pixelSize: 13; font.bold: true }
            Field { id: bvLabel; Layout.fillWidth: true; font.pixelSize: 11; placeholderText: win.t("name") }
        }
        Field { id: bvEnv; Layout.fillWidth: true; font.pixelSize: 10; placeholderText: win.t("extra env: VAR=1 VAR2=x") }
        Field { id: bvArgs; Layout.fillWidth: true; font.pixelSize: 10; placeholderText: win.t("args (replace the profile's)") }
        Flow {
            Layout.fillWidth: true; spacing: 4
            Text { text: "GAMEMODE"; color: pal.dim; font.family: win.mono; font.pixelSize: 8; height: 22; verticalAlignment: Text.AlignVCenter }
            Repeater {
                model: [["", win.t("PROFILE")], ["true", "ON"], ["false", "OFF"]]
                delegate: Chip { required property var modelData; label: modelData[1]; implicitHeight: 22
                                 active: bv.gm === modelData[0]; onClicked: bv.gm = modelData[0] }
            }
        }
        Flow {
            Layout.fillWidth: true; spacing: 4
            Text { text: "FX"; color: pal.dim; font.family: win.mono; font.pixelSize: 8; height: 22; verticalAlignment: Text.AlignVCenter }
            Repeater {
                model: [["", win.t("PROFILE")], ["on", "ON"], ["off", "OFF"]]
                delegate: Chip { required property var modelData; label: modelData[1]; implicitHeight: 22
                                 active: bv.fxv === modelData[0]; onClicked: bv.fxv = modelData[0] }
            }
        }
        Flow {
            Layout.fillWidth: true; spacing: 4
            visible: !win.fxUmbral
            Text { text: "PROTON"; color: pal.dim; font.family: win.mono; font.pixelSize: 8; height: 22; verticalAlignment: Text.AlignVCenter }
            Repeater {
                model: [{ name: "", display: win.t("AS IS") }].concat(win.tools)
                delegate: Chip { required property var modelData; label: modelData.display; implicitHeight: 22
                                 active: bv.proton === modelData.name; onClicked: bv.proton = modelData.name }
            }
        }
    }
}
