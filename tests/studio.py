"""Integration checks with a temporary library and no real game launches."""

import concurrent.futures
import json
import os
import sys
import tempfile
import unittest
import time
from pathlib import Path
from unittest.mock import patch

tmp = tempfile.TemporaryDirectory()
os.environ.update(
    HOME=tmp.name,
    XDG_DATA_HOME=tmp.name + "/data",
    XDG_CACHE_HOME=tmp.name + "/cache",
    XDG_CONFIG_HOME=tmp.name + "/config",
    QT_QPA_PLATFORM="offscreen",
    GAMING_DECK_CRISOL=tmp.name + "/no-crisol",
    GAMING_DECK_STEAM_RUNNING="1",
    GAMING_DECK_UMBRAL_RUNNING=tmp.name + "/running.json",
    GAMING_DECK_STEAM_ROOT=tmp.name + "/steam",
)
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "bin/deckstudio"))
from app import Studio, W
from backend import run
from core import BIN, LIB, G, ini, read, reshade, rollback, write
from model import Game
from shaders import effects, ordered, uniforms

app = W.QApplication([])
source = b"uniform float Strength < ui_min = 0.0; ui_max = 1.0; > = 0.5;\ntechnique CAS { pass {} }"
write(LIB / "Shaders/CAS.fx", source)
for name in ["ReShade64.dll", "ReShade32.dll"]:
    write(BIN / "current" / name, b"dll")
for arch in ["32", "64"]:
    write(BIN / ("d3dcompiler_47.dll." + arch), b"dll")


def activate(key):
    exe = Path(tmp.name) / key / "game.exe"
    write(exe, b"game")
    reshade(key, str(exe), "dxgi", "64", tmp.name, "36", "35", "119")
    return Game(key)


