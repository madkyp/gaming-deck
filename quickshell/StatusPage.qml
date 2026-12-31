import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ScrollView {
    id: stScroll
    Layout.fillWidth: true; Layout.fillHeight: true
    visible: win.gameView === "status"
    contentWidth: availableWidth
    clip: true

    component StatRow: RowLayout {
        property string label
        property string value
        property color tone: pal.text
        property string note: ""
        Layout.fillWidth: true; spacing: 8
        Text { text: label; Layout.preferredWidth: 112; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
        Text { text: value; color: tone; font.family: win.mono; font.pixelSize: 11; elide: Text.ElideRight; Layout.maximumWidth: 260 }
        Text { Layout.fillWidth: true; text: note; color: pal.dim; font.family: win.mono; font.pixelSize: 9; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
    }
    component Meter: RowLayout {
        property string label
        property real value: 0
        property real max: 1
        property string text: ""
        property real warnAt: 0.85
        Layout.fillWidth: true; spacing: 8
        Text { text: label; Layout.preferredWidth: 112; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
        Rectangle {
            Layout.fillWidth: true; height: 8; radius: 4; color: pal.logBg; border.color: pal.border; border.width: 1
            Rectangle {
                height: parent.height; radius: 4
                width: parent.width * Math.max(0, Math.min(1, max > 0 ? value / max : 0))
                color: max > 0 && value / max >= warnAt ? pal.amber : pal.accent
            }
        }
        Text { text: parent.text; Layout.preferredWidth: 150; horizontalAlignment: Text.AlignRight; color: pal.text; font.family: win.mono; font.pixelSize: 10 }
    }
    component Card: Rectangle {
        property string title
        property string sub: ""
        default property alias content: cardCol.data
        Layout.fillWidth: true
        implicitHeight: cardCol.implicitHeight + 20
        radius: 8; color: pal.card; border.color: pal.border; border.width: 1
        ColumnLayout {
            id: cardCol
            anchors.fill: parent; anchors.margins: 10; spacing: 6
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Text { text: title; color: pal.text; font.family: win.mono; font.pixelSize: 10; font.bold: true; font.letterSpacing: 2 }
                Text { Layout.fillWidth: true; text: sub; color: pal.dim; font.family: win.mono; font.pixelSize: 10; elide: Text.ElideRight }
            }
        }
    }
    // one live series (last 5 minutes while STATUS is open)
    component Spark: ColumnLayout {
        id: spark
        property string label
        property var values: []
        property real max: 100
        property string current: ""
        property color tint: pal.accent
        // equal columns: same small preferred width, then fill
        Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 10; spacing: 2
        RowLayout {
            Layout.fillWidth: true
            Text { text: spark.label; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Item { Layout.fillWidth: true }
            Text { text: spark.current; color: pal.text; font.family: win.mono; font.pixelSize: 10; font.bold: true }
        }
        Canvas {
            id: cv
            Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumHeight: 40
            onWidthChanged: requestPaint(); onHeightChanged: requestPaint()
            Connections { target: spark; function onValuesChanged() { cv.requestPaint(); } }
            onPaint: {
                var c = getContext("2d"); c.reset();
                c.fillStyle = pal.logBg; c.fillRect(0, 0, width, height);
                c.strokeStyle = pal.border; c.lineWidth = 1;
                for (var g = 1; g < 4; g++) { var gy = Math.round(height * g / 4) + 0.5; c.beginPath(); c.moveTo(0, gy); c.lineTo(width, gy); c.stroke(); }
                var v = spark.values, n = 100;
                if (!v || v.length < 2) return;
                var step = width / (n - 1), x0 = width - (v.length - 1) * step;
                function yOf(val) { return height - 2 - (height - 4) * Math.max(0, Math.min(1, val / spark.max)); }
                c.beginPath(); c.moveTo(x0, height);
                for (var i = 0; i < v.length; i++) c.lineTo(x0 + i * step, yOf(v[i]));
                c.lineTo(width, height); c.closePath();
                c.fillStyle = Qt.rgba(spark.tint.r, spark.tint.g, spark.tint.b, 0.18); c.fill();
                c.beginPath();
                for (var j = 0; j < v.length; j++) { if (j === 0) c.moveTo(x0, yOf(v[0])); else c.lineTo(x0 + j * step, yOf(v[j])); }
                c.strokeStyle = spark.tint; c.lineWidth = 1.5; c.stroke();
            }
        }
    }

    ColumnLayout {
        width: stScroll.availableWidth
        height: Math.max(implicitHeight, stScroll.availableHeight)
        spacing: 8

        RowLayout {
            Layout.fillWidth: true; spacing: 10
            property var recent: win.gstat.sessions || []
            Repeater {
                model: [
                    [win.lang === "es" ? "SESIONES RECIENTES" : "RECENT SESSIONS", (win.gstat.sessions || []).length, pal.accent],
                    [win.lang === "es" ? "TIEMPO REGISTRADO" : "RECORDED TIME", win.durationText((win.gstat.sessions || []).reduce((n,s) => n + (s.duration || 0),0)),pal.violet],
                    ["GPU  ·  " + (win.lang === "es" ? "PICO" : "PEAK"), Math.max(0,...(win.gstat.sessions || []).map(s => s.gpuTempMax || 0)) || "—",pal.sky]
                ]
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true; Layout.preferredWidth: 1; implicitHeight: 78
                    radius: 12; color: pal.card; border.color: pal.border
                    Column {
                        anchors.left: parent.left; anchors.leftMargin: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                        Text { text: modelData[0]; font.pixelSize: 11; font.family: win.mono; color: pal.dim }
                        Text { text: modelData[1] + (index === 2 && modelData[1] !== "—" ? " °C" : ""); font.family: "Inter"; font.bold: true; font.pixelSize: 21; color: modelData[2] }
                    }
                }
            }
        }
        // running game (left) · displays (right)
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: runRow.implicitHeight + 16
            radius: 8; color: pal.card; border.width: 1
            border.color: (win.gstat.running || []).length ? pal.ok : pal.border
            RowLayout {
                id: runRow
                anchors.fill: parent; anchors.margins: 8; spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4
                    RowLayout {
                        spacing: 8
                        Text { text: win.t("RUNNING NOW"); color: pal.text; font.family: win.mono; font.pixelSize: 10; font.bold: true; font.letterSpacing: 2 }
                        Text {
                            visible: !(win.gstat.running || []).length
                            text: win.t("no game  ·  Steam ") + ((win.gstat.tools || {}).steam ? win.t("open") : win.t("closed"))
                            color: pal.dim; font.family: win.mono; font.pixelSize: 10
                        }
                    }
                    Repeater {
                        model: win.gstat.running || []
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true; spacing: 10
                            Text { text: "●"; color: pal.ok; font.pixelSize: 10 }
                            Text { text: win.gameName(modelData.id); color: pal.text; font.family: win.mono; font.pixelSize: 12; font.bold: true }
                            Text {
                                Layout.fillWidth: true; elide: Text.ElideRight
                                color: pal.dim; font.family: win.mono; font.pixelSize: 10
                                text: [modelData.uptime != null ? win.durationText(modelData.uptime) : "",
                                       modelData.proton ? modelData.proton : "",
                                       modelData.fx ? modelData.fx + " on" : "",
                                       win.gstat.gamemode && win.gstat.gamemode.active ? win.t("GameMode active") : "",
                                       "pid " + modelData.pid].filter(function (x) { return x; }).join("  ·  ")
                            }
                            // Umbral 0.11+ closes its games on request (and their wineserver)
                            MiniBtn {
                                visible: modelData.key.indexOf("umbral:") === 0
                                property string ck: "stop:" + modelData.key
                                width: Math.max(70, implicitWidth); height: 26; tint: pal.bad
                                primary: win.confirmShader === ck
                                label: win.confirmShader === ck ? win.t("CONFIRM?") : win.t("■ STOP")
                                on: !win.gameBusy
                                onClicked: win.shaderAction(["gstop", modelData.key], ck, win.t("CLOSING…"))
                            }
                        }
                    }
                }
                Rectangle { width: 1; Layout.fillHeight: true; color: pal.border; visible: (win.gstat.displays || []).length > 0 }
                ColumnLayout {
                    spacing: 2
                    Repeater {
                        model: win.gstat.displays || []
                        delegate: RowLayout {
                            required property var modelData
                            spacing: 8
                            Text { text: modelData.name + (modelData.focused ? " ●" : ""); color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
                            Text { text: modelData.width + "×" + modelData.height + " @ " + Math.round(modelData.hz) + " Hz"; color: pal.text; font.family: win.mono; font.pixelSize: 11 }
                            Text {
                                text: modelData.vrr ? "VRR on" : "VRR off"; color: modelData.vrr ? pal.ok : pal.dim
                                font.family: win.mono; font.pixelSize: 10
                                MouseArea { id: vrrMa; anchors.fill: parent; hoverEnabled: true }
                                Tip { visible: vrrMa.containsMouse; text: modelData.vrr ? win.t("Variable refresh rate (FreeSync / G-Sync) is on.") : win.t("Variable refresh rate is off. In Hyprland, misc:vrr turns it on (2 = fullscreen apps only, good for games).") }
                            }
                        }
                    }
                }
            }
        }

        // row 1: GPU | CPU · memory (same height)
        GridLayout {
            id: stRow1
            Layout.fillWidth: true
            columns: stScroll.availableWidth > 780 ? 2 : 1
            columnSpacing: 8; rowSpacing: 8
            property real cardH: columns === 2 ? Math.max(gpuCard.implicitHeight, cpuCard.implicitHeight) : -1

            Card {
                id: gpuCard
                Layout.preferredHeight: stRow1.cardH > 0 ? stRow1.cardH : implicitHeight
                title: "GPU"; sub: win.shortGpu((win.gstat.gpu || {}).name)
                StatRow { label: win.t("DRIVER"); value: (win.gstat.gpu || {}).driver || "?" }
                Meter {
                    label: win.t("LOAD"); value: (win.gstat.gpu || {}).load || 0; max: 100; warnAt: 2
                    text: (win.gstat.gpu || {}).load != null ? win.gstat.gpu.load + " %" : "—"
                }
                Meter {
                    label: "VRAM"; value: (win.gstat.gpu || {}).vramUsed || 0; max: (win.gstat.gpu || {}).vramTotal || 0
                    text: (win.gstat.gpu || {}).vramTotal ? win.human(win.gstat.gpu.vramUsed) + " / " + win.human(win.gstat.gpu.vramTotal) : "—"
                }
                Meter {
                    label: win.t("POWER"); value: (win.gstat.gpu || {}).power || 0; max: (win.gstat.gpu || {}).powerLimit || 0
                    text: (win.gstat.gpu || {}).power != null ? Math.round(win.gstat.gpu.power) + " W"
                          + ((win.gstat.gpu || {}).powerLimit ? " / " + Math.round(win.gstat.gpu.powerLimit) + " W" : "") : "—"
                }
                StatRow {
                    label: win.t("TEMPERATURE"); value: (win.gstat.gpu || {}).temp != null ? win.gstat.gpu.temp + " °C" : "—"
                    tone: (win.gstat.gpu || {}).temp >= 85 ? pal.bad : ((win.gstat.gpu || {}).temp >= 75 ? pal.amber : pal.text)
                }
                StatRow {
                    label: win.t("CLOCK")
                    value: (win.gstat.gpu || {}).clock != null ? win.gstat.gpu.clock + " MHz"
                           + ((win.gstat.gpu || {}).clockMax ? " / " + win.gstat.gpu.clockMax : "") : "—"
                    note: (win.gstat.gpu || {}).pstate ? win.t("state ") + win.gstat.gpu.pstate : ""
                }
                StatRow {
                    visible: ((win.gstat.gpu || {}).limits || []).length > 0
                    label: win.t("HELD BACK BY")
                    value: ((win.gstat.gpu || {}).limits || []).join(", ")
                    tone: ((win.gstat.gpu || {}).limits || []).some(function (x) { return /thermal|slowdown|brake/.test(x); }) ? pal.amber : pal.text
                    note: ((win.gstat.gpu || {}).limits || []).indexOf("idle") >= 0 ? win.t("nothing heavy to render right now")
                          : (((win.gstat.gpu || {}).limits || []).indexOf("power cap") >= 0 ? win.t("at its power limit: normal under load, odd at idle") : "")
                }
                Item { Layout.fillHeight: true }
            }

            Card {
                id: cpuCard
                Layout.preferredHeight: stRow1.cardH > 0 ? stRow1.cardH : implicitHeight
                title: win.t("CPU · MEMORY"); sub: (win.gstat.system || {}).cpu || ""
                StatRow {
                    label: "CPU"
                    value: ((win.gstat.system || {}).threads || "?") + win.t(" threads · ") + ((win.gstat.system || {}).mhz || "?") + " MHz"
                           + ((win.gstat.system || {}).temp != null ? " · " + win.gstat.system.temp + " °C" : "")
                    note: (win.gstat.system || {}).load != null ? win.t("load ") + win.gstat.system.load : ""
                    tone: (win.gstat.system || {}).temp >= 85 ? pal.bad : ((win.gstat.system || {}).temp >= 75 ? pal.amber : pal.text)
                }
                StatRow {
                    label: "GOVERNOR"
                    value: (win.gstat.governor || "?") + " (" + (win.gstat.cpufreq_driver || "?") + ")"
                    note: win.gstat.gamemode && win.gstat.gamemode.active ? win.t("GameMode has it on performance") : win.t("GameMode switches it to performance while you play")
                }
                Meter {
                    label: "RAM"; value: (win.gstat.system || {}).memUsed || 0; max: (win.gstat.system || {}).memTotal || 0
                    text: (win.gstat.system || {}).memTotal ? win.human(win.gstat.system.memUsed) + " / " + win.human(win.gstat.system.memTotal) : "—"
                }
                Meter {
                    label: (win.gstat.system || {}).zram ? "SWAP (ZRAM)" : "SWAP"
                    value: (win.gstat.system || {}).swapUsed || 0; max: (win.gstat.system || {}).swapTotal || 0
                    text: (win.gstat.system || {}).swapTotal ? win.human(win.gstat.system.swapUsed) + " / " + win.human(win.gstat.system.swapTotal) : "none"
                }
                StatRow { label: "KERNEL"; value: (win.gstat.system || {}).kernel || "?" }
                StatRow {
                    property var sc: win.gstat.sched || {}
                    label: win.t("SCHEDULER")
                    value: sc.running && sc.current ? "sched-ext: " + sc.current : win.t("kernel default (EEVDF)")
                    note: !win.gstat.sched ? win.t("scx-tools not installed")
                          : [sc.whilePlaying ? win.t("while playing: ") + sc.whilePlaying.replace(":", " · ") : "",
                             sc.bootDefault ? win.t("at boot: ") + sc.bootDefault + (sc.bootMode ? " · " + sc.bootMode : "") : ""]
                            .filter(function (x) { return x; }).join("  ·  ")
                }
                // lavd's Gaming mode: now, only while a game runs, or at every boot
                Flow {
                    Layout.fillWidth: true; spacing: 6
                    visible: !!win.gstat.sched
                    property var sc: win.gstat.sched || {}
                    Chip {
                        label: parent.sc.running ? win.t("STOP") : win.t("LAVD GAMING NOW")
                        on: !win.gameBusy
                        tip: parent.sc.running ? win.t("Back to the kernel's scheduler (asks for your password)")
                             : win.t("scx_lavd in Gaming mode until you stop it or reboot (asks for your password)")
                        onClicked: win.runGame(parent.sc.running ? ["sched", "stop"] : ["sched", "start", "lavd", "gaming"], win.t("SCHEDULER…"))
                    }
                    Chip {
                        label: win.t("WHILE PLAYING"); tint: pal.ok; active: parent.sc.whilePlaying === "lavd:gaming"
                        on: !win.gameBusy
                        tip: win.t("lavd Gaming starts with each game and stops when it closes (only if no scheduler was running)")
                        onClicked: win.runGame(["sched", "playing", parent.sc.whilePlaying ? "off" : "lavd:gaming"], win.t("SAVING…"))
                    }
                    Chip {
                        label: win.confirmSched === "boot" ? win.t("CONFIRM?") : win.t("AT BOOT")
                        tint: pal.ok; active: parent.sc.bootDefault === "lavd"
                        on: !win.gameBusy
                        tip: win.t("Writes default_sched in /etc/scx_loader.toml (password): lavd Gaming from every boot")
                        onClicked: {
                            if (win.confirmSched !== "boot") { win.confirmSched = "boot"; return; }
                            win.confirmSched = "";
                            win.runGame(parent.sc.bootDefault === "lavd" ? ["sched", "boot", "none"] : ["sched", "boot", "lavd", "Gaming"], win.t("SCHEDULER…"));
                        }
                    }
                    Chip {
                        label: win.confirmSched === "nopass" ? win.t("CONFIRM?") : win.t("NO PASSWORD")
                        tint: pal.ok; active: parent.sc.noPassword === true
                        on: !win.gameBusy
                        tip: win.t("A polkit rule so your user switches schedulers without a password (needed for WHILE PLAYING without prompts)")
                        onClicked: {
                            if (win.confirmSched !== "nopass") { win.confirmSched = "nopass"; return; }
                            win.confirmSched = "";
                            win.runGame(["sched", "nopassword", parent.sc.noPassword ? "off" : "on"], win.t("SCHEDULER…"));
                        }
                    }
                }
                StatRow {
                    label: "MAX_MAP_COUNT"; value: String(win.gstat.max_map_count || "?")
                    tone: win.gstat.max_map_count_ok ? pal.text : pal.amber
                    note: win.gstat.max_map_count_ok ? win.t("≥ 1048576: enough for any game") : win.t("below 1048576: some games crash (see HEALTH)")
                }
                Item { Layout.fillHeight: true }
            }
        }

        // while playing: notifications held, Hyprland without effects
        Card {
            Layout.fillWidth: true
            title: win.t("WHILE PLAYING")
            sub: win.t("from the first game that starts until the last one closes")
            RowLayout {
                Layout.fillWidth: true; spacing: 6
                property var pl: win.gstat.playing || ({})
                Chip {
                    label: (parent.pl.quiet ? "✓ " : "") + win.t("HOLD NOTIFICATIONS")
                    tint: pal.ok; active: !!parent.pl.quiet; on: !win.gameBusy && (!!parent.pl.notifier || !!parent.pl.quiet)
                    tip: parent.pl.notifier === "swaync" ? win.t("Do Not Disturb in swaync while you play; notifications wait in its panel")
                       : parent.pl.notifier === "dunst" ? win.t("Pauses dunst while you play; what arrived shows when the game closes")
                       : win.t("Needs dunst or swaync running")
                    onClicked: win.runGame(["playing", "quiet", parent.pl.quiet ? "off" : "on"], win.t("SAVING…"))
                }
                Chip {
                    label: (parent.pl.lite ? "✓ " : "") + win.t("NO ANIMATIONS / BLUR")
                    tint: pal.ok; active: !!parent.pl.lite; on: !win.gameBusy && (!!parent.pl.hyprland || !!parent.pl.lite)
                    tip: parent.pl.hyprland ? win.t("Hyprland animations, blur and shadows off while you play, back as they were after")
                                            : win.t("Only on Hyprland")
                    onClicked: win.runGame(["playing", "lite", parent.pl.lite ? "off" : "on"], win.t("SAVING…"))
                }
                Text {
                    Layout.fillWidth: true; color: pal.dim; font.family: win.mono; font.pixelSize: 9; elide: Text.ElideRight
                    text: win.t("Games launched through the deck (Steam) or Umbral 0.10+.")
                }
            }
        }
        // last game sessions (recorded while each game ran)
        Card {
            Layout.fillWidth: true
            title: win.t("LAST SESSIONS")
            sub: (win.gstat.sessions || []).length ? "" : win.t("play a game: a summary appears here when it closes")
            RowLayout {
                Layout.fillWidth: true; spacing: 6
                Text {
                    Layout.fillWidth: true; color: pal.dim; font.family: win.mono; font.pixelSize: 9
                    text: win.t("Temperatures, load and power are sampled every 5 s while a game runs (Steam through the deck, Umbral 0.10+).")
                }
                Chip {
                    label: win.gstat.sessionSummary === false ? win.t("SUMMARY OFF") : win.t("✓ SUMMARY")
                    tint: pal.ok; active: win.gstat.sessionSummary !== false; on: !win.gameBusy
                    tip: win.t("Record each game session and notify a summary when it ends")
                    onClicked: win.runGame(["sessions", win.gstat.sessionSummary === false ? "on" : "off"], win.t("SAVING…"))
                }
            }
            Repeater {
                model: win.gstat.sessions || []
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true; spacing: 10
                    Text { text: modelData.name; color: pal.text; font.family: win.mono; font.pixelSize: 11; elide: Text.ElideRight; Layout.preferredWidth: 190 }
                    Text {
                        text: new Date(modelData.start * 1000).toLocaleString(Qt.locale(), "dd/MM HH:mm") + " · " + win.durationText(modelData.duration)
                        color: pal.dim; font.family: win.mono; font.pixelSize: 10; Layout.preferredWidth: 150
                    }
                    Text {
                        Layout.fillWidth: true; elide: Text.ElideRight
                        font.family: win.mono; font.pixelSize: 10
                        color: (modelData.gpuTempMax || 0) >= 85 || (modelData.cpuTempMax || 0) >= 90 ? pal.amber : pal.text
                        text: [modelData.gpuTempMax != null ? "GPU " + modelData.gpuTempMax + "°" : "",
                               modelData.cpuTempMax != null ? "CPU " + modelData.cpuTempMax + "°" : "",
                               modelData.gpuLoadAvg != null ? win.t("load ") + Math.round(modelData.gpuLoadAvg) + "%" : "",
                               modelData.gpuPowerMax != null ? Math.round(modelData.gpuPowerMax) + " W" : "",
                               modelData.vramMax != null ? "VRAM " + (modelData.vramMax / 1024).toFixed(1) + " GB" : ""]
                              .filter(function (x) { return x; }).join("  ·  ")
                    }
                    // GPU temperature over the session
                    Canvas {
                        width: 90; height: 18
                        property var pts: modelData.gpuTempLine || []
                        onPaint: {
                            var c = getContext("2d"); c.reset();
                            var v = pts.filter(function (x) { return x != null; });
                            if (v.length < 2) return;
                            var lo = Math.min.apply(null, v) - 2, hi = Math.max.apply(null, v) + 2;
                            c.strokeStyle = pal.amber; c.lineWidth = 1.2; c.beginPath();
                            for (var i = 0; i < v.length; i++) {
                                var x = i * (width - 1) / (v.length - 1), y = height - 1 - (height - 2) * (v[i] - lo) / (hi - lo);
                                if (i === 0) c.moveTo(x, y); else c.lineTo(x, y);
                            }
                            c.stroke();
                        }
                    }
                }
            }
        }

        // row 2: tools + library (left) | live history (fills the rest of the tab)
        GridLayout {
            id: stRow2
            Layout.fillWidth: true; Layout.fillHeight: true
            columns: stScroll.availableWidth > 780 ? 2 : 1
            columnSpacing: 8; rowSpacing: 8

            ColumnLayout {
            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
            Layout.fillHeight: stRow2.columns === 2
            spacing: 8
            Card {
                title: win.t("GAMING TOOLS")
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    StatRow {
                        label: "GAMEMODE"
                        value: !win.gstat.gamemode ? "" : (!win.gstat.gamemode.installed ? win.t("not installed")
                               : ((win.gstat.tools || {}).gamemode || "") + (win.gstat.gamemode.active ? win.t(" · active") : win.t(" · idle")))
                        tone: win.gstat.gamemode && win.gstat.gamemode.installed ? pal.text : pal.amber
                        note: !win.gstat.gamemode ? "" : (win.gstat.gamemode.ingroup ? win.t("in the gamemode group")
                              : (win.gstat.gamemode.pending ? win.t("group added: log out and back in") : win.t("not in the gamemode group: it can't switch the governor")))
                    }
                    MiniBtn {
                        visible: !!win.gstat.gamemode && !win.gstat.gamemode.ingroup && !win.gstat.gamemode.pending
                        width: Math.max(96, implicitWidth); height: 26; label: win.confirmJoin ? win.t("CONFIRM?") : win.t("JOIN GROUP")
                        on: !win.gameBusy
                        onClicked: {
                            if (!win.confirmJoin) { win.confirmJoin = true; return; }
                            win.confirmJoin = false;
                            win.runGame(["gamejoin"], win.t("JOINING…"));
                        }
                    }
                }
                StatRow { label: win.t("MANGOHUD"); value: win.gstat.mangohud ? ((win.gstat.tools || {}).mangohud || "installed") : win.t("not installed"); tone: win.gstat.mangohud ? pal.text : pal.amber }
                StatRow { label: "GAMESCOPE"; value: win.gstat.gamescope ? ((win.gstat.tools || {}).gamescope || "installed") : win.t("not installed (optional)") }
                StatRow { label: "STEAM"; value: (win.gstat.tools || {}).steam ? win.t("running") : win.t("closed"); note: ((win.gstat.tools || {}).protons || 0) + win.t(" Proton builds available") }
                StatRow { label: "NTSYNC"; value: (win.gstat.tools || {}).ntsync ? win.t("available") : win.t("not available"); note: win.t("kernel sync for Wine/Proton") }
                StatRow {
                    label: "SHADERS"
                    value: [(win.gstat.tools || {}).reshade ? "ReShade " + win.gstat.tools.reshade : "",
                            (win.gstat.tools || {}).vkbasalt ? "vkBasalt " + win.gstat.tools.vkbasalt.replace(/-[^-]*$/, "") : ""]
                           .filter(function (x) { return x; }).join(" · ") || win.t("none installed")
                    note: "GAMING → FX"
                }
            }

            Card {
                Layout.fillHeight: stRow2.columns === 2
                property var lib: win.gstat.library || {}
                title: win.t("LIBRARY · STORAGE")
                sub: lib.games ? lib.games.steam + " Steam · " + lib.games.umbral + " Umbral · " + lib.games.wrapped + win.t(" through the deck · ") + lib.games.fx + win.t(" with shaders") : ""
                Repeater {
                    model: (win.gstat.library || {}).disks || []
                    delegate: Meter {
                        required property var modelData
                        label: win.t("DISK ") + modelData.mount
                        value: modelData.size - modelData.free; max: modelData.size; warnAt: 0.9
                        text: win.human(modelData.free) + win.t(" free of ") + win.human(modelData.size)
                    }
                }
                StatRow {
                    label: win.t("SHADER CACHES")
                    value: (win.gstat.library || {}).shaders ? win.human(win.gstat.library.shaders.total) : "—"
                    note: (win.gstat.library || {}).shaders && (win.gstat.library.shaders.stale + win.gstat.library.shaders.orphan) > 0
                          ? win.human(win.gstat.library.shaders.stale + win.gstat.library.shaders.orphan) + win.t(" can be cleaned (SHADERS)") : win.t("nothing to clean")
                }
                StatRow {
                    label: "PREFIXES"
                    value: (win.gstat.library || {}).prefixes ? win.human(win.gstat.library.prefixes.total) + " · " + win.gstat.library.prefixes.count : "—"
                    note: (win.gstat.library || {}).prefixes && win.gstat.library.prefixes.orphans > 0
                          ? win.gstat.library.prefixes.orphans + win.t(" orphan(s) (PREFIXES)") : win.t("no orphans")
                }
                StatRow {
                    label: win.t("GPU DRIVER")
                    value: (win.gstat.library || {}).driverUpdate ? win.t("updated ") + win.dateOfEpoch(win.gstat.library.driverUpdate) : "—"
                    note: (win.gstat.library || {}).driverPkgs || ""
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    StatRow {
                        label: win.t("HEALTH")
                        property var h: (win.gstat.library || {}).health || {}
                        value: h.fail === undefined ? "—" : (h.fail === 0 && h.warn === 0 ? win.t("all good")
                               : [h.fail ? h.fail + win.t(" problem(s)") : "", h.warn ? h.warn + win.t(" warning(s)") : ""].filter(function (x) { return x; }).join(" · "))
                        tone: h.fail > 0 ? pal.bad : (h.warn > 0 ? pal.amber : pal.ok)
                    }
                    Chip { label: win.t("HEALTH →"); onClicked: { win.gameView = "health"; jobs.healthProc.running = true; } }
                }
                Text { text: win.t("RECENTLY PLAYED"); color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1; Layout.topMargin: 4 }
                Repeater {
                    model: (win.gstat.library || {}).recent || []
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true; spacing: 8
                        Text { text: modelData.name; color: pal.text; font.family: win.mono; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                        Text { text: win.playtimeText(modelData.minutes * 60); color: pal.dim; font.family: win.mono; font.pixelSize: 10 }
                        Text { text: win.dateOfEpoch(modelData.last); color: pal.dim; font.family: win.mono; font.pixelSize: 10; Layout.preferredWidth: 90; horizontalAlignment: Text.AlignRight }
                    }
                }
                Item { Layout.fillHeight: true }
            }
            }

            Card {
                Layout.fillHeight: true; Layout.minimumHeight: 230
                title: win.t("LIVE"); sub: win.t("last 5 minutes while STATUS is open")
                GridLayout {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    columns: 2; columnSpacing: 10; rowSpacing: 8
                    Spark {
                        label: win.t("GPU LOAD"); values: win.stHist.gpuLoad; max: 100
                        current: (win.gstat.gpu || {}).load != null ? win.gstat.gpu.load + " %" : "—"
                    }
                    Spark {
                        label: "GPU °C"; values: win.stHist.gpuTemp; max: 100; tint: pal.amber
                        current: (win.gstat.gpu || {}).temp != null ? win.gstat.gpu.temp + " °C" : "—"
                    }
                    Spark {
                        label: "CPU °C"; values: win.stHist.cpuTemp; max: 100; tint: pal.pink
                        current: (win.gstat.system || {}).temp != null ? win.gstat.system.temp + " °C" : "—"
                    }
                    Spark {
                        label: win.t("RAM · VRAM %"); values: win.stHist.ram; max: 100; tint: pal.sky
                        current: Math.round(win.stHist.ram.length ? win.stHist.ram[win.stHist.ram.length - 1] : 0) + " % · "
                                 + Math.round(win.stHist.vram.length ? win.stHist.vram[win.stHist.vram.length - 1] : 0) + " %"
                    }
                }
            }
        }
    }
}
