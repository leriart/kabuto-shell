# AGENTS.md — Guía para agentes en Kabuto Shell

Kabuto Shell es un fork de **Caparazón Shell** (GPL-3.0): una shell de
escritorio hecha con **Quickshell 0.3** y **Qt 6 / QML** para **KDE Plasma 6
Wayland**. Aprovecha KWin, KConfig, PowerDevil, KScreen, KGlobalAccel y el
resto de servicios de KDE; el puente de sistema vive en un backend mínimo en
**Go** (`backend/cmd/`, sin Python de backend). Los identificadores técnicos
usan la marca `kabuto-*` (`kabuto-wm`, `kabuto-shell.service`,
`~/.config/kabuto`, `~/.cache/kabuto`, `KABUTO_*`).

Esta guía reúne las reglas del repositorio, la filosofía de estilo, los
contratos de UI, la arquitectura, la integración con KDE, los fondos, el
visualizador de audio, el instalador, las pruebas y el sistema de iconos.
Léela completa antes de tocar QML, assets, backend, scripts o tests.
[`DESIGN.md`](DESIGN.md) detalla los componentes actuales; si hay dudas, manda
esta guía y los tokens reales de `theme/`.

---

## 1. Reglas del proyecto

### Entorno y host

- **SteamOS es inmutable.** No se toca `/usr`, `/etc`, `/opt` del sistema ni
  se instalan paquetes en el host. Los cambios viven en el repositorio y, como
  mucho, en prefijos de usuario (`~/.local`, `~/.config/kabuto`,
  `~/.cache/kabuto`) a través de los scripts de instalación.
- **Nada de `sudo`, `su` ni escrituras fuera del repo.** Un agente no ejecuta
  instaladores, `systemctl`, `quickshell` real, KWin ni aplicaciones gráficas:
  eso altera la sesión del usuario. Para validar se usan los tests.
- **No se toca el host ni la configuración del usuario** desde pruebas o
  scripts de desarrollo. Si un test necesita archivos, usa `tmp_path` o
  `/tmp/kabuto-tmp`.
- **No hacer commits, push, rebase ni cambios de configuración de git** salvo
  petición explícita. Los agentes dejan los cambios en el working tree para
  que los revise el responsable. No se reescribe historial ni se borran
  cambios ajenos.
- **Respetar la propiedad de archivos.** En trabajos paralelos cada agente
  edita sólo los archivos que tiene asignados. No se tocan README, logo
  (`assets/kabuto-logo.svg`), dock ni `ShellConfigPanel.qml` si son de otro
  agente. Antes de borrar o reescribir algo ajeno, se investiga.
- **Licencia GPL-3.0.** Los assets nuevos deben ser originales o tener
  procedencia compatible; no se copia código ni arte de terceros sin permiso
  ni se mezclan licencias incompatibles (ver §9).

### Arquitectura y convenciones QML

- Entrada: `shell.qml`. Módulos: `modules/bar`, `modules/secondmenu`,
  `modules/appmenu`, `modules/dock`, `modules/notifications`, `modules/music`,
  `modules/icons`, `modules/wallpaper`, `modules/corners`, `modules/touch`;
  tema y disposición
  en `theme/`; componentes reutilizables en `components/`; backend Go en
  `backend/`; recursos de KDE y scripts de apoyo en `integration/`, `scripts/`,
  `packaging/` y `assets/`.
- **Sin `QtQuick.Controls`.** La UI se construye con `QtQuick` básico
  (`Rectangle`, `Text`, `Item`, `MouseArea`, `HoverHandler`, `Grid`, `Column`,
  `Row`, `Flickable`, `ListView`, `GridView`, `Repeater`, `Loader`),
  `QtQuick.Effects` (`MultiEffect`), `QtQuick.Shapes` y `QtQuick.Layouts`
  cuando haga falta, más los componentes propios (`StyledSurface`,
  `HoverChip`, `SegmentedChoice`, `DropdownChoice`, `SettingSwitch`,
  `SettingSlider`, `StepperInput`, `CompactToggle`, `ToggleRow`, `QuickTile`,
  `QuickMiniTile`, `QuickSlider`, `ExpandableBlock`, `ConfigCard`,
  `PillButton`, etc.).
- **El tema es la fuente de verdad.** Colores, tintas, tamaños, radios,
  duraciones y tipografía salen de `theme/Theme.qml`, `theme/ThemeStyle.qml` y
  `theme/StyleProfiles.js`. No se inventan colores hex, sombras, duraciones ni
  animaciones sueltas en un widget.
- **QML no habla directamente con D-Bus ni con KWin.** Las operaciones de
  sistema pasan por los binarios Go (`kabuto-wm`, `kabuto`, `kabuto-state`,
  `kabuto-kde-theme`, `kabuto-kde-wallpaper`, `kabuto-wallpaper`,
  `kabuto-spectrumfeed`, `kabuto-clipboard`, `kabuto-gcal`, `kabuto-lyrics`,
  `kabuto-deps`, `ezku-desktops-daemon`) o por los servicios de Quickshell
  (`Quickshell.Networking`, `UPower`, `Pipewire`, `Bluetooth`, etc.). El
  backend delega en las herramientas y servicios de KDE; no se añade Python de
  backend ni escrituras directas nuevas desde QML.
- Los componentes de `modules/icons` se importan con `import "../icons"`. Si
  se añade un tipo QML nuevo a esa carpeta, hay que **registrarlo en
  `modules/icons/qmldir`** (los imports de directorio con `qmldir` sólo
  exponen los tipos declarados).
- Comentarios y textos de la interfaz en español, breves y útiles. Los
  contratos de formato se prueban en `tests/`; no se debilita una aserción
  para esquivar una regresión: se actualiza el contrato si el requisito cambia
  de verdad.

### Flujo de trabajo

- Antes de editar, identifica el componente canónico más cercano y su
  contrato en `tests/`; comprueba si pertenece a la base (`profileId` `kabuto`
  y tokens `Theme.*`) o a un perfil visual opcional (`StyledSurface`).
- Cambios pequeños y acotados; no mezcles refactors masivos con arreglos de
  comportamiento. Si un requisito elimina una función o documento, actualiza
  contratos y referencias del repositorio a la vez.
- No añadas dependencias externas raras ni código de terceros sin licencia
  compatible y justificación. No copies código de proyectos AGPL (Ambxst).

### Tests

La suite es pytest puro y no necesita levantar la shell. Los binarios Go se
compilan bajo demanda con `scripts/build-backend.sh` o los helpers de
`tests/support/`; para los módulos JavaScript (manifiestos, iconos, lógica de
barra, perfiles, visualizador) se ejecutan con `node` desde tests o harnesses
en `tests/support/`.

Comando de referencia (sin contaminar XDG del host):

```sh
python3 -m pytest -q
```

Para cambios concretos ejecuta al menos los tests de su ámbito:

- UI, menús, temas y perfiles: `test_menus_no_blur.py`,
  `test_menus_animacion.py`, `test_config_panel_design.py`,
  `test_quick_settings_qml.py`, `test_category_rail_contrast.py`,
  `test_theme_tokens.py`, `test_shell_style.py`, `test_menu_surfaces.py`,
  `test_style_profiles.py`, `test_style_selector.py`, `test_shell_shape.py`,
  `test_bar_dock_surfaces.py`, `test_buttons_theme_appmenu_bar_dock.py`,
  `test_buttons_theme_secondmenu_music.py`.
- Iconos y barra: `test_line_icons.py`, `test_bar_icon_wiring.py`,
  `test_bar_icons.py`, `test_battery_indicator.py`, `test_icon_tint.py`,
  `test_icon_names.py`, `test_bar_layout.py`, `test_touch_controls.py`.
- KDE, fondos y backend: `test_kde_theme.py`, `test_wallpaper_qml.py`,
  `test_wallpaper_kde.py`, `test_capabilities*`, `go test ./...` en `backend/`.
- Instalador: `test_distro_kde.py`, `test_steamos_runtime.py`,
  `test_install_compositor_agnostic.py`, `test_theme_install_contract.py`,
  `test_shell_service.py`, `test_launcher_session_env.py`.
- Visualizador: `test_visualizer_qml_contract.py`,
  `test_visualizer_calibration.py`, `test_visualizer_ryoku_math.py`,
  `test_desktop_visualizer.py`, `test_music_runtime_guards.py`.

No edites tests de otro ámbito para hacer pasar el tuyo. Si cambia un
requisito, actualiza el contrato concreto y añade uno de base `kabuto` que fije
tonos, bordes, radios o tiempos. Los tests nunca deben tocar el host ni
ejecutar `systemctl`, `quickshell` real o herramientas que modifiquen la
sesión.

