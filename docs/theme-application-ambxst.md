# Cómo aplica Ambxst su tema (y qué falta en Kabuto para llevar cada color a todo el shell)

Fecha de análisis: **2026-12-23**.
Repositorio de referencia: `/tmp/opencode/ambxst` (Ambxst 1.4.2, rama `main`).
Repositorio analizado: `/home/deck/Documents/GitHub/kabuto-shell` (árbol de trabajo abierto; los números de línea corresponden a la fecha indicada).

> **Licencia.** Ambxst es **AGPL-3.0** y Kabuto Shell es **GPL-3.0**. Este
> documento describe patrones, nombres de propiedades y arquitectura; **no
> contiene ni debe usarse para copiar código o assets de Ambxst**. Cualquier
> adopción en Kabuto se reimplementa con los tokens, componentes y estilo
> propios de Kabuto.
>
> **Nota de instantánea.** El árbol de trabajo de Kabuto estaba recibiendo
> cambios en paralelo mientras se redactaba este informe: ya se añadieron las
> variantes de control `focus`, `primary`, `primaryFocus` e `internalbg` a
> `StyleProfiles.js`, `itemColor` a `StyledSurface` y
> `Theme.surfaceItemColor()`, y varios controles de `secondmenu`/`appmenu`
> estaban pasando a `StyledSurface` en el momento de escribir. Las rutas y
> líneas son el estado observado el 23-dic-2026 alrededor de las 23:32; antes
> de implementar una brecha concreta, comprobar el archivo actual (varias
> brechas de §3 pueden estar ya resueltas o en curso).

El objetivo es entender por qué en Ambxst un cambio de paleta, de preset o de
color llega también a **botones, toggles, sliders, chips, iconos, barra, dock y
notificaciones**, y qué le falta a Kabuto para conseguir lo mismo sin romper
los tokens Material 3 (`Theme.m3*`), sin usar `QtQuick.Controls` y sin que
aplicar un preset obligue a cambiar la forma visual del shell si el usuario
pide conservarla.

---

> **Nota de integración (cierre):** este informe es una foto del árbol de
> trabajo durante el análisis. Con posterioridad se retiraron por completo los
> presets/escenas (`scripts/presets.py`, `assets/presets/`, `PresetsPanel.qml`);
> Kabuto aplica ahora tres ejes independientes en **Apariencia**: Forma
> (`FormaPanel.qml` + `shapeBar`/`shapeDock`/`shapeCorners`), Estilo visual
> (`StyleProfiles.js`) y Paleta (`ThemeStyle.style`/`paletteSource`), además de
> las superficies de control `focus`, `primary`, `primaryFocus` e
> `internalbg` con su `itemColor`.

## 1. Cadena de color de Ambxst

### 1.1 Entrada de la paleta: Matugen y presets de color

Ambxst no escribe colores en QML: publica un único JSON de paleta y lo observa
en caliente.

| Etapa | Evidencia en Ambxst | Qué ocurre |
|---|---|---|
| Extracción desde wallpaper | `modules/widgets/dashboard/wallpapers/Wallpaper.qml:425-465` | Ejecuta `matugen image <fuente> --source-color-index 0 -c assets/matugen/config.toml -t <esquema>`. Con `Config.theme.lightMode` añade `-m light`. El esquema por defecto es `scheme-tonal-spot` (`SchemeSelector.qml:14`). |
| Plantilla Matugen | `assets/matugen/config.toml:1-31` | `input_path = "colors.json"` y `output_path = "~/.cache/ambxst/colors.json"`. Declara colores personalizados (`red`, `green`, `yellow`, `blue`, `magenta`, `cyan`, `white`) con `blend = true`. |
| Presets de color | `assets/colors/<Nombre>/{dark,light}.json` (12 nombres, 24 archivos) | Archivos completos de paleta (~100 claves: M3 + `over*` + `*Fixed` + colores personalizados). `Wallpaper.qml:117-140` copia `light.json` o `dark.json` sobre `~/.cache/ambxst/colors.json` y **omite Matugen** mientras haya `activeColorPreset` (`Wallpaper.qml:419-421`). |
| Observador reactivo | `modules/theme/Colors.qml:7-16` | `FileView` con `watchChanges: true` sobre `~/.cache/ambxst/colors.json`; al cambiar hace `reload()` y reinicia `generationTimer` (100 ms). |
| Regeneración de apps externas | `Colors.qml:32-93` | El mismo timer lanza los generadores (`QtCtGenerator`, `GtkGenerator`, `PywalGenerator`, Kitty, Ghostty, WezTerm, Foot, Alacritty, NvChad, Discord, PywalZen). |
| Cambio de modo | `Config.qml:3585-3603`; `Wallpaper.qml:93-104` | `lightMode` elige paleta clara y desactiva `oledMode` (`oledMode: lightMode ? false : theme.oledMode`). Cambiar `lightMode` reaplica el preset de color o vuelve a ejecutar Matugen. |

`Colors.qml` declara el `JsonAdapter` con todos los roles (líneas 95-194) y
expone propiedades reactivas espejo (líneas 196-296), además de:
`warning = adapter.yellow`, `success = adapter.green`,
`criticalText = "#FF6B08"`, `criticalRed = "#FF0028"` y
`availableColorNames` (líneas 298-306) para los selectores de color.

### 1.2 Roles y derivaciones en `Colors.qml`

Ambxst maneja una paleta Material 3 ampliada con nombres propios:

| Familia | Roles en `Colors.qml` | Notas |
|---|---|---|
| Superficies | `background`, `surface`, `surfaceBright`, `surfaceDim`, `surfaceContainer`, `surfaceContainerLow/High/Highest/Lowest`, `surfaceVariant`, `surfaceTint` | `background` es el color base (o `#000000` con `oledMode`). |
| Acentos | `primary`, `secondary`, `tertiary`, `error` y sus `*Container`, `*Fixed`, `*FixedDim` | Los `*Fixed` vienen de Matugen/presets de color. |
| Tintas M3 | `overBackground`, `overSurface`, `overSurfaceVariant`, `overPrimary`, `overPrimaryContainer`, `overSecondary`, `overSecondaryContainer`, `overTertiary`, `overTertiaryContainer`, `overError`, `overErrorContainer`, `over*Fixed`, `over*FixedVariant` | El prefijo `over` sustituye a `on` de Material 3. |
| Inversos y neutros | `inversePrimary`, `inverseSurface`, `inverseOnSurface`, `outline`, `outlineVariant`, `scrim`, `shadow` | |
| Colores de acento libres | `red`, `green`, `yellow`, `blue`, `magenta`, `cyan`, `white`; sus `*Container`, `over*`, `*Source`, `*Value`, `light*` | Definidos por Matugen (`custom_colors`) y usados por presets como Frutiger Aqua. |
| Semánticos | `warning`, `success`, `criticalText`, `criticalRed` | Atajos de estado para avisos y urgencia crítica. |

Derivación clave (`Colors.qml:196-207`):

- `background = oledMode ? "#000000" : adapter.background`
- `surface = background` teñido con `overBackground` al **10 %**
- `surfaceBright = background` teñido con `overBackground` al **20 %**
- `surfaceDim`, `surfaceContainer*`, `surfaceVariant`, `surfaceTint` salen
  directamente del adaptador (Matugen/preset de color).

La consecuencia práctica es que `background`, `surface` y `surfaceBright` son
tres tonos distintos aunque el preset no los defina por separado; los
halftones que usan `background` como puntos sobre `surface`, o los bordes con
`surfaceBright`, funcionan sin colores literales.

### 1.3 Resolución de color y variantes (`Config.qml`, `Styling.qml`, `StyledRect.qml`)

1. **`Config.theme`** (`config/Config.qml:159-518`, defaults en
   `config/defaults/theme.js`) contiene:
   - opciones globales: `oledMode`, `lightMode`, `roundness`, `font`,
     `fontSize`, `monoFont`, `monoFontSize`, `tintIcons`, `enableCorners`,
     `animDuration`, `shadow*`;
   - 19 variantes `sr*`: `srBg`, `srPopup`, `srInternalBg`, `srBarBg`,
     `srPane`, `srCommon`, `srFocus`, `srPrimary`, `srPrimaryFocus`,
     `srOverPrimary`, `srSecondary`, `srSecondaryFocus`, `srOverSecondary`,
     `srTertiary`, `srTertiaryFocus`, `srOverTertiary`, `srError`,
     `srErrorFocus`, `srOverError`.
   - Cada variante guarda: `gradient` (paradas `[rol_o_hex, posición]`),
     `gradientType` (`linear`/`radial`/`halftone`), `gradientAngle`,
     `gradientCenterX/Y`, parámetros `halftone*`, `border: [rol, grosor]`,
     `itemColor` (rol o hex), `opacity` y `label`.
   - El valor por defecto de `itemColor` es la clave del sistema:
     `srBg`/`srPopup`/`srInternalBg`/`srPane`/`srCommon`/`srFocus`/`srBarBg`
     → `overBackground`; `srPrimary` → `overPrimary`;
     `srOverPrimary` → `primary`; `srError` → `overError`;
     `srOverError` → `error`, etc. (ver `theme.js:19-341`).
2. **`Config.resolveColor(valor)`** (`Config.qml:3743-3754`) resuelve:
   - un hex o `rgb(...)` literal → se usa tal cual;
   - un nombre de rol (`"primary"`, `"overPrimary"`, `"surfaceBright"`, …) →
     `Colors[nombre]`;
   - vacío o desconocido → `transparent`.
   `resolveColorWithOpacity` (`Config.qml:3756-3761`) hace lo mismo con alfa.
3. **`Styling.getStyledRectConfig(variant)`** (`Styling.qml:20-83`) traduce el
   nombre corto de variante al objeto `Config.theme.sr*` correspondiente:
   `bg`, `popup`, `internalbg`, `barbg`, `pane`, `common`, `focus`,
   `primary`, `primaryfocus`, `overprimary`, `secondary`,
   `secondaryfocus`, `oversecondary`, `tertiary`, `tertiaryfocus`,
   `overtertiary`, `error`, `errorfocus`, `overerror`.
   `transparent` es un caso interno que reutiliza la configuración de `srBg`
   con opacidad, borde y radio forzados a 0. Un nombre desconocido cae a
   `common`. `Styling.radius(offset)` y `fontSize(offset)` aplican el
   `roundness`/tipografía globales.
4. **`Styling.srItem(variant)`** (`Styling.qml:85-88`) devuelve
   `Config.resolveColor(variantConfig.itemColor)`. **Importante:** no es lo
   mismo que el rol `overX`:

   | Llamada | Variante configurada | `itemColor` por defecto | Resultado |
   |---|---|---|---|
   | `srItem("overprimary")` | `srOverPrimary` | `"primary"` | **Acento** (`Colors.primary`), pensado para iconos/texto sobre superficies neutras |
   | `srItem("primary")` | `srPrimary` | `"overPrimary"` | Tinta **sobre relleno primary** |
   | `srItem("error")` | `srError` | `"overError"` | Tinta sobre relleno de error |
   | `srItem("overerror")` | `srOverError` | `"error"` | Acento de error sobre fondo neutro |
   | `srItem("common")` / `"pane"` / `"bg"` / `"focus"` | variante neutra | `"overBackground"` | Tinta neutra del fondo |

   Por eso en Ambxst se ve `Styling.srItem("overprimary")` en casi todos los
   iconos y sliders (es el acento), y `styledBg.item` / `srItem("primary")`
   en textos sobre botones rellenos de acento.
5. **`StyledRect.qml`** (`modules/components/StyledRect.qml:7-222`) es el único
   contenedor temático. Resuelve `variantConfig`, las paradas con
   `Config.resolveColor`, `halftoneDotColor`/`halftoneBackgroundColor`, borde,
   color sólido, `opacity` y `radius`; dibuja gradiente lineal/radial con
   shaders, halftone con shader o color sólido; aplica la opacidad **solo al
   fondo**; pinta el borde en una capa superpuesta; expone
   `readonly property color itemColor` y `property color item` (líneas 51-52),
   que es la tinta que corresponde a ese fondo. Cualquier cambio en
   `Colors`/`Config.theme` reconstruye el binding automáticamente.

