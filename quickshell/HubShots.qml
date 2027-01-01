import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    property bool favoritesOnly: false
    property var stars: hub.prefs.favorites || []
    property var pics: hub.captures.filter((p) => {
        return !favoritesOnly || stars.includes(p);
    })
    property string current: pics.includes(hub.picked) ? hub.picked : (pics[0] || "")

    Layout.fillWidth: true

    Flow {
        Layout.fillWidth: true
        spacing: 6

        Chip {
            label: "★ " + hub.tr("Favoritas", "Favorites")
            active: favoritesOnly
            onClicked: favoritesOnly = !favoritesOnly
        }

        Chip {
            label: hub.tr("Comparar ↗", "Compare ↗")
            onClicked: win.studio(2)
        }

        Chip {
            label: hub.tr("Importar imagen", "Import image")
            on: !win.gameBusy
            onClicked: hub.change("import")
        }

        Chip {
            label: "↻"
            onClicked: hub.refresh()
        }

    }

    Text {
        visible: !current
        color: pal.dim
        text: hub.tr("Sin capturas en esta selección", "No screenshots in this selection")
    }

    Image {
        visible: !!current
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(220, Math.min(width * 0.56, gamePage.height - 950))
        source: hub.path(current)
        asynchronous: true
        sourceSize.width: 1200
        fillMode: Image.PreserveAspectFit

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: hub.open(current)
        }

    }

    Flow {
        visible: !!current
        Layout.fillWidth: true
        spacing: 6

        Chip {
            label: stars.includes(current) ? "★" : "☆"
            tint: pal.amber
            active: true
            onClicked: hub.display("favorite", current)
        }

        Chip {
            label: hub.tr("Ampliar", "Full size")
            onClicked: hub.open(current)
        }

        Repeater {
            model: ["cover", "hero", "logo"]

            delegate: Chip {
                required property string modelData
                required property int index

                label: (hub.es ? ["Portada", "Banner", "Logotipo"] : ["Cover", "Banner", "Logo"])[index]
                on: !win.gameBusy
                onClicked: hub.check(label, () => {
                    return hub.display(modelData, current);
                })
            }

        }

    }

    ListView {
        visible: pics.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: 96
        clip: true
        spacing: 8
        orientation: ListView.Horizontal
        model: pics

        ScrollBar.horizontal: ScrollBar {
        }

        delegate: Rectangle {
            required property string modelData

            width: 138
            height: 82
            radius: 6
            color: pal.card
            border.color: current === modelData ? pal.accent : pal.border

            Image {
                anchors.fill: parent
                anchors.margins: 4
                source: hub.path(modelData)
                sourceSize.width: 262
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
            }

            MouseArea {
                anchors.fill: parent
                onClicked: hub.picked = modelData
            }

        }

    }

}
