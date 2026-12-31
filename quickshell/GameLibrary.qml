import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

GridView {
    id: coverGrid
    Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumHeight: 200
    visible: win.gameView === "library"
    clip: true
    property int mode: 0
    property string query: ""
    model: {
        var q = query.trim().toLowerCase()
        var list = win.games.filter(g => (g.name || "").toLowerCase().includes(q) &&
            (mode === 0 || (mode === 1 ? !!visual.records[g.key] : visual.favorite(g.key))))
        if (mode === 1) list.sort((a,b) => visual.records[b.key].last - visual.records[a.key].last)
        return list
    }
    onModelChanged: positionViewAtBeginning()
    EmptyHint {
        visible: win.games.length > 0 && coverGrid.count === 0
        title: win.lang === "es" ? "Sin coincidencias" : "No matches"
        sub: win.lang === "es" ? "Prueba otro filtro o marca una portada con ★" : "Try another filter or star a cover"
    }
    boundsBehavior: Flickable.StopAtBounds
    property int cols: Math.max(2, Math.floor(width / visual.tile))
    cellWidth: Math.floor(width / cols); cellHeight: Math.round(cellWidth * 1.5)
    ScrollBar.vertical: ScrollBar {}
    EmptyHint {
        visible: win.games.length === 0
        title: jobs.gamesProc.running ? win.t("READING YOUR LIBRARY…") : win.t("NO GAMES FOUND")
        sub: jobs.gamesProc.running ? "" : win.t("installed Steam games and Umbral games show up here")
    }
    delegate: Item {
        required property var modelData
        width: coverGrid.cellWidth; height: coverGrid.cellHeight
        Rectangle {
            anchors.fill: parent; anchors.margins: 7; anchors.topMargin: 13; anchors.bottomMargin: 2
            color: "#70000000"; radius: 14
        }
        Rectangle {
            id: coverCard
            property bool hovered: hover.hovered || activeFocus
            HoverHandler { id: hover }
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: modelData.name
            Keys.onReturnPressed: { win.selectGame(modelData); win.gameView = "game" }
            onHoveredChanged: if (hovered) visual.artwork = modelData.hero || modelData.cover || ""
            anchors.fill: parent; anchors.margins: 7
            radius: 12; clip: true; color: pal.card
            border.width: coverCard.hovered || win.selGame === modelData.key ? 2 : 1
            border.color: coverCard.hovered ? pal.accent : (win.selGame === modelData.key ? pal.violet : pal.border)
            scale: coverCard.hovered ? 1.035 : 1.0
            Behavior on scale { NumberAnimation { duration: visual.motion ? 180 : 0; easing.type: Easing.OutCubic } }
            Image {
                anchors.fill: parent; anchors.margins: 1
                retainWhileLoading: false
                source: modelData.cover ? "file://" + modelData.cover : ""
                fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 360
            }
            // no artwork: the name on a soft gradient
            Rectangle {
                anchors.fill: parent; visible: !modelData.cover; radius: 12
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#1b2540" }
                    GradientStop { position: 1.0; color: "#0c0e16" }
                }
                Text {
                    anchors.centerIn: parent; width: parent.width - 24
                    horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                    text: modelData.name; color: pal.text; font.pixelSize: 15; font.bold: true
                }
            }
            // The cover can paint into a Rectangle's rounded corners in Qt Quick.
            // Cut out only the corners; this also works with software rendering.
            Canvas {
                anchors.fill: parent
                property color stroke: coverCard.border.color
                onStrokeChanged: requestPaint()
                onPaint: {
                    var c = getContext("2d")
                    c.reset()
                    var r = 12
                    c.fillStyle = pal.bg
                    c.beginPath()
                    c.rect(0,0,width,height)
                    c.moveTo(r,0)
                    c.arcTo(0,0,0,r,r)
                    c.arcTo(0,height,r,height,r)
                    c.arcTo(width,height,width,height-r,r)
                    c.arcTo(width,0,width-r,0,r)
                    c.closePath()
                    c.fill()
                    c.beginPath()
                    c.roundedRect(1,1,width-2,height-2,11,11)
                    c.strokeStyle = stroke
                    c.lineWidth = 1.5
                    c.stroke()
                }
            }
            // bottom shade with the name and tags
            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: parent.height * 0.45; radius: 12
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#0007080d" }
                    GradientStop { position: 1.0; color: "#f207080d" }
                }
            }
            ColumnLayout {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.margins: 10; spacing: 5
                Text {
                    Layout.fillWidth: true; visible: !!modelData.cover
                    text: modelData.name; color: pal.text; elide: Text.ElideRight
                    font.pixelSize: 12; font.bold: true
                }
                Flow {
                    Layout.fillWidth: true; spacing: 4
                    Pill { label: modelData.source === "umbral" ? "UMBRAL" : "STEAM"; tint: modelData.source === "umbral" ? pal.pink : pal.sky }
                    Pill {
                        visible: !!(win.pdb[modelData.id] || {}).tier
                        label: String((win.pdb[modelData.id] || {}).tier || "").toUpperCase(); tint: win.tierColor((win.pdb[modelData.id] || {}).tier)
                    }
                    Pill { visible: (visual.badges[modelData.key] || {}).fx ?? !!(win.fxScanByKey[modelData.key] || {}).current; label: "FX"; tint: pal.accent }
                    Pill {
                        property var badge: visual.badges[modelData.key] || ({})
                        visible: badge.mods > 0; label: "MODS " + (badge.mods || 0)
                        tint: badge.applied ? pal.violet : pal.amber
                    }
                    Pill { visible: modelData.new === true; label: win.t("NEW"); tint: pal.amber }
                    Pill { visible: !!modelData.update; label: "\uf021 " + win.t("UPDATE"); tint: pal.amber }
                }
            }
            MouseArea {
                id: coverMa
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { win.selectGame(modelData); win.gameView = "game"; }
            }
            Chip {
                anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 9
                visible: coverCard.hovered || active
                label: active ? "★" : "☆"; tint: pal.amber; active: visual.favorite(modelData.key)
                color: "#de0c0e16"
                tip: win.lang === "es" ? "Favorito" : "Favorite"
                onClicked: visual.toggle(modelData.key)
            }
            MiniBtn {
                anchors.centerIn: parent
                visible: coverCard.hovered
                label: modelData.update ? win.t("UPDATE IN STEAM") : "▶  " + win.t("PLAY")
                color: "#f014343b"; on: !win.gameBusy
                onClicked: visual.play(modelData)
            }
        }
    }
}
