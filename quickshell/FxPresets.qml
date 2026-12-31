import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    property alias query: fxQuery.text
    // grows only when there is a preset list to show: down to the bottom of the window, 400 at least
    Layout.fillWidth: true
    Layout.preferredHeight: win.fxPresets.length > 0 ? Math.max(400, fxScroll.availableHeight - fxGameCol.y - y - 4)
                                                   : fxLooksCol.implicitHeight + 20
    visible: win.fxGame && !!win.fx.route && (win.fx.route.ok || win.fxReshade) && win.fx.recommended !== "none"
    radius: 8; color: pal.card; border.color: pal.border; border.width: 1
    ColumnLayout {
        id: fxLooksCol
        anchors.fill: parent; anchors.margins: 10; spacing: 8
        // MY LOOKS: every preset this game has had, one click to go back to it
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            visible: win.fxLooks.length > 0
            Text {
                text: win.t("MY LOOKS ⓘ"); Layout.preferredWidth: 92; Layout.alignment: Qt.AlignTop; Layout.topMargin: 6
                color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1
                MouseArea { id: myLooksMa; anchors.fill: parent; hoverEnabled: true }
                Tip { visible: myLooksMa.containsMouse; text: win.t("Every preset you applied or imported for this game is kept here (with its shaders), so you can go back to it without downloading it again. ✕ removes it from the list.") }
            }
            Flow {
                Layout.fillWidth: true; spacing: 6
                Repeater {
                    model: win.fxLooks
                    delegate: Row {
                        required property var modelData
                        property string k: "look:" + modelData.slug
                        spacing: 2
                        Chip {
                            label: win.fxConfirm === parent.k ? win.t("CONFIRM?")
                                   : (modelData.current ? "✓ " : "") + modelData.name + (modelData.effects ? "  ·  " + modelData.effects + " fx" : "")
                            tint: pal.ok; active: modelData.current
                            tip: (modelData.source === "sfx" ? "SweetFX DB" : (modelData.archive || win.t("imported file")))
                                 + (modelData.current ? win.t(" · on now") : win.t(" · click to put it back"))
                            on: !win.gameBusy
                            onClicked: if (!modelData.current) win.fxApply(parent.k, win.t("APPLYING…"), ["fx", "look", "use", win.selGame, modelData.slug])
                        }
                        Chip {
                            label: win.fxLookRm === modelData.slug ? win.t("REMOVE?") : "✕"
                            tint: pal.bad; active: win.fxLookRm === modelData.slug
                            tip: win.t("Remove from MY LOOKS (the game keeps its current look)")
                            on: !win.gameBusy
                            onClicked: {
                                if (win.fxLookRm !== modelData.slug) { win.fxLookRm = modelData.slug; return; }
                                win.fxLookRm = "";
                                win.runGame(["fx", "look", "rm", win.selGame, modelData.slug], win.t("REMOVING…"));
                            }
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Text { text: win.t("QUICK LOOK"); Layout.preferredWidth: 92; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Repeater {
                model: [["sharpen", win.t("SHARPEN"), win.t("AMD FidelityFX CAS: crisper image, almost free")],
                        ["sharpen-aa", win.t("SHARPEN + AA"), win.t("SMAA anti-aliasing, then CAS sharpening")],
                        ["fxaa", "FXAA", win.t("Light anti-aliasing, softer edges")],
                        ["clarity", win.t("CLARITY"), win.t("Denoised luma sharpening: detail without boosting grain")],
                        ["test", win.t("TEST (B/W)"), win.t("Black and white, impossible to miss: to check the effects are drawn in this game. Then pick a real look.")]]
                delegate: Chip {
                    required property var modelData
                    property string k: "builtin:" + modelData[0]
                    label: win.fxConfirm === k ? win.t("CONFIRM?") : modelData[1]
                    tint: pal.ok; tip: modelData[2]
                    active: win.fxActive && win.fxCur.source === "builtin" && win.fxCur.name === modelData[0]
                    on: !win.gameBusy && win.fxReady
                    onClicked: win.fxApply(k, win.t("APPLYING…"))
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Text { text: win.t("FROM A FILE"); Layout.preferredWidth: 92; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Chip {
                label: jobs.fxPickProc.running || jobs.fxImpListProc.running ? win.t("OPENING…") : win.t("IMPORT…")
                tint: pal.ok; on: !win.gameBusy && win.fxReady && !jobs.fxPickProc.running
                tip: win.t("A preset you downloaded (Nexus Mods…): zip, 7z, rar or .ini. Its own shaders come along; its ReShade.ini/DLLs are ignored.")
                onClicked: jobs.fxPickProc.running = true
            }
            Chip {
                label: win.t("SEARCH NEXUS ↗"); tip: win.t("Web search for this game's ReShade presets on Nexus Mods")
                onClicked: Qt.openUrlExternally((win.fx.nexusUrl || "https://duckduckgo.com/?q=" + encodeURIComponent("site:nexusmods.com " + win.selGameName + " reshade preset")))
            }
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                color: pal.dim; font.family: win.mono; font.pixelSize: 9
                text: win.t("download it, then IMPORT")
            }
        }
        // preset pages saved for this game (can be saved before installing it)
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Text { text: win.t("SAVED"); Layout.preferredWidth: 92; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Repeater {
                model: win.fx.links || []
                delegate: Chip {
                    required property var modelData
                    label: (modelData.installed ? "✓ " : "") + modelData.label + " ↗"
                    tint: pal.ok; active: modelData.installed === true
                    tip: (modelData.installed ? win.t("Installed: the preset in use was imported from this mod's file.") + "\n" : "")
                         + modelData.url + win.t(" — right-click removes it")
                    onClicked: Qt.openUrlExternally(modelData.url)
                    MouseArea {
                        anchors.fill: parent; acceptedButtons: Qt.RightButton
                        onClicked: win.runGame(["fx", "link", "rm", win.selGame, modelData.url], win.t("REMOVING LINK…"))
                    }
                }
            }
            Text {
                visible: (win.fx.links || []).length === 0 && !win.fxAddLink
                Layout.fillWidth: true; color: pal.dim; font.family: win.mono; font.pixelSize: 9
                text: win.t("preset pages you keep for this game (e.g. from Nexus)")
            }
            Item { Layout.fillWidth: true; visible: (win.fx.links || []).length > 0 && !win.fxAddLink }
            Chip { visible: !win.fxAddLink; label: win.t("+ LINK"); tip: win.t("Keep a preset page for this game"); onClicked: win.fxAddLink = true }
            Field {
                id: fxLinkField; Layout.fillWidth: true; font.pixelSize: 10
                visible: win.fxAddLink
                placeholderText: win.t("paste a preset page (Nexus…) to keep it here")
                onAccepted: if (text.trim()) { win.runGame(["fx", "link", "add", win.selGame, text.trim()], win.t("SAVING LINK…")); text = ""; }
            }
            Chip {
                visible: win.fxAddLink
                label: win.t("SAVE"); on: fxLinkField.text.trim().indexOf("https://") === 0 && !win.gameBusy
                onClicked: { win.runGame(["fx", "link", "add", win.selGame, fxLinkField.text.trim()], win.t("SAVING LINK…")); fxLinkField.text = ""; win.fxAddLink = false; }
            }
        }
        // notes of a saved page (e.g. the preset author's install guide, mapped to the deck)
        Repeater {
            model: (win.fx.links || []).filter(function (l) { return !!l.notes; })
            delegate: Rectangle {
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: noteTxt.implicitHeight + 14
                radius: 6; color: pal.panel; border.color: pal.border; border.width: 1
                Text {
                    id: noteTxt
                    anchors.fill: parent; anchors.margins: 7
                    text: modelData.label + " — " + modelData.notes
                    wrapMode: Text.WordWrap; color: pal.text; font.family: win.mono; font.pixelSize: 10
                }
            }
        }
        Flow {
            Layout.fillWidth: true; spacing: 6
            visible: win.fxImportList.length > 0
            Repeater {
                model: win.fxImportList
                delegate: Chip {
                    required property var modelData
                    // the list stays until the preset is really applied (anti-cheat: second click)
                    property string ck: "file:" + win.fxImportFile + "#" + modelData.path
                    label: win.fxConfirm === ck ? win.t("CONFIRM? (anti-cheat)") + "  ·  " + modelData.path.replace(/^.*\//, "")
                                                : modelData.path.replace(/^.*\//, "") + "  ·  " + modelData.effects + " fx"
                    tip: modelData.path; tint: win.fxConfirm === ck ? pal.amber : pal.ok
                    active: win.fxConfirm === ck
                    on: !win.gameBusy
                    onClicked: {
                        if (win.fxAnticheat && win.fxConfirm !== ck) { win.fxConfirm = ck; return; }
                        // start it first: emptying the list destroys this very chip, and nothing after that runs
                        var w = win, f = win.fxImportFile, pth = modelData.path;
                        w.fxConfirm = ""; w.fxMsg = "";
                        w.runGame(["fx", "import", w.selGame, f, pth], w.t("IMPORTING PRESET…"));
                        Qt.callLater(function () { w.fxImportList = []; });
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Text {
                text: "PRESETS ⓘ"; Layout.preferredWidth: 92; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1
                MouseArea { id: presetsMa; anchors.fill: parent; hoverEnabled: true }
                Tip { visible: presetsMa.containsMouse; text: win.t("From SweetFX Settings DB (sfx.thelazy.net), made for ReShade") + (win.fxReshade ? "." : win.t("; in vkBasalt, effects that need the depth buffer are skipped.")) + win.t(" Shaders come from the packages the official ReShade installer lists.") }
            }
            Field {
                id: fxQuery; Layout.fillWidth: true; font.pixelSize: 11
                placeholderText: win.t("game name on SweetFX Settings DB")
                onAccepted: win.fxSearch(text)
            }
            Chip { label: jobs.fxSearchProc.running ? win.t("SEARCHING…") : win.t("SEARCH"); on: !jobs.fxSearchProc.running; onClicked: win.fxSearch(fxQuery.text) }
        }
        Flow {
            Layout.fillWidth: true; spacing: 6
            visible: win.fxGames.length > 1
            Repeater {
                model: win.fxGames
                delegate: Chip {
                    required property var modelData
                    label: modelData.title; active: win.fxGameId === modelData.id
                    onClicked: win.fxLoadPresets(modelData.id)
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            visible: win.fxMsg !== ""
            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                text: win.t(win.fxMsg); color: pal.dim; font.family: win.mono; font.pixelSize: 10
            }
            Repeater {
                model: win.fxPresets.length > 1
                       ? [["new", win.t("NEWEST"), win.t("As SweetFX DB lists them: the newest first")],
                          ["downloads", win.t("MOST DOWNLOADED"), win.t("The most downloaded first")],
                          ["best", win.t("BEST"), win.t("Downloads weighed by the review: light presets go up, strong ones down, empty or old-format ones to the end")]]
                       : []
                delegate: Chip {
                    required property var modelData
                    label: modelData[1]; tip: modelData[2]; active: win.fxSort === modelData[0]
                    onClicked: { win.fxSort = modelData[0]; Qt.callLater(win.fxToTop); }
                }
            }
        }
        ListView {
            id: fxList
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; spacing: 3
            model: win.fxSorted(win.fxPresets, win.fxReviews, win.fxSort)
            ScrollBar.vertical: ScrollBar {}
            delegate: Rectangle {
                required property var modelData
                id: presetRow
                property string k: "sfx:" + modelData.id
                property var rv: win.fxReviews[modelData.id] || null
                width: fxList.width - 10; height: 50; radius: 6
                color: pal.panel; border.width: 1
                border.color: win.fxActive && win.fxCur.id === modelData.id ? pal.ok : pal.border
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 6; spacing: 6
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 3
                        Text {
                            Layout.fillWidth: true; elide: Text.ElideRight
                            text: modelData.name; color: pal.text; font.family: win.mono; font.pixelSize: 11
                        }
                        // downloads · year · effects, then what the review found (hover a tag)
                        RowLayout {
                            spacing: 4
                            Text {
                                text: (modelData.downloads || 0) + win.t(" downloads") + "  ·  " + String(modelData.added || "").replace(/^.*\s(\d{4})$/, "$1")
                                      + (presetRow.rv ? "  ·  " + presetRow.rv.effects + win.t(" effects") : "")
                                color: pal.dim; font.family: win.mono; font.pixelSize: 9
                            }
                            Repeater {
                                model: {
                                    var r = presetRow.rv;
                                    if (r) return [{ t: win.verdictLabel(r.verdict), tone: win.verdictTone(r.verdict),
                                                     why: r.verdict === "empty" ? win.t("No effects in it: it changes nothing")
                                                        : r.verdict === "old" ? win.t("An old preset file (SweetFX or ReShade 1–2): today's ReShade can't load it") : "" }].concat(r.flags);
                                    // made for the old SweetFX injector: not a ReShade preset
                                    if (modelData.shader && modelData.shader !== "ReShade")
                                        return [{ t: win.t("OLD SWEETFX"), tone: "warn", why: win.t("Made for the old SweetFX injector, not ReShade: it can't be applied") }];
                                    return [];
                                }
                                delegate: Rectangle {
                                    required property var modelData
                                    implicitWidth: rvTxt.implicitWidth + 10; implicitHeight: 14; radius: 3
                                    color: "transparent"; border.width: 1; border.color: win.tagTone(modelData.tone)
                                    Text { id: rvTxt; anchors.centerIn: parent; text: win.t(modelData.t); color: win.tagTone(modelData.tone); font.family: win.mono; font.pixelSize: 8; font.bold: true }
                                    MouseArea { id: rvMa; anchors.fill: parent; hoverEnabled: true }
                                    Tip { visible: rvMa.containsMouse && modelData.why !== ""; text: win.t(modelData.why) }
                                }
                            }
                            Text {
                                visible: !presetRow.rv && jobs.fxReviewsProc.running
                                text: win.t("checking what it does…"); color: pal.dim; font.family: win.mono; font.pixelSize: 9
                            }
                        }
                    }
                    Chip { label: "↗"; tip: win.t("Open the preset's page"); onClicked: Qt.openUrlExternally("https://sfx.thelazy.net/games/preset/" + modelData.id + "/") }
                    Chip {
                        label: win.fxConfirm === k ? win.t("CONFIRM?") : (win.fxActive && win.fxCur.id === modelData.id ? win.t("ACTIVE ✓") : win.t("APPLY"))
                        tint: pal.ok; on: !win.gameBusy && win.fxReady
                        tip: !win.fxReady ? win.t("Run INSTALL above first")
                             : (win.fxReshade ? win.t("Download it and fetch the shaders it needs; ReShade runs it as it is") : win.t("Download, fetch the shaders it needs and convert it for vkBasalt"))
                        onClicked: win.fxApply(k, win.t("APPLYING PRESET…"), ["fx", "set", win.selGame, k, win.fxGameId])
                    }
                }
            }
        }
        Text {
            visible: false   // source details are in the PRESETS tooltip
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: win.t("Presets: SweetFX Settings DB (sfx.thelazy.net), made for ReShade") + (win.fxReshade ? "" : win.t(" — in vkBasalt, effects that need the depth buffer are skipped")) + win.t(". Shaders: the packages the official ReShade installer lists.")
            color: pal.dim; font.family: win.mono; font.pixelSize: 9
        }
    }
}
