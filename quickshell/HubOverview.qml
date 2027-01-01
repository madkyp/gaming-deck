import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

ColumnLayout {
    id: overview
    spacing: 14
    readonly property bool tall: gamePage.height >= 1040 && width >= 700
    readonly property int seconds: hub.g.playtime || gamePage.record.seconds || 0
    readonly property bool temps: !!(last.gpuTempMax || last.cpuTempMax || gamePage.record.gpu || gamePage.record.cpu)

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
            model: [[hub.tr("Integración", "Integration"), hub.steam ? (win.selGameWrapped ? "Steam  ✓" : "Steam  ·  " + hub.tr("Sin enlazar", "Unlinked")) : "Umbral", 1, pal.accent], ["FX Studio", win.gp.fx && win.gp.pauseFx ? hub.tr("En pausa", "Paused") : win.gp.fx ? (hub.dataSet.preset || win.gp.fxMode || "FX") : hub.tr("Sin efectos", "Effects off"), 2, pal.violet], ["Crisol", win.deploymentWithoutList ? hub.tr("Despliegue sin lista", "Unlisted deployment") : (win.mods.profile || "—") + "  ·  " + (win.mods.enabled || 0) + " mods", 3, pal.sky], ["Proton", hub.g.compat || (hub.steam ? win.t("STEAM DEFAULT") : "Umbral"), 4, pal.amber],
                [hub.tr("Tiempo registrado","Recorded time"), seconds ? win.durationText(seconds) : hub.tr("Sin sesiones","No sessions"), 5, pal.accent],
                last.avgFps ? ["FPS  /  1% LOW", last.avgFps + "  /  " + (last.low1 || "—"), 5, pal.sky]
                            : [hub.tr("Registro de FPS","FPS logging"), win.gp.metrics ? hub.tr("Activado","On") : hub.tr("Desactivado","Off"), 5, pal.sky],
                temps ? ["GPU  /  CPU  ·  °C", (last.gpuTempMax || gamePage.record.gpu || "—") + "  /  " + (last.cpuTempMax || gamePage.record.cpu || "—"), 5, pal.pink]
                      : [hub.tr("Capturas","Screenshots"), hub.captures.length || hub.tr("Abrir galería","Open gallery"), 6, pal.pink],
                [hub.tr("Espacio en disco", "Disk usage"), hub.g.size ? win.human(hub.g.size) : "—", 7, pal.violet]]

            delegate: Rectangle {
                required property var modelData

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: overview.tall && gamePage.height > 1200 ? 88 : 72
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

    GridLayout {
        Layout.fillWidth: true
        columns: width < 700 ? 1 : 2
        columnSpacing: 10
        rowSpacing: 10
        Repeater {
            model: 2
            delegate: Rectangle {
                required property int index
                readonly property bool fxPanel: index === 1
                readonly property color tone: fxPanel ? pal.violet : pal.accent
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: overview.tall ? 154 : 138
                color: pal.card
                border.color: pal.border
                radius: 12
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: overview.tall ? 18 : 13
                    spacing: 6
                    RowLayout {
                        Rectangle { width: 4; height: 15; radius: 2; color: tone }
                        Text {
                            Layout.fillWidth: true
                            color: tone
                            font.family: win.mono
                            font.bold: true
                            font.letterSpacing: 2
                            font.pixelSize: 12
                            text: fxPanel ? "FX STUDIO" : hub.tr("LANZAMIENTO", "LAUNCH")
                        }
                        Text {
                            color: pal.dim
                            font.pixelSize: 12
                            text: fxPanel ? (hub.dataSet.version || "") : (gamePage.dirty ? hub.tr("Sin guardar","Unsaved") : "")
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        color: pal.text
                        font.bold: true
                        font.pixelSize: overview.tall ? 19 : 15
                        elide: Text.ElideRight
                        text: fxPanel ? (hub.dataSet.preset || (win.gp.fx ? win.gp.fxMode : hub.tr("Elige tu primer preset", "Choose your first preset")))
                                      : (win.gp.custom ? hub.tr("Perfil personalizado", "Custom profile") : hub.tr("Perfil predeterminado", "Default profile"))
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: pal.dim
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                        maximumLineCount: overview.tall ? 2 : 1
                        elide: Text.ElideRight
                        text: fxPanel ? ((hub.dataSet.chain || []).map(x => x.split("@")[0]).join("   ·   ") ||
                            hub.tr("Explora presets y compara el resultado en tus capturas.", "Browse presets and compare the results in your screenshots."))
                            : [win.gp.gamemode ? "GameMode" : "", win.gp.mangohud ? "MangoHud" : "", win.gp.overlay ? hub.tr("Temperaturas","Temperatures") : "",
                               win.gp.metrics ? hub.tr("Registro de sesión","Session logging") : "", win.gp.ionice ? "I/O" : "",
                               gamePage.prefixText ? hub.tr("Prefijo personalizado","Custom prefix") : "", gamePage.argsText ? hub.tr("Argumentos adicionales","Extra arguments") : ""].filter(Boolean).join("   ·   ") || hub.tr("Sin parámetros adicionales","No extra launch options")
                    }
                    RowLayout {
                        Chip {
                            active: true
                            tint: tone
                            label: fxPanel ? hub.tr("Galería ↗","Gallery ↗") : hub.tr("Editar perfil","Edit profile")
                            on: !fxPanel || !studioProc.running
                            onClicked: { if (fxPanel) win.studio(0); else hub.tab = 1 }
                        }
                        Chip {
                            label: fxPanel ? hub.tr("Editor ↗","Editor ↗") : hub.tr("Plantillas ↗","Templates ↗")
                            on: !studioProc.running
                            onClicked: win.studio(fxPanel ? 1 : 3)
                        }
                    }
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