---

## 2. Filosofía de estilo y menús

Kabuto hereda una base visual concreta de Caparazón Shell: **Material 3 opaco
y tonal**, menús sin blur ni degradados, jerarquía por superficies,
tipografía y espaciados consistentes, un solo `Flickable` por panel, hover por
opacidad en dos capas y sombras sólo en recetas permitidas. El perfil
`kabuto` es el contrato canónico de esa base; los demás estilos visuales son
opciones que nunca deben degradarla.

### Principios no negociables

1. **La fuente visual es el tema.** Todo color, radio, duración, tipografía y
   sombra sale de `theme/Theme.qml` y de los tokens de perfil de
   `theme/StyleProfiles.js`. Prohibidos los colores hex, `Qt.rgba()` con
   componentes constantes, `color: "black"/"white"` y las opacidades
   inventadas en QML de UI.
2. **Material 3 opaco por defecto.** Las superficies base son sólidas y
   opacas. La jerarquía se construye con **tono** (`surfaceContainer*`), no con
   cristal, degradados ni sombras. Excepciones deliberadas: fondo ambiental de
   Música, tarjetas tonales translúcidas del héroe de Configs rápidas, blur del
   menú de sesión (`PowerMenu.qml`) y superficies de perfiles visuales
   opcionales.
3. **Sin `QtQuick.Controls`.** Toda la interacción se hace con QML básico y
   los componentes propios listados en §1.
4. **Un solo scroll por panel.** El submenú usa un único `Flickable` con
   `clip: true`, `contentWidth: width`, `contentHeight: body.implicitHeight`,
   `boundsBehavior: Flickable.StopAtBounds` e `interactive: contentHeight > height`.
   Los paneles hijos crecen por `implicitHeight`; prohibido anidar scrolls o
   fijar alturas de contenido como `height: 360` o `Math.max(280, ...)`.
5. **Sin blur de escritorio en AppMenu ni SecondMenu.** `BackgroundEffect`
   sólo se permite en `modules/bar/PowerMenu.qml` (scrim de apagado/sesión).
   AppMenu y SecondMenu no llevan `scrim` ni velo oscuro al abrir.
6. **Hover por opacidad, nunca por color hacia `"transparent"`.** En Qt
   `"transparent"` es negro con alfa 0; interpolar el color pasa por tonos
   negros. Se pintan dos capas (fondo activo y fondo hover) y se anima la
   opacidad con `Theme.durFast` (`Easing.OutQuart`). Al perder una selección,
   el apagado es inmediato (`duration: 0` cuando no está activo).
7. **La sombra es una receta, no una decoración.** Sólo hay tres recetas
   válidas en la base:
   - tarjeta de menú (AppMenu / SecondMenu): `MultiEffect` con `blurMax: 16`,
     `shadowEnabled: true`, `shadowOpacity: 0.38`, `shadowBlur: 0.5`,
     `shadowScale: 0.97`, desplazamiento vertical `16`, sin animar la sombra;
   - barra/dock: `blurMax: 32`, `shadowColor: Theme.shadowColor`,
     `shadowOpacity: Theme.shadowOpacity`, `shadowBlur: Theme.shadowBlur`,
     `offsetY: 2`;
   - burbujas contextuales de bandeja/dock: `shadowOpacity: 0.20`,
     `shadowBlur: 0.32`, `offsetY: 3`.
   Tarjetas, tiles, filas y controles **no** llevan sombra.
8. **Bordes sólo donde separan de verdad.** `ConfigCard`, el raíl y los chips
   se separan por tono, sin borde. La tarjeta de menú lleva contorno de 1 px
   `Theme.m3OutlineVariant`; los flotantes (`FloatingMenu`,
   `DropdownChoice`, `TileMenu`, diálogo de calendario) llevan borde de 1 px
   `Theme.m3Outline`; el foco de búsqueda/desplegable abierto usa 1 px
   `Theme.m3Primary`. Las burbujas de bandeja/dock no llevan borde.
9. **Interacción honesta.** Un clic cambia selección/estado; `Aplicar`
   confirma cambios persistentes; los mensajes de estado van al final del panel
   (`m3Error` para error, `Theme.textDim` para aviso). No se añaden sonidos,
   vibraciones ni animaciones fuera de `Theme.durFast`/`Theme.dur` sin
   justificarlo en un test.
10. **Iconografía.** Ver §8: cromo y estados propios de la shell con
    `LineIcon`/SVG lineales-kanji; iconos de apps y temas externos con
    `IconResolver`; nunca mezclar ambos en el mismo control.

### 2.1 Los tres ejes de Apariencia

`theme/ThemeStyle.qml` y `modules/secondmenu/AppearancePanel.qml` (con
`FormaPanel.qml` y `StyleProfilesPanel.qml`) separan tres ejes independientes:

| Eje | Archivo / estado | Qué puede cambiar | Qué NO puede cambiar |
|---|---|---|---|
| **Paleta** | `ThemeStyle.style` (`material`, `oled`, `perla`, `ghost`, `mamba-negra`), `ThemeStyle.paletteSource` | Los 17 roles M3 de `MatugenPalette` (`surface*`, `fg*`, `outline*`, `primary`, `error`…) | Forma, perfil visual, opacidad base |
| **Forma** | `ThemeStyle.shapeBar/shapeDock/shapeCorners/shapeNotch` + `ThemeStyle.screenCorners` | Geometría de barra (`lip`/`contained`/`pill`), dock (`default`/`floating`/`integrated`), notch táctil (`lip`/`contained`/`pill`; `auto` sigue a la barra), esquinas (`round`/`square`/`cut`) y cuñas de esquina de pantalla (`screenCorners`, sólo con radio > 0 y sin `cut`) | Colores, superficies, tipografía |
| **Estilo visual** | `ThemeStyle.profile` + `theme/StyleProfiles.js` (12 perfiles) | Superficies (`solid/linear/radial/halftone`), opacidad de fondo, bordes, sombra, tipografía, forma por defecto de barra/dock | La paleta elegida (salvo perfiles con paleta propia declarada), la Forma sobrescrita, los datos/CLI |

**Regla de oro:** `profileId == "kabuto"` (por defecto) es la base canónica.
Cualquier diferencia visual en `kabuto` sin overrides de Forma es un bug de
fidelidad. Los otros 11 perfiles (`dotsquared`, `frutiger-aero`,
`frutiger-aqua`, `gnome`, `liquid-glass`, `manga`, `retro`, `lithic`,
`material`, `adwaita`, `fluent`) son estilos opcionales que pueden usar
degradados, halftone, cristal, cortes a 45° y sombras duras; no deben
contaminar la base ni obligar a los componentes base a depender de
`StyledSurface`. Los nombres visibles de los cuatro lenguajes son **Lithic,
Material, Adwaita y Fluent** (sin prefijo «Ryoku»; `ryoku-*` sólo se acepta
como alias legacy al leer `style.json` o la CLI).

`components/StyledSurface.qml` es el pincel de los perfiles y de las vistas
previas. Variantes semánticas: `bg`, `popup`, `bar`, `dock`, `rail`, `card`,
`chip`, `pane`, `common`, `focus`, `primary`, `primaryFocus`, `internalbg`.
Propiedades: `variant`, `radius` (`-1` usa el del perfil), `color` opcional,
`showBorder`, `borderWidth`/`borderColor`, `profileId` para vistas previas,
`lip`/`lipSide` para la silueta Labio. La opacidad se aplica sólo al fondo: los
hijos nunca se atenúan. Sombras y glow viven en `MultiEffect` de los
componentes, no en `StyledSurface`. En `kabuto`, `focus` e `internalbg` deben
resolver a `surfaceContainerHighest` (`Theme.chipHover`) y `popup` lleva borde
1 `outlineVariant`; `primary`/`primaryFocus` usan `primary` y `fgPrimary`.

### 2.2 Color (tokens de `Theme.qml`)

Todos los valores son **100 % opacos**:

