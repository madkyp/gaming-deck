"""Local FX state. All operations use the same XDG tree as gaming-deck."""

import contextlib
import fcntl
import hashlib
import json
import os
import re
import shlex
import shutil
import sys
import tempfile
import time
from pathlib import Path

ROOT = (
    Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    / "gaming-deck"
)
G = ROOT / "gaming"
LIB = ROOT / "reshade"
BIN = LIB / "bin"
DECK = Path(__file__).resolve().parents[1] / "gaming-deck"


def read(p, default=None):
    return json.loads(p.read_bytes()) if p.is_file() else default


def write(p, data):
    p.parent.mkdir(parents=True, exist_ok=True)
    if not isinstance(data, bytes):
        data = (json.dumps(data, ensure_ascii=False, indent=2) + "\n").encode()
    with tempfile.NamedTemporaryFile(dir=p.parent, delete=False) as t:
        temp = Path(t.name)
        try:
            t.write(data)
            t.flush()
            if p.is_file():
                shutil.copymode(p, temp)
            temp.replace(p)
        finally:
            temp.unlink(missing_ok=True)


@contextlib.contextmanager
def lock(p):
    p.parent.mkdir(parents=True, exist_ok=True)
    with p.open("a") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        yield


def folder(key):
    if not re.fullmatch(r"[a-z]+:[\w.:-]+", key):
        raise ValueError("ID inválido")
    return G / "fx" / key.replace(":", "_")


def revision(d, reason):
    f = d / "ReShadePreset.ini" if (d / "reshade.json").exists() else d / "preset.ini"
    if not f.is_file():
        return
    data = f.read_bytes()
    stamp = time.strftime("%Y%m%d-%H%M%S") + "-" + str(time.time_ns())[-9:]
    hist = d / "revisions"
    last = max(hist.glob("*.ini"), default=None)
    if last and last.read_bytes() == data:
        return
    write(hist / (stamp + "-" + reason + ".ini"), data)


def ini(data, section, field, value):
    if data and not data.endswith("\n"):
        data += "\n"
    lines = data.splitlines(keepends=True)
    start = next(
        (i + 1 for i, l in enumerate(lines) if l.strip() == f"[{section}]"), None
    )
    if start is None:
        return data.rstrip() + "\n[" + section + "]\n" + field + "=" + value + "\n"
    end = next(
        (i for i in range(start, len(lines)) if lines[i].startswith("[")), len(lines)
    )
    pos = next(
        (i for i in range(start, end) if lines[i].partition("=")[0].strip() == field),
        end,
    )
    lines[pos : pos + (pos < end)] = [field + "=" + value + "\n"]
    return "".join(lines)


def ours(p):
    return p.is_symlink() and Path(os.readlink(p)).is_relative_to(BIN)


@contextlib.contextmanager
def rollback(paths):
    old = {}
    for p in paths:
        if p.is_symlink():
            old[p] = Path(os.readlink(p))
        elif p.is_file():
            old[p] = p.read_bytes()
        elif p.exists():
            raise ValueError(str(p))
        else:
            old[p] = None
    try:
        yield
    except BaseException:
        for p, data in old.items():
            if isinstance(data, Path):
                p.unlink(missing_ok=True)
                p.symlink_to(data)
            elif data is None:
                p.unlink(missing_ok=True)
            else:
                write(p, data)
        raise


