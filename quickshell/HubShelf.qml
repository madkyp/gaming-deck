import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    Layout.fillWidth: true
    visible: candidates.length > 0
    spacing: 10
    readonly property var candidates: gamePage.visible && gamePage.height >= 1040 && gamePage.width > 714 && hub.tab !== 5 && (hub.tab !== 6 || !hub.captures.length) ? visibleGames() : []
    function visibleGames() {
        return win.games.filter(g => g.key !== win.selGame && g.cover)
            .sort((a,b) => Number(visual.favorite(b.key)) - Number(visual.favorite(a.key)) ||
                (visual.records[b.key]?.last || 0) - (visual.records[a.key]?.last || 0))
    }
    RowLayout {
        Text {
            Layout.fillWidth: true
            text: hub.tr("EN TU BIBLIOTECA", "IN YOUR LIBRARY")
            color: pal.text
            font.family: win.mono
            font.letterSpacing: 2
            font.bold: true
            font.pixelSize: 12
        }
        Chip {
            label: hub.tr("Ver todos →","View all →")
            on: !gamePage.dirty && !win.gameBusy
            onClicked: win.gameView = "library"
        }
    }
    ListView {
        id: shelf
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(124, Math.min(244, gamePage.height - (hub.tab === 0 ? 1050 : 1010)))
        orientation: ListView.Horizontal
        clip: true
        spacing: 10
        model: parent.candidates
        ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
        boundsBehavior: Flickable.StopAtBounds
        delegate: Rectangle {
            required property var modelData
            height: shelf.height
            width: (shelf.width + shelf.spacing) / Math.max(2, Math.round(shelf.width / (height * 0.70 + shelf.spacing))) - shelf.spacing
            radius: 9
            color: pal.card
            border.color: hover.containsMouse || activeFocus ? pal.accent : pal.border
            activeFocusOnTab: true
            function choose() {
                if (!gamePage.dirty && !win.gameBusy && !jobs.gprofProc.running && !jobs.modsProc.running)
                    win.selectGame(modelData)
            }
            Keys.onReturnPressed: choose()
            Image {
                anchors.fill: parent
                anchors.margins: 3
                source: hub.path(modelData.cover)
                asynchronous: true
                sourceSize.width: 320
                fillMode: Image.PreserveAspectCrop
            }
            MouseArea {
                id: hover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: gamePage.dirty ? Qt.ForbiddenCursor : Qt.PointingHandCursor
                onClicked: parent.choose()
            }
            Tip { visible: hover.containsMouse; text: gamePage.dirty ? hub.tr("Guarda primero el perfil","Save your profile first") : modelData.name }
        }
    }
}