| Rol M3 (`Theme.`) | Alias / uso | Uso canónico |
|---|---|---|
| `m3Surface` | — | Superficie más baja de la paleta; los paneles usan `Theme.surface` |
| `m3SurfaceContainerLowest/Low` | — | Tonos bajos; no abusar en tarjetas |
| `m3SurfaceContainer` | `Theme.surface` | Relleno de barra, dock, tarjeta de menú, burbuja de bandeja/dock |
| `m3SurfaceContainerHigh` | `Theme.chip` | Tarjetas (`ConfigCard`), raíl, chips, tiles, búsqueda, pestañas, `QuickSlider` |
| `m3SurfaceContainerHighest` | `Theme.chipHover` | Hover de chips/filas, fondo interior de controles sobre tarjeta |
| `m3OnSurface` | `Theme.text` | Texto principal, títulos, valores |
| `m3OnSurfaceVariant` | `Theme.textDim` | Texto secundario, notas, etiquetas, placeholders |
| `m3Primary` | — | Acento: selección, relleno activo, foco, progreso, iconos activos |
| `m3OnPrimary` | — | Texto/icono sobre `m3Primary` |
| `m3Secondary` | — | Degradado de vista previa de Ventanas; detalles |
| `m3Tertiary` | — | Acento terciario (espectro, detalles) |
| `m3Outline` | — | Borde 1 px de flotantes y menús contextuales |
| `m3OutlineVariant` | `Theme.hairline` | Contorno de tarjeta de menú, separadores de 1 px, pistas de sliders, foco de campos |
| `m3Error` | — | Error, batería crítica, acción destructiva |
| `m3ErrorContainer` / `m3OnErrorContainer` | — | Estado de grabación / avisos de error |

- `Theme.surfaceItemColor(variant)` da la tinta correcta sobre las superficies
  de control (`primary`, `focus`, `internalbg`…); úsalo en lugar de fijar
  `m3OnPrimary`/`text` a mano cuando la superficie puede venir de un perfil.
- `Theme.lightSurface` detecta superficies claras. Tintes de icono:
  `Theme.iconTint`, `Theme.iconTintMuted`, `Theme.iconTintHover`,
  `Theme.m3OnPrimary` o `Theme.m3Error`; nunca `Theme.text`/`TextDim`.
- Excepciones admitidas: datos externos de color (por ejemplo color de un
  calendario en `CalendarLinkDialog.qml`), paletas propias de perfiles en
  `StyleProfiles.js` y los assets SVG del tema KDE. En el resto de QML, sólo
  tokens y derivaciones `Qt.alpha/Qt.darker/Qt.lighter` de tokens.

### 2.3 Tipografía y métricas

- Familias: `Theme.fontUI` (`Noto Sans Display`), `Theme.fontJP`
  (`Noto Sans CJK JP`), `Theme.fontSerif` (`Noto Serif`), emojis con
  `Noto Color Emoji`; despedida de `PowerMenu` con `Noto Serif CJK JP`. Un
  perfil visual puede declarar otra familia, pero `kabuto` mantiene éstas.
- Tamaños de referencia: 10 px notas/etiquetas de sección; 11 px etiquetas y
  subtítulos; 12 px controles y botones; 13 px texto general; 14 px título de
  `ConfigCard` (`DemiBold`); 15 px cabecera de categoría; 16–17 px títulos de
  panel; 19–20 px usuario/detalle; 46 px reloj de Calendario; 56 px
  `Font.Black` reloj del héroe. Pesos: `Normal` texto corrido, `Medium` nombres
  y filas, `DemiBold` cabeceras/etiquetas/valores, `Bold` títulos de detalle,
  `Black` sólo reloj grande. `elide: Text.ElideRight` y
  `wrapMode: Text.WordWrap` en textos que puedan crecer.
- Métricas base: `barHeight: 40`, `dockHeight: 52`, `dockHotEdge/barHotEdge: 16`
  (táctil), `radius: 16`, `radiusTop: 18`, `padH: 14`, `barWidthFrac: 0.88`,
  `shadowPad: 12`, spacing de dock 6; `AppMenu` tarjeta
  `min(860, max(640, 60 % pantalla))` × `min(620, max(460, 62 %))`;
  `SecondMenu` `min(800, max(620, 55 %))` × `min(550, max(430, 70 %))`; raíl
  `railWidth: 60`/`railInset: 8` (44 px visibles), radio 18; `contentArea`
  márgenes izquierdo 20+railInset, derecho 20, arriba/abajo 18.
- Forma: tarjeta de menú radio 24, `Theme.surface`, borde 1
  `m3OutlineVariant`, sombra de receta; raíl radio 18, `Theme.chip`, sin borde;
  `ConfigCard` radio `Theme.radiusCard` (16 en `kabuto`), sin borde ni sombra,
  padding lateral 16, cabecera top 14, hueco 8, fondo 14, `contentSpacing: 8`;
  `ConfigIcon` badge 34×34 radio 11 `m3Primary`, icono 18
  `m3OnPrimary`; búsqueda de AppMenu alta 46 radio 23; pestañas 38/19 dentro
  de caja 46; chips de alcance 26/13; fila de lista 52 radio 12; `AppTile`
  106×108; detalle AppMenu radio 18; `FloatingMenu` radio `Theme.radius + 4`,
  borde 1 `m3Outline`; `PowerMenu` iconos 150 px, hit 128×128, `Row spacing
  36`, sin círculo de fondo; `DockApp` 44×44 con icono 29 px y contenedor
  táctil; `MusicWidget` 256×42 radio 12; `NotificationChip` radio 9 horizontal
  y círculo 26 vertical; `NotificationHistory` tarjeta radio 16 `Theme.chip`.
- Controles compartidos: `DropdownChoice` cabecera 30/26 radio 10/8,
  `internalbg` con borde 1 (`m3OutlineVariant` cerrada, `m3Primary` abierta),
  lista `variant: "popup"` radio `Theme.radius + 4`, borde 1 `m3Outline`,
  padding 8, máximo 6 filas visibles, `z: 80`, apertura en fundido 220 ms
  `OutQuart` sin escala ni deslizamiento; `SegmentedChoice` alto 44 (compacto
  24), activo `primary`, inactivo `internalbg`, `showBorder: false`;
  `SettingSwitch` fila 46 (compacta 30/24), pista 38×22 (34×20) `primary`
  activo/`chip` inactivo; `SettingSlider` fila 34 (compacta 23), pista 6 (4)
  `m3OutlineVariant`, relleno `m3Primary`, asa 14 (12); `StepperInput` 108×30
  (48×24); `CompactToggle` 28 alto; `ToggleRow` 54 alto; `QuickSlider` 62 alto
  radio `Theme.radius`; `QuickTile` 56 alto; `PillButton` 34 alto radio
  `height/2`; `ExpandableBlock` un solo `progress` para alto y opacidad,
  `clip: true`, sin desplazamiento vertical.
- Los paneles host son `Item`/`Flickable` con `width: parent.width` y
  `height: loader.item ? loader.item.implicitHeight : 0` (o el alto visible del
  propio panel si gestiona su scroll); nunca alturas fijas para contenido.

### 2.4 Composición de pantalla y accesibilidad

1. Fondo de tarjeta de menú: `Theme.surface`, borde 1 `m3OutlineVariant`,
   radio 24, sombra de receta (§2.7).
2. Contenido sobre tarjeta: `Theme.chip` para tarjetas/tiles/raíl;
   `Theme.chip`/`chipHover` para filas y chips; `m3Primary` para selección o
   acción principal; `m3SurfaceContainerHighest` para selección fuerte sin
   acento.
3. Jerarquía de texto: título 14–20 `DemiBold`/`Bold`; secciones 10–11
   `DemiBold`/`Medium` `textDim`; cuerpo 11–13; ayudas 10 `textDim`. No más de
   dos tamaños dominantes por tarjeta.
4. Densidad: padding de tarjeta 14–16; separación entre tarjetas 8–12; entre
   controles 8; filas 28–52 según contexto. Los objetivos táctiles (≥36 px)
   son áreas de impacto; no agrandar glifos/radios base sin justificarlo.
5. Iconos: 18 en chips/tiles, 16 en filas, 14–15 en botones pequeños, 24 en
   cabeceras, 42–50 en AppTile/detalle; siempre centrados con
   `anchors.centerIn: parent`.
6. Responsive: la tarjeta crece con la pantalla; textos con `elide`,
   controles con `Layout.fillWidth` antes que anchos fijos.
7. Accesibilidad visual: foco con 1 px `m3Primary`; deshabilitado con
   `opacity` 0.35–0.55; nunca comunicar estado sólo con movimiento.

### 2.5 Movimiento

Las curvas replican el lenguaje de **AmBXST** (`tests/test_animation_curves.py`):

- **`OutQuart`**: curva estándar para opacidad, color, hover, tamaño, posición,
  listas, controles, sliders, menús y cierres.
- **`OutBack`**: pops/escala de apertura (con `easing.overshoot` 1.02–1.2
  según el caso).
