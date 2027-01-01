import QtQuick
import QtQuick.Layouts

Rectangle {
    id: panel
    Layout.fillWidth: true
    readonly property bool roomy: gamePage.height >= 1000 && width > 680
    readonly property var dataSet: hub.dataSet
    readonly property var m: win.mods || ({})
    readonly property var sessions: gamePage.record.samples || []
    readonly property var lastSession: sessions[0] || ({})
    readonly property color tone: [pal.accent, pal.accent, pal.violet, pal.sky, pal.amber, pal.accent, pal.violet, pal.sky][hub.tab]
    readonly property string none: hub.tr("Sin datos", "No data")
    function count(list) { return (list || []).length }
    function status(flag) { return flag ? hub.tr("Disponible","Available") : hub.tr("No detectado","Not detected") }
    function lastDate(time) { return time ? hub.stamp(time) : none }
    readonly property var facts: {
        switch (hub.tab) {
        case 1:
            return [[hub.tr("Origen","Source"), hub.steam ? (win.selGameWrapped ? "Steam ✓" : hub.tr("Steam sin enlazar","Steam unlinked")) : "Umbral"],
                    [hub.tr("Perfiles guardados","Saved profiles"), hub.saved.filter(p => p.launch).length],
                    [hub.tr("Última revisión","Last revision"),lastDate((dataSet.history || [])[0])]]
        case 2:
            return [[hub.tr("Motor configurado","Configured engine"),win.gp.fxMode || none],
                    [hub.tr("Presets guardados","Saved presets"),hub.saved.filter(p => p.fx).length],
                    [hub.tr("Capturas","Screenshots"),hub.captures.length]]
        case 3:
            return [[hub.tr("Formato","Layout"),m.layout || none],
                    [hub.tr("Cargador instalado","Installed loader"),m.loader?.installed ? m.loader.name : none],
                    [hub.tr("Última copia","Latest backup"),lastDate(m.saves?.last)]]
        case 4:
            return [[hub.tr("Entorno","Runtime"),hub.g.compat || (hub.steam ? win.t("STEAM DEFAULT") : "Umbral")],
                    ["Gamescope",status(dataSet.scope)],["MangoHud",status(dataSet.tools)]]
        case 5:
            return [[hub.tr("Última sesión","Latest session"),lastDate(lastSession.start)],
                    [hub.tr("Duración","Duration"),lastSession.duration ? win.durationText(lastSession.duration) : none],
                    [hub.tr("Tiempo registrado","Recorded time"),hub.g.playtime || gamePage.record.seconds ? win.durationText(hub.g.playtime || gamePage.record.seconds) : none]]
        case 6:
            return [[hub.tr("Imágenes","Images"),hub.captures.length],
                    [hub.tr("Favoritas","Favorites"),hub.captures.filter(p => (hub.prefs.favorites || []).includes(p)).length],
                    [hub.tr("Banner","Banner"),hub.prefs.hero ? hub.tr("Personalizado","Custom") : hub.tr("Original","Original")]]
        case 7:
            return [[hub.tr("Avisos de FX","FX warnings"),count(dataSet.issues)],
                    [hub.tr("Revisiones","Revisions"),count(dataSet.history)],
                    [hub.tr("Última salida correcta","Last clean exit"),lastDate(dataSet.last)]]
        default: return []
        }
    }
    readonly property string hint: {
        switch (hub.tab) {
        case 1: return hub.tr("Prueba otro perfil desde Jugar → Otro perfil. Solo se usarán sus parámetros durante ese inicio.","Try Play → Another profile to use its launch settings just once.")
        case 2: return hub.tr("Guarda el preset antes de editarlo. En Capturas puedes marcar favoritas para comparar el resultado.","Save your preset before editing. Star screenshots to compare the results.")
        case 3: return m.layout === "me3" && hub.steam && m.applied ? hub.tr("Puedes omitir ME3 durante un inicio desde el menú Jugar.","Skip ME3 for one launch from the Play menu.") :
            hub.tr("Gestiona los archivos instalados desde Crisol. Cambiar de perfil de lanzamiento no los retira.","Manage deployed files in Crisol. Switching launch profiles leaves them in place.")
        case 4: return hub.tr("Comprueba la compatibilidad antes de cambiar de versión. Las opciones de pantalla se configuran en FX Studio.","Check compatibility before switching versions. Set up display options in FX Studio.")
        case 5: return hub.tr("El gráfico usa las últimas sesiones disponibles. Pasa el cursor por una barra para consultar su fecha y duración.","The chart uses recent sessions. Hover over a bar to see its date and duration.")
        case 6: return hub.tr("Importa una imagen para usarla como portada, banner o logotipo. Puedes recuperar el banner y el logo originales en Herramientas.","Import an image as cover, banner or logo. Restore the original banner and logo in Tools.")
        case 7: return hub.tr("El historial recupera los parámetros de lanzamiento. Los efectos tienen su propio historial de presets.","History restores launch settings. Effects have a separate preset history.")
        default: return ""
        }
    }
    implicitHeight: body.implicitHeight + 32
    color: pal.card
    border.color: pal.border
    radius: 12
    RowLayout {
        id: body
        anchors.fill: parent
        anchors.margins: 16
        spacing: 18
        Image {
            visible: panel.roomy && !!hub.g.cover && status === Image.Ready
            Layout.preferredHeight: 174
            Layout.preferredWidth: 116
            source: panel.visible && panel.roomy ? hub.path(hub.g.cover) : ""
            asynchronous: true
            sourceSize.width: 260
            fillMode: Image.PreserveAspectCrop
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: panel.roomy ? 16 : 10
            Text {
                text: hub.titles[hub.tab].toUpperCase()
                color: panel.tone
                font.family: win.mono
                font.bold: true
                font.letterSpacing: 2
                font.pixelSize: 12
            }
            GridLayout {
                Layout.fillWidth: true
                columns: panel.width < 525 ? 1 : 3
                columnSpacing: 10
                Repeater {
                    model: panel.facts
                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Text { Layout.fillWidth: true; text: modelData[0]; color: pal.dim; font.pixelSize: 12; elide: Text.ElideRight }
                        Text { Layout.fillWidth: true; text: String(modelData[1]); color: pal.text; font.bold: true; font.pixelSize: panel.roomy ? 16 : 14; elide: Text.ElideRight }
                    }
                }
            }
            Text {
                Layout.fillWidth: true
                visible: panel.roomy
                color: pal.dim
                wrapMode: Text.Wrap
                font.pixelSize: 13
                text: panel.hint
            }
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Chip { visible: hub.tab===1; label: hub.tr("Validar en Studio ↗","Validate in Studio ↗"); on: !gamePage.dirty; onClicked: win.studio(3) }
                Chip { visible: hub.tab===1 || hub.tab===2; label: hub.tr("Historial de presets ↗","Preset history ↗"); onClicked: win.studio(6) }
                Chip { visible: hub.tab===2 || hub.tab===7; label: hub.tr("Rendimiento ↗","Performance ↗"); onClicked: win.studio(5) }
                Chip { visible: hub.tab===3 || hub.tab===7; label: hub.tr("Partidas ↗","Saves ↗"); on: !!panel.dataSet.saves; onClicked: hub.open(panel.dataSet.saves) }
                Chip { visible: hub.tab===3 || hub.tab===4 || hub.tab===7; label: hub.tr("Carpeta ↗","Folder ↗"); on: !!hub.folder; onClicked: hub.open(hub.folder) }
                Chip { visible: hub.tab===4; label: hub.tr("Prefijo ↗","Prefix ↗"); on: !!hub.prefix; onClicked: hub.open(hub.prefix) }
                Chip { visible: hub.tab===4 && hub.steam; label: "ProtonDB ↗"; onClicked: Qt.openUrlExternally("https://www.protondb.com/app/"+hub.g.id) }
                Chip { visible: hub.tab===5; label: hub.tr("Menú Jugar","Play menu"); onClicked: { hub.menuOpen=true; gamePage.contentY=0 } }
                Chip { visible: hub.tab===6; label: hub.tr("Galería de Studio ↗","Studio gallery ↗"); onClicked: win.studio(0) }
            }
        }
    }
}