def reshade(key, exe="", api="", arch="", shots="", *keys):
    d = folder(key)
    state = d / "reshade.json"
    backup = d / "original-ReShade.ini"
    preset = d / "ReShadePreset.ini"
    profiles = G / "profiles.json"
    with lock(G / "profiles.json.lock"):
        old = read(state, {})
        records = read(profiles, {})
        paths = {state, backup, preset, profiles}
        if old:
            prev = Path(old["dir"])
            if old["api"] not in ("dxgi", "d3d9", "opengl32"):
                raise ValueError("API")
            links = [prev / (old["api"] + ".dll"), prev / "d3dcompiler_47.dll"]
            paths.update(p for p in links if ours(p))
            paths.add(prev / "ReShade.ini")
        if exe:
            dest = Path(exe).parent
            dll = dest / (api + ".dll")
            comp = dest / "d3dcompiler_47.dll"
            source = BIN / "current" / ("ReShade" + arch + ".dll")
            compiler = BIN / ("d3dcompiler_47.dll." + arch)
            if not source.is_file() or not compiler.is_file():
                raise ValueError("DLL incompleta")
            if os.path.lexists(dll) and not ours(dll):
                print(
                    "the game already has its own " + dll.name + ": not replacing it",
                    file=sys.stderr,
                )
                return 3
            managed = not os.path.lexists(comp) or ours(comp)
            paths.update([dll, dest / "ReShade.ini"])
            if managed:
                paths.add(comp)
            Path(shots).mkdir(parents=True, exist_ok=True)
        # A repair in the same folder must retain the user's live settings.
        # Keep the original backup distinct for a later uninstall.
        same_dir = bool(old and exe and prev == dest)
        revision(d, "motor")
        with rollback(paths):
            if old:
                for p in links:
                    if ours(p):
                        p.unlink()
                cfg = prev / "ReShade.ini"
                if not same_dir:
                    if old.get("iniCreated"):
                        cfg.unlink(missing_ok=True)
                    elif backup.exists():
                        write(cfg, backup.read_bytes())
                    backup.unlink(missing_ok=True)
                state.unlink()
            if exe:
                cfg = dest / "ReShade.ini"
                if cfg.is_symlink():
                    raise ValueError("ReShade.ini es un enlace externo")
                created = old.get("iniCreated", False) if same_dir else not cfg.exists()
                if not same_dir and not created:
                    write(backup, cfg.read_bytes())
                data = (
                    "[GENERAL]\n[INPUT]\n[OVERLAY]\nTutorialProgress=4\n"
                    if not cfg.exists()
                    else cfg.read_bytes().decode("utf-8-sig")
                )

                def win(p):
                    return "Z:" + str(p).replace("/", "\\")

                for k, v in zip(("KeyOverlay", "KeyEffects", "KeyScreenshot"), keys):
                    data = ini(data, "INPUT", k, v + ",0,0,0")

                def search(kind):
                    local = max(d.glob("local-" + kind + "-*"), default=None)
                    return (
                        win(
                            local
                            if local and read(d / "pins.json", {}).get(kind)
                            else LIB / kind
                        )
                        + r"\**"
                    )

                for k, v in dict(
                    EffectSearchPaths=search("Shaders"),
                    TextureSearchPaths=search("Textures"),
                    PresetPath=win(preset),
                    IntermediateCachePath=r"C:\users\steamuser\Temp",
                    SkipLoadingDisabledEffects="1",
                ).items():
                    data = ini(data, "GENERAL", k, v)
                write(cfg, ini(data, "SCREENSHOT", "SavePath", win(shots)).encode())
                if not preset.exists():
                    write(preset, b"Techniques=\nTechniqueSorting=\n")
                for p, target in [(dll, source)] + (
                    [(comp, compiler)] if managed else []
                ):
                    if ours(p):
                        p.unlink()
                    p.symlink_to(target)
                    if not p.samefile(target):
                        raise ValueError(str(p))
                write(
                    state,
                    dict(
                        key=key,
                        dir=str(dest),
                        exe=exe,
                        arch=int(arch),
                        api=api,
                        iniCreated=created,
                        d3dcompiler=managed,
                        version=source.resolve().parent.name,
                    ),
                )
            if exe or api != "keep":
                records.setdefault(key, {}).update(
                    fx=bool(exe), fxMode="reshade" if exe else "vkbasalt"
                )
                write(profiles, records)
    return 0


def variant(file, kind):
    data = file.read_bytes()
    h = hashlib.sha256(data).hexdigest()
    dest = LIB / "versions" / kind / file.name / h / file.name
    if not dest.exists():
        write(dest, data)


if __name__ == "__main__":
    op, *args = sys.argv[1:]
    try:
        if op == "split":
            for item in shlex.split(args[0]):
                sys.stdout.buffer.write(os.fsencode(item) + b"\0")
        elif op == "reshade":
            sys.exit(reshade(*args))
        elif op == "revision":
            revision(folder(args[0]), args[1])
        elif op == "variant":
            for p in args[1:]:
                variant(Path(p), args[0])
    except (ValueError, OSError, KeyError) as e:
        print(e, file=sys.stderr)
        sys.exit(4)
