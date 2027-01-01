# Guía de desarrollo de Kabuto Shell

Kabuto Shell (兜) es un **shell de escritorio propio** para **KDE Plasma 6
Wayland**, construido con la API de **Quickshell 0.3** y **Qt 6 / QML**; el
runtime por defecto es de momento **quickshell** C++ del sistema; Kani
(proyecto aparte en <https://github.com/leriart/kani>, consumido por release;
mismo QML, sin tocar el backend Go; ver
[`../../runtime/README.md`](runtime/README.md)) queda como opt-in explícito
(`KABUTO_RUNTIME=kani`). Nació como fork
de **Caparazón Shell** (GPL-3.0): esa procedencia legal se conserva en
[`FORK.md`](../../FORK.md), [`NOTICE`](../../NOTICE) y §9, pero la identidad, la
arquitectura actual y las decisiones de producto son de Kabuto y no dependen
del proyecto upstream. Aprovecha KWin, KConfig, PowerDevil, KScreen,
KGlobalAccel y el resto de servicios de KDE; el puente de sistema vive en un
backend mínimo en **Go** (`backend/cmd/`, sin Python de backend). Los
identificadores técnicos usan la marca `kabuto-*` (`kabuto-wm`,
`kabuto-shell.service`, `~/.config/kabuto`, `~/.cache/kabuto`, `KABUTO_*`).

Esta guía reúne las reglas del repositorio, la filosofía de Kabuto, los
contratos de UI, la arquitectura, la integración con KDE, los fondos, el
visualizador de audio, el instalador, las pruebas y el sistema de iconos.
Léela completa antes de tocar QML, assets, backend, scripts o tests.
[`PHILOSOPHY.es.md`](../../PHILOSOPHY.es.md) fija la identidad y el rumbo del proyecto;
[`DESIGN.md`](DESIGN.md) detalla los componentes actuales; si hay dudas, manda
esta guía y los tokens reales de `theme/`.

---

## 1. Reglas del proyecto

### Entorno y host

- **SteamOS es inmutable.** No se toca `/usr`, `/etc`, `/opt` del sistema ni
  se instalan paquetes en el host. Los cambios viven en el repositorio y, como
  mucho, en prefijos de usuario (`~/.local`, `~/.config/kabuto`,
  `~/.cache/kabuto`) a través de los scripts de instalación.
- **Nada de `sudo`, `su` ni escrituras fuera del repo.** Las pruebas y los
  scripts de desarrollo no ejecutan instaladores, `systemctl`, `quickshell`
  real, KWin ni aplicaciones gráficas: eso altera la sesión del usuario. Para
  validar se usan los tests.
- **No se toca el host ni la configuración del usuario** desde pruebas o
  scripts de desarrollo. Si un test necesita archivos, usa `tmp_path` o
  `/tmp/kabuto-tmp`.
- **No hacer commits, push, rebase ni cambios de configuración de git** salvo
  petición explícita. Los cambios se dejan en el working tree para que los
  revise el responsable. No se reescribe historial ni se borran cambios ajenos.
- **Respetar la propiedad de archivos.** En trabajos paralelos cada cambio
  se limita a los archivos asignados. Antes de borrar o reescribir algo ajeno,
  se investiga.
- **Licencia GPL-3.0.** Los assets nuevos deben ser originales o tener
  procedencia compatible; no se copia código ni arte de terceros sin permiso
  ni se mezclan licencias incompatibles (ver §9).

### Arquitectura y convenciones QML

- Entrada: `shell.qml`. Módulos: `modules/bar`, `modules/secondmenu`,
  `modules/appmenu`, `modules/dock`, `modules/notifications`, `modules/music`,
  `modules/osd`,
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
  `KabutoSeal`, `HoverChip`, `SegmentedChoice`, `DropdownChoice`, `SettingSwitch`,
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
  `kabuto-deps`, `kabuto-desktops-daemon`) o por los servicios de Quickshell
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

Comando de referencia (sin contaminar XDG del host). Los helpers de
`tests/support/` compilan Go y escriben sus temporales bajo
`$TMPDIR/kabuto-tmp` (con limpieza al salir); el tmpfs de `/tmp` es pequeño y
la suite completa lo llenaba, así que usa un `TMPDIR` en disco y un
`--basetemp` también en disco:

```sh
mkdir -p /home/deck/.cache/kbt/tmp
TMPDIR=/home/deck/.cache/kbt/tmp python3 -m pytest -q \
    --basetemp=/home/deck/.cache/kbt/pytest
```

Para cambios concretos ejecuta al menos los tests de su ámbito:

- UI, menús, temas y perfiles: `test_menus_no_blur.py`,
  `test_menus_animacion.py`, `test_config_panel_design.py`,
  `test_quick_settings_qml.py`, `test_category_rail_contrast.py`,
  `test_theme_tokens.py`, `test_shell_style.py`, `test_menu_surfaces.py`,
  `test_style_profiles.py`, `test_style_selector.py`, `test_theme_editor.py`,
  `test_shell_shape.py`, `test_recore_effect.py`, `test_screen_filters.py`,
  `test_bar_dock_surfaces.py`, `test_buttons_theme_appmenu_bar_dock.py`,
  `test_buttons_theme_secondmenu_music.py`.
- Iconos y barra: `test_line_icons.py`, `test_pixel_icons.py`,
  `test_bar_icon_wiring.py`, `test_bar_icons.py`,
  `test_battery_indicator.py`, `test_icon_tint.py`, `test_icon_names.py`,
  `test_bar_layout.py`, `test_touch_controls.py`, `test_dock_recolor.py`,
  `test_dock_recolor_settings.py`.
- KDE, fondos y backend: `test_kde_theme.py`, `test_wallpaper_qml.py`,
  `test_wallpaper_kde.py`, `test_capabilities*`, `go test ./...` en `backend/`.
- Instalador: `test_distro_kde.py`, `test_steamos_runtime.py`,
  `test_install_compositor_agnostic.py`, `test_theme_install_contract.py`,
  `test_shell_service.py`, `test_launcher_session_env.py`,
  `test_kani_runtime.py` (runtime Rust Kani consumido por release).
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

Kabuto tiene identidad propia: **laca, tinta y sello 兜** sobre una base
**Material 3 opaco y tonal** de Kabuto, con menús sin blur ni degradados,
jerarquía por superficies, tipografía y espaciados consistentes, un solo
`Flickable` por panel, hover por opacidad en dos capas y sombras sólo en
recetas permitidas. El perfil `kabuto` es el contrato canónico de esa base;
los demás estilos visuales son opciones que nunca deben degradarla. Las
decisiones nuevas se toman desde esta identidad y desde `PHILOSOPHY.md`, no
por imitar a otro shell; Caparazón Shell queda en la atribución legal y en
los encabezados GPL de los archivos adaptados.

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

### 2.1 Apariencia: ejes, editor y efectos

`theme/ThemeStyle.qml` y `modules/secondmenu/AppearancePanel.qml` (con
`FormaPanel.qml`, `StyleProfilesPanel.qml`, `ThemeEditorPanel.qml` y
`EffectsPanel.qml`) separan ejes independientes en cinco pestañas:

| Eje | Archivo / estado | Qué puede cambiar | Qué NO puede cambiar |
|---|---|---|---|
| **Paleta** | `ThemeStyle.style` (`material`, `oled`, `perla`, `ghost`, `mamba-negra`), `ThemeStyle.paletteSource` | Los 17 roles M3 de `MatugenPalette` (`surface*`, `fg*`, `outline*`, `primary`, `error`…) | Forma, perfil visual, opacidad base |
| **Forma** | `ThemeStyle.shapeBar/shapeDock/shapeCorners/shapeNotch`, `ThemeStyle.shellOpacity`, `ThemeStyle.shellOutline/Width/Color` + `ThemeStyle.screenCorners` | Geometría de barra (`lip`/`contained`/`pill`/`island`/`bezel`), dock (`default`/`floating`/`integrated`/`pill`/`bezel`), notch táctil (`lip`/`contained`/`pill`/`tab`/`island`; `auto` sigue a la barra), opacidad del fondo de barra/dock/notch (`shellOpacity`, 0.4–1.0), filo de énfasis global (`shellOutline`: 1–4 px y color hex opcional, deshabilitado en perfiles con shader), esquinas (`round`/`square`/`cut`) y cuñas de esquina de pantalla (`screenCorners`, sólo con radio > 0 y sin `cut`) | Colores, superficies, tipografía |
| **Estilo visual** | `ThemeStyle.profile` + `theme/StyleProfiles.js` (44 perfiles integrados, overrides de integrados y rices `rice-*`) | Superficies (`solid/linear/radial/halftone`), opacidad de fondo, bordes, sombra, tipografía, iconos (`line`/`pixel`), medios del héroe, textura multimedia de la apariencia Textura (`ThemeStyle.textureSource`/`textureOpacity`, `theme/TextureMedia.js` y `components/TextureMedia.qml` con imagen, GIF, vídeo o enlace directo), forma por defecto de barra/dock, acentos ReCore y fuente de paleta (`paletteMode`: `profile`/`active`/`wallpaper`) | La paleta elegida (salvo perfiles en modo `profile` con paleta propia), la Forma sobrescrita, los datos/CLI |
| **Editor** | `ThemeEditorPanel.qml` + `ThemeColorField.qml`; `ThemeStyle.builtinOverrides`, `customProfiles`, `rices.json`, `saveProfileOverride/saveRice/resetProfileOverride/createRice/deleteRice`; `ThemeStyle.iconStyle` global (`auto`/`line`/`pixel`) | Todos los campos del perfil: identidad, colores M3 y roles extra, acento ReCore (campo hex y presets), 13 superficies con paradas/bordes/trama, forma, sombras, tipografía, iconos globales y del perfil, barra, dock y medios. **Cualquier integrado se edita directamente** guardando un override con el mismo id (ReCore sigue siendo ReCore) y se restablece a fábrica por campo o completo; «Duplicar como rice» crea una copia `rice-*` aparte | Los 44 ids integrados y sus originales de fábrica (`factoryProfile`) siempre recuperables; ids reservados |
| **Efectos** | `EffectsPanel.qml` + `components/ReCoreCrt.qml`; `Theme.crt*`; `theme/ScreenFilterSettings.qml` (backend `kabuto-wm screen-filter`, perfil ICC por salida con KScreen) | CRT opcional por perfil/rice (scanlines, grano, viñeta, marco, brillo, haz, parpadeo, paso, esquina) y filtros de pantalla KWin (none, nightlight, eyecare, cool, grayscale, invert, sepia, contrast, hdr, chroma, vivid, noir, amber, matrix, custom) con parámetros e intensidad | Los demás ejes; CRT desactivado por defecto en todos los perfiles de fábrica |