### 1.4 `oledMode`, `lightMode` y `tintIcons`

| Ajuste | Dónde se define | Efecto real |
|---|---|---|
| `oledMode` | `theme.js:4`; `Colors.qml:196`; `Config.qml:3585` | Si está activo y no hay `lightMode`, `background` pasa a `#000000`; como `surface` y `surfaceBright` se derivan de `background`, toda la escalera de superficies se vuelve negra/teñida. Los `surfaceContainer*` siguen viniendo del adaptador. |
| `lightMode` | `theme.js:5`; `Config.qml:3586, 3593-3603`; `Wallpaper.qml:93-104, 441-456` | Fuerza `oledMode=false`; ejecuta Matugen con `-m light` o copia `<preset>/light.json`; el tema claro cambia la paleta completa, no solo un flag. |
| `tintIcons` | `theme.js:11`; `Config.qml:3591`; `Tinted.qml:58` | Activa globalmente el teñido de iconos de app/imagen con la paleta. `ToggleButton` puede activar tintado puntual (`iconTint`, `iconFullTint`); la barra tiene flags propios `bar.launcherIconTint` / `bar.launcherIconFullTint`. |

### 1.5 Presets y presets de color: cómo se relacionan con la forma

Ambxst tiene dos capas de archivos distintas:

- **Presets de tema/escena** (`assets/presets/<Nombre>/`): incluyen
  `theme.json` (con `roundness`, fuentes, sombras, `lightMode`/`oledMode`,
  `tintIcons` y los 19 `sr*` completos), `bar.json`, `dock.json`,
  `compositor.json`, `performance.json`, etc. `PresetsService.loadPreset()`
  (`modules/services/PresetsService.qml:67-89`) copia esos JSON sobre
  `~/.config/ambxst/config/` y `Config` los recarga con `FileView`. Por eso
  los presets oficiales sí cambian forma (`roundness` 0/14/16, tipografía,
  bordes, halftone) **y** estilo de superficies **y** colores.
- **Presets de color** (`assets/colors/<Nombre>/{dark,light}.json`): solo
  paleta de roles, independiente del preset de tema. Cambian todos los
  colores que referencian las recetas `sr*`, pero no `roundness` ni las
  recetas de forma/textura. Es la separación que a Kabuto le interesa imitar:
  **la paleta es una capa de color independiente de la forma**.

Ambxst no tiene un botón "conservar forma" en presets de tema: si se copia
`theme.json`, cambia `roundness` y los `sr*`. La ortogonalidad real que ofrece
es: paleta/color por un lado (`colors.json` + presets de color) y forma/receta
de superficies por otro (`theme.json`). En Kabuto, la instantánea actual
resolvió esa separación por ejes independientes (**Forma** / **Estilo visual**
/ **Paleta**: `ThemeStyle.shapeBar/shapeDock/shapeCorners`, `FormaPanel.qml`,
`StyleProfilesPanel.qml` usando `setProfile`); el subsistema de escenas que
antes existía (`PresetsPanel.qml`, `scripts/presets.py`, `assets/presets/`,
`tests/test_presets.py`) ya no está en el árbol. La asignatura pendiente sigue
siendo que la **capa de color** sea igual de independiente, persistible y
llegue a todos los controles; si se reintroducen escenas/presets, deben
diseñarse sobre esos ejes sin acoplarlos.

---

## 2. Cómo cada tipo de control consume el tema en Ambxst

### 2.1 Regla general

1. Todo contenedor visible es un `StyledRect` con un `variant` semántico
   (`bg`, `popup`, `pane`, `common`, `internalbg`, `focus`, `primary`,
   `primaryfocus`, `error`, etc.), nunca un color literal salvo casos
   justificados (por ejemplo `transparent` o colores de urgencia).
2. El primer plano (texto/icono) se lee del propio fondo o de un token
   emparejado:
   - `StyledRect.item` / `styledRect.itemColor` cuando el texto vive dentro de
     un `StyledRect` cuyo variant puede cambiar (`primary` → `overPrimary`,
     `focus` → `overBackground`, `error` → `overError`…);
   - `Styling.srItem("overprimary")` para acento (`primary`) sobre superficies
     neutras;
   - `Styling.srItem("primary")` para tinta sobre relleno de acento;
   - `Colors.overBackground` / `Colors.outline` para texto normal/secundario.
3. Los estados de interacción se implementan **cambiando de variante** o con
   una capa superpuesta de `srItem("overprimary")` a opacidad baja
   (0.15–0.25 hover, 0.5 pressed), no con `Qt.lighter()` ni colores nuevos.
4. El radio y la tipografía salen de `Styling.radius(offset)` y
   `Styling.fontSize(offset)`; las animaciones de `Config.animDuration`.

### 2.2 Botones: patrón normal / hover / pressed / active

Ambxst no tiene un único `Button.qml`: usa `Button` de QtQuick.Controls con
`background` y `contentItem` propios (Kabuto no puede importar
`QtQuick.Controls`, pero sí reproducir el patrón con `Item`/`MouseArea`/
`HoverHandler`/`StyledSurface`). Los patrones observados son:

| Tipo / archivo | Fondo normal | Hover | Pressed | Activo / seleccionado | Texto / icono |
|---|---|---|---|---|---|
| Botón de acción de notificación (`NotificationActionButtons.qml:57-69`) | `common` | `focus` | `primary` | — | `styledBg.item` (cambia con la variante); crítico: `criticalRed` + texto `shadow` |
| Botón de descartar notificación (`NotificationDismissButton.qml:19-49`) | `common` | `focus` | `error` | — | `error` normal, `overError` pressed, `criticalRed` crítico |
| Botón de expandir grupo (`NotificationGroupExpandButton.qml:17-20`) | `common` | `focus` | — | `primary`; activo+hover `primaryfocus` | `StyledRect.item` |
| `ControlButton` de Configs rápidas (`widgets/dashboard/widgets/ControlButton.qml:19-38`) | `pane` | `focus` | — | `primary`; activo+hover `primaryfocus` | `root.item` (el propio `StyledRect`); radio 0 si activo, `radius(4)` si no |
| Botón de barra (`bar/ControlsButton.qml:41-72`, `bar/clock/Clock.qml:43-57`, `bar/BatteryIndicator.qml:54-66`) | `bg` | overlay `srItem("overprimary")` a 0.25 | — | popup abierto: `primary` | icono `srItem("overprimary")` o `buttonBg.item` si está abierto; texto `buttonBg.item` / `overBackground` |
| `ToggleButton` (`components/ToggleButton.qml:33-97`) | `bg` | overlay `parent.item` a 0.25 | overlay `parent.item` a 0.5 | según `buttonIcon`/estado externo | glifo/icono `srItem("overprimary")`, pressed `Colors.background`; icono de imagen con `Tinted` (`iconTint`/`fullTint`) |
| Pin de barra/dock (`BarContent.qml:411-442`, `DockContent.qml:421-433`) | `bg` no fijado | `bg` + overlay `overprimary` a 0.25 | overlay 0.5 | fijado: `primary` | fijado `buttonBg.item`; suelto `overBackground`/`srItem("overprimary")` |
| `DockAppButton` (`dock/DockAppButton.qml:48-65, 128-189`) | sin fondo | `focus` opacidad 0.7 | `focus` opacidad 1.0 | icono de app `Tinted` con paleta; indicadores `srItem("overprimary")` activo vs `overBackground` 40 % | icono de app con `Tinted` |
| `ActionGrid` (`components/ActionGrid.qml:99-104, 253-344`) | botón transparente; highlight móvil `StyledRect` con la variante de la acción (por defecto `primary`) | hover/foco cambia `currentIndex` y mueve el highlight | icono `overprimary` | icono del botón actual `highlight.item` (o `srItem("primary")`); resto `overBackground` | icono de imagen con `MultiEffect.colorizationColor` igual que el glifo |
| `SegmentedSwitch` (`components/SegmentedSwitch.qml:10-132`) | contenedor `common`; resaltado móvil `focus` | — | — | resaltado en la opción actual | icono/texto seleccionado `srItem("overprimary")`, resto `overBackground` |
| `SearchInput` (`components/SearchInput.qml:7-83, 85-95`) | `pane` | — | — | prefijo `primary` | icono `srItem("overprimary")`; texto prefijo `srItem("primary")`; `TextField` texto `overBackground`, placeholder `outline` |
| Botones de paneles/ajustes (`ThemePanel.qml:30-55, 1187-1264`, `ShellPanel.qml:405-492`, `SystemPanel.qml:349-444`) | `pane` o `common` | `focus` | — | seleccionado `primary` | icono/texto `item` o `srItem("overprimary")`; en `ThemePanel` las etiquetas de variante usan `StyledRect` con `variant: modelData.id` y `color: variantTag.item` |

### 2.3 Toggles, switches y segmentados

- **`SegmentedSwitch`**: el contenedor es `common`; el resaltado que se
  desliza es `focus`; las opciones son botones planos transparentes; la opción
  activa pinta icono y etiqueta con `srItem("overprimary")` (acento), el resto
  con `Colors.overBackground`. Las imágenes de opción solo cambian opacidad
  (0.7 → 1.0). El ancho/posición del resaltado animan con
  `Config.animDuration / 2`.
- **Switches** (`ThemePanel.qml:363-405, 456-472`, `ShellPanel.qml:190-200`,
  `PanelTitlebar.qml:120-130`): el control nativo `Switch` se estiliza con:
  - pista activa: `Styling.srItem("overprimary")` (acento);
  - pista inactiva: `Colors.surfaceBright`;
  - borde activo: `srItem("overprimary")`; inactivo: `Colors.outline`;
  - asa activa: `Colors.background`; inactiva: `Colors.overSurfaceVariant`.
- **Botones toggle** (`ToggleButton.qml`) y **chips seleccionables**
  (`ThemePanel.qml:1187-1350`): el estado activo usa variante `primary` o el
  borde/relleno de acento; el hover nunca inventa un color: superpone
  `srItem("overprimary")` al 0.15–0.25.

### 2.4 Sliders

| Componente | Pista | Relleno | Asa | Icono / tooltip |
|---|---|---|---|---|
| `StyledSlider.qml:32-46, 126-197, 305-340` | `Colors.surfaceBright` | `progressColor`, por defecto `Styling.srItem("overprimary")` | `Colors.overBackground` (vertical: `iconColor`) | icono `overBackground` → hover `overprimary`; tooltip `popup` |
| `ControlSliderRow.qml:17, 73-105, 124-192` | `Colors.surfaceBright` | `progressColor` (`overprimary`) | `Colors.overBackground` | icono `overBackground` → hover `overprimary` |
| `VolumeSlider.qml` / `MicSlider.qml` (`modules/bar`) | anillo/pista del `bg` | `srItem("overprimary")`; silenciado `Colors.outline` | — | icono `overprimary` |
| `PositionSlider.qml` | `progressColor` configurable; por defecto `srItem("overprimary")` | — | — | — |
| `CircularControl.qml:6-32, 128-199` | variante `pane` (opcional sin fondo con `showBackground: false`); resto de arco `Colors.outline` | `accentColor` que pasa quien lo usa (normalmente `srItem("overprimary")` o rol de borde) | manija e icono `Colors.overBackground` | icono `overBackground`, rota/escala con `Config.animDuration` |

### 2.5 Chips, píldoras y otros controles

- **Chips de filtro/etiqueta** (`ThemePanel.qml:1187-1350`): cada etiqueta es
  un `StyledRect` con `variant` igual al id de la variante; el texto/check usa
  `variantTag.item`; hover con overlay `srItem("overprimary")` al 0.15.
