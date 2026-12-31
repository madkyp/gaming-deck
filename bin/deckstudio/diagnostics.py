"""FX Studio · Diagnostics view."""

import os
import shutil
from pathlib import Path

from backend import run
from core import LIB, read
from model import Game
from shaders import effects, text
from widgets import (
    W,
    ask,
    btn,
    col,
    label,
    panel,
    row,
)


class Diagnostics:
    def diagnostics(self):
        self.report = W.QPlainTextEdit()
        self.report.setReadOnly(True)
        self.versions = W.QComboBox()
        self.versions.setMinimumWidth(250)
        self.tabs.addTab(
            panel(
                col(
                    row(
                        label("DIAGNÓSTICO LOCAL", "tag"),
                        None,
                        btn("Analizar", self.analyze),
                        btn("Reparar enlaces", self.repair),
                        btn("Aligerar preset activo", self.light),
                    ),
                    self.report,
                    row(
                        label("Versiones locales"),
                        self.versions,
                        btn("Fijar para este juego", lambda: self.pin(True)),
                        btn("Usar global", lambda: self.pin(False)),
                    ),
                )
            ),
            "Diagnóstico",
        )

    def analyze(self):
        g = self.g
        st = g.state
        lines = [
            g.key
            + "    /    "
            + str(len(g.tech))
            + " archivos .fx    /    "
            + str(len(effects(self.data)))
            + " técnicas en el editor",
            "",
        ]
        if st:
            path = Path(st["dir"])
            dll = path / (st["api"] + ".dll")
            lines.extend(
                [
                    st["exe"],
                    str(st["arch"])
                    + " bits   ·   "
                    + st["api"]
                    + "   ·   Instalación: "
                    + st.get("version", "?")
                    + "   ·   Destino: "
                    + dll.resolve().parent.name,
                ]
            )
            for f in (
                Path(st["exe"]),
                dll,
                path / "d3dcompiler_47.dll",
                path / "ReShade.ini",
                g.active,
            ):
                lines.append(("✓  " if f.is_file() else "FALTA  ") + str(f.name))
            if dll.exists() and not dll.resolve().is_relative_to(LIB):
                lines.append("Conflicto: DLL administrada fuera de Gaming Deck.")
            log = path / "ReShade.log"
            lines += [l for l in text(log).splitlines() if "ERROR" in l][-8:] or [
                "Sin errores registrados." if log.exists() else "Sin registro de carga."
            ]
        else:
            lines.append(
                "Sin instalación local de ReShade. Para elegir motor, vuelve a FX."
            )
        if g.key.startswith("steam:"):
            lines.append(run("wrapped-status", g.key))
        else:
            conf = read(
                Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
                / "umbral/config.json",
                {},
            )
            game = next(
                (x for x in conf.get("games", []) if x.get("id") == g.key[7:]), {}
            )
            pref = next(
                (
                    x
                    for x in conf.get("prefixes", [])
                    if x.get("id") == game.get("prefix_id")
                ),
                {},
            )
            lines.append(
                "Runner · "
                + str(
                    (game.get("options") or {}).get("runner") or pref.get("runner", "—")
                )
                + "    "
                + str(pref.get("path", ""))
            )
            lines.append(
                "Umbral · "
                + str(game.get("exe", "Sin ejecutable"))
                + " · Prefijo "
                + str(game.get("prefix", game.get("prefix_id", "—")))
            )
        lines += ["", "Revisión orientativa del editor"] + (
            g.issues(self.data)
            or ["Sin incidencias detectadas en los archivos analizados."]
        )
        lines += ["", "Herramientas"] + [
            x + "   " + str(shutil.which(x) or "No encontrado")
            for x in ("mangohud", "gamemoderun", "gamescope", "crisol", "umbral")
        ]
        self.versions.clear()
        for f in sorted((LIB / "versions").glob("*/*/*/*")):
            if f.is_file():
                self.versions.addItem(f.name + "  ·  " + f.parent.name[:12], str(f))
        if not self.versions.count():
            self.versions.addItem("Sin conflictos guardados")
        self.report.setPlainText("\n".join(lines))

    def pin(self, local):
        if not self.versions.currentData():
            return
        p = Path(self.versions.currentData())
        if ask(
            "Versión", "¿Actualizar la ruta de búsqueda de ReShade para este juego?"
        ):
            self.g.pin(p.parents[2].name, p.name, p if local else None)
            self.g = Game(self.g.key)
            self.find_fx()
            self.params(self.chain.currentRow())
            self.analyze()

    def repair(self):
        st = self.g.state
        if not st:
            raise ValueError("Configura primero ReShade en FX.")
        if ask(
            "Reparar",
            "Se volverán a crear los enlaces y los ajustes de Gaming Deck junto a "
            + st["exe"]
            + ". ¿Continuar?",
        ):
            self.g.check_closed()
            run("fx", "mode", self.g.key, "reshade", st["exe"], st["api"])
            self.g.refresh()
            self.analyze()

    def light(self):
        if self.discard() and ask(
            "Optimizar",
            "Se desactivarán los efectos señalados por la revisión de Gaming Deck. ¿Continuar?",
        ):
            self.g.check_closed()
            run("fx", "lighter", self.g.key)
            self.dirty = False
            self.reload()
            self.analyze()
