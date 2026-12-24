# Aplicación del tema y del color en Ryoku y su traslado a Kabuto Shell

Fecha: 2026-12-23 (estado del árbol de trabajo observado a las 23:24, hora
local). Fuentes: `/tmp/opencode/ryoku` (documentación y código QML de Ryoku) y
`/home/deck/Documents/GitHub/kabuto-shell` (fork Kabuto de Caparazón Shell).

> **Licencia y alcance.** Ryoku y Kabuto son GPL-3.0. Este documento es un
> análisis propio de arquitectura, roles, patrones y nombres de propiedades; no
> copia código ni assets de Ryoku. Cualquier traslado a Kabuto se reimplementa
> con QML básico, los tokens de `theme/Theme.qml`, los componentes existentes y
> la regla de **no `QtQuick.Controls`** y **no escrituras directas desde QML**.
>
> **Nota sobre el árbol de trabajo.** Al redactar este análisis hay cambios
> concurrentes en `theme/Theme.qml`, `theme/StyleProfiles.js`,
> `components/StyledSurface.qml`, `modules/secondmenu/*`, `modules/bar/*`,
> `modules/appmenu/*`, `modules/music/*` y tests. En concreto ya se observan:
> catálogo de perfiles reducido a 12 ids (se absorben antiguos Ambxst
> Default/Caelestiax en `kabuto`), variantes de superficie nuevas
> `focus`, `primary`, `primaryFocus` e `internalbg`, y uso incipiente de
> `Theme.surfaceItemColor()` y `StyledSurface` en `PresetsPanel.qml` y
> `AppearancePanel.qml`. Las líneas citadas son una foto de ese estado; antes
> de editar hay que comprobar el archivo real. Los huecos de arquitectura que
> describe la sección 3 siguen siendo válidos aunque algunos colores fijos ya
> se hayan corregido.

---

> **Nota de integración (cierre):** este informe es una foto del árbol de
> trabajo durante el análisis. Con posterioridad se retiraron por completo los
> presets/escenas (`scripts/presets.py`, `assets/presets/`, `PresetsPanel.qml`);
> Kabuto aplica ahora tres ejes independientes en **Apariencia**: Forma
> (`FormaPanel.qml` + `shapeBar`/`shapeDock`/`shapeCorners`), Estilo visual
> (`StyleProfiles.js`) y Paleta (`ThemeStyle.style`/`paletteSource`), además de
> las superficies de control `focus`, `primary`, `primaryFocus` e
> `internalbg` con su `itemColor`.

## 0. Resumen ejecutivo

1. **Ryoku separa tres decisiones que Kabuto todavía mezcla en parte**:
   - **lenguaje de diseño** (`theme.design`: Lithic, Material, Adwaita o
     Fluent; forma, tipografía, movimiento, tamaño y **qué rol pinta cada
     parte**);
   - **fuente de color y paleta** (`theme.colours`: colores propios de Ryoku o
     paleta del wallpaper vía Matugen; además `themePalette` para un esquema
     fijo, modo claro/oscuro/automático/sol, contraste estándar/alto y tinte
     bajo/medio);
   - **escena/ajustes de escritorio** (`theme.subshellDesign` y los archivos
     de configuración de barra, dock, etc.).
   Cambiar el diseño **nunca** cambia la fuente de color, y cambiar la paleta
   **nunca** cambia la forma, el tamaño ni la tipografía.

2. **En Ryoku todo se pinta por roles, no por valores.** Los roles Lithic
   (`ground`, `stone1..4`, `slab`, `field`, `vein`, `edge`, `fg/fg2/fg3`,
   `sel/onSel`, `container/containerInk`, `gold/onGold/goldInk`, minerales
   `jade/lapis/amber/jasper`, `scrim`) son la capa semántica. Los estilos
   resuelven cada parte a un rol (o a un rol con alfa, o a `dark|light`) y cada
   control pide su parte; nunca escribe un hex ni un radio. En Material,
   Adwaita y Fluent la misma capa semántica se rellena con **roles Material 3**
   (contenedores, superficies, `primary/onPrimary`, `error`, etc.), pero los
   roles de **estado fijo** (jade, lapis, amber) no dependen de la paleta.

3. **Los estados tienen receta común, no colores sueltos**: hover, pressed,
   focus y disabled son capas/mezclas derivadas de los roles de cada parte
   (`Lithic.stateFill`, `hoverFill`, `hoverPlane`, `pressRow`,
   `disabledOpacity`), con foco de teclado como anillo o trazo visible propio y
   contraste mínimo WCAG. Un botón o chip no inventa un `Qt.lighter()` ni una
   opacidad al vuelo.

4. **Los motores de forma y color se cruzan en dos matrices**:
   - Lithic usa su propia escalera de luminosidad; con colores del wallpaper
     **solo tiñe** (hue/croma OKLCH con topes), manteniendo la escalera de
     tono y el contraste. Con colores propios usa tablas de firma.
   - Material, Adwaita y Fluent usan **roles Material 3** tal cual vienen de
     Matugen o de la tabla propia de Ryoku (`colours.json`).
   - Los minerales son fijos por modo; el `gold` de Lithic puede cambiar por
     edición del sistema (Fedora/NixOS/Void), pero `sel` sigue siendo el sol.
   - Contraste alto mueve escaleras, tintas y líneas; el tinte solo aplica a
     Lithic sobre colores del wallpaper.

5. **Kabuto ya tiene la base correcta** (`Theme.m3*`, `StyleProfiles.js`,
   `StyledSurface`, `LineIcon`, `ConfigCard`, paletas `accent`/`wallpaper`,
   presets con `--keep-profile`), pero el color y la forma aún no llegan a
   todos los controles:
   - el pipeline de paleta solo transporta **17 tokens M3** (faltan
     `onSecondary`, `onTertiary`, contenedores secundarios/terciarios,
     inversos, `surfaceVariant`, `onError`, etc.);
   - `Theme.qml` expone solo un subconjunto de roles y no tiene capa semántica
     (`sel`, `container`, `gold`, minerales, `field`, `vein`, `fg2`, `fg3`);
   - `StyledSurface` pinta superficies/profundidades y ya empieza a tener
     variantes de control (`focus`, `primary`, `primaryFocus`, `internalbg`),
     pero **casi todos los botones, toggles, segmentos, sliders, chips, filas,
     listas, menús y tarjetas de Configs rápidas siguen siendo `Rectangle`
     planos** con `Theme.chip`/`Theme.chipHover`/`Theme.m3Primary`, radios
     literales y sin estados `pressed`/`focus`/`disabled` unificados;
   - el perfil con esquinas cortadas (`ryoku-lithic`) solo recorta el fondo de
     `StyledSurface`: los hijos y los controles siguen siendo redondos;
   - elegir un perfil con `palette` recomendada en `ThemeStyle.applyProfile()`
     cambia también la paleta, y los perfiles con `colors` fijos ignoran la
     paleta seleccionada;
   - no hay tokens de estado (`hover`, `pressed`, `focus`, `disabled`,
     `onAccent`, `onDanger`), ni variantes de chip/control con perfil, ni un
     foco de teclado unificado;
   - aún quedan derivaciones `Qt.lighter`/`darker`/`rgba` en controles y
     tarjetas, opacidades de deshabilitado repartidas (0.35–0.65), iconos de
     chrome que no usan siempre `LineIcon`, y varios paneles que no consumen
     `StyledSurface` (Configs rápidas, música, calendario, notificaciones,
     menús WiFi/BT, etc.).

6. **Recomendación rectora**: formalizar en Kabuto una capa de **roles +
   recetas de estado + forma por parte**, extender el pipeline de paleta y
   migrar los controles a componentes compartidos (`ActionButton`,
   `ControlSurface`/`StyledSurface`, `Toggle`, `Segmented`, `Slider`, `Chip`,
   `IconButton`, `ListRow`, `Field`, etc.). Los presets deben poder aplicar
   **solo color** (o mantener forma) sin tocar `profile`, barra, dock o sonido.
   Mantener `Theme.m3*`, `text/textDim/chip/chipHover/hairline`, `ConfigCard`,
   `LineIcon` y los contratos actuales; actualizar de forma deliberada solo los
   tests cuyo requisito cambie de verdad.

---

## 1. Arquitectura de color de Ryoku

### 1.1 Dos ejes independientes: diseño y color

Ryoku elige dos cosas una sola vez, en *Settings › Appearance › Style*, y
todas las superficies las siguen en caliente sin reiniciar:

| Eje | Clave / archivo | Valores | Qué decide | Qué NO decide |
|---|---|---|---|---|
| **Lenguaje de diseño** | `theme.design` en `shell.json` | `lithic` (defecto), `material`, `adwaita`, `fluent` | forma (corte/radio por parte), tipografía, movimiento, tamaños, sombras, y **qué rol pinta cada parte** | los valores de color, la fuente de paleta, claro/oscuro, contraste o tinte |
| **Fuente de color** | `theme.colours` en `shell.json` | `ryoku` (firma propia; también si falta) o `wallpaper` (Matugen) | de dónde salen los roles: tabla firma o paleta Matugen; qué archivo se lee | forma, tamaño, tipografía o movimiento |
| **Esquema fijo** | `themePalette` en `shell.json` | objeto de roles Material | sustituye a la paleta del wallpaper cuando se está en modo `wallpaper` | forma o diseño |
| **Modo claro/oscuro** | `matugen.json.mode` | `dark`, `light`, `smart` (Automático), `sun` | dirección de la escalera de papel; en `smart`/`sun` se decide por luminancia del `surface` de la paleta | diseño |
| **Contraste** | `theme.contrast` | `standard` (defecto) o `high` | separa más planos, tintas y líneas; usa escaleras/tablas altas en todos los estilos | diseño, forma o fuente de paleta |
| **Tinte** | `theme.tint` | `off` (defecto), `low`, `medium` | multiplica la croma del neutro **solo en Lithic y solo con colores del wallpaper**; no cambia luminosidad | diseño o contraste |
| **Diseño de componentes de escritorio** | `theme.subshellDesign` | `system` (defecto) o `original` | si barra/dock/lanzador usan las formas autorales del componente o las del diseño global; conserva paleta, claro/oscuro y contraste | la fuente de color (no introduce colores propios) |

Origen de los datos en Ryoku:

- `ryoku/shell/quickshell/shell/services/Scheme.qml` es un lector fino de
  `~/.cache/ryoku/colors.json` (roles Material escritos por el daemon/Matugen,
  con `previewRoles` para vistas previas). No deriva colores: los consume tal
  cual para que shell, terminal y apps no discrepen.
- `ryoku/ui/Singletons/StylePalette.qml` expone los roles vivos y los nombres
  heredados `surface`, `surfaceVariant`, `surfaceContainer*`,
  `onSurface/onSurfaceVariant`, `primary/onPrimary`, `secondary/onSecondary`,
  `tertiary/onTertiary`, `error/onError`, `outline/outlineVariant`, `scrim`.
  Traduce los roles Lithic a los nombres Material que usan las superficies
  heredadas (`_lithicRoles`).
- El resolvedor real (`Lithic.qml`) lee `shell.json` (`theme.design`,
  `theme.colours`, `theme.contrast`, `theme.tint`, `themePalette`,
  `theme.motion`), `theme.json` (`followWallpaper`), `matugen.json` (`mode`),
  `colors.json` y `/etc/os-release` (edición). Admite sobrescritura de entorno
  para galería/tests: `LITHIC_MODE`, `LITHIC_DESIGN`, `LITHIC_PALETTE_JSON`.
- La biblioteca Lithic, `Ryoku.Ui`, el tema de shell y cada superficie escuchan
  los archivos y llaman a `reload()`: los cambios de paleta **saltan** (se
  reasignan bindings); solo la interacción anima. La paleta no se sondea cada
  segundo.

**Regla de oro**: un archivo de estilo (`style.json`) nunca guarda un color y
una paleta nunca guarda una forma. La página de estilo enseña previsualizaciones
"EXAMPLE" que no cambian nada; no existe un selector de color propio en una
app (`Settings › Style` es el único sitio).

### 1.2 El lenguaje de diseño como archivo de reglas

Cada estilo es un archivo `docs/<estilo>/style.json` con las mismas claves. El
generador (`lithic-tokens`) valida que las cuatro tengan todas las claves y
genera los tokens de QML/Go/web. Kabuto no necesita el generador de Ryoku, pero
sí la idea: **una tabla de partes y pintas por perfil**, no condicionales por
nombre de estilo repartidos por los widgets.

Claves de un `style.json`:

| Clave | Qué describe | Ejemplos |
|---|---|---|
| `shape` | `cut` (chaflán a 45° en Lithic) o `round` (resto) | `"cut"`, `"round"` |
| `palette` | `own` (escalera propia Lithic) o `desktop` (roles Material) | `"own"` / `"desktop"` |
| `steps` | Traducción de corte a radio en estilos redondos | `[[3,4],[5,8],[8,12],[12,16],[99,28]]` |
| `corner` | Corte/radio de cada parte nombrada | `button`, `iconButton`, `field`, `chip`, `segment`, `switchTrack`, `row`, `card`, `pane`, `menu`, `dialog`, `drawer`, `tab`, `toolbar`, etc. |
| `paint` | **Rol** o pinta de cada parte, incluido su trazo y tinta | `card`, `cardStroke`, `row`, `rowInk`, `rowOn`, `rowPlane`, `rowLine`, `chip`, `chipOn`, `chipOnInk`, `chipStroke`, `segmentTrack`, `segmentOn`, `segmentInk`, `switchOn`, `switchOff`, `switchOnKnob`, `sliderFill`, `sliderRest`, `iconInk`, `focus`, `focusInner`, `tooltip`, `dialogStroke`, `snackbarAction`… |
| `look` | Palabra/booleano que elige la *cara* de una parte sin nombrar el estilo | `rows` (`ruled`/`segmented`/`boxed`/`cards`), `segments` (`track`/`joined`), `slider` (`wake`/`bar`/`knob`), `ripple`, `layer`, `disabled` (`fade`/`tone`), `engraved`, `icons`, `progress`, `working`, `badge`, `tabMark`… |
| `size` | Alturas, insets, huecos, iconos, anchos mínimos | `plaqueHeight`, `plaqueHeightSmall`, `toggleWidth`, `sliderTrack`, `segmentHeight`, `focusRingWidth`, `focusRingGap`, `controlPressCutGrow`, `controlPressSink`… |
| `motion` | Duraciones y curvas por estilo | `press`, `hoverIn`, `hoverOut`, `select`, `field`, `switchMove`, `curve`, `curveMove`, `curveTint`… |
| `alpha` | Fuerza de estados y scrim | `disabled`, `hoverFill`, `hoverInk`, `hoverPlane`, `pressFill`, `pressRow`, `focusFill`, `scrimDark`, `scrimLight` |
| `type` | Familia, peso, tamaño y línea por rol tipográfico | `row`, `label`, `detail`, `section`, `caption`… |
| `shadow` | Sombra de partes flotantes | `[offsetY, blur, fuerza]` |
| `spring` | Muelle de partes que se mueven | `[damping, stiffness]` |

Sintaxis de una pinta: un **nombre de rol** (`stone4`, `fg2`, `sel`), una
**parte con alfa** (`fg@0.1`, `vein@0.7`, `fg@0.06`), `none`, o un par
`dark|light` (`stone4|ground`, `menu` en Material/Adwaita). El resolvedor
`Lithic.paint(part, style, roles)`:

- elige el valor de `paint[part]`;
- resuelve `a|b` según `dark`;
- resuelve `rol@alfa` como el rol con esa opacidad;
- devuelve transparente si `none`;
- si se está mostrando una previsualización de otro estilo (`DesignScope`),
  toma los roles de ese estilo (`rolesFor(design)`), no los del escritorio.

Las formas se dibujan con `CutRect` (un rectángulo con corte independiente por
esquina, `part`/`partTo`/`morph`, `stroke` interior, `shadow`, `pressSource`
para ripple). En estilos redondos el mismo `CutRect` se convierte en
rectángulo redondeado mediante `cornerRadius(cut, width, height)`; en Lithic se
dibuja el chaflán. `DesignScope` permite previsualizar un estilo no activo con
controles reales; `Lithic.styleOf(item)` busca el `DesignScope` más cercano o
cae al estilo del escritorio. Los ornamentos de Lithic (reglas, numeración,
trama, placas, etc.) solo se dibujan si `look.engraved` es verdadero; no se
escriben condiciones por nombre de estilo en los widgets.