- **`OutCubic`**: reservado al deslizamiento de barra y dock; no usar en UI
  normal.
- **`InOutSine`**: bucles ambientales/Ken Burns; **`OutQuad`/`InOutQuad`**:
  oscilaciones cortas (wobble de iconos, campanas).
- No se usan `InCubic` ni `OutQuint` en la UI normal.

| Uso | Valor |
|---|---|
| `Theme.durFast` | 130 ms `OutQuart` (hover, toggles, chips, color de controles) |
| `Theme.dur` | 220 ms `OutQuart` (flotantes, dropdown, pliegues) |
| `animOpen` / `animClose` | 260 ms / 170 ms; `closeTimer.interval = animClose + 20` |
| Tarjeta AppMenu/SecondMenu | Sólo fundido de opacidad: apertura 200 ms, cierre `animClose`, `OutQuart`; ventana retenida con `closing` + `closeTimer`; sin `Translate` ni escala |
| PowerMenu | Fundido + `MultiEffect blur` progresivo (`entryBlur 1→0`), sin `Translate` de entrada; scrim suave sobre escritorio desenfocado; despedida en fundido `OutQuart` sin escala |
| Tiles AppMenu / raíl SecondMenu | Ola de fundido (`index * 10 ms` con tope 150 ms) y cascada de raíl (`index * 45 ms`); sólo opacidad |
| `FloatingMenu`, `DropdownChoice`, `TileMenu` | Sólo fundido de opacidad 220 ms `OutQuart`, `visible: opacity > 0`; sin escala ni deslizamiento vertical |
| Tarjetas/chips de barra | Fundido en su posición; `closing` mantiene ventana `Theme.dur + 20 ms` |
| Menús de bandeja/dock | Fundido `Theme.dur` `OutQuart`, `closing` + `closeTimer` (`Theme.dur + 20 ms`) |
| `CalendarLinkDialog` | Velo y tarjeta con fundido `Theme.dur` `OutQuart`, sin desplazamiento ni escala |
| Tema automático | Revisión cada 30000 ms: mañana Perla (6–12), tarde Material (12–19), noche OLED (19–6) |

La aparición de menús/overlays es sólo fundido también a nivel compositor: las
superficies layer-shell usan `WlrLayershell.namespace: "utility"`, nunca
`"notification"`, porque KWin 6.7 trae `slidingnotifications` activo por
defecto y desliza con un muelle las ventanas `Notification` y
`CriticalNotification` al mapearlas. `utility` queda fuera del `WindowHeap` de
Overview y no lo capturan `slidingnotifications` ni `fadingpopups`.

### 2.6 Patrones de barra, dock, sesión y notificaciones

- **Barra (`modules/bar/Bar.qml`)**: `PanelWindow` en los cuatro bordes;
  acabado sólido Material 3, sin blur ni borde; la ventana cubre todo el
  monitor y la superficie visible usa `barWidthFrac` centrado con
  `sideMargin` en las tres formas (`lip`, `contained`, `pill`; 1.0 en Modo
  Marea). `lip` usa labio cóncavo (`radiusTop 18` en el filo, `radius 16` en
  esquinas interiores), `contained` = `min(radius, 12)`, `pill` =
  `round(barHeight/2)`; `shapeSideInset = 0`, `shapeEdgeInset` 0 en `lip` y 4
  en `contained`/`pill`; extremos del carril con `sideMargin + radiusTop +
  padH` (labio) o `sideMargin + 8` (`compactEdgePadding`, no labio). Los
  grupos se centran en `barCenterY`, no en el frame con sombra. Botones
  28×26 con círculo 26×26 centrado, icono 15; `Workspaces` pastillas 26×26
  con halo `m3Primary` en el activo; el reloj se centra en la caja de la barra
  y no lo desplazan notificaciones ni módulos. El auto-ocultado de barra y
  dock (`BarSmartHide.js`/`DockSmartHide.js`) sólo mira la geometría real de
  una ventana normal visible de la misma salida y escritorio que toque o
  invada su superficie (`smartHideMargin: 0`); `windowAppIds` o ventanas sin
  geometría nunca los ocultan.
- **Dock (`modules/dock/Dock.qml`)**: `PanelWindow` en los cuatro bordes;
  variantes `default` (labio), `floating` (superficie separada con lift
  `clamp(margin+2, 6, 10)` y radio `min(dockHeight/2, radius+4)`) e
  `integrated` (dock pegado al filo con `StyledSurface`; pendiente dibujarlo
  dentro de la barra). `DockApp` 44×44 con icono 29 px resuelto con
  `IconResolver.appIcon()` contra índice de temas/Apps, `Image` `sourceSize
  128` + `smooth`/`mipmap` dentro de un `Item` con `MultiEffect` de recolor.
  Hover `scale 1.07`, `y -1`, halo sólo en hover; punto de app abierta 4 px;
  contador sólo si hay más de una ventana. El recoloreado fraccional
  (`DockRecolor.js`) es opcional (`dockRecolor`/`dockRecolorStrength`).
- **Esquinas (`modules/corners/ScreenCorners.qml`)**: una `PanelWindow`
  overlay por monitor con cuatro cuñas inversas de tamaño `Theme.roundness + 4`
  y color `Theme.screenCornerColor`; activas con `ThemeStyle.screenCorners`,
  ocultas si `roundness === 0` o `corners === "cut"`, nunca con hex.
- **PowerMenu (`modules/bar/PowerMenu.qml`)**: overlay con
  `BackgroundEffect.blurRegion` deliberado y scrim tokenizado; acciones
  circulares sin tarjeta ni etiqueta, icono 150 px (`implicitSize`), hit
  128×128, `Row spacing 36`; icono `iconTintMuted` en reposo y `m3Primary` en
  hover; sin círculo de fondo; despedida en serif CJK JP con retención y
  fundido.
- **Esquina activa (`modules/appmenu/CornerTrigger.qml`)**: overlay de
  12×12 px en la esquina inferior izquierda de cada monitor, capa `Overlay`,
  `namespace: "utility"`, sin foco ni teclado; 160 ms de permanencia o toque
  emiten `triggered` (con rearme al salir del área). Apagada por defecto en
  `ShellLayout.hotCorner` (`display.json`); `shell.qml` la desactiva con
  menús abiertos o apps de captura y abre `appMenuState` en esa pantalla.
- **Pomodoro (`theme/PomodoroTimer.qml`, `modules/secondmenu/PomodoroCard.qml`)**:
  singleton persistente en `~/.config/kabuto/pomodoro.json` mediante
  `kabuto-state merge`; la matemática pura vive en `theme/PomodoroMath.js`
  (fases Enfoque/Descanso encadenadas, 25/5 min por defecto, tiempo calculado
  contra marca de tiempo para sobrevivir suspensión/reinicio). `shell.qml`
  reproduce `phaseFinished` con `playEventSound`; la píldora de Configs
  rápidas comparte `pomodoroMenuOpen` con los demás flotantes del panel.
- **Modo touch/handheld (`theme/HandheldMode.qml`, `modules/touch/WindowNotch.qml`,
  `modules/touch/WindowSwitcher.qml`)**:
  singleton persistente en `~/.config/kabuto/handheld.json` vía
  `kabuto-wm handheld` (`enabled`, `side`, `tiling`; mosaico activo por
  defecto). En modo touch, `WindowNotch` sólo se mapea en la pantalla de la
  ventana activa (`activeOutput`/`windows`; nunca en monitores vacíos ni con
  el escritorio enfocado) y se comporta como panel lateral de móvil: en
  reposo deja un asa fina en el borde; tocarla o deslizar hacia dentro lo
  despliega, y se recoge deslizando hacia fuera, con su botón dedicado de
  ocultar o tras `touchRevealHold`. El grosor del notch coincide con el mayor
  de barra/dock (escala de `dock.json` incluida) y los botones táctiles se
  derivan de ahí (`notchMetrics`): ventanas abiertas (abre `WindowSwitcher`,
  que enfoca la ventana exacta vía `kabuto-wm window-focus <uuid>`),
  minimizar, maximizar/restaurar y cerrar (`kabuto-wm window-control`). No
  lleva botones de lanzador ni de Configs; se
  oculta en pantalla completa y con menús abiertos. Su superficie usa la
  variante `dock` del perfil con la misma receta de sombra `MultiEffect` que
  barra/dock, repinta al remapearse o desplegarse si el estilo cambió mientras
  estaba oculta, y usa las formas de Apariencia → Forma → «Notch
  táctil» (labio, contenida o píldora; `shapeNotch` en `style.json`, `auto`
  sigue a la barra). `AppMenu` y `SecondMenu` crecen al 94 % de la pantalla
  con raíl de 84 px y `RailButton` pasa a 48×48. El interruptor y el lado del
  notch viven en Configs de Kabuto Shell → «Modo touch / handheld». El CLI
  unificado expone
  `kabuto handheld [status|--json|on|off|toggle|side left|right|tiling on|off|apply]`.
