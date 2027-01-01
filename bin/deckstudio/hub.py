"""Per-game dashboard data. Changes are explicit, scoped to one game."""

import json
import os
import re
import shlex
import shutil
import sys
import time
from pathlib import Path

from backend import run
from core import G, LIB, folder, lock, read, write
from metrics import session_stats
from shaders import effects, text

FIELDS = "args prefix env nice gamemode mangohud overlay ionice metrics pauseFx".split()


def launch_fields(profile):
    return {"metrics": False, "pauseFx": False, **{k: profile[k] for k in FIELDS if k in profile}}


def checked_launch(profile):
    fields = launch_fields(profile)
    for k in ("args", "prefix"):
        value = fields.get(k, "")
        if not isinstance(value, str) or re.search(r"[\n`$;&|<>]", value):
            raise ValueError("Sintaxis de lanzamiento no válida")
        parts = shlex.split(value)
        if k == "prefix" and parts and not shutil.which(parts[0]):
            raise ValueError("Programa no encontrado")
    env = fields.get("env", {})
    if not isinstance(env, dict) or any(
        not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", key) or not isinstance(v, str)
        for key, v in env.items()
    ):
        raise ValueError("Entorno no válido")
    nice = fields.get("nice", 0)
    if type(nice) is not int or not -10 <= nice <= 0:
        raise ValueError("Prioridad no válida")
    if any(type(fields[k]) is not bool for k in FIELDS[4:] if k in fields):
        raise ValueError("Opción de lanzamiento no válida")
    return fields


def captures(key, d, shots=None):
    paths = [
        shots or Path(run("shotsdir", key)),
        d / "covers",
        d / "screenshots",
        G / "screenshots" / key.replace(":", "_"),
    ]
    if key.startswith("steam:"):
        steam = Path(
            os.environ.get("GAMING_DECK_STEAM_ROOT")
            or Path.home() / ".local/share/Steam"
        )
        paths.extend(
            (steam / "userdata").glob(
                "*/760/remote/" + key.split(":")[1] + "/screenshots"
            )
        )
    pics = {}
    for root in paths:
        if not root.is_absolute() or not root.is_dir():
            continue
        for p in root.iterdir():
            if p.suffix.lower() not in (".png", ".jpg", ".jpeg", ".webp", ".bmp"):
                continue
            try:
                if p.is_file():
                    pics[str(p)] = p.stat().st_mtime
            except OSError:
                continue
    return sorted(pics, key=pics.get, reverse=True)


def entries(d):
    return {
        p.stem: read(p, {})
        for p in sorted(
            (d / "studio").glob("*.json"), key=lambda x: x.stat().st_mtime, reverse=True
        )
    }


def details(key):
    d = folder(key)
    prefs = read(d / "display.json", {})
    shots = captures(key, d)
    state = read(d / "reshade.json", {})
    report = read(d / "report.json", {})
    active = d / ("ReShadePreset.ini" if state else "preset.ini")
    bench = G / "bench" / key.replace(":", "_")
    rows = list(session_stats(bench))[:20]
    if bench.exists():
        rows.extend(
            x
            for x in json.loads(run("bench", "get", key)).get("results", {}).values()
            if x
        )
    for f in [*sorted((bench / "history").glob("*.json"), reverse=True)[:12]]:
        obj = read(f, {})
        rows.extend(
            x
            for x in obj.get("results", obj).values()
            if isinstance(x, dict) and x.get("avgFps")
        )
    rows.sort(key=lambda x: (x.get("used") or {}).get("at") or 0, reverse=True)
    stats = []
    for r in rows[:20]:
        used = r.get("used") or {}
        stats.append(
            {
                **{
                    k: r.get(k)
                    for k in (
                        "avgFps",
                        "low1",
                        "p99ms",
                        "gpuTempMax",
                        "cpuTempMax",
                        "power",
                        "vram",
                    )
                },
                "at": used.get("at"),
                "label": (used.get("fx") or {}).get("name") or used.get("label") or "—",
                "proton": used.get("proton"),
            }
        )
    issues = []
    if state:
        root = Path(state["dir"])
        for name in (state["api"] + ".dll", "ReShade.ini", "d3dcompiler_47.dll"):
            if not (root / name).is_file():
                issues.append("Falta " + name)
        log = root / "ReShade.log"
        if log.exists():
            with log.open("rb") as stream:
                stream.seek(max(0, log.stat().st_size - 524288))
                issues.extend(
                    line.decode(errors="replace").strip()[-180:]
                    for line in stream
                    if b"| ERROR " in line
                )
    versions = sorted(p.name for p in (LIB / "bin").glob("ReShade-*") if p.is_dir())
    saved = [
        dict(
            id=k,
            name=v.get("name", k),
            author=v.get("author", ""),
            mods=v.get("mods", ""),
            launch=bool(v.get("launch")),
            fx=bool(effects(v.get("ini", ""))),
        )
        for k, v in entries(d).items()
    ]
    history = read(d / "launch-history.json", [])
    saves = ""
    if Path("/usr/lib/crisol/crisol/saves.py").exists() and not os.getenv(
        "GAMING_DECK_CRISOL"
    ):
        try:
            sys.path.insert(0, "/usr/lib/crisol")
            from crisol import games, saves as finder

            scan = games.scan_steam if key.startswith("steam:") else games.scan_umbral
            game = next(g for g in scan() if g.key == key)
            found = finder.find(game)
            if found:
                saves = str(finder._roots(game)[found[0].root] / found[0].rel)
        except (
            ImportError,
            AttributeError,
            OSError,
            StopIteration,
            KeyError,
            ValueError,
            TypeError,
        ):
            pass
    if state:
        state["version"] = (LIB / "bin/current").resolve().name
    return dict(
        saves=saves,
        log=str(log) if state and log.is_file() else "",
        prefs=prefs,
        shots=shots,
        stats=stats,
        saved=saved,
        issues=issues[:8],
        history=[x["at"] for x in history],
        last=read(d / "last-ok.json", {}).get("at"),
        runners=read(d / "runners.json", []),
        preset=report.get("name", ""),
        author=report.get("author", ""),
        chain=effects(text(active)),
        version=state.get("version", ""),
        versions=versions,
        scope=bool(shutil.which("gamescope")),
        tools=shutil.which("mangohud") is not None,
    )


