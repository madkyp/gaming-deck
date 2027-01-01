"""FX Studio · LaunchSettings view."""

import json
import re
import shlex
import shutil

from backend import run
from widgets import (
    W,
    ask,
    btn,
    col,
    combo,
    label,
    panel,
    row,
    scroll,
)


class LaunchSettings:
    def launch(self):
        self.flags = {
            k: W.QCheckBox(title)
            for k, title in zip(
                ("gamemode", "mangohud", "overlay", "ionice", "metrics", "pauseFx"),
                (
                    "GameMode",
                    "MangoHud",
                    "Temps",
                    "I/O",
                    "Registrar sesión",
                    "Pausar FX",
                ),
            )
        }
        self.flags["pauseFx"].setToolTip(
            "Omite las variables de FX del lanzador. No desinstala las DLL."
        )
        self.flags["ionice"].setEnabled(self.g.key.startswith("steam:"))
        self.flags["metrics"].setToolTip(
            "Activa MangoHud y guarda un CSV local por partida. Muestreo de 100 ms."
        )
        self.env = W.QLineEdit()
        self.prefix = W.QLineEdit()
        self.args = W.QLineEdit()
        self.nice = W.QSpinBox()
        self.nice.setRange(-10, 0)
        self.nice.setEnabled(self.g.key.startswith("steam:"))
        self.mod = combo([""])
        self.mod.setMinimumWidth(150)
        self.mod.setPlaceholderText("Sin cambios")
        self.presets = combo(
            [
                "Pantalla · Gamescope completo",
                "Proton · Registro",
                "Proton · WineD3D",
                "Vulkan · Diagnóstico DXVK",
                "Rendimiento · 60 FPS DXVK",
                "Escalado · OptiScaler",
                "Juego · Sin introducción",
                "Juego · Ventana",
            ]
        )
        self.desc = label("")
        self.desc.setWordWrap(True)
        self.presets.currentIndexChanged.connect(self.describe)
        self.describe()
        form = W.QFormLayout()
        for title, w in [
            ("Variables", self.env),
            ("Prefijo", self.prefix),
            ("Argumentos", self.args),
            ("Nice", self.nice),
        ]:
            form.addRow(title, w)
        self.runner = W.QLineEdit()
        self.runner.setPlaceholderText("Nombre instalado o default")
        runner_row = panel(
            row(
                label("Runner de Umbral"),
                self.runner,
                btn("Cambiar", self.change_runner),
            )
        )
        runner_row.setVisible(self.g.key.startswith("umbral:"))
        self.kits = combo(
            [
                "Original",
                "Rendimiento",
                "Calidad gráfica",
                "Cinemático",
                "Benchmark",
                "Personalizado",
            ]
        )
        self.display_btn = btn("Gamescope…", self.display_dialog)
        self.display_btn.setEnabled(bool(shutil.which("gamescope")))
        self.display_btn.setToolTip(
            "Requiere Gamescope. HDR y VRR dependen de la pantalla y del compositor."
        )
        self.command = W.QPlainTextEdit()
        self.command.setReadOnly(True)
        self.command.setMinimumHeight(75)
        self.command.setMaximumHeight(115)
        left = col(
            label("CONFIGURACIÓN", "tag"),
            row(*self.flags.values()),
            form,
            row(label("Crisol"), self.mod, btn("Consultar perfiles", self.mods)),
            label("Crisol en blanco conserva los mods actuales.", "small"),
            None,
        )
        right = col(
            label("AÑADIR OPCIÓN", "tag"),
            self.presets,
            self.desc,
            btn("Añadir a la configuración", self.insert_option),
            None,
        )
        self.tabs.addTab(
            scroll(
                panel(
                    col(
                        row(
                            self.kits,
                            btn("Preparar", self.prepare),
                            btn("Copiar de otro juego…", self.copy_game),
                            self.display_btn,
                            None,
                        ),
                        row(left, right),
                        runner_row,
                        row(
                            label(
                                "COMANDO ESTIMADO  ·  el lanzador resuelve el ejecutable",
                                "small",
                            ),
                            None,
                            btn("Validar", self.validate),
                            btn("Copiar", self.copy),
                        ),
                        self.command,
                        row(
                            btn("Inicio mínimo", self.recover),
                            btn("Guardar perfil completo", lambda: self.save(True)),
                            btn("Aplicar lanzamiento", self.apply_launch),
                            btn("Aplicar todo y jugar", self.play, True),
                        ),
                    )
                )
            ),
            "Lanzamiento",
        )

    def prepare(self):
        i = self.kits.currentIndex()
        if i == 5:
            return
        p = dict(gamemode=i != 0, pauseFx=i in (0, 1), metrics=i == 4, mangohud=i == 4)
        if i == 3:
            p["env"] = {"DXVK_FRAME_RATE": "30"}
        self.set_launch(p)
        self.status.setText(
            "Plantilla local · No modifica el preset ni los mods. Guarda una copia para conservarla."
        )

    def copy_game(self):
        games = [g for g in json.loads(run("games")) if g["key"] != self.g.key]
        names = [g["name"] + " · " + g["key"] for g in games]
        if not names:
            return
        choice, ok = W.QInputDialog.getItem(
            self, "Copiar lanzamiento", "Juego", names, 0, False
        )
        if ok:
            p = json.loads(run("gprofile", "get", games[names.index(choice)]["key"]))
            self.set_launch(p)
            self.status.setText("Copia local · Comprueba las rutas antes de aplicar.")

    def display_dialog(self):
        dialog = W.QDialog(self)
        dialog.setWindowTitle("Gamescope")
        width, height, fps = [W.QSpinBox() for _ in range(3)]
        for field, limit in [(width, 16384), (height, 16384), (fps, 1000)]:
            field.setRange(0, limit)
            field.setSpecialValueText("Auto")
        hdr = W.QCheckBox("HDR")
        vrr = W.QCheckBox("VRR")
        scale = combo(["Auto", "FSR", "NIS"])
        box = W.QDialogButtonBox(W.QDialogButtonBox.Ok | W.QDialogButtonBox.Cancel)
        box.accepted.connect(dialog.accept)
        box.rejected.connect(dialog.reject)
        dialog.setLayout(
            col(
                label("Resolución interna y límite de FPS"),
                row(width, height, fps),
                row(hdr, vrr, scale),
                label(
                    "Comprueba el soporte de tu pantalla y evita otro Gamescope en Umbral.",
                    "small",
                ),
                box,
            )
        )
        if not dialog.exec():
            return
        if bool(width.value()) != bool(height.value()):
            raise ValueError("Indica ancho y alto.")
        args = ["gamescope", "-f"]
        if width.value():
            args += ["-w", str(width.value()), "-h", str(height.value())]
        if fps.value():
            args += ["-r", str(fps.value())]
        if hdr.isChecked():
            args += ["--hdr-enabled"]
        if vrr.isChecked():
            args += ["--adaptive-sync"]
        if scale.currentIndex():
            args += ["-F", scale.currentText().lower()]
        if self.prefix.text() and not ask("Gamescope", "¿Sustituir el prefijo actual?"):
            return
        self.prefix.setText(" ".join(args + ["--"]))
        self.validate()

    def change_runner(self):
        value = self.runner.text().strip()
        if value and ask(
            "Umbral",
            "¿Cambiar el runner de este juego a "
            + value
            + "? El cambio se guarda en Umbral.",
        ):
            self.g.check_closed()
            self.status.setText(run("uset", self.g.key, "runner=" + value)[-90:])

    def describe(self):
        self.desc.setText(
            [
                "Usa gamescope a pantalla completa. Evita duplicarlo en Umbral.",
                "Activa PROTON_LOG para diagnosticar errores. Desactívalo después.",
                "Usa OpenGL para Direct3D. Puede perder rendimiento y deshabilitar vkBasalt.",
                "Muestra los FPS de DXVK. Puede solaparse con MangoHud.",
                "Limita los FPS de DXVK. Evita combinar varios limitadores.",
                "Requiere un runner compatible. Comprueba los conflictos de DLL.",
                "-novid solo funciona en juegos compatibles.",
                "-windowed depende del juego.",
            ][self.presets.currentIndex()]
        )

    def insert_option(self):
        i = self.presets.currentIndex()
        target = self.prefix if i == 0 else self.args if i > 5 else self.env
        value = [
            "gamescope -f --",
            "PROTON_LOG=1",
            "PROTON_USE_WINED3D=1",
            "DXVK_HUD=fps",
            "DXVK_FRAME_RATE=60",
            "PROTON_USE_OPTISCALER=1",
            "-novid",
            "-windowed",
        ][i]
        if value not in target.text():
            target.setText((target.text() + " " + value).strip())
        self.validate()

    def mods(self):
        data = json.loads(run("mods", self.g.key))
        self.mod.clear()
        self.mod.addItems([""] + (data.get("profiles") or []))
        self.mod.setCurrentText(data.get("profile") or "")
        self.status.setText(
            "Crisol · "
            + str(data.get("enabled", 0))
            + " mods activos · "
            + str((data.get("saves") or {}).get("copies", 0))
            + " copias"
        )

    def set_launch(self, p, mods=""):
        self.env.setText(" ".join(k + "=" + v for k, v in p.get("env", {}).items()))
        self.prefix.setText(p.get("prefix", ""))
        self.args.setText(p.get("args", ""))
        self.nice.setValue(p.get("nice", 0))
        for k, b in self.flags.items():
            b.setChecked(bool(p.get(k)))
        if self.mod.findText(mods) < 0:
            self.mod.addItem(mods)
        self.mod.setCurrentText(mods)
        try:
            self.command.setPlainText(self.preview(p))
        except ValueError as exc:
            self.command.setPlainText(str(exc))

    def get_launch(self):
        env = {}
        for tok in self.env.text().split():
            if not re.fullmatch(r"[A-Za-z_]\w*=\S*", tok, re.ASCII):
                raise ValueError("Variable inválida: " + tok)
            k, v = tok.split("=", 1)
            if k in env:
                raise ValueError("Variable duplicada: " + k)
            env[k] = v
        p = dict(
            env=env,
            args=self.args.text().strip(),
            prefix=self.prefix.text().strip(),
            nice=self.nice.value(),
        )
        for k, b in self.flags.items():
            p[k] = b.isChecked()
        for k in ("args", "prefix"):
            if re.search(r"[\n`$;&|<>]", p[k]):
                raise ValueError("Sintaxis de shell no admitida.")
            shlex.split(p[k])
        if p["prefix"] and not shutil.which(shlex.split(p["prefix"])[0]):
            raise ValueError("No se encuentra el programa del prefijo.")
        args = shlex.split(p["args"])
        switches = [x.partition("=")[0].lower() for x in args if x.startswith("-")]
        if len(set(switches)) != len(switches):
            raise ValueError("Hay parámetros repetidos.")
        if "-windowed" in switches and "-fullscreen" in switches:
            raise ValueError("Ventana y pantalla completa son incompatibles.")
        if p["mangohud"] and "mangohud" in shlex.split(p["prefix"]):
            raise ValueError("MangoHud duplicado.")
        if (
            env.get("PROTON_USE_WINED3D") == "1"
            and env.get("PROTON_USE_OPTISCALER") == "1"
        ):
            raise ValueError("Comprueba WineD3D y OptiScaler.")
        return p

    def preview(self, p):
        tokens = [k + "=" + v for k, v in p.get("env", {}).items()]
        if p.get("gamemode"):
            tokens.append("gamemoderun")
        if p.get("mangohud"):
            tokens.append("mangohud")
        tokens += (
            shlex.split(p.get("prefix", ""))
            + ["%command%" if self.g.key.startswith("steam:") else "<Umbral>"]
            + shlex.split(p.get("args", ""))
        )
        return shlex.join(tokens)

    def validate(self):
        p = self.get_launch()
        self.command.setPlainText(self.preview(p))
        self.status.setText("Sintaxis válida")

    def copy(self):
        self.validate()
        W.QApplication.clipboard().setText(self.command.toPlainText())

    def apply_launch(self):
        self.g.apply("", "", self.get_launch(), self.mod.currentText())
        self.status.setText("Lanzamiento guardado")
        if self.g.key.startswith("steam:") and "Falta" in run(
            "wrapped-status", self.g.key
        ):
            self.status.setText("Guardado · Activa USAR EN STEAM en la biblioteca.")

    def play(self):
        if not ask(
            "Lanzar",
            "Se aplicarán el preset del editor, los argumentos y el perfil seleccionado de Crisol. ¿Continuar?",
        ):
            return
        if self.apply(self.get_launch(), self.mod.currentText()):
            run("gplay", self.g.key)

    def recover(self):
        if ask(
            "Inicio mínimo",
            "Un inicio sin los parámetros ni FX añadidos por Gaming Deck. Se conservan los mods instalados y las opciones propias del lanzador. ¿Iniciar?",
        ):
            self.status.setText(run("minimal", self.g.key)[-90:])