- **Buscador del menú central**: prefijos `<` emojis, `=` calculadora, `>`
  portapapeles, `/` archivos y `:` acciones del sistema. El catálogo cerrado
  vive en `modules/appmenu/LauncherActions.js` (sólo `kabuto-wm`/`kabuto`,
  sin `sudo` ni comandos destructivos); las capturas cierran los overlays y
  esperan 0.25 s antes de lanzar `kabuto-wm screenshot`; los resultados
  `kind: "system"` pintan `LineIcon`.
- **Notificaciones**: `NotificationChip` en barra (`StyledSurface` `chip`,
  radio 9 horizontal / círculo 26 vertical, `width: active ? min(260,
  content.implicitWidth + 16) : 0`, entrada 280 ms `OutBack` / salida 150 ms,
  `scale 0.84 + 0.16 * presence`, desplazamiento 6 px, `Esc`/clic descarta,
  expiración respeta el D-Bus con 5 s por defecto y se pausa al hover);
  `NotificationHistory` con "No molestar" y "Limpiar"; servidor único en
  `shell.qml`; No molestar suprime el chip pero conserva el historial.
- **Configs y hosts**: los paneles de categoría son `Item`/`Flickable`; el
  menú secundario es dueño del único scroll visible de cada categoría. Hosts
  con `Loader` e `implicitHeight`; los diálogos modales usan superficie de
  tarjeta, borde 1 `m3Outline`, radio 24, velo tokenizado y botones del mismo
  lenguaje que `PillButton`.

### 2.7 KWin y superficies layer-shell

KWin crea una `LayerShellV1Window` por superficie `zwlr_layer_shell_v1` y
decide su tipo con `scopeToType()` (`src/layershellv1window.cpp`); el scope
del protocolo es `WlrLayershell.namespace` en Quickshell. Valores reconocidos
en KWin 6.7:

- `dock`: barra y dock; `Dock` nativo, fuera del `WindowHeap`.
- `utility`: menús, overlays, esquinas, `CornerTrigger.qml`,
  `WindowNotch.qml`, `WindowSwitcher.qml`, `PowerMenu.qml`, `BarPopup.qml`, `TrayMenu.qml`,
  opciones de `Clock.qml`, ventana `keepAwakeWindow` de `shell.qml`,
  visualizador y capa de fondo. Máscara 0 en el `WindowHeap`, fuera de
  `slidingnotifications` y de `fadingpopups`. La barra dinámica y el dock
  revelados al tacto permanecen `touchRevealHold` (12 s) y se recogen antes
  al tocar fuera mediante una capa `utility` cuya máscara excluye la propia
  barra/dock.
- `notification` / `crititical-notification` (sic en KWin): **no usar**;
  KWin 6.7 activa `slidingnotifications` por defecto y las desliza con un
  muelle al mapearlas/desmapearlas.
- `dialog`: entra en el `WindowHeap` (`0x2`) y colapsa con `skipSwitcher=true`;
  no usar en superficies de la shell.
- `desktop`: reservado al fondo; no usar en widgets (bug KWin 525792).
- `tooltip`, `on-screen-display`, `splash`: tipos especializados que
  `fadingpopups` puede animar; no se usan en el cromo.
- Cualquier otro (incluido `"quickshell"` por defecto) cae a `Normal` y entra
  en el `WindowHeap` de Overview.

Todos los `PanelWindow` del repo deben declarar un scope reconocido y los
menús emergentes (`DockMenu`) son `PopupWindow`, no layer-shell. El efecto
Overview dibuja los paneles `Dock` con un `Repeater`/`WindowThumbnail` y los
desvanece; la petición de mostrarlos dentro de Overview sigue abierta en el
bug 489791 de KWin. Un shell externo no puede mantener su barra visible dentro
de Overview sin un efecto KWin propio. Las reglas KWin no cambian el
`WindowType` ni el filtro del heap y los scripts KWin no exponen el estado de
Overview. `PowerMenu.qml` y `WallpaperLayer.qml` usan `utility` para no entrar
en el heap ni disparar `slidingnotifications`.

---

## 3. Tema y perfiles visuales

- **`ThemeStyle`** (`theme/ThemeStyle.qml`) persiste el estilo de color, el
  perfil visual, la fuente de paleta (`accent`/`wallpaper`), forma y
  `screenCorners` en `~/.config/kabuto/style.json` con escritura atómica.
- **Paletas**: `material`, `oled`, `perla`, `ghost`, `mamba-negra`; el modo
  automático elige por hora. `MatugenPalette` lee la paleta correspondiente
  (`colors*.json`); si no existe, usa el fallback del tema.
- **Perfiles**: `theme/StyleProfiles.js` es un módulo puro (sin QML ni
  archivos) con 12 perfiles y superficies por variante. `StyledSurface` y
  `Theme.qml` consumen esos datos. `kabuto` es la base canónica; los 11
  restantes son opt-in. Los perfiles con `corners: "cut"` usan chaflanes a
  45° (`chamferPath`) en lugar de radio; `lip` dibuja la silueta Labio.
- **Colores de perfil**: cada perfil declara paleta dinámica o fija y los roles
  derivados (`surface`, `surfaceVariant`, `surfaceTint`, `over*`,
  `*Container`, `*Fixed`). No añadas roles nuevos sin actualizar
  `StyleProfiles.js`, `Theme.qml`, las vistas previas y los tests.
- **Reglas de UI**: no uses colores de un perfil directamente en un widget;
  usa tokens o `StyledSurface` con la variante semántica. Los degradados,
  halftone, cristal y sombras duras son sólo de perfiles opcionales y vistas
  previas; nunca de la base `kabuto`.
- **Selector**: Apariencia reúne **Forma**, **Estilo visual** y **Paleta** en
  tres pestañas independientes. Cambiar una no debe modificar las otras.
- **Fondos**: `theme/WallpaperSettings.qml` guarda `~/.config/kabuto/wallpaper.json`
  (carpetas elegidas por el usuario, sin rutas por defecto en código; se
  añaden/quitan con selector nativo `kdialog`/`zenity`). El motor QML
  (`modules/wallpaper/`) pinta una `PanelWindow` por monitor en
  `WlrLayer.Background` (en Plasma `WlrLayer.Bottom`) con dos capas A/B,
  transiciones `fade`/`zoom`/`slide`, Ken Burns opcional, imágenes, GIF y
  vídeo silenciado con `MediaPlayer`/`VideoOutput`; la entrante entra con
  `OutQuart` y zoom `0.97→1` `OutBack`, asentamiento de 120 ms y seguridad de
  3000 ms. Sin fotograma negro entre cambios, sin varios decodificadores 4K en
  paralelo y sin blur de pantalla completa por fotograma. `kabuto-wallpaper`
  escanea carpetas/miniaturas y extrae paletas; `ThemeStyle.paletteSource`
  elige `accent` o `wallpaper`.

---

## 4. KDE Plasma 6: tema global, fondos y scope

- **Tema global**: `integration/kde/` contiene los recursos fuente para los
  temas **Kabuto**, **Kabuto Claro** y **Kabuto Perla** (`org.kabuto.shell.desktop`,
  `org.kabuto.shell.light.desktop`, `org.kabuto.shell.perla.desktop`), temas
  Plasma `kabuto`/`kabuto-light`/`kabuto-perla`, decoraciones Aurorae
  `Kabuto`/`KabutoLight`/`KabutoPerla` y esquemas `Kabuto*.colors`. Se
  materializan al instalar desde `integration/kde/upstream/colloid/`
  (Colloid KDE, GPL-3.0; conservar licencia, `AUTHORS` y `SOURCE.md`), con
  variante sólida, sin blur, metadatos Plasma 6 y recolor desde la paleta
  activa.
