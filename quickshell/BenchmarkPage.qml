import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    property alias variantA: benchA
    property alias variantB: benchB
    property alias chart: benchChart
    Layout.fillWidth: true; Layout.fillHeight: true
    visible: win.gameView === "bench"
    spacing: 8

    Item {
        Layout.fillWidth: true; Layout.fillHeight: true
        visible: win.selGame === "" || !win.fxGame
        EmptyHint { title: win.selGame === "" ? win.t("PICK A GAME IN LIBRARY FIRST") : win.t("PICK A STEAM OR UMBRAL GAME IN LIBRARY") }
    }

    ColumnLayout {
        Layout.fillWidth: true; Layout.fillHeight: true; spacing: 8
        visible: win.selGame !== "" && win.fxGame

        Section { Layout.fillWidth: true; label: "A / B"; info: win.selGameName }

        // the two variants side by side
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            BenchVariant { id: benchA; v: "A"; tint: pal.accent }
            BenchVariant { id: benchB; v: "B"; tint: pal.pink }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Text { text: win.t("MEASURE"); color: pal.dim; font.family: win.mono; font.pixelSize: 9 }
            Repeater {
                model: [30, 60, 120, 300]
                delegate: Chip { required property int modelData; label: modelData + " s"; active: win.bench.duration === modelData
                                 onClicked: win.saveBench(["duration=" + modelData]) }
            }
            Text { text: win.t("AFTER"); color: pal.dim; font.family: win.mono; font.pixelSize: 9; Layout.leftMargin: 8 }
            Repeater {
                model: [5, 15, 30, 60]
                delegate: Chip { required property int modelData; label: modelData + " s"; active: win.bench.delay === modelData
                                 onClicked: win.saveBench(["delay=" + modelData]) }
            }
            Item { Layout.fillWidth: true }
            MiniBtn { width: Math.max(70, implicitWidth); label: win.t("SAVE"); on: !win.gameBusy; onClicked: win.saveBench([]) }
            MiniBtn { width: Math.max(70, implicitWidth); label: win.t("RUN A"); tint: pal.accent; on: !win.gameBusy && (win.fxUmbral || win.selGameWrapped)
                      onClicked: win.runBench("A") }
            MiniBtn { width: Math.max(70, implicitWidth); label: win.t("RUN B"); tint: pal.pink; on: !win.gameBusy && (win.fxUmbral || win.selGameWrapped)
                      onClicked: win.runBench("B") }
        }
        Hint {
            text: win.fxUmbral ? (win.lang === "es" ? "Umbral · Usa la misma escena en A y B. El runner se elige en Umbral." : "Umbral · Use the same scene for A and B. Choose the runner in Umbral.") : !win.selGameWrapped ? win.t("The game must launch through Gaming Deck: LIBRARY → USE IN STEAM first.")
                  : win.t("RUN starts the game from Steam; MangoHud records every frame after the delay, for the measured time. Play the same scene in both runs, quit the game, then REFRESH. Variants changing Proton need Steam closed.")
                    + (win.bench.originalProton ? win.t("  Proton was changed for a run: RESTORE PROTON when done.") : "")
        }

        // results
        Rectangle {
            Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumHeight: 150
            radius: 8; color: pal.panel; border.color: pal.border; border.width: 1; clip: true
            EmptyHint {
                visible: !win.bench.results || (!win.bench.results.A && !win.bench.results.B)
                title: win.t("NO RUNS YET")
            }
            RowLayout {
                anchors.fill: parent; anchors.margins: 10; spacing: 12
                visible: !!win.bench.results && (!!win.bench.results.A || !!win.bench.results.B)
                ColumnLayout {
                Layout.alignment: Qt.AlignTop; Layout.maximumWidth: 420; spacing: 10
                GridLayout {
                    columns: 4; rowSpacing: 4; columnSpacing: 12
                    Layout.alignment: Qt.AlignTop
                    Repeater {
                        model: [["", "A", "B", win.t("Δ B vs A")],
                                [win.t("Avg FPS"), "avgFps", "avgFps", "avgFps"], [win.t("1% low"), "low1", "low1", "low1"],
                                [win.t("0.1% low"), "low01", "low01", ""], [win.t("p99 frame ms"), "p99ms", "p99ms", "p99ms"],
                                [win.t("Spikes"), "spikes", "spikes", ""], [win.t("CPU load %"), "cpuLoad", "cpuLoad", ""],
                                [win.t("GPU load %"), "gpuLoad", "gpuLoad", ""], [win.t("GPU max °C"), "gpuTempMax", "gpuTempMax", ""],
                                [win.t("Frames"), "frames", "frames", ""]]
                        delegate: Item {
                            required property var modelData
                            required property int index
                            Layout.columnSpan: 4; Layout.fillWidth: true; implicitHeight: 16
                            RowLayout {
                                anchors.fill: parent; spacing: 12
                                property var ra: (win.bench.results || {}).A
                                property var rb: (win.bench.results || {}).B
                                Text { Layout.preferredWidth: 96; text: modelData[0]; color: pal.dim; font.family: win.mono; font.pixelSize: 10 }
                                Text { Layout.preferredWidth: 60; color: index === 0 ? pal.accent : pal.text; font.family: win.mono; font.pixelSize: 10; font.bold: index === 0
                                       text: index === 0 ? ((win.bench.A || {}).label || "A") : (parent.ra ? String(parent.ra[modelData[1]]) : "—") }
                                Text { Layout.preferredWidth: 60; color: index === 0 ? pal.pink : pal.text; font.family: win.mono; font.pixelSize: 10; font.bold: index === 0
                                       text: index === 0 ? ((win.bench.B || {}).label || "B") : (parent.rb ? String(parent.rb[modelData[2]]) : "—") }
                                Text {
                                    Layout.preferredWidth: 70; font.family: win.mono; font.pixelSize: 10
                                    property var d: index === 0 || modelData[3] === "" || !win.bench.compare ? undefined : win.bench.compare[modelData[3]]
                                    // higher FPS is better; lower frametime is better
                                    color: index === 0 ? pal.dim : (d === undefined ? pal.dim
                                           : ((modelData[3] === "p99ms" ? -d : d) >= 0 ? pal.ok : pal.bad))
                                    text: index === 0 ? modelData[3] : (d === undefined ? "" : win.pct(d))
                                }
                            }
                        }
                    }
                }
                // what each run used, recorded when it ran (the cards above may have changed since)
                Repeater {
                    model: ["A", "B"]
                    delegate: ColumnLayout {
                        required property var modelData
                        property var u: ((win.bench.results || {})[modelData] || {}).used || null
                        visible: !!((win.bench.results || {})[modelData])
                        Layout.fillWidth: true; spacing: 2
                        Text {
                            text: modelData + " · " + (u ? u.label : (((win.bench[modelData] || {}).label) || modelData))
                                  + (u ? "  ·  " + new Date(u.at * 1000).toLocaleString(Qt.locale(win.lang === "es" ? "es_ES" : "en_GB"), "dd/MM HH:mm") : "")
                            color: modelData === "A" ? pal.accent : pal.pink; font.family: win.mono; font.pixelSize: 10; font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true; wrapMode: Text.WrapAnywhere
                            color: pal.dim; font.family: win.mono; font.pixelSize: 9
                            text: !u ? win.t("settings not recorded (run made before this version)")
                                  : "PROTON " + (u.proton || win.t("Steam default"))
                                    + "  ·  GAMEMODE " + (u.gamemode ? win.t("on") : win.t("off"))
                                    + "  ·  FX " + (u.fx ? u.fx.name + " (" + u.fx.mode + ")" : win.t("off"))
                                    + "\n" + win.t("variables: ") + (Object.keys(u.env || {}).map(function (k) { return k + "=" + u.env[k]; }).join(" ") || "—")
                                    + "\n" + win.t("arguments: ") + (u.args || "—") + (u.prefix ? "  ·  PREFIX " + u.prefix : "")
                        }
                    }
                }
                }
                // frametime curves (worst frame per bucket)
                Canvas {
                    id: benchChart
                    Layout.fillWidth: true; Layout.fillHeight: true
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d"); ctx.clearRect(0, 0, width, height);
                        var r = win.bench.results || {}, a = r.A ? r.A.series : [], b = r.B ? r.B.series : [];
                        var p99 = Math.max(r.A ? r.A.p99ms : 0, r.B ? r.B.p99ms : 0);
                        var ymax = Math.max(p99 * 1.3, 5);
                        var top = 18;   // room for the legend and the spike marks
                        // the axis starts just under the fastest frame: no empty band below the curves
                        var lo = Math.min.apply(null, a.concat(b).filter(function (v) { return v > 0 && v <= ymax; }).concat([ymax]));
                        var ymin = Math.max(0, Math.floor(lo * 0.85));
                        function yOf(v) { return height - (v - ymin) / (ymax - ymin) * (height - top - 12); }
                        ctx.strokeStyle = "#2a2740"; ctx.lineWidth = 1;
                        [8.3, 16.7, 33.3].forEach(function (ms) {
                            if (ms > ymax || ms < ymin) return;
                            var y = yOf(ms);
                            ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(width, y); ctx.stroke();
                            ctx.fillStyle = "#6a6580"; ctx.font = "9px monospace"; ctx.fillText(ms + " ms", 2, y - 2);
                        });
                        // a stutter past the scale is a dot on the top edge, not a line hiding both curves
                        function line(sr, col, row) {
                            if (!sr || sr.length < 2) return;
                            var h = height - top;
                            ctx.strokeStyle = col; ctx.lineWidth = 1.2; ctx.beginPath();
                            var last = null;
                            for (var i = 0; i < sr.length; i++) {
                                // the curve carries on at the last normal value through a stutter
                                var v = sr[i] > ymax ? (last === null ? ymax : last) : sr[i]; last = v;
                                var x = i / (sr.length - 1) * width, y = yOf(v);
                                if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                            }
                            ctx.stroke();
                            ctx.fillStyle = col;
                            for (var j = 0; j < sr.length; j++) if (sr[j] > ymax) {
                                ctx.beginPath(); ctx.arc(j / (sr.length - 1) * width, top - 3 - row * 5, 2, 0, 2 * Math.PI); ctx.fill();
                            }
                        }
                        line(a, String(pal.accent), 0); line(b, String(pal.pink), 1);
                        // legend
                        ctx.font = "9px monospace"; var lx = width - 4;
                        [[r.B ? ((win.bench.B || {}).label || "B") : "", String(pal.pink)], [r.A ? ((win.bench.A || {}).label || "A") : "", String(pal.accent)]].forEach(function (l) {
                            if (!l[0]) return;
                            var w = ctx.measureText(l[0]).width; lx -= w; ctx.fillStyle = l[1]; ctx.fillText(l[0], lx, 9);
                            lx -= 16; ctx.fillRect(lx, 5, 12, 2); lx -= 12;
                        });
                        ctx.fillStyle = "#6a6580";
                        ctx.fillText(Math.round(ymax) + " ms", 2, top + 8); ctx.fillText(ymin + " ms", 2, height - 3);
                        var note = win.t("● = stutter beyond the scale");
                        ctx.fillText(note, width - ctx.measureText(note).width - 2, height - 3);
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Item { Layout.fillWidth: true }
            MiniBtn { width: Math.max(110, implicitWidth); label: win.t("REFRESH RESULTS"); primary: false; on: !win.gameBusy; onClicked: jobs.benchProc.running = true }
            MiniBtn { width: Math.max(110, implicitWidth); label: win.t("RESTORE PROTON"); primary: false; visible: !!win.bench.originalProton; on: !win.gameBusy
                      onClicked: win.runGame(["bench", "restore", win.selGame], win.t("RESTORING…")) }
            MiniBtn { width: Math.max(70, implicitWidth); label: win.t("CLEAR"); tint: pal.bad; primary: false; on: !win.gameBusy
                      onClicked: win.runGame(["bench", "clear", win.selGame], win.t("CLEARING…")) }
        }
    }
}
