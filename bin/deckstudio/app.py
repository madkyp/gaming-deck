"""Gaming Deck FX Studio. Standalone Qt window opened from Quickshell."""

import json
import sys
import traceback
from pathlib import Path

from backend import run
from compare_view import Comparison
from core import LIB, read
from diagnostics import Diagnostics
from editor import Editor
from gallery import Gallery
from launch_view import LaunchSettings
from model import Game
from performance import Performance
from widgets import (
    STYLE,
    W,
    ask,
    btn,
    col,
    label,
    row,
)


def error(kind, exc, tb):
    traceback.print_exception(kind, exc, tb)
    W.QMessageBox.warning(W.QApplication.activeWindow(), "FX Studio", str(exc)[:900])


class Studio(
    Gallery, Editor, Comparison, LaunchSettings, Diagnostics, Performance, W.QWidget
):
    def __init__(self, key, title):
        super().__init__()
        self.g = Game(key)
        self.setWindowTitle("Gaming Deck · FX Studio — " + title)
        self.resize(1280, 810)
        self.setMinimumSize(940, 620)
        self.tabs = W.QTabWidget()
        self.status = label("", "small")
        self.status.setWordWrap(True)
        self.shots = Path(run("shotsdir", key))
        self.name = W.QLineEdit()
        self.name.setPlaceholderText("Nombre del preset")
        self.name.setMaximumWidth(260)
        self.dirty = False
        self.costs = {}
        self.gallery()
        self.editor()
        self.compare()
        self.launch()
        self.diagnostics()
        self.history()
        self.tabs.currentChanged.connect(self.changed_tab)
        titlebar = label(title, "title")
        titlebar.setMinimumWidth(140)
        titlebar.setSizePolicy(W.QSizePolicy.Ignored, W.QSizePolicy.Preferred)
        bar = row(
            label("✦  FX STUDIO", "brand"),
            titlebar,
            label(
                "ReShade "
                + (LIB / "bin/current").resolve().name.removeprefix("ReShade-")
                if self.g.state
                else "vkBasalt",
                "tag",
            ),
            btn("Recargar", self.reload),
        )
        bar.setStretch(1, 1)
        titlebar.setToolTip(title)
        foot = row(
            self.status,
            None,
            self.name,
            btn("Guardar como…", self.save),
            btn("Aplicar preset", self.apply, True),
        )
        self.setLayout(col(bar, foot, self.tabs))
        self.layout().setContentsMargins(22, 18, 22, 18)
        self.reload()
        self.tabs.setCurrentIndex(1)

    def changed_tab(self, i):
        if i == 4:
            self.analyze()
        if i == 5:
            self.refresh_history()

    def reload(self):
        if not self.discard():
            return
        self.g.refresh()
        self.load(self.g.original, self.g.report.get("name", "Mi preset"))
        self.costs = {}
        records = sorted((self.g.bench / "history").glob("*.json"))
        reports = [read(f) for f in records]
        if self.g.bench.exists():
            reports.append(json.loads(run("bench", "get", self.g.key)))
        for report in reports:
            result = report.get("results", {})
            a, b = result.get("A"), result.get("B")
            if (
                a
                and b
                and report.get("A", {}).get("fx") == "off"
                and report.get("B", {}).get("fx") == "on"
            ):
                look = (b.get("used", {}).get("fx") or {}).get("name")
                if look:
                    self.costs[look] = b["avgFps"] - a["avgFps"]
        self.fill_gallery()
        self.fill_shots()
        self.set_launch(self.g.profile)
        self.status.setText(
            "Cambios locales hasta pulsar Aplicar · Cierra el juego primero"
        )

    def discard(self):
        return not self.dirty or ask("Edición", "¿Descartar cambios del editor?")

    def closeEvent(self, e):
        if not self.discard():
            e.ignore()

    def save(self, full=False):
        name, ok = W.QInputDialog.getText(
            self, "Guardar copia", "Nombre", text=self.name.text()
        )
        if not ok:
            return
        author, ok = W.QInputDialog.getText(self, "Créditos", "Autor (opcional)")
        if not ok:
            return
        self.g.save(
            name,
            self.data,
            self.get_launch() if full else None,
            self.mod.currentText() if full else "",
            author,
        )
        self.dirty = False
        self.name.setText(name)
        self.filter.setCurrentIndex(0)
        self.fill_gallery()
        self.status.setText("Copia guardada en la galería")

    def apply(self, launch=None, mods=""):
        if not self.data and not launch:
            raise ValueError("Elige un preset primero.")
        issues = self.g.issues(self.data)
        if issues and not ask(
            "Revisar antes de aplicar", "\n".join(issues) + "\n¿Continuar?"
        ):
            return
        if self.g.key.startswith("steam:") and "Falta" in run(
            "wrapped-status", self.g.key
        ):
            if not ask(
                "Steam",
                "Este juego no usa Gaming Deck. FX intentará configurar el lanzamiento si Steam está cerrado. ¿Continuar?",
            ):
                return
        self.g.apply(self.data, self.name.text().strip() or "Studio", launch, mods)
        self.dirty = False
        self.reload()
        self.status.setText("Aplicado · Disponible en el próximo inicio")
        if self.g.key.startswith("steam:") and "Falta" in run(
            "wrapped-status", self.g.key
        ):
            self.status.setText("Guardado · Activa USAR EN STEAM antes de jugar.")
            return False
        return True


if __name__ == "__main__":
    app = W.QApplication(sys.argv)
    app.setStyle("Fusion")
    app.setStyleSheet(STYLE)
    sys.excepthook = error
    win = Studio(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else sys.argv[1])
    page = sys.argv[3] if len(sys.argv)>3 else "1"
    if page=="6":
        win.filter.setCurrentIndex(3)
        page="0"
    if page in ("0","1","2","3","4","5"):
        win.tabs.setCurrentIndex(int(page))
    win.show()
    sys.exit(app.exec())