- **`kabuto-kde-theme`** (backend Go) instala los temas en
  `$XDG_DATA_HOME`, sincroniza `Kabuto.colors`, los SVG de `kabuto`/`Kabuto`,
  `kdeglobals` y el tema de apps, y aplica el tema sin `sudo`. Comandos:
  - `kabuto-kde-theme --install --sync` instala y sincroniza;
  - `kabuto-kde-theme --sync` regenera tras cambiar paleta/fondo;
  - `kabuto-kde-theme --apply` aplica a la sesión (variantes con
    `--variant light`/`perla`); `--apply --no-apply`/`KABUTO_NO_SYSTEMCTL=1`
    evita herramientas externas y escribe sólo archivos;
  - `kabuto-kde-theme --uninstall` retira sólo los archivos del tema y no toca
    `kdeglobals` ni otros ajustes.
  `install.sh` ejecuta `--install --sync --no-apply` y copia
  `integration/kde/` dentro de la shell instalada para resincronizar después.
- **Formato Plasma 6**: `metadata.json` KPackage (`Plasma/LookAndFeel`,
  `X-Plasma-APIVersion: "2"`), `contents/defaults` con KConfig
  (`[kdeglobals][General] ColorScheme=Kabuto`, `[plasmarc][Theme]`,
  iconos `Papirus-Dark`, cursor, sonido, `kwinrc`/`kdecoration` Aurorae,
  `ksplashrc`), temas Plasma con `widgets/`, `dialogs/`, `icons/`, y Aurorae
  con `decoration.svg` + `metadata.json`/`metadata.desktop`; los SVG usan
  clases `ColorScheme-*` y el sincronizador actualiza los respaldos.
- **Fallbacks**: si falta Colloid no se escribe un tema a medias; iconos
  `Papirus-Dark` → `Papirus` → `breeze-dark` → `breeze` → `Adwaita` →
  `hicolor` (oscuro) y su cadena equivalente clara/Perla; punteros
  `breeze_cursors` → `Adwaita` → `breeze`; sonidos `ocean` → `oxygen` →
  `freedesktop` → `breeze`; tema Plasma/widgets al `default` del sistema;
  colores dinámicos por `ColorScheme-*` con respaldo estático; Aurorae y
  splash vuelven a Breeze/por defecto si faltan. El splash `Splash.qml` sólo
  usa `QtQuick` + `org.kde.kirigami`, entrada 120 ms, anillo 900 ms, barra
  100 ms, sello SVG `assets/kabuto-logo.svg` en `images/kabuto.svg`.
- **Plugin de fondos**: `integration/kde/plasma/wallpapers/org.kabuto.shell.wallpaper/`
  es un plugin QML propio (`org.kabuto.shell.wallpaper`) que pinta la imagen
  fija o el primer fotograma como respaldo; el motor QML de la shell
  (`WallpaperLayer.qml`) pone la animación encima y es el único decodificador
  animado. `kabuto-kde-wallpaper` aplica el fondo de `wallpaper.json` vía
  `org.kde.plasmashell.evaluateScript` (`qdbus6`/`gdbus`/`dbus-send`), no toca
  nada fuera de Plasma ni con `KABUTO_NO_KDE_WALLPAPER=1`, y sincroniza
  `kscreenlockerrc` (`[Greeter]`/`org.kde.image`) conservando el resto del
  archivo: imagen original, GIF con `ForceImageAnimation=true` o primer
  fotograma cacheadode vídeo; `--print-script`/`--dry-run` no escriben. Sin el
  plugin cae a `org.kde.image` con el primer fotograma cacheado (fallback).
- **Modo handheld y mosaico KWin**: `integration/kwin/kabutohandheld/` se
  instala en `$XDG_DATA_HOME/kwin/scripts/kabutohandheld/`; `kabuto-wm
  handheld --set` escribe `handheld.json`, sustituye `__TOUCH_MODE__` y
  `__TILING_ENABLED__` en una copia temporal y carga el script
  «kabuto-handheld» por D-Bus (`loadScript`/`start`). Con modo touch pone
  `noBorder` a las ventanas normales (los controles quedan sólo en el notch)
  y las restaura al apagarlo; con mosaico reparte las ventanas visibles por
  monitor/escritorio con un árbol dwindle (cada ventana nueva divide la
  enfocada por su lado más largo, huecos de 8 px) y recoloca al cerrar,
  minimizar, maximizar o cambiar de escritorio. `kabuto-wm window-control
  <minimize|maximize|close>` carga `modules/bar/KWinActiveWindowAction.js`
  para el notch; el puente de ventanas publica `uuid`, `maximized` y
  `fullScreen`. `kabuto-wm window-control <minimize|maximize|close>` actúa
  sobre la ventana activa y `kabuto-wm window-focus <uuid>` enfoca (y
  restaura si estaba minimizada) una ventana concreta desde el selector.
- **Variables de entorno de diagnóstico**: `KABUTO_NO_SYSTEMCTL=1`,
  `KABUTO_NO_KDE_WALLPAPER=1`, `KABUTO_KDE_ICON_THEME`,
  `KABUTO_KDE_CURSOR_THEME`, `KABUTO_KDE_SOUND_THEME`, `KABUTO_KDE_SOURCE`.
- **Integración general**: QML consume estado de KDE sólo a través de los
  binarios Go; el backend delega en KWin/KScreen/KConfig/PowerDevil/
  KGlobalAccel/Spectacle/powerprofilesctl/steamosctl/plasma-apply-*. No se
  duplican watchers ni se habla D-Bus desde QML. Las operaciones de escritura
  son atómicas y respetan XDG/permisos. No portar Klipper, Akonadi/KOrganizer
  ni daemons PIM pesados; el portapapeles y calendario propios ya cubren la
  función con archivos JSON/ICS locales.

---

## 5. Tema de aplicaciones y accent-theme

- `integration/theme/accent-theme*.toml` y `templates/`/`templates.d/` de
  `integration/theme/app-theme/` definen las plantillas de apps (GTK3/GTK4,
  Qt5ct/Qt6ct, Kvantum config/SVG) y las cinco paletas de la shell.
- `install.sh` registra las plantillas con `accent-theme` y valida los tokens
  requeridos (`integration/theme/required-tokens.txt`). En Plasma el tema
  global y el de apps se sincronizan con `kabuto-kde-theme --sync`; los SVG
  generados y las plantillas no deben introducir acentos heredados de Breeze.
- No se escriben archivos de tema directamente desde QML; `ThemeStyle` y
  `MatugenPalette` leen las paletas generadas en `~/.cache/kabuto/colors*.json`.
- Los fallbacks de tema de apps/ventanas deben seguir funcionando sin
  `accent-theme` o sin KDE (paleta de reserva del tema).

---

## 6. Visualizador de audio, cava y espectro

### Visualizador de 17 estilos

- El visualizador de fondo de Kabuto (`modules/music/visualizer/`,
  `modules/music/DesktopVisualizer.qml`, `modules/music/MusicSettings.qml` y
  la tarjeta Configs → Visualizador de audio) adapta el visualizador de
  escritorio de **Ryoku** (GPL-3.0) y su shader `aura`, portado a su vez del
  visualizador orgánico de bordes de **iNiR** (GPL-3.0). **Rayos**
  (`lightning`) adapta al estilo de Kabuto el visualizador de Caparazón Shell
  (GPL-3.0, mismo linaje), con la rampa de color del tema y `LightningField`
  como Canvas independiente. Mantener la atribución GPL-3.0 en los
  encabezados y la documentación de procedencia.
- Hay **17** estilos: `bars`, `split`, `dots`, `segments`, `wave`, `ribbon`,
  `curtain`, `line`, `helix`, `sparks`, `frame`, `radial`, `orb`, `spiral`,
  `petals`, `aura` y `lightning` (Rayos). `SpectrumField` pinta 15 en un pase
  (`shaders/spectrum.frag` + `spectrum.frag.qsb`); `AuraField` pinta `aura`
  en `shaders/aura.frag` + `aura.frag.qsb`; `LightningField` pinta
  `lightning` con Canvas. Si se edita un `.frag`, se recompila con
  `qsb --qt6` y se mantiene el `.qsb`.
- El catálogo y reglas de aplicabilidad viven en `lib/viz.js` (`Viz.styles`,
  `knownStyles`, alias `waves→wave`, `solid→bars`, `circle→orb`); la
  normalización en `VizItem.qml`; la matemática pura en `lib/spectrum.js`,
  `lib/place.js`, `lib/aura.js`, `lib/color.js`. No usar singletons de Ryoku,
  `QtQuick.Controls`, colores hex fijos en QML ni estados globales mutables:
  cada pantalla tiene su `VizItem`, `VisualizerView` y `VisualizerFeed`, y el
  sampler `SpectrumFeed` es compartido por referencia.
