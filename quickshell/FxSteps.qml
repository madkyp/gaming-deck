import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    Layout.fillWidth: true
    visible: win.fxGame && !!win.fx.gpu && win.fx.recommended !== "none"
    implicitHeight: guideCol.implicitHeight + 16
    radius: 8; color: pal.card; border.width: 1
    border.color: win.fxStepsDone === 5 ? pal.ok : pal.accent
    ColumnLayout {
        id: guideCol
        anchors.fill: parent; anchors.margins: 8; spacing: 5
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Text {
                text: win.fxStepsDone === 5 ? win.t("● READY") : win.t("STEPS")
                color: win.fxStepsDone === 5 ? pal.ok : pal.text
                font.family: win.mono; font.pixelSize: 10; font.bold: true; font.letterSpacing: 2
            }
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                font.family: win.mono; font.pixelSize: 10
                color: win.fxStepsDone === 5 ? pal.text : pal.dim
                text: win.fxStepsDone === 5
                      ? (win.fxReshade ? "ReShade" : "vkBasalt") + "  ·  " + (win.fxCur.name || "") + " (" + (win.fxCur.applied || 0) + win.t(" effects)")
                        + win.t("  ·  menu ") + (win.fx.key || "Home").toUpperCase()
                        + (win.fxReshade && (win.fx.effectsKey || "End") !== "None" ? win.t("  ·  on/off ") + (win.fx.effectsKey || "End").toUpperCase() : "")
                      : win.fxStepsDone + win.t(" of 5 done — next: ") + ((win.fxSteps.filter(function (s) { return !s[0]; })[0] || ["", ""])[1])
            }
            Text {
                visible: win.fxStepsDone === 5 && (win.fxCur.skipped || []).length > 0
                text: "⚠ " + (win.fxCur.skipped || []).length + win.t(" skipped"); color: pal.amber
                font.family: win.mono; font.pixelSize: 10
                MouseArea { id: skipMa; anchors.fill: parent; hoverEnabled: true }
                Tip { visible: skipMa.containsMouse; text: (win.fxCur.skipped || []).map(function (x) { return x.effect + " — " + x.why; }).join("\n") }
            }
            Chip {
                visible: win.fxStepsDone === 5 && win.fxCur.source === "sfx"
                label: "PRESET ↗"; onClicked: Qt.openUrlExternally(win.fxCur.url)
            }
            Chip {
                visible: win.fxGame && win.fxActive && win.fxStepsDone === 5
                label: win.lookCostConfirm ? win.t("CLEARS THE BENCH RESULTS · SURE?") : win.t("⏱ WHAT DOES IT COST?")
                tint: pal.amber; active: win.lookCostConfirm; on: !win.gameBusy
                tip: win.t("Measure this look in BENCH: run A without effects and run B with it, same scene, and see the FPS it takes")
                onClicked: win.lookCost()
            }
            FxRemoveBtn { visible: win.fxStepsDone === 5 }
            Chip { label: win.fxGuideOpen ? win.t("GUIDE ▴") : win.t("GUIDE ▾"); tip: win.t("Every step, with what each one does"); onClicked: win.fxGuideOpen = !win.fxGuideOpen }
        }
        // what is installed: where the preset came from, each effect and its shader pack
        ColumnLayout {
            Layout.fillWidth: true; spacing: 4
            visible: win.fxStepsDone === 5 && (win.fxCur.effects || []).length > 0
            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                color: pal.dim; font.family: win.mono; font.pixelSize: 9
                property var packs: Object.keys(win.fxCur.packs || {}).map(function (k) { return win.fxCur.packs[k]; })
                                         .filter(function (p, i, a) { return p && a.indexOf(p) === i; })
                text: [win.fxCur.source === "file" ? (win.fxCur.archive ? win.t("Imported from ") + win.fxCur.archive : win.t("Imported preset"))
                       : win.fxCur.source === "sfx" ? win.t("From SweetFX Settings DB") : win.t("Built-in look"),
                       win.fxCur.importedAt ? new Date(win.fxCur.importedAt * 1000).toLocaleString(Qt.locale(), "dd/MM/yyyy HH:mm") : "",
                       (win.fxCur.bundled || 0) > 0 ? win.fxCur.bundled + win.t(" shader file(s) from the archive") : "",
                       packs.length ? win.t("shader packs: ") + packs.join(", ") : ""].filter(function (x) { return x; }).join("  ·  ")
            }
            // what the preset does (review): verdict, warnings, and a lighter version in one click
            RowLayout {
                Layout.fillWidth: true; spacing: 4
                visible: !!win.fxCur.review
                property var rv: win.fxCur.review || ({})
                property var pending: (rv.suggestOff || []).filter(function (f) { return (win.fxCur.disabled || []).indexOf(f) < 0; })
                Repeater {
                    model: { var r = parent.rv; return r.verdict ? [{ t: win.verdictLabel(r.verdict), tone: win.verdictTone(r.verdict), why: win.t("How much this preset changes the game's look") }].concat(r.flags || []) : []; }
                    delegate: Rectangle {
                        required property var modelData
                        implicitWidth: crTxt.implicitWidth + 10; implicitHeight: 16; radius: 3
                        color: "transparent"; border.width: 1; border.color: win.tagTone(modelData.tone)
                        Text { id: crTxt; anchors.centerIn: parent; text: win.t(modelData.t); color: win.tagTone(modelData.tone); font.family: win.mono; font.pixelSize: 8; font.bold: true }
                        MouseArea { id: crMa; anchors.fill: parent; hoverEnabled: true }
                        Tip { visible: crMa.containsMouse && !!modelData.why; text: win.t(modelData.why) }
                    }
                }
                Item { Layout.fillWidth: true }
                Chip {
                    visible: parent.pending.length > 0
                    label: win.t("LIGHTER"); tint: pal.ok; on: !win.gameBusy
                    tip: win.t("Switch off what usually makes it look worse: ") + parent.pending.map(function (f) { return f.replace(/\.fx$/i, ""); }).join(", ")
                         + win.t(". You can switch any of them back on below.")
                    onClicked: win.runGame(["fx", "lighter", win.selGame], win.t("APPLYING…"))
                }
            }
            Flow {
                Layout.fillWidth: true; spacing: 4
                property bool switchable: win.fxCur.source === "file" || win.fxCur.source === "sfx"
                Repeater {
                    model: (win.fxCur.effects || []).map(function (e) { return { e: e, st: "on" }; })
                           .concat((win.fxCur.disabled || []).map(function (e) { return { e: e, st: "off" }; }))
                           .concat((win.fxCur.skipped || []).map(function (s) { return { e: s.file || s.effect, st: "missing", why: s.why }; }))
                    delegate: Rectangle {
                        required property var modelData
                        implicitWidth: effTxt.implicitWidth + 12; implicitHeight: 18; radius: 4
                        color: "transparent"; border.width: 1
                        border.color: modelData.st === "missing" ? pal.bad : (effMa.containsMouse && parent.switchable ? pal.accent : pal.border)
                        opacity: modelData.st === "off" ? 0.55 : 1
                        Text {
                            id: effTxt; anchors.centerIn: parent
                            property string pk: modelData.st === "on" ? ((win.fxCur.packs || {})[modelData.e] || "") : ""
                            text: (modelData.st === "on" ? "✓ " : (modelData.st === "off" ? "○ " : "✗ ")) + modelData.e.replace(/\.fx$/i, "") + (pk ? "  · " + pk : "")
                            color: modelData.st === "missing" ? pal.bad : pal.text; font.family: win.mono; font.pixelSize: 9
                            font.strikeout: modelData.st === "off"
                        }
                        MouseArea {
                            id: effMa; anchors.fill: parent; hoverEnabled: true
                            cursorShape: parent.parent.switchable && modelData.st !== "missing" ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: if (parent.parent.switchable && modelData.st !== "missing" && !win.gameBusy)
                                           win.runGame(["fx", "toggle", win.selGame, modelData.e, modelData.st === "on" ? "off" : "on"], win.t("APPLYING…"))
                        }
                        Tip {
                            visible: effMa.containsMouse
                            text: modelData.st === "missing" ? win.t(modelData.why || "")
                                  : !parent.parent.switchable ? ""
                                  : (modelData.st === "on" ? win.t("Click to switch it off") : win.t("Switched off — click to switch it back on")) + win.t(" (applies the next time the game starts)")
                        }
                    }
                }
            }
            // what ReShade couldn't build the last time the game ran (from its ReShade.log)
            Repeater {
                model: (win.fx.logErrors || {}).errors || []
                delegate: Text {
                    required property var modelData
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    font.family: win.mono; font.pixelSize: 10
                    color: modelData.inLook ? pal.bad : pal.dim
                    text: (modelData.inLook ? "✘ " + modelData.file + win.t(" didn't build the last time you played, so it isn't applied: ")
                                            : "· " + modelData.file + win.t(" (a shader in your library, not in this look) didn't build — harmless: "))
                          + modelData.why.replace(/^preprocessor error: /, "")
                }
            }
            RowLayout {
                Layout.fillWidth: true; spacing: 6
                Text {
                    Layout.fillWidth: true; elide: Text.ElideMiddle
                    color: pal.dim; font.family: win.mono; font.pixelSize: 9
                    text: win.t("preset file: ") + (win.fxCur.presetFile || "")
                }
                Chip {
                    visible: !!win.fxCur.presetFile; label: win.t("FOLDER ↗")
                    tip: win.t("Open the folder with this game's preset")
                    onClicked: Qt.openUrlExternally("file://" + String(win.fxCur.presetFile).replace(/^~/, win.home).replace(/\/[^\/]*$/, ""))
                }
            }
        }
        Repeater {
            // all steps when opened; otherwise just the next one (none when all is done)
            model: win.fxSteps.map(function (s, i) { return { s: s, i: i }; })
                       .filter(function (x, n, all) {
                           return win.fxGuideOpen
                               || (!x.s[0] && all.slice(0, n).every(function (y) { return y.s[0]; }));
                       })
            delegate: RowLayout {
                required property var modelData
                property int index: modelData.i
                property var step: modelData.s
                Layout.fillWidth: true; spacing: 8
                property bool next: !step[0] && win.fxSteps.slice(0, index).every(function (s) { return s[0]; })
                Text {
                    text: step[0] ? "✓" : String(index + 1)
                    Layout.preferredWidth: 14; horizontalAlignment: Text.AlignHCenter; Layout.alignment: Qt.AlignTop
                    color: step[0] ? pal.ok : (next ? pal.amber : pal.dim)
                    font.family: win.mono; font.pixelSize: 11; font.bold: true
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Text {
                        text: step[1]; font.family: win.mono; font.pixelSize: 11; font.bold: next
                        color: step[0] ? pal.dim : (next ? pal.text : pal.dim)
                    }
                    Text {
                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                        text: step[2]; color: pal.dim; font.family: win.mono; font.pixelSize: 9
                    }
                }
                // the pending step's own button
                MiniBtn {
                    visible: next && index === 0
                    width: Math.max(140, implicitWidth); height: 28; label: win.fx.recommended === "vkbasalt" ? win.t("USE VKBASALT ★") : win.t("USE RESHADE ★")
                    on: !win.gameBusy
                    onClicked: win.fx.recommended === "vkbasalt"
                               ? win.fxApply("mode:vkbasalt", win.t("SWITCHING…"), ["fx", "mode", win.selGame, "vkbasalt"])
                               : win.fxApply("mode:reshade", win.t("SETTING UP RESHADE…"), ["fx", "mode", win.selGame, "reshade"])
                }
                MiniBtn {
                    visible: next && index === 1
                    width: Math.max(90, implicitWidth); height: 28; label: win.t("INSTALL"); on: !win.gameBusy
                    onClicked: win.runGame(win.fxReshade ? ["fx", "reshade", "install"] : ["fx", "install"], win.t("INSTALLING…"))
                }
                MiniBtn {
                    visible: next && index === 2 && !win.fxUmbral
                    width: Math.max(120, implicitWidth); height: 28; label: win.t("USE IN STEAM")
                    on: !win.gameBusy
                    onClicked: win.steamDo(["wrap=on"], win.t("WRAPPING…"))
                }
                Chip {
                    visible: next && index === 3
                    label: (win.fx.links || []).length ? win.t("OPEN ") + win.fx.links[0].label + " ↗" : win.t("SEARCH NEXUS ↗")
                    onClicked: Qt.openUrlExternally((win.fx.links || []).length ? win.fx.links[0].url
                        : (win.fx.nexusUrl || "https://duckduckgo.com/?q=" + encodeURIComponent("site:nexusmods.com " + win.selGameName + " reshade preset")))
                }
                MiniBtn {
                    visible: next && index === 3 && (win.fx.links || []).length > 0
                    width: Math.max(90, implicitWidth); height: 28; label: win.t("IMPORT…")
                    on: !win.gameBusy && win.fxReady && !jobs.fxPickProc.running
                    onClicked: jobs.fxPickProc.running = true
                }
            }
        }
    }
}
