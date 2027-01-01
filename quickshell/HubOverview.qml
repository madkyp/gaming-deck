import QtQuick
import QtQuick.Layouts

ColumnLayout {
    property var last: hub.stats[0] || ({
    })
    property string query: encodeURIComponent(win.selGameName)

    Layout.fillWidth: true

    GridLayout {
        Layout.fillWidth: true
        columns: width < 680 ? 2 : 4
        columnSpacing: 10
        rowSpacing: 10

        Repeater {
            model: [[hub.tr("Integración", "Integration"), hub.steam ? (win.selGameWrapped ? "Steam  ✓" : "Steam  ·  " + hub.tr("Sin enlazar", "Unlinked")) : "Umbral", 1, pal.accent], ["FX Studio", win.gp.fx && !win.gp.pauseFx ? (hub.dataSet.preset || win.gp.fxMode || "FX") : hub.tr("Sin efectos", "Effects off"), 2, pal.violet], ["Crisol", win.deploymentWithoutList ? hub.tr("Despliegue sin lista", "Unlisted deployment") : (win.mods.profile || "—") + "  ·  " + (win.mods.enabled || 0) + " mods", 3, pal.sky], ["Proton", hub.g.compat || (hub.steam ? win.t("STEAM DEFAULT") : "Umbral"), 4, pal.amber], [hub.tr("Tiempo registrado", "Recorded time"), win.durationText(hub.g.playtime || gamePage.record.seconds || 0), 5, pal.accent], ["FPS  /  1% LOW", (last.avgFps || "—") + "  /  " + (last.low1 || "—"), 5, pal.sky], ["GPU  /  CPU  ·  °C", (last.gpuTempMax || gamePage.record.gpu || "—") + "  /  " + (last.cpuTempMax || gamePage.record.cpu || "—"), 5, pal.pink], [hub.tr("Espacio en disco", "Disk usage"), hub.g.size ? win.human(hub.g.size) : "—", 7, pal.violet]]

            delegate: Rectangle {
                required property var modelData

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 78
                radius: 12
                color: ma.containsMouse ? pal.cardHi : pal.card
                border.color: activeFocus ? pal.accent : pal.border
                activeFocusOnTab: true
                Keys.onReturnPressed: hub.tab = modelData[2]

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 13
                    spacing: 4

                    Text {
                        text: modelData[0]
                        font.pixelSize: 12
                        color: pal.dim
                    }

                    Text {
                        Layout.fillWidth: true
                        text: modelData[1]
                        color: modelData[3]
                        elide: Text.ElideRight
                        font.family: "Inter"
                        font.pixelSize: 15
                        font.bold: true
                    }

                }

                MouseArea {
                    id: ma

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: hub.tab = modelData[2]
                }

                Tip {
                    visible: ma.containsMouse
                    text: String(modelData[1])
                }

            }

        }

    }

    Flow {
        Layout.fillWidth: true
        spacing: 6

        Chip {
            label: hub.tr("Carpeta ↗", "Folder ↗")
            on: !!hub.folder
            onClicked: hub.open(hub.folder)
        }

        Chip {
            label: hub.tr("Prefijo ↗", "Prefix ↗")
            on: !!hub.prefix
            onClicked: hub.open(hub.prefix)
        }

        Chip {
            label: hub.tr("Partidas ↗", "Saves ↗")
            on: !!hub.dataSet.saves
            onClicked: hub.open(hub.dataSet.saves)
        }

        Chip {
            label: "SteamDB ↗"
            visible: hub.steam
            onClicked: Qt.openUrlExternally("https://steamdb.info/app/" + hub.g.id + "/")
        }

        Chip {
            label: "ProtonDB ↗"
            visible: hub.steam
            onClicked: Qt.openUrlExternally("https://www.protondb.com/app/" + hub.g.id)
        }

        Chip {
            label: "PCGamingWiki ↗"
            onClicked: Qt.openUrlExternally("https://www.pcgamingwiki.com/w/index.php?search=" + query)
        }

        Chip {
            label: "Nexus Mods ↗"
            onClicked: Qt.openUrlExternally("https://www.nexusmods.com/games?keyword=" + query)
        }

    }

}