- `MusicSettings` persiste en `~/.cache/kabuto/music-panel.json` con escritura
  atómica y conserva compatibilidad con `compact`, `visualizer`,
  `desktopVisualizer`, `desktopVisualizerStyle`. El visualizador ocupa el
  monitor completo en capa `Bottom`/`namespace: "utility"`, sin foco, clic ni
  zona exclusiva. Los estilos heredados (`waves`/`solid`) se aceptan como
  alias; el catálogo canónico son los 17.

### Cava, sampler y espectro

- `kabuto-spectrumfeed` (backend Go) arranca `cava -p <conf>` y publica 128
  bandas en `waves.json` (`~/.cache/kabuto/waves.json`); `theme/SpectrumFeed.qml`,
  `modules/music/Spectrum.qml`, `SpectrumMath.js` y
  `VisualizerFeed.qml` leen ese archivo. `VisualizerFeed` sólo pide la onda
  (`wave.json`) para el estilo `line`.
- `packaging/user-cava.sh` instala un cava real en `~/.local/opt/cava`
  (bibliotecas en `~/.local/opt/cava/lib`) y deja un envoltorio en
  `~/.local/bin/cava`; si existía un shim, lo conserva como
  `~/.local/bin/cava.shim` y nunca toca un cava existente si falla. Orden de
  intentos: paquete de la distro extraído sin root (SteamOS/Arch con
  `pacman -Sp`, Debian/Ubuntu con `apt-get download` + `dpkg-deb`, Fedora con
  `dnf download`), Homebrew y compilación del tarball oficial. Variables:
  `KABUTO_CAVA_PREFIX`, `KABUTO_CAVA_BIN_DIR`, `KABUTO_CAVA_VERSION`,
  `KABUTO_CAVA_SOURCE_URL`, `KABUTO_CAVA_FORCE_SOURCE`,
  `KABUTO_CAVA_SKIP_PACKAGES`.
- **Requisitos** para instalar cava en usuario: `curl`/`wget`, herramienta de
  extracción según distro (`bsdtar`/`zstd`+`tar`, `dpkg-deb`, `rpm2cpio`/
  `cpio`) o toolchain de compilación (`make`, `tar`, C, `pkg-config`, `fftw3`,
  `iniparser` y backend de captura). No usar `sudo` ni `/usr`: todo vive en
  `$HOME`.
- `cava_config()`: 128 barras, 30 fps, salida raw mono 8 bits al FIFO
  `<datadir>/cava.fifo`, `autosens = 1`, cortes 40–16000 Hz,
  `noise_reduction = 40`; el sampler normaliza frames de 128 (cava bytes
  0..255 o shim ASCII 0..100 interpolado) con pico a 255 y tierra de ruido 6.
- **Límites**: no hay binario Linux estático oficial; la extracción depende de
  la ABI del host y puede requerir repetir la instalación tras actualizar;
  en SteamOS no se toca `/usr` ni `steamos-readonly`; el shim ASCII es sólo
  respaldo (escala logarítmica 0..100); cava captura el monitor del sink por
  defecto y no aísla apps; el análisis es a 30 fps y comparte sampler con el
  modo compacto y el visualizador. Si algo falla, se puede restaurar
  `~/.local/bin/cava.shim`.

---

## 7. Backend Go, CLI e instalador

### Backend y CLI

- Binarios en `backend/cmd/`: `kabuto-wm` (compositor/ventanas/monitores/
  energía/brillo/iconos/cursor/ventanas/teclado/sesión, `handheld` y
  `window-control`), `kabuto` (CLI
  unificado: `status`, `doctor`, `path`, `install`, `uninstall`, `update`,
  `repair`, servicio, menús/IPC, `style`, `wallpaper`), `kabuto-state`
  (notificaciones y estado rápido), `kabuto-kde-theme`, `kabuto-kde-wallpaper`,
  `kabuto-wallpaper`, `kabuto-spectrumfeed`, `kabuto-clipboard`,
  `kabuto-gcal`, `kabuto-lyrics`, `kabuto-deps` y `ezku-desktops-daemon`.
- Ayudas compartidas en `backend/internal/kdeutil`, `backend/internal/wallpaper`.
  Los binarios respetan `XDG_CONFIG_HOME`, `XDG_CACHE_HOME` y
  `XDG_DATA_HOME`; configuración en `$XDG_CONFIG_HOME/kabuto`, caché en
  `$XDG_CACHE_HOME/kabuto`. Escrituras atómicas (temporal + rename) y
  serialización con `flock` cuando leen-modifican-escriben.
- `kabuto-wm` delega en KWin/KScreen/KConfig/PowerDevil/KScreen/PipeWire/etc. y
  no implementa rama Niri (Kabuto es KDE-only). No hay Python de backend.
- Los comandos que hablan con systemd o KDE respetan `KABUTO_NO_SYSTEMCTL=1` y
  `KABUTO_NO_KDE_WALLPAPER=1` para pruebas; `--json`, `--dry-run` y
  `--print-script` deben seguir siendo seguros sin efectos laterales.
- `kabuto-shell.service` usa `Type=exec`, `ExecStart=@SHELL_LAUNCHER@`,
  `PartOf=graphical-session.target` y `WantedBy=default.target graphical-session.target`:
  arranca con la sesión de systemd aunque Plasma/SteamOS no active
  `graphical-session.target` (sin `After=` que lo bloquee). El lanzador
  `scripts/kabuto-shell` aplica escala, espera el socket de Wayland,
  recupera `DISPLAY` por Xwayland, `XAUTHORITY` y el entorno de sesión,
  exporta `DBUS_SESSION_BUS_ADDRESS` si falta, fija `QT_QPA_PLATFORMTHEME`,
  y se mantiene en primer plano bajo systemd (`INVOCATION_ID`).
  `kabuto-guardian.service` instala el vigilante como servicio user de
  `default.target`/`graphical-session.target` (el autostart XDG antiguo se
  retira) y `scripts/kabuto-repair` reescribe la unit de forma atómica.

### Instalador y packaging

- `install.sh` funciona en KDE Plasma 6 Wayland; `install-curl.sh` es el
  instalador de un comando (`curl -fsSL
  https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash`)
  y delega en `install.sh`. Debe funcionar en Debian/Ubuntu y derivadas, Arch y
  derivadas, Fedora y derivadas, openSUSE, Gentoo, Void, Alpine, SteamOS,
  Bazzite y NixOS; soporta `sh`/Alpine (instala `bash` si hace falta) y
  descarga tarball si no hay `git`. `distro-detect.sh` y
  `packaging/install-deps.sh` deben mantener las mismas familias y mapa de
  paquetes que `kabuto-deps` (`tests/test_distro_kde.py`).
- En sistemas inmutables (SteamOS, Bazzite, NixOS) no se toca `/usr` ni se
  usa `sudo`: `packaging/user-bootstrap.sh` deja Quickshell, matugen, Go, QML
  y cava en `~/.local`; `packaging/steamos-runtime.sh` extrae paquetes de
  SteamOS en usuario; `packaging/user-cava.sh` instala cava real. No se
  desactiva `steamos-readonly` ni se ejecuta `dnf`/`pacman` del sistema salvo
  `KABUTO_STEAMOS_SYSTEM=1` explícito en SteamOS.
- `install_shell` copia `shell.qml`, `modules`, `theme`, `components`,
  `assets`, `scripts` (incluido `playsound.sh`) e `integration/kde/`; los
  binarios Go van a `~/.local/bin`. No dejes rutas locales de desarrollo en
  scripts ni documentación; `scripts/build-backend.sh` usa `GO` o `go` del
  `PATH`.

---

## 8. Sistema de iconos (lineal-kanji)

Kabuto Shell tiene su propia familia de iconos lineales inspirados en los
trazos de los kanjis. No dependen de una fuente de iconos ni de Nerd Font: son
SVG propios en `assets/icons/line/`, con manifiesto en
`modules/icons/LineIcons.js` y componente reutilizable
`modules/icons/LineIcon.qml`.

### Filosofía

- **Trazo de pincel destilado:** horizontales y verticales firmes, curvas
  simples y limpias, sin adornos; pocos trazos, pesos claros y aire negativo.
- **Pictograma, no ilustración:** se reconoce por su silueta a 15–18 px; sin
  detalles microscópicos.
- **Familia coherente:** misma rejilla de 24, grosor, terminaciones
  redondeadas y centro óptico; debe parecer dibujada por la misma mano.