**Consecuencia práctica**: un widget no pregunta "¿es Material?"; pregunta qué
`part` es, qué pinta tiene esa parte y qué cara (`look`) tiene el estilo. Las
excepciones temporales de Ryoku (OSD/notificaciones que cargan un diseño
completo por estilo, `Look.qml` de algunas superficies) están documentadas como
deuda, no como patrón a copiar.

### 1.3 Fuentes de color y resolución de roles

Ryoku tiene un resolvedor único por pila (QML/Go/web con paridad probada):

#### A. Colores propios de Ryoku (firma)

- Usa tablas de firma para modo/contraste: `signature.dark`, `darkHigh`,
  `light`, `lightHigh` (papel cálido casi negro y tinta hueso en oscuro, papel
  gris cálido en claro, sol naranja `#ce5e32` como acento y acción).
- `theme.colours = ryoku` **sustituye por completo** a `colors.json` y
  `themePalette`: la paleta del wallpaper no se lee. Solo la dirección
  claro/oscuro (según `matugen.json.mode`; en Automático/Sol por luminancia del
  `surface` de la paleta) y la **edición** (`/etc/os-release`: Fedora, NixOS,
  Void cambian `gold/goldInk/onGold`; `sel` sigue siendo el sol) vienen de fuera.
- En Lithic se usa la tabla de firma tal cual; en Material, Adwaita y Fluent
  los mismos colores se proyectan como roles Material mediante una tabla
  propia (`colours.json`), porque la escalera Lithic no sirve para estilos que
  separan planos por tono (en oscuro cuatro roles son el mismo negro; en claro
  el énfasis va al revés). El método de esa tabla: neutros con el hue de la
  firma, tonos 2025 para superficies/tintas/líneas, acento fijo
  (`#ce5e32`), `primaryInk` como acento legible para texto, contenedores y
  secundarios/terciarios de Tonal Spot, `error` = jasper con `errorInk`,
  contraste alto con 4.5:1 en relleno y 7:1 en tinta.

#### B. Colores del wallpaper (Matugen)

- `theme.colours = wallpaper` lee `~/.cache/ryoku/colors.json` (roles Material
  generados por Matugen; `scheme-tonal-spot` por defecto) y `theme.json`
  `followWallpaper` decide si el wallpaper participa. `themePalette`, si
  existe, se superpone a la paleta del wallpaper; un `LITHIC_PALETTE_JSON`
  inyectado gana a ambos.
- En **Material, Adwaita y Fluent** los roles Matugen se toman **como son**
  (tabla `_materialFrom`): `surface`/`surfaceContainerLow`/`surfaceContainer`/
  `surfaceContainerHigh`/`surfaceContainerHighest` → `ground`/`stone1`/`stone2`/
  `stone3`/`stone4`/`slab`/`field`; `outlineVariant`/`outline` → `vein`/`edge`;
  `onSurface`/`onSurfaceVariant` → `fg`/`fg2` (y `fg3` es una mezcla de
  `onSurfaceVariant` hacia `surface`); `primary`/`onPrimary` →
  `sel`/`onSel` y también `gold`/`onGold`; `error` → `jasper`;
  `secondaryContainer`/`onSecondaryContainer` → `container`/`containerInk`;
  `tertiaryContainer`/`onTertiaryContainer` → `accentContainer`;
  `inverseSurface`/`inverseOnSurface`/`inversePrimary` → `inverse*`.
  No se tiñen ni se re-mezclan; si falta un rol se usa el más cercano.
- En **Lithic** la paleta del wallpaper **solo tiñe**: Lithic conserva su
  escalera de luminosidad (`tone.dark/darkHigh/light/lightHigh`) y toma de
  Matugen el hue y la croma OKLCH, con topes de croma por familia
  (`ground`, `stone`, `ink`, `gold`, `sel`, `jasper`, `mineral`) y bajando la
  croma hasta que quepa en sRGB. Así un wallpaper cambia el color de todos los
  planos, nunca la distancia de luminosidad entre ellos ni el contraste.
  - `ground` y `stone1..4/slab/field` se tiñen de `surfaceVariant` (o
    `surface` si falta); `vein/edge` del tinte de piedra con boost;
    `fg/fg2/fg3` de `onSurface`; `gold/goldInk` de `primary` con tope;
    `sel` de `primary`; `jasper` del hue de `error`; `scrim` de `scrim` con
    alfa de `alpha.scrimDark/Light`.
  - `container` es `sel` con alfa (`0.21` oscuro / `0.16` claro) y
    `containerInk` es `fg`.
  - **Tinte** (`low`/`medium`) multiplica la croma del neutro por
    `dye.tint`; no cambia luminosidad, por lo que no altera el contraste.
- **Minerales fijos**: `jade` (vivo), `lapis` (en curso/creándose) y `amber`
  (requiere atención) no vienen nunca de la paleta; tienen valores fijos por
  modo. `jasper` (falló) sí toma el hue de `error` en la escalera. Los campos
  de mineral (`mineralField(tone)`) son un tinte mineral sobre la escalera.

#### C. Contraste y tinte

- `contrast = high` lee las tablas/escaleras altas: planos más separados,
  líneas y tintas más lejos del papel. Aplica a todos los estilos y fuentes.
- `tint` solo se muestra/aplica en Lithic cuando `colours = wallpaper`; en
  colores propios y en estilos redondos no hace nada. El Hub oculta la fila
  cuando no aplica.
- En Material, el contraste del wallpaper lo decide el valor de contraste con
  el que Matugen generó `colors.json`; el contraste alto de Ryoku no reescribe
  los roles Material del wallpaper (deuda conocida).

#### D. Correspondencia Material ↔ Lithic en los estilos redondos

| Rol Lithic | Rol Material (wallpaper o tabla propia) |
|---|---|
| `ground`, `stone2`, `slab` | `surface` |
| `stone1` | `surfaceContainerLow` |
| `stone3` | `surfaceContainer` |
| `stone4` | `surfaceContainerHigh` |
| `field` | `surfaceContainerHighest` |
| `vein`, `edge` | `outlineVariant`, `outline` |
| `fg`, `fg2` | `onSurface`, `onSurfaceVariant` |
| `fg3` | `onSurfaceVariant` mezclado 22 % hacia `surface` (Material lo sustituye por `fg2` en pintas) |
| `sel`, `onSel` | `primary`, `onPrimary` |
| `gold`, `goldInk`, `onGold` | `primary`, `primary` (o `primaryInk` si la paleta lo trae), `onPrimary`; en los estilos redondos hay un solo acento y la acción principal usa `primary`/`onPrimary` |
| `jasper` | `error` |
| `container`, `containerInk` | `secondaryContainer`, `onSecondaryContainer` |
| `secondary`, `secondaryInk` | `secondary`, `onSecondary` |
| `accentContainer`, `accentContainerInk` | `tertiaryContainer`, `onTertiaryContainer` |
| `inverse*` | `inverseSurface`, `inverseOnSurface`, `inversePrimary` |

### 1.4 Roles por lenguaje de diseño

#### Lithic (Lithic/Material/Adwaita/Fluent comparten nombres de rol, cambia la pinta por parte)

| Rol | Uso |
|---|---|
| `ground` | papel base de la ventana y de la barra lateral |
| `stone1` | lista entre el lateral y la página |
| `stone2` | página |
| `slab` | tarjeta/grupo de filas/búsqueda sobre la página |
| `stone3` | fila, tile o plano bajo el puntero / interacción |
| `stone4` | lo que flota: menús, diálogos, popovers, peek |
| `field` | relleno de controles: campo, slider, switch apagado, segmento elegido, botón tonal |
| `vein` | hairline: reglas entre filas, borde de campo/menú/diálogo |
| `edge` | borde de control que debe encontrarse en reposo o separación de paneles |
| `fg`, `fg2`, `fg3` | tinta fuerte, secundaria (la más usada) y tenue |
| `sel`, `onSel`, `onSel2` | acento de lugar/selección; tinta sobre el acento |
| `container`, `containerInk` | lavado suave de selección (fila, pestaña, chip, tile) y su tinta |
| `gold`, `onGold`, `goldInk` | color de acción consecuente; `goldInk` es la versión de texto/trazo |
| `jade`, `lapis`, `amber`, `jasper` | estados fijos: vivo, en curso, requiere atención, falló; siempre junto a una palabra/icono |
| `scrim` | velo tras diálogo/drawer |

Jerarquía en pantalla: primero la luminosidad, luego el hue; superficies
grandes calladas y croma en áreas pequeñas (selección, acción principal,
estados); navegación y lectura nunca comparten tono; los pasos de tono separan
planos y las líneas solo dividen dentro de un plano.

**Plaques/botones por nivel** (roles de relleno/tinta/trazo):

| Nivel | Relleno | Tinta | Trazo | Uso |
|---|---|---|---|---|
| `quiet` | ninguno | `fg2` | ninguno | casi todas las acciones |
| `line` | ninguno | `goldInk` (o tinta equivalente) | `goldInk` | acción secundaria |
| `gold` | `gold` | `onGold` | ninguno | **la** acción consecuente de la vista |
| `tonal` | `field` | `fg` | ninguno | enlaces/acciones de soporte |
| `danger` | `jasper` | tinta calculada legible (`inkOn(jasper)`) | ninguno | confirmación destructiva |
| `dangerLine` | ninguno | `jasper` | `jasper` | destructiva secundaria |
| `on` | `sel` | `onSel` | ninguno | acción del aviso (Undo) |

Estados de receta en Lithic:

- hover en botón relleno: mezcla hacia blanco `alpha.hoverFill` (0.10); en
  botón tonal: `field` hacia `fg` `alpha.hoverPlane` (0.06); en botón quieto o
  de línea: relleno con su tinta al 0.10; en fila: `fg` al 0.06; en campo:
  `mix(field, fg, hoverPlane)`; en plano `stone4`: `mix(stone4, fg,
  hoverPlane)`.
- pressed: profundiza el corte (4→6 en normal, 3→5 en pequeño) y hunde el
  contenido 1 px; en fila añade `fg` 0.08.
- focus de teclado: anillo de 2 px `fg2` a 2 px por fuera del corte (o trazo
  `fg2` sobre el propio corte en filas/icon buttons); nunca usa el hover como
  única señal.
- disabled: opacidad global `alpha.disabled` (0.5 en Lithic); estilos como
  Material usan `look.disabled = tone` (relleno gris y tinta aparte).
- Los lavados de `Tone` (hover, press, línea) son alfas de `fg` con valores
  distintos en oscuro/claro; no hay gris inventado.

#### Material

- Roles M3 estándar: `primary/onPrimary`, `secondary/onSecondary`,
  `tertiary/onTertiary`, `error/onError`, cada uno con sus `XContainer/
  onXContainer`; `surface`, `surfaceDim`, `surfaceBright`,
  `surfaceContainerLowest/Low/Container/High/Highest`, `onSurface`,
  `onSurfaceVariant`, `outline`, `outlineVariant`, `inverseSurface`,
  `inverseOnSurface`, `inversePrimary`, `scrim`, `shadow`. Los roles `*Fixed`
  no se usan porque Ryoku tiene forma clara y oscura para todo.
- Emparejamiento: `onX` solo sobre `X`; `onSurface`/`onSurfaceVariant` sobre
  cualquier superficie o contenedor; `primary`/`secondary`/`tertiary`/`error`
  pueden ser texto/icono sobre superficie pero no sobre otro acento;
  `outline` para límites que deben verse (3:1); `outlineVariant` no tiene
  mínimo y no debe ser la única señal.
- Planos M3: página `surface`; lateral `surfaceContainer`; tarjeta/grupo
  `surfaceContainer`; campo relleno/switch off `surfaceContainerHighest`;
  tarjeta/botón elevado `surfaceContainerLow`; menú/barra con contenido
  `surfaceContainer`; diálogo/buscador/picker `surfaceContainerHigh`;
  snackbar/tooltip `inverseSurface`/`inverseOnSurface`/`inversePrimary`.
- Botones en Material: filled `primary/onPrimary`; tonal
  `secondaryContainer/onSecondaryContainer`; elevado `surfaceContainerLow/
  primary`; outlined sin relleno, trazo `outlineVariant`, tinta
  `onSurfaceVariant`; texto `primary`. Estados: capa de estado en la tinta del
  contenedor (hover 0.08, focus 0.10, pressed 0.10, arrastrado 0.16; la capa
  más fuerte, no se suman); deshabilitado contenedor 0.10 y contenido 0.38.
  El botón destructivo no es variante publicada: Ryoku usa filled con
  `error/onError` y texto `error`.
- Forma: Expressive usa píldoras para botones/icon buttons/switch/buscador/
  chip seleccionado, y cambio de esquina en pressed/checked; los radios por
  parte salen del `style.json`, nunca de la altura del widget.

#### Adwaita

- Superficies: en claro lateral más oscuro que ventana y tarjeta más clara; en
  oscuro vista < ventana < lateral < tarjeta; `style.json` usa pares
  `dark|light` (`stone3`, `ground|stone1`, `stone4|ground`) para que un mismo
  par de pintas sirva con colores propios o del wallpaper.
- Controles: relleno con tinta `fg` al 10 % (×0.8 en claro); pistas de switch/
  slider/progreso con `fg` al 15 %; fila seleccionada en lateral/toggle plano
  `fg@0.1`; fila de lista seleccionada `sel@0.25`; acento de switch/slider/
  check/progreso `sel/onSel`; botón sugerido `gold/onGold` y texto de acento
  `goldInk`; en Adwaita hay **un solo acento** (`gold` = `sel`);
  `focus = sel`; bordes `vein`; destructivo `jasper`; minerales fijos;
  toast/tooltip usan `inverse` en claro y `stone4` en oscuro; knob blanco
  (con matiz en oscuro) pero advirtiendo que sobre un acento pálido de Matugen
  puede necesitar `onSel`.
- Listas boxed: un contenedor con filas interiores separadas por líneas, sin
  tarjetas individuales; el estilo lo expresa con `look.rows = boxed`.

#### Fluent

- Capas Mica: base (ventana/navegación) `ground` en oscuro y `stone3` en
  claro; contenido `stone3|stone1`; tarjeta/menú/diálogo `stone4|ground`;
  contorno de 1 px `vein` en tarjetas y flyouts (0.7 en tarjetas), y `vein` en
  diálogos/menús.
- Todo lo demás son **porcentajes sobre roles**, con número distinto por modo:
  relleno de control `fg@0.06/0.08/0.03` en oscuro y blanco
  0.70/0.50/0.30 en claro (reposo/hover/pressed); deshabilitado `fg@0.04`
  oscuro / blanco 0.30 claro; campo enfocado `ground@0.70` / blanco; off de
  switch/checkbox negro 0.10 / `fg@0.024`; acento `sel` con 0.9/0.8 en
  hover/pressed; tinta de acento `fg` o `onSel`; trazos de control
  `fg@0.07/0.09` (oscuro) y `fg@0.06/0.16` (claro); foco de dos anillos
  (`fg` exterior y `ground@0.70` interior); humo negro 0.30. En alto contraste
  se suben los trazos a `vein`, el acento a pleno y se mantienen los anillos.
- Un solo acento (`gold` = `sel`); el estado nunca solo por color.

#### Estados de contraste y validación

Objetivos WCAG que Ryoku hace cumplir con tests (tabla de `tokens.json` y
pruebas Go sobre todo el círculo de hue):

| Qué | Sobre | Ratio |
|---|---|---|
| `goldInk`, `jasper`, `fg2`, `fg3` | `ground`, `stone1`, `stone2`, `slab` | 4.6:1 (5:1 en contraste alto) |
| `fg2` | `field` | 4.6:1 (5:1 alto) |
| `jade`, `lapis`, `amber` | papel | 4.6:1 |
| `sel` | cualquier plano | 3:1 |
| `onSel`, `onSel2` | `sel` | 4.5:1 |

Además: los pares se comprueban sobre el color **compuesto final** (incluida
selección + foco); un estado no puede depender solo de la diferencia de color;
si una etiqueta desaparece en hover en una paleta, se arregla el rol/receta, no
se añade una segunda paleta.

### 1.5 Qué cambia al cambiar solo el color y qué al cambiar de estilo

