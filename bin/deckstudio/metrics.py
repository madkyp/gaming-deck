"""Read MangoHud session logs, keeping completed summaries on disk."""

import time

from core import read, write


def session_stats(bench):
    import csv

    for d in sorted((bench / "sessions").glob("*"), reverse=True):
        logs = [p for p in d.glob("*.csv") if not p.name.endswith("_summary.csv")]
        if not logs:
            continue
        log = max(logs, key=lambda f: f.stat().st_size)
        cache = d / "summary.json"
        if cache.exists() and cache.stat().st_mtime_ns > log.stat().st_mtime_ns:
            yield read(cache)
            continue
        with log.open(errors="replace") as f:
            hardware = next(csv.DictReader([f.readline(), f.readline()]), {})
            data = list(csv.DictReader(f))

        def metric(k):
            values = []
            for row in data:
                try:
                    values.append(float(row[k]))
                except (ValueError, TypeError, KeyError):
                    pass
            return values

        frames = sorted(t for t in metric("frametime") if 0 < t < 5000)
        if not frames:
            continue

        def fps(times):
            return round(1000 * len(times) / sum(times), 1)

        used = read(d / "used.json", {})
        used["driver"] = hardware.get("driver", hardware.get("gpu_driver", "—"))
        summary = dict(
            used=used,
            frames=len(frames),
            avgFps=fps(frames),
            p99ms=round(frames[int(0.99 * (len(frames) - 1))], 2),
            low1=fps(frames[-max(1, (len(frames) + 99) // 100) :]),
            gpuTempMax=max(metric("gpu_temp"), default="—"),
            cpuTempMax=max(metric("cpu_temp"), default="—"),
            power=max(metric("gpu_power"), default="—"),
            vram=max(metric("gpu_vram_used") or metric("vram"), default="—"),
        )
        if time.time() - log.stat().st_mtime > 60:
            write(cache, summary)
        yield summary
