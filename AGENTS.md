# AGENTS.md — Guía para agentes en Kabuto Shell

Kabuto Shell es un fork de **Caparazón Shell** (GPL-3.0): una shell de
escritorio hecha con **Quickshell 0.3** y **Qt 6 / QML** exclusiva para
**KDE Plasma 6 Wayland**. Aprovecha al máximo KWin, KConfig, PowerDevil,
KScreen, KGlobalAccel y el resto de servicios de KDE; la lógica de puente vive
en un backend mínimo en **Go** (`backend/cmd/`, sin Python de backend). Los
identificadores técnicos heredados (`caparazon-wm`,
`caparazon-shell.service`, `~/.config/caparazon`, etc.) se conservan por
compatibilidad; la marca visible es Kabuto Shell.

Esta guía reúne las reglas de convivencia del repositorio y, sobre todo, el
sistema de iconos. Léela antes de tocar QML, assets o tests.

## Filosofía de estilo y menús (Caparazón original)

Kabuto hereda de **Caparazón Shell** una filosofía visual concreta: Material 3
opaco y tonal, menús sin blur ni degradados, jerarquía por superficies,
tipografía y espaciados consistentes, un solo `Flickable` por panel, hover por
opacidad en dos capas y sombras sólo en las recetas permitidas. El perfil
`kabuto` es el contrato canónico de esa base; los demás estilos visuales son
opciones que no deben degradarla. Antes de tocar `modules/appmenu`,
`modules/secondmenu`, `components/StyledSurface.qml`, `theme/Theme.qml` o
cualquier tarjeta/control de menú, consulta la guía operativa
[`docs/AGENTS-estilo-caparazon.md`](docs/AGENTS-estilo-caparazon.md).

## Reglas del proyecto

### Entorno y host

- **SteamOS es inmutable.** No se toca `/usr`, `/etc`, `/opt` del sistema ni
  se instalan paquetes en el host. Los cambios viven en el repositorio y, como
  mucho, en prefijos de usuario (`~/.local`, `~/.config/caparazon`,
  `~/.cache/caparazon`) a través de los scripts de instalación.
- **Nada de `sudo`, `su` ni escrituras fuera del repo.** Un agente no ejecuta
  instaladores, `systemctl`, `quickshell` real ni aplicaciones gráficas: eso
  altera la sesión del usuario. Para validar se usan los tests.
- **No se toca el host ni la configuración del usuario** desde pruebas o
  scripts de desarrollo. Si un test necesita archivos, usa `tmp_path` o
  `/tmp/opencode`.
- **No hacer commits, push, rebase ni cambios de configuración de git.** Los
  agentes dejan los cambios en el working tree para que los revise el
  responsable. No se reescribe historial ni se borran cambios ajenos.
- **Respetar la propiedad de archivos.** En trabajos paralelos cada agente
  edita sólo los archivos que tiene asignados. No se tocan README, logo
  (`assets/kabuto-logo.svg`), dock ni `ShellConfigPanel.qml` si son de otro
  agente. Antes de borrar o reescribir algo ajeno, se investiga.
- **Licencia GPL-3.0.** Los assets nuevos deben ser originales o tener
  procedencia compatible; no se copia código ni arte de terceros sin permiso.

### Arquitectura y convenciones QML

- Entrada: `shell.qml`. Módulos: `modules/bar`, `modules/secondmenu`,
  `modules/appmenu`, `modules/dock`, `modules/notifications`, `modules/music`,
  `modules/icons`; tema y disposición en `theme/`; backend Go en `backend/`;
  recursos de KDE y scripts de apoyo en `integration/` y `scripts/`.
- **Sin `QtQuick.Controls`.** La UI se construye con `QtQuick` básico
  (`Rectangle`, `Text`, `Item`, `MouseArea`, `Grid`, `Column`, `Repeater`,
  `Flickable`), `QtQuick.Effects`, `QtQuick.Shapes` y `QtQuick.Layouts` cuando
  haga falta, más los componentes propios (`HoverChip`, `SegmentedChoice`,
  etc.).
- **El tema es la fuente de verdad.** Colores, tintas, tamaños, radios,
  duraciones y tipografía salen de `theme/Theme.qml` y `theme/*.qml`. No se
  inventan colores hex, sombras o animaciones sueltas en un widget.
