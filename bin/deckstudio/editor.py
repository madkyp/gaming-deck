"""FX Studio · Editor view."""

from core import ini
from preview import Preview, simulate
from shaders import GROUPS, TEMPLATES, category, effects, ordered
from widgets import (
    C,
    Q,
    Qt,
    W,
    btn,
    col,
    combo,
    controls,
    label,
    panel,
    row,
    scroll,
)


class Editor(Preview):
    def editor(self):
        self.templates = combo(list(TEMPLATES))
        self.search = W.QLineEdit()
        self.search.setPlaceholderText("Buscar técnica o archivo…")
        self.group = combo(["Todas", *GROUPS, "Otros"])
        self.avail = W.QListWidget()
        self.search.textChanged.connect(self.find_fx)
        self.group.currentIndexChanged.connect(self.find_fx)
        self.avail.itemDoubleClicked.connect(lambda *_: self.add_fx())
        self.avail.setIconSize(C.QSize(48, 30))
        self.icons = {}
        self.effect_images = {}
        self.avail.setMinimumWidth(128)
        self.avail.setHorizontalScrollBarPolicy(Qt.ScrollBarAlwaysOff)
        self.avail.setTextElideMode(Qt.ElideRight)
        self.chain = W.QListWidget()
        self.chain.setHorizontalScrollBarPolicy(Qt.ScrollBarAlwaysOff)
        self.chain.setTextElideMode(Qt.ElideMiddle)
        self.chain.currentRowChanged.connect(self.params)
        self.form = scroll(W.QWidget())
        left = panel(
            col(
                label("BIBLIOTECA", "tag"),
                self.search,
                self.group,
                self.avail,
                btn("+ Añadir efecto", self.add_fx),
            )
        )
        self.impact = label("CADENA", "tag")
        self.chain.setFlow(W.QListView.LeftToRight)
        self.chain.setHorizontalScrollBarPolicy(Qt.ScrollBarAsNeeded)
        self.chain.setHorizontalScrollMode(W.QAbstractItemView.ScrollPerPixel)
        self.chain.setFixedHeight(68)
        middle = panel(self.preview_panel())
        self.parameter_title = label("PARÁMETROS", "tag")
        right = panel(col(self.parameter_title, self.form))
        split = W.QSplitter()
        split.setChildrenCollapsible(False)
        for w in [left, middle, right]:
            w.setObjectName("surface")
            split.addWidget(w)
        split.setSizes([250, 550, 350])
        split.setHandleWidth(7)
        self.tabs.addTab(
            panel(
                col(
                    row(
                        label("Plantillas"),
                        self.templates,
                        btn("Crear desde plantilla", self.template),
                        btn("Vaciar", self.clear_editor),
                        None,
                        btn("Analizar", lambda: self.tabs.setCurrentIndex(4)),
                    ),
                    split,
                    row(
                        self.impact,
                        self.chain,
                        col(
                            row(
                                btn("←", lambda: self.move_effect(-1)),
                                btn("→", lambda: self.move_effect(1)),
                            ),
                            btn("Quitar", self.remove),
                        ),
                    ),
                )
            ),
            "Editor",
        )

    def find_fx(self):
        self.avail.clear()
        q = self.search.text().lower()
        tile = self.live.images[0].scaled(48, 30)
        for name, options in sorted(self.g.tech.items()):
            if self.group.currentIndex() and category(name) != self.group.currentText():
                continue
            for t in options:
                if q in t.lower():
                    item = W.QListWidgetItem(t.partition("@")[0])
                    kind = category(name)
                    if kind not in self.icons:
                        from preview import reference

                        pix = reference().scaled(48, 30)
                        color = {
                            "Color": "#ffad60",
                            "Nitidez": "#5eead4",
                            "Luz": "#fef08a",
                            "Cine": "#c084fc",
                            "Antialiasing": "#60a5fa",
                            "Profundidad": "#f472b6",
                        }.get(kind, "#94a3b8")
                        painter = Q.QPainter(pix)
                        painter.fillRect(0, 0, 48, 30, Q.QColor("#bf101423"))
                        painter.setPen(Q.QColor(color))
                        painter.drawText(pix.rect(), Qt.AlignCenter, kind[:3].upper())
                        painter.end()
                        self.icons[kind] = Q.QIcon(pix)
                    if t not in self.effect_images:
                        pix, used = simulate(tile, "Techniques=" + t)
                        self.effect_images[t] = (
                            Q.QIcon(pix) if used else self.icons[kind]
                        )
                    item.setIcon(self.effect_images[t])
                    item.setToolTip(t + " · " + kind)
                    item.setData(Qt.UserRole, t)
                    self.avail.addItem(item)

    def load(self, data, name):
        self.data = data
        self.preview_timer.start(100)
        self.name.setText(name)
        self.chain.clear()
        for x in effects(data):
            it = W.QListWidgetItem(x)
            it.setToolTip(x)
            self.chain.addItem(it)
        self.chain.setCurrentRow(0)
        self.dirty = False

    def clear_editor(self):
        if self.discard():
            self.load("", "Mi preset")

    def template(self):
        name = self.templates.currentText()
        if self.discard():
            self.load(self.g.template(name), name)
            self.dirty = True
        self.preview_timer.start(140)

    def update_chain(self):
        self.data = ordered(
            self.data, [self.chain.item(i).text() for i in range(self.chain.count())]
        )
        self.dirty = True
        self.preview_timer.start(140)

    def add_fx(self):
        it = self.avail.currentItem()
        if it and it.data(Qt.UserRole) not in effects(self.data):
            self.chain.addItem(it.data(Qt.UserRole))
            self.chain.setCurrentRow(self.chain.count() - 1)
            self.update_chain()

    def move_effect(self, delta):
        i = self.chain.currentRow()
        if i >= 0 and 0 <= i + delta < self.chain.count():
            item = self.chain.takeItem(i)
            self.chain.insertItem(i + delta, item)
            self.chain.setCurrentRow(i + delta)
            self.update_chain()

    def remove(self):
        if self.chain.currentRow() >= 0:
            self.chain.takeItem(self.chain.currentRow())
            self.update_chain()

    def params(self, i):
        fx = self.chain.item(i).text().partition("@")[2] if i >= 0 else ""
        self.parameter_title.setText(fx or "PARÁMETROS")
        self.parameter_title.setSizePolicy(
            W.QSizePolicy.Ignored, W.QSizePolicy.Preferred
        )
        src = self.g.library.get(fx.lower())
        self.form.setWidget(
            controls(fx, src, self.data, self.edit)
            if src
            else label("Selecciona una técnica.")
        )

    def edit(self, fx, k, v):
        self.data = ini(self.data, fx, k, v)
        self.dirty = True
        self.preview_timer.start(140)