Los rices y overrides se guardan en `~/.config/kabuto/rices.json` (`rices` +
`overrides`, escritura atómica vía `ThemeStyle` con `kabuto-state replace`
por stdin —reemplazo total bajo flock, así una clave omitida como
`overrides` vacío desaparece de verdad tras restablecer un perfil—, eco
detectado comparando el JSON canónico con claves ordenadas, tolerancia a
archivo ausente/corrupto y reconciliación de `style.json` si apunta a un
rice aún no cargado). `StyleProfiles.js` mantiene `CUSTOM_PROFILES`/`setCustomProfiles()`
para rices y `setBuiltinOverrides()`/`factoryProfile()` para overrides; los
tests puros sin overrides siguen viendo los 44 originales intactos.

**Configuración sin muros de controles:** los paneles cargados usan
sub-pestañas internas (`ThemeEditorPanel`: Perfil/Colores/Superficies/Estilo/
Interfaz; `EffectsPanel`: CRT/Filtros) y `ExpandableBlock` para opciones
avanzadas (`BarDockPanel`, `FormaPanel`, `ShellConfigPanel`). La cabecera
plegable (`FoldHeader` o botón equivalente) va **fuera** del
`ExpandableBlock`; si vive dentro, al arrancar plegado se oculta también la
cabecera y las opciones desaparecen sin forma de abrirlas (lo fija
`test_config_panel_design.py`). `ShellConfigPanel` reparte su contenido en
cuatro pestañas superiores (`Apariencia`, `Interfaz`, `Música`, `Sistema`)
con visibilidad exclusiva y scroll que vuelve arriba al cambiar; el
visualizador de audio arranca con sus secciones plegadas y se abren con su
cabecera. `WallpaperPanel` usa `Galería / Ajustes / Online` (Galería por
defecto) y `BarDockPanel` un selector global `Barra / Dock` que oculta la
tarjeta del otro elemento. No se añaden pestañas nuevas a
`AppearancePanel` (siguen sus 5 Loaders); las opciones siguen todas
accesibles y el estilo es Material 3 Kabuto (`StyledSurface`, tokens
`Theme.*`, `SettingSlider`/`SettingSwitch`/`SegmentedChoice`).

**Regla de oro:** `profileId == "kabuto"` (por defecto) es la base canónica.
Cualquier diferencia visual en `kabuto` sin overrides de Forma es un bug de
fidelidad. Los otros 38 perfiles (`dotsquared`, `frutiger-aero`,
`frutiger-aqua`, `gnome`, `liquid-glass`, `manga`, `retro`, `lithic`,
`material`, `adwaita`, `fluent`, `neon`, `aurora`, `nord`, `tokyo-night`,
`gruvbox`, `brutalist`, `recore`, `recore-paper`, `nothing`, `waybar`,
`dashboard`, `breeze`, `comic`, `neon-glass`, `marea-ukiyo`, `musgo-umbrio`,
`yume-pastel`, `tetsu-oni`, `duelo-arcade`, `hud-orbital`, `nacar-lunar`,
`cauce-de-luz`, `pixel`, `pixel-mamba`, `acuarela`, `acuarela-mamba`, `crt`)
son estilos opcionales que pueden usar degradados,
halftone, cristal, cortes a 45° y sombras duras; no deben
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
  borde 1 `m3Outline`; `PowerMenu` sello radial con mon central 兜 (156 px
  normal / 184 px touch), acciones orbitando en un anillo con órbita de
  112/132 px, iconos 64/74 px y etiquetas; `DockApp` 44×44 con icono 29 px y contenedor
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
Overview y no lo capturan `slidingnotifications` ni `fadingpopups`. La capa
`WlrLayer.Overlay` queda reservada para la barra, el dock, el notch (con sus
capturadores de toque exterior), las esquinas de pantalla (`ScreenCorners.qml`,
que deben quedar sobre ventanas a pantalla completa en `ActiveLayer`) y el
teclado virtual de KWin; el lanzador (`AppMenu.qml`), Configs
(`SecondMenu.qml`), `PowerMenu.qml`, `OsdWindow.qml`, `WindowSwitcher.qml`,
`BarPopup.qml`, `TrayMenu.qml`, las opciones de `Clock.qml` y
`CornerTrigger.qml` van en `WlrLayershell.layer: WlrLayer.Top`.

### 2.6 Patrones de barra, dock, sesión y notificaciones

- **Barra (`modules/bar/Bar.qml`)**: `PanelWindow` en los cuatro bordes;
  acabado sólido Material 3, sin blur ni borde; la ventana cubre todo el
  monitor y la superficie visible usa `barWidthFrac` centrado con
  `sideMargin` en las formas clásicas (`lip`, `contained`, `pill`; 1.0 en Modo
  Marea), mientras `island` añade margen lateral y `bezel` ocupa el ancho
  completo pegado al filo con su overhang. `lip` usa labio cóncavo (`radiusTop
  18` en el filo, `radius 16` en esquinas interiores), `contained` =
  `min(radius, 12)`, `pill`/`island` = `round(barHeight/2)`; `shapeSideInset =
  0`, `shapeEdgeInset` 0 en `lip`/`bezel`, 4 en `contained`/`pill` y 8 en
  `island`; extremos del carril con `sideMargin + radiusTop +
  padH` (labio) o `sideMargin + 8` (`compactEdgePadding`, no labio). Los
  grupos se centran en `barCenterY`, no en el frame con sombra. Un clic en el
  chip `ActiveWindow` abre/cierra el overlay `WindowSwitcher` (selector de
  ventanas abiertas que enfoca/restaura con `kabuto-wm window-focus`). Botones
  28×26 con círculo 26×26 centrado, icono 15; `Workspaces` pastillas 26×26
  con halo `m3Primary` en el activo; el reloj se centra en la caja de la barra
  y no lo desplazan notificaciones ni módulos. El auto-ocultado de barra y
  dock (`BarSmartHide.js`/`DockSmartHide.js`) sólo mira la geometría real de
  una ventana normal visible de la misma salida y escritorio que toque o
  invada su superficie (`smartHideMargin: 0`); `windowAppIds` o ventanas sin
  geometría nunca los ocultan. La identidad de salida se compara normalizada
  (`ShellLayout.normalizeScreenName/sameScreen` y
  `normalizeOutputName` en los dos módulos) y una ventana con `output` vacío,
  una barra/dock sin `screenName` o sin geometría de pantalla válida **nunca**
  se ocultan (mejor visibles que ocultos a ciegas; evita falsos positivos en
  monitores secundarios). La geometría del puente KWin llega en coordenadas
  del compositor y se pasa a coordenadas QML dividiendo por
  `ShellLayout.shellScale` (`QT_SCALE_FACTOR`) antes de compararla; sin
  ventana cerca barra y dock permanecen visibles también tras un toque o
  clic (no hay bandera de descarte que los fuerce a ocultarse). Módulo
  opcional `weather` (`WeatherChip.qml`, módulo «Clima» en Configs): usa
  `WeatherService`/`weather.sh` (Open-Meteo cacheado 15 min), pinta el icono
  lineal `BarIcons.weatherLineName(code)` con respaldo temático, muestra la
  temperatura y abre Calendario al pulsarlo; sus iconos `weather-*` siguen la
  rejilla lineal de 24 px.
- **Bandeja (`modules/bar/Tray.qml` + `TrayMenu.qml`)**: los menús son
  `PanelWindow` overlay `utility`/Top con `QsMenuOpener` perezoso y se crean
  sólo al abrirse (`menuWanted`/`submenuWanted`); el delegado `HoverChip` usa
  `id: trayItem` (nunca `item`, que dentro de un `Loader` resuelve a
  `Loader.item`, el propio `TrayMenu`) y los `Loader` pasan `trayAnchor`,
  `trayHandle` y `trayParentMenu`. El menú raíz y un nivel de submenú se
  anclan al icono o a la fila con `anchorItem` de tipo `Item`; no se mapea
  ningún capturador encima que tape sus clics. La cápsula plegable/desplegada
  y el botón del chevron usan `StyledSurface` (`chip`/`focus`, sin borde) y
  tintes `iconTint*`, igual que los anillos de `ResourceRing` (`primary` con
  relleno propio o `chip` por defecto), para seguir el perfil visual activo.
- **Dock (`modules/dock/Dock.qml`)**: `PanelWindow` en los cuatro bordes;
  variantes `default` (labio), `floating` (superficie separada con lift
  `clamp(margin+2, 6, 10)` y radio `min(dockHeight/2, radius+4)`), `integrated`
  (dock pegado al filo con `StyledSurface` y `IntegratedDock.qml` montado
  dentro de la barra cuando comparten borde), `pill` (flotante con radio
  `dockHeight/2` y lift máximo) y `bezel`
  (banda a ancho completo pegada al filo con overhang y radio/chaflán
  interior). `DockApp` 44×44 con icono 29 px resuelto con
  `IconResolver.appIcon()` contra índice de temas/Apps, `Image` `sourceSize
  128` + `smooth`/`mipmap`; la capa de recolor (`DockTint` + `MultiEffect`)
  vive en un `Loader` que sólo se activa con `tintActive` (recolor encendido,
  dock activo y delegado visible). Hover `scale 1.07`, `y -1`, halo sólo en
  hover; punto de app abierta 4 px;
  contador sólo si hay más de una ventana. El menú contextual (`DockMenu.qml`)
  ofrece anclar/desanclar, mover, acciones del `.desktop`, abrir nueva ventana
  y «Cerrar app» cuando la app tiene ventanas; ambos docks lo ejecutan con
  `kabuto-wm close-app <candidatos>` (`KWinWindowAction.js` en modo `close`
  cierra todas las ventanas normales de esa app sin enfocarla ni minimizarla).