- **Marca propia:** los iconos lineales son para el cromo de la shell (barra,
  estados, acciones de sesión, ajustes, controles). El kanji tipográfico de
  marca (`兜` en el lanzador/Apariencia y Configs de Kabuto) y los números
  kanji de escritorios son tipografía, no iconos lineales.
- **Originalidad:** no se calcan glifos de Nerd Font, emojis, iconos de
  terceros ni se convierten iconos rellenos en contornos con un filtro.

### Rejilla, trazo y formato

- Lienzo `24×24`: `<svg width="24" height="24" viewBox="0 0 24 24">`.
- Contenido entre 3 y 21; centro geométrico y óptico `(12, 12)`. Sin padding
  asimétrico; en círculos/pastillas usar `anchors.centerIn: parent` dentro del
  contenedor del círculo. `settings` y `power` se comprueban en
  `tests/test_line_icons.py`.
- `stroke-width` entre 1.7 y 1.9; valor de familia **1.8**. Sin
  `vector-effect: non-scaling-stroke`.
- Siempre `stroke-linecap="round"` y `stroke-linejoin="round"`.
- Sólo línea: raíz `fill="none"` y `stroke="#ffffff"` (o `currentColor` fuera
  de `MultiEffect`); sin rellenos, gradientes, sombras, filtros, máscaras,
  textos, imágenes ni opacidades. Los puntos son trazo corto redondeado o
  círculo sin relleno.
- XML sobrio (`path`, `circle`, `rect`, `line`), sin estilos inline ni
  atributos de color en hijos. Nombre en minúsculas kebab-case:
  `assets/icons/line/<nombre>.svg`.

Plantilla:

```svg
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#ffffff" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
  <path d="..."/>
</svg>
```

### Tintes y tamaños

El SVG es acromático; el color lo pone `LineIcon`/`MultiEffect`
(`colorization: 1.0`). Tokens:

- `Theme.iconTint`: icono normal sobre superficie (en claro el tema lava el
  acento con la superficie).
- `Theme.iconTintMuted`: inactivo, apagado, silenciado o secundario.
- `Theme.iconTintHover`: hover fuerte cuando el widget lo necesite.
- `Theme.m3OnPrimary`: icono sobre relleno o círculo de acento.
- `Theme.m3Error`: error, batería baja o crítica.
- `Theme.m3Primary`: acento activo protagonista, foco o selección.

No usar `Theme.text`, `Theme.textDim` ni `Theme.m3OnSurfaceVariant` para
teñir iconos; no poner hex en QML ni colores de estado dentro del SVG; no
inventar opacidades para apagar iconos. En botones circulares de la barra
(28×26 de chip, círculo 26×26), círculo e icono comparten contenedor 26×26
centrado.

Tamaños: **15 px** en chips/botones de barra (`PowerButton`,
`QuickSettingsButton`, `VolumeChip`, chips compactos); **18 px** en
indicadores con más peso (batería en anillo, listas destacadas); **24 px** en
menús, paneles, ajustes y controles grandes (también viewBox nativo). Los
tamaños intermedios existentes (16 px red/Bluetooth/actualización) se
mantienen si el layout ya estaba así; sin tamaños fraccionarios ni <14 px con
detalle fino. En `PowerMenu` los iconos de sesión escalan al slot grande
(150 px) desde el mismo SVG. Al cambiar tamaño se conserva
`anchors.centerIn: parent` y el contenedor.

### Añadir o cambiar iconos

1. Dibuja el SVG en `assets/icons/line/<nombre>.svg` con la rejilla, grosor y
   terminaciones; verifica bounds centrados y sin tocar bordes.
2. Regístralo en `modules/icons/LineIcons.js`: `"<nombre>": "<nombre>.svg"` en
   `ICONS` en orden alfabético; si sustituye a un nombre semántico o de tema,
   añade alias en `ALIASES` (p. ej. `"network-wifi": "wifi"`,
   `"audio-volume-muted": "volume-muted"`). Sin sufijos de tamaño/color/
   `-symbolic` en el nombre canónico.
3. Si depende de un estado, añade función pura en
   `modules/icons/BarIcons.js` (`sessionLineName`, `batteryLineName`,
   `volumeLineName`, `powerProfileLineName`, etc.) y sus umbrales ahí, no en
   QML.
4. Usa `LineIcon` y deja el respaldo temático con `IconImage` +
   `IconResolver.firstOf(...)` y `visible: !lineIcon.available`:

   ```qml
   LineIcon {
       id: lineIcon
       anchors.centerIn: parent
       name: BarIcons.volumeLineName(root.muted, root.level, root.microphone)
       size: 15
       color: root.muted ? Theme.iconTintMuted : Theme.iconTint
   }
   ```

5. Actualiza los tests de iconos/barra: `EXPECTED_ICONS`/alias/escenarios en
   `tests/test_line_icons.py`, `test_bar_icon_wiring.py`, `test_icon_tint.py`,
   etc. Los controles del notch usan `minimize`, `maximize`, `restore`,
   `close` y la tarjeta handheld `handheld`.

### Cuándo usar LineIcon y cuándo icono de tema/app

**LineIcon** para cromo y estados propios: indicadores de barra (red,
Bluetooth, batería, perfil de energía, volumen, micrófono, actualización),
botones/acciones de shell (ajustes, apagado, sesión, suspender, reiniciar,
grabar, detener, captura, buscar, lanzador), chevrons, luz nocturna, brillo,
no molestar, mantener despierto y controles teñidos con tokens.

**Icono de tema/app** (`IconResolver.resolved/source` o `firstOf`) para
identidad de apps (lanzador, dock, ventana activa, `.desktop`, bandeja,
notificaciones), tipos de archivo y servicios externos, y estados sin icono
lineal (cadena semántica de `BarIcons.js` como respaldo).

No sustituyas el icono de una app por un pictograma lineal genérico ni mezcles
lineales y rellenos en el mismo control; el respaldo temático sólo se ve si
falta el SVG lineal.

### Qué evitar en iconos

- Glifos de Nerd Font, fuentes de iconos, `Theme.fontIcon` y Unicode como
  pictograma.
- Emojis como iconos o indicadores de estado en la UI.
- Formas rellenas, siluetas sólidas, `fill` con color, gradientes, sombras,
  filtros, brillos, biseles o multicolor.
- Trazos fuera de 1.7–1.9, terminaciones rectas/pico, curvas rebuscadas,
  detalles microscópicos o trazos sucios a 15 px.
- Padding asimétrico, iconos descentrados en su círculo o fondos circulares
  descentrados respecto al chip.
- Colores hardcodeados, tintes con `Theme.text`/`Theme.textDim`, duplicar SVG
  por color, `QtQuick.Controls`, estado dentro del SVG.
- `sudo`, tocar `/usr`, ejecutar shell real, hacer commits o editar archivos
  de otros agentes.

---

## 9. Procedencia, licencias y créditos

- **Kabuto Shell** es un fork de **Caparazón Shell** (GPL-3.0); todo el
  proyecto se distribuye bajo GPL-3.0. La procedencia legal está en
  `FORK.md`, `NOTICE` y `LICENSE`.
- **Colloid KDE** (GPL-3.0): recursos base de los temas Plasma/Aurorae en
  `integration/kde/upstream/colloid/`; se conservan su `LICENSE`, `AUTHORS` y
  `SOURCE.md`. No se copian assets de Papirus/Tela Circle ni de iconos de
  terceros; sólo se referencia el tema instalado por el usuario.
- **Great Vibes** (SIL OFL 1.1): fuente en `assets/fonts/` con `OFL.txt`.
- **Ryoku** (GPL-3.0): referencia de estilo y adaptación del visualizador de
  audio (16 estilos, `spectrum.frag`/`aura.frag` y utilidades puras), además
  de la idea de la esquina activa del lanzador (reimplementada en
  `CornerTrigger.qml`); su shader `aura` procede de **iNiR** (GPL-3.0).
  Mantener los encabezados de atribución en los archivos adaptados.
- **Ambxst** (AGPL-3.0): inspiración de patrones de UX/estilos de superficie
  (incluidas las ideas del Pomodoro de enfoque y de las acciones del sistema
  en el lanzador, reimplementadas desde cero); no se copia código ni assets
  AGPL a Kabuto. **Ax-Less/NothingLess** se citan en la documentación
  histórica como inspiración de transiciones, sin copia literal.
- Los assets nuevos propios deben ser originales; si se adapta código o arte
  de terceros, la licencia debe ser compatible con GPL-3.0 y quedar
  documentada. No se incluye documentación de análisis externo en el repo; las
  reglas operativas viven en este `AGENTS.md` y `DESIGN.md`.
