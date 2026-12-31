"""Local, approximate FX previews. Never load shader code or write presets."""

import math
import re

from shaders import category, effects
from widgets import C, Compare, Q, W, btn, col, label, row, thumbnail

try:
    from PIL import Image, ImageEnhance, ImageFilter, ImageQt
except ImportError:
    Image = None


def simulate(original, data):
    if Image is None or original.isNull():
        return original, []
    source = original.toImage().convertToFormat(Q.QImage.Format_RGBA8888)
    img = Image.frombytes(
        "RGBA", (source.width(), source.height()), bytes(source.constBits())
    ).convert("RGB")
    base = img.copy()
    used = []
    for token in effects(data):
        tech, _, file = token.partition("@")
        section = re.search(
            r"^\[" + re.escape(file) + r"\]\s*\n([^\[]*)",
            data,
            re.MULTILINE | re.IGNORECASE,
        )
        params = (
            dict(re.findall(r"^(\w+)\s*=\s*([^\n]+)", section[1], re.MULTILINE))
            if section
            else {}
        )

        def value(key, default, params=params):
            try:
                x = float(params.get(key, default))
                return (
                    max(-4, min(x, 255 if key in ("WhitePoint", "BlackPoint") else 4))
                    if math.isfinite(x)
                    else default
                )
            except ValueError:
                return default

        name = tech.lower()
        if name in ("vibrance", "colourfulness", "technicolor2"):
            key = {
                "vibrance": "Vibrance",
                "colourfulness": "colourfulness",
                "technicolor2": "Saturation",
            }[name]
            img = ImageEnhance.Color(img).enhance(max(0, 1 + 0.35 * value(key, 0.15)))
        elif name in ("clarity", "curves", "filmicpass", "hdr"):
            img = ImageEnhance.Contrast(img).enhance(
                max(
                    0,
                    1
                    + 0.09
                    * value(
                        "ClarityStrength" if name == "clarity" else "Contrast", 0.35
                    ),
                )
            )
        elif name in ("contrastadaptivesharpen", "delc_sharpen", "lumasharpen", "cas"):
            img = ImageEnhance.Sharpness(img).enhance(
                1
                + value(
                    "Sharpening"
                    if name in ("cas", "contrastadaptivesharpen")
                    else "strength",
                    0.6,
                )
            )
        elif name == "levels":
            low, high = value("BlackPoint", 0), value("WhitePoint", 255)
            if high > low:
                img = img.point(
                    lambda v, low=low, high=high: (v - low) * 255 / (high - low)
                )
        elif name == "tonemap":
            img = ImageEnhance.Brightness(img).enhance(2 ** value("Exposure", 0))
            img = ImageEnhance.Color(img).enhance(max(0, 1 + value("Saturation", 0)))
        elif name in ("bloom", "ambientlight"):
            img = Image.blend(img, img.filter(ImageFilter.GaussianBlur(4)), 0.1)
            img = ImageEnhance.Brightness(img).enhance(1 + 0.022 * value("alInt", 1))
        else:
            continue
        used.append(tech)
    return Q.QPixmap.fromImage(ImageQt.ImageQt(Image.blend(base, img, 0.82))), used


def reference():
    pix = Q.QPixmap(800, 450)
    p = Q.QPainter(pix)
    grad = Q.QLinearGradient(0, 0, 800, 0)
    for i, c in enumerate(
        ["#071121", "#235a73", "#50dcca", "#eda978", "#bb679b", "#50328d", "#101123"]
    ):
        grad.setColorAt(i / 6, Q.QColor(c))
    p.fillRect(pix.rect(), grad)
    for i in range(16):
        p.fillRect(i * 50, 360, 50, 90, Q.QColor.fromRgb(i * 17, i * 17, i * 17))
    for r in range(130, 0, -12):
        p.setPen(Q.QColor(255, 255, 255, 180))
        p.drawEllipse(C.QPoint(400, 180), r, r)
    p.end()
    return pix


def fullscreen(parent, viewer):
    dialog = W.QDialog(parent)
    dialog.setWindowTitle("FX Studio · Comparación")
    view = Compare()
    view.images = viewer.images
    view.split = viewer.split
    view.zoom = viewer.zoom
    dialog.setLayout(
        col(
            view,
            row(
                label("A   /   B     ·     Arrastra para comparar", "small"),
                None,
                btn("Cerrar   Esc", dialog.close),
            ),
        )
    )
    dialog.showFullScreen()
    dialog.exec()
    viewer.split = view.split
    viewer.update()
    dialog.deleteLater()


class Preview:
    def preview_panel(self):
        self.live = Compare()
        self.live.setMinimumHeight(115)
        self.live.setAccessibleName("Antes y simulación. Flechas para mover el divisor")
        self.preview_note = label("", "small")
        self.preview_note.setWordWrap(True)
        self.preview_timer = C.QTimer(self)
        self.preview_timer.setSingleShot(True)
        self.preview_timer.timeout.connect(self.render_preview)
        self.source_picker = W.QComboBox()
        self.source_picker.setSizeAdjustPolicy(
            W.QComboBox.AdjustToMinimumContentsLengthWithIcon
        )
        self.source_picker.setMinimumContentsLength(8)
        self.source_picker.currentIndexChanged.connect(self.change_source)
        self.source_picker.addItem("Carta de color", "")
        for path in sorted(
            self.pictures(), key=lambda p: not p.name.endswith("Before.png")
        ):
            self.source_picker.addItem(path.name, str(path))
        if self.source_picker.count() > 1:
            self.source_picker.setCurrentIndex(1)
        return col(
            row(
                self.source_picker,
                btn("Imagen…", self.choose_source),
                btn("⛶", lambda: fullscreen(self, self.live)),
            ),
            self.live,
            self.preview_note,
        )

    def choose_source(self):
        path, _ = W.QFileDialog.getOpenFileName(
            self,
            "Imagen de referencia",
            str(self.shots),
            "Imágenes (*.png *.jpg *.jpeg *.bmp *.webp)",
        )
        if path:
            self.source_picker.addItem(C.QFileInfo(path).fileName(), path)
            self.source_picker.setCurrentIndex(self.source_picker.count() - 1)

    def change_source(self, *_):
        path = self.source_picker.currentData()
        self.live.images[0] = (
            thumbnail(path, C.QSize(1100, 680)) if path else reference()
        )
        if self.live.images[0].isNull():
            self.live.images[0] = reference()
            self.status.setText(
                "No se pudo leer la imagen. Se muestra la carta de color."
            )
        self.effect_images.clear()
        self.find_fx()
        self.preview_timer.start(100)

    def render_preview(self):
        data = getattr(self, "data", "")
        chain = effects(data)
        self.live.images[1], used = simulate(self.live.images[0], data)
        self.live.update()
        heavy = sum(
            category(t.split("@")[-1]) in ("Profundidad", "Luz", "Antialiasing")
            for t in chain
        )
        score = len(chain) + heavy * 3
        cost = (
            "alto"
            if score >= 9
            else "medio"
            if score >= 4
            else "bajo"
            if score
            else "—"
        )
        note = f"Original  /  Simulación {len(used)} de {len(chain)}  ·  Coste estimado {cost}"
        self.preview_note.setText(
            note if Image else "Instala python-pillow para simular los efectos"
        )
        self.preview_note.setToolTip(
            "Aproximación de color, luz y nitidez. No ejecuta ReShade. Coste orientativo por número y categoría de efectos.\nSimulados: "
            + (", ".join(used) or "ninguno")
        )
        self.impact.setText(f"CADENA   {len(chain)}")