- **Micrófono (`modules/bar/MicVolume.qml` + `MicState.js`)**: el chip de la
  barra solo aparece cuando hay una captura activa real: enlaces/grupos de
  PipeWire en estado `PwLinkState.Active` de una fuente de audio (nunca monitor
  ni salida) hacia un stream de entrada (`Audio|Stream|Source`). `MicState.js`
  es lógica pura (evaluada con node en `tests/test_mic_state.py`) y resuelve
  la fuente capturada aunque `Pipewire.defaultAudioSource` sea nulo o distinto;
  los nodos, `linkGroups` y `links` se bindean con `PwObjectTracker` (sin eso
  el estado del enlace queda `Unlinked`). Configs rápidas usa el mismo criterio
  para mostrar el slider de micrófono y controlar el nodo resuelto.
- **Recursos (`ResourceMonitorService.qml`)**: el sampler y el timer de disco
  se comparten por referencia y sólo se adquieren mientras hay un consumidor
  visible: `Bar` con `shown && renderActive`, `SystemMonitorPanel` visible y
  `QuickSettingsPanel` con `active && heroCardShowsRings`; `ResourceRing` es un
  lector pasivo sin timers propios. `shell.qml` no adquiere demanda por
  categoría y Modo Gaming la suelta y pausa el sondeo.
- **Escritorios (`WorkspacesService.qml` + `kabuto-wm`)**: `watch-workspaces`
  es la única vía caliente; el puente `kabutodesktops` coalesce los cambios en
  un temporizador trailing de 70 ms y publica `current`/`desktops` en
  `desktops.json`. En KWin `workspacesState()` sirve de ese caché fresco sin
  `busctl` y sólo rescata con dos consultas cuando falta la lista; el `FileView`
  de QML actúa como respaldo si el watcher calla o cae.
- **Recoloreado del dock (`DockRecolor.js` +
  `DockTint.qml` + `shaders/docktint.*`) proyecta en OKLab separando neutros y
  acentos, preserva luminancia/detalle y aplica suelo de contraste; estilos
  `auto|tint|duotone|mono|glow|original` en `dockIconStyle`, además de
  `dockRecolor` y `dockRecolorStrength` (0.2–1.0) en `dock.json`. `DockTint`
  vive tras un `Loader` que sólo lo instancia cuando `tintActive` y la paleta
  de 26 colores se dibuja en un único `Canvas`. El menú
  contextual (`DockMenu.qml`) es un `PopupWindow` xdg_popup con `grabFocus` y
  `onClosed`; **no** se mapea encima un `PanelWindow` capturador mientras el
  menú está abierto (su capa Overlay taparía el popup y bloquearía las
  opciones de anclar/desanclar/mover/nueva ventana/cerrar app). El capturador
  del dock sólo se usa para recoger la revelación táctil.
- **Esquinas (`modules/corners/ScreenCorners.qml`)**: dos bandas finas
  `PanelWindow` por monitor (superior e inferior, ancho de pantalla ×
  `cornerSize`, cada una con sus dos cuñas) en capa `WlrLayer.Overlay`
  (namespace `"utility"`, mask 0), en vez de una superficie transparente a
  pantalla completa o cuatro contextos OpenGL/ventanas pequeñas por monitor;
  cuñas inversas de tamaño `Theme.roundness + 4` dibujadas con
  `QtQuick.Shapes` (`ScreenCorner.qml`, sin Canvas ni repintados) y color de
  bisel `Theme.screenCornerColor`; activas con `ThemeStyle.screenCorners`,
  ocultas si `roundness === 0` o `corners === "cut"`, nunca con hex en QML de
  UI.
- **PowerMenu (`modules/bar/PowerMenu.qml`)**: **sello radial de sesión**
  propio de Kabuto sobre overlay con `BackgroundEffect.blurRegion` deliberado
  y scrim tokenizado. Un mon central (`components/KabutoSeal.qml`, kanji 兜
  y leyenda «KABUTO») preside la pantalla entre la cabecera «Sesión» y una
  pista inferior con la acción actual; las cinco acciones orbitan un anillo
  (`ringRadius`/`angle` con cos/sin) con órbita de 112/132 px, un solo aro y
  velo de acento por opacidad, icono `BarIcons.sessionLineName()` de 64/74 px
  y etiqueta visible, sin tarjeta ni fila rígida. La órbita queda acotada al
  alto/ancho útiles y el texto secundario invierte su token sobre el scrim en
  paletas claras. Icono `iconTintMuted` en reposo y `m3Primary`/`m3OnPrimary`
  en hover; foco por teclado con anillo exterior de 1 px `m3Primary`,
  distinguido del hover; flechas izquierda/derecha/arriba/abajo,
  Tab/Shift+Tab, Intro/Espacio y Escape. Despedida: sello 兜 reducido sobre
  la frase en serif CJK JP,
  línea de acento y retención con fundido `OutQuart` sin escala ni
  desplazamiento.
- **Esquina activa (`modules/appmenu/CornerTrigger.qml`)**: overlay de
  12×12 px en la esquina inferior izquierda de cada monitor, capa `Top`,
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
  el mosaico de KWin y el puente excluyen las ventanas internas del
  compositor (QMenu/QToolTip de botones de decoración: `normalWindow` pero
  `pid: -1`), para no tilear sus tarjetas a pantalla completa ni contarlas
  como apps. Singleton persistente en `~/.config/kabuto/handheld.json` vía
  `kabuto-wm handheld` (`enabled`, `side`, `tiling`; mosaico activo por
  defecto). En modo touch, `WindowNotch` sólo se mapea en la pantalla de la
  ventana activa (`activeOutput`/`windows`; nunca en monitores vacíos ni con
  el escritorio enfocado) y se comporta como panel lateral de móvil: en
  reposo deja un asa fina en el borde; tocarla o deslizar hacia dentro lo
  despliega, y se recoge deslizando hacia fuera, con su botón dedicado de
  ocultar o tras `touchRevealHold`. En touch, las acciones de barra que usaban
  clic derecho (galería del lanzador, retroceso del perfil de energía y
  herramientas de captura del reloj) responden también a pulsación larga;
  `VolumeChip` abre con toque o pulsación larga un `BarPopup` con deslizador,
  botones −/+ y mute/activar. En touch se desactiva el hover sintético del
  dedo (`HoverHandler` y `MouseArea.hoverEnabled` de los controles sólo
  activos fuera de `HandheldMode.enabled`) para que ningún control quede
  seleccionado; los `HoverHandler` raíz de barra y dock aceptan sólo
  `PointerDevice.Mouse | PointerDevice.TouchPad` para que un ratón o trackpad
  conectado siga revelando y manteniendo la barra/dock sin que el dedo deje
  hover pegado. La barra/dock usan `PointHandler` pasivo para renovar la
  espera táctil y sus capturadores exteriores restan la máscara con
  coordenadas relativas a la pantalla (`windowOriginX/Y`). El **teclado
  virtual** se coordina en
  `theme/VirtualKeyboard.qml` con `kabuto-wm keyboard show|hide`: aparece al
  tocar/enfocar un campo de texto, se oculta al tocar fuera o cerrar el menú
  y los focos programáticos usan `VirtualKeyboard.focusSilently()` para no
  desplegarlo al abrir el lanzador. El script KWin `kabutodesktops` eleva la
  ventana `inputMethod` visible por encima de barra/dock/notch (que comparten
  OverlayLayer con el teclado; AppMenu y SecondMenu viven en Top). AppMenu y
  SecondMenu llevan botón de
  cierre táctil en el raíl. El grosor del notch coincide con el mayor
  de barra/dock (escala de `dock.json` incluida) y los botones táctiles se
  derivan de ahí (`notchMetrics`): vista general de KDE (escritorios y
  programas, como Super+Tab, vía `kabuto-wm overview`), minimizar,
  maximizar/restaurar, fijar en todos los escritorios y cerrar
  (`kabuto-wm window-control`). No
  lleva botones de lanzador ni de Configs; se oculta con los menús abiertos y,
  como overlay `WlrLayer.Overlay`, queda por encima también de las ventanas a
  pantalla completa. Su superficie usa la
  variante `dock` del perfil con la misma receta de sombra `MultiEffect` que
  barra/dock, repinta al remapearse o desplegarse si el estilo cambió mientras
  estaba oculta, y usa las formas de Apariencia → Forma → «Notch
  táctil» (labio, contenida, píldora, pestaña o isla; `shapeNotch` en
  `style.json`, `auto` sigue a la barra y mapea bisel→pestaña). La forma
  Labio dibuja la silueta cóncava real de
  `StyledSurface.lipPath` en el borde lateral, con aire vertical derivado de
  la cuña (`lipInset`) para que los botones no se recorten. `AppMenu` y
  `SecondMenu` crecen al 94 % de la pantalla con raíl de 84 px y `RailButton`
  pasa a 48×48 con icono de 24 px; `AppMenu` apila búsqueda y pestañas en dos
  filas táctiles y amplía campos, filas, portapapeles, emojis y galería. En
  Configs, el tablero de `ShellConfigPanel` pasa a una columna con la tarjeta
  touch/handheld primero, `DesktopConfigsPanel` apila Teclado y
  Comportamiento, y los controles compartidos (`ConfigCard`, `SettingSwitch`,
  `SettingSlider`, `SegmentedChoice`, `DropdownChoice`, `StepperInput`,
  `ToggleRow`, `CompactToggle`, `QuickTile`, `QuickMiniTile`, `QuickSlider`,
  `PositionPicker`, `BarModuleList`, menús de audio/BT/WiFi y atajos) crecen
  sólo con `HandheldMode.enabled`, conservando el modo normal. El interruptor y el lado del
  notch viven en Configs de Kabuto Shell → «Modo touch / handheld». El CLI
  unificado expone
  `kabuto handheld [status|--json|on|off|toggle|side left|right|tiling on|off|apply]`.
- **Categoría Audio (`modules/secondmenu/AudioPanel.qml`)**: tarjetas
  verticales de volumen del sink, micrófono y cada stream de aplicación
  (`Pipewire` + `PwObjectTracker`), con silencio al tocar el icono, rueda y
  arrastre para el nivel, y menús `AudioDeviceMenu` para elegir salida y
  entrada. Los iconos de volumen y micrófono de la barra abren esta categoría
  (`kabuto panel audio`).
