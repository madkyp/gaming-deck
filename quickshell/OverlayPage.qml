import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Flickable {
    id: ovPage
    Layout.fillWidth: true; Layout.fillHeight: true
    visible: win.gameView === "overlay"
    clip: true; contentWidth: width; contentHeight: ovCol.implicitHeight + 8
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}
    ColumnLayout {
        id: ovCol
        width: ovPage.width - 14; spacing: 14

        Rectangle {
            Layout.fillWidth: true; implicitHeight: ovSet.implicitHeight + 28
            radius: 12; color: pal.card; border.color: pal.border; border.width: 1
            ColumnLayout {
                id: ovSet; anchors.fill: parent; anchors.margins: 14; spacing: 10
                RowLayout {
                    Layout.fillWidth: true; spacing: 10
                    Text { text: win.t("IN-GAME PANEL"); color: pal.text; font.family: win.mono; font.pixelSize: 12; font.bold: true; font.letterSpacing: 3 }
                    Text {
                        Layout.fillWidth: true; font.family: win.mono; font.pixelSize: 11
                        color: win.ovStatus.key ? pal.ok : pal.amber
                        text: !win.ovStatus.installed ? win.t("not installed: run install.sh")
                              : (win.ovStatus.key ? win.t("press ") + win.ovStatus.key + win.t(" in any Steam game") : win.t("no key yet: pick one below"))
                    }
                    MiniBtn {
                        width: Math.max(110, implicitWidth); height: 32; primary: false
                        label: win.t("PREVIEW"); on: !!win.ovStatus.installed
                        onClicked: win.ovRun(["panel", "show"])
                    }
                }
                Hint { text: win.t("Achievements (the easiest first, a pop-up when you unlock one), guides (the game's wiki read in the panel; EliteGuías and Steam guides in the browser) and your notes, over the game. Hyprland draws it: nothing goes into the game, so it is safe with anti-cheat. Esc or the key closes it.") }
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Text { text: win.t("KEY"); color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 2; Layout.preferredWidth: 150 }
                    Repeater {
                        model: ["F6", "F7", "F8", "F9", "SUPER + G"]
                        Chip { label: modelData; active: win.ovStatus.key === modelData; onClicked: win.ovRun(["panel", "key", modelData]) }
                    }
                    Field {
                        id: ovKeyField; Layout.preferredWidth: 150; implicitHeight: 28
                        placeholderText: win.t("other: ALT + F1…")
                        onAccepted: if (text.trim() !== "") win.ovRun(["panel", "key", text.trim()])
                    }
                    Chip { label: win.t("SET"); on: ovKeyField.text.trim() !== ""; onClicked: win.ovRun(["panel", "key", ovKeyField.text.trim()]) }
                    Chip { label: win.t("NO KEY"); tint: pal.bad; on: !!win.ovStatus.key; onClicked: win.ovRun(["panel", "key", "off"]) }
                    Item { Layout.fillWidth: true }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Text { text: win.t("ACHIEVEMENT POP-UPS"); color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 2; Layout.preferredWidth: 150 }
                    Chip { label: win.t("ON"); active: win.ovStatus.toast !== false; onClicked: win.ovRun(["panel", "toast", "on"]) }
                    Chip { label: win.t("OFF"); active: win.ovStatus.toast === false; tint: pal.amber; onClicked: win.ovRun(["panel", "toast", "off"]) }
                    Hint { text: win.t("from the start in games launched through the deck; in the others, once the panel has been opened") }
                }
                Text {
                    Layout.fillWidth: true; visible: win.ovMsg !== ""; wrapMode: Text.WordWrap
                    text: win.ovMsg; font.family: win.mono; font.pixelSize: 10
                    color: win.ovMsg.indexOf("✗") === 0 ? pal.bad : pal.ok
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true; implicitHeight: ovList.implicitHeight + 28
            radius: 12; color: pal.card; border.color: pal.border; border.width: 1
            ColumnLayout {
                id: ovList; anchors.fill: parent; anchors.margins: 14; spacing: 8
                RowLayout {
                    Layout.fillWidth: true; spacing: 10
                    Text { text: win.t("YOUR GAMES"); color: pal.text; font.family: win.mono; font.pixelSize: 12; font.bold: true; font.letterSpacing: 3 }
                    Hint { text: win.t("achievements from Steam's own files · guides found for each game") }
                    Chip { label: jobs.ovGamesProc.running ? win.t("READING…") : win.t("REFRESH"); on: !jobs.ovGamesProc.running; onClicked: jobs.ovGamesProc.running = true }
                }
                Text {
                    visible: win.ovGames.length === 0
                    text: jobs.ovGamesProc.running ? win.t("READING YOUR LIBRARY…") : win.t("NO GAMES FOUND")
                    color: pal.dim; font.family: win.mono; font.pixelSize: 11
                }
                Repeater {
                    model: win.ovGames
                    Rectangle {
                        id: ovRow
                        required property var modelData
                        Layout.fillWidth: true; implicitHeight: ovRowCol.implicitHeight + 16
                        radius: 8; color: pal.panel; border.color: pal.border; border.width: 1
                        ColumnLayout {
                            id: ovRowCol; anchors.fill: parent; anchors.margins: 8; spacing: 6
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                // name and wiki give way when the window is narrow: the buttons always fit
                                Text {
                                    Layout.fillWidth: true; Layout.preferredWidth: 260; Layout.minimumWidth: 110; elide: Text.ElideRight
                                    text: ovRow.modelData.name; color: pal.text; font.pixelSize: 13; font.bold: true
                                }
                                // achievements
                                ColumnLayout {
                                    Layout.preferredWidth: 190; Layout.maximumWidth: 190; Layout.minimumWidth: 130; spacing: 3
                                    Text {
                                        font.family: win.mono; font.pixelSize: 10
                                        color: !ovRow.modelData.ach ? pal.dim : (ovRow.modelData.ach.percent >= 100 ? pal.ok : pal.text)
                                        text: ovRow.modelData.ach ? "🏆 " + ovRow.modelData.ach.unlocked + "/" + ovRow.modelData.ach.total + "  ·  " + ovRow.modelData.ach.percent + " %"
                                                                  : win.t("no achievements saved yet")
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 4; radius: 2; color: pal.card; visible: !!ovRow.modelData.ach
                                        Rectangle { height: parent.height; radius: 2; color: ovRow.modelData.ach && ovRow.modelData.ach.percent >= 100 ? pal.ok : pal.accent
                                                    width: parent.width * (ovRow.modelData.ach ? ovRow.modelData.ach.percent / 100 : 0) }
                                    }
                                }
                                // wiki
                                Text {
                                    Layout.fillWidth: true; Layout.preferredWidth: 320; Layout.minimumWidth: 0; Layout.leftMargin: 14; elide: Text.ElideRight
                                    font.family: win.mono; font.pixelSize: 10
                                    color: ovRow.modelData.wiki.base ? pal.dim : pal.amber
                                    text: ovRow.modelData.wiki.base ? win.t("wiki: ") + ovRow.modelData.wiki.name : win.t("no wiki found")
                                }
                                Chip { label: "ELITEGUÍAS ↗"; onClicked: win.ovRun(["gopen", "https://www.eliteguias.com/buscar.php?q=" + encodeURIComponent(ovRow.modelData.name)]) }
                                // without a wiki the button keeps its place (invisible) so every row's columns line up
                                Chip { label: "WIKI ↗"; on: !!ovRow.modelData.wiki.base; opacity: on ? 1 : 0; onClicked: win.ovRun(["gopen", ovRow.modelData.wiki.base]) }
                                Chip { label: win.t("SET WIKI"); active: win.ovWikiFor === ovRow.modelData.appid; onClicked: win.ovWikiFor = (win.ovWikiFor === ovRow.modelData.appid ? "" : ovRow.modelData.appid) }
                            }
                            // anti-cheat: why the panel stays outside the game
                            Text {
                                Layout.fillWidth: true; visible: (ovRow.modelData.anticheats || []).length > 0; wrapMode: Text.WordWrap
                                text: "⚠ " + (ovRow.modelData.anticheats || []).join(", ") + win.t(": the panel is drawn by Hyprland, outside the game — safe")
                                color: pal.amber; font.family: win.mono; font.pixelSize: 10
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8; visible: win.ovWikiFor === ovRow.modelData.appid
                                Field {
                                    id: ovWikiField; Layout.fillWidth: true; implicitHeight: 28
                                    placeholderText: "https://<game>.fandom.com"
                                    text: ovRow.modelData.wiki.base || ""
                                    onAccepted: win.ovRun(["wiki", ovRow.modelData.appid, "set", text.trim()], true)
                                }
                                Chip { label: win.t("SAVE"); onClicked: win.ovRun(["wiki", ovRow.modelData.appid, "set", ovWikiField.text.trim()], true) }
                                Chip { label: win.t("FIND AGAIN"); onClicked: win.ovRun(["wiki", ovRow.modelData.appid, "clear"], true) }
                            }
                        }
                    }
                }
            }
        }
    }
}
