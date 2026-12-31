"""Parse local ReShade effects and presets without invoking the renderer."""

import hashlib
import re

TEMPLATES = {
    "Natural": "Vibrance CAS",
    "Realistic": "Clarity Curves CAS",
    "Cinematic": "FilmicPass Bloom Vignette",
    "Dark Fantasy": "Curves Tonemap Vignette",
    "Vibrant": "Vibrance Colourfulness",
    "OLED": "Levels Curves",
    "Vanilla+": "SMAA CAS",
    "Performance": "CAS",
    "Retro CRT": "CRT_Lottes",
}
GROUPS = {
    "Nitidez": "sharp|^cas[.]|clarity",
    "Color": "lut|color|colour|vibrance|lightroom|tone|curves|levels",
    "Luz": "bloom|ambient|glow",
    "Profundidad": "depth|mxao|dof|ssao|rtgi",
    "Cine": "vignette|grain|letterbox|crt",
    "Antialiasing": "smaa|fxaa|cmaa",
}


def category(name):
    return next((k for k, v in GROUPS.items() if re.search(v, name, re.I)), "Otros")


def text(f):
    return f.read_text(encoding="utf-8-sig", errors="replace") if f.is_file() else ""


def digest(f):
    return hashlib.sha256(f.read_bytes()).hexdigest()


def effects(data):
    m = re.search(r"^Techniques=(.*)", data, re.M)
    return (
        list(dict.fromkeys(x.strip() for x in m[1].split(",") if x.strip()))
        if m
        else []
    )


def ordered(data, items):
    for k in ("Techniques", "TechniqueSorting"):
        v = k + "=" + ",".join(items)
        data = (
            re.sub("^" + k + "=.*", lambda m: v, data, flags=re.M)
            if re.search("^" + k + "=", data, re.M)
            else v + "\n" + data
        )
    return data


def uniforms(source):
    source = re.sub(r"/\*.*?\*/|//[^\n]*", "", source, flags=re.S)
    for m in re.finditer(
        r"\buniform\s+(bool|int|uint|float)([234]?)\s+(\w+)\s*(?:<(.*?)>\s*)?=\s*([^;]+);",
        source,
        re.S,
    ):
        kind, n, name, attrs, default = m.groups()
        meta = dict(re.findall(r'(ui_\w+)\s*=\s*("[^"]*"|[^;]+);', attrs or ""))
        meta = {k: v.strip().strip('"') for k, v in meta.items()}
        default = (
            re.sub(r"^(?:float|int|uint)[234]\s*\((.*)\)$", r"\1", default.strip())
            .replace("true", "1")
            .replace("false", "0")
        )
        try:
            values = [float(x.strip().rstrip("fF")) for x in default.split(",")]
        except ValueError:
            continue
        if n and len(values) == 1:
            values *= int(n)
        if len(values) != int(n or 1):
            continue
        yield name, kind, values, meta
