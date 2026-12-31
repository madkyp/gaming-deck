"""FX Studio · Gallery view."""

import base64
import json
import time
from pathlib import Path

from backend import run
from core import read, write
from preview import reference, simulate
from shaders import digest, effects, text
from widgets import (
    C,
    Q,
    Qt,
    W,
    ask,
    btn,
    col,
    combo,
    label,
    panel,
    row,
    thumbnail,
)


class Gallery:
    def gallery(self):
        self.chart = reference().scaled(480, 270)
        self.items = W.QListWidget()
        self.items.setIconSize(C.QSize(145, 82))
        self.items.currentRowChanged.connect(self.show_card)
        self.items.itemDoubleClicked.connect(lambda *_: self.open_item())
        self.filter = combo(
            ["Colección", "Favoritos", "Perfiles completos", "Historial"]
        )
        self.filter.currentIndexChanged.connect(self.fill_gallery)
        self.cover = label("")
        self.cover.setAlignment(Qt.AlignCenter)
        self.cover.setMinimumSize(300, 170)
        self.cover.setSizePolicy(W.QSizePolicy.Ignored, W.QSizePolicy.Ignored)
        self.card = label("")
        self.card.setWordWrap(True)
        self.card.setTextInteractionFlags(Qt.TextSelectableByMouse)
        self.card.setMaximumHeight(160)
        left = panel(
            col(row(self.filter, btn("Importar", self.import_file)), self.items)
        )
        left.setMinimumWidth(345)
        right = panel(
            col(
                self.cover,
                self.card,
                row(
                    btn("★ Favorito", self.favorite),
                    btn("Captura…", self.attach),
                    btn("Exportar", self.export),
                    btn("Eliminar", self.delete),
                ),
                row(
                    btn("Editar copia", self.open_item),
                    btn("Aplicar selección", self.use_item, True),
                ),
            )
        )
        splitter = W.QSplitter()
        splitter.addWidget(left)
        splitter.addWidget(right)
        splitter.setSizes([420, 680])
        self.tabs.addTab(splitter, "Galería")

    def fill_gallery(self):
        self.items.clear()
        fav = read(self.g.d / "favorites.json", [])
        self.entries = []
        mode = self.filter.currentIndex()
        if mode == 0 or (mode == 1 and str(self.g.active) in fav):
            self.entries.append(
                (
                    self.g.active,
                    dict(
                        name="En uso  ·  " + self.g.report.get("name", "Sin preset"),
                        ini=self.g.original,
                    ),
                )
            )
        for f, d in sorted(
            self.g.entries(), key=lambda x: x[0].stat().st_mtime, reverse=True
        ):
            if (
                (mode == 3) != (f.suffix == ".ini")
                or mode == 1
                and str(f) not in fav
                or mode == 2
                and not d.get("launch")
            ):
                continue
            self.entries.append((f, d))
        for index, (f, d) in enumerate(self.entries):
            name = ("★  " if str(f) in fav else "") + d["name"]
            info = (
                ("Perfil   ·   " if d.get("launch") else "")
                + str(len(effects(d["ini"])))
                + " efectos"
            )
            if mode == 3:
                name = time.strftime(
                    "%d/%m/%Y · %H:%M:%S", time.localtime(f.stat().st_mtime)
                )
                if index + 1 < len(self.entries):
                    prev = self.entries[index + 1][1]["ini"]
                    a, b = set(effects(prev)), set(effects(d["ini"]))
                    info += (
                        f"  ·  +{len(b - a)}  −{len(a - b)}"
                        if a != b
                        else "  ·  Ajustes u orden"
                    )
            cost = self.costs.get(d["name"].removeprefix("En uso  ·  "))
            if cost is not None:
                info += f"   ·   {cost:+.1f} FPS (A/B)"
            shot = self.shot_for(f)
            it = W.QListWidgetItem(name + "\n" + info)
            if shot:
                it.setIcon(Q.QIcon(thumbnail(shot, C.QSize(145, 82))))
            else:
                icon, _ = simulate(self.chart.scaled(144, 81), d["ini"])
                it.setIcon(Q.QIcon(icon))
            it.setToolTip(name)
            self.items.addItem(it)
        if self.entries:
            self.items.setCurrentRow(0)
        else:
            self.show_card(-1)

    def shot_for(self, f):
        shot = self.g.d / "covers" / (f.parent.name + "-" + f.stem + ".jpg")
        if shot.is_file():
            return shot
        if f == self.g.active:
            return next(iter(self.pictures()), None)

    def pictures(self):
        return sorted(
            [
                p
                for p in self.shots.glob("*")
                if p.suffix.lower() in (".png", ".jpg", ".jpeg", ".bmp")
            ],
            key=lambda p: p.stat().st_mtime,
            reverse=True,
        )

    def show_card(self, i):
        self.cover.clear()
        if i < 0:
            self.card.setText("Todavía no hay elementos en esta sección.")
            return
        f, d = self.entries[i]
        shot = self.shot_for(f)
        if shot:
            self.cover.setPixmap(thumbnail(shot, C.QSize(550, 305)))
        else:
            sample, _ = simulate(self.chart, d["ini"])
            self.cover.setPixmap(sample)
        tech = effects(d["ini"])
        details = "  ·  ".join(x.partition("@")[0] for x in tech)
        issues = self.g.issues(d["ini"])
        stamp = d.get(
            "created", d.get("usedAt", f.stat().st_mtime if f.exists() else 0)
        )
        meta = "  ·  ".join(
            str(x)
            for x in [
                "Carta simulada" if not shot else "",
                d.get("author"),
                d.get("mods"),
                time.strftime("%d/%m/%Y", time.localtime(stamp)) if stamp else "",
                "Última captura del juego"
                if shot and shot.parent == self.shots
                else "",
            ]
            if x
        )
        changed = [
            n
            for n, h in d.get("hashes", {}).items()
            if n in self.g.library and digest(self.g.library[n]) != h
        ]
        if changed:
            issues.insert(0, "Versión diferente: " + ", ".join(changed))
        self.card.setText(
            d["name"]
            + "\n"
            + meta
            + "\n\n"
            + details[:240]
            + "\n"
            + (" · ".join(issues)[:120] if issues else "")
        )
        self.card.setToolTip(details)

    def selection(self):
        i = self.items.currentRow()
        if i < 0:
            raise ValueError("Selecciona un elemento.")
        return self.entries[i]

    def favorite(self):
        f, _ = self.selection()
        file = self.g.d / "favorites.json"
        fav = set(read(file, []))
        fav.symmetric_difference_update({str(f)})
        write(file, sorted(fav))
        self.fill_gallery()
        self.fill_shots()

    def attach(self):
        f, _ = self.selection()
        path = W.QFileDialog.getOpenFileName(
            self, "Captura", str(self.shots), "Imagen (*.png *.jpg *.jpeg *.bmp)"
        )[0]
        if path:
            dst = self.g.d / "covers" / (f.parent.name + "-" + f.stem + ".jpg")
            dst.parent.mkdir(parents=True, exist_ok=True)
            if not thumbnail(path, C.QSize(1280, 720)).save(str(dst)):
                raise ValueError("Imagen inválida")
            self.fill_gallery()
        self.fill_shots()

    def delete(self):
        f, d = self.selection()
        if f == self.g.active:
            raise ValueError("El preset actual se gestiona desde FX.")
        if not ask("Eliminar", d["name"] + " ¿Eliminar de la colección?"):
            return
        cover = self.shot_for(f)
        if f.name == "look.json":
            run("fx", "look", "rm", self.g.key, f.parent.name)
        else:
            f.unlink()
        if cover and cover.parent == self.g.d / "covers":
            cover.unlink(missing_ok=True)
        fav = self.g.d / "favorites.json"
        if fav.exists():
            write(fav, [x for x in read(fav, []) if x != str(f)])
        self.fill_gallery()
        self.fill_shots()

    def open_item(self):
        f, d = self.selection()
        if self.discard():
            self.load(d["ini"], d["name"].removeprefix("En uso  ·  "))
            if d.get("launch"):
                self.set_launch(d["launch"], d.get("mods", ""))
            self.tabs.setCurrentIndex(3 if d.get("launch") else 1)

    def use_item(self):
        f, d = self.selection()
        if not self.discard():
            return
        if f == self.g.active:
            return
        if d.get("launch") and not ask(
            "Perfil completo",
            "Aplicar parámetros y FX. Perfil de Crisol: "
            + (d.get("mods") or "sin cambios")
            + "\n"
            + self.preview(d["launch"]),
        ):
            return
        self.load(d["ini"], d["name"])
        self.apply(d.get("launch"), d.get("mods", ""))

    def export(self):
        f, d = self.selection()
        path = W.QFileDialog.getSaveFileName(
            self, "Exportar perfil", "preset.gdeck", "Gaming Deck (*.gdeck)"
        )[0]
        if not path:
            return
        obj = {**d, "format": 1, "game": self.g.key}
        if d.get("launch") and not ask(
            "Privacidad",
            "Se incluirán argumentos y variables de entorno. Revisa sus valores antes de compartir. ¿Continuar?",
        ):
            return
        shot = self.shot_for(f)
        if shot and ask("Captura", "¿Incluir la captura?"):
            obj["image"] = base64.b64encode(shot.read_bytes()).decode()
        write(Path(path), obj)

    def import_file(self):
        path = W.QFileDialog.getOpenFileName(
            self, "Importar", "", "Gaming Deck (*.gdeck *.ini)"
        )[0]
        if not path:
            return
        f = Path(path)
        if f.stat().st_size > 32000000:
            raise ValueError("Archivo demasiado grande.")
        obj = read(f) if f.suffix == ".gdeck" else dict(ini=text(f), name=f.stem)
        data = obj["ini"]
        if not isinstance(data, str) or (
            not effects(data) and not (not data and obj.get("launch"))
        ):
            raise ValueError("Se requiere un preset con Techniques.")
        launch = obj.get("launch")
        if launch:
            if not isinstance(launch, dict) or len(json.dumps(launch)) > 2000:
                raise ValueError(
                    "Opciones de lanzamiento demasiado largas o inválidas."
                )
            if not ask(
                "Revisa el origen",
                "Este perfil incluye opciones que ejecutan programas. Importa solo si reconoces cada opción. ¿Incluirlas?\n"
                + json.dumps(launch, ensure_ascii=False)[:2000],
            ):
                launch = None
        if not isinstance(obj.get("name"), str):
            raise ValueError("Nombre inválido.")
        if launch:
            if not isinstance(launch.get("env", {}), dict) or not all(
                isinstance(v, str) for v in launch.get("env", {}).values()
            ):
                raise ValueError("Variables inválidas.")
            if any(not isinstance(launch.get(k, ""), str) for k in ("prefix", "args")):
                raise ValueError("Parámetros inválidos.")
            self.preview(launch)
        if not launch and not effects(data):
            raise ValueError("El perfil no incluye efectos ni opciones aceptadas.")
        if not isinstance(obj.get("mods", ""), str):
            raise ValueError("Perfil de Crisol inválido.")
        hashes = obj.get("hashes")
        if hashes is not None and (
            not isinstance(hashes, dict)
            or not all(isinstance(v, str) for v in hashes.values())
        ):
            raise ValueError("Referencias de shaders inválidas.")
        image = None
        if obj.get("image"):
            image = Q.QImage.fromData(base64.b64decode(obj["image"], validate=True))
            if image.isNull():
                raise ValueError("Captura inválida.")
        dest = self.g.save(
            obj["name"],
            data,
            launch,
            obj.get("mods", "") if launch else "",
            obj.get("author", ""),
            hashes=hashes,
        )
        if image is not None:
            dst = self.g.d / "covers" / ("studio-" + dest.stem + ".jpg")
            dst.parent.mkdir(parents=True, exist_ok=True)
            if not image.save(str(dst)):
                dest.unlink(missing_ok=True)
                raise ValueError("No se pudo guardar la captura.")
        self.filter.setCurrentIndex(0)
        self.fill_gallery()
        self.fill_shots()
