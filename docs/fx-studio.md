# Gaming Deck · FX Studio

Selecciona un juego de Steam o Umbral en la biblioteca y pulsa **Abrir** junto a FX Studio. También puedes abrirlo desde **FX → FX Studio**. Elige el motor en la pestaña FX de Gaming Deck antes de aplicar el primer preset. La ventana de Studio está en español y usa Python y PySide6.

## Primera prueba

1. Cierra el juego. Abre **Galería** y elige **Editar copia** en el preset activo.
2. En **Editor**, selecciona una técnica y ajusta sus valores. Usa las flechas para reordenar, o añade una técnica haciendo doble clic. La flecha circular devuelve el parámetro al valor declarado por el shader. Las plantillas sustituyen la cadena del editor.
3. Pulsa **Guardar como** para conservar la copia. **Aplicar preset** cambia la configuración que usará el juego en el próximo inicio. La edición no recarga el motor en caliente.
4. Si cambiaste el preset dentro de ReShade, pulsa **Recargar** al cerrar el juego. El historial guarda el archivo anterior al reemplazarlo. Para recuperarlo, elige **Galería → Historial → Aplicar selección**.
5. Con ReShade, captura dos veces la misma escena, una con los efectos activos y otra sin ellos. En tu configuración las teclas son F8 para capturar, End para alternar efectos e Insert para el menú. Se pueden cambiar en FX. En **Comparar** selecciona las dos imágenes y arrastra el separador. El zoom amplía ambas desde el centro. La galería muestra la última captura disponible como referencia del juego. Usa **Captura** para asociar una imagen concreta a un preset.

## Perfiles de lanzamiento

En **Lanzamiento**, escribe argumentos como `-profile "Mi personaje"`. Cada variable de entorno se escribe como `NOMBRE=valor`, sin espacios en el valor. **Validar** comprueba la sintaxis y el programa del prefijo. La vista previa muestra el comando estimado. Steam y Umbral resuelven después el ejecutable y pueden añadir sus propias opciones.

**Guardar perfil completo** combina el preset del editor y las opciones de lanzamiento. Pulsa **Consultar perfiles** para añadir un perfil de Crisol. Dejarlo en blanco conserva los mods actuales. Si eliges uno, Gaming Deck solicita a Crisol una copia de partidas antes de cambiarlo. Crisol puede omitirla si ya existe una reciente o no hay partidas. Si falla la aplicación, Studio intenta recuperar el perfil anterior. Revisa Crisol si muestra un aviso.

**Aplicar lanzamiento** guarda solo las opciones de lanzamiento y el perfil de Crisol elegido. **Aplicar todo y jugar** incluye el preset. En Steam comprueba antes que el juego use Gaming Deck. En Umbral, las variables definidas por el usuario en el propio lanzador tienen prioridad. El runner se cambia por separado y se guarda en Umbral. Nice y prioridad de E/S solo están disponibles para Steam.

**Pausar FX** omite las variables de efectos al iniciar. **Inicio mínimo** omite la configuración de Gaming Deck una sola vez, durante un máximo de tres minutos. Ninguno retira DLL ni mods del disco, ni desactiva los ajustes propios del lanzador. Para retirar los enlaces utiliza la opción de desactivar ReShade en FX.

## Diagnóstico y rendimiento

- El diagnóstico revisa archivos locales, la DLL de destino, posibles dependencias, el registro y las herramientas. Los avisos son orientativos. El editor reconoce parámetros numéricos declarados con valores literales. Algunas técnicas dependen de macros, del búfer de profundidad o de ajustes del juego. vkBasalt solo convierte el subconjunto compatible.
- Si un paquete importado trae un shader o textura con el mismo nombre y distinto contenido, se conservan variantes por SHA-256. En **Diagnóstico** puedes elegir una variante para ese juego con ReShade. **Usar global** restaura la ruta común. No se incluyen binarios de terceros en los perfiles.
- **Registrar sesión** activa MangoHud con muestreo cada 100 ms. Guarda CSV locales que pueden ocupar espacio. **Rendimiento** muestra solo los datos disponibles. Una muestra cada 100 ms no equivale a medir todos los fotogramas. Usa **BENCH** para comparar la misma escena en A y B con registro por fotograma. La galería muestra la diferencia de FPS cuando encuentra una comparativa sin/con efectos para ese nombre de preset.
- Las sesiones y comparativas están en `~/.local/share/gaming-deck/gaming/bench/`. Los presets, perfiles y revisiones se encuentran en `~/.local/share/gaming-deck/gaming/fx/`. Las rutas respetan XDG_DATA_HOME.

## Compartir

**Exportar** guarda un archivo local .gdeck con el preset y, si corresponde, parámetros, referencias de shaders, nombre de perfil de Crisol y una captura opcional. Revisa las variables y rutas antes de compartir. **Importar** añade una copia local. Confirma los parámetros externos solo si reconoces los programas que ejecutan. Los paquetes ZIP, 7z y RAR se importan desde la pestaña FX original.

## Mantenimiento

Consulta el [mapa de módulos y pruebas](modules.md). La interfaz principal sigue en Quickshell. Los componentes de Studio están en `bin/deckstudio/`. El instalador de Gaming Deck copia esos módulos y el lanzador. La ampliación del protocolo de Umbral se mantiene en su propio repositorio, en `umbral/launcher.py`. Una actualización de Umbral que reemplace ese archivo por una versión sin el protocolo v2 conservará la integración básica, pero perderá los argumentos ampliados y la medición A/B.

Para comprobar una instalación de desarrollo, ejecuta `bash tests/run.sh`, `python3 tests/studio.py` y `python3 tests/views.py` desde el repositorio de Gaming Deck. En Umbral ejecuta `python3 -m unittest discover -s tests -p test_launcher.py`.
