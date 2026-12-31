"""FX Studio · Performance view."""

import json
import time

from backend import run
from core import read
from widgets import (
    W,
    btn,
    col,
    label,
    panel,
    row,
)


class Performance:
    def history(self):
        self.summary = label("", "small")
        self.table = W.QTableWidget(0, 13)
        self.table.setHorizontalHeaderLabels(
            [
                "Fecha",
                "Variante",
                "Preset",
                "FPS",
                "1% bajo",
                "P99 ms",
                "GPU °C",
                "CPU °C",
                "Proton",
                "GPU W máx.",
                "VRAM máx.",
                "Driver",
                "Crisol¹",
            ]
        )
        self.table.setEditTriggers(W.QAbstractItemView.NoEditTriggers)
        self.table.horizontalHeader().setSectionResizeMode(
            W.QHeaderView.ResizeToContents
        )
        self.tabs.addTab(
            panel(
                col(
                    row(
                        label("MEDICIONES A/B", "tag"),
                        None,
                        btn("Actualizar", self.refresh_history),
                    ),
                    self.summary,
                    self.table,
                    label(
                        "Activa Registrar sesión en Lanzamiento. BENCH mide por fotograma. ¹ Último perfil aplicado desde Studio.",
                        "small",
                    ),
                )
            ),
            "Rendimiento",
        )

    def refresh_history(self):
        self.table.setRowCount(0)
        seen = set()
        points = []
        records = [json.loads(run("bench", "get", self.g.key))] + [
            read(f)
            for f in sorted((self.g.bench / "history").glob("*.json"), reverse=True)
        ]
        records.extend({"results": {"Sesión": v}} for v in self.g.session_stats())
        for record in records:
            for variant, d in record.get("results", {}).items():
                if not d:
                    continue
                used = d.get("used", {})
                stamp = used.get("at")
                token = (stamp, variant, d.get("frames"), d.get("avgFps"))
                if token in seen:
                    continue
                seen.add(token)
                if isinstance(d.get("avgFps"), (int, float)):
                    points.append((stamp or 0, d["avgFps"], d.get("low1")))
                r = self.table.rowCount()
                self.table.insertRow(r)
                values = [
                    time.strftime("%d/%m/%y %H:%M", time.localtime(stamp))
                    if stamp
                    else "—",
                    used.get("label", variant),
                    (used.get("fx") or {}).get("name", "—"),
                    *[
                        d.get(k, "—")
                        for k in ("avgFps", "low1", "p99ms", "gpuTempMax", "cpuTempMax")
                    ],
                    used.get("proton") or "—",
                    d.get("power", "—"),
                    d.get("vram", "—"),
                    used.get("driver", "—"),
                    used.get("mods") or "—",
                ]
                for i, v in enumerate(values):
                    self.table.setItem(r, i, W.QTableWidgetItem(str(v)))

        points.sort(key=lambda p: p[0])
        if points:
            _, fps, low = points[-1]
            peak = max(1, max(p[1] for p in points))
            trend = "".join(
                "▁▂▃▄▅▆▇█"[max(0, min(7, round(p[1] * 7 / peak)))] for p in points[-16:]
            )
            self.summary.setText(
                f"Último registro   {fps:.1f} FPS    ·    1% bajo   {low or '—'}    ·    FPS por medición   {trend}"
            )
        else:
            self.summary.setText(
                "Sin datos de FPS. Registra una sesión para ver la evolución."
            )