- **Eventos locales (`theme/LocalEvents.qml`)**: calendario propio sin cuentas
  en `$XDG_CONFIG_HOME/kabuto/local-events.json` (escritura atómica con
  `Process`), eventos puntuales o anuales con hora y recordatorio (en el
  momento, 15 min, 1 h o 1 día antes). El formulario vive en `CalendarPanel`
  y los eventos locales se mezclan con los de Google en `DayEvents`, con
  borrado propio; los avisos se lanzan por `org.freedesktop.Notifications`
  como `BatteryAlertService` y no se repiten por ocurrencia. El singleton se
  instancia en `shell.qml` para avisar con el calendario cerrado.
- **Modo Gaming (`theme/GameMode.qml`)**: se activa a mano desde el
  `QuickMiniTile` «Modo Gaming» de Configs rápidas o solo cuando
  `ActiveWindowService.fullscreenWindow` detecta una ventana normal visible a
  pantalla completa (`fullScreen` del puente `kabuto-wm windows`, ignorando
  minimizadas y `plasmashell`). Mientras está activo detiene
  `kabuto-spectrumfeed` y los visualizadores, apaga el render de shaders de
  `StyledSurface` y las animaciones (`Theme.durFast`/`dur` a 0), activa No
  molestar temporal sin persistirlo y cambia a `power-profile performance`
  restaurando DND y el perfil previos al salir. No se guarda en disco.
- **WiFi y Bluetooth**: `WifiNetworkMenu` permite conectar redes nuevas con
  contraseña, olvidar guardadas, desconectar la activa y añadir una red
  manual por `nmcli` (`connectWifiManual` en `QuickSettingsPanel`);
  `BluetoothDeviceMenu` muestra acciones explícitas Conectar/Desconectar en
  dispositivos emparejados además de olvidar con confirmación y emparejar.
  Ambos campos táctiles declaran foco a `VirtualKeyboard` y usan `LineIcon`
  para el cromo.
- **Buscador del menú central**: prefijos `<` emojis, `=` calculadora, `>`
  portapapeles, `/` archivos, `:` acciones del sistema y `@` ventanas abiertas
  (`modules/appmenu/WindowSearch.js` filtra las ventanas de
  `ActiveWindowService` y el foco se delega en `kabuto-wm window-focus`; el
  chip de alcance «Ventanas» lista todas y prioriza la activa). El catálogo
  cerrado vive en `modules/appmenu/LauncherActions.js` (sólo
  `kabuto-wm`/`kabuto`, sin `sudo` ni comandos destructivos); las capturas
  cierran los overlays y esperan 0.25 s antes de lanzar `kabuto-wm
  screenshot`; los resultados `kind: "system"` pintan `LineIcon`. El campo de
  búsqueda soporta atajos Readline puros (`modules/appmenu/SearchKeys.js`:
  Ctrl+A/E/B/F/D/H/K/U/W, Alt+B/F y Ctrl+Backspace/Delete) sin interceptar
  IME, escritura normal, Escape ni flechas de navegación.
- **OSD breve (`theme/OsdState.qml` + `modules/osd/OsdWindow.qml`)**: avisos
  propios de acciones de Kabuto (No molestar, Mantener despierto, luz
  nocturna, grabación, Wi-Fi/Bluetooth/avión, Modo juego, Pomodoro) con
  tarjeta `StyledSurface` `popup`, barra opcional e icono lineal. No toca el
  servidor de notificaciones ni sustituye al OSD de volumen/brillo de Plasma;
  se monta con un `Loader` perezoso por pantalla sólo mientras está activo o
  cerrando, en capa `Top`, namespace `utility`, `focusable: false` y máscara
  0×0.
- **Emojis**: `EmojiData.js` expone `groupNames()`, `search(query, grupo)`
  (sin acentos) y `recent(chars, query)`; la pestaña Emojis del lanzador
  muestra chips de categorías (Todos, Recientes y los 9 grupos) y guarda los
  últimos 24 emojis en `recentEmojis` dentro de `appmenu.json` (escritura
  atómica vía `usageFile.writeAdapter()`).
- **Portapapeles (`kabuto-clipboard` + `ClipboardHistoryService.qml`)**:
  entradas fijadas (`pin`/`unpin --index N`) van delante, conservan su estado
  al recopiar el mismo texto y quedan exentas del tope de 40 no fijadas;
  `clear --keep-pinned` limpia sólo las no fijadas y el lanzador ofrece pin,
  borrado por fila y confirmación «¿Quitar no fijadas?» cuando hay fijadas.
- **Notificaciones**: servidor único en `shell.qml`; conserva **todas** las
  notificaciones activas en `trackedNotifications` (no descarta las
  anteriores), enlaza cada viva con su entrada de historial por `entryId`
  (`quickState.liveNotifications`, `liveActionsFor`) y trata los reemplazos
  `replaces_id` como actualización de la misma entrada con debounce.
  `NotificationChip` en barra (`StyledSurface` `chip`, radio 9 horizontal /
  círculo 26 vertical, `width: active ? min(260, content.implicitWidth + 16) :
  0`, fundido de entrada/salida sin escala ni desplazamiento) recorre una cola
  FIFO de vivas: avanza al expirar, cerrarse o pulsarse, respeta
  `expireTimeout` (0 = nunca expirar; con varias en cola rota cada 5 s sin
  cerrarla) y pausa el temporizador al hover. Muestra `n/total` discreto en
  horizontal y un badge circular en vertical, sin tapar reloj ni módulos.
  `NotificationHistory` permite invocar acciones de cualquier viva por
  `entryId`, además de "No molestar" y "Limpiar"; No molestar suprime chip y
  sonido pero conserva el historial. `mergeTrackedNotifications` recupera
  todas las vivas tras `keepOnReload`.
- **Configs y hosts**: los paneles de categoría son `Item`/`Flickable`; el
  menú secundario es dueño del único scroll visible de cada categoría. Hosts
  con `Loader` e `implicitHeight`; los diálogos modales usan superficie de
  tarjeta, borde 1 `m3Outline`, radio 24, velo tokenizado y botones del mismo
  lenguaje que `PillButton`. Las consultas externas de Configs rápidas
  (`power-profile`, `nightlight`) se refrescan al abrir/aplicar y como máximo
  cada 5 s mientras el panel está visible; `recordPoll` sólo corre mientras
  hay grabación.

### 2.7 KWin y superficies layer-shell

KWin crea una `LayerShellV1Window` por superficie `zwlr_layer_shell_v1` y
decide su tipo con `scopeToType()` (`src/layershellv1window.cpp`); el scope
del protocolo es `WlrLayershell.namespace` en Quickshell. Valores reconocidos
en KWin 6.7:

- `dock`: barra y dock; `Dock` nativo, fuera del `WindowHeap`. Barra, dock y
  notch declaran además `WlrLayershell.layer: WlrLayer.Overlay`: KWin sube las
  ventanas activas a pantalla completa a `ActiveLayer`, por encima de
  `AboveLayer` (donde caería la capa Top por defecto), y así se muestran sobre
  cualquier ventana; los capturadores de toque exterior también van en Overlay
  y excluyen la franja del notch. El scope `dock` conserva tipo, zona
  exclusiva y exclusión de Overview.
- `utility`: menús, overlays, esquinas, `CornerTrigger.qml`,
  `WindowNotch.qml`, `WindowSwitcher.qml`, `PowerMenu.qml`, `BarPopup.qml`, `TrayMenu.qml`,
  opciones de `Clock.qml`, ventana `keepAwakeWindow` de `shell.qml`,
  visualizador y capa de fondo. Todos van en `WlrLayer.Top` salvo barra, dock,
  notch y sus capturadores de toque exterior, que van en `Overlay`. Máscara 0
  en el `WindowHeap`, fuera de `slidingnotifications` y de `fadingpopups`. La
  barra dinámica y el dock revelados al tacto permanecen `touchRevealHold`
  (12 s) y se recogen antes al tocar fuera mediante una capa `utility` cuya
  máscara excluye la propia barra/dock cuando hay una ventana cerca; sin
  ventana cerca el modo inteligente los mantiene visibles.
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
  perfil visual (integrado, integrado con override o `rice-*`), la fuente de
  paleta (`accent`/`wallpaper`), forma, `screenCorners`, opacidad del shell,
  CRT y el estilo global de iconos (`iconStyle`: `auto|line|pixel`) en
  `~/.config/kabuto/style.json`, y los rices (`rices`) y overrides de
  integrados (`overrides`) en `~/.config/kabuto/rices.json`, ambos con
  escritura atómica vía `kabuto-state` (`merge`/`ensure`/`replace`). API: `createRice`, `saveRice`, `deleteRice`, `resetRice`,
  `isCustomProfile`, `profileRevision`; overrides:
  `hasProfileOverride`, `saveProfileOverride`, `resetProfileOverride`,
  `builtinOverrides`; iconos: `iconStyle`, `setIconStyle`,
  `normalizeIconStyle`; CRT: `setCrtOption`, `resetCrt`.
- **Paletas**: `material`, `oled`, `perla`, `ghost`, `mamba-negra`; el modo
  automático elige por hora. `MatugenPalette` lee la paleta correspondiente
  (`colors*.json`); si no existe, usa el fallback del tema.
