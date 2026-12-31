"""Optional local file-conflict summary for the packaged Crisol integration."""

import json
import sys


def summary(key):
    sys.path.insert(0, "/usr/lib/crisol")
    from crisol import games, manager

    scan = games.scan_steam if key.startswith("steam:") else games.scan_umbral
    game = next(g for g in scan() if g.key == key)
    plan = manager.context(game).plan(with_internal=False)
    return sum(not c.chosen for c in plan.conflicts)


if __name__ == "__main__":
    print(json.dumps(summary(sys.argv[1])))
