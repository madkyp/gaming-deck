"""Recognize an already deployed Git checkout without trusting HEAD alone."""

import hashlib
import os
import subprocess
import sys
from pathlib import Path


def installed_path(name, home):
    if (
        name in ("bin/gaming-deck", "bin/gaming-deck-web")
        or (name.startswith("bin/decklib/") and name.endswith(".sh"))
        or (name.startswith("bin/deckstudio/") and name.endswith(".py"))
    ):
        return home / ".local" / name
    if name.startswith("quickshell/"):
        component = name.split("/", 1)[1]
        folder = home / ".config/quickshell/gaming-deck"
        if component in ("panel.qml", "overlay.qml"):
            return folder.with_name("gaming-deck-" + component[:-4]) / "shell.qml"
        return folder / component
    if name == "icons/gaming-deck.svg":
        return home / ".local/share/icons/hicolor/scalable/apps/gaming-deck.svg"
    if name == "gaming-deck.desktop":
        return home / ".local/share/applications/gaming-deck.desktop"
    return None


def matches(src, head):
    home = Path.home()
    tree = subprocess.check_output(
        [
            "git",
            "-C",
            src,
            "ls-tree",
            "-r",
            head,
            "--",
            "bin",
            "quickshell",
            "icons",
            "gaming-deck.desktop",
        ]
    )
    seen = set()
    for line in tree.decode().splitlines():
        meta, name = line.split("\t", 1)
        dest = installed_path(name, home)
        if dest is None:
            continue
        data = dest.read_bytes()
        if name == "gaming-deck.desktop":
            data = data.replace(
                f'Exec="{home}/.local/bin/gaming-deck" ui'.encode(),
                b"Exec=gaming-deck ui",
            )
        if meta.startswith("100755") and not os.access(dest, os.X_OK):
            return False
        blob = b"blob %d\0" % len(data) + data
        if hashlib.sha1(blob).hexdigest() != meta.split()[-1]:
            return False
        seen.add(name)
    return {"bin/gaming-deck", "quickshell/shell.qml", "gaming-deck.desktop"} <= seen


if __name__ == "__main__":
    sys.exit(0 if matches(*sys.argv[1:]) else 1)
