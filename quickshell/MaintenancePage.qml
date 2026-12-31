import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Flickable {
    id: maintPage
    Layout.fillWidth: true; Layout.fillHeight: true
    visible: win.gameView === "maint"
    clip: true; contentWidth: width; contentHeight: maintCol.implicitHeight + 8
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}
    ColumnLayout {
        id: maintCol
        width: maintPage.width - 14; spacing: 14

        // GE-Proton
        Rectangle {
            Layout.fillWidth: true; implicitHeight: geCol.implicitHeight + 28
            radius: 12; color: pal.card; border.color: pal.border; border.width: 1
            ColumnLayout {
                id: geCol; anchors.fill: parent; anchors.margins: 14; spacing: 8
                RowLayout {
                    Layout.fillWidth: true; spacing: 10
                    Text { text: "GE-PROTON"; color: pal.text; font.family: win.mono; font.pixelSize: 12; font.bold: true; font.letterSpacing: 3 }
                    Text {
                        Layout.fillWidth: true; color: pal.dim; font.family: win.mono; font.pixelSize: 11
                        text: (win.proton.installed ? win.t("installed: ") + win.proton.installed : win.t("not installed in Steam"))
                              + (win.proton.latest ? win.t("  ·  latest: ") + win.proton.latest : "")
                    }
                    MiniBtn {
                        width: Math.max(110, implicitWidth); height: 32
                        label: !win.proton.installed ? win.t("INSTALL") : (win.proton.update ? win.t("UPDATE") : win.t("UP TO DATE ✓"))
                        on: !win.gameBusy && !!win.proton.latest && (!win.proton.installed || win.proton.update === true)
                        onClicked: win.runGame(["proton", "install"], win.t("INSTALLING GE-PROTON…"))
                    }
                }
                Text {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap; color: pal.dim; font.family: win.mono; font.pixelSize: 10
                    text: win.t("Proton with extra game fixes, and the FSR 4 / DLSS / XeSS upgrades of UPSCALE. Checksum-verified; restart Steam to see it.")
                }
                // what there is instead: Steam's other Protons, and one only Umbral has (Steam can't use it)
                Text {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap; font.family: win.mono; font.pixelSize: 10
                    visible: !win.proton.installed && ((win.proton.steamOthers || []).length > 0 || !!win.proton.umbralOnly)
                    color: pal.text
                    text: ((win.proton.steamOthers || []).length ? win.t("Steam has: ") + win.proton.steamOthers.join(", ")
                            + ((win.proton.steamOthers || []).some(function (n) { return /CachyOS/.test(n); }) ? win.t(" (Proton-CachyOS already brings the FSR 4 / DLSS / XeSS upgrades)") : "") : "")
                          + (win.proton.umbralOnly ? ((win.proton.steamOthers || []).length ? ".  " : "") + win.proton.umbralOnly
                             + win.t(" is in Umbral's own folder: Umbral uses it, Steam can't.") : "")
                }
            }
        }

        // game clean-up
        Rectangle {
            Layout.fillWidth: true; implicitHeight: clCol.implicitHeight + 28
            radius: 12; color: pal.card; border.color: pal.border; border.width: 1
            ColumnLayout {
                id: clCol; anchors.fill: parent; anchors.margins: 14; spacing: 8
                Text { text: win.t("CLEAN"); color: pal.text; font.family: win.mono; font.pixelSize: 12; font.bold: true; font.letterSpacing: 3 }
                Text {
                    visible: win.gclean.length === 0
                    text: jobs.gcleanProc.running ? win.t("SCANNING…") : ""; color: pal.dim; font.family: win.mono; font.pixelSize: 10
                }
                Repeater {
                    model: win.gclean
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true; spacing: 10
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 2
                            Text {
                                text: win.t(modelData.title) + (modelData.count > 0 ? "  ·  " + modelData.count + (modelData.size ? "  ·  " + modelData.size : "") : "")
                                color: modelData.count > 0 ? pal.text : pal.dim; font.family: win.mono; font.pixelSize: 12; font.bold: true
                            }
                            Text {
                                Layout.fillWidth: true; wrapMode: Text.WordWrap
                                text: modelData.details ? modelData.details : win.t(modelData.desc)
                                color: pal.dim; font.family: win.mono; font.pixelSize: 10
                            }
                        }
                        MiniBtn {
                            width: Math.max(84, implicitWidth); height: 30
                            label: modelData.count === 0 ? "OK ✓" : (win.confirmClean === modelData.id ? win.t("CONFIRM?") : win.t("CLEAN"))
                            primary: modelData.count > 0; on: modelData.count > 0 && !win.gameBusy
                            onClicked: {
                                if (win.confirmClean !== modelData.id) { win.confirmClean = modelData.id; return; }
                                win.confirmClean = ""; win.runGame(["clean", modelData.id], win.t("CLEANING…"));
                            }
                        }
                    }
                }
            }
        }

        // backup of profiles, looks and settings
        Rectangle {
            Layout.fillWidth: true; implicitHeight: bkCol.implicitHeight + 28
            radius: 12; color: pal.card; border.color: pal.border; border.width: 1
            ColumnLayout {
                id: bkCol; anchors.fill: parent; anchors.margins: 14; spacing: 8
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Text { Layout.fillWidth: true; text: win.t("BACKUP"); color: pal.text; font.family: win.mono; font.pixelSize: 12; font.bold: true; font.letterSpacing: 3 }
                    MiniBtn { width: Math.max(96, implicitWidth); height: 32; label: win.t("EXPORT"); on: !win.gameBusy; onClicked: win.runGame(["export"], win.t("EXPORTING…")) }
                    MiniBtn { width: Math.max(96, implicitWidth); height: 32; label: win.t("IMPORT…"); primary: false; on: !win.gameBusy; onClicked: jobs.importPickProc.running = true }
                }
                Text {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap; color: pal.dim; font.family: win.mono; font.pixelSize: 10
                    text: win.t("Game profiles, shader looks, saved preset pages, keys and the CPU scheduler setting, to ~/gaming-deck-backup-<date>.json. IMPORT adds what this PC lacks (a Control Deck backup works too); then CHECK FOR THIS PC in LIBRARY adapts it.")
                }
                // what the last EXPORT / IMPORT did
                Rectangle {
                    Layout.fillWidth: true; Layout.topMargin: 2
                    visible: win.bkResult.what !== undefined
                    implicitHeight: bkRes.implicitHeight + 20; radius: 8
                    color: Qt.rgba(0, 0, 0, 0.18); border.width: 1
                    border.color: win.bkResult.ok ? pal.ok : pal.bad
                    RowLayout {
                        id: bkRes; anchors.fill: parent; anchors.margins: 10; spacing: 10
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 3
                            Text {
                                Layout.fillWidth: true; font.family: win.mono; font.pixelSize: 11; font.bold: true
                                color: win.bkResult.ok ? pal.ok : pal.bad
                                text: !win.bkResult.ok ? win.t("✘ It didn't work") : (win.bkResult.what === "export" ? win.t("✔ Backup saved") : win.t("✔ Backup imported"))
                            }
                            Text {
                                Layout.fillWidth: true; wrapMode: Text.WrapAnywhere; color: pal.text; font.family: win.mono; font.pixelSize: 10
                                visible: text !== ""; text: win.bkResult.file || ""
                            }
                            Text {
                                Layout.fillWidth: true; wrapMode: Text.WordWrap; color: pal.dim; font.family: win.mono; font.pixelSize: 10
                                text: (win.bkResult.lines || []).filter(function (x) { return x.indexOf("Backup saved to") < 0; }).map(function (x) { return x.replace(/^\s*[✔→]?\s*/, ""); }).join("\n")
                                visible: text !== ""
                            }
                        }
                        MiniBtn {
                            width: Math.max(110, implicitWidth); height: 30; primary: false
                            visible: win.bkResult.ok === true && (win.bkResult.file || "") !== ""
                            label: win.t("OPEN FOLDER")
                            onClicked: Qt.openUrlExternally("file://" + String(win.bkResult.file).replace(/^~/, win.home).replace(/\/[^\/]*$/, ""))
                        }
                    }
                }
            }
        }

        // Gaming Deck itself
        Rectangle {
            Layout.fillWidth: true; implicitHeight: upCol.implicitHeight + 28
            radius: 12; color: pal.card; border.width: 1; border.color: win.deckNew.new ? pal.amber : pal.border
            ColumnLayout {
                id: upCol; anchors.fill: parent; anchors.margins: 14; spacing: 8
                RowLayout {
                    Layout.fillWidth: true; spacing: 10
                    Text { text: "GAMING DECK"; color: pal.text; font.family: win.mono; font.pixelSize: 12; font.bold: true; font.letterSpacing: 3 }
                    Text {
                        Layout.fillWidth: true; color: win.deckNew.new ? pal.amber : pal.dim; font.family: win.mono; font.pixelSize: 11
                        text: win.deckVersion + (win.deckNew.new ? win.t("  →  new version ") + win.deckNew.new : win.t("  ·  up to date"))
                    }
                    MiniBtn {
                        width: Math.max(96, implicitWidth); height: 32; label: win.t("UPDATE")
                        on: !win.gameBusy && !!win.deckNew.new
                        onClicked: win.runGame(["selfupdate"], win.t("UPDATING…"))
                    }
                }
            }
        }
    }
}