| Acción | Cambia | No cambia |
|---|---|---|
| Cambiar de paleta fija (Ryoku propia ↔ wallpaper ↔ esquema con nombre) | valores de todos los roles, planos, tintas, acento, acción, jasper | forma, radios/cortes, tamaños, tipografía, movimiento, layout, minerales jade/lapis/amber |
| Cambiar claro/oscuro/automático/sol | tablas/escaleras de luminosidad y dirección de tinta | diseño, forma, fuente de color |
| Activar contraste alto | separación de planos, tintas y líneas | diseño, forma, fuente de color, minerales |
| Cambiar tinte (Lithic + wallpaper) | croma del neutro | luminosidad/contraste, forma o diseño |
| Cambiar de diseño (Lithic ↔ Material ↔ Adwaita ↔ Fluent) | forma, tamaño, tipografía, movimiento y qué rol pinta cada parte | paleta, fuente de color, modo, contraste, tinte y minerales |
| `theme.subshellDesign = original` (diseño de subshell) | forma/tamaño/tipografía autorales de barra/dock/lanzador | paleta, claro/oscuro, contraste y roles |
| `themePalette` / esquema fijo mientras sigues el wallpaper | roles Material del esquema | diseño, forma, minerales |

**Presets que no cambian la forma**: un preset de color debe poder aplicarse
cambiando solo los roles/paleta (y opcionalmente claro/oscuro/contraste/tinte),
sin tocar `theme.design` ni `subshellDesign`. Ryoku lo consigue porque la
página de estilo separa los dos controles y porque el catálogo de paletas
(RyoStore/`colorschemes`) entra como **esquema con nombre** dentro de la misma
fuente de color. En Kabuto el equivalente ya existe parcialmente como
`PresetsPanel.keepProfile` / `scripts/presets.py --keep-profile`: conserva
`profile` (forma) y aplica el resto. Lo que falta es que el color sea una capa
independiente también en el modelo y en todos los controles, no solo en los
fondos de `StyledSurface`.

---

## 2. Cómo cada control consume el tema

### 2.1 Receta general

Ryoku no tiene un "tema para botones" aparte: cualquier control se describe
por su **parte** y su **estado**:

1. **Papel/plano base**: parte (`card`, `chip`, `field`, `menu`, `dialog`,
   `rowPlane`, `segmentTrack`, `switchTrack`…) → `paint(part)`.
2. **Tinta**: parte de tinta (`rowInk`, `chipInk`, `iconInk`, `fieldLabel`,
   `dialogText`, …) o tinta pasada por el host cuando el control está sobre un
   plano distinto (`tint` en `Plaque`). Si el fondo es un acento, la tinta es
   `onSel`, `onGold`, `onPrimary`, `onSecondaryContainer` o `onError`, nunca
   "blanco" fijo.
3. **Forma**: `partCorner(part)`; al pulsar se interpola `part` → `partPress`
   (p. ej. `button` → `buttonPress`) según `morph`; en estilos redondos se
   traduce por `steps`; nunca se escribe `radius` en el control.
4. **Estado**:
   - hover: `stateFill(base, ink, hovered, held, focused)` con
     `alpha.hoverFill`/`hoverInk`/`hoverPlane`; en capas (`look.layer`) la
     tinta del control se vierte al 8 % sobre el contenedor, en Lithic se
     ilumina la pinta;
   - pressed: capa más fuerte (no se suma a hover), profundiza corte y hunde
     1 px; en estilos con `ripple`, el ripple es la respuesta de pulsación;
   - focus: `FocusRing` de 2 px con `paint("focus")` (y `focusInner` si el
     estilo dibuja segundo anillo), fuera del corte, solo foco de teclado;
   - disabled: opacidad `alpha.disabled` (o tinta/relleno gris en `tone`).
5. **Icono**: siempre en la tinta del control (`Glyph { ink: ... }`), nunca un
   color de estado propio sin palabra; los SVG son monocromos; un icono no
   sustituye a la etiqueta de estado.
6. **Contenido, no chrome**: la carátula del álbum puede teñir la superficie de
   música (`artcolor`), y el espectro/arte sobre el wallpaper usan
   `Ink.legible` para corregir el rol contra lo que de verdad tienen debajo.
   El cromo alrededor sigue siendo rol puro.

### 2.2 Tabla maestra de controles

| Control | Consumo en Ryoku | Estados / matices | Mapeo recomendado en Kabuto (`Theme.*`, `StyledSurface`, `LineIcon`, `ConfigCard`) |
|---|---|---|---|
| **Botón / placa normal** | `Plaque`: `part="button"`, tiers `quiet/line/gold/tonal/danger/dangerLine/on`; `PlaqueRecipe` resuelve relleno/tinta/trazo; hover/pressed/focus/disabled según receta | normal/hover/pressed/active/focus/disabled; quieto sin borde; destructivo `jasper`; `on` para Undo | `ActionButton` / `ControlSurface` con `variant`: `primary` (`primary`/`onPrimary` o `gold`/`onGold`), `tonal` (`secondaryContainer`/`onSecondaryContainer` o `field`/`fg`), `outlined` (`outlineVariant` + `onSurfaceVariant`), `text` (`primary` o `fg2`), `danger` (`error`/`onError`), `dangerLine`, `selected` (`secondaryContainer`/`onSecondaryContainer`). Tokens: `buttonPrimaryBg/Fg`, `buttonTonalBg/Fg`, `buttonDangerBg/Fg`, `buttonQuietFg`, `buttonDisabledOpacity`, `stateHover/statePressed`, `focusRing`. Forma por `part="button"`; `itemColor` para tinta. |
| **Botón con icono / IconButton / IconPlaque** | `IconPlaque` cuadrado con `part="iconButton"`, misma tinta/tier; icono `Glyph` en `iconInk` o tinta de la placa | `quiet` sin fondo, hover lavado, pressed morfología, focus anillo | `IconButton` variante `quiet`/`tonal`/`filled`; icono `LineIcon` con tinta `onAccent`/`iconTint`/`iconTintMuted`; 44 px táctil; misma forma `part="iconButton"`. |
| **Botón dividido / FAB / acción de cabecera** | `SplitPlaque` con parte principal y segmento de menú; `Fab` con `fab`/`fabPress`; no se usa en todas las vistas | pressed/morph; foco | `SplitActionButton`/`HeaderAction` con `StyledSurface variant="primary"` + `itemColor`; evitar píldoras fijas si el perfil es `cut`. |
| **Toggle / switch** | `Toggle`: pista 40×22, `part="switchTrack"`; off `field` con trazo `vein` y knob `fg2`; on `sel` con knob `onSel`; halo opcional; knob con resorte | hover/pressed/focus; check visual si `toggleCheck>0`; disabled 0.5 | `Toggle` con tokens `switchTrackOff`, `switchTrackOffLine`, `switchKnobOff`, `switchTrackOn=primary`, `switchKnobOn=onPrimary`, `switchHalo`, `switchMove`; forma `switchTrack/switchKnob`; variante de perfil (`StyledSurface` o `ControlSurface`). No usar `Theme.chip` fijo como pista off. |
| **Segmentado / tabs** | `Segmented`: pista `segmentTrack`, segmento `segment/segmentOn`, tinta `segmentInk/segmentOnInk`; en Material conectado con píldora deslizante; tabs aparte con marca | selección deslizante, hover no seleccionado, pressed, foco, disabled | `SegmentedChoice` con `segmentTrack`, `segmentOn` (`secondaryContainer` en M3; `field` en Lithic; `fg@0.2` Adwaita; `fg@0.12` Fluent), `segmentOnInk`; `StyledSurface variant="chip"` o `ControlSurface part="segmentTrack"`; mantener `theme` tokens y opción `compact`. |
| **Slider** | `Slider`: pista `field` (o `edge` sobre `field`), relleno `sel`, asa `sel`/`onSel`; en Material pista `secondaryContainer` y activo `primary`; wake/knob/bar según `look.slider` | arrastra con valor siguiendo el dedo; hover/focus/pressed; disabled; exceso >100 % con marca/color de exceso | `QuickSlider`/`SettingSlider` con `sliderTrack`, `sliderFill=primary`, `sliderThumb/in handle`, `sliderTrackBorder=edge`, `sliderOverdrive` (token semántico, no `Qt.darker`), `focusRing`; `preventStealing` en Flickable; icono `LineIcon` (no `IconImage` de tema) con `iconTint`. |
| **Chips / filtros / pills** | `Chip`/`Filters`: 32 alto, `part="chip"`; no elegido `chip` (normalmente sin relleno) + `chipInk=fg2`; elegido `chipOn=container` + `chipOnInk=containerInk` (Material `secondaryContainer`; Fluent `sel`; Adwaita `fg@0.2`); check visual; filtros con contador | hover/pressed/focus; disabled; el elegido es una píldora con marca deslizante | `Chip`/`Pill`/`FilterChip` con variantes `quiet`, `filter`, `selected`; tokens `chipBg`, `chipSelectedBg/Fg`, `chipStroke`, `chipPressed`; `StyledSurface variant="chip"` no rellenar de `primary` salvo estilo Fluent; nunca usar `Theme.m3Primary` a pelo como estado seleccionado universal. |
| **Campos de texto / búsqueda / picker / stepper** | `TextField`/`Search`/`Picker`/`Stepper`: `FieldSurface` con `field` + `fieldStroke=vein`, foco `fieldFocus` (`fg2`/`primary` según estilo), borde de error `jasper`, etiqueta `fieldLabel`; `Search` puede ser `part="search"` con tono propio | reposo/hover/foco/error/disabled; borde y línea inferior según estilo | `Field`/`SearchField`/`DropdownChoice`/`StepperInput` con `StyledSurface`/`ControlSurface variant="field"` o `search`; usar `outline/outlineVariant`, `primary` de foco (M3), `error` para inválido; texto `LineIcon` con `iconTintMuted`; radio por `part`. |
| **Listas / filas / ajustes** | `SettingRow`/`RowPlane`/`RowList`: fila `rowPlane` (ninguno/segmentado/caja/tarjetas según `look.rows`), tinta `rowInk`, línea `rowLine=vein`, selección `rowOn=container` + `rowOnInk=containerInk`; hover `fg@hoverPlane`, pressed `pressRow`, foco anillo; reset/plegables | hover/pressed/selected/focus/disabled; fila completa clicable en toggles; el hover no borra la selección | `ListRow`/`SettingRow` con `StyledSurface variant="row"`/`rowSelected` o `ControlSurface`; tokens `rowBg`, `rowHover`, `rowPressed`, `rowSelectedBg/Fg`, `rowStroke`, `rowFocus`; migrar `ToggleRow`, `WifiNetworkMenu`, `BluetoothDeviceMenu`, `CalendarPanel` filas, `NotificationHistory` filas, listas de `AppMenu`. |
| **Tarjetas / planos / secciones** | `Slab` (`Tone.card`), planos `Tone.side/pane/card`; en Material/Adwaita/Fluent las pintas de plano cambian por estilo (`style.json`); sin borde o con `vein` según estilo | hover/pressed en tarjeta clicable; elevación por tono, no por sombra | `ConfigCard` + `StyledSurface variant="card"/"pane"/"side"/"bg"`; añadir variantes `dialog`, `menu`, `tooltip`, `snackbar`, `field`, `row`; `Theme.surfaceFor`/`surfaceItemColor`; usar `Theme.radiusCard`/`shapeFor("card")`. |
| **Popups / menús / diálogos / tooltips / snackbar** | `Popover`/`Menu`: `stone4` + `vein` + corte 8; `Menu` ítems con hover/press/focus `row` interior, check en `container`; `Dialog`: `stone4` + `vein` corte 14 + scrim; `Tooltip`: `stone4` (o `inverse` en M3/Adwaita oscuro); `Snackbar`/`Placard`: `stone4` + `vein` + acción `goldInk`/`on` | apertura/cierre con foco devuelto; pressed/hover/selected en ítems; scrim con `scrim` | `StyledSurface variant="popup"`/`menu`/`dialog`/`tooltip`; `TrayMenu`, `DockMenu`, `DropdownChoice` list, `QuickSettingsPanel.FloatingMenu`, contexto de `AppMenu`, `CalendarLinkDialog` modal; ítems con `ListRow`/`ControlSurface`; scrim `Theme.scrim`/`shadowColor` con alpha token. |
| **Barra** | barra como tira de instrumentos: superficie del perfil/rol; texto mono/kanji, espacio activo en `sel`; popouts `stone4` con filas y placas; iconos en `iconInk` | hover/pressed/active (workspace, radio, batería, perfil); foco teclado; auto-ocultado | `Bar.qml` `StyledSurface variant="bar"` para fondo (ya existe) + `barFrame` con forma por perfil (`CutRect`/Shape, no `Rectangle radius`); chips/botones como `ControlSurface`/`ActionButton` variant `quiet`/`icon`/`active`; tokens `barBg`, `barBorder`, `barItem`, `barItemActive`, `barHover`, `barPressed`, `barDisabled`; eliminar `Qt.lighter`/`rgba` de módulos (`Network`, `BluetoothIndicator`, `PowerButton`, `QuickSettingsButton`, `UpdateChip`, `Tray`, `PowerProfile`, `Workspaces`, `Clock`, `LauncherButton`, `VolumeChip`, `BatteryIndicator`). |
| **Dock** | placa cortada/redondeada con borde; apps como iconos en pozos; app abierta/enfocada marcada en acento; menú `stone4`; el dock no cambia la identidad de iconos de app, solo su estado/halo | hover/pressed/running/focused; drag; etiqueta/menú | `Dock.qml` fondo `StyledSurface variant="dock"` (ya existe) + `DockApp` estado con tokens semánticos (`dockItem`, `dockRunning`, `dockFocused`, `dockDot`, `dockHover`, `dockPressed`); `DockRecolor.js` sin `FALLBACK_THEME` hexadecimal duplicado, usando roles/estado de perfil; `DockMenu` con `StyledSurface popup` y filas `ListRow`. |
| **Notificaciones** | Ryoku tiene 4 looks por diseño (Lithic `stone4`/corte + filete + acciones placa + barra de vida; Material tarjeta M3; Adwaita banner; Fluent toast); urgencia crítica en `jasper`/`error`; acciones por tier | normal/urgente/expirada/pausada; hover; acciones | `NotificationChip` y `NotificationHistory` (y futuro toast) con `StyledSurface variant="popup"`/`card`; tokens `notificationBg`, `notificationStroke`, `notificationUrgent`, `notificationAction`; `LineIcon` para acciones de chrome; icono de app sin teñir (identidad); recortar el root plano `Rectangle radius:16 color Theme.chip` de `NotificationHistory`. |
| **Foco de teclado** | `FocusRing`: 2 px `fg2`/`focus`, 2 px fuera del corte; en filas/icon buttons el trazo va sobre el propio corte; solo foco de teclado; `focusInner` en estilos que lo piden | visible sobre hover/selección; no usar hover como foco | Añadir `FocusRing` reutilizable en `components/` (Shape/Rectangle con `part`/corte) y `focusPolicy`/`Keys` donde haya foco de teclado; tokens `focusRing`, `focusRingWidth`, `focusRingGap`, `focusRingInner`. En Kabuto hoy solo hay 3 usos de `activeFocus` (inputs de búsqueda/contraseña/nombre) y controles `MouseArea` sin foco. |
| **Iconos** | `Glyph`/icono en la tinta de la parte; Material Symbols Sharp (o cara del estilo); SVG monocromo; nunca lleva estado solo; icon-only tiene nombre accesible | tinta según control/estado; el icono de estado usa mineral + palabra | `LineIcon` con `name`/alias, `size`, `color` = `iconTint`/`iconTintMuted`/`iconTintHover`/`onAccent`/`m3Error`; `IconImage` solo como respaldo de tema y para iconos de **app** (identidad); `ConfigIcon` ya usa `Theme.iconTint`; prohibido teñir iconos con `Theme.text`/`textDim` (contrato existente). |
| **Radios, progreso, medidores, scroll** | `BladeProgress`/`BladeMeter` pista `field`, relleno `sel`; scroll `edge`/`fg3`; badges `amber`/`error`; ritmo de animación según estilo | activo/en pausa/error; reducción de movimiento | `ResourceRing`/`QuickSlider`/`Spectrum` con `track`, `fill=primary`, `excess/warning`, `scrollThumb`; `Theme.durFast/dur`; badge con `m3Error`/`amber` y texto. |
| **Calendario y Configs rápidas** | tarjetas/días/controles con planos y roles del estilo; día seleccionado `container`/`sel` según estilo; acciones con plaques | hover/pressed/selected/disabled/today; teclado | Migrar `QuickSettingsPanel`, `QuickTile`, `QuickMiniTile`, `CalendarPanel`, `SystemMonitorPanel`, `MonitorsPanel`, `KeyboardLayoutPanel`, `ShellConfigPanel`, `BarDockPanel` a `StyledSurface`/`ControlSurface` con variantes semánticas y tokens; hoy son `Rectangle` con radios literales y `Theme.chip/Hover/m3Primary`. |
| **Música** | tarjetas/canciones usan cromo de roles; la carátula puede teñir la superficie como **arte** (`artcolor`); el espectro es arte | hover/pressed/disabled en botones; seek; foco | `MusicPanel` (`controlsCard` con `StyledSurface card`/`pane`, no `radius:24` + `Qt.alpha(chip,0.72)`), `MusicWidget` (`StyledSurface chip`/`card`), `AlbumCover`/`VinylDisc`/`CassetteCover` (arte y tokens para aro/etiqueta), botones `HeroButton`/`MusicButton` como `IconButton` con estados; `Spectrum`/`Marea` usan tokens de acento y fondo sin colores fijos. |
| **Wallpaper** | panel de fondos usa chrome de roles; la capa de fondo usa `background`/`surface` del tema; los esquemas Matugen extraen la paleta | hover/selección/disabled de botones/chips; foco | `WallpaperPanel` con `ConfigCard`/`StyledSurface`/`ControlSurface` (hoy botones `Rectangle` con `Theme.chip/Hover` y `m3Primary`), `WallpaperLayer` color de fondo de tema; conectar extracción con pipeline de 17 tokens ampliado; no pintar `StyledSurface` sobre la imagen (es contenido). |

