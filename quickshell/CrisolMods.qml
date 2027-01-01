import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    Layout.fillWidth: true
    visible: win.mods.layout !== undefined
    implicitHeight: modsRow.implicitHeight + 20
    radius: 12; color: pal.card; border.color: win.mods.pending_changes || win.modsStale ? pal.amber : pal.border; border.width: 1
    ColumnLayout {
        id: modsRow
        anchors.fill: parent; anchors.margins: 10; spacing: 8
        property var ld: win.mods.loader || {}
        property var profs: win.mods.profiles || []
        property string pick: win.modsProfileSel || win.mods.profile || ""
        RowLayout {
            Layout.fillWidth: true
            Text { text: "CRISOL"; color: pal.violet; font.bold: true; font.family: win.mono; font.pixelSize: 12; font.letterSpacing: 2 }
            Pill { label: win.mods.profile || "—"; tint: pal.sky }
            Pill { visible: !!win.mods.mods || win.deploymentWithoutList; label: win.mods.applied ? (win.lang === "es" ? "APLICADO" : "APPLIED") : win.t("not applied"); tint: win.mods.applied ? pal.ok : pal.amber }
            Item { Layout.fillWidth: true }
            Pill { visible: !!win.mods.saves; label: ((win.mods.saves || {}).copies || 0) + (win.lang === "es" ? " COPIAS" : " BACKUPS"); tint: pal.dim }
            Chip {
                label: win.mods.fileConflicts !== undefined ? win.mods.fileConflicts + (win.lang === "es" ? " conflictos de archivo ↗" : " file conflicts ↗")
                       : (win.lang === "es" ? "Revisar conflictos ↗" : "Check conflicts ↗")
                active: win.mods.fileConflicts > 0; tint: pal.amber
                visible: !!win.mods.mods; on: !win.gameBusy
                onClicked: win.runGame(["mopen", win.selGame], "OPENING…")
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Text { text: win.t("MODS"); Layout.preferredWidth: 52; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                color: pal.text; font.family: win.mono; font.pixelSize: 11
                // older Crisol (< 0.2) lists only mods/applied: show what there is
                text: win.deploymentWithoutList
                      ? (win.lang === "es" ? "Crisol indica un despliegue aplicado sin mods en la lista. Revisa los archivos en Crisol."
                                          : "Crisol reports an applied deployment with no listed mods. Check the files in Crisol.")
                      : !win.mods.mods ? win.t("No mods yet (Crisol)")
                      : (win.mods.enabled !== undefined && win.mods.enabled !== null ? win.mods.enabled + "/" : "")
                        + win.mods.mods + win.t(" mods on")
                        + (win.mods.profile ? "  ·  " + win.mods.profile : "")
                        + (win.mods.applied ? "" : "  ·  " + win.t("not applied"))
                        + (modsRow.ld.level === "required" && !modsRow.ld.installed ? "  ·  ⚠ " + win.t("missing loader: ") + modsRow.ld.name : "")
            }
            // what needs a look: newer mod versions, a game Steam updated, changes not applied yet
            Chip {
                visible: (win.mods.updates || 0) > 0; label: "↑ " + win.mods.updates; tint: pal.amber; active: true
                tip: win.t("Mods with a newer version on Nexus: update them in Crisol") + ((win.modsCheck.mods || []).length ? "\n" + win.modsCheck.mods.join("\n") : "")
                onClicked: win.runGame(["mopen", win.selGame], "OPENING…")
            }
            Chip {
                visible: win.mods.game_updated === true; label: win.t("⚠ GAME UPDATED"); tint: pal.amber; active: true
                tip: win.t("Steam updated the game after the mods were applied: check in Crisol that they still work with this version")
                onClicked: win.runGame(["mopen", win.selGame], "OPENING…")
            }
            Chip {
                visible: win.mods.pending_changes === true; label: win.t("CHANGES TO APPLY"); tint: pal.amber; active: true
                tip: win.t("Mods were switched on or off in Crisol and not applied yet: APPLY puts them in")
            }
        }
        // each mod: ✓ on / dimmed off in this profile, ↑ when the last check found a newer version
        Flow {
            Layout.fillWidth: true; Layout.leftMargin: 60; spacing: 5
            visible: win.modsList.length > 0
            Repeater {
                model: win.modsList
                delegate: Rectangle {
                    required property var modelData
                    property bool upd: (win.modsCheck.mods || []).indexOf(modelData.name) >= 0
                    implicitWidth: mlTxt.implicitWidth + 14; implicitHeight: 22; radius: 5
                    color: "transparent"; border.width: 1
                    border.color: upd ? pal.amber : (modelData.enabled ? pal.border : Qt.rgba(1, 1, 1, 0.06))
                    opacity: modelData.enabled ? 1 : 0.5
                    Text {
                        id: mlTxt; anchors.centerIn: parent
                        text: (upd ? "↑ " : modelData.enabled ? "✓ " : "○ ") + modelData.name + (modelData.version ? "  " + modelData.version : "")
                        color: upd ? pal.amber : (modelData.enabled ? pal.text : pal.dim); font.family: win.mono; font.pixelSize: 10
                    }
                    // with a uid (Crisol ≥ 0.3.0-22) a click switches it in the profile; APPLY puts it in the game
                    property bool canToggle: !!modelData.uid
                    MouseArea {
                        id: mlMa; anchors.fill: parent; hoverEnabled: true
                        cursorShape: parent.canToggle ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: !win.gameBusy || !parent.canToggle
                        onClicked: if (parent.canToggle) win.runGame(["mtoggle", win.selGame, modelData.uid, modelData.enabled ? "off" : "on"],
                                                                     modelData.enabled ? win.t("SWITCHING OFF…") : win.t("SWITCHING ON…"))
                    }
                    Tip { visible: mlMa.containsMouse
                          text: (upd ? win.t("A newer version is on Nexus: update it in Crisol") + "\n" : "")
                                + (modelData.enabled ? win.t("On in this profile") : win.t("Off in this profile"))
                                + (parent.canToggle ? (modelData.enabled ? win.t(" · click to switch it off") : win.t(" · click to switch it on"))
                                                      + win.t(", then APPLY") : "") }
                }
            }
        }
        // Crisol copies the saves before a game is played with mods: say when, and where they're restored
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            visible: !!win.mods.mods && win.mods.saves !== undefined
            Text { text: win.t("SAVES"); Layout.preferredWidth: 52; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Text {
                id: savesTxt
                Layout.fillWidth: true; wrapMode: Text.WordWrap; color: pal.dim; font.family: win.mono; font.pixelSize: 10
                property var sv: win.mods.saves || {}
                text: sv.copies ? win.t("copied ") + win.agoText(sv.last) + "  ·  " + sv.copies + win.t(" kept in Crisol (restore: ⋮ → Game settings → Saves)")
                                : win.t("no copy yet: Crisol makes one before the game is played with mods")
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            visible: !!win.mods.mods
            Text { text: win.t("PROFILE"); Layout.preferredWidth: 52; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1; visible: modsRow.profs.length > 0 }
            Repeater {
                model: modsRow.profs
                delegate: Chip {
                    required property var modelData
                    label: modelData; active: modsRow.pick === modelData; implicitHeight: 24
                    tip: modelData === win.mods.profile ? win.t("The profile in use") : win.t("Pick it, then APPLY")
                    onClicked: win.modsProfileSel = modelData
                }
            }
            MiniBtn {
                height: 28; label: win.t("APPLY")
                // a different profile picked, or changes waiting
                on: !win.gameBusy && (modsRow.pick !== (win.mods.profile || "") || win.mods.pending_changes === true || win.mods.applied === false)
                onClicked: win.runGame(["mapply", win.selGame].concat(modsRow.pick && modsRow.pick !== win.mods.profile ? [modsRow.pick] : []),
                                       win.t("APPLYING MODS…"))
            }
            Item { Layout.fillWidth: true }
            Text {
                visible: jobs.modsCheckProc.running || win.modsCheck.error !== undefined || win.modsCheck.updates === 0
                color: win.modsCheck.error !== undefined ? pal.bad : pal.dim; font.family: win.mono; font.pixelSize: 9
                text: jobs.modsCheckProc.running ? win.t("asking Nexus…")
                      : win.modsCheck.error !== undefined ? win.t("✗ couldn't check: ") + win.modsCheck.error
                      : win.t("✓ all up to date")
            }
            MiniBtn {
                height: 28; primary: false; label: win.t("LOOK FOR UPDATES"); on: !jobs.modsCheckProc.running
                onClicked: { win.modsCheck = {}; jobs.modsCheckProc.forGame = win.selGame; jobs.modsCheckProc.running = true; }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Item { Layout.fillWidth: true }
            MiniBtn {
                label: win.t("PLAY WITH MODS"); visible: (win.mods.enabled !== undefined && win.mods.enabled !== null ? win.mods.enabled : win.mods.mods || 0) > 0
                on: !win.gameBusy && !win.selUpdate; onClicked: win.launchChecked("mods")
            }
            // the way to update mods (without Premium it goes through Nexus' page): stands out when there's something to do
            MiniBtn {
                label: win.t("OPEN IN CRISOL"); primary: (win.mods.updates || 0) > 0 || win.mods.game_updated === true; tint: pal.amber
                on: !win.gameBusy; onClicked: win.runGame(["mopen", win.selGame], "OPENING…")
            }
        }
    }
}
