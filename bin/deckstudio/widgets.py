"""Small reusable Qt components for FX Studio."""

import re

from PySide6 import QtCore as C
from PySide6 import QtGui as Q
from PySide6 import QtWidgets as W
from PySide6.QtCore import Qt
from shaders import text, uniforms

STYLE = """
QWidget { background:#090b12;color:#e2e8f0; font: 10pt "Inter"; }
QWidget#surface { background:#0c0e16; border:1px solid #222b40; border-radius:12px; }
QLabel {background:transparent}
QPushButton:focus,QListWidget:focus,QComboBox:focus {border:1px solid #5eead4}
QListWidget::item:hover {background:#202b40}
QSplitter::handle {background:#20293d; width:3px}
QToolTip {color:#e2e8f0;background:#172036;padding:5px}
QLabel#brand {color:#5eead4;font: bold 15pt "JetBrains Mono"; }
QLabel#title {font: bold 16pt "Inter"; }
QLabel#small {color:#94a3b8;font: 9pt "JetBrains Mono"; }
QLabel#tag {color:#a78bfa;font: bold 10pt "JetBrains Mono"; }
QLineEdit,QComboBox,QAbstractSpinBox,QPlainTextEdit,QListWidget,QTableWidget,QScrollArea {
 background:#11141f; padding:6px; border:1px solid #252e45;border-radius:7px; selection-background-color:#305279}
QCheckBox::indicator {width:13px;height:13px;border:1px solid #64748b;border-radius:4px;background:#11141f}
QCheckBox::indicator:checked {background:#5eead4;border:1px solid #99f6e4}
QLineEdit:focus,QComboBox:focus {border-color:#5eead4}
QListWidget::item {padding:8px;border-radius:5px}
QListWidget::item:selected,QTabBar::tab:selected {background:#173439;color:#99f6e4}
QPushButton,QTabBar::tab { background:#171d2d;border:1px solid #29334b;border-radius:6px;padding:8px 12px;font-weight:600 }
QPushButton:hover,QTabBar::tab:hover {border-color:#a78bfa;background:#222944}
QPushButton#primary {background:#5eead4;color:#071519}
QPushButton#primary:hover {background:#99f6e4}
QPushButton:disabled {color:#64748b}
QTabBar::tab {margin-right:5px;padding:10px 16px}
QTabWidget::pane {border:0;margin-top:8px}
QSlider::groove:horizontal {height:4px;background:#28344b}
QSlider::sub-page:horizontal {background:#5eead4}
QSlider::handle:horizontal {width:12px;background:#99f6e4;margin:-5px 0;border-radius:6px}
QHeaderView::section {background:#172036;padding:7px;border:0;color:#a78bfa}
QScrollBar:vertical {background:#11141f;width:10px}
QScrollBar::handle:vertical {background:#364461;min-height:25px;border-radius:4px}
"""


def label(s, role=""):
    w = W.QLabel(s)
    w.setTextFormat(Qt.PlainText)
    w.setObjectName(role)
    return w


def btn(title, fn, primary=False):
    w = W.QPushButton(title)
    w.clicked.connect(lambda: fn())
    if primary:
        w.setObjectName("primary")
    return w


def layout(kind, *items):
    lay = kind()
    lay.setSpacing(9)
    for w in items:
        if w is None:
            lay.addStretch()
        elif isinstance(w, W.QLayout):
            lay.addLayout(w)
        else:
            lay.addWidget(w)
    return lay


def row(*items):
    return layout(W.QHBoxLayout, *items)


def col(*items):
    return layout(W.QVBoxLayout, *items)


def panel(lay):
    w = W.QWidget()
    w.setLayout(lay)
    return w


def scroll(w):
    s = W.QScrollArea()
    s.setWidgetResizable(True)
    s.setWidget(w)
    return s


def thumbnail(p, size):
    reader = Q.QImageReader(str(p))
    reader.setAutoTransform(True)
    if reader.size().isValid():
        reader.setScaledSize(reader.size().scaled(size, Qt.KeepAspectRatio))
    return Q.QPixmap.fromImage(reader.read())


