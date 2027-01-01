import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io

ColumnLayout {
    id: hub
    Layout.fillWidth: true
    spacing: 12
    property int tab: 0
    property var dataSet: ({})
    property var prefs: dataSet.prefs || ({})
    property var hidden: prefs.hidden || []
    property var captures: dataSet.shots || []
    property var stats: dataSet.stats || []
    property var saved: dataSet.saved || []
    property var g: win.selGameObj || ({})
    property bool steam: win.selGameSource === "steam"
    property bool es: win.lang === "es"
    property var titles: es ? ["General","Lanzamiento","FX Studio","Mods","Proton","Rendimiento","Capturas","Herramientas"]
                            : ["Overview","Launch","FX Studio","Mods","Proton","Performance","Screenshots","Tools"]
    property string prefix: steam ? (g.prefix ? g.library+"/steamapps/compatdata/"+g.id+"/pfx" : "") : g.prefixPath || ""
    property string folder: steam ? g.library+"/steamapps/common/"+g.installdir : g.installdir || ""
    property string picked: ""
    property string confirm: ""
    property bool menuOpen: false
    property bool refreshing: false
    property string focusKey: win.selGame
    onFocusKeyChanged: { tab=0; picked=""; dataSet={}; confirm=""; menuOpen=false; refresh() }
    onTabChanged: { confirm=""; menuOpen=false; gamePage.contentY=0 }
    function tr(esText,enText) { return es ? esText : enText }
    function stamp(t) { return t ? Qt.formatDateTime(new Date(t*1000),"dd/MM/yyyy  HH:mm") : "—" }
    function path(file) { return file ? "file://" + file.split("/").map(encodeURIComponent).join("/") : "" }
    function open(file) { if (file) Qt.openUrlExternally(path(file)) }
    function refresh() {
        if (!focusKey) return
        if (infoJob.running) { refreshing=true; return }
        refreshing=false; infoJob.request=focusKey; infoJob.running=true
    }
    function change(op,...args) { win.runGame(["hub",win.selGame,op].concat(args),win.t("SAVING…")) }
    function display(k,v) { change("display",k,v) }
    function check(id,fn) {
        if (confirm!==id) {confirm=id; return}
        confirm=""; fn()
    }
    function toggle(i) {
        var key=String(i)
        display("hidden",(hidden.includes(key)?hidden.filter(x=>x!==key):hidden.concat([key])).join(","))
    }
    Process {
        id: infoJob
        property string request
        command: [win.scriptPath,"hub",request,"info"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (infoJob.request!==hub.focusKey) return
                try {hub.dataSet=JSON.parse(text)||{}} catch(e) {hub.dataSet={}}
            }
        }
        onExited: if (hub.refreshing) Qt.callLater(hub.refresh)
    }
    Flow {
        Layout.fillWidth: true; spacing: 5
        Repeater {
            model: hub.titles
            delegate: Chip {
                required property string modelData
                required property int index
                visible: !hub.hidden.includes(String(index))
                label: modelData; active: hub.tab===index
                implicitHeight: 34
                onClicked: hub.tab=index
            }
        }
    }
    RowLayout {
        visible: hub.confirm!==""
        Layout.fillWidth: true
        Text { Layout.fillWidth: true; wrapMode: Text.Wrap; color: pal.amber; font.pixelSize: 13
            text: hub.tr("Pulsa de nuevo para confirmar  ·  ","Press again to confirm  ·  ")+hub.confirm }
        Chip {label: "×"; onClicked: hub.confirm=""}
    }
    HubContext { visible: hub.tab !== 0 && gamePage.height >= 930 }
    HubOverview { visible: hub.tab===0 }
    HubProfiles { visible: hub.tab===1 || hub.tab===2 }
    HubStats { visible: hub.tab===5 }
    HubShots { visible: hub.tab===6 }
    HubTools { visible: hub.tab===7 }
    Flow {
        visible: hub.tab===4; Layout.fillWidth: true; spacing: 6
        Chip { label: hub.tr("Pantalla y FPS ↗","Display & FPS ↗"); active: true; onClicked: win.studio(3) }
        Chip { label: hub.tr("Compatibilidad ↗","Compatibility ↗"); onClicked: win.gameView="health" }
        Repeater {
            model: hub.steam ? (hub.dataSet.runners || []) : []
            delegate: Chip {
                required property string modelData
                label: "↶ "+modelData
                on: !win.gameBusy
                onClicked: hub.check(label,()=>win.steamDo(["proton="+modelData],win.t("SETTING PROTON…")))
            }
        }
    }
    Text {
        visible: hub.tab===4; Layout.fillWidth: true; wrapMode: Text.Wrap
        color: pal.dim; font.pixelSize: 13
        text: (hub.g.compat || (hub.steam ? win.t("STEAM DEFAULT") : "Umbral"))+"   ·   Gamescope  "+(hub.dataSet.scope?"✓":"—")+
              hub.tr("   ·   HDR y VRR dependen de la pantalla y del compositor.","   ·   HDR and VRR require display and compositor support.")
    }
    RowLayout {
        visible: hub.tab===3
        Text { Layout.fillWidth: true; text: win.mods.layout===undefined ? hub.tr("Crisol no disponible para este juego","Crisol unavailable for this game") : hub.tr("Cargador","Loader")+"   ·   "+((win.mods.loader||{}).name || "—"); color: pal.dim; font.pixelSize: 13 }
        Chip { label: hub.tr("Copias ↗","Backups ↗"); on: !!(win.mods.saves||{}).copies; onClicked: hub.open(win.home+"/.local/share/crisol/saves/"+win.selGame.replace(/:/g,"_")) }
    }
}
