"""Load every Quickshell page in an isolated runtime with a local fake CLI."""

import os
import shutil
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    home = Path(tmp)
    qml = home / "ui"
    shutil.copytree(root / "quickshell", qml)
    icons = home / ".local/share/icons/hicolor/scalable/apps"
    icons.mkdir(parents=True)
    shutil.copy(root / "icons/gaming-deck.svg", icons)
    fake = home / "fixture"
    fake.write_text("""#!/bin/bash
case "$1" in
games) echo '[{"source":"steam","key":"steam:42","id":"42","name":"Example","wrapped":true,"launch":"","compat":""},{"source":"umbral","key":"umbral:demo","name":"Demo","id":"demo","wrapped":false,"launch":"","compat":""}]' ;;
sessions) echo '[{"key":"steam:42","duration":1800,"start":100}]' ;;
library-badges) echo '{"steam:42":{"fx":true,"mods":1,"applied":true}}' ;;
gplay) echo "$2" >> "$HOME/played" ;;
hub) echo '{"stats":[],"saved":[{"name":"Normal","id":"1","launch":true,"fx":true}],"shots":[],"prefs":{},"history":[]}' ;;
mods) if [ "$2" = steam:42 ]; then
        echo '{"layout":"unreal","profile":"Normal","mods":0,"enabled":0,"applied":true}'
      else
        echo '{"layout":"loose","profile":"Normal","profiles":["Normal","Modded"],"mods":2,"enabled":2,"applied":true}'
      fi ;;
mlist) echo '[{"name":"Sample","version":"1","enabled":true}]' ;;
gprofile) echo '{"args":"-windowed","env":{"FOO":"a"},"prefix":"","gamemode":true}' ;;
bench) echo '{"A":{"label":"Left"},"B":{"label":"Right"},"results":{"A":null,"B":null}}' ;;
fx) if [[ $2 == status ]]; then echo '{"route":{"ok":true},"recommended":"reshade","reshade":{"ready":true,"version":"test"},"current":{"name":"Sample","effects":[]}}'; else echo '[]'; fi ;;
compattools|cleanscan|ovgames|gtips|protondb) echo '[]' ;;
uilang) echo es ;;
studio) echo "$2" >> "$HOME/opened" ;;
*) echo '{}' ;;
esac
""")
    fake.chmod(0o700)
    main = qml / "shell.qml"
    main.write_text(
        main.read_text().replace(
            "id: win\n",
            """id: win
        Timer {
            property int step: 0
            property int viewStep: 0
            interval: 180; repeat: true; running: true
            onTriggered: {
                if (win.games.length < 2) return
                if (step === 0 && !visual.favorite("steam:42")) {
                    visual.toggle("steam:42")
                    library.mode = 2
                    visual.compact = true
                    visual.motion = false
                    return
                }
                if (step === 0 && library.mode === 2) {
                    if (library.count !== 1) {console.error("favorite count");Qt.quit();return}
                    library.mode = 1
                    return
                }
                if (step === 0 && library.mode === 1) {
                    if (library.count !== 1 || !visual.badges["steam:42"].fx) {console.error("recent count");Qt.quit();return}
                    library.mode = 0
                    visual.play(win.games[0])
                    return
                }
                var part = step % 12
                if (part === 0) { win.selectGame(win.games[Math.floor(step/12)]); win.gameView = "game" }
                else if (part === 1) {
                    if (viewStep < 8) { details.section=viewStep++; return }
                    viewStep=0
                    if (win.deploymentWithoutList !== (win.selGame === "steam:42")) {console.error("deployment mismatch"); Qt.quit();return}
                    if (details.argsText !== "-windowed" || !win.mods.applied) { console.error("profile not loaded"); Qt.quit(); return }
                    win.studio()
                } else if (part < 11) win.gameView = win.sections[part-2][0]
                else {
                    if (benchmark.variantA.label !== "Left" || !effectsPage.query) { console.error("FX or BENCH missing"); Qt.quit(); return }
                    if (step === 23) { console.log("views verified"); Qt.quit() }
                }
                step++
            }
        }
""",
            1,
        )
    )
    env = dict(
        os.environ,
        HOME=tmp,
        XDG_RUNTIME_DIR=tmp,
        XDG_CONFIG_HOME=tmp + "/.config",
        XDG_CACHE_HOME=tmp + "/.cache",
        XDG_DATA_HOME=tmp + "/.local/share",
        QT_QPA_PLATFORM="offscreen",
        QT_QUICK_BACKEND="software",
        GAMING_DECK_BIN=str(fake),
        GAMING_DECK_VIEW="library",
    )
    result = subprocess.run(
        ["qs", "-p", str(qml)], capture_output=True, env=env, text=True, timeout=18
    )
    logs = result.stdout + result.stderr
    if (
        result.returncode
        or "views verified" not in logs
        or any(
            e in logs
            for e in [
                "ReferenceError",
                "TypeError",
                "Unable to assign",
                "Binding loop",
                "Failed to load",
                "is not a function",
            ]
        )
    ):
        raise SystemExit(logs)
    assert (home / "played").read_text().splitlines() == ["steam:42"]
    assert (home / "opened").read_text().splitlines() == ["steam:42", "umbral:demo"]
    print("All pages loaded, both Studio launch requests verified.")
