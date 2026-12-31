import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    Layout.fillWidth: true
    visible: win.fxGame && !!win.fx.gpu && win.fx.recommended !== "none"
    implicitHeight: fxRoute.implicitHeight + 20
    radius: 8; color: pal.card; border.color: pal.border; border.width: 1
    ColumnLayout {
        id: fxRoute
        anchors.fill: parent; anchors.margins: 10; spacing: 6
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            Text { text: win.t("ROUTE"); Layout.preferredWidth: 92; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Chip {
                property string k: "mode:reshade"
                label: win.fxConfirm === k ? win.t("CONFIRM?") : "RESHADE" + (win.fx.recommended === "reshade" ? "  ★" : "")
                tint: pal.ok; active: win.fxReshade
                on: !win.gameBusy
                tip: win.t("ReShade itself: presets exactly as made (depth effects too) and its in-game menu. For D3D9–12 and OpenGL games.")
                onClicked: if (!win.fxReshade) win.fxApply(k, win.t("SETTING UP RESHADE…"), ["fx", "mode", win.selGame, "reshade"])
            }
            Chip {
                property string k: "mode:vkbasalt"
                label: win.fxConfirm === k ? win.t("CONFIRM?") : "VKBASALT" + (win.fx.recommended === "vkbasalt" ? "  ★" : "")
                tint: pal.ok; active: !win.fxReshade
                on: !win.gameBusy
                tip: win.t("A Vulkan layer: simplest, no files in the game folder; presets are converted and effects that need depth are skipped.")
                onClicked: if (win.fxReshade) win.fxApply(k, win.t("SWITCHING…"), ["fx", "mode", win.selGame, "vkbasalt"])
            }
            // why the ★ one: one line, the full reasons on hover
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                color: pal.dim; font.family: win.mono; font.pixelSize: 9
                text: "★ " + win.t(((win.fx.advice || {}).reasons || [""])[0] || "")
                MouseArea { id: whyMa; anchors.fill: parent; hoverEnabled: true }
                Tip { visible: whyMa.containsMouse; text: ((win.fx.advice || {}).reasons || []).map(win.t).join("\n\n") }
            }
            Chip {
                label: win.fxDetails ? win.t("SETTINGS ▴") : win.t("SETTINGS ▾")
                tip: win.t("Executable, graphics API and the in-game keys")
                onClicked: win.fxDetails = !win.fxDetails
            }
        }
        // ReShade: which .exe, which API
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            visible: win.fxReshade && win.fxDetails
            Text { text: win.t("EXECUTABLE"); Layout.preferredWidth: 92; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Flow {
                Layout.fillWidth: true; spacing: 6
                Repeater {
                    model: (win.fx.reshade || {}).exes || []
                    delegate: Chip {
                        required property var modelData
                        label: modelData.rel + "  ·  " + modelData.arch + "-bit"
                        active: !!win.fxRsGame && win.fxRsGame.exe === modelData.path
                        on: !win.gameBusy
                        tip: win.t("Install ReShade next to this .exe (detected API: ") + modelData.api + ")"
                        onClicked: win.runGame(["fx", "mode", win.selGame, "reshade", modelData.path], win.t("MOVING RESHADE…"))
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            visible: win.fxReshade && !!win.fxRsGame && win.fxDetails
            Text { text: "HOOKS"; Layout.preferredWidth: 92; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Repeater {
                model: [["dxgi", "DXGI · DX10–12"], ["d3d9", "D3D9"], ["opengl32", "OPENGL"]]
                delegate: Chip {
                    required property var modelData
                    label: modelData[1]; active: !!win.fxRsGame && win.fxRsGame.api === modelData[0]
                    on: !win.gameBusy
                    tip: win.t("Only change it if ReShade doesn't show up in game")
                    onClicked: win.runGame(["fx", "mode", win.selGame, "reshade", win.fxRsGame.exe, modelData[0]], win.t("SWITCHING API…"))
                }
            }
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                color: pal.dim; font.family: win.mono; font.pixelSize: 9
                text: "✓ " + (win.fxRsGame ? win.fxRsGame.api : "") + win.t(".dll + d3dcompiler_47 linked in the game folder · OFF removes them")
            }
        }
        // the in-game key (ReShade's menu / vkBasalt on-off), one for all games
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            visible: win.fxDetails
            Text { text: win.t("MENU KEY"); Layout.preferredWidth: 92; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Repeater {
                model: [["Home", "HOME", ""], ["Insert", "INSERT", ""], ["F10", "F10", ""], ["F11", "F11", ""],
                        ["F12", "F12", win.t("Steam takes screenshots with F12 by default")]]
                delegate: Chip {
                    required property var modelData
                    label: modelData[1]; active: (win.fx.key || "Home") === modelData[0]
                    on: !win.gameBusy; tip: modelData[2]
                    onClicked: win.runGame(["fx", "key", modelData[0]], win.t("SETTING KEY…"))
                }
            }
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                color: pal.dim; font.family: win.mono; font.pixelSize: 9
                text: win.fxReshade ? win.t("opens ReShade's menu in game") : win.t("turns the effects on/off in game")
            }
        }
        // ReShade: one key that switches every effect on/off (the mod guides' "END")
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            visible: win.fxReshade && win.fxDetails
            Text { text: win.t("ON/OFF KEY"); Layout.preferredWidth: 92; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Repeater {
                model: [["End", "END", win.t("The key most preset guides suggest")], ["F9", "F9", win.t("Some games quick-load with F9")], ["None", win.t("NONE"), win.t("No key: effects stay on")]]
                delegate: Chip {
                    required property var modelData
                    label: modelData[1]; active: (win.fx.effectsKey || "End") === modelData[0]
                    on: !win.gameBusy; tip: modelData[2]
                    onClicked: win.runGame(["fx", "effectskey", modelData[0]], win.t("SETTING KEY…"))
                }
            }
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                color: pal.dim; font.family: win.mono; font.pixelSize: 9
                text: win.t("switches all effects on/off in game — compare, or drop them in heavy scenes")
            }
        }
        // ReShade's screenshot key: the desktop may keep PrtSc for itself
        RowLayout {
            Layout.fillWidth: true; spacing: 6
            visible: win.fxReshade && win.fxDetails
            Text { text: win.t("SCREENSHOT KEY"); Layout.preferredWidth: 92; color: pal.dim; font.family: win.mono; font.pixelSize: 9; font.letterSpacing: 1 }
            Repeater {
                model: ["PrtSc", "F8", "F10", "F11"]
                delegate: Chip {
                    required property var modelData
                    label: modelData === "PrtSc" ? win.t("PRT SC") : modelData
                    active: (win.fx.shotKey || "PrtSc") === modelData
                    on: !win.gameBusy && modelData !== win.fx.key && modelData !== win.fx.effectsKey
                    tip: modelData === "PrtSc" ? win.t("Hyprland/HyDE and most desktops take PrtSc for their own screenshots: then the game never gets it") : ""
                    onClicked: win.runGame(["fx", "shotkey", modelData], win.t("SETTING KEY…"))
                }
            }
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                color: pal.dim; font.family: win.mono; font.pixelSize: 9
                text: win.t("saves a screenshot with the effects to ") + (win.fx.shotsDir || "~/Pictures/ReShade")
                      + win.t(" · keys apply the next time the game starts")
            }
        }
        // must launch through the wrapper
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            visible: win.fx.wrapped === false && (win.fxReshade || win.fxActive)
            Text {
                Layout.fillWidth: true; wrapMode: Text.WordWrap
                color: pal.amber; font.family: win.mono; font.pixelSize: 10
                text: win.fxUmbral ? win.t("⚠ Umbral 0.10.0 or newer is needed: it asks the deck for shaders and TEMPS before starting the game. Update Umbral.")
                      : win.t("⚠ This game doesn't launch through Gaming Deck yet, so the shaders won't load. ") + (win.fx.steamRunning ? win.t("Close Steam, then press USE IN STEAM.") : win.t("Press USE IN STEAM."))
            }
            MiniBtn {
                visible: !win.fxUmbral
                width: Math.max(120, implicitWidth); height: 28; label: win.t("USE IN STEAM")
                on: !win.gameBusy
                onClicked: win.steamDo(["wrap=on"], win.t("WRAPPING…"))
            }
        }
    }
}