- **Píldoras** (pin de dock, botones de barra, `ControlsButton`): usan
  `StyledRect` con formas/radios pasados por `startRadius`/`endRadius` y
  transiciones de variante (`bg` ↔ `primary`, `bg` + overlay ↔ `focus`).
- **`OptionMenu`/`ContextMenu`/`StyledToolTip`**: fondos `popup` (tooltip
  `StyledToolTip.qml:20-31`) y texto/acentos de `Colors.overBackground`,
  `defaultHighlightColor = srItem("overprimary")` (`OptionsMenu.qml:52`).

### 2.6 Iconos y `Tinted.qml`

Ambxst usa mayormente iconos de fuente (`Icons.font`), cuyo color se asigna
directamente con `Colors.*`, `StyledRect.item` o `srItem(...)`. Para iconos de
imagen/app existe `components/Tinted.qml`:

- `active` por defecto = `Config.tintIcons` (`Tinted.qml:58`).
- **Modo paleta** (por defecto, `fullTint: false`): toma una paleta optimizada
  de 26 roles (`Tinted.qml:13-24`), la sube como textura y un shader remapea
  los píxeles del icono a la paleta activa (`Tinted.qml:98-110`). Se usa en
  lanzador, iconos de app del dock, escritorio, bandeja, workspaces y dock
  integrado.
- **Modo tinte plano** (`fullTint: true`): `MultiEffect` con
  `colorization: 1.0` y `colorizationColor: Styling.srItem("overprimary")`
  (`Tinted.qml:88-95`), es decir, el **acento primary**.
- Controles como `ToggleButton` permiten forzar `iconTint`/`iconFullTint`
  (`ToggleButton.qml:16-17, 91-96`), y la barra tiene los flags
  `bar.launcherIconTint` / `bar.launcherIconFullTint`.

### 2.7 Ventanas, popups y menús

- **`BarPopup.qml`** (`components/BarPopup.qml:12-274`): ventana de popup
  anclada al widget de barra; el fondo es un `StyledRect` con
  `variant: root.variant` (por defecto `"popup"`), `enableShadow: true`,
  `radius: Styling.radius(8)`, padding configurable, animación de opacidad y
  escala (`Config.animDuration`). Los popups de controles de barra y reloj
  heredan ese `variant: "popup"`; otros popups pueden pedir `bg`/`pane`.
- **Paneles grandes** (`Dashboard`, `Settings`, `LauncherView`,
  `notch`): contenedores `bg`/`pane`/`common`; las tarjetas y secciones usan
  `pane` o `common`; los campos de búsqueda `pane`.
- **Menús contextuales/opciones**: `popup` para el contenedor; el resaltado
  de la opción hover es `srItem("overprimary")` (o color específico
  `highlightColor` por ítem, p. ej. `error`/`tertiary` en presets).

### 2.8 Barra, dock y notificaciones

| Zona | Fondo | Controles / texto | Estados |
|---|---|---|---|
| **Barra** | `BarBg.qml:34-54`: `StyledRect` `variant: "barbg"` con máscara de esquinas; la opacidad de `srBarBg` decide si se pinta (`Config.showBackground`); sombra y marco opcionales. | Botones de módulos: `StyledRect` `bg` con hover overlay o `primary` cuando su popup está abierto; iconos `srItem("overprimary")` o `item`. | `pinned` en barra: `primary` + `item`; hover/pressed por overlay. |
| **Dock** | `DockContent.qml:280-410`: `StyledRect` `variant: "bg"` (tema `default` con máscara) o `floating`; controles internos con `bg`/`focus`/`primary`. | `DockAppButton`: `focus` en hover/pressed; icono de app con `Tinted` (paleta o tinte global); indicadores activos `srItem("overprimary")`; pin `primary`/`focus`; botón overview `focus`. | Hover opacidad 0.7, pressed 1.0; pin cambia variante; separadores propios. |
| **Notificaciones** | Popup en `PanelWindow` overlay (`NotificationPopup.qml`); grupos con `StyledRect` `variant: "internalbg"` (`NotificationGroup.qml:141-145`); cada notificación expandida usa fondo/acciones propios. | Texto principal `overBackground`; secundario `outline`; icono de app `srItem("overprimary")`; crítico `criticalText`/`criticalRed`; acciones `common`→`focus`→`primary`; descartar `error`; icono de app sobre `surfaceBright` con borde crítico `criticalRed`. | Botones con variante por pressed/hover; crítico con rayas diagonales y colores propios. |

### 2.9 Tabla maestra de mapeo: Ambxst → Kabuto

Leyenda de estado en Kabuto a la fecha de este análisis:
**existe** = ya está en `Theme.qml`/`StyledSurface`/`StyleProfiles`;
**parcial** = existe el dato/token pero los controles aún no lo consumen;
**falta** = no hay token/variante equivalente.

| Rol / expresión Ambxst | Cómo se usa en Ambxst | Equivalente recomendado en Kabuto | Estado |
|---|---|---|---|
| `background` | Base de `surface`; fondo de ventanas/popups | `Theme.m3Background` / `Theme.surfaces.bg` | existe (`Theme.qml:59-88`) |
| `surface` | Fondo de `pane`/`common`; derivado al 10 % | `Theme.m3Surface` / `Theme.surfaces.common`/`pane`/`card` | existe |
| `surfaceBright` | `focus`, bordes, pistas de slider; derivado al 20 % | `Theme.m3SurfaceBright`; `Theme.surfaces.focus` | existe |
| `surfaceDim` | `barbg` | `Theme.m3SurfaceDim` / `Theme.surfaces.bar` | existe |
| `surfaceContainer*` | Tarjetas y capas internas | `Theme.m3SurfaceContainer*` / `surfaces.card/chip/pane/internalbg` | existe |
| `surfaceVariant`, `surfaceTint` | Halftones, bordes, reflejos | `Theme.m3Colors.surfaceVariant` / `surfaceTint`; exponer como `m3SurfaceVariant`/`m3SurfaceTint` si se usa en QML | parcial (solo en `m3Colors`) |
| `primary` / `secondary` / `tertiary` / `error` | Acento y estados | `Theme.m3Primary` / `m3Secondary` / `m3Tertiary` / `m3Error` | existe |
| `*Container` (`primaryContainer`, `secondaryContainer`, `tertiaryContainer`, `errorContainer`) | Fondos suaves, `primaryfocus`, errores | `m3PrimaryContainer`, `m3ErrorContainer`; añadir tokens para `secondaryContainer`/`tertiaryContainer`/`on*Container` | parcial (resueltos en `m3Colors`, no todos expuestos) |
| `*Fixed`, `*FixedDim` | Presets Frutiger/Liquid Glass (`primaryFixed`, etc.) | `m3Colors.primaryFixed` etc.; exponer tokens si se usan en QML | parcial (derivados por mezcla en `StyleProfiles.js:1474-1479`; precisión limitada) |
| `overBackground`, `overSurface` | Texto principal sobre superficies neutras | `Theme.text` / `Theme.m3OnSurface` (alias `overBackground` en `m3Colors`) | existe |
| `overSurfaceVariant` | Texto secundario | `Theme.textDim` / `Theme.m3OnSurfaceVariant` | existe |
| `overPrimary` | Texto sobre relleno primary | `Theme.m3OnPrimary` / `surfaces.primary.itemColor` | existe token; controles no usan `itemColor` |
| `overPrimaryContainer`, `overSecondary*`, `overTertiary*`, `overError`, `overErrorContainer` | Tintas de botones/estados | `Theme.m3Colors.over*`; añadir `m3OnSecondary`, `m3OnTertiary`, `m3OnError`, `m3OnPrimaryContainer`… | parcial |
| `over*` de colores libres (`overBlue`, `overCyan`, `overWhite`, …) | Frutiger Aqua y halftones | `Theme.m3Colors.overWhite`, `overWhiteContainer`, `blueContainer`, `greenContainer`, `cyan` (resueltos en `resolvePalette`) | parcial (no todos expuestos como propiedad tipada) |
| `outline`, `outlineVariant` | Bordes y separadores | `Theme.m3Outline`, `Theme.m3OutlineVariant` / `hairline` | existe |
| `scrim`, `shadow` | Scrim de menús, sombras | `Theme.shadowColor`; `PowerMenu` ya deriva `scrimColor`/`farewellInk` de tokens M3 (`PowerMenu.qml:47-54`); añadir `Theme.scrim` si se generaliza | parcial |
| `warning`/`success`/`criticalText`/`criticalRed` | Avisos y urgencia crítica | `m3Error`/`m3Tertiary`/`m3ErrorContainer`; añadir tokens semánticos si se portan notificaciones críticas | falta como tokens semánticos |
| `itemColor` / `StyledRect.item` | Tinta que corresponde al fondo de la variante | `StyledSurface.itemColor` y `Theme.surfaceItemColor(variant)` (solo para variantes que existan en `Theme.surfaces`; si no, cae a `common.itemColor`) | existe y ya se usa en la mayoría de botones migrados; faltan badges, sliders, overlays y algunas tarjetas |
| `srItem("overprimary")` | Acento (`primary`) sobre superficie neutra | `Theme.m3Primary` (o alias nuevo `Theme.controlAccent`); **no** usar `surfaceItemColor("overprimary")`: no hay variante `overprimary` en `Theme.surfaces` y devolvería la tinta de `common` | parcial (la mayoría usa `m3Primary` directo) |
| `srItem("primary")` / `srItem("error")` | Tinta sobre relleno primary/error | `Theme.m3OnPrimary` / `Theme.m3Colors.overError`; para `primary` puede usarse `Theme.surfaceItemColor("primary")`; para `error` solo si se añade la variante `error` a `StyleProfiles.js` (hoy caería a `common`) | parcial |
| Variante `bg` | Fondo general / `srBg` | `StyledSurface variant: "bg"` (`Theme.surfaces.bg`) | existe |
| Variante `popup` | Popups y tooltips | `StyledSurface variant: "popup"` | existe |
| Variante `barbg` | Fondo de barra | `StyledSurface variant: "bar"` | existe |
| Variante `pane` | Tarjetas/paneles y fondos de control | `StyledSurface variant: "pane"` | existe; usado en algunas tarjetas/controles, quedan focos con `Theme.chip`/`card` |
| Variante `common` | Fondo por defecto de controles/paneles | `StyledSurface variant: "common"` / `"card"` | existe; usado en tarjetas y varios controles |
| Variante `internalbg` | Contenedor interior de otro panel | `StyledSurface variant: "internalbg"` (añadido a `SURFACE_VARIANTS` en `StyleProfiles.js:35-41`) | existe y ya se usa en switches/sliders/menús; quedan `AppTile`, `StyleProfilesPanel`, etc. |
| Variante `focus` | Hover/selección suave | `StyledSurface variant: "focus"` o `Theme.chipHover` como respaldo M3 | existe y es el hover estándar de los controles migrados; faltan estados pressed/foco |
| Variante `primary` | Botón/toggle activo, pressed, acción principal | `StyledSurface variant: "primary"`; respaldo `Theme.m3Primary` | existe y se usa en botones/toggles/tarjetas activas migradas |
| Variante `primaryfocus` | Activo + hover | `StyledSurface variant: "primaryFocus"`; respaldo `m3PrimaryContainer` | existe; usado en algunos (UpdateChip, Network…) pero falta en QuickTile/SegmentedChoice/activos+hover de varios |
| Variante `overprimary` | Acento sobre superficie neutra | No es fondo de botón: usar tinta `Theme.m3Primary`; `surfaceItemColor("overprimary")` no existe y cae a `common` | n/a |
| Variantes `error`/`errorfocus`/`overerror` | Botones destructivos/errores | Hoy solo existen como tokens M3 (`m3Error`, `m3ErrorContainer`, `m3OnErrorContainer`/`m3Colors.overError`); si se quiere textura por perfil, añadir `error`/`errorFocus` a `SURFACE_VARIANTS` y a todos los perfiles antes de usar `StyledSurface variant: "error"` | falta |
| Variantes `secondary`, `tertiary`, `error` y `*focus`/`over*` | Variantes de acento/estado | Respaldo M3 (`m3Secondary`/`m3Tertiary`/`m3Error`/`m3ErrorContainer`) o añadir variantes `error`/`errorFocus`/`secondary`/`tertiary` a `StyleProfiles.js` si un perfil quiere textura propia | falta como variantes de perfil (los perfiles solo traen `bg/popup/bar/dock/rail/card/chip/pane/common/focus/primary/primaryFocus/internalbg`) |

