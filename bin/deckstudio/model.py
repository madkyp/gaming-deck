"""Preset editing, library inspection and named launch profiles."""

import hashlib
import json
import os
import re
import shlex
import shutil
import tempfile
import time
from pathlib import Path

from backend import run
from core import LIB, G, folder, ini, lock, read, rollback, write
from metrics import session_stats
from shaders import TEMPLATES, category, digest, effects, ordered, text


class Game:
    def __init__(self, key):
        self.key = key
        self.d = folder(key)
        self.library = {
            f.name.lower(): f
            for f in (LIB / "Shaders").rglob("*")
            if f.is_file() and f.suffix.lower() in (".fx", ".fxh")
        }
        for name, path in read(self.d / "pins.json", {}).get("Shaders", {}).items():
            if Path(path).is_file():
                self.library[name.lower()] = Path(path)
        self.tech = {}
        for name, f in self.library.items():
            if name.endswith(".fx"):
                src = re.sub(r"/\*.*?\*/|//[^\n]*", "", text(f), flags=re.S)
                self.tech[name] = list(
                    dict.fromkeys(
                        t + "@" + f.name
                        for t in re.findall(
                            r"\btechnique(?:10|11)?\s+([\w:]+)\s*(?=[<{])", src
                        )
                    )
                )
        self.saved = self.d / "studio"
        self.bench = G / "bench" / key.replace(":", "_")
        self.refresh()

    def session_stats(self):
        return session_stats(self.bench)

    def refresh(self):
        self.state = read(self.d / "reshade.json", {})
        self.active = self.d / ("ReShadePreset.ini" if self.state else "preset.ini")
        self.profile = json.loads(run("gprofile", "get", self.key))
        self.report = read(self.d / "report.json", {})
        self.original = text(self.active)

    def template(self, name):
        items = []
        for fx in TEMPLATES[name].split():
            options = self.tech.get(fx.lower() + ".fx", [])
            if not options:
                raise ValueError("Falta la técnica de " + fx + ".fx")
            items.append(options[0])
        return ordered("", items)

    def issues(self, data):
        issues = []
        files = [x.partition("@")[2].lower() for x in effects(data)]
        if len([x for x in files if category(x) == "Nitidez"]) > 1:
            issues.append(
                "Varios filtros de nitidez. Compara también con el escalado del juego."
            )
        if any(category(x) == "Profundidad" for x in files):
            issues.append("Comprueba el búfer de profundidad con DisplayDepth.")
        if (
            any("bloom" in x for x in files)
            and any(category(x) == "Nitidez" for x in files)
            and category(files[-1]) == "Luz"
        ):
            issues.append("Prueba la nitidez después del bloom.")
        if any("hdr" in x or "sdr" in x for x in files):
            issues.append(
                "Verifica el espacio de color SDR/HDR del juego y del monitor."
            )
        textures = {
            p.name.lower() for p in (LIB / "Textures").rglob("*") if p.is_file()
        }
        for name in files:
            if not name:
                continue
            if name not in self.library:
                issues.append("Falta " + name)
                continue
            src = text(self.library[name])
            for header in re.findall(r'^\s*#\s*include\s*["<]([^">]+)', src, re.M):
                if re.split(r"[/\\]", header)[-1].lower() not in self.library:
                    issues.append("Revisar include " + header + " · " + name)
            for tex in re.findall(
                r'\bsource\s*=\s*"([^"]+\.(?:png|dds|jpg|bmp|tga))"', src, re.I
            ):
                if re.split(r"[/\\]", tex)[-1].lower() not in textures:
                    issues.append("Revisar textura " + tex + " · " + name)
        return list(dict.fromkeys(issues))

    def save(self, name, data, launch=None, mods="", author="", hashes=None):
        if not name.strip():
            raise ValueError("Escribe un nombre.")
        ident = hashlib.sha256((name + str(time.time_ns())).encode()).hexdigest()[:20]
        if not launch and not effects(data):
            raise ValueError("Selecciona al menos una técnica.")
        deps = (
            hashes
            if hashes is not None
            else {
                x: digest(self.library[x])
                for x in {i.partition("@")[2].lower() for i in effects(data)}
                if x in self.library
            }
        )
        file = self.saved / (ident + ".json")
        write(
            file,
            dict(
                name=name,
                ini=data,
                launch=launch,
                mods=mods,
                author=author,
                hashes=deps,
                created=int(time.time()),
            ),
        )
        return file

    def entries(self):
        for f in self.saved.glob("*.json"):
            yield f, read(f)
        for f in self.d.glob("looks/*/look.json"):
            yield f, {**read(f), "ini": text(f.with_name("preset.ini"))}
        for f in (self.d / "revisions").glob("*.ini"):
            yield f, dict(name=f.stem, ini=text(f))

    def launch_args(self, profile):
        args = []
        for k in (
            "args",
            "prefix",
            "env",
            "nice",
            "gamemode",
            "mangohud",
            "overlay",
            "ionice",
            "metrics",
            "pauseFx",
        ):
            if k not in profile:
                continue
            v = profile[k]
            if k == "env":
                v = " ".join(k + "=" + v for k, v in v.items())
            if type(v) == bool:
                v = str(v).lower()
            args.append(k + "=" + str(v))
        return args

    def check_closed(self):
        if self.key in run("studio-running").splitlines():
            raise ValueError("Cierra el juego antes de aplicar cambios.")
        if read(self.d / "reshade.json", {}) != self.state:
            raise ValueError("Ha cambiado el motor de FX. Recarga antes de aplicar.")
        if text(self.active) != self.original:
            raise ValueError(
                "El preset cambió fuera del editor. Recarga antes de aplicar."
            )

    def apply(self, data, name, launch=None, mods=""):
        self.check_closed()
        if data and not self.state and self.profile.get("fxMode") == "reshade":
            raise ValueError("Activa ReShade en la pestaña FX primero.")
        if data and not effects(data):
            raise ValueError("Selecciona al menos una técnica.")
        if launch:
            for k in ("args", "prefix"):
                shlex.split(launch.get(k, ""))
        if mods:
            info = json.loads(run("mods", self.key))
            if mods not in info.get("profiles", []):
                raise ValueError("Perfil de Crisol no disponible")
            run("studio-backup", self.key)
        paths = [
            self.d / f
            for f in (
                "ReShadePreset.ini",
                "preset.ini",
                "preset.orig.ini",
                "disabled.json",
                "vkBasalt.conf",
                "report.json",
                "studio-mods.json",
            )
        ]
        with lock(self.d / "studio.lock"), rollback(paths):
            self.check_closed()
            before = read(G / "profiles.json", {}).get(self.key)
            try:
                if data:
                    with tempfile.TemporaryDirectory() as td:
                        tmp = Path(td) / "studio.ini"
                        tmp.write_text(data)
                        run(
                            "fx",
                            "set",
                            self.key,
                            "file:" + str(tmp),
                            env={
                                **os.environ,
                                "FX_IMPORT_NAME": name,
                                "GAMING_DECK_STUDIO_STAGE": "1",
                            },
                        )
                if launch:
                    run("gprofile", "set", self.key, *self.launch_args(launch))
                if mods:
                    run("mapply", self.key, mods)
                    write(self.d / "studio-mods.json", dict(profile=mods))
                if data:
                    run("studio-finish", self.key)
            except Exception as original_error:
                recovery_error = None
                if mods and info.get("profile") and info["profile"] != mods:
                    try:
                        if json.loads(run("mods", self.key)).get("profile") == mods:
                            run("mapply", self.key, info["profile"])
                    except Exception as exc:
                        recovery_error = exc
                with lock(G / "profiles.json.lock"):
                    allp = read(G / "profiles.json", {})
                    if before is None:
                        allp.pop(self.key, None)
                    else:
                        allp[self.key] = before
                    write(G / "profiles.json", allp)
                if recovery_error:
                    raise ValueError(
                        f"{original_error} · Comprueba Crisol, no se pudo restaurar el perfil: {recovery_error}"
                    ) from original_error
                raise
        self.refresh()

    def pin(self, kind, name, selected):
        self.check_closed()
        if not self.state:
            raise ValueError("Solo ReShade.")
        cfg = Path(self.state["dir"]) / "ReShade.ini"
        pins = read(self.d / "pins.json", {})
        current = pins.setdefault(kind, {})
        if selected:
            current[name] = str(selected)
        else:
            current.pop(name, None)
        root = LIB / kind
        target = (
            self.d / ("local-" + kind + "-" + str(time.time_ns())) if current else root
        )
        if current:
            for p in root.rglob("*"):
                if not p.is_file():
                    continue
                dest = target / p.relative_to(root)
                dest.parent.mkdir(parents=True, exist_ok=True)
                src = Path(current.get(p.name, p))
                if not src.is_file():
                    raise ValueError(str(src))
                dest.symlink_to(src)
        field = "EffectSearchPaths" if kind == "Shaders" else "TextureSearchPaths"
        with rollback([cfg, self.d / "pins.json"]):
            write(self.d / "pins.json", pins)
            write(
                cfg,
                ini(
                    text(cfg),
                    "GENERAL",
                    field,
                    "Z:" + str(target).replace("/", "\\") + r"\**",
                ).encode(),
            )
        for old in self.d.glob("local-" + kind + "-*"):
            if old != target and old.is_dir() and not old.is_symlink():
                shutil.rmtree(old)