- **QML no habla directamente con D-Bus ni con KWin.** Las operaciones de
  sistema pasan por los binarios Go (`caparazon-wm`, `kabuto`, `kabuto-state`,
  `kabuto-kde-theme`, `kabuto-wallpaper`, …) o por los servicios de Quickshell
  (`Quickshell.Networking`, `UPower`, `Pipewire`, `Bluetooth`, etc.). El
  backend delega en las herramientas y servicios de KDE; no se añade Python de
  backend ni escrituras directas nuevas desde QML.
- Los componentes de `modules/icons` se importan con `import "../icons"`. Si
  se añade un tipo QML nuevo a esa carpeta, hay que **registrarlo en
  `modules/icons/qmldir`** (los imports de directorio con `qmldir` sólo
  exponen los tipos declarados). `LineIcon` ya está registrado.
- Comentarios y textos de la interfaz en español, con el mismo tono del
  repositorio. Los contratos de formato se prueban en `tests/`; no se debilita
  una aserción para esquivar una regresión: se actualiza el contrato si el
  requisito cambia de verdad.

### Tests

La suite es pytest puro y no necesita levantar la shell. Los binarios Go se
compilan bajo demanda con `scripts/build-backend.sh` o los helpers de
`tests/support/`; para los módulos JavaScript (manifiestos, iconos, lógica de
barra) se ejecutan con `node` desde tests o harnesses en `tests/support/`.

Comando de referencia (sin contaminar XDG del host y con las dependencias
locales):

```sh
cd /home/deck/Documents/GitHub/kabuto-shell && \
env -u XDG_CONFIG_HOME -u XDG_CACHE_HOME -u XDG_DATA_HOME -u XDG_DATA_DIRS \
    -u XDG_STATE_HOME -u XDG_CURRENT_DESKTOP \
    PATH="/tmp/opencode/node/bin:/tmp/opencode/go/bin:$PATH" \
    PYTHONPATH=/tmp/opencode/pydeps \
    python3 -m pytest -q \
    tests/test_line_icons.py tests/test_bar_icon_wiring.py \
    tests/test_bar_icons.py tests/test_battery_indicator.py \
    tests/test_icon_tint.py tests/test_icon_names.py \
    tests/test_bar_layout.py tests/test_touch_controls.py \
    tests/test_quick_settings_qml.py
```

Para un cambio de iconos o barra, ejecuta al menos esos tests y el test
específico que hayas añadido. No edites tests de otro ámbito para hacer pasar
el tuyo.

## Estilo de iconos

Kabuto Shell tiene su propia familia de iconos lineales inspirados en los
trazos de los kanjis. No dependen de una fuente de iconos ni de Nerd Font: son
SVG propios en `assets/icons/line/`, con un manifiesto en
`modules/icons/LineIcons.js` y el componente reutilizable
`modules/icons/LineIcon.qml`.

### Filosofía lineal-kanji

- **Trazo de pincel destilado:** horizontales y verticales firmes, curvas
  simples y limpias, sin adornos. La geometría recuerda a un kanji bien
  escrito: pocos trazos, pesos claros y mucho aire negativo.
- **Pictograma, no ilustración:** cada icono se reconoce por su silueta a
  15–18 px. No se añaden detalles que sólo se vean en grande.
- **Familia coherente:** todos los iconos comparten rejilla de 24, grosor,
  terminaciones redondeadas y centro óptico. Un icono nuevo debe parecer
  dibujado por la misma mano que los demás.
- **Marca propia:** el shell usa estos iconos para su propio cromo (barra,
  estados, acciones de sesión, ajustes, controles). El kanji tipográfico de
  marca (por ejemplo el `猫` del lanzador o los números de escritorios) es
  tipografía, no un icono lineal, y no se sustituye por SVG.
- **Originalidad:** no se calcan glifos de Nerd Font, emojis, iconos de
  terceros ni se convierten iconos rellenos en contornos con un filtro.

### Rejilla, trazos y terminaciones

- **Lienzo 24×24:** `width="24" height="24" viewBox="0 0 24 24"`.
- **Margen óptico:** el contenido vive aproximadamente entre 3 y 21; no se
  tocan los bordes. El centro geométrico y óptico es `(12, 12)`.
- **Centrado real:** nada de padding asimétrico. Si un icono se coloca dentro
  de un círculo o pastilla, su caja de tinta debe quedar centrada en el
  `viewBox` y el componente debe usar `anchors.centerIn: parent` dentro del
  contenedor del círculo (no del chip con márgenes distintos). Los iconos de
  `settings` y `power` se comprueban renderizando sus bounds en
  `tests/test_line_icons.py`.
