import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Flickable {
    property alias envText: gEnv.text
    property alias prefixText: gPrefix.text
    property alias argsText: gArgs.text
    id: gamePage
    property alias section: hub.tab
    property alias playMenu: hub.menuOpen
    property string launchBaseline: ""
    property bool dirty: launchBaseline!=="" && launchBaseline!==signature()
    property string nextMode:""
    property string nextProfile:""
    function signature() {return JSON.stringify([key,win.gp,gEnv.text,gPrefix.text,gArgs.text])}
    function reloadHub() {hub.refresh()}
    function temporary(mode,id) {
        hub.menuOpen=false
        nextMode=mode;nextProfile=id || ""
        win.launchChecked("temporary")
    }
    function runOnce() {
        if (nextMode==="minimal") win.runGame(["minimal",key],win.t("LAUNCHING…"))
        else win.runGame(["once",key,nextMode,nextProfile],win.t("LAUNCHING…"))
    }
    property bool advanced: false
    property var record: visual.records[win.selGame] || ({})
    property string key: win.selGame
    onKeyChanged: { launchBaseline=""; advanced = false; contentY = 0 }
    Layout.fillWidth: true; Layout.fillHeight: true
    visible: win.gameView === "game" && win.selGame !== ""
    clip: true; contentWidth: width; contentHeight: gameCol.implicitHeight + 8
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}
    ColumnLayout {
        id: gameCol
        width: gamePage.width - 14; spacing: 12

        // banner: Steam's hero image (or the cover), the logo, PLAY
        Rectangle {
            id: heroBox
            Layout.fillWidth: true; Layout.preferredHeight: Math.max(240,Math.min(410, gamePage.width * 0.42, gamePage.height * 0.32))
            radius: 14; clip: true; color: pal.card; border.color: pal.border; border.width: 1
            property var g: win.selGameObj || ({})
            Image {
                anchors.fill: parent; anchors.margins: 1
                source: hub.prefs.hero ? hub.path(hub.prefs.hero) : heroBox.g.hero ? "file://" + heroBox.g.hero : (heroBox.g.cover ? "file://" + heroBox.g.cover : "")
                fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 1400
                opacity: hub.prefs.hero || heroBox.g.hero ? 1.0 : 0.35
            }
            Rectangle {
                anchors.fill: parent; radius: 14
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#e807080d" }
                    GradientStop { position: 0.55; color: "#7007080d" }
                    GradientStop { position: 1.0; color: "#1007080d" }
                }
            }
            Chip {
                anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 14
                label: "←  " + win.t("LIBRARY"); onClicked: win.gameView = "library"
            }
            // the library cover: one of your own (e.g. an Umbral game without one), or back to the original
            Row {
                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 14; spacing: 6
                Chip {
                    label: win.t("SteamGridDB ↗"); tip: win.t("Covers made by players: download one, then CHANGE COVER")
                    onClicked: Qt.openUrlExternally("https://www.steamgriddb.com/search/grids?term=" + encodeURIComponent(win.selGameName))
                }
                Chip {
                    label: win.t("CHANGE COVER"); on: !win.gameBusy && !jobs.coverPickProc.running
                    tip: win.t("Pick an image (PNG, JPEG or WebP; portrait, like 600×900) for this game in the library")
                    onClicked: jobs.coverPickProc.running = true
                }
                Chip {
                    visible: heroBox.g.ownCover === true; label: "✕"; tint: pal.bad; on: !win.gameBusy
                    tip: win.t("Back to the game's own cover")
                    onClicked: win.runGame(["cover", "clear", win.selGame], win.t("SAVING…"))
                }
            }
            ColumnLayout {
                anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 22
                width: parent.width * 0.6; spacing: 10
                Image {
                    visible: !!hub.prefs.logo || !!heroBox.g.logo
                    source: hub.prefs.logo ? hub.path(hub.prefs.logo) : heroBox.g.logo ? "file://" + heroBox.g.logo : ""
                    fillMode: Image.PreserveAspectFit; asynchronous: true
                    Layout.preferredWidth: 340; Layout.preferredHeight: 96
                    horizontalAlignment: Image.AlignLeft; verticalAlignment: Image.AlignBottom
                    sourceSize.width: 680
                }
                Text {
                    visible: !hub.prefs.logo && !heroBox.g.logo
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: win.selGameName; color: pal.text; font.pixelSize: 28; font.bold: true
                }
                Flow {
                    Layout.fillWidth: true; spacing: 6
                    Pill { label: win.selGameSource === "umbral" ? "UMBRAL" : "STEAM"; tint: win.selGameSource === "umbral" ? pal.pink : pal.sky }
                    Pill {
                        visible: !!(win.pdb[win.selGameId] || {}).tier
                        label: "PROTONDB " + String((win.pdb[win.selGameId] || {}).tier || "").toUpperCase(); tint: win.tierColor((win.pdb[win.selGameId] || {}).tier)
                    }
                    Pill { visible: !!heroBox.g.size; label: win.human(heroBox.g.size); tint: pal.dim }
                    Pill { visible: heroBox.g.wrapped === true; label: win.t("◆ LAUNCHED THROUGH THE DECK"); tint: pal.accent }
                }
            }
            Rectangle {
                anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 22
                width: playTxt.implicitWidth + 96; height: 50; radius: 25
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: playTxt.text
                Keys.onReturnPressed: if (playMouse.enabled) { if (win.selUpdate) win.openSteamPage(); else win.launchChecked("play") }
                scale: playMouse.containsMouse || activeFocus ? 1.035 : 1
                Behavior on scale { NumberAnimation { duration: visual.motion ? 180 : 0 } }
                opacity: win.gameBusy ? 0.5 : 1.0
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: pal.accent }
                    GradientStop { position: 1.0; color: pal.violet }
                }
                Text {
                    id: playTxt; anchors.centerIn: parent; anchors.horizontalCenterOffset: -16
                    text: win.selUpdate ? "\uf021  " + win.t("UPDATE IN STEAM") : "▶  " + win.t("PLAY"); color: pal.bg
                    font.family: win.mono; font.pixelSize: 13; font.bold: true; font.letterSpacing: 3
                }
                MouseArea {
                    id: playMouse; hoverEnabled: true; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; enabled: !win.gameBusy && !jobs.gprofProc.running && !jobs.modsProc.running
                    onClicked: if (win.selUpdate) win.openSteamPage(); else win.launchChecked("play")
                }
                Text {
                    anchors.right:parent.right;anchors.rightMargin:15;anchors.verticalCenter:parent.verticalCenter
                    text:hub.menuOpen?"▴":"▾";font.pixelSize:20;color:pal.bg
                    MouseArea {anchors.centerIn:parent;width:40;height:44;cursorShape:Qt.PointingHandCursor
                        enabled:playMouse.enabled && !win.selUpdate
                        onClicked:hub.menuOpen=!hub.menuOpen}
                }
            }
        }
    Flow {
        visible:hub.menuOpen;Layout.fillWidth:true;spacing:6
        Chip {label:hub.tr("Perfil activo","Active profile");onClicked:{hub.menuOpen=false;win.launchChecked("play")}}
        Chip {label:hub.tr("Sin FX","Skip FX");onClicked:gamePage.temporary("nofx")}
        Chip {label:hub.tr("Sin mods ME3","Skip ME3");on:win.mods.layout==="me3" && !!win.mods.applied;tip:hub.tr("Los mods instalados en disco se gestionan en Crisol","Manage deployed files in Crisol");onClicked:gamePage.temporary("nome3")}
        Chip {label:hub.tr("Inicio mínimo","Minimal launch");tip:hub.tr("Omite Gaming Deck. Conserva los archivos del juego.","Skip Deck settings. Game files stay in place.");onClicked:gamePage.temporary("minimal")}
        Chip {label:hub.tr("Otro perfil…","Another profile…");onClicked:{hub.menuOpen=false;hub.tab=1}}
        Chip {label:hub.tr("Medir sesión","Record session");on:!!hub.dataSet.tools;onClicked:gamePage.temporary("benchmark")}
    }
    RowLayout {
        Layout.fillWidth: true
        Chip { label: visual.favorite(win.selGame) ? "★" : "☆"; active: visual.favorite(win.selGame); tint: pal.amber; onClicked: visual.toggle(win.selGame) }
        Text {
            Layout.fillWidth: true; color: pal.dim; elide: Text.ElideRight; font.family: "Inter"; font.pixelSize: 13
            text: gamePage.record.last ? (win.lang === "es" ? "Última sesión  " : "Last session  ") + win.agoText(gamePage.record.last)
                + "     ·     " + win.durationText(gamePage.record.seconds) + (win.lang === "es" ? " en sesiones registradas" : " in recorded sessions")
                : (win.lang === "es" ? "Sin sesiones registradas" : "No recorded sessions")
        }
        Chip { label: "FX STUDIO  ↗"; active: true; on: win.fxGame && !studioProc.running && !win.gameBusy; onClicked: win.studio() }
    }

    // a Steam update waiting: no PLAY until it's in (a game that changed can break mods, FX or a profile)
    Rectangle {
        Layout.fillWidth: true
        visible: !!win.selUpdate
        implicitHeight: updRow.implicitHeight + 18; radius: 8
        color: Qt.rgba(0.98, 0.75, 0.14, 0.08); border.color: pal.amber; border.width: 1
        RowLayout {
            id: updRow; anchors.fill: parent; anchors.margins: 9; spacing: 10
            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap; color: pal.amber; font.family: win.mono; font.pixelSize: 11
                text: "\uf021 " + win.updateText(win.selUpdate) + ". " + win.t("PLAY waits until Steam has it in: an updated game can break its mods, shaders or profile.")
            }
            MiniBtn { width: Math.max(170, implicitWidth); height: 30; label: win.t("UPDATE IN STEAM"); tint: pal.amber; onClicked: win.openSteamPage() }
            MiniBtn { width: Math.max(90, implicitWidth); height: 30; label: win.t("CHECK AGAIN"); primary: false; on: !win.gameBusy; onClicked: jobs.gamesProc.running = true }
        }
    }

    // PLAY on a game whose mods predate Steam's last update: say so before it starts
    Rectangle {
        Layout.fillWidth: true
        visible: win.modsAsk !== "" && win.modsStale
        implicitHeight: staleCol.implicitHeight + 18; radius: 8
        color: Qt.rgba(0.98, 0.75, 0.14, 0.08); border.color: pal.amber; border.width: 1
        ColumnLayout {
            id: staleCol; anchors.fill: parent; anchors.margins: 9; spacing: 8
            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap; color: pal.amber; font.family: win.mono; font.pixelSize: 11
                text: "⚠ " + win.t("Steam updated this game after its mods were applied: some may not work with this version (script extenders and .dll mods break first). Look for mod updates, or check them in Crisol, before playing.")
                      + ((win.mods.saves || {}).copies ? " " + win.t("Your saves are copied before it starts.") : "")
            }
            RowLayout {
                Layout.fillWidth: true; spacing: 6
                MiniBtn {
                    height: 28; label: win.t("LOOK FOR UPDATES"); tint: pal.amber; on: !jobs.modsCheckProc.running
                    onClicked: { win.modsCheck = {}; jobs.modsCheckProc.forGame = win.selGame; jobs.modsCheckProc.running = true; }
                }
                MiniBtn { height: 28; label: win.t("OPEN IN CRISOL"); primary: false; on: !win.gameBusy; onClicked: win.runGame(["mopen", win.selGame], "OPENING…") }
                MiniBtn {
                    height: 28; label: win.t("THEY WORK"); primary: false; on: !win.gameBusy
                    onClicked: win.runGame(["mchecked", win.selGame], win.t("SAVING…"))
                }
                Item { Layout.fillWidth: true }
                Text {
                    visible: jobs.modsCheckProc.running || win.modsCheck.updates !== undefined
                    color: pal.dim; font.family: win.mono; font.pixelSize: 9
                    text: jobs.modsCheckProc.running ? win.t("asking Nexus…")
                          : win.modsCheck.updates ? "↑ " + win.modsCheck.updates + win.t(" with a newer version") : win.t("✓ all up to date")
                }
                MiniBtn { height: 28; label: win.t("PLAY ANYWAY"); primary: false; on: !win.gameBusy; onClicked: win.launchChecked(win.modsAsk, true) }
                MiniBtn { height: 28; implicitWidth: 34; label: "✕"; primary: false; onClicked: win.modsAsk = "" }
            }
        }
    }

    GameHub {id:hub}
    // header: game + ProtonDB verdict
    RowLayout {
        visible:hub.tab===0
        Layout.fillWidth: true; spacing: 9
        Rectangle { width: 7; height: 7; color: pal.accent; Layout.alignment: Qt.AlignVCenter }
        Text {
            text: win.selGameSource === "steam" ? win.t("PROFILE") : win.t("GAME")
            color: pal.text; font.family: win.mono; font.pixelSize: 12; font.letterSpacing: 4; font.bold: true
        }
        Text {
            Layout.fillWidth: true; elide: Text.ElideRight
            text: win.selGameName + (win.selGameSource === "steam" && !win.gp.custom ? win.t("  · default profile") : "")
            color: pal.dim; font.family: win.mono; font.pixelSize: 11
        }
        Text {
            id: pdbTxt
            visible: win.selGameSource === "steam" && !!(win.pdb[win.selGameId] || {}).total
            property var d: win.pdb[win.selGameId] || {}
            text: String(d.tier || "").toUpperCase() + " · " + d.total + win.t(" reports ↗")
            color: win.tierColor(d.tier); font.family: win.mono; font.pixelSize: 10; font.bold: true
            font.underline: pdbMa.containsMouse
            MouseArea {
                id: pdbMa
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: Qt.openUrlExternally("https://www.protondb.com/app/" + win.selGameId)
            }
            Tip { visible: pdbMa.containsMouse; text: win.t("ProtonDB: score ") + pdbTxt.d.score + win.t(" · trending ") + pdbTxt.d.trendingTier
                          + win.t(" · confidence ") + pdbTxt.d.confidence + win.t(". Click to open.") }
        }
    }

    // Umbral games: their options live in Umbral (edited here with Umbral 0.12+)
    UmbralOptions {visible:!hub.steam && (hub.tab===1 || hub.tab===4)}

    // mods (Crisol): how many, the profile, updates and the mod loader; open it or play with mods
    CrisolMods {visible:hub.tab===3 && win.mods.layout!==undefined}

    Rectangle {
        Layout.fillWidth: true; implicitHeight: 58; visible: hub.tab===2 && win.fxGame
        radius: 12; color: pal.card; border.color: pal.border
        RowLayout {
        anchors.fill: parent; anchors.margins: 12
        Text { text: "FX STUDIO"; color: pal.accent; font.family: win.mono; font.bold: true; font.pixelSize: 11 }
        Text { Layout.fillWidth: true; elide: Text.ElideRight; color: pal.text; font.pixelSize: 12
               text: (win.gp.fx ? (win.gp.fxMode === "reshade" ? "ReShade" : "vkBasalt") : (win.lang === "es" ? "Sin efectos" : "Effects off"))
                     + (win.gp.pauseFx ? "  ·  ⏸" : "") + "   /   " + (win.lang === "es" ? "Presets y capturas" : "Presets and screenshots") }
        MiniBtn { label: win.lang === "es" ? "CONFIGURAR" : "SETTINGS"; on: !win.gameBusy; onClicked: win.openFx() }
    }
    }
    // launch settings (Steam)
    Rectangle {
        Layout.fillWidth: true
        visible: hub.tab===1 && hub.steam
        implicitHeight: launchGrid.implicitHeight + 20
        radius: 8; color: pal.card; border.color: pal.border; border.width: 1
        GridLayout {
            id: launchGrid
            anchors.fill: parent; anchors.margins: 10
            columns: 2; columnSpacing: 12; rowSpacing: 8
            Text { text: win.t("LAUNCH"); Layout.preferredWidth: 52; color: pal.dim; font.family: win.mono; font.pixelSize: 10; font.letterSpacing: 1 }
            RowLayout {
                Layout.fillWidth: true; spacing: 6
                Chip {
                    // on but GameMode isn't installed on this PC: it would do nothing
                    property bool missing: (win.gstat.gamemode || {}).installed === false
                    label: "GAMEMODE" + (missing && win.gp.gamemode === true ? " ⚠" : "")
                    tint: missing ? pal.amber : pal.ok; active: win.gp.gamemode === true
                    tip: missing ? win.t("GameMode isn't installed on this PC: this does nothing. HEALTH or CHECK FOR THIS PC installs it.") : ""
                    onClicked: win.gpSet("gamemode", !win.gp.gamemode)
                }
                Chip { label: win.t("MANGOHUD"); tint: pal.ok; active: win.gp.mangohud === true; onClicked: win.gpSet("mangohud", !win.gp.mangohud) }
                Chip { label: "FX"; tint: pal.ok; active: win.gp.fx === true; onClicked: win.openFx()
                       tip: win.t("Visual shaders (vkBasalt): sharpening, anti-aliasing, ReShade presets") }
                Chip { label: "TEMPS"; tint: pal.ok; active: win.gp.overlay === true; onClicked: win.gpSet("overlay", !win.gp.overlay)
                       tip: win.t("A CPU · GPU temperature line at the top right while the game runs (click-through, closes with the game)") }
                Chip {
                    // ⚠ when on but the game's disk ignores the level (only BFQ honours it)
                    label: win.t("IO PRIORITY") + (win.gp.ionice === true && win.ioInfo.levels === false ? " ⚠" : "")
                    tint: win.ioInfo.levels === false ? pal.amber : pal.ok; active: win.gp.ionice === true
                    onClicked: win.gpSet("ionice", !win.gp.ionice)
                    tip: win.t("The game reads and writes the disk ahead of other programs (ionice best-effort, level 0). It helps when something else uses the disk while you play: downloads, updates, copies.")
                         + (!win.ioInfo.scheduler ? ""
                            : win.ioInfo.levels ? "\n\n" + win.t("This game's disk honours it: ") + win.ioInfo.disk + " (" + win.ioInfo.scheduler + ")."
                            : "\n\n" + win.t("No effect here: this game's disk ") + win.ioInfo.disk + win.t(" uses ") + win.ioInfo.scheduler + win.t(", which ignores the level (only BFQ honours it)."))
                }
                Item { Layout.fillWidth: true }
                Text { text: "NICE"; color: pal.dim; font.family: win.mono; font.pixelSize: 9 }
                Repeater {
                    model: [0, -5, -10]
                    delegate: Chip {
                        required property var modelData
                        label: String(modelData); active: win.gp.nice === modelData
                        onClicked: win.gpSet("nice", modelData)
                    }
                }
            }
            Item { implicitHeight: 1 }
            Chip {
                active: gamePage.advanced
                label: (gamePage.advanced ? "−  " : "+  ") + (win.lang === "es" ? "Opciones avanzadas" : "Advanced options")
                onClicked: gamePage.advanced = !gamePage.advanced
            }
            Text { visible: gamePage.advanced; text: "ENV"; color: pal.dim; font.family: win.mono; font.pixelSize: 10; font.letterSpacing: 1 }
            Field { id: gEnv; visible: gamePage.advanced; Layout.fillWidth: true; font.pixelSize: 11; placeholderText: "VAR=value VAR2=value" }
            Text { visible: gamePage.advanced; text: "PREFIX"; color: pal.dim; font.family: win.mono; font.pixelSize: 10; font.letterSpacing: 1 }
            RowLayout {
                visible: gamePage.advanced; Layout.fillWidth: true; spacing: 8
                Field { id: gPrefix; Layout.fillWidth: true; font.pixelSize: 11; placeholderText: win.t("before the game, e.g. gamescope -f --") }
                Text { text: "ARGS"; color: pal.dim; font.family: win.mono; font.pixelSize: 10; font.letterSpacing: 1 }
                Field { id: gArgs; Layout.fillWidth: true; font.pixelSize: 11; placeholderText: win.t("after the game, e.g. -novid") }
            }
        }
    }
    Rectangle {
        Layout.fillWidth: true; visible: hub.tab===4 && hub.steam
        implicitHeight: protonGrid.implicitHeight + 24
        radius: 12; color: pal.card; border.color: pal.border
        GridLayout {
            id: protonGrid
            anchors.fill: parent; anchors.margins: 12
            columns: 2; columnSpacing: 12; rowSpacing: 8
            Text { text: "PROTON"; color: pal.dim; font.family: win.mono; font.pixelSize: 10; font.letterSpacing: 1
                   Layout.alignment: Qt.AlignTop; Layout.topMargin: 6 }
            Flow {
                Layout.fillWidth: true; spacing: 6
                Chip {
                    label: win.t("STEAM DEFAULT"); active: win.selGameCompat === ""
                    on: !win.gameBusy; tip: win.t("Steam must be closed to change it")
                    onClicked: win.steamDo(["proton=default"], win.t("SETTING PROTON…"))
                }
                Repeater {
                    model: win.tools
                    delegate: Chip {
                        required property var modelData
                        label: modelData.display; active: win.selGameCompat === modelData.name
                        on: !win.gameBusy; tip: win.t("Steam must be closed to change it")
                        onClicked: win.steamDo(["proton=" + modelData.name], win.t("SETTING PROTON…"))
                    }
                }
            }
            // FSR 4 / DLSS / XeSS upgrades (GE-Proton, Proton-CachyOS)
            Text { text: win.t("UPSCALE"); color: pal.dim; font.family: win.mono; font.pixelSize: 10; font.letterSpacing: 1
                   Layout.alignment: Qt.AlignTop; Layout.topMargin: 6 }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 4
                Flow {
                    Layout.fillWidth: true; spacing: 6
                    visible: (win.ups.options || []).some(function (o) { return o.available || o.on; })
                    Repeater {
                        model: win.ups.options || []
                        delegate: Chip {
                            required property var modelData
                            // OptiScaler sets PROTON_FSR4_UPGRADE too: then it's OptiScaler's, not the plain FSR 4 chip's
                            property bool isOn: modelData.id === "fsr4"
                                ? win.envValue(modelData.var) === "1" && win.envValue("PROTON_USE_OPTISCALER") !== "1"
                                : win.envValue(modelData.var) === "1"
                            label: (isOn ? "✓ " : "") + win.t(modelData.label)
                            tint: pal.ok; active: isOn
                            on: modelData.available || isOn
                            tip: modelData.available
                                 ? (modelData.id === "fsr4" ? win.t("The game's FSR 3.1 runs as FSR 4 (AMD's ML upscaler). Proton downloads the DLL. SAVE to apply.")
                                    : modelData.id === "optifsr4"
                                      ? win.t("OptiScaler takes over the game's DLSS / XeSS / FSR and renders it with FSR 4 — pick that upscaler in the game's settings. Proton downloads everything; nothing to install.")
                                        + (win.ups.preferDirect ? win.t(" This game has FSR 3.1: the plain FSR 4 chip is simpler.") : "")
                                        + win.t(" Its menu: INSERT (Page Down if INSERT is your shader key).")
                                    : win.t("Proton swaps in the newest ") + modelData.label.replace(" (newest)", "") + win.t(" DLL. SAVE to apply."))
                                 : win.t(modelData.why)
                            onClicked: win.toggleEnvSet(modelData.set, isOn)
                        }
                    }
                    Chip {
                        visible: (win.ups.options || []).some(function (o) { return o.available && (o.id === "fsr4" || o.id === "dlss"); })
                        property string iv: (win.ups.options || []).some(function (o) { return o.id === "fsr4" && o.available; }) ? "PROTON_FSR4_INDICATOR" : "PROTON_DLSS_INDICATOR"
                        label: (win.envValue(iv) === "1" ? "✓ " : "") + win.t("ON-SCREEN CHECK"); active: win.envValue(iv) === "1"
                        tip: win.t("Shows the upscaler's own watermark in game, to confirm the upgrade is active")
                        onClicked: win.toggleEnv(iv)
                    }
                }
                Text {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    color: pal.dim; font.family: win.mono; font.pixelSize: 9
                    // nothing applies: one line, the reasons on hover
                    // "nothing to upgrade" only when the game ships nothing swappable: a game with FSR 3.1 / DLSS / XeSS
                    // on a Proton that can't swap them says so (the "Ships…" line names what to change)
                    property bool none: !(win.ups.options || []).some(function (o) { return o.available || o.on; })
                                        && !(win.ups.ships && (win.ups.ships.fsr31dx12 || win.ups.ships.fsr31vk || win.ups.ships.dlss || win.ups.ships.xess))
                    MouseArea { id: upsMa; anchors.fill: parent; hoverEnabled: true; visible: parent.none }
                    Tip { visible: upsMa.containsMouse; text: (win.ups.options || []).map(function (o) { return win.t(o.label) + ": " + win.t(o.why); }).join("\n") }
                    text: !win.ups.ships ? "" : none ? win.t("No upscaler upgrade for this game ⓘ") :
                          win.t("Ships: ") + ([win.ups.ships.fsr31dx12 ? "FSR 3.1 (DX12)" : "", win.ups.ships.fsr31vk ? "FSR 3.1 (Vulkan)" : "",
                                        win.ups.ships.dlss ? "DLSS" : "", win.ups.ships.xess ? "XeSS" : ""]
                                       .filter(function (x) { return x; }).join(" · ") || win.t("no swappable upscaler DLL"))
                          + win.t("  ·  Proton: ") + (win.ups.proton && win.ups.proton.tool ? win.ups.proton.tool : win.t("Steam default"))
                          + ((win.ups.proton || {}).supports && win.ups.proton.supports.length ? win.t(" (supports upgrades)") : win.t(" (no upgrades: GE-Proton or Proton-CachyOS do)"))
                }
            }
        }
    }

    // suggestions from players with hardware like this PC (Steam)
    LaunchSuggestions {visible:hub.tab===1 && hub.steam}

    // status + actions
    RowLayout {
        Layout.fillWidth: true; spacing: 8
        Text {
            Layout.fillWidth: true; elide: Text.ElideRight
            font.family: win.mono; font.pixelSize: 10
            color: win.selGameSource === "steam" && win.selGameWrapped ? pal.ok : pal.amber
            text: win.selGameSource !== "steam" ? ""
                  : (win.selGameWrapped ? win.t("● Launched through Gaming Deck")
                     : win.t("⚠ Steam doesn't launch it through Gaming Deck yet: the profile doesn't apply. SAVE or USE IN STEAM fixes it")
                       + (win.selGameLaunch ? "  ·  " + win.t("its Steam options: ") + win.selGameLaunch : ""))
            Tip { visible: stMa.containsMouse && parent.text !== ""; text: win.selGameWrapped ? win.t("The profile applies on every launch from Steam.")
                          : win.t("USE IN STEAM moves these options into the profile (Steam must be closed).") }
            MouseArea { id: stMa; anchors.fill: parent; hoverEnabled: true }
        }
        MiniBtn {
            width: Math.max(70, implicitWidth); height: 32; primary: false; label: win.t("RESET")
            visible: hub.tab===1 && hub.steam && win.gp.custom === true
            on: !win.gameBusy
            onClicked: win.runGame(["gprofile", "reset", win.selGame], win.t("RESETTING…"))
        }
        MiniBtn {
            width: Math.max(120, implicitWidth); height: 32; primary: false
            visible: win.selGameSource === "steam"
            label: win.selGameWrapped ? win.t("RESTORE STEAM") : win.t("USE IN STEAM")
            on: !win.gameBusy
            onClicked: win.steamDo([win.selGameWrapped ? "wrap=off" : "wrap=on"],
                                   win.selGameWrapped ? win.t("RESTORING…") : win.t("WRAPPING…"))
        }
        MiniBtn {
            width: Math.max(76, implicitWidth); height: 32; label: win.t("SAVE")
            visible: win.selGameSource === "steam"
            on: !win.gameBusy
            onClicked: win.saveGameProfile()
        }
        Pill {visible:gamePage.dirty;label:hub.tr("Sin guardar","Unsaved");tint:pal.amber}
    }
    HubShelf { Layout.topMargin: 8 }
    }
}
