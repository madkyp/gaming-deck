"""FX Studio · Comparison view."""

from preview import fullscreen
from widgets import (
    Compare,
    Q,
    Qt,
    W,
    btn,
    col,
    label,
    panel,
    row,
)


class Comparison:
    def compare(self):
        self.viewer = Compare()
        self.pickers = [W.QComboBox(), W.QComboBox()]
        for i, p in enumerate(self.pickers):
            p.setMinimumWidth(180)
            p.setSizeAdjustPolicy(W.QComboBox.AdjustToMinimumContentsLengthWithIcon)
            p.currentIndexChanged.connect(lambda _, n=i: self.pick(n))
        zoom = W.QSlider(Qt.Horizontal)
        zoom.setRange(100, 300)
        zoom.setMaximumWidth(220)
        zoom.valueChanged.connect(self.zoom)
        self.tabs.addTab(
            panel(
                col(
                    row(
                        label("A", "tag"),
                        self.pickers[0],
                        label("B", "tag"),
                        self.pickers[1],
                        btn("Actualizar", self.fill_shots),
                    ),
                    self.viewer,
                    row(
                        label(
                            "Arrastra la línea para comparar la misma escena.", "small"
                        ),
                        None,
                        label("Zoom"),
                        zoom,
                        btn("Pantalla completa", lambda: fullscreen(self, self.viewer)),
                    ),
                )
            ),
            "Comparar",
        )

    def zoom(self, v):
        self.viewer.zoom = v / 100
        self.viewer.update()

    def fill_shots(self):
        for i, w in enumerate(self.pickers):
            w.blockSignals(True)
            w.clear()
            for f in self.pictures():
                w.addItem(f.name, str(f))
            for f, d in self.g.entries():
                shot = self.shot_for(f)
                if shot:
                    w.addItem(d["name"], str(shot))
            index = i if w.count() > i else -1
            if w.count() > 1:
                for side in ("Before", "After"):
                    suffix = side + ".png"
                    if w.itemText(0).endswith(suffix):
                        base = w.itemText(0)[: -len(suffix)]
                        pair = [
                            w.findText(base + s + ".png") for s in ("Before", "After")
                        ]
                        if min(pair) >= 0:
                            index = pair[i]
                        break
            w.setCurrentIndex(index)
            w.blockSignals(False)
            self.pick(i)

    def pick(self, i):
        path = self.pickers[i].currentData()
        self.viewer.images[i] = Q.QPixmap(path) if path else Q.QPixmap()
        self.viewer.update()