class Compare(W.QWidget):
    def __init__(self):
        super().__init__()
        self.images = [Q.QPixmap(), Q.QPixmap()]
        self.split = 0.5
        self.zoom = 1
        self.setMinimumHeight(270)
        self.setSizePolicy(W.QSizePolicy.Expanding, W.QSizePolicy.Expanding)
        self.setCursor(Qt.SplitHCursor)
        self.setFocusPolicy(Qt.StrongFocus)
        self.setAccessibleName("Comparación A y B")

    def keyPressEvent(self, event):
        if event.key() in (Qt.Key_Left, Qt.Key_Right):
            self.split = max(
                0, min(1, self.split + (0.05 if event.key() == Qt.Key_Right else -0.05))
            )
            self.update()
        else:
            super().keyPressEvent(event)

    def mouseMoveEvent(self, e):
        self.split = max(0, min(1, e.position().x() / self.width()))
        self.update()

    mousePressEvent = mouseMoveEvent

    def paintEvent(self, e):
        p = Q.QPainter(self)
        p.setRenderHint(Q.QPainter.SmoothPixmapTransform)
        p.fillRect(self.rect(), Q.QColor("#11141f"))
        x = int(self.width() * self.split)
        for i, pix in enumerate(self.images):
            p.save()
            box = (
                C.QRect(0, 0, x, self.height())
                if not i
                else C.QRect(x, 0, self.width() - x, self.height())
            )
            p.setClipRect(box)
            if pix.isNull():
                p.drawText(box, Qt.AlignCenter, "Elige una captura  ·  " + "AB"[i])
            else:
                size = pix.size().scaled(self.size(), Qt.KeepAspectRatio) * self.zoom
                dst = C.QRect(C.QPoint(), size)
                dst.moveCenter(self.rect().center())
                p.drawPixmap(dst, pix)
            p.restore()
        p.setPen(Q.QPen(Q.QColor("#5eead4"), 2))
        p.drawLine(x, 0, x, self.height())
        p.setBrush(Q.QColor("#102b32"))
        p.drawEllipse(C.QPoint(x, self.height() // 2), 13, 13)
        p.drawText(
            C.QRect(x - 13, self.height() // 2 - 13, 26, 26), Qt.AlignCenter, "↔"
        )
        p.end()


def control(kind, defaults, meta, value, save):
    try:
        initial = [float(v) for v in value.split(",")]
    except ValueError:
        initial = defaults
    if len(initial) != len(defaults):
        initial = defaults
    fields = []

    def changed(*args):
        save(",".join(f"{x.value():.8g}" for x in fields))

    def number(key, fallback):
        try:
            return float(meta[key].rstrip("fF"))
        except (ValueError, KeyError):
            return fallback

    line = row()
    for v in initial:
        s = W.QDoubleSpinBox()
        s.setDecimals(5 if kind == "float" else 0)
        s.setRange(
            min(v, number("ui_min", 0 if kind in ("bool", "uint") else -100000)),
            max(v, number("ui_max", 1 if kind == "bool" else 100000)),
        )
        s.setSingleStep(number("ui_step", 0.01 if kind == "float" else 1))
        s.setValue(v)
        fields.append(s)
        if (
            len(initial) == 1
            and s.maximum() > s.minimum()
            and ("ui_max" in meta or kind == "bool")
        ):
            slider = W.QSlider(Qt.Horizontal)
            slider.setRange(0, 1000)
            span = s.maximum() - s.minimum()

            def sync(v):
                # Prevent a rounded slider position from overwriting typed values.
                with C.QSignalBlocker(slider):
                    slider.setValue(round((v - s.minimum()) / span * 1000))

            sync(v)
            slider.valueChanged.connect(
                lambda n: s.setValue(s.minimum() + span * n / 1000)
            )
            s.valueChanged.connect(sync)
            line.addWidget(slider, 1)
        s.valueChanged.connect(changed)
        line.addWidget(s)

    def assign(vs):
        for spin, v in zip(fields, vs):
            spin.setValue(v)

    def color():
        c = W.QColorDialog.getColor(
            Q.QColor.fromRgbF(*[max(0, min(1, x.value())) for x in fields[:3]])
        )
        if c.isValid():
            assign(c.getRgbF()[:3])

    if len(initial) >= 3 and meta.get("ui_type") == "color":
        line.addWidget(btn("Color", color))
    line.addWidget(btn("↺", lambda: assign(defaults)))
    return line


def controls(fx, src, data, update):
    lay = col()
    section = re.search(r"^\[" + re.escape(fx) + r"\]\s*\n([^\[]*)", data, re.M)
    stored = dict(re.findall(r"^([\w.]+)=(.*)", section[1], re.M)) if section else {}
    names = set()
    for k, kind, values, meta in uniforms(text(src)):
        if k in names:
            continue
        names.add(k)
        lab = label(meta.get("ui_label", k))
        lab.setWordWrap(True)
        lab.setToolTip(meta.get("ui_tooltip", k))
        lay.addWidget(lab)
        lay.addLayout(
            control(
                kind,
                values,
                meta,
                stored.get(k, ""),
                lambda v, name=k: update(fx, name, v),
            )
        )
    if not names:
        lay.addWidget(label("Sin parámetros numéricos reconocidos."))
    lay.addStretch()
    return panel(lay)


def ask(title, msg):
    return (
        W.QMessageBox.question(W.QApplication.activeWindow(), title, msg)
        == W.QMessageBox.Yes
    )


def combo(items):
    w = W.QComboBox()
    w.addItems(items)
    return w
