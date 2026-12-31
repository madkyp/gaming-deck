import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ScrollView {
    property alias query: presets.query
    id: fxScroll
    Layout.fillWidth: true; Layout.fillHeight: true
    visible: win.gameView === "fx"
    contentWidth: availableWidth
    clip: true
    ColumnLayout {
        width: fxScroll.availableWidth
        spacing: 8

        ColumnLayout {
        id: fxGameCol
        Layout.fillWidth: true; spacing: 8
        visible: win.fxScope === "game"

            EmptyHint {
                Layout.alignment: Qt.AlignHCenter; Layout.topMargin: 40; anchors.centerIn: undefined
                visible: !win.fxGame
                title: win.t("PICK A STEAM OR UMBRAL GAME IN LIBRARY")
            }

            // header: game · GPU · vkBasalt
            RowLayout {
                Layout.fillWidth: true; spacing: 9
                visible: win.fxGame
                Rectangle { width: 7; height: 7; color: pal.accent; Layout.alignment: Qt.AlignVCenter }
                Text { text: win.t("VISUAL SHADERS"); color: pal.text; font.family: win.mono; font.pixelSize: 12; font.letterSpacing: 4; font.bold: true }
                Text { Layout.fillWidth: true; elide: Text.ElideRight; text: win.selGameName; color: pal.dim; font.family: win.mono; font.pixelSize: 11 }
                Text {
                    Layout.maximumWidth: 320; elide: Text.ElideMiddle
                    text: win.shortGpu(win.fx.gpu) + "  ·  " + (win.fxReshade
                          ? (win.fx.reshade && win.fx.reshade.version ? "ReShade " + win.fx.reshade.version : win.t("ReShade not installed"))
                          : (win.fx.vkbasalt ? "vkBasalt " + win.fx.version : win.t("vkBasalt not installed")))
                    color: (win.fxReshade ? (win.fx.reshade || {}).ready : win.fx.vkbasalt) ? pal.dim : pal.amber
                    font.family: win.mono; font.pixelSize: 10
                }
            }

            // a game no shader tool can hook (2D GDI, e.g. RPG Maker XP)
            Rectangle {
                Layout.fillWidth: true
                visible: win.fxGame && win.fx.recommended === "none"
                implicitHeight: noFxTxt.implicitHeight + 16
                radius: 8; color: pal.card; border.color: pal.amber; border.width: 1
                Text {
                    id: noFxTxt
                    anchors.fill: parent; anchors.margins: 8; wrapMode: Text.WordWrap
                    color: pal.amber; font.family: win.mono; font.pixelSize: 11
                    text: win.t("This game is drawn in 2D with GDI (RPG Maker style), not with DirectX, OpenGL or Vulkan: neither ReShade nor vkBasalt can hook it. TEMPS still works (LIBRARY).")
                }
            }

            // guided steps (live state of this game)
            FxSteps {}

            // route: ReShade (DLL) or vkBasalt (Vulkan layer)
            FxRenderer {}

            // one-time setup (ReShade: no password, all user files)
            Rectangle {
                Layout.fillWidth: true
                visible: win.fxGame && win.fxReshade && !!win.fx.reshade && win.fx.reshade.ready && win.fx.reshade.update
                implicitHeight: fxRsSetup.implicitHeight + 20
                radius: 8; color: pal.card; border.color: pal.accent; border.width: 1
                RowLayout {
                    id: fxRsSetup
                    anchors.fill: parent; anchors.margins: 10; spacing: 10
                    Text {
                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                        color: pal.text; font.family: win.mono; font.pixelSize: 11
                        text: win.fx.reshade && win.fx.reshade.update
                              ? "ReShade " + win.fx.reshade.latest + win.t(" is out (you have ") + win.fx.reshade.version + win.t("). Games pick it up on their next launch.")
                              : win.t("One-time setup, no password: ReShade ") + ((win.fx.reshade || {}).latest || "") + win.t(" from reshade.me, d3dcompiler_47 (Mozilla's Firefox installer, checksum-verified, like winetricks) and the standard shaders.")
                    }
                    MiniBtn {
                        width: Math.max(96, implicitWidth); height: 32; label: win.fx.reshade && win.fx.reshade.update ? win.t("UPDATE") : win.t("INSTALL")
                        on: !win.gameBusy
                        onClicked: win.runGame(["fx", "reshade", "install"], win.t("DOWNLOADING RESHADE…"))
                    }
                }
            }

            // one-time setup
            Rectangle {
                Layout.fillWidth: true
                // only when it says something the steps don't: chaotic-aur missing, or half installed
                visible: win.fxGame && !win.fxReshade && !!win.fx.gpu
                         && ((win.fx.chaotic === false && !win.fx.vkbasalt) || (win.fx.vkbasalt && (!win.fx.vkbasalt32 || !win.fx.shadersInstalled)))
                implicitHeight: fxSetup.implicitHeight + 20
                radius: 8; color: pal.card; border.color: pal.accent; border.width: 1
                RowLayout {
                    id: fxSetup
                    anchors.fill: parent; anchors.margins: 10; spacing: 10
                    Text {
                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                        color: pal.text; font.family: win.mono; font.pixelSize: 11
                        text: win.fx.chaotic === false && !win.fx.vkbasalt
                              ? win.t("vkBasalt comes from chaotic-aur, which isn't enabled here. Enable it (or build vkbasalt + lib32-vkbasalt from the AUR), then come back.")
                              : win.t("One-time setup: vkBasalt (the Vulkan layer that draws the effects, 64 + 32-bit, from chaotic-aur) and the standard ReShade shaders (official packages, ~0.5 MB). Works the same on AMD and NVIDIA.")
                    }
                    MiniBtn {
                        visible: win.fx.chaotic !== false || win.fx.vkbasalt
                        width: Math.max(96, implicitWidth); height: 32; label: win.t("INSTALL")
                        on: !win.gameBusy
                        onClicked: win.runGame(["fx", "install"], win.t("INSTALLING SHADERS…"))
                    }
                }
            }

            // online / anti-cheat warning
            Rectangle {
                Layout.fillWidth: true
                visible: win.fxGame && !!win.fx.online && win.fx.online.level !== "none"
                implicitHeight: fxWarn.implicitHeight + 16
                radius: 8; border.width: 1
                color: win.fxAnticheat ? "#1f0d14" : "#1a150c"
                border.color: win.fxAnticheat ? pal.bad : pal.amber
                Text {
                    id: fxWarn
                    anchors.fill: parent; anchors.margins: 8
                    wrapMode: Text.WordWrap; font.family: win.mono; font.pixelSize: 10
                    color: win.fxAnticheat ? pal.bad : pal.amber
                    text: win.fxAnticheat
                          ? win.t("⚠ ONLINE GAME WITH ANTI-CHEAT (") + win.fx.online.anticheats.join(", ") + win.t("). Shaders hook into the game's rendering; an anti-cheat may treat that as a modification and ban the account. Use them only if you accept that risk — applying one here asks for confirmation.")
                          : win.t("⚠ Online multiplayer game: some online games forbid visual mods in their rules. Check before using shaders there.")
                }
            }

            // route + what's active
            Rectangle {
                Layout.fillWidth: true
                visible: false   // shown in the READY strip now
                implicitHeight: fxActCol.implicitHeight + 20
                radius: 8; color: pal.card; border.color: pal.border; border.width: 1
                ColumnLayout {
                    id: fxActCol
                    anchors.fill: parent; anchors.margins: 10; spacing: 6
                    Text {
                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                        font.family: win.mono; font.pixelSize: 10
                        visible: !win.fxReshade
                        color: (win.fx.route || {}).ok ? pal.dim : pal.bad
                        text: ((win.fx.route || {}).ok ? "✓ " : "✗ ") + ((win.fx.route || {}).reason || "")
                    }
                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Text {
                            Layout.fillWidth: true; elide: Text.ElideRight
                            font.family: win.mono; font.pixelSize: 11; font.bold: true
                            color: win.fxActive ? pal.ok : pal.dim
                            text: win.fxActive
                                  ? win.t("● ACTIVE: ") + win.fxCur.name + "  ·  " + win.fxCur.applied + win.t(" effect") + (win.fxCur.applied > 1 ? "s" : "")
                                    + ((win.fxCur.skipped || []).length ? "  ·  " + win.fxCur.skipped.length + win.t(" skipped") : "")
                                  : win.t("○ No shaders on this game")
                        }
                        Chip {
                            visible: win.fxActive && win.fxCur.source === "sfx"
                            label: "PRESET ↗"; onClicked: Qt.openUrlExternally(win.fxCur.url)
                        }
                        Chip {
                            visible: win.fxGame && win.fxActive
                            label: win.lookCostConfirm ? win.t("CLEARS THE BENCH RESULTS · SURE?") : win.t("⏱ WHAT DOES IT COST?")
                            tint: pal.amber; active: win.lookCostConfirm; on: !win.gameBusy
                            tip: win.t("Measure this look in BENCH: run A without effects and run B with it, same scene, and see the FPS it takes")
                            onClicked: win.lookCost()
                        }
                        FxRemoveBtn { visible: win.fxActive }
                    }
                    Repeater {
                        model: win.fxActive ? (win.fxCur.skipped || []) : []
                        delegate: Text {
                            required property var modelData
                            Layout.fillWidth: true; elide: Text.ElideRight
                            text: "✗ " + modelData.effect + " — " + modelData.why
                            color: pal.dim; font.family: win.mono; font.pixelSize: 9
                        }
                    }
                    Text {
                        visible: win.fxActive
                        text: win.fxReshade ? win.t("In game: ") + (win.fx.key || "Home").toUpperCase() + win.t(" opens ReShade's menu — tweak values, switch effects on/off; changes are saved to this game's preset.")
                                            : win.t("In game: ") + (win.fx.key || "Home").toUpperCase() + win.t(" turns the effects on/off to compare.")
                        color: pal.dim; font.family: win.mono; font.pixelSize: 9
                    }
                }
            }

            // quick looks (vkBasalt's own effects) + presets from the internet
            FxPresets { id: presets }
        }

        // ---- MY LIBRARY: best preset + known settings for every game ----
        FxLibrary {}
    }
}