---

## 3. Estado actual de Kabuto y brechas frente a Ambxst

### 3.1 Lo que Kabuto ya tiene

Kabuto ya tiene una base sólida para este modelo:

- `theme/Theme.qml` deriva la paleta M3 desde `MatugenPalette` y resuelve
  roles extra con `StyleProfiles.resolvePalette` (líneas 29-84). Expone
  `m3Surface*`, `m3Primary`, `m3OnPrimary`, `m3Secondary`, `m3Tertiary`,
  `m3Error*`, `m3Outline*`, alias `surface/text/textDim/chip/chipHover/hairline`
  y `iconTint*`/`lightSurface` (líneas 50-145).
- `theme/StyleProfiles.js` resuelve paletas con los roles de Ambxst
  (`resolvePalette`, líneas 1382-1497) y superficies con `kind`
  `solid/linear/radial/halftone`, paradas por rol, `opacity`, borde e
  `itemColor` (`resolveSurfaceWithPalette`, líneas 1520-1566; `itemColor`
  resuelto en 1563).
- `SURFACE_VARIANTS` ya incluye las variantes de control
  `focus`, `primary`, `primaryFocus` e `internalbg` además de
  `bg/popup/bar/dock/rail/card/chip/pane/common` (`StyleProfiles.js:35-41`).
  Los perfiles ya definen esas cuatro variantes; por ejemplo Kabuto en
  `StyleProfiles.js:484-522` y Manga/Retro/GNOME/Frutiger en sus bloques
  `surfaces`.
- `components/StyledSurface.qml` pinta la superficie resuelta con `Canvas`
  (sólido, degradado lineal/radial, halftone, borde, radio o chaflán) y
  expone `readonly property color itemColor` desde `surface.itemColor`
  (`StyledSurface.qml:88-90`). `Theme.surfaceItemColor(name)` devuelve esa
  tinta con respaldo `m3OnSurface` (`Theme.qml:116-119`).
- `components/StyledSurface.qml` se usa ya en las superficies grandes:
  tarjeta/raíl/buscador del menú de apps (`modules/appmenu/AppMenu.qml`),
  tarjeta/raíl del menú secundario (`modules/secondmenu/SecondMenu.qml`),
  `ConfigCard` (`modules/secondmenu/ConfigCard.qml:40-45`), barra
  (`modules/bar/Bar.qml:790-798`), dock (`modules/dock/Dock.qml:730-740`),
  menús de bandeja/dock y vistas previas de perfil
  (`modules/secondmenu/StyleProfilesPanel.qml`).
- `theme/ThemeStyle.qml` separa perfil visual (`profile`) de estilo de paleta
  (`style`/`paletteSource`) y de forma (`shapeBar`, `shapeDock`,
  `shapeCorners`, líneas 48-60, 128-170, 212-230); guarda `style.json` y
  permite aplicar cada eje por separado. `Theme.qml:17-23` aplica esos overrides con
  `StyleProfiles.applyShape()` (`StyleProfiles.js:1589-1613`), que solo toca
  barra, dock y esquinas del perfil sin modificar sus superficies, sombras o
  tipografía. `FormaPanel.qml` expone esos tres selectores en
  `AppearancePanel.qml` (pestañas Forma/Estilo visual/Paleta).
- El subsistema de escenas/presets que había (`PresetsPanel.qml`,
  `scripts/presets.py`, `assets/presets/`, `tests/test_presets.py`,
  `apply --keep-profile`) **se retiró durante la instantánea**; la tarjeta
  Apariencia ahora tiene pestañas Forma/Estilo visual/Paleta y
  `tests/test_shell_shape.py` / `tests/test_style_selector.py` exigen que
  `AppearancePanel.qml` use `FormaPanel` y `ThemeStyle.setProfile` (no
  `applyProfile`) y que no monte `PresetsPanel`. Lo que sobrevive es la
  separación de ejes Forma/Estilo/Paleta; el color persistible y las escenas
  futuras siguen siendo recomendación (§4.5).
- Durante la instantánea se está migrando la mayoría de controles de
  `appmenu`, `bar`, `dock`, `secondmenu` y notificaciones a `StyledSurface` +
  `surfaceItemColor`; los detalles de §3.5 indican qué estaba migrado y qué
  quedaba pendiente en ese momento.
- Kabuto ya tiene equivalentes de varios conceptos de Ambxst:
  `LineIcon`/`IconImage` + `Theme.iconTint*`, `DockRecolor.js` para el estado
  de iconos del dock (idle/running/focused/hovered/pressed), `StyledSurface`
  con recetas de perfil, paletas dinámicas por wallpaper/accent y ejes
  independientes Forma/Estilo/Paleta (`FormaPanel.qml`, `ThemeStyle.shape*`).

### 3.2 Brechas de la cadena de color y de la separación color/forma

| Brecha | Evidencia en Kabuto | Efecto práctico |
|---|---|---|
| **La paleta base solo contrata 17 tokens** | `integration/theme/quickshell-*.json`, `integration/theme/required-tokens.txt`, `theme/MatugenPalette.qml:15-31`, `scripts/wallpaper.py` (`PALETTE_KEYS`) | Ambxst tiene ~100 roles (todos los `over*`, `*Container`, `*Fixed`, colores libres). Kabuto deriva el resto con mezclas/alias en `StyleProfiles.js:1461-1489`: por ejemplo `overSecondary` y `overTertiary` caen a `fgPrimary` (1462-1469), `primaryFixed` se mezcla con blanco (1474-1479), `secondaryContainer` con el fondo (1472). Funciona para los perfiles actuales, pero un preset/color de Ambxst que use un `over*`/`*Fixed` no se reproduce con fidelidad. |
| **Roles resueltos pero no expuestos** | `Theme.qml:59-79` solo declara un subconjunto; `m3Colors` tiene más roles | Un widget no puede usar `Theme.m3SecondaryContainer`, `m3OnSecondary`, `m3OnError`, `m3SurfaceVariant`, etc. sin acceder a `Theme.m3Colors.*` (rompe la convención y el test de tokens si se inventa un nombre). |
| **Quedan perfiles con `colors` fijos que pisan la paleta activa** | `StyleProfiles.js` aún tiene paletas fijas en `frutiger-aqua` (`AQUA_COLORS`, `colors` línea 649), `ryoku-lithic` (`LITHIC_COLORS`, línea 929), `ryoku-adwaita` (`ADWAITA_COLORS`, línea 1027) y `ryoku-fluent` (`FLUENT_COLORS`, línea 1068); `resolveColor`/`resolvePalette` (`StyleProfiles.js:1344-1345, 1382-1391`); `Theme.qml:57`; `AppearancePanel.qml:359-361` | En esos cuatro perfiles, cambiar la pestaña **Paleta** (Material/OLED/Perla/Ghost/Mamba) no cambia los colores reales: el perfil los sobrescribe. El árbol actual ya pasó a paleta dinámica Frutiger Aero, GNOME, Manga y Retro (`colors: null`, paletas `perla`/`oled`), y `StyleProfilesPanel.qml` usa `ThemeStyle.setProfile` (línea 207) para no cambiar la paleta al elegir perfil; pero `ThemeStyle.applyProfile` (`ThemeStyle.qml:172-192`) sigue acoplando perfil→estilo de paleta si se usa desde CLI/otras rutas. El aviso de `AppearancePanel.qml:359-361` ya lista los cuatro perfiles correctos. |
| **Recetas de superficie con hex literales** | `StyleProfiles.js` en Frutiger Aqua (líneas 669-709: `#99D0FC`, `#0D75BC`, `#1686D1`, …), y paletas fijas en los cuatro perfiles anteriores | Un cambio de paleta/preset de color no puede teñir esas superficies: están fijadas al perfil. Para que "cualquier color/preset llegue a todo", las recetas deben referenciar roles (o una capa de color separada) y los hex fijos vivir en un preset de color. |
| **`style.json` no captura los colores reales** | `ThemeStyle.qml:48-60, 212-230` guarda `style`, `auto`, `profile`, `paletteSource`, `shapeBar`, `shapeDock`, `shapeCorners`; los colores de wallpaper viven en la caché `colors-wallpaper-<style>.json` y los de accent en archivos generados fuera de la configuración | No hay una capa de color propia persistida: no se pueden guardar temas de color personalizados (al estilo de `assets/colors/*` de Ambxst) ni separar "color del usuario" de "nombre de paleta". Si se reintroducen escenas/presets, solo con `style`+`paletteSource` no se restaura una paleta de wallpaper que cambió o falta en caché. |
| **No hay escenas/presets en la instantánea; la forma ya es eje independiente pero el color no** | `AppearancePanel.qml` (Forma/Estilo/Paleta), `FormaPanel.qml`, `ThemeStyle.qml:55-60, 128-170`, `tests/test_shell_shape.py`, `tests/test_style_selector.py`; ya no existen `PresetsPanel.qml`, `scripts/presets.py`, `assets/presets/`, `test_presets.py` | El objetivo "aplicar sin cambiar la forma" está cubierto para barra/dock/esquinas (`shape*` overrides) y `StyleProfilesPanel` usa `setProfile` sin tocar la paleta; pero los overrides de forma solo cubren barra/dock/esquinas (no tipografía/radios/sombras) y no hay capa de color/preset persistible. Si se reconstruyen escenas, deben guardar/restaurar forma (`shape*`) y color por separado. `ThemeStyle.applyProfile` (`ThemeStyle.qml:172-192`) sigue acoplando perfil→estilo de paleta si se usa desde CLI/otras rutas. |
| **Sin `oledMode`/`lightMode` explícitos como en Ambxst** | Kabuto tiene paletas `oled`, `perla`, `ghost`, `mamba-negra` y `lightSurface` calculado por luminancia (`Theme.qml:129-132`), pero no un par de flags de tema equivalentes | No es imprescindible portarlos; sí conviene que el preset de color pueda indicar si es claro/oscuro y que `lightSurface` y los contrastes se validen para cada paleta. |

### 3.3 Brechas en superficies de control y `itemColor`

Aunque ya existen `focus`, `primary`, `primaryFocus`, `internalbg`,
`StyledSurface.itemColor` y `Theme.surfaceItemColor` —y la instantánea migró
la mayoría de botones, tiles, switches, sliders y tarjetas de
`appmenu`/`secondmenu`/`bar`—, **quedan controles y piezas concretas sin
consumir estas superficies** (ver inventario en §3.5): `AppTile`,
`StyleProfilesPanel`, `LauncherButton`, `Tray`, el relleno/exceso/asa de
`QuickSlider`, badge de `ConfigCard`, overlays de `QuickSettingsPanel`, etc.

Consecuencias que siguen aplicando a esos restos:

1. **El color/preset no llega a los botones restantes**: en un perfil con
   halo/gradiente o `itemColor` propio (por ejemplo Frutiger Aqua, cuyo
   `primary` tiene `itemColor: "white"`, o Liquid Glass, cuyo `primary` tiene
   textura radial), un control que aún pinta `Theme.m3Primary`/`Theme.chip`
   planos se pierde la receta `primary`/`focus` del perfil y su `itemColor`.
   Ambxst en cambio usa `StyledRect variant: "primary"` y `buttonBg.item` en
   todos los botones activos.
2. **Contraste incorrecto sobre relleno de acento**: los controles migrados
   usan `surfaceItemColor("primary")`, pero quedan focos con `m3OnPrimary`
   (`ConfigCard` badge, `StyleProfilesPanel` tarjeta seleccionada, contador
   de `DockApp`) y `surfaceItemColor` cae a `common` para variantes
   inexistentes (`"error"`, `"overprimary"`). En perfiles con `itemColor`
   propio (Frutiger Aqua blanco, Liquid Glass `primaryFixed`…), `m3OnPrimary`
   puede no coincidir con la receta del perfil.
