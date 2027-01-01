import QtQuick
import QtQuick.Layouts

ColumnLayout {
    Layout.fillWidth: true

    Flow {
        Layout.fillWidth: true
        spacing: 6

        Chip {
            label: hub.tr("Diagnosticar FX y DLL ↗", "Check FX and DLLs ↗")
            active: true
            onClicked: win.studio(4)
        }

        Chip {
            label: hub.tr("Salud ↗", "Health ↗")
            onClicked: win.gameView = "health"
        }

        Chip {
            label: hub.tr("Cachés ↗", "Caches ↗")
            onClicked: win.gameView = "shaders"
        }

        Chip {
            label: hub.tr("Copia del prefijo", "Back up prefix")
            on: !!hub.prefix && !win.gameBusy
            onClicked: hub.check(label, () => {
                return win.runGame(["prefix", "backup", hub.prefix], win.t("SAVING…"));
            })
        }

        Chip {
            label: hub.tr("Copias y restauración ↗", "Backup & restore ↗")
            onClicked: win.gameView = "maint"
        }

        Chip {
            label: hub.tr("Registro ↗", "Log ↗")
            on: !!hub.dataSet.log
            onClicked: hub.open(hub.dataSet.log)
        }

    }

    Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: pal.amber
        text: (hub.dataSet.issues || []).join("\n")
        visible: !!text
    }

    Text {
        color: pal.violet
        font.pixelSize: 14
        text: hub.tr("Recuperar parámetros de lanzamiento", "Restore launch parameters")
    }

    Flow {
        Layout.fillWidth: true
        spacing: 6

        Chip {
            visible: !!hub.dataSet.last
            label: hub.tr("Última salida correcta", "Last clean exit") + " · " + hub.stamp(hub.dataSet.last)
            onClicked: hub.check(label, () => {
                return hub.change("restore", "last");
            })
        }

        Repeater {
            model: (hub.dataSet.history || []).slice(0, 10)

            delegate: Chip {
                required property int index
                required property real modelData

                label: "↶ " + hub.stamp(modelData)
                on: !win.gameBusy
                onClicked: hub.check(label, () => {
                    return hub.change("restore", String(index));
                })
            }

        }

        Chip {
            label: hub.tr("Historial de presets ↗", "Preset history ↗")
            onClicked: win.studio(6)
        }

    }

    Text {
        text: hub.tr("Personalizar la ficha", "Customize game page")
        color: pal.violet
        font.pixelSize: 14
    }

    Flow {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: [2, 3, 4, 5, 6]

            delegate: Chip {
                required property int modelData

                label: hub.titles[modelData]
                active: !hub.hidden.includes(String(modelData))
                onClicked: hub.toggle(modelData)
            }

        }

        Chip {
            label: hub.tr("Restablecer banner", "Reset banner")
            visible: !!hub.prefs.hero
            onClicked: hub.display("hero", "")
        }

        Chip {
            label: hub.tr("Restablecer logo", "Reset logo")
            visible: !!hub.prefs.logo
            onClicked: hub.display("logo", "")
        }

    }

}
