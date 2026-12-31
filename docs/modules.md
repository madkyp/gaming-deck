# Módulos de Gaming Deck

## Punto de entrada

`bin/gaming-deck` conserva la CLI y el contrato para scripts que ejecutan `source`. Localiza los módulos relativos al archivo real, también cuando se inicia a través de un enlace. Las rutas que reciben el panel, el navegador y la superposición apuntan al ejecutable principal. Si falta un módulo, la CLI termina antes de ejecutar el comando.

Los archivos de `bin/decklib/` comparten el entorno Bash. El orden de carga es explícito. Para añadir un módulo, incluye su directiva de ShellCheck y su línea de carga antes de `main`. Los módulos definen funciones y constantes. Las escrituras se hacen al ejecutar un comando.

| Área | Archivos de referencia |
| --- | --- |
| Perfiles y lanzamiento | profiles, launch, play, sessions, recording |
| Steam y Proton | vdf, steam, steam-options, proton, protondb |
| Umbral y Crisol | umbral, umbral-hook, crisol |
| Efectos y presets | fx-library, fx-status, fx-presets, fx-looks, fx-review, fx-controls |
| Instalación y biblioteca de efectos | executables, reshade-runtime, reshade, fx-import, fx-scan |
| Rendimiento | bench, hardware, shader-cache, upscaling |
| Panel del juego | achievements, guides, panel, temperatures |
| Mantenimiento | health, audit, cleanup, backups, updates, prefixes |

## Interfaz

En `quickshell/`, `shell.qml` coordina la ventana, el estado compartido y la navegación. `DeckBackend.qml` gestiona procesos y temporizadores. Las vistas acceden a ellos mediante `jobs`. Los campos de lanzamiento, las variantes del benchmark y la consulta de FX usan propiedades alias públicas. Cada página y control se carga como un componente QML del mismo directorio. El panel del juego y la superposición de temperaturas conservan sus propios puntos de entrada.

En `bin/deckstudio/`, `app.py` compone la ventana a partir de seis vistas. Cada una aporta sus controles y acciones mediante una clase que comparte el estado de la ventana.

| Módulo | Responsabilidad |
| --- | --- |
| gallery, editor, compare_view | Colección, técnicas y comparación de imágenes |
| launch_view, diagnostics, performance | Lanzamiento, comprobaciones y resultados |
| backend | Comunicación con la CLI por listas de argumentos |
| core | Rutas XDG, bloqueos, escritura atómica, revisiones y enlaces de ReShade |
| model | Estado del juego, versiones y aplicación coordinada de perfiles |
| shaders, metrics | Lectura de shaders y registros MangoHud |
| widgets | Controles y estilo Qt |

## Contratos de integración

- Steam conserva `gaming-deck run %command%`. Las opciones de lanzamiento y los archivos VDF se mantienen en el mismo formato.
- Umbral conserva `gaming-deck hook umbral:<id>`. La respuesta básica incluye las variables, la superposición y la sesión. La versión 2 añade los argumentos y la medición. Los ajustes de DLL del perfil se combinan con los que necesita ReShade.
- Crisol mantiene sus operaciones de lista, copia de partidas, aplicación y lanzamiento. Durante la aplicación de un perfil combinado, Studio aplaza la publicación del look y la configuración de Steam hasta que los pasos anteriores han terminado. Si Crisol devuelve un error se intenta recuperar el perfil anterior. El historial puede conservar la revisión previa.
- Las configuraciones existentes permanecen en su directorio XDG. No hace falta migrar perfiles ni volver a instalar los efectos.

## Verificación y entrega

Ejecuta estos comandos desde el repositorio. La prueba de vistas necesita Quickshell. Las pruebas de Studio necesitan PySide6.

```bash
shellcheck -x -S warning bin/gaming-deck install.sh uninstall.sh tests/run.sh
bash tests/run.sh
python3 tests/studio.py
python3 tests/views.py
```

El instalador copia los módulos antes de los puntos de entrada. Para actualizar una instalación utiliza el instalador del repositorio completo. Copiar solo el archivo principal deja la instalación incompleta. El desinstalador quita los módulos distribuidos y conserva los datos de usuario.
