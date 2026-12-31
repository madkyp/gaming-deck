"""Single subprocess boundary between the Qt views and the Gaming Deck CLI."""

import subprocess

from core import DECK


def run(*args, env=None):
    cmd = subprocess.run(
        [DECK, *args], capture_output=True, text=True, timeout=140, env=env
    )
    if cmd.returncode:
        raise ValueError((cmd.stderr or cmd.stdout or "Error en Gaming Deck")[-900:])
    return cmd.stdout.strip()