- **Perfiles**: `theme/StyleProfiles.js` es un módulo puro (sin QML ni
  archivos) declarado con `.pragma library` para que **todos** los archivos
  QML compartan el mismo registro de overrides y rices (sin eso cada QML
  recibe una copia aislada y ThemeStyle/Theme se desincronizan); incluye 44
  perfiles con `paletteMode` (`profile` = colores propios, `active` = paleta
  activa de la shell, `wallpaper` = paleta M3 del fondo leída por
  `MatugenPalette` de `colors-wallpaper-<style>.json` con caída a la activa;
  los overrides/rices lo persisten en `rices.json` y el editor/selector lo
  cambian con `ThemeStyle.setProfilePaletteMode()`); en `active`/`wallpaper`
  los roles privados de perfiles fijos (`neonPanel`, `gruvboxCream`,
  `aquaFocusTop`, `panel` de ReCore, `brutalistInk`…) se traducen con
  `ROLE_ALIASES` a roles M3 equivalentes para que superficies, selectores y
  controles sigan la paleta sin caer a negro; y superficies por variante,
  rices
  (`CUSTOM_PROFILES`, `createRiceProfile`, `sanitizeCustomProfile`,
  `withAccent`) y overrides de integrados (`setBuiltinOverrides`,
  `builtinOverrides`, `hasBuiltinOverride`, `factoryProfile`,
  `sanitizeBuiltinOverride`). `StyledSurface` y `Theme.qml` consumen esos
  datos. `kabuto` es la base canónica; los 39 restantes son opt-in. El perfil
  `texture` pinta en las superficies exteriores la imagen, GIF, vídeo o enlace
  elegido en `ThemeStyle.textureSource` con `TextureMedia.qml` y el velo tonal
  del tema (`textureOpacity`); sus rices lo heredan por `baseProfile`. Los
  perfiles con `corners: "cut"` usan chaflanes a 45° (`chamferPath`) en lugar
  de radio; `lip` dibuja la silueta Labio. Cada perfil declara también
  `icons` (`line`/`pixel`), `media` (`imageOpacity`/`tintOpacity`/`tintColor`)
  y `crt` (parámetros CRT, siempre con `enabled: false` de fábrica). El
  override conserva el id y `builtin: true`; `factoryProfile()` da el original
  para restablecer.
  **ReCore** (`recore`, terminal oscuro) y **ReCore Paper** (`recore-paper`,
  papel claro) usan paleta fija de ReCore/ReCord, superficies planas con
  líneas de 1 px, tipografía Pixel Operator, iconos pixel 16×16, tinte de
  panel en el héroe y CRT opcional. **Nothing** (`nothing`, inspirado en
  Nothing Phone/OS), **Waybar** (`waybar`), **Tablero** (`dashboard`, shells
  de widgets tipo Eww/AGS) y **Breeze** (`breeze`, KDE Plasma) son lecturas
  propias de paleta fija inspiradas en otras shells, sin código ni assets
  ajenos: blanco/negro OLED con puntos matrix y rojo, grafito modular sin
  sombra con dock en píldora, ciruela con cristales coral/menta/lavanda y gris
  azulado Breeze con azul/verde/naranja. **Pixel 8 Bits** (`pixel`), **Pixel
  Mamba** (`pixel-mamba`), **Tinta Acuarela** (`acuarela`), **Acuarela
  Mamba** (`acuarela-mamba`) y **Terminal CRT** (`crt`) adaptan las cinco
  apariencias nuevas de Caparazon Shell con sus shaders de máscara originales
  (`ComicSurface`, `PixelSurface`, `AcuarelaSurface`, `CrtSurface` y
  `NeonGlass`/`liquidglass`), aplicados desde `StyledSurface` sobre la
  silueta de cada superficie: rellenos y fuerza exterior/interior replican
  los niveles de barra, dock, menú y `GlassCard` originales. **Marea Ukiyo**,
  **Musgo Umbrío**, **Yume Pastel**, **Tetsu-Oni**, **Duelo Arcade**, **HUD
  Orbital**, **Nácar lunar** y **Cauce de luz** tienen shaders de máscara
  propios (`UkiyoSurface`, `MusgoSurface`, `YumeSurface`, `TetsuSurface`,
  `DueloSurface`, `OrbitalSurface`, `NacarSurface` y `CauceSurface`) con sus
  `.vert/.frag/.qsb`; el relleno sale de la receta de superficie del perfil y
  los acentos de su paleta. **Tinta Mamba**, **Cristal Anime** y **Mamba Anime**
  reutilizan los shaders de Cómic y del cristal de Neón (`anime-glass`), y
  **Vidrio Mamba** conserva el cristal radial de Liquid Glass con la paleta de
  Mamba Negra. Los 18 perfiles con shader (estos ocho, Cómic, Tinta Mamba,
  Pixel, Pixel Mamba, Tinta Acuarela, Acuarela Mamba, Terminal CRT, Neón
  sobre cristal, Cristal Anime y Mamba Anime) se marcan como **«Alto consumo»** en el selector mediante
  `StyleProfiles.isHighConsumption(id)`/`Theme.profileHighConsumption`; sus
  rices heredan la marca por `baseProfile`. El CRT global (capa `ReCoreCrt.qml`,
  scanlines, grano, viñeta, marco, brillo, haz y parpadeo opcionales) está
  **desactivado por defecto en todos los perfiles** y se configura por
  perfil/rice con `ThemeStyle.setCrtOption()`/`resetCrt()` y los tokens
  `Theme.crt*`. Las fuentes Pixel Operator (CC0) se cargan una vez con
  `components/ReCoreFonts.qml`.
- **Filtros de pantalla**: `kabuto-wm screen-filter` mantiene
  `~/.config/kabuto/screen-filter.json` y genera un perfil ICC v2 de pantalla
  con transformación B2A1 (mft2/LUT16, CLUT 3D 33³, tablas gamma 2.2; sin
  tags TRC para que lcms dé punto negro 0) en
  `$XDG_DATA_HOME/kabuto/screen-filter/profile-<hash>.icc`; la ruta cambia con
  el contenido porque KScreen/KWin ignora `set_icc_profile_path` si la ruta no
  cambia. Lo aplica a cada salida activa con `kscreen-doctor` (perfil ICC,
  `colorProfileSource=ICC` y `colorPowerTradeoff=preferAccuracy` para que KWin
  use su shader ICC en GPU), retira perfiles antiguos y guarda el
  perfil/preferencia originales en
  `~/.config/kabuto/screen-filter-origins.json` para restaurarlos al
  desactivar. El perfil lleva una matriz completa (no escala pura) para que
  KWin no la simplifique a `ColorMultiplier` y su shader BToA1 la acepte.
  `ScreenFilterSettings` (singleton QML) y `EffectsPanel` ofrecen los presets
  y parámetros; mover un control activa el filtro y al arrancar se ejecuta un
  `--apply` por la misma cola serializada del escritor (reconcilia las salidas
  actuales, reintenta restauraciones fallidas y no hace nada si está apagado y
  limpio). `KABUTO_NO_KWIN_FILTER=1` o
  `KABUTO_NO_SYSTEMCTL=1` evitan tocar KScreen. El antiguo efecto KWin con
  script `kabutofilter` (shader congelado por ventana, no aplicable en tiempo
  real) se retiró; si existe en `$XDG_DATA_HOME/kwin/effects/kabutofilter` el
  backend lo desactiva y retira. `chroma` se aproxima realzando la separación
  rojo/azul dentro de la LUT (una LUT ICC no desplaza canales espacialmente).
- **Colores de perfil**: cada perfil declara paleta dinámica o fija y los roles
  derivados (`surface`, `surfaceVariant`, `surfaceTint`, `over*`,
  `*Container`, `*Fixed`). No añadas roles nuevos sin actualizar
  `StyleProfiles.js`, `Theme.qml`, las vistas previas y los tests.
- **Reglas de UI**: no uses colores de un perfil directamente en un widget;
  usa tokens o `StyledSurface` con la variante semántica. Los degradados,
  halftone, cristal y sombras duras son sólo de perfiles opcionales y vistas
  previas; nunca de la base `kabuto`.
- **Selector**: Apariencia reúne **Forma**, **Estilo visual**, **Editor**,
  **Paleta** y **Efectos** en cinco pestañas (Loaders perezosos) que no deben
  pisarse entre sí. Cada cambio visual de un perfil/rice se expone en el
  editor; los integrados se editan directamente con override persistente y se
  restablecen al original de fábrica. `StyleProfilesPanel` pone primero el
  catálogo: buscador y chips de familia en `Flow` (sin desplegable flotante),
  rejilla `Flow` de celdas fijas para que filtrar no estire tarjetas, y badges
  de «Actual»/«Modificado»/«Alto consumo». Los ajustes generales (selector
  global de iconos `ThemeStyle.iconStyle`: Automático/Lineales/Pixel, fuente
  de paleta y textura) quedan agrupados debajo en dos columnas más la tarjeta
  de textura.