### 2.3 Tokens y variantes recomendados para Kabuto

La propuesta conserva **todo lo que ya usan los widgets** y añade capas sin
romper contratos:

#### A. Roles actuales que se mantienen

`Theme.m3Surface`, `m3SurfaceContainerLowest/Low/Container/High/Highest`,
`m3SurfaceDim`, `m3SurfaceBright`, `m3Background`, `m3OnSurface`,
`m3OnSurfaceVariant`, `m3Primary`, `m3OnPrimary`, `m3Secondary`,
`m3Tertiary`, `m3PrimaryContainer`, `m3Outline`, `m3OutlineVariant`,
`m3Error`, `m3ErrorContainer`, `m3OnErrorContainer`; alias `surface`, `text`,
`textDim`, `chip`, `chipHover`, `hairline`; `iconTint`, `iconTintMuted`,
`iconTintHover`; `lightSurface`; `radius*`; `font*`; `shadow*`; `barStyle`,
`dockStyle`, `surfaceFor`, `surfacesFor`, `surfaceItemColor`, `StyleProfiles`.

#### B. Roles M3 que faltan y conviene exponer

`m3OnSecondary`, `m3SecondaryContainer`, `m3OnSecondaryContainer`,
`m3OnTertiary`, `m3TertiaryContainer`, `m3OnTertiaryContainer`,
`m3OnPrimaryContainer`, `m3OnError`, `m3InverseSurface`,
`m3InverseOnSurface`, `m3InversePrimary`, `m3SurfaceVariant`,
`m3SurfaceTint`, `m3Shadow`, `m3Scrim`. Se pueden derivar de forma
determinista en `StyleProfiles.js` mientras no se amplíe el pipeline de
`MatugenPalette`/`colors.json`; lo ideal es ampliar el pipeline (ver §4.2).

#### C. Capa semántica nueva (nombres propuestos; alias de roles)

| Token Kabuto propuesto | Lithic (escalera) | Material | Adwaita | Fluent |
|---|---|---|---|---|
| `roleGround` / `roleStone1..4` / `roleSlab` / `roleField` | `ground/stone1..4/slab/field` | contenedores `surface*` | pares `dark|light` de planos | capas Mica |
| `roleVein` / `roleEdge` | `vein/edge` | `outlineVariant/outline` | `vein`/`edge` | `vein`/`edge` |
| `roleFg` / `roleFg2` / `roleFg3` | `fg/fg2/fg3` | `onSurface/onSurfaceVariant` (+ mezcla) | `fg/fg2/fg3` | `fg/fg2/fg3` |
| `sel` / `onSel` / `onSel2` | `sel/onSel/onSel2` | `primary/onPrimary` | `sel/onSel` | `sel/onSel` |
| `container` / `containerInk` | `container/containerInk` | `secondaryContainer/onSecondaryContainer` | `fg@0.1`/`sel@0.25` según fila | `fg@0.06`/`sel` |
| `gold` / `onGold` / `goldInk` | `gold/onGold/goldInk` | `primary/onPrimary` (+ `primaryInk` si existe) | `sel/onSel` | `sel/onSel` |
| `jade` / `lapis` / `amber` / `jasper` | fijos / hue de error | fijos + `error` | fijos | fijos + `error` |
| `scrim` | `scrim` | `scrim` con alpha del estilo | `scrim` | `scrim` |

Se puede implementar como propiedades `Theme.roleFg`, etc. o con una función
`Theme.role(name)` que devuelva el rol resuelto; los widgets deben consumir la
capa semántica, no solo `m3Primary`.

#### D. Tokens de estado y tinta de controles (nuevos)

- `stateHover`, `statePressed`, `stateFocus`, `stateDisabledAlpha` (por
  perfil, con valores tipo Ryoku: hover 0.08/0.06, press 0.10, disabled 0.38–0.5,
  foco con anillo de 2 px; adaptar a Kabuto sin perder los 44 px táctiles).
- `onAccent` (= tinta sobre `primary`/`sel`), `onDanger` (= tinta sobre
  `error`/`jasper`), `onGold`, `disabledInk`, `disabledBg`, `focusRing`,
  `focusRingInner`, `focusRingGap`, `focusRingWidth`.
- `buttonPrimaryBg/Fg`, `buttonTonalBg/Fg`, `buttonLineFg/Stroke`,
  `buttonQuietFg`, `buttonDangerBg/Fg`, `buttonDangerLineFg/Stroke`,
  `buttonOnBg/Fg`, `chipBg/Fg`, `chipSelectedBg/Fg`, `chipStroke`,
  `switchTrackOff/On`, `switchKnobOff/On`, `switchTrackOffLine`,
  `segmentTrack`, `segmentOn/Off`, `segmentInk`, `sliderTrack/Fill/Thumb`,
  `rowBg/SelectedBg/Fg/Stroke/Hover/Pressed`, `fieldBg/Stroke/Focus/Error`,
  `notificationBg/Stroke/Urgent`, `barBg/Item/Hover/Pressed/Active`,
  `dockBg/Item/Dot/Halo`.
- Todos derivados de los roles anteriores mediante `StyleProfiles.js` (funciones
  puras probables con Node), no valores hex sueltos en QML.

#### E. Forma por parte

- `Theme.shapeFor(part)` / `Theme.radiusFor(part)` / `Theme.cutFor(part)` y
  `StyleProfiles.shapeOf`/`cornerOf`. En perfiles `cut`, las partes deben
  poder dibujarse con chaflán (un `CutRect`/Shape reutilizable para controles,
  no solo para el fondo de `StyledSurface`).
- Partes mínimas: `button`, `buttonPress`, `iconButton`, `chip`,
  `chipPress`, `field`, `search`, `segmentTrack`, `segment`, `segmentOn`,
  `switchTrack`, `switchKnob`, `slider`, `row`, `card`, `pane`, `menu`,
  `dialog`, `tooltip`, `badge`, `bar`, `dock`.
- En perfiles redondos `part` se traduce a radio con `steps` (como Ryoku);
  nunca un radio fijo dentro del widget.

#### F. Variantes de `StyledSurface` / `ControlSurface`

`StyledSurface` ya tiene `bg/popup/bar/dock/rail/card/chip/pane/common` y en
el árbol actual se le añadieron `focus/primary/primaryFocus/internalbg` e
`itemColor`. Recomendación: mantenerlas por compatibilidad, pero formalizarlas
como **variantes semánticas de control** y añadir las que faltan:
`buttonPrimary`, `buttonTonal`, `buttonQuiet`, `buttonLine`, `buttonDanger`,
`chip`, `chipSelected`, `field`, `search`, `row`, `rowSelected`, `menu`,
`dialog`, `tooltip`, `snackbar`, `track`, `segmentTrack`, `segmentOn`, `badge`.
Cada variante debe exponer `kind`, `stops`, `border`, `opacity`, **
`itemColor`** y `shape/part`; el control consume `itemColor` para texto e
iconos (no lo calcula a mano con `m3OnPrimary` si el perfil cambió la tinta).
Mientras no existan todas, un `ControlSurface`/`ActionButton` puede envolver
`StyledSurface` con estado hover/pressed/focus y overlays.

#### G. Componentes recomendados (nuevos o a unificar)

- `components/ControlSurface.qml` (o extender `StyledSurface`): fondo + forma
  por parte + estado hover/pressed/focus + `itemColor`; no usa
  `QtQuick.Controls`; admite `profileId` para vistas previas.
- `components/ActionButton.qml`: variantes y tamaños (normal/compacto/táctil),
  icono `LineIcon`, texto, estados, foco, disabled, busy; base de `PillButton`,
  `PresetsPanel` botones, `WallpaperPanel` botones, `Wifi/Bluetooth` acciones,
  `QuickSettingsPanel` botones, etc.
- `components/IconButton.qml`: botón cuadrado 34/44 con `LineIcon` y tier.
- `components/Toggle.qml`, `Segmented.qml`, `Slider.qml`, `Chip.qml`,
  `Field.qml`, `ListRow.qml`, `FocusRing.qml`, `Tooltip`/`Menu`/`Dialog`
  (reutilizando `StyledSurface`).
- `ConfigCard` ya usa `StyledSurface card`; adaptar su badge y cabecera a
  tokens de perfil (`shapeFor("badge")`, `itemColor`, `ActionButton` para
  `headerAction`) sin romper `test_config_panel_design.py`.
- `LineIcon` se mantiene como icono preferido; añadir un helper de tinta
  (`Theme.iconOn(bg)` o `surfaceItemColor`) para elegir `onAccent`/`onDanger`.

---

## 3. Gaps e incoherencias en Kabuto respecto a Ryoku

### 3.1 Estado del árbol de trabajo (foto al 2026-12-23 23:24)

Cambios concurrentes ya visibles que reducen la lista de huecos:

- `theme/StyleProfiles.js`: catálogo actual de 12 perfiles (`kabuto`,
  `dotsquared`, `frutiger-aero`, `frutiger-aqua`, `gnome`, `liquid-glass`,
  `manga`, `retro`, `ryoku-lithic`, `ryoku-material`, `ryoku-adwaita`,
  `ryoku-fluent`); se absorbieron Ambxst Default/Caelestiax en `kabuto`.
  `SURFACE_VARIANTS` pasa de 9 a 13 con `focus`, `primary`, `primaryFocus` e
  `internalbg`; cada perfil define esas 4 pintas y `itemColor`.
- `theme/Theme.qml`: añade `surfaceFor`, `surfacesFor`, `surfaceItemColor` y
  `itemColor` en `StyledSurface`; `StyleProfiles.resolveSurfaces` usa
  `m3Colors` ya resueltos.
- `modules/secondmenu/PresetsPanel.qml` ya usa `StyledSurface` para filas
  (`variant: "internalbg"`) y botones (`primary`/`danger`/`quiet` según
  disponibilidad) con `surfaceItemColor("primary")`.
- `modules/secondmenu/AppearancePanel.qml` usa `surfaceItemColor("primary")`
  en las tarjetas de paleta.
- Se corrigieron colores fijos en `PowerMenu.qml` (scrim/tinta de despedida
  con tokens), `CalendarPanel.qml`/`CalendarLinkDialog.qml` (el azul Google
  es solo dato de identidad de calendario), `CassetteCover.qml`/`VinylDisc.qml`
  (colores del disco/cinta desde tokens), `ConfigIcon.qml` (tinta
  `Theme.iconTint`), `CalendarPanel` enlaces y `NotificationHistory` tintes de
  icono; barra (`Network`, `Bluetooth`, `PowerButton`, `QuickSettingsButton`,
  `UpdateChip`, `Tray`, `Workspaces`, `PowerProfile`, `ActiveWindow`,
  `BatteryIndicator`) redujo varios `Qt.lighter` de hover a combinaciones
  `Theme.chip/chipHover` y tokens.

Lo que sigue abierto (y es el núcleo de este documento):

- **La paleta de 17 tokens** y la falta de roles M3/roles semánticos.
- **La forma `cut` solo afecta al fondo de `StyledSurface`**, no a controles
  ni a la mayoría de tarjetas/panel.
- **Casi ningún control usa todavía las nuevas variantes** `focus`/`primary`/
  `primaryFocus`/`internalbg`; la mayoría siguen siendo `Rectangle` con
  `Theme.chip`, `Theme.chipHover`, `Theme.m3Primary`, radios literales y sin
  estados `pressed`/`focus`/`disabled` unificados.
- **Los perfiles con paleta fija ignoran la paleta seleccionada** y
  `applyProfile()` puede cambiar `ThemeStyle.style` a la paleta recomendada.
- **No hay preset de solo color** separado de una escena/forma, ni capa de
  contraste/tinte/claro-oscuro independiente.
- **Faltan estados de foco de teclado y de pulsación** en la mayoría de
  controles; el deshabilitado se hace con opacidades sueltas.

### 3.2 Pipeline de color, roles y perfiles

1. **Solo 17 tokens M3 en todo el pipeline.**
   - `theme/Theme.qml:29-47` (`basePalette`) tiene 17 claves;
     `theme/MatugenPalette.qml:15-31` y `:47-66` (fallback) también;
     `integration/theme/required-tokens.txt` y
     `integration/theme/quickshell-matugen.json` fijan 17;
     `scripts/wallpaper.py` (`STYLES`, `PALETTE_KEYS` al inicio) extrae/calcula
     esas 17; `tests/test_app_theme.py` y `tests/test_theme_install_contract.py`
     fuerzan el contrato de 17 tokens para `caparazon-wm app-theme`.
   - Faltan `onSecondary`, `onTertiary`, `secondaryContainer`,
     `onSecondaryContainer`, `tertiaryContainer`, `onTertiaryContainer`,
     `onPrimaryContainer`, `onError`, `inverseSurface`, `inverseOnSurface`,
     `inversePrimary`, `surfaceVariant`, `surfaceTint`, `background` propio,
     `surfaceDim/Bright` de Matugen y roles `*Fixed`. Por eso
     `StyleProfiles.resolvePalette()` (`theme/StyleProfiles.js:1382-1479`)
     inventa contenedores y roles extra con mezclas `mixHexColors()` y
     alias (`ROLE_ALIASES`, líneas 70-98): no es Material 3 real y no pasa
     los pares de contraste de Ryoku/M3. Además `primaryContainer` derivado
     ignora el `primaryContainer` real de Matugen aunque Matugen lo emita.

2. **`Theme.qml` no expone los roles completos ni la capa semántica.**
   - `theme/Theme.qml:50-70` declara solo 21 propiedades `m3*`; no hay
     `m3SecondaryContainer`, `m3TertiaryContainer`, `m3OnSecondary`,
     `m3OnTertiary`, `m3OnPrimaryContainer`, `m3InverseSurface`,
     `m3OnError`, etc. `m3OnSurface` lee `m3Colors.fgSurface` (no
     `onSurface`), `m3OnPrimary` lee `fgPrimary`; los alias de color de los
     perfiles fijos que sí existen en `m3Colors` (`onSurface`, `onPrimary`,
     `onErrorContainer`, `primaryContainer`, `secondaryContainer`,
     `tertiaryContainer`) no se usan en todos los casos.
   - Solo hay alias `surface`, `text`, `textDim`, `chip`, `chipHover`,
     `hairline` (`Theme.qml:72-78`), todos derivados de M3. No hay
     `fg/fg2/fg3`, `vein/edge`, `field`, `sel/onSel`, `container/containerInk`,
     `gold/onGold/goldInk`, `jade/lapis/amber/jasper` accesibles como tokens
     (aunque `LITHIC_COLORS`/`ADWAITA_COLORS`/`FLUENT_COLORS` en
     `StyleProfiles.js:283-410` ya contienen `gold`, `jade`, `lapis`, `amber`,
     `jasper`, `vein`, `paper`, `ink`). `Theme.glowColor` es siempre
     `m3Primary` (`Theme.qml:162`) y `glowOpacity/glowBlur/glowMax/glowPad`
     están definidos pero prácticamente no se consumen.
   - No hay tokens de estado: `stateHover/Pressed/Focus/Disabled`,
     `onAccent`, `onDanger`, `disabledOpacity`, `focusColor`. Los widgets
     repiten `Theme.chipHover` para hover, `Theme.m3Primary` para activo y
     opacidades literales para deshabilitado.