3. **Superficies de controles con textura ausente**: `SecondMenu`/`AppMenu`
   ya tienen tarjeta/raíl y muchos botones con `StyledSurface`, pero
   `ConfigCard` (badge), `StyleProfilesPanel` (tarjeta), `AppTile`,
   `QuickSlider` (pista/relleno/exceso/asa), `LauncherButton`, `Tray` y
   varios overlays de `QuickSettingsPanel`/`NotificationHistory` siguen con
   tokens planos o `Qt.alpha`/`Qt.rgba`/`Qt.darker`. Ambxst aplica la receta
   `sr*` a **cada** contenedor, incluidos botones y filas.

### 3.4 Brechas de estados e interacción

Ambxst cambia de variante según el estado (`pane` → `focus` → `primary` /
`primaryfocus`; `common` → `focus` → `primary`; overlay de `itemColor` al
25 %/50 % en barra y dock). En Kabuto:

- **Casi no hay estado `pressed`**: solo aparecen usos de `pressed` en unos
  pocos archivos, y la mayoría son arrastre/gestos
  (`QuickSlider.qml:265`, `ScalePicker.qml:108`, `AudioDeviceMenu.qml:319`,
  `MusicPanel.qml:1188,1393`, `DockApp.qml` para arrastre táctil), no
  feedback visual de pulsación de botones. Casos aislados: `Bar.qml:550-569`
  (botón Listo) y `PowerMenu.qml:313-323` (escala del icono).
- **El hover se inventa con `Qt.lighter`/`Qt.darker` y alfa suelto en los
  restos**:
  - `Qt.lighter(Theme.m3Primary, 1.08)` en `modules/bar/Tray.qml:207-211`
    (y `Qt.alpha(Theme.m3Primary, …)` en `Tray.qml:100, 211`).
  - `Qt.darker(Theme.m3Primary, 1.6)` en `modules/bar/VolumeChip.qml:37` y
    `modules/secondmenu/QuickSlider.qml:213`;
    `Qt.darker(Theme.chip, 1.45)` en `modules/secondmenu/MonitorsPanel.qml:218`.
  - `Qt.rgba(Theme.surface…, …)` en `modules/secondmenu/QuickSettingsPanel.qml:1481, 1888`;
    alfas sueltos de texto/fondos (`Qt.alpha(Theme.text, …)`,
    `Qt.alpha(Theme.m3Primary, …)` en `NotificationHistory.qml:526`,
    `SystemMonitorPanel.qml:600`, `CalendarPanel.qml:442-446`, etc.).
  - La mayoría de botones de barra/menús ya pasaron a
    `StyledSurface`/`surfaceItemColor` (ver §3.5), y `PowerMenu`/
    `NotificationHistory` ya no usan hex fijos ni tinta de icono neutra; pero
    el patrón de `Qt.lighter`/`Qt.darker`/alfa suelto sigue siendo el riesgo
    a eliminar en los restos para que un tema/preset controle todos los
    matices.
  - En perfiles claros, `Qt.lighter` puede lavar a blanco; en oscuros cambia
    el tono sin control del tema. Ambxst usaría la variante `focus` o una
    superposición con el `itemColor` del tema.
- **No hay estado de foco de teclado unificado**: solo algunos controles
  reaccionan al foco (`AppMenu.qml:1944-1945` pinta borde `m3Primary` en el
  buscador, `WifiNetworkMenu.qml:277` cambia a variante `focus` en el campo
  de contraseña, `DropdownChoice.qml:117` usa `focus` al abrir). Los
  botones, chips, tiles, toggles y sliders no tienen foco visible.
- **`disabled` se resuelve con opacidades inventadas**: 0.35 en
  `SegmentedChoice.qml` y controles similares, 0.45 en
  `PillButton.qml:23` y `AppTile.qml:19`, 0.5 en
  `QuickTile.qml`/`QuickMiniTile.qml`, 0.55 en switches/sliders, 0.65 en
  botones de presets; Ambxst también usa opacidades, pero conviene un token
  único (`Theme.disabledOpacity` o estado `disabled`) para que un tema pueda
  ajustarlo.
- **La migración a `StyledSurface` aún no añadió estados pressed/focus
  sistemáticos**: se cambió fondo hover/activo a variantes de perfil, pero
  botones como `PillButton`, `RailButton`, `QuickTile`,
  `SegmentedChoice`, `NotificationHistory`, `QuickSettingsPanel` y los de
  barra siguen sin una respuesta visual de `pressed` ni anillo de foco de
  teclado; sólo casos aislados (`PowerMenu.qml:327, 367`,
  `Bar.qml:552-570`) o arrastres de slider/gestos. Es el complemento natural
  de la migración en curso.

### 3.5 Inventario de controles: qué ya usa superficies y qué queda

La instantánea cambió rápido: a las ~23:31 la mayoría de controles de
`secondmenu`, `appmenu` y `bar` ya usan `StyledSurface` con variantes de
control (`primary`, `focus`, `primaryFocus`, `internalbg`, `chip`) y
`Theme.surfaceItemColor(...)` para la tinta. La tabla siguiente resume el
estado observado y **lo que seguía pendiente**, no lo que ya está resuelto:

| Archivo / grupo | Estado en la instantánea | Pendiente recomendado |
|---|---|---|
| `modules/appmenu/PillButton.qml:21-50` | `StyledSurface` `primary`/`chip` + capa `focus` en hover del secundario; `primaryInk = Theme.surfaceItemColor("primary")` para icono/texto | Hover/pressed también en primario; estado pressed; foco de teclado; `primaryFocus`/overlay token; disabled token |
| `modules/appmenu/RailButton.qml:23-60` | `StyledSurface` `primary`/`focus` y `selectedInk = Theme.surfaceItemColor("primary")`; icono/glifo usan `iconColor` (ya corregido) | Pressed; foco de teclado; `test_category_rail_contrast.py` ya actualizado a este contrato |
| `modules/appmenu/AppTile.qml:78-110` | Sigue con `hoverPill` `Rectangle` + `Theme.chipHover` por opacidad; etiqueta `text`/`textDim` | Migrar a `StyledSurface focus`/`chip` o tokens de control; `itemColor`; estado pressed/focus |
| `modules/appmenu/AppMenu.qml` | 16 usos de `StyledSurface` (tarjeta, raíl, buscador, pestañas, scope chips, letras, filas, spotlight, menú flotante) y 12 de `surfaceItemColor`; en gran parte migrado | Revisar nodos restantes con `Theme.chip*`/`m3Primary` planos; añadir pressed/focus y estados activos+hover; tinta `itemColor` consistente |
| `modules/secondmenu/SegmentedChoice.qml:27-62` | Cada segmento es `StyledSurface` `primary`/`chip`; texto activo `surfaceItemColor("primary")` | Hover en inactivo (`focus`), pressed, foco de teclado; opción deshabilitada con token en vez de 0.35 |
| `modules/secondmenu/QuickTile.qml:9-80`; `QuickMiniTile.qml:10-60` | Raíz `StyledSurface`; `primary`/`focus`/`chip`; textos e iconos con `surfaceItemColor("primary")`/`iconTint*` | `primaryFocus` en activo+hover; pressed; foco; token para subtítulo con alfa (hoy `Qt.alpha(..., 0.75)`) |
| `modules/secondmenu/QuickSettingsPanel.qml` | Migrados `HeroMediaButton`, `FloatingMenu` (`popup`), `userCard` (`card`), tarjetas insight/frase y píldora de grabación (`StyledSurface`, líneas 1316, 1386, 1438, 1714, 1996, 2309); persisten `radius: 28` fijo (1442/1452), overlay `Qt.rgba(Theme.surface…, .34)` (1481/1888) y `Theme.chip` (2167), además de muchos `Qt.alpha(Theme.text, …)` | Sustituir `radius: 28` por radio del perfil/token si se quiere forma independiente; tokenizar overlays/alfas de texto; pressed/focus en tiles y botones; variedad de estados |
| `modules/secondmenu/QuickSlider.qml:97-235` | Tarjeta ya es `StyledSurface chip`; pista `Theme.hairline`, relleno `Theme.m3Primary`, exceso `Qt.darker(Theme.m3Primary, 1.6)` (213), asa `m3Primary` con borde `Theme.surface` | Tokens `controlTrack`, `controlFill`, `controlFillOverdrive`, `controlThumb`, `controlThumbBorder`; variante `primary`/`itemColor` para el relleno/asa si el perfil define textura; hover/focus/drag tokens; actualizar test que fija `Qt.darker` |
| `modules/secondmenu/SettingSlider.qml:63-135` | Fila `StyledSurface internalbg`; pista `Theme.m3OutlineVariant`; relleno y asa ya son `StyledSurface primary` | Borde del asa con el fondo real del perfil; tokens para pista/relleno/asa; hover/focus/pressed |
| `modules/secondmenu/ToggleRow.qml:21-90`; `SettingSwitch.qml:12-110`; `CompactToggle.qml:13-90` | Filas `StyledSurface` `internalbg`/`chip`; pista `StyledSurface` `primary`/`chip` o `internalbg`; asa `surfaceItemColor("primary")`/`textDim` | Hover/focus/pressed; asa apagada y pista con tokens `controlThumb`/`controlTrack`; opacidad deshabilitada token |
| `modules/secondmenu/ConfigCard.qml:60-90` | Tarjeta `StyledSurface card`; badge aún `m3Primary`/`m3OnPrimary` planos | Badge con variante `primary` + `itemColor` si el perfil define textura/tinta |
| `PresetsPanel.qml`, `scripts/presets.py`, `assets/presets/`, `tests/test_presets.py` | **Retirados en la instantánea**: la UI de Apariencia quedó con Forma/Estilo/Paleta (`FormaPanel.qml`, `ThemeStyle.shape*`); `test_style_selector.py`/`test_shell_shape.py` exigen que no haya `PresetsPanel` | Si se reintroducen escenas, diseñarlas sobre los ejes separados y con capa de color persistible (§4.5); no reacoplar forma/paleta |
| `modules/secondmenu/NotificationHistory.qml` | 8 usos de `StyledSurface` (tarjeta `card`, botones/expansores `focus`/`chip`/`primary`, iconos `iconTint*`); quedan `Qt.alpha(Theme.m3Primary, 0.24)` y badge/acento (526/547) | Tokenizar halos/alfas; pressed/foco; conservar `itemColor` para textos sobre `primary` |
| `modules/secondmenu/StyleProfilesPanel.qml:48-67`; `AppearancePanel.qml`; `FormaPanel.qml` | `AppearancePanel` y `FormaPanel` usan `StyledSurface`/`surfaceItemColor`; `StyleProfilesPanel` sigue con tarjeta `Rectangle` `m3Primary`/`chip`/`chipHover` y previews `StyledSurface`; ya usa `ThemeStyle.setProfile` (207) para no cambiar paleta | Tarjeta de perfil con variantes `primary`/`focus`/`chip` + `itemColor`; estados pressed/focus; tests de tokens de `test_style_selector.py`/`test_shell_shape.py` a actualizar si cambia |
| `modules/bar/LauncherButton.qml:14-45` | Mantiene `Rectangle` con `hover ? Theme.chipHover : transparent` por contrato de test; kanji `Theme.m3Primary`; sin pressed/focus | Si se quiere superficie de perfil, aceptar coste de `StyledSurface`/token y actualizar `test_bar_horizontal_centering.py`; al menos añadir pressed/focus |
| `modules/bar/PowerButton.qml`; `QuickSettingsButton.qml`; `HoverChip.qml` | Círculos ya usan `StyledSurface` `focus`/`chip`; iconos `Theme.iconTint*` | Variante `bg`/`primary` cuando su popup está abierto; pressed/focus; `HoverChip` podría usar tokens de control en vez de solo `chipHover` |
| `modules/bar/ActiveWindow.qml`; `BatteryIndicator.qml`; `BluetoothIndicator.qml`; `Clock.qml`; `Network.qml`; `PowerProfile.qml`; `UpdateChip.qml`; `VolumeChip.qml`; `Workspaces.qml`; `NotificationChip.qml`; `MediaChip.qml` | Migrados en su mayoría a `StyledSurface` `primary`/`primaryFocus`/`focus`/`chip` y `surfaceItemColor`; `VolumeChip.qml:37` aún usa `Qt.darker(Theme.m3Primary, 1.6)` para exceso; `Clock` conserva algún `Qt.alpha(Theme.m3Primary, 0.16)` | Tokens para exceso/overlay; pressed/foco; eliminar `Qt.darker`/`Qt.alpha` sueltos; `Tray.qml` sigue con `capsuleColor = Qt.alpha(Theme.m3Primary, 0.16)` y `Qt.lighter(Theme.m3Primary, 1.08)` (100, 207-211) → migrar a variantes/tokens |
| `modules/bar/Bar.qml` | Fondo `StyledSurface "bar"`; botones internos editados con variantes; aún `Theme.chipHover`/`m3Primary` en el botón Listo y bordes | Revisar botones internos y foco; mantener contrato de `test_bar_dock_surfaces.py` |
| `modules/bar/PowerMenu.qml:47-54, 235-237, 432-463` | Tokenizado: `scrimColor`/`farewellInk` desde `Theme.lightSurface` + tokens M3; iconos `iconTintMuted` ↔ `m3Primary` | Usar `surfaceItemColor("primary")` si se pinta sobre superficie `primary` de perfil |
| `modules/dock/DockApp.qml:53-76, 111-175, 263-286`; `Dock.qml`; `DockMenu.qml`; `MusicButton.qml`; `MusicWidget.qml` | Fondo/menús `StyledSurface`; `DockApp` usa `DockRecolor` con tokens de tema (idle/running/focused/hovered/pressed) y contador `m3Primary`/`m3OnPrimary`; iconos de app equivalentes a `Tinted` de Ambxst | Botones internos del dock a variantes de perfil/`itemColor`; pressed/focus en `DockApp` más allá del estado de icono; no forzar tinte de iconos de app fuera de `DockRecolor` |
| `modules/secondmenu/MonitorsPanel.qml:218` | Queda `Qt.darker(Theme.chip, 1.45)` en un botón secundario; `ShellConfigPanel.qml` ya usa `StyledSurface` en sus botones | Sustituir por `focus`/`primary`/`primaryFocus` y tokens; actualizar tests que fijan expresiones |