- **Fondos**: `theme/WallpaperSettings.qml` guarda `~/.config/kabuto/wallpaper.json`
  (carpetas elegidas por el usuario, sin rutas por defecto en código; se
  añaden/quitan con selector nativo `kdialog`/`zenity`). El motor QML
  (`modules/wallpaper/`) pinta una `PanelWindow` por monitor en
  `WlrLayer.Background` (en Plasma `WlrLayer.Bottom`) con dos capas A/B,
  transiciones `fade`/`zoom`/`slide`, Ken Burns opcional, imágenes, GIF y
  vídeo silenciado con `MediaPlayer`/`VideoOutput`. El ajuste `pauseFullscreen`
  (`wallpaper.json`, activado por defecto y editable en `WallpaperPanel`)
  pausa vídeo, GIF, Ken Burns y el visualizador de audio de un monitor cuando
  una ventana a pantalla completa visible lo cubre (`FullscreenPause.js` +
  `ActiveWindowService.isFullscreenOn`), reanudando al salir sin recargar; la
  entrante entra con
  `OutQuart` y zoom `0.97→1` `OutBack`, asentamiento de 120 ms y seguridad de
  3000 ms. El encaje (`fillMode`: `crop`/`fit`/`stretch`/`tile`/`pad`,
  default `crop`) se persiste en `wallpaper.json`, lo aplican las capas
  `Image`/`AnimatedImage` (y `VideoOutput`, donde mosaico/centrar caen a
  `PreserveAspectFit`) y se pasa a `kabuto-kde-wallpaper` como `--fill-mode`
  con el código Qt/Plasma 0–4 (`WallpaperLogic.fillModeValue`); el backend
  también acepta nombres y lee `fillMode` del JSON. Las imágenes fijas se
  decodifican con `sourceSize` al tamaño físico de la pantalla (+12 % para
  Ken Burns), salvo mosaico/centrado, para no cargar un 4K/8K completo por
  monitor. Sin fotograma negro entre
  cambios, sin varios decodificadores 4K en
  paralelo y sin blur de pantalla completa por fotograma. Para abaratar RAM y
  CPU, los vídeos y GIF usan una **copia ligera** H.264 cacheada por
  `kabuto-wallpaper optimize` (transcodificación única con `ffmpeg` a ancho y
  fps máximos, sin ampliar clips pequeños, p. ej. `optimizeMedia: true`,
  `optimizeWidth: 1920`, `optimizeFps: 30` en `wallpaper.json`, editables en
  `WallpaperPanel`); los GIF pasan a MP4 para no cargar todos sus fotogramas en
  RAM. `WallpaperSettings.playbackSource` sirve la copia cacheada en
  `~/.cache/kabuto/wallpapers/live` cuando ya está lista o existía de antes;
  mientras se prepara reproduce el original al instante para no retrasar el
  cambio ni perder la transición; cuando la copia termina sustituye al
  original con la transición normal heredando la posición del vídeo
  (`pendingSeekMs`/`isSameWallpaperCacheSwap`) para liberar el decodificador
  pesado sin reiniciar la reproducción visible, y cae al original si la
  optimización falla. No se usa `mpvpaper` ni
  un proceso mpv externo: Ambxst abandonó mpvpaper por procesos huérfanos y
  Ryoku resolvió el coste con caché transcodificada; Kabuto mantiene
  QtMultimedia y la pausa en pantalla completa. `kabuto-wallpaper`
  escanea carpetas/miniaturas y extrae paletas; `ThemeStyle.paletteSource`
  elige `accent` o `wallpaper`. La extracción escribe además
  `wallpaper-palette.json` con `swatches` (6 colores) que `MatugenPalette`
  expone como `wallpaperSwatches`/`wallpaperGradient`; el ajuste
  `vizWallpaperPalette` («Paleta del fondo», `wallpaperPalette` en
  `music-panel.json`) alimenta la rampa y tríada del visualizador, los
  degradados de `Spectrum`/Marea y el fondo ambiental de `MusicPanel`, con los
  colores personalizados siempre por encima. El mismo binario expone
  `online-search` y `online-download` para Wallhaven y MotionBGs (con
  allowlist de hosts, descarga atómica y límite de tamaño): el panel
  «Fondos online» de `WallpaperPanel.qml` (y el filtro `Online` de
  `WallpaperGallery.qml` en el lanzador) busca, descarga en la primera
  carpeta configurada (o en `Pictures/Wallpapers` del home, que se añade a
  las carpetas) y refresca la galería; al pulsar un resultado en el lanzador
  se descarga y se aplica (`downloadOnline(item, true)`); la UI no habla HTTP
  directamente. La galería del lanzador virtualiza por filas en su único
  `Flickable` con un pool fijo de slots (filas visibles más dos de overscan
  arriba y abajo): al subir o bajar sólo se reciclan los slots del borde
  fuera de vista, conservando el delegado y la miniatura cargada de las
  tarjetas que siguen en ventana para no parpadear; las miniaturas usan
  `cache: false` con `sourceSize` 320×180 para no llenar la caché global de
  pixmaps. Incluye además banner del fondo activo, filtro de favoritas
  (`favorites`),
  acción aleatoria y búsqueda sin acentos; la rotación automática (`rotationEnabled`,
  `rotationFavoritesOnly`, `rotationMinutes`, `rotationOrder`) se persiste en
  `wallpaper.json`, se pausa con `WallpaperSettings.fullscreenPaused`
  mientras hay pantalla completa (`shell.qml`) y se controla desde Ajustes
  del panel de Fondos; con `rotationFavoritesOnly` elige sólo entre fondos
  favoritos del catálogo (y vuelve al catálogo completo si no hay ninguno).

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
  `$XDG_DATA_HOME`, incluido el tema de sonido `recore` (copiado de
  `integration/sounds/recore/` a `$XDG_DATA_HOME/sounds/recore/`), y lo elige
  por defecto si existe; sincroniza `Kabuto.colors`, los SVG de
  `kabuto`/`Kabuto`, `kdeglobals` y el tema de apps, y aplica el tema sin
  `sudo`. Comandos:
  - `kabuto-kde-theme --install --sync` instala y sincroniza;
  - `kabuto-kde-theme --sync` regenera tras cambiar paleta/fondo; si
    `kdeglobals` no tiene `ColorScheme` pero el look-and-feel activo es
    `org.kabuto.shell.desktop`, restaura `ColorScheme=Kabuto` y sincroniza
    también `AccentColor` con la paleta activa;
  - `kabuto-kde-theme --apply` aplica a la sesión (variantes con
    `--variant light`/`perla`); `--apply --no-apply`/`KABUTO_NO_SYSTEMCTL=1`
    evita herramientas externas y escribe sólo archivos;
  - `kabuto-kde-theme --uninstall` retira sólo los archivos del tema (incluido
    `sounds/recore/`, nunca temas ajenos como `ocean`) y no toca `kdeglobals`
    ni otros ajustes.
  `install.sh` ejecuta `--install --sync --no-apply` y copia
  `integration/kde/` e `integration/sounds/` dentro de la shell instalada para
  resincronizar después.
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
  `breeze_cursors` → `Adwaita` → `breeze`; sonidos `recore` → `ocean` →
  `oxygen` → `freedesktop` → `breeze` (y `scripts/playsound.sh` cae al final a
  `recore` si el sistema no trae temas estándar); tema Plasma/widgets al
  `default` del sistema;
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
- **Filtros de pantalla KDE**: `kabuto-wm screen-filter` genera un perfil ICC
  de pantalla propio (código Go original de Kabuto, sin lcms en el backend) y
  lo aplica con la gestión de color de KWin a través de `kscreen-doctor`.
  Inspirado en la idea de Brain_Shell (AGPL-3.0), sin copiar código.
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
  <minimize|maximize|close|pin>` carga `modules/bar/KWinActiveWindowAction.js`
  para el notch; `pin` alterna la ventana activa entre su escritorio actual y
  todos los escritorios virtuales. El puente de ventanas publica `uuid`,
  `maximized`, `fullScreen` y `onAllDesktops`. `kabuto-wm window-control`
  actúa sobre la ventana activa y `kabuto-wm window-focus <uuid>` enfoca (y
  restaura si estaba minimizada) una ventana concreta desde el selector.
- **Variables de entorno de diagnóstico**: `KABUTO_NO_SYSTEMCTL=1`,
  `KABUTO_NO_KDE_WALLPAPER=1`, `KABUTO_NO_KWIN_FILTER=1`,
  `KABUTO_KDE_ICON_THEME`, `KABUTO_KDE_CURSOR_THEME`,
  `KABUTO_KDE_SOUND_THEME`, `KABUTO_KDE_SOURCE`.
- **Integración KDE/SteamOS extra**: el buscador de archivos del lanzador usa
  `baloosearch6`/`baloosearch` (Baloo) con caída a `find`; `kabuto-wm krunner`
  abre/consulta KRunner por D-Bus; `kabuto-wm activities [status|next|prev|set]`
  lista y cambia actividades de KDE con `qdbus6`; `kabuto-wm steamos
  [status|game-mode|desktop-mode|toggle]` consulta y cambia la sesión de
  SteamOS (`steamosctl`/`steamos-session-select`). El lanzador ofrece acciones
  `:krunner`, `:overview` (Vista general de KDE) y `:siguiente actividad`/
  `:actividad anterior`; Configs rápidas añade un tile ancho **Actividades**
  (`ActivitiesService.qml`: consulta bajo demanda, sin polling, acciones
  serializadas en cola, lista para cambiar actividad, Anterior/Siguiente y
  abrir `systemsettings kcm_activities` fuera del cgroup con `systemd-run`),
  además de los accesos **KRunner** y **Vista general** (`kabuto-wm krunner
  toggle`/`kabuto-wm overview`), y muestra un tile discreto «Modo juego» sólo
  si SteamOS está disponible.
- **Integración general**: QML consume estado de KDE sólo a través de los
  binarios Go; el backend delega en KWin/KScreen/KConfig/PowerDevil/
  KGlobalAccel/Spectacle/powerprofilesctl/steamosctl/plasma-apply-*. No se
  duplican watchers ni se habla D-Bus desde QML. Las operaciones de escritura
  son atómicas y respetan XDG/permisos. No portar Klipper, Akonadi/KOrganizer
  ni daemons PIM pesados; el portapapeles y calendario propios ya cubren la
  función con archivos JSON/ICS locales.
- **Portal de notificaciones**: en Plasma 6.7/SteamOS
  `/usr/share/xdg-desktop-portal/portals/plasmanotify.portal` apunta a
  `org.freedesktop.impl.portal.desktop.plasmanotify`, que no existe en el
  paquete y hace fallar las notificaciones Flatpak con «The name is not
  activatable». `install.sh` (`install_notification_portal`) escribe/actualiza
  `$XDG_CONFIG_HOME/xdg-desktop-portal/portals.conf` con
  `[preferred] org.freedesktop.impl.portal.Notification=gtk` si el backend
  GTK está presente, preservando comentarios, otras claves y preferencias
  personalizadas (sólo corrige `plasmanotify`); `uninstall` retira únicamente
  esa preferencia. El cambio se aplica al reiniciar sesión o
  `xdg-desktop-portal`.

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

### Visualizador de 29 estilos

- El visualizador de fondo de Kabuto (`modules/music/visualizer/`,
  `modules/music/DesktopVisualizer.qml`, `modules/music/MusicSettings.qml` y
  la tarjeta Configs → Visualizador de audio) adapta el visualizador de
  escritorio de **Ryoku** (GPL-3.0) y su shader `aura`, portado a su vez del
  visualizador orgánico de bordes de **iNiR** (GPL-3.0). **Rayos**
  (`lightning`) y los cinco **estilos ambientales** —Oleaje (`swell`), LED
  (`led`), Aurora (`aurora`), Brasas (`embers`) y Destellos (`sparkles`)—
  adaptan al motor de Kabuto los visualizadores de Caparazón Shell (GPL-3.0,
  mismo linaje), con la rampa de color del tema y Canvas independientes. Los
  siete estilos GPU de Caparazón Shell (`glassSwell`, `glassSolid`,
  `glassSegments`, `rain`, `scope`, `lava` y `retrowave`) usan sus shaders
  `.vert/.frag/.qsb` copiados de upstream y reciben los niveles suavizados de
  `VisualizerMotion`; su capa `gpuLayer` instancia un único `Loader`.
  Mantener la atribución GPL-3.0 en los encabezados y la documentación de
  procedencia.
- Hay **29** estilos: `bars`, `split`, `dots`, `segments`, `wave`, `ribbon`,
  `curtain`, `line`, `helix`, `sparks`, `frame`, `radial`, `orb`, `spiral`,
  `petals`, `aura`, `lightning` (Rayos), `swell` (Oleaje), `led` (LED),
  `aurora` (Aurora), `embers` (Brasas), `sparkles` (Destellos), `glassSwell`
  (Oleaje Cristal), `glassSolid` (Núcleo Cristal), `glassSegments` (Segmentos
  Cristal), `rain` (Lluvia digital), `scope` (Osciloscopio), `lava` (Lava) y
  `retrowave` (Retrowave).
  `SpectrumField` pinta 15 en un pase (`shaders/spectrum.frag` +
  `spectrum.frag.qsb`); `AuraField` pinta `aura` en `shaders/aura.frag` +
  `aura.frag.qsb`; `LightningField` pinta `lightning` con Canvas y los cinco
  campos ambientales (`SwellField`, `LedField`, `AuroraField`, `EmbersField`,
  `SparklesField`) pintan su estilo con Canvas en la caja de colocación
  (x/y/w/h, giro e inclinación). Todos reciben los niveles suavizados de
  `VisualizerMotion`/`VisualizerFeed` y se pliegan con `motion.fade` y el
  silencio de la vista. Si se edita un `.frag`, se recompila con `qsb --qt6`
  y se mantiene el `.qsb`.
- El catálogo y reglas de aplicabilidad viven en `lib/viz.js` (`Viz.styles`,
  `knownStyles`, alias `waves→wave`, `solid→bars`, `circle→orb`,
  `kind: "ambient"`/`"gpu"`, `isAmbient(key)` e `isGpu(key)`); la normalización en `VizItem.qml`
  (`isAmbient`); la matemática pura en `lib/spectrum.js`, `lib/place.js`,
  `lib/aura.js`, `lib/color.js`. No usar singletons de Ryoku,
  `QtQuick.Controls`, colores hex fijos en QML ni estados globales mutables:
  cada pantalla tiene su `VizItem`, `VisualizerView` y `VisualizerFeed`, y el
  sampler `SpectrumFeed` es compartido por referencia. `DesktopVisualizer`
  desmapea su `PanelWindow` cuando está pausado o tras el fundido de silencio
  (`silenceHidden`) para liberar el `QQuickWindow`/contexto GL; el árbol QML y
  el sampler siguen vivos para remaparlo al volver el audio. Los estilos
  ambientales ocultan en Configs los controles que no aplican (forma, grosor,
  crecimiento, rotación polar, reflejo, picos, espejo, voltear, brillo,
  segmentos y bandas) y no instancian más que su campo activo.
- `MusicSettings` persiste en `~/.config/kabuto/music-panel.json` con escritura
  atómica (el legado en `~/.cache/kabuto/music-panel.json` se migra la primera
  vez que falta la configuración) y conserva compatibilidad con `compact`, `visualizer`,
  `desktopVisualizer`, `desktopVisualizerStyle`. El visualizador ocupa el
  monitor completo en capa `Bottom`/`namespace: "utility"`, sin foco, clic ni
  zona exclusiva. Los estilos heredados (`waves`/`solid`) se aceptan como
  alias; el catálogo canónico son los 29.

### Wallpaper Engine (Steam Workshop 431960)

- **`kabuto-wallpaper we-scan`** (Go) descubre bibliotecas Steam (`libraryfolders.vdf`, `~/.steam`, `~/.local/share/Steam`, Flatpak y Snap), valida `project.json` (límite 16 MiB, presets/dependencias con tope 32, tipos `scene`/`video`/`web`, rechazo de `application`, rutas confinadas sin `..`/symlinks) y publica un catálogo con `weType`, `workshopId`, `itemPath`, `preview`, `video` y `schemeColor`. Los **vídeos WE** exponen la ruta real del vídeo como `path` y `kind: "video"`, así que usan el motor QML nativo, la pausa en pantalla completa, la caché H.264 (`optimize`), la paleta (`extract`) y `kabuto-kde-wallpaper` sin proceso externo. **Escenas/web** (`we-scene`/`we-web`, `path` = directorio del taller) usan la vista previa estática como respaldo y, si existe, el motor KDE opcional `linux-wallpaperengine-kde` en `~/.local/opt/linux-wallpaperengine-kde/linux-wallpaperengine` (o `KABUTO_WE_ENGINE`), lanzado por `kabuto-wallpaper we-render` con `--disable-mouse`, `--scaling`, `--screen-root` por pantalla y `--no-fullscreen-pause` cuando la pausa está apagada. `WallpaperSettings` supervisa el proceso (`weRenderProcess`), oculta `WallpaperLayer` sólo mientras el motor externo pinta (`externalWeActive`) y cae a la vista previa si falta el motor o falla; `kabuto-kde-wallpaper`/`Frame`/`extract` resuelven un directorio WE a su preview. La insignia de tipo (`Escena WE`/`Web WE`) y los avisos de estado viven en el panel de Fondos. Enfoque inspirado en Ryoku (GPL-3.0) pero con vídeos nativos y motor específico de KDE (sin daemon ni plugin dentro de `plasmashell`).

### Cava, sampler y espectro

- `kabuto-spectrumfeed` (backend Go) arranca `cava -p <conf>` y publica 128
  bandas en `waves.json` (`~/.cache/kabuto/waves.json`), sin reescribir un
  frame idéntico salvo heartbeat de 1 s. `theme/SpectrumFeed.qml` es el único
  FileView/JsonAdapter y expone `spec` como `list<int>`; `Spectrum.qml` y cada
  `VisualizerFeed.qml` consumen ese binding sin lectores duplicados, con
  `SpectrumMath.js` para el suavizado. `VisualizerFeed` sólo pide la onda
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
  `~/.local/bin/cava.shim`. `Spectrum` en modo compacto, Configs rápidas y
  Marea mantiene `active` sólo mientras hay reproducción o actividad decaendo
  (`playing || hasActivity`) para soltar el sampler y el timer de 33 ms en
  silencio; `kabuto-spectrumfeed` sale si no puede relanzar cava para que
  `SpectrumFeed` aplique backoff, y publica `wave.json` con temporal único +
  rename atómico.

---

## 7. Backend Go, CLI e instalador

### Backend y CLI

- Binarios en `backend/cmd/`: `kabuto-wm` (compositor/ventanas/monitores/
  energía/brillo/iconos/cursor/ventanas/teclado/sesión, `window-action`,
  `close-app`, `handheld`, `window-control`, `window-focus`, `open-app`,
  `status --parts`, `watch-resources`, `disks`, `cpu-model`, `icon-index`
  (índice U/A en streaming para `IconResolver`) y `screen-filter`), `kabuto` (CLI
  unificado: `status`, `doctor`, `path`, `install`, `uninstall`, `update`,
  `repair`, servicio, menús/IPC, `style`, `wallpaper`), `kabuto-state`
  (notificaciones, estado rápido y JSON de config con
  `set`/`merge`/`replace`/`ensure`/`ensure-many` bajo flock), `kabuto-texture`
  (horneado cacheado de la textura: `prepare`/`poster`/`prepare --check`),
  `kabuto-kde-theme`, `kabuto-kde-wallpaper`,
  `kabuto-wallpaper`, `kabuto-spectrumfeed` (con `stop <datadir>` por
  pidfile verificado), `kabuto-clipboard`,
  `kabuto-gcal`, `kabuto-lyrics`, `kabuto-deps` y `kabuto-desktops-daemon`.
- Ayudas compartidas en `backend/internal/kdeutil` (`WithFileLock`,
  `EnsureJSONFile`, `RunTimeout`, `CappedBuffer` de 8 MiB por flujo —corta la
  salida sin cerrar el pipe ni alterar el código de salida del hijo—, XDG y
  escritura atómica),
  `backend/internal/wallpaper` y `backend/internal/texture`.
  Los binarios respetan `XDG_CONFIG_HOME`, `XDG_CACHE_HOME` y
  `XDG_DATA_HOME`; configuración en `$XDG_CONFIG_HOME/kabuto`, caché en
  `$XDG_CACHE_HOME/kabuto`. Escrituras atómicas (temporal + rename) y
  serialización con `flock` cuando leen-modifican-escriben.
- `kabuto-wm` delega en KWin/KScreen/KConfig/PowerDevil/KScreen/PipeWire/etc. y
  no implementa rama Niri (Kabuto es KDE-only). No hay Python de backend.
- **Grabación (`kabuto-wm record`)**: prefiere GPU Screen Recorder (Flatpak o
  binario `gpu-screen-recorder` nativo) con `-a default_output/default_input`
  y códec AAC; si cae a Spectacle (que hasta Plasma 6.8 no graba audio) espera
  a que cree el archivo de vídeo y captura el audio en paralelo con
  `ffmpeg -f pulse` (`@DEFAULT_MONITOR@` para sistema, `@DEFAULT_SOURCE@` para
  micrófono) a `~/.cache/kabuto/record-audio.wav`, pausa/reanuda ambos
  procesos con el estado y mezcla al detener un AAC en el MP4 (`-c:v copy
  -c:a aac`, sin `-shortest` para no truncar el vídeo) antes de borrar el
  temporal. Los avisos no fatales van a `~/.cache/kabuto/record.log` (no a
  stderr, que la UI mostraría como error); `audio: none` no lanza captura
  externa. En sistemas inmutables, `ensure_dependencies()` instala GPU Screen
  Recorder como Flatpak de usuario (`ensure_flatpak_recorder`).
- Los comandos que hablan con systemd o KDE respetan `KABUTO_NO_SYSTEMCTL=1` y
  `KABUTO_NO_KDE_WALLPAPER=1` para pruebas; `--json`, `--dry-run` y
  `--print-script` deben seguir siendo seguros sin efectos laterales.
- **Actualizador y diagnóstico**: `kabuto-update-check.sh` imprime el estado
  en la primera línea y, si el repo tiene cambios locales rastreados, las
  rutas afectadas en las siguientes; `UpdateStatus.dirtyFiles` (basenames,
  `Text.PlainText`) las muestra en la tarjeta de Configs sin levantar el veto
  al repo sucio. `readableUpdateState()` de `kabuto` lee la primera línea
  (tolerando CRLF) y añade las rutas al mensaje. `kabuto doctor` avisa como
  warning (no error) si falta `ddcutil`, igual que el aviso no bloqueante
  `require_brightness_dependencies` de `install.sh`: sólo afecta al brillo de
  monitores externos por DDC/CI; el brillo interno sysfs no lo necesita.
- `kabuto-shell.service` usa `Type=exec`, `ExecStart=@SHELL_LAUNCHER@`,
  `PartOf=graphical-session.target` y `WantedBy=default.target graphical-session.target`:
  arranca con la sesión de systemd aunque Plasma/SteamOS no active
  `graphical-session.target` (sin `After=` que lo bloquee). El lanzador
  `scripts/kabuto-shell` aplica escala, espera el socket de Wayland,
  recupera `DISPLAY` por Xwayland, `XAUTHORITY` y el entorno de sesión,
  exporta `DBUS_SESSION_BUS_ADDRESS` si falta, fija `QT_QPA_PLATFORMTHEME`,
  limita la caché de glifos distance-field por ventana con
  `QSG_DISTANCEFIELD_MAX_TEXTURE_SIZE=2048` (Qt Quick la dimensionaba hasta el
  máximo de la GPU y con varias ventanas/CJK consumía cientos de MB; se puede
  sobreescribir por entorno), acota la atlas de imágenes por ventana con
  `QSG_ATLAS_WIDTH/HEIGHT=1024` y `QSG_ATLAS_SIZE_LIMIT=512` (una barra de
  1920 px creaba una textura de 2048×2048 por ventana) y desactiva las
  texturas de glifos a tamaño completo con
  `QSG_PREFER_FULLSIZE_GLYPHCACHE_TEXTURES=0`; y se mantiene en primer plano
  bajo systemd (`INVOCATION_ID`). Si
  `XAUTHORITY` falta o no es legible, reconstruye la del argumento `-auth`
  del proceso Xwayland (o la cookie legible más reciente del runtime dir /
  `~/.Xauthority`); `kabuto-wm open-app` repite la reparación en
  cada lanzamiento y exporta `DISPLAY=:0` si aparece el socket X0, para que
  las apps X11 (Steam, Proton, ONLYOFFICE…) no mueran con «Authorization
  required» bajo systemd.
  `kabuto-guardian.service` instala el vigilante como servicio user de
  `default.target`/`graphical-session.target` (el autostart XDG antiguo se
  retira) y `scripts/kabuto-repair` reescribe la unit de forma atómica. El
  guardián sondea cada 2 s al arrancar o cambiar la shell y cada 10 s cuando
  lleva estable; la detección de `Graphics device lost` sigue siendo inmediata
  por el tail del log.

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
  `assets` (incluidas las fuentes y `assets/sounds/recore/`), `scripts`
  (incluido `playsound.sh`), `integration/kde/` e `integration/sounds/`; el
  filtro de pantalla se aplica con el perfil ICC que genera el backend y
  `uninstall` retira restos del antiguo efecto `kabutofilter` y el perfil ICC.
  Los binarios Go van a `~/.local/bin`. `install.sh` también
  configura el portal de notificaciones Flatpak en
  `$XDG_CONFIG_HOME/xdg-desktop-portal/portals.conf` (ver §4; se revierte en
  `uninstall`) y recuerda reiniciar la sesión para aplicarlo. No dejes rutas
  locales de desarrollo en scripts ni documentación;
  `scripts/build-backend.sh` usa `GO` o `go` del `PATH`.

---

## 8. Sistema de iconos (lineal-kanji)

Kabuto Shell tiene su propia familia de iconos lineales inspirados en los
trazos de los kanjis. No dependen de una fuente de iconos ni de Nerd Font: son
SVG propios en `assets/icons/line/`, con manifiesto en
`modules/icons/LineIcons.js` y componente reutilizable
`modules/icons/LineIcon.qml`.

Además, los perfiles ReCore/ReCore Paper usan por defecto el estilo de iconos
**pixel 16×16**: `assets/icons/pixel/` (155 SVG: 78 de ReCord intactos bajo
Apache-2.0, `LICENSE-ReCord-Apache-2.0.txt`, y 77 originales Kabuto GPL-3.0,
incluidos los `kabuto-*` que sustituyen arte ReCord poco legible) con
`modules/icons/PixelIcons.js`. `LineIcon` elige pixel o lineal según
`Theme.iconStyle`: `ThemeStyle.iconStyle` global (`auto|line|pixel` en
`style.json`) o, en `auto`, el `profile.icons` del perfil/override; si falta
el equivalente cae al catálogo lineal. El editor y `StyleProfilesPanel`
permiten elegir Automático/Lineales/Pixel y el perfil conserva
`icons: "line" | "pixel"`. Los pixel usan `viewBox="0 0 16 16"`,
`shape-rendering="crispEdges"`, rectángulos de 1×1, `smooth: false` y sin
mipmap; no se mezclan pixel y lineales en el mismo control. No se copian los
iconos Solar/Lucide ni las marcas (Discord, GitHub, logo) del kit de ReCore.
Los iconos de apps y temas externos los indexa `IconResolver` con un único
proceso Go `kabuto-wm icon-index --build` en streaming (`U`/`A`), en lugar de
dos búsquedas `bash`/`find` en QML; conserva los mismos límites de
profundidad, symlinks y prioridades. `LineIcon` usa `mipmap: false` porque los
SVG se rasterizan a su tamaño nativo.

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
detalle fino. En `PowerMenu` los iconos de sesión usan 64 px (74 px en touch)
dentro de las órbitas del sello radial. Al cambiar tamaño se conserva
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
no molestar, mantener despierto, clima (`weather-sun/partly/cloud/fog/rain/
snow/storm`), confirmación (`check`), avisos (`info`, `warning`),
añadir/quitar (`plus`, `minus`), copiar, usuario, auriculares, descarga,
enlaces externos y controles teñidos con tokens.

La auditoría de los símbolos de ReCord/ReCore (`test_recore_symbols_audit.py`)
concluyó que sus iconos Solar/Lucide y sus marcas de terceros (Discord,
GitHub, logo) no se copian: se mantienen los lineales-kanji originales y se
añadieron sólo los símbolos generales que faltaban (`check`, `info`,
`warning`, `plus`, `minus`, `copy`, `user`, `headphones`, `download`,
`external-link`). El set pixel propio de ReCord se integra aparte con su
licencia Apache-2.0 y los huecos propios con pixel originales Kabuto. Las
estrellas de Monitores y los chevrones de reordenar apps de Barra y dock usan
`LineIcon` en lugar de ★/↑/↓.

**Icono de tema/app** (`IconResolver.resolved/source` o `firstOf`) para
identidad de apps (lanzador, dock, ventana activa, `.desktop`, bandeja,
notificaciones), tipos de archivo y servicios externos, y estados sin icono
lineal (cadena semántica de `BarIcons.js` como respaldo). Los iconos de apps
en la bandeja y en la ventana activa conservan siempre su color original (no
se tiñen con los tokens del tema).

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
  ajenos.

---

## 9. Procedencia, licencias y créditos

- **Kabuto Shell** nació como fork de **Caparazón Shell** (GPL-3.0); todo el
  proyecto se distribuye bajo GPL-3.0 y conserva la atribución del upstream.
  Su identidad y rumbo propios están en `PHILOSOPHY.md`; la procedencia legal
  está en `FORK.md`, `NOTICE` y `LICENSE`.
- **Colloid KDE** (GPL-3.0): recursos base de los temas Plasma/Aurorae en
  `integration/kde/upstream/colloid/`; se conservan su `LICENSE`, `AUTHORS` y
  `SOURCE.md`. No se copian assets de Papirus/Tela Circle ni de iconos de
  terceros; sólo se referencia el tema instalado por el usuario.
- **Great Vibes** (SIL OFL 1.1): fuente en `assets/fonts/` con `OFL.txt`.
- **Pixel Operator / Pixel Operator Mono** (CC0 1.0, Jayvee Enaguas /
  HarvettFox96): fuentes en `assets/fonts/` con `LICENSE-PixelOperator.txt`,
  cargadas por `ReCoreFonts.qml` para los perfiles ReCore y ReCore Paper.
- **ReCord** (Apache-2.0) y **ReCore** (GPL-3.0-or-later), de leriart: base
  visual de los perfiles `recore` y `recore-paper` (terminal oscuro/papel con
  señal naranja, paneles rectos, tipografía pixel y efectos CRT),
  reimplementada con datos y QML propios de Kabuto; no se copia código de
  ReCore/ReCord. Se incluye el subconjunto de iconos pixel 16×16 de ReCord en
  `assets/icons/pixel/` bajo Apache-2.0 (`LICENSE-ReCord-Apache-2.0.txt`,
  `README.md`); no se copian Solar/Lucide ni marcas de terceros. Los iconos
  pixel nuevos de huecos son originales de Kabuto (GPL-3.0).
- **Brain_Shell** (AGPL-3.0): inspiración de la idea de filtros de pantalla;
  el generador de perfiles ICC y su LUT de color son originales de Kabuto,
  sin copiar código AGPL.
- **Wallpaper Engine / Steam Workshop**: descubrimiento y validación de `project.json` y bibliotecas Steam inspirados en Ryoku (GPL-3.0, `workshop_library.go`/`steam_libraries.go`), reimplementados en Go; el motor KDE opcional es `WallpaperEngineLover/linux-wallpaperengine-kde` (GPL-3.0), invocado como proceso externo en `~/.local/opt` sin vendorizar su binario.
- **Shaders de máscara Cómic, Pixel 8 Bits, Tinta Acuarela y Terminal CRT**
  (`components/{comic,pixel,acuarela,crt}.{vert,frag,qsb}` y
  `NeonGlass`/`liquidglass`): adaptados de Caparazon Shell (GPL-3.0), a su
  vez basados en shaders de Ezku; se conservan sus encabezados y la
  atribución de licencia.
- **Nothing Phone / Nothing OS, Waybar, Eww/AGS y KDE Plasma Breeze**:
  inspiración estética para los perfiles `nothing`, `waybar`, `dashboard` y
  `breeze`; las paletas y recetas son datos originales de Kabuto, sin código
  ni assets de esos proyectos y sin afiliación con ellos.
- **RECORD Signal Pack** (CC0 1.0, Copyright 2026 leriart): los 32 WAV
  sintetizados originales de `leriart/ReCord` incluidos en ReCore viven en
  `assets/sounds/recore/` con `LICENSE.txt` y `manifest.json`; el tema de
  sonido XDG/KDE `recore` de `integration/sounds/recore/` los mapea a eventos
  estándar y conserva los nombres originales. No es audio extraído de ningún
  juego y no incluye los sets opcionales de Kenney/uisfx.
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
  reglas operativas viven en `CONTRIBUTING.md` y `DESIGN.md`.