def action(key, op, *args):
    d = folder(key)
    if op == "info":
        return details(key)
    if op == "import":
        source = Path(
            run(
                "pickfile",
                "Importar imagen",
                str(Path.home()),
                "Images | *.png *.jpg *.jpeg *.webp",
            )
        )
        from PySide6.QtGui import QImageReader

        if (
            source.is_file()
            and source.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp")
            and QImageReader(str(source)).canRead()
        ):
            write(
                d / "screenshots" / (str(time.time_ns()) + source.suffix),
                source.read_bytes(),
            )
        return
    if op == "record":
        path = d / "launch-history.json"
        with lock(d / "history.lock"):
            items = read(path, [])
            old = launch_fields(json.load(sys.stdin))
            if not items or items[0]["launch"] != old:
                write(path, [dict(at=int(time.time()), launch=old), *items[:19]])
        return
    if op == "success":
        write(
            d / "last-ok.json",
            dict(at=int(time.time()), launch=launch_fields(json.load(sys.stdin))),
        )
        return
    if op == "runner":
        path = d / "runners.json"
        write(path, [args[0], *[x for x in read(path, []) if x != args[0]][:9]])
        return
    if op == "display":
        field, value = args
        path = d / "display.json"
        prefs = read(path, {})
        if field in ("favorite", "hero", "logo", "cover"):
            if (
                value
                and value not in captures(key, d)
                and value not in prefs.get("favorites", [])
            ):
                raise ValueError("Captura no disponible")
            if field == "favorite":
                stars = set(prefs.get("favorites", []))
                stars.symmetric_difference_update([value])
                prefs["favorites"] = sorted(stars)
            elif field == "cover":
                return run("cover", "set", key, value)
            else:
                prefs[field] = value
        elif field == "hidden":
            prefs[field] = [
                x for x in value.split(",") if x in ("2", "3", "4", "5", "6")
            ]
        else:
            raise ValueError(field)
        write(path, prefs)
        return
    from model import Game

    g = Game(key)
    if op == "restore":
        item = (
            read(d / "last-ok.json")
            if args[0] == "last"
            else read(d / "launch-history.json")[int(args[0])]
        )
        g.apply("", "", item["launch"])
        return
    if op == "capture":
        name = args[0].strip()
        profile = launch_fields(g.profile)
        g.save(
            name,
            g.original if effects(g.original) else "",
            profile,
            args[1] if len(args) > 1 else "",
        )
        return
    ident = args[0]
    item = entries(d)[ident]
    file = d / "studio" / (ident + ".json")
    if op in ("rename", "duplicate"):
        name = args[1].strip()
        if not name or len(name) > 96:
            raise ValueError("Nombre no válido")
        if op == "rename":
            write(file, {**item, "name": name})
        else:
            g.save(
                name,
                item["ini"],
                item.get("launch"),
                item.get("mods", ""),
                item.get("author", ""),
                item.get("hashes"),
            )
    elif op == "apply":
        g.apply(item["ini"], item["name"], item.get("launch"), item.get("mods", ""))
    elif op == "look":
        if not effects(item["ini"]):
            raise ValueError("Sin técnicas")
        g.apply(item["ini"], item["name"])
    elif op == "once":
        if not item.get("launch"):
            raise ValueError("Perfil sin lanzamiento")
        return checked_launch(item["launch"])
    else:
        raise ValueError(op)


if __name__ == "__main__":
    try:
        if not re.fullmatch(r"steam:[0-9]+|umbral:[A-Za-z0-9._:-]+", sys.argv[1]):
            raise ValueError("Juego no válido")
        print(json.dumps(action(*sys.argv[1:]), ensure_ascii=False, allow_nan=False))
    except (OSError, ValueError, KeyError, IndexError, TypeError) as e:
        print(str(e), file=sys.stderr)
        sys.exit(4)