### 3.6 Iconos y contraste

- `Theme.iconTint*` está bien definido y probado (`tests/test_icon_tint.py`
  y los nuevos `test_buttons_theme_*.py`), y la regla de AGENTS.md prohíbe
  teñir iconos con `Theme.text`/`Theme.textDim`/`m3OnSurfaceVariant`. En el
  árbol actual ya se corrigieron los iconos de `PowerMenu`,
  `NotificationHistory`, `QuickSettingsPanel` y `RailButton` (este último
  seleccionado con `surfaceItemColor("primary")`; su test
  `test_category_rail_contrast.py` también se actualizó), pero:
  - Quedan iconos/textos activos que aún usan `Theme.m3OnPrimary` en vez de
    `Theme.surfaceItemColor("primary")`: por ejemplo el badge de
    `ConfigCard.qml:60-90`, la tarjeta seleccionada de
    `StyleProfilesPanel.qml:48-67` y el contador de `DockApp.qml:263-286`.
    En perfiles con `itemColor` propio (Frutiger Aqua blanco, Liquid Glass
    `primaryFixed`…) conviene unificar a `surfaceItemColor("primary")` o a
    un token `controlItemActive`.
  - Los iconos de app en menú/dock se dejan sin teñir a propósito (identidad
    de app), mientras Ambxst ofrece `tintIcons` global para iconos de
    app/imagen. Kabuto ya tiene `DockRecolor.js` y `dockRecolor` en Configs;
    para el chrome conviene `LineIcon` + tokens y no teñir iconos de app por
    defecto.
- Los iconos sobre `primary`/`error` deben usar `surfaceItemColor("primary")`
  / `m3OnPrimary` / `m3Colors.overError` (o `StyledSurface.itemColor`); sobre
  superficies con receta de perfil, `itemColor`. Hoy no hay iconos de chrome
  con `colorizationColor: Theme.text`/`Theme.textDim` en el ámbito cubierto
  por los tests nuevos de botones, pero el riesgo reaparece si se añaden
  widgets nuevos.

---

## 4. Recomendaciones concretas

### 4.1 Modelo de tres capas (color, forma y controles)

Para que **cualquier tema/preset/color** llegue a todo el shell sin atar la
forma, separar explícitamente tres capas:

1. **Capa de color (paleta + roles)**
   - Mantener los 17 tokens actuales como contrato de entrada de
     `accent-theme`/Matugen (`integration/theme/quickshell-*.json`,
     `required-tokens.txt`, `scripts/wallpaper.py`) para no romper la
     integración existente.
   - Ampliar el contrato de paleta, o al menos la derivación canónica, para
     cubrir todos los roles que usan Ambxst y los perfiles:
     `background`, `surfaceBright`, `surfaceDim`, `surfaceVariant`,
     `surfaceTint`, `secondaryContainer`, `onSecondary`,
     `onSecondaryContainer`, `tertiaryContainer`, `onTertiary`,
     `onTertiaryContainer`, `onPrimaryContainer`, `onError`,
     `onErrorContainer`, `primaryFixed*`, `secondaryFixed*`,
     `tertiaryFixed*`, `inverse*`, `over*` y (si se portan presets como
     Frutiger Aqua) `blue/green/cyan/white` + `overWhiteContainer`, etc.
     Matugen ya emite estos roles; `scripts/wallpaper.py` puede mapearlos y
     Kabuto puede aceptar también paletas JSON completas estilo
     `assets/colors/<Nombre>/{dark,light}.json` de Ambxst (reimplementadas
     como datos propios, no copiadas).
   - Un solo lugar (JS puro en `StyleProfiles.js` o Python en
     `wallpaper.py`) debe derivar lo que falte; documentar y probar cada
     fórmula. Evitar que un widget dependa de un rol no expuesto.
   - Persistir la capa de color como archivo de configuración propio (por
     ejemplo `palette.json` o `theme-colors.json` en
     `~/.config/caparazon/` con roles/overrides) o dentro de `style.json`.
     En la instantánea ya no hay escenas/presets que la capturen; si se
     reintroducen, debe guardarse/restaurarse por separado de
     `profile`/`shape*` y excluir siempre credenciales, clima y
     notificaciones.
   - Exponer en `Theme.qml` todos los roles que los widgets vayan a usar
     como propiedades tipadas (`m3SecondaryContainer`, `m3OnSecondary`,
     `m3OnPrimaryContainer`, `m3OnError`, `m3SurfaceVariant`,
     `m3SurfaceBright`, `m3SurfaceDim`, etc.) y/o un accesador
     `Theme.role(name)`; el test `test_theme_tokens.py` valida que todo
     `Theme.*` exista.

2. **Capa de forma/perfil (sin colores fijos)**
   - El perfil (`StyleProfiles.js`) debe decidir forma y receta de superficie:
     `roundness`, `corners`/`chamfer`, `shadows`, `fonts`, `bar`, `dock` y
     `surfaces` (`kind`, `stops` por rol, `angle`, `center`,
     `halftone`, `border` por rol, `opacity`, `itemColor`). **Las recetas no
     deben contener hex literales** salvo que el perfil sea un preset de
     color fijo explícito; Frutiger Aqua debería mover sus `#99D0FC`… a una
     capa de color/roles para que un cambio de color lo tiña, o documentar
     que es un perfil de color fijo y que la UI lo muestre como tal.
   - Separar en los datos `form` (forma/textura/disposición) de
     `colorOverrides` (colores propios del perfil). La instantánea ya separa
     Forma/Estilo/Paleta en `AppearancePanel.qml`/`FormaPanel.qml` y usa
     `ThemeStyle.setProfile` para no cambiar la paleta al elegir perfil;
     queda revisar `ThemeStyle.applyProfile` (`ThemeStyle.qml:172-192`) para
     que desde CLI/otras rutas no pise una paleta elegida sin pedirlo.
   - Los cuatro perfiles que aún tienen `colors` fijos (Frutiger Aqua,
     Ryoku Lithic, Ryoku Adwaita, Ryoku Fluent) deberían mover su paleta a
     una capa de color/paleta recomendada sobreescribible, o documentarse en
     la UI como tema de color propio; hoy `AppearancePanel.qml:359-361` ya
     lo indica y `StyleProfilesPanel.qml:207` no cambia la paleta al elegir
     perfil. Frutiger Aero, GNOME, Manga y Retro ya usan paleta dinámica
     (`colors: null`) sobre `perla`/`oled`.
   - Si se reintroducen escenas/presets sobre estos ejes: guardar por
     separado forma (`profile` + `shapeBar`/`shapeDock`/`shapeCorners`),
     color (paleta/overrides) y el resto (barra, dock, sonido, quick, tray);
     permitir aplicar solo color, solo forma o la escena completa de forma
     atómica, sin que la capa de color quede tapada por un perfil de paleta
     fija.

3. **Capa de superficies/controles (tokens de estado)**
   - Mantener `Theme.m3*` como fuente de verdad y compatibilidad Material 3.
     Añadir en `Theme.qml` tokens semánticos **derivados** de `m3*` y de
     `Theme.surfaces`, nunca valores nuevos sueltos:
     - `controlSurface` / `controlSurfaceHover` / `controlSurfacePressed` /
       `controlSurfaceActive` / `controlSurfaceActiveHover` /
       `controlSurfaceError` (colores o referencias a variantes);
     - `controlItem` / `controlItemMuted` / `controlItemActive` /
       `controlItemOnActive` / `controlItemError`;
     - `controlBorder`, `controlOverlay` (color del overlay de hover/pressed,
       normalmente `m3Primary` o `itemColor` con opacidad token),
       `controlDisabledOpacity`;
     - para sliders/switches: `controlTrack`, `controlTrackActive`,
       `controlFill`, `controlFillOverdrive`, `controlThumb`,
       `controlThumbActive`, `controlThumbBorder`.
     - Los valores por defecto deben coincidir con los tokens M3 actuales
       (`m3Primary`, `m3OnPrimary`, `m3SurfaceContainerHigh`,
       `m3SurfaceContainerHighest`, `m3OutlineVariant`, etc.) para que
       `kabuto` y cualquier widget sin perfil se vea igual que hoy.
   - Las variantes de perfil `focus`, `primary`, `primaryFocus`,
     `internalbg` (ya presentes en `SURFACE_VARIANTS`) deben ser la fuente
     preferida de esos tokens cuando el perfil las defina; si faltan, caer a
     M3. `Theme.surfaceItemColor(variant)` / `StyledSurface.itemColor`
     proporcionan la tinta correcta por superficie.
   - Opcional pero recomendable: añadir a `StyleProfiles.js` variantes
     `error`/`errorFocus` y `secondary`/`tertiary` para que un perfil como
     Manga/Retro/Frutiger pueda texturizar también botones destructivos/
     secundarios; mientras no existan, usar M3 (`m3Error`, `m3ErrorContainer`)
     como respaldo documentado y **no** pasar `variant: "error"` a
     `StyledSurface` (caería silenciosamente a `common`).

### 4.2 Componente/patrón común de control sin `QtQuick.Controls`

Crear un componente reutilizable en `components/` (por ejemplo
`ControlButton.qml` / `ControlSurface.qml` / `ControlChip.qml`, reimplementado
con `Item`, `Rectangle`/`StyledSurface`, `MouseArea`, `HoverHandler`) que
centralice:

- **Fondo**: `StyledSurface` con `variant` calculado por estado:
  `hovered` → `focus`; `pressed` → `primary` (o `error` si
  `destructive`); `active` → `primary`; `active && hovered` →
  `primaryFocus`; reposo → `pane`/`common`/`chip` según el rol; o un
  color M3 de respaldo si el perfil no define la variante.
- **Tinta**: `itemColor` del `StyledSurface` (o
  `Theme.surfaceItemColor(variant)`), con variantes `itemColorMuted`,
  `itemColorDisabled`; nunca `Theme.text` hardcodeado dentro.
- **Estados**: `pressed`, `hovered`, `active`, `focused`, `disabled`,
  `destructive` como propiedades booleanas; `hovered`/`pressed` se pueden
  superponer con `Rectangle { color: Theme.controlOverlay; opacity: … }`
  usando opacidades token (como Ambxst con `srItem("overprimary")` al
  0.15–0.25 / 0.5).
- **Foco de teclado**: borde `Theme.m3Primary` de 1–2 px (o token
  `controlBorderFocus`) cuando `focused` y no `pressed`.
- **Animación**: `Theme.durFast`/`Theme.dur` con `Behavior` de opacidad/color
  (evitar animar hacia `"transparent"`; ya hay comentarios en el código
  explicando el artefacto de interpolar a transparente).
- **Icono**: usar `LineIcon` (SVG lineal) con `color` = tinta calculada, y
  `IconImage` + `MultiEffect` solo como respaldo; jamás `Theme.text` en
  `colorizationColor`.
- **Radio**: `Theme.radius`/`Theme.radiusSmall`/`Theme.radiusPill` o
  `StyledSurface.radius: -1` para respetar chaflanes/forks del perfil.

Los usos concretos (la mayoría ya migrados en la instantánea; faltan estados):

- `PillButton`: ya usa `StyledSurface primary`/`chip` + capa `focus` en
  hover del secundario y `primaryInk = Theme.surfaceItemColor("primary")`;
  añadir hover/pressed en primario, `primaryFocus`, pressed y foco.
- `RailButton`: ya usa `StyledSurface primary`/`focus` y `selectedInk =
  Theme.surfaceItemColor("primary")` (`test_category_rail_contrast.py` ya
  actualizado); añadir pressed y foco de teclado.
- `ControlButton` de Configs rápidas / tiles (`QuickTile`, `QuickMiniTile`)
  y `SegmentedChoice`: mismo mapeo que Ambxst `ControlButton`
  (`active && hovered ? primaryFocus : active ? primary : hovered ? focus :
  common/pane`), con `surfaceItemColor("primary")`; conservar la semántica de
  `accented`/`available` (no pintar acento si el backend no está disponible);
  añadir pressed/foco y `primaryFocus` en activo+hover.
- `AppTile`, `StyleProfilesPanel` (tarjeta), `LauncherButton` y restos de
  `AppMenu`/`Tray`: migrar los rectángulos planos que queden a variantes de
  perfil/tokens de control; el resto de `NotificationHistory` y
  `QuickSettingsPanel` ya usan `StyledSurface` en sus tarjetas/botones
  principales, pero necesitan pressed/foco/disabled tokens y tokenizar
  `Qt.alpha`/`Qt.rgba`/radios fijos.
- Botones destructivos (`Borrar` si vuelve la UI de escenas, descartar
  notificación, etc.): `error`/`errorContainer` con tinta
  `m3OnError`/`overError` o `itemColor`; mientras no exista la variante
  `error` en `StyleProfiles.js`, usar tokens M3 y no `StyledSurface
  variant: "error"` (caería a `common`).

### 4.3 Tabla de estados de botón recomendada para Kabuto

| Estado | Fondo recomendado | Tinta / icono | Otros |
|---|---|---|---|
| Reposo neutro | `StyledSurface variant: "pane"` o `"common"`/`"chip"` (según jerarquía); respaldo `Theme.chip` | `itemColor` de esa variante o `Theme.text` | Borde del perfil o `Theme.hairline` si aplica |
| Hover | `variant: "focus"` si el perfil lo define; si no, `Theme.controlSurfaceHover` (equivalente a `chipHover`) o overlay `controlOverlay` al 0.15–0.25 | `itemColor` de `focus` / `controlItem` | Animación `Theme.durFast` |
| Pressed | `variant: "primary"` para acción principal/secundaria; `variant: "error"` si destructivo; alternativa overlay `controlOverlay` al 0.4–0.5 sobre `focus` | `itemColor` de `primary`/`error` (`m3OnPrimary`/`overError` de respaldo) | Escala/opacidad opcional tokenizada; sin `Qt.lighter` |
| Activo / seleccionado | `variant: "primary"` (o M3 `m3Primary` con `m3OnPrimary` si el perfil no lo define) | `itemColor` (respaldo `m3OnPrimary`) | Indicador/estado `active` |
| Activo + hover | `variant: "primaryFocus"` (respaldo `m3PrimaryContainer` con tinta `m3OnPrimary`/`overPrimaryContainer`) | `itemColor` | Evita que el hover “apague” el acento |
| Destructivo | Reposo `common`/`pane`; hover `focus`; pressed/activo `error` o `m3ErrorContainer` con `m3Error` | `m3OnError`/`overError` o `m3Error` sobre contenedor | Consistente con Ambxst `error`/`errorFocus`/`overError` |
| Foco de teclado | Fondo del estado actual | Tinta del estado | Borde `m3Primary` 1–2 px (patrón ya usado en buscador/DropdownChoice) |
| Deshabilitado | Fondo neutro (`common`/`chip`) | `textDim`/`controlItemMuted` | Opacidad token única (`Theme.disabledOpacity`, p. ej. 0.45–0.5) |

### 4.4 Sliders, switches y segmentados

- **Slider** (`QuickSlider`, `SettingSlider`, `ControlSliderRow`):
  - Pista: `controlTrack` (deriva de `m3OutlineVariant`/`hairline` o
    `surfaces.focus`/`surfaceBright`), nunca `Theme.surface`/`Theme.chip`
    sueltos para el borde del asa.
  - Relleno: `controlFill` = acento (`m3Primary` o `surfaces.primary` con
    tinta `itemColor` si se pinta como mini-superficie).
  - Exceso (>100 %): `controlFillOverdrive` definido una vez en `Theme.qml`
    (por ejemplo `m3Tertiary` o una mezcla documentada de `primary`), en vez
    de `Qt.darker(Theme.m3Primary, 1.6)` repetido en `QuickSlider.qml:211`
    y `VolumeChip.qml:35`.
  - Asa: `controlThumb` (`m3Primary`/`m3OnSurface`), borde
    `controlThumbBorder` (fondo real del slider, no `Theme.surface` fijo).
  - Hover/pressed/focus: engrosar asa o cambiar opacidad con tokens;
    `disabled` con opacidad token.
  - Icono: `Theme.iconTint*`/`itemColor`, hover `Theme.m3Primary` o token de
    acento (no `Theme.text`).
- **Switches** (`ToggleRow`, `SettingSwitch`, `CompactToggle`):
  - Fila: `StyledSurface common`/`pane` o `Theme.chipHover` token.
  - Pista apagada: `controlTrack` (con borde `hairline`/`outlineVariant`
    para que se vea sobre la fila; hoy `SettingSwitch.qml:29` usa
    `chipHover` de fila y `Theme.chip` de pista, casi indistinguibles en
    temas oscuros).
  - Pista encendida: `surfaces.primary` o `m3Primary` con tinta
    `itemColor`/`m3OnPrimary`; asa `m3OnPrimary`/`controlThumbActive`; asa
    apagada `textDim`/`controlThumb`.
  - Hover/pressed/focus: opacidad o borde de foco token.
- **Segmentados** (`SegmentedChoice`): conservar el aspecto Material 3 actual
  (activo `m3Primary` + `m3OnPrimary`) usando `StyledSurface`/tokens para
  que un perfil con receta `primary` y `itemColor` lo pinte; contenedor
  `common`/`pane`; hover en inactivo `focus`/`chipHover`; pressed; opción
  deshabilitada con opacidad token. Alternativa más fiel a Ambxst: contenedor
  `common`, resaltado `focus` y texto seleccionado `m3Primary`/
  `srItem("overprimary")`; elegir una y documentarla en `DESIGN.md`.

### 4.5 Forma, color y escenas/presets sin acoplarse

La instantánea ya dio un paso importante con la separación **Forma / Estilo
visual / Paleta**: `ThemeStyle.shapeBar/shapeDock/shapeCorners`
(`ThemeStyle.qml:55-60`, guardado en `212-230`), `StyleProfiles.applyShape()`
(`StyleProfiles.js:1589-1613`), `FormaPanel.qml` y las pestañas de
`AppearancePanel.qml`; `StyleProfilesPanel.qml:207` usa
`ThemeStyle.setProfile` para no cambiar la paleta al elegir perfil. El
subsistema de escenas anterior (`PresetsPanel.qml`, `scripts/presets.py`,
`assets/presets/`, `tests/test_presets.py`) se retiró en la instantánea. Para
completar la separación y preparar futuras escenas/presets:

1. **Definir qué es "forma" y qué es "color"**:
   - Forma: `bar.shape`, `dock.variant`, `corners`/`roundness`/`chamfer` y
     los overrides `shape*`; opcionalmente disposición de barra/dock. Los
     overrides actuales cubren barra, dock y esquinas; si se quiere que una
     escena no cambie tipografía/radios/sombras, añadir ejes o un paquete
     `form` explícito.
   - Estilo/receta: `surfaces` (`kind`/`stops`/`halftone`/`border`/
     `opacity`/`itemColor`), sombras y tipografía; no debería contener hex
     literales en perfiles que quieran aceptar cualquier paleta.
   - Color: paleta de roles y sus overrides (incluidos los colores libres
     de Frutiger Aqua/Ryoku). Los cuatro perfiles que aún tienen `colors`
     fijos (Aqua, Lithic, Adwaita, Fluent) o se convierten en "paleta
     recomendada" sobreescribible por la capa de color, o se documentan
     como tema de color completo (no como perfil de forma) para que la
     pestaña **Paleta** y las escenas sean predecibles.
2. **Persistir la capa de color**: añadir un archivo de color propio (por
   ejemplo `palette.json`/`theme-colors.json` con roles o overrides, o
   campos de color en `style.json`) que `MatugenPalette`/`Theme` consuman
   con prioridad sobre los defaults del perfil. Esto permite aplicar solo
   color sin tocar `profile` ni `shape*`, y que una futura escena pueda
   capturar exactamente el color activo (incluida la paleta de wallpaper)
   sin depender de un nombre de estilo o de la caché. Excluir siempre
   credenciales, clima y notificaciones si se copia en escenas.
3. **No acoplar perfil y paleta**: `StyleProfilesPanel.qml:207` ya usa
   `ThemeStyle.setProfile` en vez de `applyProfile` para no cambiar la paleta
   al elegir perfil. Queda revisar `ThemeStyle.applyProfile`
   (`ThemeStyle.qml:172-192`) y el CLI si aún debe aplicar la "paleta
   recomendada" del perfil; si se conserva, que sea una acción explícita y
   no pise una paleta/color elegidos por el usuario. En `AppearancePanel` la
   pestaña Paleta debe funcionar también en perfiles con paleta propia
   (aplicando una capa de color por encima o indicando claramente que ese
   perfil la ignora y ofreciendo "usar paleta propia" vs "aplicar paleta").
4. **Escenas futuras sin cambiar forma**: si se reintroducen presets/escenas,
   almacenar por separado:
   - forma: `profile` + `shapeBar`/`shapeDock`/`shapeCorners` (y lo que se
     añada al eje forma);
   - color: archivo de paleta/overrides o `style`+`paletteSource`;
   - resto: barra, dock, sonido, quick, tray.
   Ofrecer «aplicar solo colores», «aplicar solo forma» y «aplicar escena
   completa» de forma atómica; si se ofrece "conservar forma actual",
   preservar **todos** los campos de forma y aplicar la capa de color aunque
   el perfil actual sea de paleta fija. Validar el formato y la lista blanca
   de archivos en el helper Python con `tmp_path`.