- **Grosor:** `stroke-width` entre **1.7 y 1.9**; el valor de la familia es
  **1.8**. No se usa `vector-effect: non-scaling-stroke` ni se cambia el
  grosor según el icono.
- **Terminaciones:** siempre `stroke-linecap="round"` y
  `stroke-linejoin="round"`. Nada de esquinas en pico ni cortes rectos.
- **Sólo línea:** el elemento raíz lleva `fill="none"` y
  `stroke="#ffffff"` (o `currentColor` si se necesita fuera de MultiEffect).
  Sin rellenos, gradientes, sombras, filtros, máscaras, textos, imágenes ni
  opacidades. Los puntos se hacen con un trazo corto redondeado o un círculo
  sin relleno, no con un `fill`.
- **XML sobrio:** un `<svg>` por archivo, elementos básicos
  (`path`, `circle`, `rect`, `line`) y coordenadas legibles. Nada de estilos
  inline ni atributos de color en los hijos.
- **Formato:** nombre en minúsculas y kebab-case, un archivo por icono:
  `assets/icons/line/<nombre>.svg`.

Plantilla base:

```svg
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#ffffff" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
  <path d="..."/>
</svg>
```

### Colores y tintes Material 3

El SVG es **acromático** (blanco o `currentColor`): el color lo pone siempre
la shell con `LineIcon` y `MultiEffect` (`colorization: 1.0`). Así el mismo
icono sirve para cualquier tema, claro u oscuro, sin duplicados.

Tokens de `Theme.qml` usados al teñir iconos:

- `Theme.iconTint`: icono normal sobre superficie. El tema ya decide si en
  superficies claras lava el acento con la superficie.
- `Theme.iconTintMuted`: estado inactivo, apagado, silenciado o secundario.
- `Theme.iconTintHover`: tinta fuerte de hover cuando el widget la necesite.
- `Theme.m3OnPrimary`: icono sobre relleno o círculo de acento (`m3Primary`).
- `Theme.m3Error`: error, batería baja o crítica.
- `Theme.m3Primary`: acento activo cuando el icono es el protagonista o marca
  foco/selección.

Reglas:

- No se usa `Theme.text`, `Theme.textDim` ni `Theme.m3OnSurfaceVariant` para
  teñir iconos (contrato de `tests/test_icon_tint.py`).
- No se ponen colores hex en QML ni colores de estado dentro del SVG.
- No se usan opacidades inventadas para apagar un icono: se usa el token que
  corresponde.
- En los botones circulares de la barra (28×26 de chip, círculo de 26×26), el
  círculo y el icono comparten el mismo contenedor de 26×26 centrado, para que
  el glifo no se desplace respecto al fondo.

### Tamaños

- **15 px:** iconos de chips y botones de la barra (`PowerButton`,
  `QuickSettingsButton`, `VolumeChip`, chips compactos). Es el tamaño de
  referencia para comprobar nitidez.
- **18 px:** indicadores con más peso óptico, como la batería dentro de su
  anillo, o iconos destacados de listas.
- **24 px:** menús, paneles, ajustes y controles de mayor tamaño; también es
  el tamaño nativo del `viewBox`.
- Tamaños intermedios existentes (16 px en red, Bluetooth o actualización) se
  mantienen si el layout ya estaba así; no se añaden tamaños fraccionarios ni
  iconos por debajo de 14 px con detalle fino.
- En `PowerMenu` los iconos de sesión se escalan al slot grande (150 px) desde
  el mismo SVG; el trazo escala con el vector y debe seguir leyéndose limpio.
- Al cambiar el tamaño, se conserva `anchors.centerIn: parent` y el tamaño
  del contenedor; el icono no debe empujar ni descentrar el chip.

### Cómo nombrar y añadir iconos

1. **Dibuja el SVG** en `assets/icons/line/<nombre>.svg` con la rejilla,
   grosor y terminaciones de arriba. Verifica que los bounds quedan centrados
   en `(12, 12)` y que no toca los bordes.
2. **Regístralo en el manifiesto** `modules/icons/LineIcons.js`:
   - añade `"<nombre>": "<nombre>.svg"` a `ICONS` en orden alfabético;
   - si el icono sustituye a un nombre semántico o de tema, añade el alias en
     `ALIASES` (por ejemplo `"network-wifi": "wifi"`,
     `"audio-volume-muted": "volume-muted"`);
   - no dupliques el nombre con sufijos de tamaño, color ni `-symbolic` en el
     nombre canónico: eso va en alias.