class Tests(unittest.TestCase):
    def test_ui(self):
        g = activate("umbral:ui")
        w = Studio(g.key, "Studio fixture")
        w.show()
        for i in range(w.tabs.count()):
            w.tabs.setCurrentIndex(i)
            app.processEvents()
            self.assertFalse(w.grab().isNull())
        w.avail.setCurrentRow(0)
        w.add_fx()
        self.assertEqual(effects(w.data), ["CAS@CAS.fx"])
        w.edit("CAS.fx", "Strength", "0.25")
        self.assertIn("Strength=0.25", w.data)
        w.remove()
        self.assertFalse(effects(w.data))
        w.dirty = False
        w.close()

    def test_args(self):
        run(
            "gprofile",
            "set",
            "umbral:test",
            'args=-profile "name one"',
            "env=VAR=123",
            "mangohud=true",
        )
        hook = json.loads(run("hook", "umbral:test"))
        self.assertEqual(hook["version"], 2)
        self.assertEqual(hook["launch"]["args"], '-profile "name one"')
        self.assertEqual(hook["env"]["VAR"], "123")
        with self.assertRaises(ValueError):
            run("gprofile", "set", "umbral:test", 'args="unclosed')

    def test_concurrent(self):
        with concurrent.futures.ThreadPoolExecutor(5) as pool:
            list(
                pool.map(
                    lambda i: run("gprofile", "set", f"steam:{i}", "args=ok"), range(12)
                )
            )
        self.assertTrue(
            all(
                read(G / "profiles.json")[f"steam:{i}"]["args"] == "ok"
                for i in range(12)
            )
        )

    def test_editor(self):
        self.assertEqual(list(uniforms(source.decode()))[0][2], [0.5])
        data = ordered("[X.fx]\na=0", ["B@B.fx", "A@A.fx"])
        self.assertIn("a=1", ini(data, "X.fx", "a", "1"))
        self.assertEqual(effects(data), ["B@B.fx", "A@A.fx"])

    def test_revision(self):
        g = activate("umbral:revision")
        preset = g.template("Performance")
        g.apply(preset, "Studio", {"args": '-flag "a b"'})
        self.assertEqual(g.original, preset)
        self.assertTrue(list((g.d / "revisions").glob("*.ini")))
        self.assertEqual(g.profile["args"], '-flag "a b"')
        g.active.write_text("Techniques=edited\n")
        with self.assertRaises(ValueError):
            g.apply(preset, "Invalid")

    def test_rollback(self):
        g = activate("steam:902")
        prev = g.active.read_bytes()
        with self.assertRaises(ValueError), rollback([g.active]):
            write(g.active, b"new")
            raise ValueError("simulated failure")
        self.assertEqual(g.active.read_bytes(), prev)
        with patch("pathlib.Path.symlink_to", side_effect=[None, OSError("failure")]):
            with self.assertRaises((ValueError, OSError)):
                reshade(
                    "steam:903",
                    g.state["exe"],
                    "d3d9",
                    "64",
                    tmp.name,
                    "36",
                    "35",
                    "119",
                )

    def test_pin(self):
        g = activate("umbral:pin")
        version = LIB / "versions/Shaders/CAS.fx/hash/CAS.fx"
        write(version, b"other")
        g.pin("Shaders", "CAS.fx", version)
        self.assertEqual(
            next(g.d.glob("local-Shaders-*/CAS.fx")).read_bytes(), b"other"
        )
        self.assertEqual((LIB / "Shaders/CAS.fx").read_bytes(), source)
        g.pin("Shaders", "CAS.fx", None)
        self.assertFalse(list(g.d.glob("local-Shaders-*")))

    def test_archive(self):
        g = Game("umbral:bench")
        csv = (
            b"driver\nexample\nframetime,cpu_load,gpu_load,gpu_temp,cpu_temp,gpu_power,vram\n"
            + b"10,12,52,60,55,120,4\n" * 20
        )
        write(g.bench / "A/test.csv", csv)
        write(g.bench / "sessions/1/test.csv", csv)
        run("bench", "clear", g.key)
        summary = read(next((g.bench / "history").glob("*.json")))
        self.assertEqual(summary["results"]["A"]["avgFps"], 100)
        self.assertEqual(next(g.session_stats())["power"], 120)

    def test_paused(self):
        g = activate("umbral:paused")
        run("gprofile", "set", g.key, "pauseFx=true")
        self.assertNotIn("WINEDLLOVERRIDES", json.loads(run("hook", g.key))["env"])
        run("gprofile", "set", g.key, "pauseFx=false")
        self.assertIn("WINEDLLOVERRIDES", json.loads(run("hook", g.key))["env"])

    def test_metrics(self):
        run("gprofile", "set", "umbral:metrics", "metrics=true")
        if __import__("shutil").which("mangohud"):
            self.assertIn(
                "log_interval=100",
                json.loads(run("hook", "umbral:metrics"))["launch"]["benchmark"],
            )

    def test_combined_rollback(self):
        g = activate("umbral:mods")
        original = g.original

        def fake(*args, **kwargs):
            if args[0] == "mods":
                return '{"profiles":["test"],"profile":"default"}'
            if args[0] == "studio-backup":
                return "true"
            if args[0] == "mapply":
                raise ValueError("mock error")
            return run(*args, **kwargs)

        with patch("model.run", fake), self.assertRaisesRegex(ValueError, "mock error"):
            g.apply(g.template("Performance"), "test", {"args": "-test"}, "test")
        g.refresh()
        self.assertEqual(g.original, original)
        self.assertEqual(g.profile["args"], "")

    def test_gallery_transfer_and_comparison(self):
        from PySide6.QtGui import QImage

        g = activate("umbral:gallery")
        w = Studio(g.key, "Collection")
        preset = g.template("Performance")
        prof = {"args": '-profile "Name One"', "env": {"HUD": "yes"}, "gamemode": False}
        file = g.save("Fixture", preset, prof, "Mod A", "Alice")
        w.fill_gallery()
        w.items.setCurrentRow(1)
        w.favorite()
        w.filter.setCurrentIndex(1)
        self.assertEqual(w.selection()[0], file)
        image = Path(tmp.name) / "shot.png"
        pix = QImage(160, 90, QImage.Format_RGB32)
        pix.fill(0x227788)
        pix.save(str(image))
        with patch.object(
            W.QFileDialog, "getOpenFileName", return_value=(str(image), "")
        ):
            w.attach()
        self.assertTrue(w.shot_for(file).exists())
        self.assertFalse(w.viewer.images[0].isNull())
        dest = Path(tmp.name) / "shared.gdeck"
        with (
            patch.object(
                W.QFileDialog, "getSaveFileName", return_value=(str(dest), "")
            ),
            patch("gallery.ask", return_value=True),
        ):
            w.export()
        obj = read(dest)
        self.assertEqual(obj["mods"], "Mod A")
        self.assertEqual(obj["launch"], prof)
        self.assertTrue(obj["image"])
        obj["hashes"]["cas.fx"] = "a" * 64
        write(dest, obj)
        with (
            patch.object(
                W.QFileDialog, "getOpenFileName", return_value=(str(dest), "")
            ),
            patch("gallery.ask", return_value=True),
        ):
            w.import_file()
        imported = next(f for f in g.saved.glob("*.json") if f != file)
        self.assertEqual(read(imported)["hashes"], obj["hashes"])
        self.assertTrue(w.shot_for(imported).exists())
        self.assertFalse(w.viewer.images[1].isNull())
        w.zoom(175)
        self.assertEqual(w.viewer.zoom, 1.75)
        w.items.setCurrentRow(
            next(i for i, e in enumerate(w.entries) if e[0] == imported)
        )
        w.open_item()
        self.assertEqual(w.args.text(), prof["args"])
        self.assertEqual(w.mod.currentText(), "Mod A")
        with patch("gallery.ask", return_value=True):
            w.delete()
        self.assertFalse(imported.exists())
        self.assertTrue(file.exists())
        w.close()

    def test_preview_keeps_source_and_preset(self):
        from preview import Image, simulate, reference

        if not Image:
            self.skipTest("Pillow optional")
        pix = reference()
        before = pix.toImage()
        preset = "Techniques=Vibrance@Vibrance.fx,Unknown@Other.fx\n[Vibrance.fx]\nVibrance=0.8"
        rendered, used = simulate(pix, preset)
        self.assertEqual(used, ["Vibrance"])
        self.assertEqual(pix.toImage(), before)
        self.assertNotEqual(rendered.toImage(), before)
        self.assertEqual(
            simulate(pix, "")[0].toImage().pixelColor(20, 20), before.pixelColor(20, 20)
        )

    def test_hub_once(self):
        for key in ("umbral:new", "steam:85552"):
            run("gprofile", "set", key, "args=-windowed", "gamemode=false")
            run("hub", key, "capture", "Test")
            ident = json.loads(run("hub", key, "info"))["saved"][0]["id"]
            run("hub", key, "duplicate", ident, "Copy")
            run("hub", key, "rename", ident, "Original")
            run("gprofile", "set", key, "args=-fullscreen")
            profile = json.loads(run("hub", key, "once", ident))
            file = G / "once" / key
            for age, expected in [(0, "-windowed"), (181, "-fullscreen")]:
                write(file, dict(at=time.time()-age, mode="profile", profile=profile))
                if key.startswith("steam:"):
                    result = run("run", "--profile", key, "--", "/bin/echo", "base")
                else:
                    result = json.loads(run("hook", key))["launch"]["args"]
                self.assertIn(expected, result)
                self.assertFalse(file.exists())
                self.assertEqual(json.loads(run("gprofile", "get", key))["args"], "-fullscreen")

    def test_template_and_slider(self):
        g = activate("umbral:editor")
        w = Studio(g.key, "Editor")
        w.templates.setCurrentText("Performance")
        w.template()
        sliders = w.form.widget().findChildren(W.QSlider)
        self.assertEqual(len(sliders), 1)
        sliders[0].setValue(750)
        self.assertIn("Strength=0.75", w.data)
        next(
            btn
            for btn in w.form.widget().findChildren(W.QPushButton)
            if btn.text() == "↺"
        ).click()
        self.assertIn("Strength=0.5", w.data)
        w.chain.addItem("Another@Other.fx")
        w.chain.setCurrentRow(1)
        w.move_effect(-1)
        self.assertEqual(effects(w.data)[0], "Another@Other.fx")
        w.remove()
        self.assertEqual(effects(w.data), ["CAS@CAS.fx"])
        w.dirty = False
        w.close()

    def test_steam_wrapped_arguments_and_fx(self):
        g = activate("steam:500")
        g.apply(
            g.template("Performance"),
            "Test",
            {
                "args": '-profile "A B"',
                "gamemode": False,
                "env": {"WINEDLLOVERRIDES": "winmm=n,b"},
            },
        )
        with patch.dict(
            os.environ, GAMING_DECK_PANEL_QML=tmp.name + "/no-panel", SteamAppId="500"
        ):
            out = run(
                "run",
                "--",
                sys.executable,
                "-c",
                'import os,sys,json;print(json.dumps([os.environ["WINEDLLOVERRIDES"],sys.argv[1:]]))',
            )
        self.assertEqual(
            json.loads(out.splitlines()[-1]),
            ["winmm=n,b;d3dcompiler_47=n;dxgi=n,b", ["-profile", "A B"]],
        )

    def test_umbral_hook_combines_dll_overrides(self):
        g = activate("umbral:combined")
        run("gprofile", "set", g.key, "env=WINEDLLOVERRIDES=winmm=n,b")
        result = json.loads(run("hook", g.key))
        self.assertEqual(
            result["env"]["WINEDLLOVERRIDES"], "winmm=n,b;d3dcompiler_47=n;dxgi=n,b"
        )

    def test_vkbasalt_profile(self):
        g = Game("umbral:vulkan")
        g.apply(g.template("Performance"), "Vulkan")
        hook = json.loads(run("hook", g.key))
        self.assertEqual(hook["env"]["ENABLE_VKBASALT"], "1")
        conf = Path(hook["env"]["VKBASALT_CONFIG_FILE"])
        self.assertIn("CAS.fx", conf.read_text())
        self.assertFalse((g.d / "reshade.json").exists())

    def test_crisol_subprocess_and_rollback(self):
        g = activate("umbral:crisol")
        script = Path(tmp.name) / "fake-crisol"
        script.write_text("""#!/bin/bash
echo "$*" >> "$HOME/crisol-actions"
case "$1" in
--list)
profile=Normal
if [[ -f "$HOME/current" ]]; then profile="$(cat "$HOME/current")"; fi
printf '[{"key":"umbral:crisol","profiles":["Normal","Mod A","Broken"],"profile":"%s","mods":1,"enabled":1}]' "$profile";;
--backup-saves) echo '{"ok":true,"made":true}' ;;
--apply)
[[ "$3" == --profile ]] || exit 2
echo "$4" > "$HOME/current"
if [[ "$4" == Broken ]]; then echo '{"ok":false,"error":"apply failed"}';exit 1;fi
echo '{"ok":true,"placed":3}' ;;
*) exit 2 ;;
esac
""")
        script.chmod(0o700)
        with patch.dict(os.environ, GAMING_DECK_CRISOL=str(script)):
            g.apply(g.template("Performance"), "Good", {"args": "-good"}, "Mod A")
            before = read(g.d / "report.json")
            with self.assertRaisesRegex(ValueError, "apply failed"):
                g.apply(
                    g.template("Performance") + "\n[CAS.fx]\nStrength=0.2",
                    "Bad",
                    {"args": "-bad"},
                    "Broken",
                )
            g.refresh()
            self.assertEqual(g.report, before)
            self.assertEqual(g.profile["args"], "-good")
            self.assertNotIn("Strength=0.2", g.original)
            self.assertEqual((Path(tmp.name) / "current").read_text().strip(), "Mod A")
            self.assertEqual(
                [read(f)["name"] for f in g.d.glob("looks/*/look.json")], ["Good"]
            )
            log = (Path(tmp.name) / "crisol-actions").read_text()
            self.assertLess(log.index("--backup-saves"), log.index("--apply"))

    def test_minimal_once(self):
        g = activate("umbral:minimal")
        import time

        write(G / "minimal" / "umbral_minimal", str(int(time.time())).encode())
        self.assertEqual(json.loads(run("hook", g.key))["env"], {})
        self.assertIn("WINEDLLOVERRIDES", json.loads(run("hook", g.key))["env"])

    def test_launch_profile_without_preset(self):
        g = Game("umbral:no-fx")
        with self.assertRaises(ValueError):
            g.save("Empty", "")
        saved = g.save("Launch", "", {"args": "-flag", "env": {"X": "1"}})
        g.apply("", "Launch", read(saved)["launch"])
        self.assertEqual(json.loads(run("hook", g.key))["launch"]["args"], "-flag")
        self.assertFalse(g.active.exists())

    def test_profile_validation_in_window(self):
        w = Studio("umbral:validation", "Validation")
        w.args.setText('-p "one value"')
        w.env.setText("FOO=yes FOO=no")
        with self.assertRaises(ValueError):
            w.validate()
        w.env.setText("FOO=yes")
        w.validate()
        self.assertIn("'one value'", w.command.toPlainText())
        w.args.setText('"bad')
        with self.assertRaises(ValueError):
            w.validate()
        w.close()

    def test_repair_keeps_live_and_original_ini(self):
        key = "umbral:repair"
        exe = Path(tmp.name) / key / "app.exe"
        write(exe, b"fixture")
        cfg = exe.parent / "ReShade.ini"
        original = b"[GENERAL]\nPreserve=original\n"
        write(cfg, original)
        args = (key, str(exe), "dxgi", "64", tmp.name, "36", "35", "119")
        reshade(*args)
        write(cfg, ini(cfg.read_text(), "GENERAL", "Preserve", "edited").encode())
        (exe.parent / "dxgi.dll").unlink()
        reshade(*args)
        self.assertIn("Preserve=edited", cfg.read_text())
        self.assertTrue((exe.parent / "dxgi.dll").is_file())
        reshade(key)
        self.assertEqual(cfg.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