5. **Presets de color separados**: exponer una biblioteca de paletas de
   color (como los `assets/colors/<Nombre>/{dark,light}.json` de Ambxst,
   con datos propios) independiente de los perfiles de forma. Aplicar una
   paleta debe actualizar `secondaryContainer`, `over*`, `*Fixed`, etc. y
   refrescar `Theme.m3Colors`/`Theme.surfaces`/`Theme.surfaceItemColor` en
   caliente. Los estilos Material/OLED/Perla/Ghost/Mamba pueden seguir
   siendo paletas integradas; los colores libres de Frutiger Aqua/Ryoku
   pueden vivir como preset de color o paleta fija asociada.
6. **Pruebas de contrato**:
   - `test_shell_shape.py` / `test_style_profiles.py`: validar
     `applyShape`, los overrides en `Theme`, y que todas las variantes de
     control (`focus`, `primary`, `primaryFocus`, `internalbg`, y `error` si
     se añade) resuelven `itemColor` con contraste suficiente en cada perfil;
     validar que no hay hex literales en recetas de perfiles que deban ser
     teñibles (o documentar excepciones).
   - `test_theme_tokens.py`/`test_icon_tint.py` y los nuevos
     `test_buttons_theme_*.py`: incluir nuevos tokens, archivos y estados
     seleccionados; ampliar `ICON_FILES` a `QuickSettingsPanel.qml`,
     `NotificationHistory.qml`, etc. (ya cubiertos por los tests nuevos de
     botones) y ajustar sus listas de tokens cuando se pase de M3 plano a
     variantes de perfil/`surfaceItemColor`. `test_style_selector.py` y
     `test_shell_shape.py` ya fijan los ejes Forma/Estilo/Paleta sin
     `PresetsPanel`.
   - `test_quick_settings_qml.py`: tras la migración de `StyledSurface`,
     actualizar las expresiones que aún fijen tokens planos
     (`id: userCard`/`radius: 28`, `Qt.darker(Theme.m3Primary, 1.6)`,
     `Qt.rgba(Theme.surface…`, `FloatingMenu`) al nuevo contrato sin
     debilitar las aserciones de comportamiento.
   - Si se añade capa de color/escenas: probar que nunca se copian
     credenciales/clima/notificaciones y que «aplicar solo color» conserva
     la forma incluso con perfiles de paleta fija.

### 4.6 Qué no romper / reglas de convivencia

- **Mantener los tokens Material 3 existentes**: `Theme.m3Surface*`,
  `m3Primary`, `m3OnPrimary`, `m3Secondary`, `m3Tertiary`, `m3Error*`,
  `m3Outline*`, alias `surface/text/textDim/chip/chipHover/hairline` y
  `iconTint*`. Los tokens nuevos de control deben ser derivaciones con
  respaldo en esos valores para no romper `kabuto` ni los tests actuales de
  tokens.
- **No usar `QtQuick.Controls`**: ninguno de los componentes nuevos o
  migrados debe importarlo; usar `Item`, `Rectangle`, `StyledSurface`,
  `MouseArea`, `HoverHandler`, `FocusScope`/`Keys` para teclado, `Behavior`,
  `MultiEffect`, `LineIcon`/`IconImage`.
- **No copiar código/colores de Ambxst**: reimplementar patrones con datos
  propios; los hex de presets de Ambxst solo pueden servir de referencia
  conceptual, no pegarse en QML ni en `StyleProfiles.js` sin justificación y
  sin respetar licencias (Ambxst es AGPL).
- **No añadir colores hex ni opacidades sueltas en widgets**: todo token en
  `Theme.qml`/`StyleProfiles.js`; las excepciones de arte (vinilo/cassette,
  colores de marca de Google en Calendar, scrim de PowerMenu) se documentan
  y, si es posible, se tokenizan.
- **No debilitar tests**: cuando se cambie un contrato visual (por ejemplo
  `Qt.lighter` → token, `Qt.darker` → `controlFillOverdrive`, icono
  seleccionado del raíl → `surfaceItemColor("primary")`), actualizar la
  aserción al nuevo contrato de forma explícita, no borrarla. Tener en cuenta
  los contratos recién añadidos/actualizados
  `tests/test_buttons_theme_secondmenu_music.py`,
  `tests/test_buttons_theme_appmenu_bar_dock.py`, `tests/test_shell_shape.py`,
  `tests/test_style_selector.py` y `tests/test_theme_tokens.py`: ya exigen
  `StyledSurface`/`surfaceItemColor` en los controles principales, prohíben
  hex/`Qt.rgba` constante y fijan los ejes Forma/Estilo/Paleta sin
  `PresetsPanel`; algunos aún fijan tokens M3 planos o expresiones como
  `Qt.darker(Theme.m3Primary, 1.6)` en sliders/overdrive (actualizar al
  migrarlos, sin borrar aserciones).
- **Iconos**: chrome con `LineIcon`/`Theme.iconTint*`/`m3OnPrimary`/
  `itemColor`; iconos de app con su identidad (o `DockRecolor`/tinte
  opcional en dock), nunca `Theme.text`/`Theme.textDim` como
  `colorizationColor`.

### 4.6.1 Receta para hacer que un color/preset llegue a un botón

1. **Definir el rol** en la paleta (Matugen/accent/wallpaper/`palette.json`)
   y resolverlo en un solo lugar (`StyleProfiles.resolvePalette` o el
   generador Python); añadirlo a `MatugenPalette.qml`/`Theme.qml` si un QML
   lo va a leer directamente (`test_theme_tokens.py` debe conocerlo).
2. **Definir la receta de superficie** en cada perfil que corresponda
   (`focus` para hover, `primary` para activo/pressed, `primaryFocus` para
   activo+hover, `internalbg` para interiores, `card`/`popup`/`bar`/`dock`
   para contenedores) usando nombres de rol, no hex; incluir `itemColor`.
3. **En el control**, usar `StyledSurface { variant: … }` como fondo y leer
   `itemColor` (o `Theme.surfaceItemColor(variant)`) para texto e iconos;
   recordar que `surfaceFor()` devuelve `common` si la variante no está
   declarada en `SURFACE_VARIANTS`/perfil (por eso `surfaceItemColor("error")`
   o `"overprimary"` no sirven todavía). Si el control es un
   `Rectangle`/`Shape` que no puede ser `StyledSurface`, usar los tokens
   `Theme.control*` derivados de esas variantes con respaldo M3.
4. **Estados**: variante o overlay por hover/pressed/active/focus/disabled;
   iconos con `LineIcon` y tinta del estado.
5. **Pruebas**: token existente, contraste de `itemColor` sobre la superficie
   resuelta en todos los perfiles, estado en cada control y que no aparezcan
   hex/`Qt.rgba` constantes/`Qt.lighter` sueltos.
6. **Escena (futura)**: si el color debe viajar con una escena/preset,
   guardarlo en la capa de color independiente de `profile`/`shape*` y
   aplicarlo sin modificar la forma cuando el usuario pida conservarla.

### 4.7 Plan de migración sugerido

| Fase | Cambios | Archivos principales |
|---|---|---|
| **F0 — Base ya hecha** | Variantes `focus/primary/primaryFocus/internalbg` en `StyleProfiles.js`; `itemColor` en `StyledSurface`/`Theme.surfaceItemColor`; Forma/Estilo/Paleta separados (`FormaPanel`, `ThemeStyle.shape*`, `setProfile`); migración de la mayoría de botones a `StyledSurface` | `theme/StyleProfiles.js`, `theme/Theme.qml`, `theme/ThemeStyle.qml`, `components/StyledSurface.qml`, módulos de §3.5 |
| **F1 — Tokens y componente de control** | Añadir tokens de estado/medida (`control*`, `controlFill`, `controlFillOverdrive`, `controlTrack`, `controlThumb`, `disabledOpacity`), componente `ControlSurface`/`ControlButton` o helper común, estados pressed/focus/disabled y pruebas de contraste | `theme/Theme.qml`, `components/Control*.qml`, `tests/` nuevos/actualizados |
| **F2 — Cerrar huecos de controles** | `AppTile`, tarjeta de `StyleProfilesPanel`, `LauncherButton`, `Tray`; restos de `AppMenu` (`Theme.chip*` planos); `QuickSlider` (relleno/exceso/asa), `SettingSlider`, `VolumeChip` (`Qt.darker`), `MonitorsPanel`; overlays/alfas/radios fijos de `QuickSettingsPanel`; pressed/foco en todos los botones; `DockApp`/dock internos | Módulos listados en §3.5; actualizar `test_quick_settings_qml.py`, `test_buttons_theme_*.py`, etc. |
| **F3 — Color/forma ortogonales** | Capa de paleta completa (roles extra) y persistencia de color, biblioteca de paletas/presets de color, convertir o documentar los 4 perfiles con `colors` fijos, eliminar hex literales de recetas teñibles, desacoplar `applyProfile` de paleta; si vuelven escenas, guardar forma/color/resto por separado | `scripts/wallpaper.py`, `integration/theme/*`, `theme/MatugenPalette.qml`, `theme/ThemeStyle.qml`, `theme/StyleProfiles.js`, `modules/secondmenu/{AppearancePanel,FormaPanel,StyleProfilesPanel}.qml`, tests |
| **F4 — Pulido** | Contraste automático de `itemColor` por perfil, foco de teclado uniforme, estados pressed/disabled completos, documentación en `DESIGN.md`/`AGENTS.md`, revisión de hardcodes restantes | Todos los anteriores |

---

## 5. Anexo: archivos de Ambxst revisados

- Tema y color: `modules/theme/Colors.qml`, `modules/theme/Styling.qml`,
  `config/defaults/theme.js`, `config/Config.qml` (sección theme y
  `resolveColor`), `assets/matugen/config.toml`,
  `assets/colors/*/{dark,light}.json`, `assets/presets/*/theme.json`,
  `modules/widgets/dashboard/wallpapers/{Wallpaper,SchemeSelector}.qml`,
  `modules/services/PresetsService.qml`.
- Componentes: `modules/components/{StyledRect,Tinted,BarPopup,ToggleButton,
  SegmentedSwitch,StyledSlider,CircularControl,SearchInput,ActionGrid,
  OptionsMenu,StyledToolTip}.qml`.
- Controles y shell: `modules/widgets/dashboard/widgets/{ControlButton,
  QuickControls}.qml`; `modules/widgets/dashboard/controls/{ThemePanel,
  ShellPanel,SystemPanel,SettingsTab,PanelTitlebar,VariantEditor,
  VariantPreview}.qml`; `modules/bar/{BarBg,BarContent,ControlsButton,
  ControlSliderRow,VolumeSlider,MicSlider,LayoutSelectorButton,
  PowerProfileSelector,BatteryIndicator,clock/Clock}.qml`;
  `modules/dock/{DockContent,DockAppButton}.qml`;
  `modules/notifications/{NotificationPopup,NotificationListView,
  NotificationDelegate,NotificationGroup,NotificationActionButtons,
  NotificationDismissButton,NotificationGroupExpandButton}.qml`;
  `modules/bar/workspaces/Workspaces.qml`, `modules/bar/systray/SysTray*.qml`.
- Kabuto revisado: `theme/{Theme,ThemeStyle,MatugenPalette}.qml`,
  `theme/StyleProfiles.js`, `components/{StyledSurface,HoverChip}.qml`,
  `modules/appmenu/*`, `modules/secondmenu/*` (incluido `FormaPanel.qml`),
  `modules/bar/*`, `modules/dock/*`, `scripts/wallpaper.py`,
  `integration/theme/*`, `tests/*` (el subsistema `PresetsPanel.qml`/
  `scripts/presets.py`/`assets/presets/` se revisó antes de retirarse durante
  la instantánea).