3. **Perfiles con colores fijos frente a fuente de paleta.**
   - `StyleProfiles.js` tiene perfiles con `colors` fijos
     (`frutiger-aero`: `AERO_COLORS` línea 106; `frutiger-aqua`: `AQUA_COLORS`
     línea 139; `gnome`: `GNOME_COLORS` línea 174; `manga`: `MANGA_COLORS`
     línea 209; `retro`: `RETRO_COLORS` línea 244; `ryoku-lithic`:
     `LITHIC_COLORS` línea 283; `ryoku-adwaita`: `ADWAITA_COLORS` línea 333;
     `ryoku-fluent`: `FLUENT_COLORS` línea 375; también `ryoku-lithic`,
     `ryoku-adwaita`, `ryoku-fluent` en las líneas 929/1027/1068) y otros con
     `colors: null` (dinámicos). `resolvePalette()` (`StyleProfiles.js:1382`)
     mezcla `basePalette` con `overrides`; si hay `colors` fijos, la paleta
     seleccionada/extraída del wallpaper se ignora por completo. `AppearancePanel`
     lo avisa en el texto de la línea 364-371 ("Los estilos con paleta propia
     ... conservan sus colores"), pero contradice la independencia
     estilo/fuente de Ryoku: un perfil de forma no debería bloquear el esquema
     de color; a lo sumo, un perfil "paquete escena" puede recomendar una
     paleta.
   - `ryoku-lithic`, `ryoku-adwaita` y `ryoku-fluent` son paletas fijas de un
     solo modo (p. ej. `ryoku-lithic` usa una tabla clara `#F6F0E1/...`;
     Ryoku Lithic por defecto es firma oscura y tiene variantes dark/light/
     high). No hay `contrast` (`standard/high`) ni `tint` (`off/low/medium`),
     ni cambio de fuente de color independiente de `style`.
   - `ThemeStyle.applyProfile()` (`theme/ThemeStyle.qml:119-136`) hace que
     elegir un perfil con `palette` recomendada (`dotsquared`→`material`,
     `frutiger-aero`→`perla`, `gnome`/`liquid-glass`→`oled`) llame a
     `root.setStyle(nextStyle)`; así cambiar la forma puede cambiar la paleta.
     `AppearancePanel` (`modules/secondmenu/AppearancePanel.qml`) ya separa
     pestañas Estilo/Paleta, pero esta llamada anula la independencia en la
     práctica; `tests/test_shell_style.py` tiene un contrato
     (`test_applying_a_profile_may_update_the_palette_style`) que fija ese
     comportamiento actual y habría que actualizarlo de forma deliberada si se
     separa.

4. **Persistencia y presets.**
   - `style.json` solo guarda `style`, `auto`, `profile`, `paletteSource`
     (`ThemeStyle.qml:34-52, 212-218`). No hay `contrast`, `tint`, modo
     claro/oscuro/automático/sol, `palette` con nombre (esquema fijo) ni una
     fuente de color distinta de `accent`/`wallpaper`.
   - `scripts/presets.py` y `PresetsPanel.qml` ya tienen
     `keepProfile`/`--keep-profile` (conserva `profile` y aplica
     style/paletteSource/bar/dock/sound/quick). Está bien encaminado, pero un
     preset sigue siendo una escena completa: no existe "aplicar solo
     colores" (sin tocar barra/dock/sonido) ni "aplicar solo paleta" separado
     de la forma; y si se aplica sin `keepProfile`, el preset impone el
     `profile` de su `style.json` aunque el usuario solo quisiera color.
   - `assets/presets/{kabuto,kumo,sumi,washi}/style.json` mezclan
     `style`+`profile`; los estilos con paleta fija ni siquiera tienen un
     archivo de paleta propio que se pueda reutilizar sin el perfil.
   - `ThemeStyle.save()` escribe con `Process`/`bash` atómico; bien. En
     cambio `modules/music/MusicSettings.qml` sigue usando
     `file.writeAdapter()` directo (existente, fuera de tema, pero a tener en
     cuenta si se amplía el patrón de presets/ajustes).

5. **Variantes de control de `StyledSurface` añadidas, pero sin sistema de
   roles/estados.**
   - `SURFACE_VARIANTS` (`StyleProfiles.js:35-43`) incluye ahora
     `focus`, `primary`, `primaryFocus`, `internalbg`; cada perfil las define
     a mano (p. ej. `kabuto`: `solid("primary",...)` líneas 518-521;
     `frutiger-aero`: radiales con `blueContainer`/`surfaceContainerLowest`
     líneas 629-638; `liquid-glass`: radiales con alfa líneas 802-809;
     `ryoku-lithic`: `solid` con borde 1 líneas 962-965; `ryoku-material`:
     `linear`/`solid` líneas 1013-1018; `ryoku-adwaita`: `solid` líneas
     1056-1059; `ryoku-fluent`: `linear`/`solid` líneas 1105-1110).
   - `StyledSurface.qml` solo pinta el fondo/Canvas
     (`components/StyledSurface.qml:42-55, 143-148, 178-344`); `color` sigue
     siendo una sustitución sólida (`:49-50, 207-209`), `showBorder` y el
     borde salen de `surface.border` (`:327-343`), y `itemColor` (`:88-91`)
     solo está disponible como propiedad; no gestiona hover/pressed/focus ni
     tinta de hijos.
   - `PresetsPanel.qml` usa `internalbg`/`primary` y
     `Theme.surfaceItemColor("primary")` (`:460-620`), `AppearancePanel` usa
     `surfaceItemColor` (`:270, 317`). Es el inicio correcto, pero el resto de
     controles no lo usa; además los nombres `internalbg`/`primaryFocus` son
     heredados de Ambxst y no expresan estados/variantes semánticas como
     `buttonTonal`/`chipSelected`/`rowSelected`/`danger`/`field`.

### 3.3 Forma de los perfiles frente a controles

1. **El corte a 45° solo existe en el fondo de `StyledSurface`.**
   - `Theme.qml:17-22` expone `corners/chamfer/cutCorners`, pero solo
     `StyledSurface.qml:73-78, 139-148, 334-340` lo usa para dibujar el
     Canvas. No hay `CutRect`/`Shape` reutilizable para botones, chips,
     toggles, sliders, filas, tarjetas internas, etc.
   - En `ryoku-lithic` (`corners: "cut"`, `chamfer: 8`) las superficies
     grandes de `StyledSurface` se recortan, pero:
     - `SecondMenu.qml:252-256` recorta el fondo ambiental con
       `ClippingRectangle { radius: root.cardRadius }` y el borde de la
       tarjeta (`:378-388`) es un `Rectangle` redondeado; el corte de 8 px no
       se aplica a los hijos;
     - `AppMenu.qml:1679-1690` también usa `cardRadius`
       (`Theme.roundness === 0 ? 0 : Theme.roundness + 8`) y `StyledSurface`
       para el fondo; los controles internos (searchBox, modeTabsBox, chips,
       ítems) siguen siendo radios fijos;
     - `Bar.qml:805-814` dibuja `barFrame` con `Rectangle { radius: bar.barRadius }`;
     - `Dock.qml:730-740` deja que `StyledSurface` corte el fondo, pero
       `DockMenu`/`MusicWidget`/`DockApp` tienen radios literales;
     - `QuickSettingsPanel.qml`, `CalendarPanel.qml`, `MusicPanel.qml`,
       `NotificationHistory.qml`, `WifiNetworkMenu.qml`,
       `BluetoothDeviceMenu.qml`, `SystemMonitorPanel.qml`,
       `MonitorsPanel.qml`, `BarDockPanel.qml`, `ShellConfigPanel.qml`,
       `PresetsPanel.qml`, `WallpaperPanel.qml` usan `Rectangle` con
       `radius:` literal o `Theme.radius` (`Theme.radius` es un número global,
       no por parte).
   - **Conteo actual**: 165 declaraciones `radius: <número>` en `modules/` y
     `components/` (sin contar `Theme.radius*`/`height/2`). Ejemplos:
     `ConfigCard.qml:69` (badge 11), `SettingSwitch.qml:28/88`,
     `CompactToggle.qml:24/54/67`, `ToggleRow.qml:22/65/78`,
     `SegmentedChoice.qml:42`, `PositionPicker.qml:58`,
     `ScalePicker.qml:68/76/85`, `SettingSlider.qml:65/111/127`,
     `DropdownChoice.qml:115/206/245/313/345`, `QuickSettingsPanel.qml:1445`
     (retrato de perfil 28), `:1391` (menú flotante `Theme.radius + 4`),
     `MusicPanel.qml:1038` (`radius: 24`), `NotificationHistory.qml:106`
     (root 16), `PresetsPanel.qml:343/398/487/570/620`,
     `HoverChip.qml:11` (9), `AppTile.qml:82` (16), `AppMenu.qml:1963`
     (19)…, `DockMenu.qml:265` (8), `MusicWidget.qml:224` (12),
     `AlbumCover.qml:34` (14), `Clock.qml:694/825/859/912/1036`,
     `ResourceRing.qml:210` (16), `QuickTile.qml`/`QuickMiniTile.qml`
     usan `Theme.radius` pero no variante de parte.
   - **Resultado**: un preset con forma `cut` (Lithic) solo cambia los
     contenedores que usan `StyledSurface`; el resto del shell continúa
     redondeado. A la inversa, un perfil `roundness: 0` (dotsquared/retro)
     deja muchos controles con radios literales 8–19. Esto es exactamente lo
     que Ryoku evita con `CutRect { part: ... }` y `style.json.corner`.
2. **No hay forma por parte ni tokens de tamaño de control por estilo.**
   - `Theme.radius*` (`Theme.qml:184-189`) derivan de un único `roundness`
     global; no hay `corner.button`, `corner.card`, `corner.dialog`, etc. Un
     perfil con `roundness: 8` (Fluent) no puede tener controles 4 y flotantes
     8; `ryoku-adwaita` (12) no puede tener ventana 15/tarjeta 12/control
     9/interior 6; `ryoku-material` usa `24` global en todo.
3. **Superficies de perfil con textura/transparencia no llegan a los
   controles.**
   - Los perfiles con `linear`/`radial`/`halftone` u `opacity < 1`
     (liquid-glass, frutiger-aero/aqua, dotsquared, manga, retro,
     ryoku-material/fluent, etc.) solo se ven en `StyledSurface` de barra,
     dock, menús, rail, `ConfigCard`, popup; los botones/chips/tarjetas de
     Configs rápidas, música, calendario, notificaciones, wallpaper, etc.
     son `Theme.chip`/`Theme.chipHover` planos (y a veces con `Qt.alpha`).
   - Kabuto mantiene la regla de superficies opacas en la mayoría de widgets,
     pero los perfiles ya incluyen opacidades < 1 (p. ej. liquid-glass
     0.2–0.4, frutiger-aero 0.7–0.8); hay que decidir si los controles heredan
     la textura del perfil (`StyledSurface`) o si el perfil declara
     explícitamente una superficie de control opaca/derivada. `Theme.surfaces`
     solo se resuelve para las variantes de `SURFACE_VARIANTS`; no hay
     variantes para `button`, `chipOn`, `field`, `row`, `menuItem`, etc.
4. **Cambio de perfil y forma en presets.**
   - `PresetsPanel` (`keepProfile`, activo por defecto) ya conserva `profile`
     al aplicar una escena; `scripts/presets.py` devuelve `keptProfile` y
     `themeStyle/ThemeStyle` no cambia el perfil. Es la base correcta para
     "no cambiar la forma". Pero un preset guarda también barra/dock/sonido
     (sí cambia la disposición aunque conserve la forma) y no hay opción de
     aplicar solo paleta; `StyleProfilesPanel` al pulsar un perfil llama
     `ThemeStyle.applyProfile()` y puede cambiar `style` (paleta).
   - Al elegir una paleta en `AppearancePanel`, se conserva el perfil
     (`test_choosing_a_palette_keeps_the_visual_profile`), bien; pero los
     perfiles con `colors` fijos no cambian de color al elegir otra paleta.

### 3.4 Controles, botones y estados

#### A. Faltan estados unificados y foco de teclado

- En todo el repo hay **252** `MouseArea`/`HoverHandler` y solo **3** usos
  de `activeFocus`/`visualFocus` (inputs de búsqueda/contraseña/nombre:
  `AppMenu.qml:1942`, `WifiNetworkMenu.qml:283`,
  `PresetsPanel.qml:346`). No existe un `FocusRing` reutilizable ni
  `focusPolicy` en los botones hechos con `MouseArea`/`Rectangle`. Por tanto
  no hay foco de teclado visible en la mayoría de controles (Ryoku lo exige
  en botones, filas, campos, segmentos, sliders, toggles, pestañas).
- Casi ningún control tiene estado `pressed`: hay hover (`HoverHandler`),
  selección/activo (`active`, `selected`, `current`) y `MouseArea.onClicked`,
  pero no una respuesta visual de pulsación (cambio de corte, hundimiento,
  ripple o capa más fuerte). Excepciones puntuales como `AppTile`/`DockApp`
  usan escala/tilt de hover, no una receta de pulsación temática.
- Deshabilitado se resuelve con opacidades literales distintas por archivo:
  `SettingSwitch.qml:30`, `CompactToggle.qml:26`, `ToggleRow.qml:18`,
  `SettingSlider.qml:42`, `SegmentedChoice.qml:43` (0.35),
  `PositionPicker.qml:59` (0.35), `DropdownChoice.qml:29` (0.55),
  `QuickSlider.qml:102` (0.5), `QuickTile.qml:68` (0.5),
  `QuickMiniTile.qml:52` (0.5), `PillButton.qml:21` (0.45),
  `PresetsPanel.qml:567/611` (0.65), `MonitorsPanel.qml:423`,
  `MusicPanel.qml:410/418`, `WifiNetworkMenu.qml`, etc. Ryoku usa un
  `alpha.disabled` por estilo (0.38 Material/0.4 Fluent/0.5 Lithic/Adwaita)
  o tinta/relleno gris (`tone`), y además lo separa de "error".
- Los colores de estado se derivan con `Qt.lighter`/`Qt.darker`/`Qt.rgba` en
  varios puntos que aún quedan:
  - `modules/secondmenu/QuickSlider.qml:211` (`Qt.darker(Theme.m3Primary, 1.6)` para exceso),
  - `modules/secondmenu/QuickSettingsPanel.qml:1483` y `:1897`
    (`Qt.rgba(Theme.surface...)`, `Qt.rgba(Theme.m3OnSurface...)`),
  - `modules/secondmenu/MonitorsPanel.qml:217`
    (`Qt.darker(Theme.chip, 1.45)`),
  - `modules/secondmenu/ShellConfigPanel.qml:368`
    (`Qt.lighter(Theme.m3Primary, 1.08)`),
  - `modules/secondmenu/PresetsPanel.qml:402/573` (hover de botones),
  - `modules/bar/UpdateChip.qml:50`,
    `modules/bar/Network.qml:71`,
    `modules/bar/BluetoothIndicator.qml:44`,
    `modules/bar/Tray.qml:207`,
    `modules/bar/PowerProfile.qml:31/130` (`Qt.rgba` de mezcla y
    `Qt.lighter` hover), `modules/bar/LauncherButton.qml:23`,
    `modules/bar/VolumeChip.qml:35` (`Qt.darker` de exceso),
  - `modules/music/CassetteCover.qml:145` (`Qt.rgba` de muestreo de arte;
    arte/contenido, no chrome).
  - También hay alfas escritos a pelo para halos/bordes/glows
    (`Workspaces.qml:93-101` `Qt.alpha(Theme.glowColor, 0.55/0.18/0)`,
    `Tray.qml:100/209-210` `Qt.alpha(m3Primary, 0.16/0.22)`,
    `Clock.qml:385` `Qt.alpha(m3Primary, 0.16)`,
    `QuickSettingsPanel.qml:1722/2011/2341` `Qt.alpha(Theme.chip, 0.86)`
    y `:2337-2338` `Qt.alpha(Theme.m3ErrorContainer, 0.96/0.88)`,
    `MusicPanel.qml:1041` `Qt.alpha(Theme.chip, 0.72)`,
    `SecondMenu.qml:302-373` gradientes con `Qt.alpha(Theme.surface,
    Theme.lightSurface ? ...)`). Deben ser tokens de estado/velo/rol, no
    valores sueltos.

#### B. Botones y controles que no reaccionan al perfil/color/preset

- **Todos los controles de Configs** son `Rectangle` con `Theme.chip`/
  `Theme.chipHover`/`Theme.m3Primary`/`Theme.m3OnPrimary`, sin variante de
  perfil ni forma por parte:
  - `SettingSwitch.qml`: fondo `chipHover` (`:29`), pista `value ? m3Primary
    : chip` (`:89`), knob `m3OnPrimary/textDim` (`:103`), radio fijo 11/8 y
    pista `height/2`. Usa el `m3Primary` como "encendido" en todos los
    perfiles; en Material/Ryoku el switch on es `primary` pero el off debería
    ser `field` + borde `vein/outline` y el knob `onPrimary`/`fg2`; en
    Adwaita/Fluent hay recetas propias.
  - `CompactToggle.qml`: radio 12/10/6; `chip`/`chipHover`; `m3Primary`
    (`:55`); knob `m3OnPrimary`/`textDim` (`:70`).
  - `ToggleRow.qml`: radio 14; `chip`; pista `m3Primary`/`chipHover`
    (`:66`); knob (`:81`); no `Field`/`styled` ni pressed/focus.
  - `SegmentedChoice.qml`: radio 9/12; elegido `m3Primary` con tinta
    `m3OnPrimary` (`:47-60`); no elegido `chipHover`; opacidad deshabilitado
    0.35. Ryoku/Material usan `secondaryContainer` o `field` para el
    segmento elegido y un track con estilo de perfil (no siempre acento
    sólido).
  - `PositionPicker.qml`: radio 10; `m3Primary` (`:60`) / `chip`; texto
    `m3OnPrimary`/`text` (`:69`); mismo problema que segmentado.
  - `ScalePicker.qml`: pista `chipHover` (`:69`), activo `m3Primary`
    (`:77/88`), pulgar `m3OnPrimary` con borde `m3Primary` (`:86-88`);
    radios 3 y 9; no pressed/focus.
  - `DropdownChoice.qml`: botón `chipHover` (`:116`) con borde
    `m3Primary` al abrir (`:118`); lista `chip` con borde `m3Outline`
    (`:207-209`); ítem actual `m3Primary` + `m3OnPrimary` (`:247-278`);
    radios fijos 8/10/4/3/7/9/6; usa `Rectangle` con `clip` en vez de
    `StyledSurface`/popup con forma de perfil.
  - `SettingSlider.qml`: fondo `chipHover` (`:66`), pista
    `m3OutlineVariant` (`:113`), relleno/asa `m3Primary` (`:121/131`),
    borde del asa `Theme.chip` (`:133`); radios 10/3/7. Sin estados
    pressed/focus/disabled themable.
  - `QuickSlider.qml`: tarjeta `Theme.chip` (`:100`), radio `Theme.radius`
    (`:99`), opacidad 0.5 (`:102`), exceso `Qt.darker` (`:211`), icono con
    `IconImage` (`:108-120`, no `LineIcon`), asa con borde `Theme.surface`
    (`:229`). No usa `StyledSurface` (`card`/`chip`) ni variante de perfil.
  - `QuickTile.qml` / `QuickMiniTile.qml`: activo `m3Primary` con tinta
    `m3OnPrimary` (`QuickTile:63-68`, `QuickMiniTile:49-52`), inactivo
    `chip`/`chipHover`, radio `Theme.radius`; no `StyledSurface`/variante de
    botón, no pressed/focus; iconos con `IconImage`.
  - `ConfigCard.qml`: fondo `StyledSurface card` (`:40-45`) correcto, pero
    badge `radius: 11` fijo (`:69`) y `m3Primary`/`m3OnPrimary` (`:70, 78,
    85`), sin `shapeFor`/`surfaceItemColor`; `headerAction` no tiene wrapper
    de perfil.
- **AppMenu**:
  - `PillButton.qml` (usado en detalle de app): dos `Rectangle` con radio
    `height/2` (`:25/31`), primario `m3Primary`/`m3OnPrimary` y secundario
    `chip`/`chipHover`; hover solo opacidad; sin pressed/focus/disabled salvo
    `opacity: 0.45` (`:21`); sin `StyledSurface`/forma de perfil.
  - `RailButton.qml`: radio 11 fijo (`:31/42`), selección `m3Primary`
    (`:32`), hover `chipHover`; el icono/glifo se tiñe siempre con
    `iconTintMuted`/`iconTintHover` (`:68-96`), **no** con tinta sobre acento
    cuando `selected`. El test `tests/test_category_rail_contrast.py` fija
    actualmente ese comportamiento ("el icono seleccionado se queda en su gris
    de siempre" y la píldora sigue siendo `Theme.m3Primary`), así que es un
    contrato deliberado a revisar: en Ryoku, la fila seleccionada usa
    `containerInk`/`onSel` sobre `container`/`sel` para garantizar contraste,
    y `sel` se usa para marcar lugar, no para rellenar la fila entera.
  - `AppTile.qml`: hover `chipHover` con radio 16 (`:82-86`), texto
    `textDim`→`text` (`:129`), `opacity: 0.45` para ocultas; no perfil ni
    pressed/focus; el icono de app es identidad (correcto que no se tiña).
  - `AppMenu.qml`: usa `StyledSurface` para `cardSurface`, `rail`,
    `searchBox` (`:1740`, `variant:"chip"`) y `modeTabsBox` (`:2024`) —bien—,
    pero el menú contextual de app (`:3353-3356`) es un `Rectangle` con
    `radius: Theme.radius + 4`, `color: Theme.chip`, borde `m3Outline`, no
    `StyledSurface popup`; los `Rectangle` de modo/vista/selector de ámbito
    tienen radios 19/13/18/12/14/6/5 etc. (`:1883, 1923, 1963, 2044, 2144,
    2435, 2498, 2598, 2710, 2821, 2893, 2954, 3099, 3192, 3255, 3397`); los
    botones de modo usan `m3Primary`/`m3OnPrimary` y `chipHover` solo.
- **Barra**:
  - `Bar.qml`: `StyledSurface bar` (`:790-796`) solo pinta el fondo (lo dibuja
    el `MultiEffect`); `barFrame` (`:805-814`) es `Rectangle` redondeado;
    `EditDoneButton` (`:539-571`) usa radio píldora/`height/2`, hover
    `chipHover` + tinta `m3OnSurface`, normal `m3Primary` + `m3OnPrimary`,
    borde `m3Outline`, sin `StyledSurface`/estado pressed; el botón de
    arrastre/edición de módulos (`:1259` radius 14) es `Rectangle` fuera de
    perfil.
  - Módulos de barra: usan `HoverChip` (radio 9 fijo,
    `components/HoverChip.qml:11`; hover `chipHover`), círculos de 26×26 con
    `radius: width/2`, y combinaciones `Theme.chip/chipHover/m3Primary/
    m3OnPrimary`. `PowerButton.qml`/`QuickSettingsButton.qml`
    desactivan el fondo de `HoverChip` y dibujan su propio círculo; todos
    ignoran la forma del perfil (`cut`/radio por parte) y no tienen
    pressed/focus. Quedan `Qt.lighter(m3Primary, 1.08)` en
    `Network.qml:71`, `BluetoothIndicator.qml:44`, `UpdateChip.qml:50`,
    `Tray.qml:207`; `PowerProfile.qml:31/130` mezcla `Qt.rgba` y
    `Qt.lighter`; `LauncherButton.qml:23` `Qt.lighter(chipHover,1.45)`;
    `VolumeChip.qml:35` `Qt.darker(m3Primary,1.6)` para exceso y radio 13;
    `Clock.qml:385` `Qt.alpha(m3Primary,0.16)` y popups `radius: 16`
    (`:825/1036`); `Tray.qml:100/209` alfa de acento; `BatteryIndicator.qml`
    usa `m3Error` y círculos (bien en color, pero sin perfil/estados
    pressed/focus).
- **Dock**:
  - `Dock.qml:730-740` usa `StyledSurface dock` para el fondo (bien), pero
    `DockApp.qml` no tiene superficie de perfil ni tokens de estado de dock:
    `dotColor` (`:86-88`) es `m3Primary`/`textDim`, el contador de instancias
    (`:274-282`) es `m3Primary`/`m3Surface`, el icono se recolorea con
    `DockRecolor.js` cuyos perfiles de estado (`PROFILES`, líneas 70+),
    `FALLBACK_THEME` (`:128`), `NEUTRAL_COLOR` (`:50`) y estados usan
    `surface`/`primary`/`onSurface` y valores hash/hex internos; `DockApp`
    pasa `surface: Theme.surface` (`:68`) y no el `itemColor`/superficie del
    perfil. `DockMenu.qml:229-266` sí usa `StyledSurface popup`, pero las
    filas tienen `radius: 8` (`:265`) y hover `chipHover` (`:266`) sin
    variante de fila/estado. `MusicWidget.qml:224-225` tarjeta `radius: 12`
    + `Theme.chip`; `MusicButton.qml:23` `radius: 7`.
- **SecondMenu / Configs / Música**:
  - `SecondMenu.qml`: `cardSurface` y `rail` usan `StyledSurface` (bien);
    `cardFx`/`AppMenu` hardcodean sombra `shadowOpacity: 0.38`/`shadowBlur:
    0.5`/offset 16 en lugar de `Theme.shadow*` (`SecondMenu.qml:228-234`,
    `AppMenu.qml:1665-1674`), lo que ignora los perfiles con sombra dura o
    sin sombra; `cardRadius` (`:80-81`) y el borde/recorte ambiental
    (`:252-388`) no respetan el corte a 45°; los gradientes de música usan
    `Qt.alpha(Theme.surface, ...)` con porcentajes por modo claro/oscuro
    (`:302-373`).
  - `MusicPanel.qml`: `controlsCard` `radius: 24` y
    `Qt.alpha(Theme.chip, 0.72)` (`:1036-1041`) —tarjeta translúcida fuera
    de `StyledSurface` y con radio fijo—; `HeroButton` (`:392-430`) círculos
    con `radius: width/2`, `m3Primary`/`m3OnPrimary`, hover `chipHover`,
    opacidad 0.35/0.45; radio 2/1 en pistas (`:506, 1160, 1363, 1372`);
    `AlbumCover.qml:34-35` `radius: 14`, `m3SurfaceContainerLow`;
    `MusicWidget.qml` y `VinylDisc`/`CassetteCover` ya usan tokens para
    disco/cinta, pero el arte sigue teniendo colores derivados de la carátula
    (aceptable como contenido); `Spectrum.qml` mezcla `m3Primary`/`m3Tertiary`
    y alfas (`:418, 435, 470-583`), sin token de arte/visualizador.
  - `QuickSettingsPanel.qml`: casi todo son `Rectangle` con `Theme.chip/
    chipHover/m3Primary/m3OnPrimary`; `HeroMediaButton` (`:1311-1355`)
    círculo con opacidad 0.35 y `IconImage`; `FloatingMenu`
    (`:1359-1395`) `Rectangle` con `radius: Theme.radius + 4`,
    `color: Theme.chip`, borde `m3Outline`; `Qt.rgba(Theme.surface...:1483)`
    y `Qt.alpha(Theme.chip, 0.86)` en tarjetas (`:1722, 2011, 2341`);
    `Qt.alpha(Theme.m3ErrorContainer, 0.96/0.88)` (`:2337-2338`); radios
    literales 28/28/3/9/2.5/11/15/…; no `StyledSurface` salvo lo que haya
    dentro de componentes externos.
  - `CalendarPanel.qml`: tarjetas raíz `radius: Theme.radius` + `Theme.chip`
    (`:183-188, 743-746`, etc.), fechas `radius: 10` (`:433`), botones vista
    `radius: 12` (`:690`), selección con `m3Primary`/`m3OnPrimary`
    (`:434-468`), `Qt.alpha(chipHover, 0.55/0.7)`; `NotificationHistory.qml`
    raíz `Rectangle radius:16 color Theme.chip` (`:106-107`), botones
    `radius: 11/12` (`:143, 181, 250, 308, 387, 430, 508, 527`), acciones
    con `chipHover`/`m3Primary`; ya no usa `Theme.textDim` para tintar iconos
    (`:159-160` corregido), pero no usa `StyledSurface`/perfil.
  - `WifiNetworkMenu.qml`/`BluetoothDeviceMenu.qml`/`AudioDeviceMenu.qml`:
    filas/acciones con `radius: 10/11/12`, `chrome` `Theme.chip/
    chipHover`, botones destructivos `m3ErrorContainer` y sin
    `StyledSurface`/estado pressed/focus; `ShellConfigPanel.qml`,
    `BarDockPanel.qml`, `MonitorsPanel.qml`, `KeyboardLayoutPanel.qml`,
    `SystemMonitorPanel.qml`, `NiriConfigsPanel.qml`: tarjetas/controles con
    radios literales y `Theme.chip/Hover`, sin variantes de perfil.
  - `WallpaperPanel.qml`: botones `Rectangle` con `radius: Theme.radius`,
    `Theme.chip`/`chipHover` y activos `m3Primary`/`m3OnPrimary`
    (`:210, 244, 384, 475, 598-618` y anteriores); el `ConfigCard` que
    envuelve sí usa `StyledSurface`. `WallpaperLayer.qml:40` pinta el fondo
    con `Theme.m3Background` (correcto que siga al tema, es contenido/fondo).
- **Foco/disabled**: no hay anillo de foco en ninguno de estos controles
  (`MouseArea` sin `focusPolicy`, sin `Keys.onPressed` salvo `StepperInput` y
  búsquedas/listas de `AppMenu`). Los `Rectangle` de foco de `AppMenu`
  (`:1935-1938`) y `PresetsPanel` (`:346`) solo reaccionan a `activeFocus` de
  un `TextInput`, no son un anillo de foco reutilizable para botones.

### 3.5 Iconos

- El contrato de tinte está mayormente cumplido: `LineIcon` pinta con
  `MultiEffect` (`modules/icons/LineIcon.qml:39-44`) y los widgets usan
  `iconTint`, `iconTintMuted`, `iconTintHover`, `m3OnPrimary` o `m3Error`
  (`tests/test_icon_tint.py`). `ConfigIcon.qml:19` ya usa
  `Theme.iconTint`; `NotificationHistory` ya usa tokens de icono; los iconos
  de app en `AppTile`/`DockApp`/`AppMenu` conservan color original (correcto
  para identidad).
- Huecos restantes:
  - `RailButton.qml:68-96`: el icono/glifo no cambia a tinta sobre acento
    cuando `selected`; el contrato actual `tests/test_category_rail_contrast.py`
    lo fija. Debe pasar a `onAccent`/`onSel` o a un `containerInk` si se
    cambia la píldora a `container`; si se mantiene el test, documentar que
    es una decisión de contraste heredada y no el patrón de Ryoku.
  - Varios iconos de chrome se resuelven con `IconResolver` + `IconImage`
    en lugar de `LineIcon` (p. ej. `QuickSlider.qml:108-151`,
    `QuickSettingsPanel.qml` iconos de tiles/acciones, `ResourceRing.qml:98-110`,
    `SystemMonitorPanel`, `Tray` ítems de app): para iconos de **app** está
    bien; para cromo propio conviene preferir `LineIcon` y dejar
    `IconImage` como respaldo (`visible: !lineIcon.available`), como ya hacen
    `PowerButton`, `VolumeChip`, `PowerMenu`, `ConfigIcon`, etc.
  - Algunos iconos de estado se tiñen con `m3Primary`/`m3Error` directamente en
    lugar de tokens semánticos (`iconTint`, `iconOnAccent`, `m3Error`); al
    añadir minerales/estados (jade/lapis/amber) conviene un
    `Theme.iconOn(bg)`/`stateColor` para no elegir tinta a mano en cada
    archivo.
  - No hay icono de foco ni estados compuestos (por ejemplo, icono sobre
    chip seleccionado + hover + focus) resueltos por token; se parchean a
    nivel de cada widget.

### 3.6 Superficies específicas fuera de `StyledSurface`

Lista rápida de sitios que aún no consumen la superficie del perfil (además de
los controles citados):

- **AppMenu / SecondMenu**: popup y rail sí; el menú contextual de app
  (`AppMenu.qml:3353`), el borde/recorte ambiental de música y el borde de
  `SecondMenu` no; los scrims de diálogos (`CalendarLinkDialog.qml:94-97`) ya
  usan `Qt.alpha(Theme.shadowColor, 0.66)` (bien, pero conviene token `scrim`).
- **Barra / dock**: fondos sí (`Bar.qml:791-796`, `Dock.qml:730-740`);
  `barFrame` (`Bar.qml:805-814`), `DockMenu` filas
  (`DockMenu.qml:265-266`), `MusicWidget` (`:224-225`) y todos los
  controles/hover de módulos no.
- **Configs**: `ConfigCard` y `PresetsPanel` filas/botones ya usan
  `StyledSurface`; `AppearancePanel` tarjetas de paleta aún son `Rectangle`
  radio 14 / 10 (`:252/276`) aunque usan `surfaceItemColor`; el resto de
  `ShellConfigPanel`, `BarDockPanel`, `MonitorsPanel`, `KeyboardLayoutPanel`,
  `NiriConfigsPanel`, `WindowStylePanel`, `SystemMonitorPanel` no.
- **Configs rápidas**: `QuickSettingsPanel` casi entero; `QuickTile`,
  `QuickMiniTile`, `QuickSlider`, `DropdownChoice`, `SettingSwitch`,
  `CompactToggle`, `ToggleRow`, `SegmentedChoice`, `SettingSlider`,
  `PositionPicker`, `ScalePicker`, `StepperInput` no usan `StyledSurface`.
- **Calendario / notificaciones**: `CalendarPanel`, `NotificationHistory`,
  `DayEvents`, `CalendarLinkDialog` (salvo scrim) no usan `StyledSurface`;
  `NotificationChip` es píldora plana `Theme.chip` (`radius: height/2`).
- **Música**: `MusicPanel` (`controlsCard`), `AlbumCover`, `MusicWidget`,
  `MusicButton`; `VinylDisc`/`CassetteCover` ya tomaron tokens para cromo,
  `Spectrum`/`Marea` usan tokens de acento/fondo (arte, pero sin variante de
  perfil).
- **Wallpaper**: `WallpaperPanel` botones/chips; `WallpaperLayer` es la
  imagen/fondo (no debe llevar `StyledSurface` encima).
- **Tema/motor**: `StyledSurface` Canvas repinta en cada cambio de tamaño y
  no tiene una versión ligerera para cientos de botones; conviene que los
  controles pequeños usen una superficie sólida/plana con forma por parte (o
  `ControlSurface` con `Rectangle`/`Shape`/`Canvas` según perfil) en vez de
  crear un `Canvas` por botón.

### 3.7 Contratos de tests que condicionan el cambio

Actualizar de forma consciente, no debilitar:

| Test | Contrato actual | Impacto al aplicar roles/forma/estados |
|---|---|---|
| `tests/test_theme_tokens.py` | Todo `Theme.<token>` usado existe; tintes de dock/menú de sesión; iconos de sesión ≥64 px | Cualquier token nuevo debe declararse; mantener patrones de tinte o actualizar el contrato si se cambia a tokens semánticos. |
| `tests/test_icon_tint.py` | `iconTint` lava acento sobre claro, `iconTintMuted` comparte tono, widgets listados tiñen con tokens y no con `text/textDim` | Mantener tokens; al migrar iconos a `LineIcon`/`onAccent`, ampliar la lista de archivos y el contrato de tinta. |
| `tests/test_category_rail_contrast.py` | `RailButton`: píldora seleccionada = `Theme.m3Primary`; icono/kanji seleccionados no se re-tiñen (`iconTintMuted`) | Cambiar a `onAccent`/`onSel` o `container` exige actualizar este test (y probablemente la píldora a `secondaryContainer` en estilos redondos). |
| `tests/test_menu_surfaces.py` | `cardRadius = Theme.roundness === 0 ? 0 : +8`; `StyledSurface` `popup`/`rail`/`chip` con ids `cardSurface`, `rail`, `searchBox`, `modeTabsBox`; sombra 16/0.38/0.5; sin hex; `ConfigCard` usa `StyledSurface card` | Si se sustituye `cardRadius` por `shapeFor("popup")` con corte, actualizar aserciones de radio/ids; conservar la fuente de sombra MultiEffect o pasar a tokens. |
| `tests/test_bar_dock_surfaces.py` | Camino clásico `lip`/`glass`, `StyledSurface bar/dock`, sombra/offset/borde y radios por perfil | Añadir consumo de variantes de control/frame sin romper el camino clásico; actualizar si se cambia `barFrame` a CutRect. |
| `tests/test_style_profiles.py`, `tests/test_ryoku_styles.py` | 12 perfiles actuales, 13 variantes de superficie, paletas fijas de `ryoku-*`, inmutabilidad, `resolvePalette`/`resolveSurfaces` | Si se separan paleta y perfil, actualizar asserts de `colors` fijos/`surfacesForDark===Light` y añadir pruebas de resolución de roles/estados. |
| `tests/test_style_selector.py`, `tests/test_shell_style.py`, `tests/test_config_panel_design.py` | Apariencia en 3 pestañas, elegir paleta conserva perfil, `applyProfile` puede actualizar `style`, sin hex/`QtQuick.Controls` en esos paneles, títulos/controles existentes | Para independencia total, actualizar `test_applying_a_profile_may_update_the_palette_style` y añadir pruebas de "aplicar color no cambia perfil". |
| `tests/test_theme_install_contract.py`, `tests/test_app_theme.py` | El contrato `accent-theme`/`app-theme` espera 17 tokens y archivos `colors*.json` | Ampliar tokens obliga a tocar plantillas, `MatugenPalette`, `wallpaper.py`, CLI y sus tests a la vez. |
| `tests/test_theme_qml_runtime_contract.py`, `tests/test_palette_polling.py` | `roundnessOf` como función de nivel superior; paleta con `watchChanges`, timer ≥5 s | Mantener funciones puras exportadas y vigilancia por archivo al añadir roles/contrastes. |
| `tests/test_menus_no_blur.py`, `tests/test_menus_animacion.py`, `tests/test_touch_controls.py` | Sin blur nuevo salvo `PowerMenu` deliberado; animaciones y táctil 44–48 px | No introducir blur para "arreglar" superficies; respetar `preventStealing`, long-press y tamaños. |

---

## 4. Recomendaciones accionables para Kabuto

### 4.1 Principios de diseño

1. **Separar siempre las tres capas**:
   - **Perfil de forma** (`profile`): forma por parte, tipografía, sombra,
     layout de barra/dock, texturas de superficie y mapa `part → rol` (pinta).
   - **Paleta/fuente de color**: valores de los roles (propia/fija, wallpaper
     o esquema con nombre), modo claro/oscuro, contraste y tinte.
   - **Escena**: barra, dock, sonido, quick settings, etc.
   Un preset de color no debe tocar la primera ni la tercera; un preset de
   forma no debe tocar los valores de la segunda.
2. **Los perfiles no llevan colores fijos como única opción.** Un perfil
   puede declarar una paleta recomendada (metadato) y un preset de escena
   puede combinarla, pero el motor debe poder usar cualquier paleta con
   cualquier perfil. Si se conservan los perfiles `ryoku-lithic/adwaita/fluent`
   con su paleta histórica, que sea como **preset de paleta + forma**, no como
   una propiedad `colors` que bloquee `paletteSource`/`themePalette`.
3. **Definir roles, pintas por parte y recetas de estado una sola vez** en
   `StyleProfiles.js` (funciones puras) y `Theme.qml`. Los widgets no
   contienen hex, `Qt.rgba`/`Qt.lighter`/`Qt.darker` de chrome, radios
   literales para partes del tema, ni opacidades de deshabilitado sueltas.
4. **Mantener M3 y los tokens actuales**: `Theme.m3*`, `surface`, `text`,
   `textDim`, `chip`, `chipHover`, `hairline`, `iconTint*`, `ConfigCard`,
   `LineIcon` siguen existiendo y funcionando; los tokens nuevos son capa
   semántica/estado por encima. Nada de `QtQuick.Controls`; QML sigue sin
   escribir archivos directamente (usar `Process`/CLI/scripts atómicos).
5. **Táctil y accesibilidad**: 44–48 px de objetivo, `preventStealing` en
   sliders dentro de `Flickable`, foco de teclado visible (aunque el uso
   principal sea táctil), contraste ≥4.5:1 texto y ≥3:1 controles, estado
   nunca solo por color, `prefers-reduced-motion`/animaciones ya existentes.
6. **No romper los caminos clásicos**: `kabuto` (barra `lip`, `GlassPath`,
   dock clásico, sombra MultiEffect), `ryoku-lithic` (papel + corte),
   `ryoku-material` (tonos M3), `ryoku-adwaita`, `ryoku-fluent` y los presets
   de usuario deben seguir viéndose bien; los cambios de estructura se hacen
   por datos y con valores por defecto compatibles.

### 4.2 Fase 1 — Completar el modelo de color y roles

**Objetivo**: que cualquier paleta (5 paletas actuales, extracción de
wallpaper, futura paleta con nombre) produzca un juego completo de roles
semánticos que alimente tanto fondos como controles.

1. **Ampliar el contrato de paleta de 17 tokens** (coordinado en todos los
   sitios):
   - `integration/theme/required-tokens.txt`, `quickshell-matugen.json` y
     las plantillas `accent-theme*.toml`: añadir los roles M3 que falten
     (`secondaryContainer`, `onSecondary`, `onSecondaryContainer`,
     `tertiaryContainer`, `onTertiary`, `onTertiaryContainer`,
     `onPrimaryContainer`, `onError`, `inverseSurface`, `inverseOnSurface`,
     `inversePrimary`, `surfaceVariant`, `surfaceDim`, `surfaceBright`,
     `background`, `surfaceTint`; opcionalmente `primaryInk/errorInk`).
   - `theme/MatugenPalette.qml`: leerlos con valores por defecto seguros
     (los actuales) y mantener `watchChanges` + `reload()` sin sondeo rápido
     (`tests/test_palette_polling.py`).
   - `theme/Theme.qml` `basePalette`: incluirlos; `scripts/wallpaper.py`:
     extraerlos/calcularlos; `integration/bin/caparazon-wm.py` `app-theme` y
     sus tests: actualizar el contrato de tokens (17 → nuevo número) a la vez.
   - Si se quiere evitar romper archivos `colors*.json` antiguos, que
     `StyleProfiles.resolvePalette()` derive los ausentes de forma
     determinista y documentada (no `mixHexColors` arbitrarios para pares
     `on*`: usar contraste/tono o los roles M3 de respaldo) y marque la
     derivación en tests.
2. **Añadir la capa semántica en `Theme.qml`**:
   - propiedades `role(name)` + alias `sel`, `onSel`, `container`,
     `containerInk`, `gold`, `onGold`, `goldInk`, `field`, `vein`, `edge`,
     `fg`, `fg2`, `fg3`, `jade`, `lapis`, `amber`, `jasper`, `scrim`,
     `roleGround`…; en perfiles redondos se resuelven desde los roles M3
     (tabla §1.3D), en Lithic/etc. desde su tabla/roles.
   - tokens de estado: `stateHover`, `statePressed`, `stateFocus`,
     `stateDisabledOpacity`, `onAccent`, `onDanger`, `focusRing`,
     `focusRingInner`, `focusRingGap`, `focusRingWidth`.
   - `lightSurface` actual puede mantenerse para compatibilidad, pero que los
     tokens decidan por rol (`isDark`/`colorScheme`) en lugar de solo
     `m3SurfaceContainer`.
3. **Separar paleta de perfil en `ThemeStyle`/`StyleProfiles`**:
   - Mantener `profile` para forma/textura/tipografía/layout.
   - Convertir `colors` fijos de perfiles en **paletas con nombre**
     (`StyleProfiles` o `assets/palettes/*.json`) con `id`, `name`, `roles`
     (valores fijos o derivados) y `recommendedFor` opcional. Un perfil puede
     tener `recommendedPalette` como metadato, pero no imponerlo.
   - `ThemeStyle.applyProfile()` solo cambia `profile`; si la UI quiere
     aplicar la paleta recomendada, que lo haga como acción explícita
     (checkbox/botón "usar paleta recomendada") y sin reescribir la elección
     del usuario de forma silenciosa. Actualizar
     `test_applying_a_profile_may_update_the_palette_style` y
     `test_choosing_a_palette_keeps_the_visual_profile`.
   - `style.json` admite opcionalmente `palette`/`scheme`, `contrast`, `tint`
     y `mode` con defaults retrocompatibles (`palette: ""`, `contrast:
     "standard"`, `tint: "off"`, `mode: "auto"` o derivado de `style`).
     Validar y escribir en `ThemeStyle.save()` de forma atómica.
4. **Resolver contraste/tinte**:
   - Implementar `contrast: "standard" | "high"` en `StyleProfiles.js`/
     roles: en modo alto, separar más planos, subir tintas/líneas (puede
     hacerse con tablas de ajuste o funciones de luminancia/OKLCH propias);
     no cambia formas.
   - Implementar `tint: "off" | "low" | "medium"` al menos para perfiles con
     escalera propia (`palette: "own"` o `ryoku-lithic`), y ocultarlo/no
     aplicarlo en los demás como hace Ryoku. Si no se implementa aún el
     teñido OKLCH, dejar el campo pero documentar que solo afecta a perfiles
     compatibles, con test.
   - Añadir tests Node de roles/contraste (pares `fg/fg2/fg3` sobre planos,
     `on*` sobre acentos, `sel` sobre planos) usando `StyleProfiles.js` puro.
5. **Hacer que `surfaceItemColor`/`itemColor` sea la norma**:
   - `StyledSurface` ya expone `itemColor`; los controles deben consumirlo
     (texto e iconos) en vez de asumir `m3OnPrimary`/`m3OnSurface`. Añadir
     variantes semánticas de control y `itemColor` a todas.

### 4.3 Fase 2 — Primitivas de control, forma y estado

1. **`components/ControlSurface.qml`** (o evolución de `StyledSurface`):
   - propiedades: `variant` (semántica: `buttonPrimary`, `buttonTonal`,
     `buttonQuiet`, `buttonLine`, `buttonDanger`, `chip`, `chipSelected`,
     `field`, `search`, `row`, `rowSelected`, `menu`, `dialog`, `tooltip`,
     `track`, `segmentTrack`, `segmentOn`, `badge`), `part` (para forma),
     `radius`/`shape` (usa `StyleProfiles.shapeFor`), `hovered`, `pressed`,
     `focused`, `enabled`, `profileId` (vista previa).
   - dibuja fondo con `StyledSurface`/`Shape`/`Rectangle` según perfil;
     aplica overlays de estado con `Theme.stateFill`/tokens; dibuja
     `FocusRing`; expone `itemColor`; no usa `QtQuick.Controls`.
   - para controles pequeños, preferir `Shape`/`Rectangle` con forma por
     parte (sin Canvas por instancia) cuando el perfil sea sólido/redondo;
     usar Canvas/gradiente/halftone solo cuando la variante lo requiera.
2. **`components/FocusRing.qml`**: anillo de 2 px con `part`/corte y
   `keyboardFocusVisible`; usar en todos los focusables; añadir
   `focusPolicy`/`Keys` a botones/controles (al menos `Tab`/Enter/Espacio,
   flechas en segmentos/sliders como ya hace `StepperInput`).
3. **`components/ActionButton.qml`**: variantes `primary` (filled),
   `tonal`, `outlined`, `text`, `danger`, `dangerLine`, `on`; tamaños
   `normal`/`small`/`touch`; icono `LineIcon` + texto; estados normal/hover/
   pressed/focus/disabled/busy; `itemColor`; forma `part="button"`; usar en:
   - `PresetsPanel` (guardar/aplicar/borrar, sustituyendo los `Rectangle`
     con `Qt.lighter`/opacidad),
   - `WallpaperPanel` (usar KDE/recargar/extraer/chips de filtro),
   - `WifiNetworkMenu`/`BluetoothDeviceMenu` (olvidar/emparejar/escanear),
   - `QuickSettingsPanel` (`HeroMediaButton` y otros),
   - `ShellConfigPanel`/`BarDockPanel`/`MonitorsPanel`/`KeyboardLayoutPanel`,
   - `AppMenu` (`PillButton` pasa a ser un alias/variante de `ActionButton`),
   - `PowerMenu` (si se le da superficie/estado además del gesto).
4. **Controles compartidos** con tokens de estado y `part`:
   - `Toggle`/`Switch` (track/knob, halo, check visual, forma),
   - `Segmented` (track/segmento deslizante, check, teclado),
   - `Slider` (track/fill/thumb/focus/exceso; conservar `preventStealing`),
   - `Chip`/`FilterChip` (quiet/tonal/selected, check, contador),
   - `Field`/`SearchField`/`DropdownChoice` (borde, foco, error, picker con
     `StyledSurface popup`),
   - `ListRow` (hover/selected/pressed/focus/disabled, `rowPlane`/`rowOn`),
   - `IconButton` (icon-only con `LineIcon` y `part="iconButton"`).
5. **Forma por parte**:
   - Añadir `StyleProfiles.shapeFor(part)`/`radiusOf(part)`/`chamferOf(part)`
     y tokens `Theme.shape*(part)`; en perfiles `cut`, dibujar los controles
     con el mismo chaflán que `StyledSurface` (Shape/Canvas reutilizable),
     incluidos badges, chips, segmentos, campos, filas, botones, popups y
     frames de barra/dock.
   - Conservar los perfiles existentes: `kabuto` redondo 16; `ryoku-lithic`
     corte 8 (o el valor que fije su perfil) en todas las partes, no solo
     fondos; `ryoku-material` radios/píldoras; `ryoku-adwaita` 12/9/6;
     `ryoku-fluent` 4/8; `dotsquared`/`retro` rectos (0).
   - `StyledSurface` y `ControlSurface` deben compartir la misma lógica de
     trazado (`roundedPath`/`chamferPath`) para no duplicar.
6. **Iconos**:
   - `LineIcon` como opción por defecto para cromo; `IconImage`/`IconResolver`
     solo para iconos de app y respaldo cuando falte SVG lineal.
   - Añadir `iconOn(bg)`/tokens `onAccent`, `onDanger`, `onSelected` y usarlos
     en `RailButton`, chips seleccionados, tiles activos, botones primarios,
     etc. Revisar el contrato de `RailButton` con el equipo (idealmente:
     fondo `container`/`sel` según estilo + icono `containerInk`/`onSel`).
   - No teñir iconos con `Theme.text`/`textDim`; mantener el test y ampliarlo
     a los archivos que se migren.

### 4.4 Fase 3 — Migración de superficies y controles por prioridad

Orden recomendado (cada paso con sus tests y sin romper perfiles):

1. **Núcleo de Configs** (`SettingSwitch`, `CompactToggle`, `ToggleRow`,
   `SegmentedChoice`, `PositionPicker`, `ScalePicker`, `SettingSlider`,
   `QuickSlider`, `DropdownChoice`, `StepperInput`, `ConfigCard`): migrar a
   `ControlSurface`/`ActionButton`/`StyledSurface`; eliminar radios literales
   y opacidades sueltas; usar tokens semánticos y forma por parte.
2. **AppMenu**: `PillButton`, `RailButton`, `AppTile`, `AppMenu` (modo tabs,
   view toggle, scope chips, listas, menú contextual, búsqueda); conservar
   ids/contratos de `test_menu_surfaces.py` o actualizarlos de forma
   deliberada; fondo de contexto a `StyledSurface popup`; foco/teclado.
3. **Barra y dock**: `Bar` (`barFrame`, `EditDoneButton`, editor de módulos),
   `HoverChip`/`PowerButton`/`QuickSettingsButton`/`LauncherButton`/chips;
   tokens de estado de barra; `Dock`/`DockApp`/`DockMenu`/`MusicWidget`/
   `MusicButton`; unificar `DockRecolor` sobre roles/estado y quitar
   `FALLBACK_THEME` duplicado; `TrayMenu`/`DockMenu` con `ListRow`.
4. **Configs rápidas y paneles**: `QuickSettingsPanel` (tarjetas, héroe,
   tiles, menús flotantes, acciones), `CalendarPanel`/`DayEvents`,
   `NotificationHistory`, `CalendarLinkDialog` (salvo paleta de datos Google),
   `WifiNetworkMenu`, `BluetoothDeviceMenu`, `AudioDeviceMenu`,
   `MonitorPanel`/`MonitorsPanel`, `KeyboardLayoutPanel`, `BarDockPanel`,
   `ShellConfigPanel`, `NiriConfigsPanel`, `WindowStylePanel`.
5. **SecondMenu y música**: `SecondMenu` (borde/recorte de música y borde de
   tarjeta con forma de perfil; gradientes de ambiente con tokens de velo),
   `MusicPanel` (`controlsCard` `StyledSurface card/pane` sin `radius:24` ni
   `Qt.alpha(chip,0.72)`, `HeroButton` → `IconButton`), `AlbumCover`,
   `VinylDisc`/`CassetteCover` (arte permitido, cromo con tokens),
   `Spectrum`/`Marea` (tokens de acento/arte).
6. **Wallpaper y notificaciones**: `WallpaperPanel` con `ConfigCard` +
   `ActionButton`/`Chip`; `NotificationChip`/`NotificationHistory` con
   `StyledSurface`/`ListRow`; si se añade toast overlay (ver
   `docs/ryoku-survey.md` Top 1), diseñarlo directamente con las variantes
   de notificación y minerales.
7. **Barrido final**: buscar en `modules/` y `components/`:
   - `#[0-9a-fA-F]{3,8}` fuera de arte/datos (p. ej. paleta Google de
     `CalendarLinkDialog` es dato) y de QML de tema;
   - `Qt.rgba(`/`Qt.lighter(`/`Qt.darker(` en chrome (sustituir por tokens o
     funciones de `StyleProfiles.js`/`Theme.qml`);
   - `radius:\s*[0-9]` en partes que no sean iconos/arte (usar
     `shapeFor`/`radiusFor` o `ControlSurface`);
   - `opacity:\s*0\.` en deshabilitados (usar `Theme.disabledOpacity`/
     `ControlSurface.enabled`);
   - `Theme.chip`/`Theme.chipHover` directos en fondos de controles (usar
     variantes semánticas; los alias pueden quedar como fallback para
     superficies planas heredadas).

### 4.5 Fase 4 — Presets y "aplicar color sin cambiar la forma"

1. **Modelo de preset por capas**:
   - `assets/presets/*/style.json` puede seguir incluyendo `style`/`profile`
     para escenas completas; añadir en `style.json` campos opcionales
     `palette` (id de paleta con nombre), `contrast`, `tint` y `mode`.
   - Crear un catálogo de **paletas con nombre** en `theme/StyleProfiles.js`
     o `assets/palettes/*.json` (las 5 paletas actuales + las paletas fijas
     de `ryoku-lithic/adwaita/fluent`, etc.) con roles completos; el usuario
     puede elegir una paleta independientemente de `profile`.
   - `ThemeStyle`: añadir setters `setPalette(id)`, `setContrast(value)`,
     `setTint(value)`, `setMode(value)` (validados, escritura atómica); el
     perfil solo se cambia con `setProfile`/`applyProfile` (sin tocar
     `style`/paleta).
2. **Presets con alcance**:
   - Extender `scripts/presets.py` con modo `--colors-only` (o
     `--only-colors`)/`--keep-shape`:
     - `--keep-shape`/`--keep-profile` (ya existe): conserva `profile`; además
       podría conservar barra/dock/sonido con `--only-theme` si se desea.
     - `--colors-only`: aplica solo `style`/`palette`/`paletteSource`/
       `contrast`/`tint`/`mode`; no toca `profile`, `bar.json`, `dock.json`,
       `sound.json`, `quick.json`, `tray.json`.
   - `PresetsPanel.qml`: exponer claramente "Mantener forma actual" (ya está)
     y un selector/acción "Aplicar solo colores" o "Aplicar tema"; conservar
     que un preset no cambie la forma si el usuario no lo pide. Evitar que
     elegir perfil en `StyleProfilesPanel` reescriba `style` sin aviso; si se
     quiere aplicar una paleta recomendada, mostrarlo como opción.
3. **Escenas integradas**: los presets actuales (`kabuto`, `kumo`, `sumi`,
   `washi`) siguen funcionando; si se separan paletas, que cada preset
   referencie una paleta con nombre y un perfil, y que `--colors-only`
   aplique solo la paleta/contraste sin el perfil.

### 4.6 Fase 5 — Verificación y pruebas

1. **Tests puros (Node) de `StyleProfiles.js`**:
   - resolución de roles semánticos para cada perfil x cada paleta (fija,
     wallpaper claro/oscuro, contraste alto, tinte);
   - que cambiar `profile` no cambie los valores de una paleta y que cambiar
     paleta no cambie `shape/corner/type/motion`;
   - recetas de estado (`stateFill`/overlay/disabled) y contraste mínimo de
     pares texto/fondo (4.5:1) y acento/plano (3:1) en todas las paletas;
   - que perfiles con `palette: "own"`/`cut` tengan corte por parte y los
     redondos radio por `steps`.
2. **Tests estáticos QML**:
   - mantener `test_theme_tokens.py`, `test_icon_tint.py`,
     `test_menu_surfaces.py`, `test_bar_dock_surfaces.py`,
     `test_category_rail_contrast.py` actualizados de forma deliberada;
   - añadir comprobaciones de que los componentes nuevos no contienen hex,
     `QtQuick.Controls`, `Qt.lighter/darker/rgba` de chrome ni radios
     literales para partes; y que los botones/controles principales usan
     `ControlSurface`/`ActionButton`/`LineIcon`/`focus`.
   - ampliar `test_theme_install_contract.py`/`test_app_theme.py` si se
     añaden tokens de paleta, sin romper `required-tokens`/plantillas.
3. **Matriz visual manual** (sin levantar la shell en tests, como indica
   `AGENTS.md`): revisar en cada perfil y paleta, claro/oscuro, contraste
   estándar/alto: barra, dock, AppMenu, SecondMenu, Configs rápidas,
   Calendario, Música, Wallpaper, Notificaciones, botones primario/tonal/
   outline/quiet/danger, toggles, segmentados, sliders, chips, listas,
   popups, foco de teclado, disabled. Comprobar que `ryoku-lithic` tiene
   chaflán en **todos** los controles y que un preset `--colors-only` no
   cambia ninguna forma.

### 4.7 Checklist rápido para un PR/agente de tema

- [ ] ¿El control usa un rol/variante semántica en vez de `m3Primary`/`chip`
      directo? ¿Reacciona al perfil y a la paleta?
- [ ] ¿Tiene normal/hover/pressed/focus/disabled (o justificación si no
      aplica) con tokens, sin `Qt.lighter/darker/rgba` ni opacidad inventada?
- [ ] ¿La tinta de texto/icono sale de `itemColor`/`onAccent`/rol del
      contenedor, no de un blanco/negro fijo?
- [ ] ¿La forma sale de `shapeFor(part)`/`StyledSurface` y no de un
      `radius:` literal?
- [ ] ¿El icono de cromo es `LineIcon` (con respaldo `IconImage`) y usa
      `iconTint`/`onAccent`/estado, no `Theme.text`/`textDim`?
- [ ] ¿El fondo grande usa `StyledSurface`/`ControlSurface` con la variante
      correcta y no duplica `Rectangle color: Theme.chip`?
- [ ] ¿Se mantiene la compatibilidad de tokens (`Theme.m3*`, `chip`, etc.),
      sin `QtQuick.Controls`, sin escrituras directas nuevas desde QML?
- [ ] ¿Los tests afectados se han actualizado porque el requisito cambió de
      verdad (no para esquivar una regresión)?
- [ ] ¿Un preset de color puede aplicarse sin cambiar `profile`/forma?

---

## Anexo A — Mapa de roles propuesto para implementar en Kabuto

| Concepto | Token(s) Kabuto | Lithic | Material 3 | Adwaita | Fluent |
|---|---|---|---|---|---|
| Fondo de ventana | `roleGround` | `ground` | `surface` | `window-bg`/`ground` | `ground` (oscuro) / `stone3` (claro) |
| Página / panel | `roleStone2`, `rolePane` | `stone2` | `surface` | `ground`/`stone1` | `stone3\|stone1` |
| Tarjeta / grupo | `roleSlab`, `roleCard` | `slab` | `surfaceContainer` | `stone4\|ground` | `stone4\|ground` |
| Campo / control | `roleField` | `field` | `surfaceContainerHighest` | `fg@0.1` | `stone4\|ground` |
| Línea / borde | `roleVein`, `roleEdge` | `vein`/`edge` | `outlineVariant`/`outline` | `vein`/`edge` | `vein`/`vein@0.7` |
| Texto principal / secundario / tenue | `roleFg`, `roleFg2`, `roleFg3` | `fg/fg2/fg3` | `onSurface/onSurfaceVariant` (+mix) | `fg/fg2/fg3` | `fg/fg2/fg3` |
| Acento / selección | `sel`, `onSel`, `container`, `containerInk` | `sel/onSel/container/containerInk` | `primary/onPrimary/secondaryContainer/onSecondaryContainer` | `sel/onSel/fg@0.1` | `sel/onSel/fg@0.06` |
| Acción | `gold`, `onGold`, `goldInk` | `gold/onGold/goldInk` | `primary/onPrimary`/`primaryInk` | `sel/onSel` | `sel/onSel` |
| Error | `jasper`, `onError` | `jasper/inkOn(jasper)` | `error/onError` | `jasper` | `jasper` |
| Estados fijos | `jade`, `lapis`, `amber` | fijos | fijos (o `error`/`tertiary`) | fijos | fijos |
| Velo | `scrim` | `scrim` | `scrim` | `scrim` | `scrim` |
| Hover/pressed | `stateHover`, `statePressed` | `alpha.hoverPlane/pressRow` | 0.08 / 0.10 | 0.03 / 0.08 | 0.04 / 0.03–0.2 |
| Foco | `focusRing`, `focusRingInner`, `focusRingWidth/Gap` | `fg2` | `secondary` | `sel` | `fg` + `ground@0.7` |
| Deshabilitado | `disabledOpacity`, `disabledInk`, `disabledBg` | 0.5 | 0.38 / 0.10 | 0.5 | 0.4 / shares |

## Anexo B — Archivos y módulos revisados en este análisis

- Ryoku: `docs/theming.md`, `docs/ui-ux.md`, `docs/lithic/{palette,styles,
  components,look,motion,design,working}.md`, `docs/lithic/style.json`,
  `docs/{material,adwaita,fluent}/{palette,components,design}.md`,
  `docs/{material,adwaita,fluent}/style.json`,
  `ryoku/ui/Singletons/{Tokens,StylePalette}.qml`,
  `ryoku/shell/quickshell/shell/services/{Theme,Scheme}.qml`,
  `docs/lithic/library/qml/Lithic/{Lithic,CutRect,Plaque,PlaqueRecipe,Toggle,
  Segmented,Slider,FieldSurface,FocusRing,Slab,RowPlane}.qml`,
  `ryoku/ui/{Btn,Chip,Chips}.qml`, `ryoku/hub/quickshell/Singletons/Tone.qml`
  y páginas/componentes de estilo citados en la documentación de Ryoku.
- Kabuto: `theme/{Theme,ThemeStyle,MatugenPalette,WallpaperSettings}.qml`,
  `theme/StyleProfiles.js`, `components/{StyledSurface,HoverChip}.qml`,
  `modules/icons/{LineIcon,IconResolver,BarIcons,LineIcons}.qml/js`,
  `modules/appmenu/{AppMenu,PillButton,RailButton,AppTile}.qml`,
  `modules/bar/*.qml`, `modules/dock/{Dock,DockApp,DockMenu,DockRecolor.js,
  MusicButton,MusicWidget}.qml/js`, `modules/secondmenu/*.qml`,
  `modules/music/*.qml`, `modules/wallpaper/*.qml`,
  `integration/theme/*`, `scripts/{wallpaper.py,presets.py}`,
  `assets/presets/*`, `tests/test_{theme_tokens,style_profiles,ryoku_styles,
  style_selector,menu_surfaces,icon_tint,bar_dock_surfaces,category_rail_contrast,
  theme_install_contract,app_theme,theme_qml_runtime_contract,palette_polling,
  config_panel_design,shell_style}.py`.