3. **Ayudas de estado** (si el icono depende de un estado de la barra): añade
   una función pura en `modules/icons/BarIcons.js`
   (`sessionLineName`, `batteryLineName`, `volumeLineName`,
   `powerProfileLineName`, etc.) y sus umbrales ahí, no en QML.
4. **Usa `LineIcon`** en el QML:
   ```qml
   LineIcon {
       id: lineIcon
       anchors.centerIn: parent
       name: BarIcons.volumeLineName(root.muted, root.level, root.microphone)
       size: 15
       color: root.muted ? Theme.iconTintMuted : Theme.iconTint
   }
   ```
   Deja el respaldo temático existente con `IconImage` +
   `IconResolver.firstOf(...)` y `visible: !lineIcon.available`; el icono
   lineal siempre es el preferido.
5. **Actualiza los tests:** añade el nombre a `EXPECTED_ICONS` (si es parte
   del contrato), el alias a `ALIAS_*`/escenarios y el módulo a
   `BAR_INTEGRATION` en `tests/test_line_icons.py`. Ejecuta los tests de
   iconos y de la barra.

Nombres canónicos actuales (76): `active-window`, `airplane`, `apps`,
`awake`, `balanced`, `battery`, `battery-charging`, `battery-low`,
`behavior`, `bluetooth`, `bluetooth-off`, `brightness`, `calendar`,
`cassette`, `chevron-down`, `chevron-up`, `clipboard`, `code`, `dnd`,
`emoji`, `eye`, `eye-off`, `folder`, `games`, `globe`, `grid`, `keyboard`,
`launcher`, `layout`, `list`, `lock`, `logout`, `mic`, `mic-muted`,
`monitor`, `multimedia`, `music`, `nightlight`, `notifications`, `office`,
`other`, `palette`, `performance`, `pin`, `play`, `power`, `reboot`,
`recent`, `record`, `refresh`, `saver`, `scale`, `screenshot`, `search`,
`settings`, `shutdown`, `sliders`, `star`, `stop`, `suspend`, `sync`,
`system`, `tray`, `update`, `utilities`, `vinyl`, `volume-high`,
`volume-low`, `volume-medium`, `volume-muted`, `wallpaper`, `wifi`,
`wifi-off`, `window`, `wired`, `workspaces`.

### Cuándo usar LineIcon y cuándo un icono de tema o de app

**Usa `LineIcon`** para el cromo y los estados propios de la shell:

- indicadores de barra (red, Bluetooth, batería, perfil de energía, volumen,
  micrófono, actualización);
- botones y acciones de la shell (ajustes, apagado, sesión, cerrar sesión,
  suspender, reiniciar, grabar, detener, captura, buscar, lanzador);
- chevrons, luces nocturnas, brillo, no molestar, mantener despierto y
  cualquier control que deba teñirse con los tokens de `Theme`.

**Usa iconos de tema o de app** (vía `IconResolver.resolved/source` o
`IconResolver.firstOf`) para:

- la identidad de aplicaciones: lanzador, dock, ventana activa, entradas
  `.desktop`, bandeja del sistema y notificaciones de apps;
- tipos de archivo y servicios externos que ya traen su icono en el tema;
- cualquier estado que aún no tenga icono lineal propio: se mantiene la cadena
  semántica de `BarIcons.js` como respaldo de `IconResolver.firstOf`.

No se sustituye el icono de una app por un pictograma lineal genérico ni se
mezclan iconos lineales y rellenos del tema en el mismo control. El respaldo
temático sólo se ve si falta el SVG lineal; nunca se pintan los dos a la vez.

### Qué evitar

- Glifos de Nerd Font, fuentes de iconos, `Theme.fontIcon` y caracteres
  Unicode usados como pictograma.
- Emojis en la interfaz como iconos o indicadores de estado.
- Formas rellenas, siluetas sólidas, `fill` con color, gradientes, sombras,
  filtros, brillos, biseles o iconos multicolor.
- Trazos fuera de 1.7–1.9, terminaciones rectas o en pico, curvas rebuscadas,
  detalles microscópicos o trazos que se pisan y ensucian a 15 px.
- Padding asimétrico en el `viewBox`, iconos descentrados en su círculo o
  fondos circulares descentrados respecto al chip.
- Colores hardcodeados en QML, tintes con `Theme.text`/`Theme.textDim`, o
  duplicar SVG por cada color.
- `QtQuick.Controls`, dependencias externas raras o lógica de estado metida
  dentro del SVG/componente de icono.
- `sudo`, tocar `/usr`, ejecutar la shell real sobre el host, hacer commits o
  editar archivos de otros agentes.
