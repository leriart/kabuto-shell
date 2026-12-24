# Análisis de formas de Ambxst y réplica en Kabuto Shell

Fecha: **2026-12-24**. Alcance: lectura de solo lectura de
`/tmp/opencode/ambxst` (Ambxst 1.4.2, AGPL-3.0) y del árbol actual de
Kabuto Shell (GPL-3.0). Este documento es un levantamiento de geometría,
valores efectivos y recomendaciones; **no copia código AGPL** a Kabuto. Las
citas de Ambxst son fragmentos breves para explicar su comportamiento.

## 0. Resumen ejecutivo

1. **Ambxst no tiene una barra «píldora» ni un labio clásico.** Su barra es
   siempre un rectángulo redondeado (con radio `roundness` o `roundness + 4`
   si está contenida en un marco), normalmente con `outerMargin = 4 px`. Lo
   que Ambxst llama `pillStyle` no cambia la forma de la barra, sino **los
   radios de cada widget/píldora interior**: `default` usa `roundness` en
   todos; `squished` usa `roundness` en los extremos exteriores y
   `roundness / 2` en los extremos interiores. Los módulos van separados por
   **4 px**.
2. **`barColor` es un campo muerto** en Ambxst: no lo lee ningún QML. La
   franja de la barra sale de `theme.srBarBg` (`variant: "barbg"`) y cada
   widget/dock de `theme.srBg` (`variant: "bg"`). La visibilidad de la franja
   la decide `srBarBg.opacity > 0`; con opacidad 0 la barra sólo muestra
   píldoras de widget sobre el escritorio.
3. **`containBar` sólo tiene efecto con `frameEnabled: true`**
   (`effectiveContainBar = containBar && frameEnabled`). Con el marco activo,
   `frameThickness` es el margen exacto de la barra respecto al monitor y la
   barra ocupa todo el ancho menos `2 × frameThickness` (o todo el ancho si el
   grosor es 0, como GNOME). Con `frameEnabled: false`, `containBar` se ignora
   y la barra vuelve a flotar con 4 px.
4. **El marco de pantalla (`ScreenFrameContent`) dibuja un anillo de fondo con
   un recorte interior redondeado de radio `radius(4) = roundness + 4`**; si
   contiene la barra, engrosa el lado de la barra en
   `grosor + alto_barra + grosor`. Los vértices exteriores se recortan con
   `ScreenCorners`, cuatro cuñas inversas de tamaño
   `radius(4) + frameThickness` (con un clamp de grosor mínimo 1 px que hace
   que GNOME, con grosor 0, use 21 en vez de 20).
5. **`enableCorners` no es «redondez».** `roundness` decide todos los radios,
   el marco y el redondeo de ventanas del compositor. `enableCorners` sólo
   activa la capa de cuatro esquinas de pantalla (`ScreenCorners`) cuando
   además `roundness > 0`. El dock `default` y el notch `default` dibujan sus
   esquinas inversas aunque `enableCorners` sea `false`; el marco dibuja su
   recorte redondeado aunque `enableCorners` sea `false`.
6. **Dos restos de código en Ambxst explican confusiones:**
   - La condición de esquinas de `BarBg.qml` es imposible
     (`enableCorners && !effectiveContainBar && outerMargin === 0`, pero
     `outerMargin` vale 4 cuando `!effectiveContainBar`). Sus esquinas
     adjuntas a la barra están desactivadas de facto.
   - `BarBgShadow.qml` no se instancia en ninguna parte; `ScreenFrame.qml`,
     `Bar.qml` y `Dock.qml` tampoco son la vía activa: `shell.qml` usa
     `UnifiedShellPanel.qml`, que monta directamente `ScreenFrameContent`,
     `BarContent`, `DockContent` y `NotchContent` en una sola ventana overlay
     por pantalla. `Dock.qml` tiene además `model: []`.
7. **Los presets oficiales no usan márgenes laterales del 6 % ni de 6 % + 48
   px.** Ambxst deja **4 px por lado** en barra flotante, **0 px por lado**
   en GNOME (contenida con marco de 0) y **grosor de marco + 4 px** cuando hay
   marco sin contener (Manga: 12 px). En Kabuto actual la ventana de barra
   cubre todo el monitor y las **tres formas** (`lip`/`contained`/`pill`)
   comparten el mismo ancho visible `barWidthFrac` (0.88, `sideMargin = 115 px`
   por lado a 1920), con `shapeSideInset = 0`; `contained`/`pill` añaden
   `shapeEdgeInset = 4 px` al filo y `compactEdgePadding = 8 px` en los
   extremos del carril, sin las sangrías extra de 230/133 px que existían en
   una revisión anterior. La propuesta de la §4.3 de usar `W − 2·inset` para
   no-labio es una alternativa Ambxst que **no** se adoptó: si se decide,
   cambia el contrato y los tests de barra.
8. **Kabuto ya implementa una de las tres piezas que faltaban y mantiene dos
   pendientes:** las **esquinas de pantalla** están en `modules/corners/`
   (`ScreenCorners.qml`, cuñas `roundness + 4`, color
   `Theme.screenCornerColor`, `ThemeStyle.screenCorners`, switch en
   `FormaPanel`, sin entrada y ocultas en fullscreen). Siguen pendientes el
   **marco perimetral** con `containBar` y las esquinas redondeadas de
   `roundness` aplicadas al recorte/ventanas, el **dock `default` con faldón
   de esquinas inversas** (hoy `GlassPath`) y el **dock `integrated` dentro
   de la barra** (hoy es un dock pegado al filo, no una cápsula en la barra).
9. **Propuesta:** separar en los perfiles los conceptos de Ambxst que hoy
   Kabuto mezcla (`roundness`, `enableCorners`/esquinas de pantalla,
   `frame` perimetral con `containBar`, `bar.transparent`/modo módulos,
   `pillStyle`, `dock.variant`, `dock.margin`), usar las fórmulas de la §4 y
   los valores por perfil de la tabla §4.5. En las formas no-labio, la
   alternativa Ambxst exacta es `monitor - 2 × inset` (inset 0/4/12 px según
   caso); Kabuto conserva hoy `0.88 × monitor` en las tres formas por
   decisión de consistencia.

---

## 1. Configuración real de Ambxst

### 1.1 Dónde viven los estilos

- **Defaults**: `config/defaults/{theme,bar,dock,notch,compositor,...}.js`.
- **Presets de escena** (`assets/presets/<Nombre>/`): 9 carpetas oficiales:
  `Ambxst Default`, `Caelestiax`, `Dotsquared`, `Frutiger Aero`,
  `Frutiger Aqua`, `GNOME`, `Liquid Glass`, `Manga`, `Retro`. Cada una trae
  `theme.json`, `bar.json`, `dock.json`, `notch.json`, `compositor.json`, etc.
  `PresetsService.loadPreset()` copia los JSON al directorio de configuración
  (`~/.config/ambxst/config/`) sobrescribiendo los actuales; las claves que
  falten toman el valor por defecto del adaptador. Frutiger Aero es el caso
  claro: su `bar.json` sólo trae posición, icono y poco más; `pillStyle`
  queda `"default"`, `frameEnabled: false`, `frameThickness: 6`,
  `containBar: false`, `keepBarBorder/Shadow: false`.
- **Presets de color** (`assets/colors/<Nombre>/{dark,light}.json`): 12
  familias (Ayu, Catppuccin, Everforest, GitHub, Gruvbox, Kanagawa, Nord,
  Paradise, Posterpole, Rose Pine, Tokyonight, Yoru). Sólo cambian roles de
  color consumidos por las recetas `sr*`; no cambian forma. Es la misma
  separación que Kabuto intenta con Forma / Estilo visual / Paleta.
- **Config.qml** expone `roundness`, `bar`, `dock`, `theme`, `compositor`.
  `roundness` es un entero 0–20 (slider de `ThemePanel`); los presets usan
  0, 14 y 16.

### 1.2 Constante y helper de radio

`modules/theme/Styling.qml:8-10`:

```qml
function radius(offset) {
    return Config.roundness > 0 ? Math.max(Config.roundness + offset, 0) : 0;
}
```

Consecuencia importante: **si `roundness === 0`, `radius(4)` también es 0**.
No hay redondeo residual en Dotsquared ni Retro. Radiar usados en el shell:
`radius(24/20/8/4/2/1/0/-2/-4/-6/-8/-10)`; `StyledRect` usa
`variantConfig.radius` si existe (p. ej. variante `"transparent"` = 0) y si
no `Styling.radius(0)`.

`StyledRect` (`modules/components/StyledRect.qml`) es el ladrillo común:
`ClippingRectangle`, recorta fondo/degradado/halftone, pinta borde en otro
`ClippingRectangle` con los mismos radios, aplica `opacity` sólo al fondo
(alfa del color o `ShaderEffect.opacity`) y `enableShadow` sólo si se pide
(`layer.effect: Shadow`). Por eso un borde de 1–2 px pertenece a la receta
`sr*`, no a la forma.

### 1.3 Campos de forma en `bar.js` / `dock.js` y su uso real

| Campo | Default Ambxst | Uso real |
|---|---|---|
| `bar.position` | `"top"` | `BarContent.orientation` y márgenes de `bar`; también en `ScreenFrame`/`Notch`. |
| `bar.pillStyle` | `"default"` | Sólo `BarContent.innerRadius`: `"squished"` → `radius(0)/2`; `"default"` → `radius(0)`. No afecta al fondo de la barra. |
| `bar.containBar` | `false` | Sólo efectivo con `frameEnabled`; entonces quita el margen exterior de 4 y expande el marco en el lado de la barra. |
| `bar.frameEnabled` | `false` | Muestra `ScreenFrameContent` (`variant: "bg"`, máscara invertida) y suma `frameThickness` como margen a la barra/dock/notch. |
| `bar.frameThickness` | `6` | Grosor del marco; `ScreenFrameContent` lo limita a 0–40; `ScreenCornersContent` a 1–40; `BarContent`/`DockContent` usan el valor crudo. |
| `bar.keepBarShadow` | `false` | Con barra contenida, permite sombra de widgets; sin contener la sombra de widgets depende de `showBackground`. |
| `bar.keepBarBorder` | `false` | Con barra contenida, permite el borde de `srBarBg`; sin contener el borde se pinta siempre que `showBackground` y `srBarBg.border[1] > 0`. |
| `bar.barColor` | `[["surface",0]]` | **Sin uso** en QML (grep completo: sólo defaults, `Config.qml`, presets y una propiedad local homónima en métricas). |
| `dock.theme` | `"default"` | `default` = bandeja pegada al borde con esquinas inversas; `floating` = cápsula separada; `integrated` = dentro de la barra. |
| `dock.position` | `"bottom"` | Se corrige si choca con barra/notch; `integrated` lo reinterpreta a start/center/end. |
| `dock.margin` | `4` (presets), `8` (defaults/dock.js) | Sólo `floating` lo usa como separación al borde (`edgeSideMargin`). `default` lo ignora (borde 0). `windowSideMargin = max(0, margin - gapsOut)`; con `gapsOut = 4` y margen 4 da 0. |
| `dock.height` / `iconSize` / `spacing` | presets: 48 / 24 / 4 | `DockAppButton` = `32×32` (`iconSize+8`); fila/columna con `spacing 4` y 8 px de padding lateral total. `integrated` ignora height/iconSize/spacing de `dock.json`: usa alto 36, icono 18, spacing 2. |
| `theme.roundness` | `16` | Todos los radios (`radius(offset)`) y `compositorRounding` si `syncRoundness`. |
| `theme.enableCorners` | `true` | Activa `ScreenCorners` (sólo con `roundness > 0`), y en código muerto `BarBg`/`BarBgShadow`. |
| `theme.srBarBg.opacity` | `0` | `showBackground = opacity > 0`; `padding = opacity < 0.01 ? 0 : 4`. |
| `theme.shadow*` | opacidad .5, blur 1, offset 0, color `shadow` | `Shadow.qml` sobre `visualContent`, `StyledRect` con `enableShadow`, y opcionalmente compositor. |

---

## 2. Geometría exacta de Ambxst (pregunta 1)

### 2.1 Notación

Para un monitor de `W × H`:

```
R     = theme.roundness
rad(o)= R > 0 ? max(R + o, 0) : 0
E     = theme.enableCorners
F     = bar.frameEnabled
Traw  = bar.frameThickness
T     = clamp(round(Traw), 0, 40)       // ScreenFrameContent.baseThickness
Tsc   = max(1, min(round(Traw), 40))    // ScreenCornersContent.thickness (si F)
C     = bar.containBar && F             // effectiveContainBar
P     = theme.srBarBg.opacity >= 0.01 ? 4 : 0
Bh    = 36 + 2*P                        // alto de barra horizontal: 44 o 36
FO    = F ? Traw : 0                    // frameOffset de BarContent/DockContent
O     = C ? 0 : 4                       // BarBg.outerMargin
L     = FO + O                          // inset de la barra en cada lado aplicable
```

Los 36 px de contenido salen de los widgets de barra: botones
`ToggleButton`/`ControlsButton`/`Clock`/`BatteryIndicator` 36 px,
`Workspaces` `baseSize: 36`, `LayoutSelector`/botones 36 px; `RowLayout`
`spacing: 4`. En vertical el grosor es el mismo (`36 + 2P`).

### 2.2 Barra: ancho, alto, márgenes, radio y forma

**Rectángulo visible** (`BarContent.qml:178-197, 259-272, 324-357`):

- Barra horizontal (`orientation === "horizontal"`):
  - `x = L`, `width = W - 2L`
  - `height = Bh`
  - `y = L` si `position === "top"`, o `y = H - L - Bh` si es `"bottom"`.
- Barra vertical:
  - `y = L`, `height = H - 2L`
  - `width = Bh` (mismos 36 + 2P)
  - `x = L` si `"left"`, o `x = W - L - Bh` si `"right"`.

Es decir, **todos los lados aplicables tienen el mismo inset `FO + O`**:
`4 px` si flota sin marco; `T` si el marco contiene la barra; `T + 4` si hay
marco pero no contiene (Manga: 12 px). No hay un margen lateral porcentual.

**Fondo de barra** (`BarBg.qml:18-54`):

- `visible = Config.showBackground` (`srBarBg.opacity > 0`). Si es `false`,
  no se pinta ni fondo ni borde de barra; sólo quedan los widgets.
- `radius = C ? rad(4) : rad(0)` (`Styling.radius(effectiveContainBar ? 4 : 0)`).
- `enableBorder = !C || keepBarBorder` (además exige `srBarBg.border[1] > 0`
  y fondo visible).
- `padding = P`: `4` px dentro del fondo cuando hay fondo visible, `0` si es
  transparente. `contentContainer` tiene `anchors.margins: padding`, de modo
  que los widgets quedan a 4 px del borde de la barra cuando hay franja.
- **Esquinas adjuntas de barra**: `BarBg.qml:21` calcula
  `cornerSize = (E && !C && outerMargin === 0) ? rad(4) : 0`. Como
  `outerMargin = !C ? 4 : 0`, la condición `!C && outerMargin === 0` es
  imposible: `cornerSize` es siempre 0. El bloque de máscara con
  `RoundCorner` (`BarBg.qml:62-206`) es código muerto en la práctica.

**Widgets y `pillStyle`** (`BarContent.qml:104-107, 374-561, 572-770`):

- `outerRadius = rad(0) = R`
- `innerRadius = pillStyle === "squished" ? rad(0)/2 : rad(0)`
- Cada widget es un `StyledRect` `variant: "bg"` (fondo `srBg`, borde
  `srBg.border` si tiene grosor; por eso en Frutiger Aqua todos los widgets
  llevan borde de 2 px `#4DA1DA`, en Dotsquared/Retro 1 px, en los demás 0).
- En horizontal: primer widget (Launcher) `startRadius = outerRadius`,
  `endRadius = innerRadius`; últimos/widgets intermedios `startRadius =
  innerRadius`, `endRadius = innerRadius`; último (Power) `endRadius =
  outerRadius`. Reglas especiales: pin/IntegratedDock usan `innerRadius` en
  los lados que tocan otro widget y `outerRadius` en los extremos libres.
- En vertical: idéntico en el eje superior/inferior.
- El `RowLayout`/`ColumnLayout` tiene `spacing: 4`: **siempre quedan 4 px
  entre píldoras**, incluso en `default`. El aspecto de «píldoras separadas»
  es real; en `squished` sólo se afilan los extremos que miran al hueco
  interior (R/2) mientras los extremos exteriores conservan R.

**Dock integrado en la barra** (`IntegratedDock.qml`, `BarContent.qml:153-174,
471-504, 726-736`):

- Sólo existe si `dock.enabled && dock.theme === "integrated"`; en ese caso
  `UnifiedShellPanel` oculta `DockContent` (`dockEnabled = false`) y no hay
  reserva de dock.
- Se coloca en el hueco flexible central de la barra horizontal (entre el
  grupo izquierdo, que termina en el pin, y el grupo derecho, que empieza en
  presets). `dock.position`: `left`/`start` → `start`; `right`/`end` → `end`;
  cualquier otro (`bottom`, `top`, `center`) → `center`; `targetX` se limita
  al hueco.
- Tamaño: horizontal `implicitHeight = 36`, `implicitWidth = Σ(botones) + 8`;
  botón integrado = `iconSize 18 + 8 = 26`; `spacing = 2`; padding 4 px por
  lado. En vertical: `36 × (Σ + 8)`, apilado en la columna central.
- Fondo `StyledRect variant: "bg"` (mismo `srBg`, borde incluido si lo hay);
  radios `startRadius`/`endRadius` heredados de `BarContent`: si está en
  `start`, empieza con `innerRadius` y acaba en `outerRadius`; si está en
  `end`, al revés; centrado usa `outerRadius` en ambos. Con presets
  `pillStyle: default` ambos son R; con Retro R=0, cuadrado; con Frutiger
  Aqua R=16 y borde 2 px `#4DA1DA`.

**Reservas (zona exclusiva)** (`shell.qml:87-123`,
`UnifiedShellPanel.qml:77`, `ReservationWindows.qml:58-69, 90-100, 122-135,
158-170`):

- `dockHeight` reservado = `dockSize + totalMargin` (`48 + 4 = 52` en
  `floating`; `48` en `default`; `integrated` no reserva).
- Por lado, `exclusiveZone` =
  `actualFrameSize (F ? frameThickness : 0)`
  `+ (bar en ese lado ? barSize + barOuterMargin + (C ? actualFrameSize : 0) : 0)`
  `+ (dock no integrado en ese lado ? dockHeight : 0)`.
  `barOuterMargin = O` (4 si flota, 0 si contenida).
- `barSize` es `barTargetHeight` (horizontal) o `barTargetWidth` (vertical):
  `36 + 2P`.

**Notch** (contexto de esquinas; `Notch.qml:54, 97-105, 160-239`,
`NotchContent.qml:286-289`):

- Tema `default`: ancho total = `ancho_contenido + 2 × cornerSize`, con
  `cornerSize = R > 0 ? R + 4 : 0`; máscara con dos `RoundCorner` inversas
  laterales de tamaño `R + 4` (festoneado hacia el borde de pantalla) y
  cuerpo con radio `R + 20` abierto/con notificaciones o `R + 4` cerrado en
  las esquinas opuestas al borde; las del borde son 0. No consulta
  `enableCorners`.
- Tema `island`: cuerpo redondeado con `R + 20` abierto / `R + 4` cerrado en
  las cuatro esquinas (salvo variantes con notificación), separado 4 px del
  borde (`island` + `4`, `default` + `0`) más `frameOffset` si hay marco.
- Siempre aplica `frameOffset = F ? frameThickness : 0` (sin clamp).

### 2.3 Marco de pantalla y esquinas redondeadas (pregunta 2)

#### `roundness` vs `enableCorners` vs marco vs `RoundCorner`

| Concepto | Qué controla realmente | Dónde se usa | Interacción |
|---|---|---|---|
| `theme.roundness` (R) | Todos los radios vía `Styling.radius(offset)`; radios de barra, widgets, dock, notch, popups, tarjetas; `compositorRounding` si `syncRoundness`; condición de que existan esquinas de pantalla (`R > 0`). | `Styling.qml`, `StyledRect.qml`, `BarBg/BarContent`, `DockContent`, `Notch`, `ScreenFrameContent`, `ScreenCornersContent`, `StyledRect` de todo el shell, `Config.qml:3651`. | R=0 ⇒ **todo** radio 0 (incluido `radius(4)`), sin esquinas de pantalla, ventanas cuadradas si sincroniza. |
| `theme.enableCorners` (E) | Activa la capa `ScreenCorners` (4 cuñas inversas en las esquinas físicas del monitor) sólo si además `R > 0`; en código muerto, `BarBg`/`BarBgShadow`. | `shell.qml:79-84`; `ScreenCorners.qml:35`; `BarBg.qml:21` (condición imposible); `BarBgShadow.qml:35,50` (archivo no instanciado); toggle en `ThemePanel.qml:432-476`. | No afecta a radios de barra/dock/notch/frame ni a ventanas. Dock `default` y notch dibujan sus filetes inversos aunque E=false. El marco redondea su recorte interior aunque E=false. |
| `bar.frameEnabled` + `frameThickness` | Anillo perimetral de pantalla y margen de la barra/dock/notch; recorte interior redondeado `rad(4)`; grosor por lado, ampliado en el lado de la barra si `containBar`. | `ScreenFrameContent.qml:19-46, 74-159`; `BarContent`/`DockContent` (`frameOffset`); `NotchContent`; `BarPopup`; reservas. | `containBar` sin `frameEnabled` no hace nada. Con F=true y grosor 0 (GNOME) el marco pinta sólo las esquinas exteriores (máscara invertida con recorte de radio 20) y la barra queda a ancho completo. |
| `bar.containBar` | Con F=true: quita `outerMargin 4`, coloca la barra dentro del marco a `T` de todos los lados aplicables y expande el anillo del lado de la barra a `T + Bh + T`. | `BarBg`, `BarContent`, `ScreenFrameContent`, `ReservationWindows`, `BarPopup`. | Sin F=true es ignorado (Liquid Glass tiene `containBar: true` y `frameEnabled: false`: barra flotante de 4 px). |
| `ScreenFrameContent` | Dibuja `frameFill` `StyledRect variant "bg"` a pantalla completa con `MultiEffect maskEnabled + maskInverted` usando `frameMask`: rectángulo interior `x=leftThickness, y=topThickness, width=W-left-right, height=H-top-bottom`, `radius = innerRadius`. | `UnifiedShellPanel.qml:193-199` (z=1, debajo de barra/dock/notch). | `innerRadius = !fullscreen ? rad(4)` (`R+4`); `needs enableCorners` no. Con F=true y grosor 0, el rectángulo interior es la pantalla entera redondeada `rad(4)` y la máscara invertida pinta las cuatro esquinas exteriores con el color `bg`. |
| `ScreenCorners` / `RoundCorner` | Cuatro cuñas inversas (`r×r` menos cuarto de círculo) pintadas en las esquinas físicas del monitor para simular pantalla redondeada. | `shell.qml:79-84` (loader `E && R > 0`); `ScreenCorners.qml` (ventana overlay por pantalla); `ScreenCornersContent.qml`; `RoundCorner.qml`. | Tamaño `Cs = rad(4) + (F ? Tsc : 0)`; color por defecto de `RoundCorner` `#000000` (no se pasa color en `ScreenCornersContent`); `visible` además exige `!activeWindowFullscreen`; máscara de entrada vacía (`Region { item: null }`) y `ExclusionMode.Ignore`. |

#### Qué dibuja exactamente `RoundCorner`

`modules/corners/RoundCorner.qml:41-67` pinta, para `TopLeft` con `r = size`:

```js
ctx.arc(r, r, r, Math.PI, 3 * Math.PI / 2);
ctx.lineTo(0, 0);
ctx.closePath();
```

Es el **cuadrante exterior** de un cuadrado `r × r`: el área entre la esquina
recta `(0,0)` y el arco de radio `r` centrado en `(r,r)`. Al colocarlo en la
esquina de la pantalla tapa el trozo de escritorio/ventana que queda fuera de
un rectángulo redondeado de radio `r`, produciendo una esquina de pantalla
redondeada. No es un rectángulo redondeado normal: es una **cuña inversa**
(como los filetes cóncavos del dock `default` y del notch `default`).

`ScreenCornersContent.qml:12-20`:

```qml
readonly property int thickness: {
    const value = Config.bar?.frameThickness;
    if (typeof value !== "number") return 6;
    return Math.max(1, Math.min(Math.round(value), 40));
}
readonly property int cornerSize: Styling.radius(4) + (frameEnabled ? thickness : 0)
```

Detalles finos:

- Con `R = 0` el loader de `shell.qml` ni se activa, aunque
  `enableCorners` sea `true` (Dotsquared, Retro).
- GNOME tiene `frameEnabled: true`, `frameThickness: 0`: `ScreenFrameContent`
  usa `T = 0`, pero `ScreenCornersContent` fuerza `Tsc = 1` y pinta cuñas de
  `16 + 4 + 1 = 21 px`, mientras el recorte interior del marco es 20. Es una
  discrepancia de 1 px del propio Ambxst; en Kabuto conviene unificar `T` y
  usar `Cs = rad(4) + T`.
- `ScreenCorners.qml:35` oculta la capa si `activeWindowFullscreen`; el marco
  `ScreenFrameContent` pone `t=0` en todas las caras en fullscreen (aunque el
  `frameFill` con grosor 0 sigue pudiendo pintar esquinas si `frameEnabled`).
- El color de las cuñas es negro fijo por el default de `RoundCorner`. En
  Kabuto debe salir de un token del tema, no de un literal.

#### Código de `BarBg` (intención fallida de esquinas adjuntas)

`modules/bar/BarBg.qml:18-31`:

```qml
readonly property bool effectiveContainBar: Config.bar.containBar && (Config.bar.frameEnabled ?? false)
readonly property int cornerSize: (Config.theme.enableCorners && !effectiveContainBar && root.outerMargin === 0) ? Styling.radius(4) : 0
readonly property int outerMargin: !effectiveContainBar ? 4 : 0
```

`!effectiveContainBar` y `outerMargin === 0` no pueden ser ciertos a la vez;
el bloque que ampliaría el fondo con dos `RoundCorner` y máscara combinada
(`BarBg.qml:34-206`) nunca se ve. `BarBgShadow.qml` tiene la misma idea con
`size: Config.roundness + 4` y `visible: enableCorners && !effectiveContainBar`,
pero el archivo no está referenciado desde ningún QML.

#### `ScreenFrame` (archivo) frente a `ScreenFrameContent` (real)

`modules/frame/ScreenFrame.qml` crea 4 `PanelWindow` de reserva y una
`frameOverlay` con `ScreenFrameContent`; calcula `topThickness =
thickness + (containBar && barPos==="top" ? 44 + thickness : 0)` (¡44 fijo!)
y no es usado por `UnifiedShellPanel`, que monta directamente
`ScreenFrameContent` con `hasFullscreenWindow` y `barExpansion` real
(`barSize + baseThickness`). Las fórmulas válidas son las de
`ScreenFrameContent` (§2.1 y abajo), no las de `ScreenFrame.qml`.

#### Fórmulas del marco válidas

Con `barSize` = `Bh` (horizontal) o `Bw = Bh` (vertical) del lado activo:

```
topThickness    = T + (F && containBar && barPos == "top"    ? barSize + T : 0)
bottomThickness = T + (F && containBar && barPos == "bottom" ? barSize + T : 0)
leftThickness   = T + (F && containBar && barPos == "left"   ? barSize + T : 0) + sidebar si aplica
rightThickness  = T + (F && containBar && barPos == "right"  ? barSize + T : 0) + sidebar si aplica
innerRect       = (leftThickness, topThickness, W - left - right, H - top - bottom)
innerRadius     = rad(4) = R + 4 (o 0 si R = 0)
frameFill       = variant "bg", radio 0 en el StyledRect raíz, máscara invertida
outer corner    = RoundCorner de tamaño rad(4) + T (Ambxst usa Tsc = clamp(1..40))
```

Con `containBar` y `F`, la banda del lado de la barra mide exactamente
`T + barSize + T`: la barra queda centrada en esa banda con `T` por fuera y
`T` por dentro antes del recorte de contenido. Por eso el marco de Retro
(barra abajo, T=4, Bh=44) ocupa 52 px abajo, y el de Caelestiax (barra
izquierda, T=8, Bw=44) ocupa 60 px a la izquierda.

### 2.4 Dock: geometría exacta

`DockContent.qml` es el único que se monta (dentro de `UnifiedShellPanel`);
`Dock.qml` tiene `model: []`.

**Posición efectiva** (`DockContent.qml:28-60`):

- `theme === "integrated"`: no hay ventana de dock; manda el mapeo de
  `IntegratedDock` (`left/start` → start, `right/end` → end, resto → center).
- `theme` `default`/`floating`:
  - Si `notchPosition === "bottom"` y `userPosition === "bottom"`:
    `right` si `barPosition === "left"`, si no `left`.
  - Si `userPosition !== barPosition`: se usa `userPosition`.
  - Si coincide con la barra: `bottom` → `left` (o `right` si la barra está
    a la izquierda), `left` → `right`, `right` → `left`, `top` → `bottom`.

**Márgenes** (`DockContent.qml:67-72, 119-126`):

```
dockMargin     = Config.dock.margin              // 4 en todos los presets
gapsOut        = Config.compositor.gapsOut        // 4
windowSideMargin = dockMargin > 0 ? max(0, dockMargin - gapsOut) : 0   // = 0
edgeSideMargin   = theme === "default" ? 0 : dockMargin               // 0 o 4
totalMargin      = windowSideMargin + edgeSideMargin                  // 0 o 4
frameOffset      = F ? bar.frameThickness : 0
dockSize (Dh)    = Config.dock.height            // 48 en todos los presets
```

- `default` ignora `dock.margin` para el borde: `edgeSideMargin = 0`. Su
  separación al monitor es sólo `frameOffset` si hay marco (Caelestiax/Manga:
  8 px; Ambxst Default: 0). No confundir `margin` con separación en `default`.
- `floating` usa `edgeSideMargin = dockMargin` (4 px) más `frameOffset` (0 en
  los presets floating, porque GNOME tiene T=0 y Aero/Liquid/Dotsquared F=false).
- `windowSideMargin` existe para sumar margen alrededor del dock flotante en
  los lados perpendiculares, pero con `margin=4` y `gapsOut=4` da 0. La reserva
  es `dockHeight = Dh + totalMargin` (`52` floating, `48` default).

**Tres temas**:

1. **`default`** (`DockContent.qml:192-389, 679-804`)
   - `cornerSize cs = (R > 0) ? R + 4 : 0`.
   - Horizontal (abajo/arriba): `width = contentWidth + 2·cs`,
     `height = contentHeight = Dh`; vertical (izquierda/derecha):
     `height = contentHeight + 2·cs`, `width = contentWidth = Dh`.
     El contenedor se centra a lo largo del borde; la separación al borde es
     `frameOffset` (0 sin marco, T con marco).
   - Máscara: rectángulo central del tamaño del contenido con las esquinas que
     miran al interior del monitor redondeadas a `rad(4)` (=R+4) y las que
     miran al borde cuadradas (0), más dos `RoundCorner` inversas de tamaño
     `cs` en las esquinas del borde. Resultado: bandeja con forma de **píldora
     superior y faldón cóncavo inferior** (o girada 90° en vertical), con
     2·cs px extra de ancho en el borde. Con R=0 (cs=0) es un rectángulo recto.
   - Fondo: `StyledRect variant: "bg"` (color `srBg`) con radios por esquina
     `rad(4)` arriba / 0 abajo (o equivalente vertical), `enableBorder: false`;
     el borde se pinta aparte con `outlineCanvas` recorriendo centro+faldón si
     `srBg.border[1] > 0` y el perfil no está en modo unified. En los presets
     `default` (Ambxst Default, Caelestiax, Manga) `srBg.border[1]` es 0, así
     que no se ve borde.
   - No tiene sombra propia: `// enableShadow: true` está comentado en
     `dockBackground` y `dockBackgroundFloating`.
2. **`floating`** (`DockContent.qml:391-400, 119-124, 143-226`)
   - Contenedor del tamaño del contenido (`width = contentWidth`, `height =
     Dh` en horizontal; `width = Dh`, `height = contentHeight` en vertical).
   - Fondo `StyledRect variant: "bg"`, `radius = rad(4)` (=R+4; 0 si R=0) en
     las cuatro esquinas, borde `srBg.border` si tiene grosor.
   - Separación al borde = `edgeSideMargin + frameOffset` = `4 + T`
     (4 px en Aero, GNOME, Liquid Glass y Dotsquared; F=false en todos salvo
     GNOME con T=0).
   - Se centra a lo largo del borde. Sin sombra propia (comentada); la sombra
     global del `visualContent` de `UnifiedShellPanel` aplica los tokens del
     tema.
3. **`integrated`** (ver §2.2; `IntegratedDock.qml`)
   - No hay ventana ni reserva de dock. `DockContent` queda oculta.
   - Alojado en el hueco flexible central de la barra horizontal (`36 px` de
     alto, botones `26×26`, iconos 18, spacing 2, padding 4) o en la columna
     central vertical (`36 px` de ancho). Fondo `variant:"bg"` con bordes
     `srBg.border` si tiene grosor y radios heredados de `BarContent`.
   - `DockContent.qml` no se usa para integrated; no aplica `dockMargin`.

### 2.5 Ventanas, compositor y sombras

- `Config.qml:3651`: `compositorRounding = compositor.syncRoundness ?
  roundness : compositor.rounding`. Todos los presets tienen `syncRoundness:
  true`, así que **el redondeo de ventanas efectivo es el `roundness` del
  tema**: 0 en Dotsquared y Retro, 14 en Liquid Glass, 16 en los demás.
- `compositorBorderSize = syncBorderWidth ? theme.srBg.border[1] :
  compositor.borderSize`; sólo Retro sincroniza (`true`, borde 1); el resto
  usa `compositor.borderSize` (2).
- `compositorShadowOpacity = syncShadowOpacity ? theme.shadowOpacity :
  compositor.shadowOpacity`; sincronizan Dotsquared, Frutiger Aero y Frutiger
  Aqua. `gapsOut` es 4 en los 9 presets.
- **Sombras reales en el shell**: `UnifiedShellPanel.qml:186-224` envuelve
  todo `visualContent` (marco, barra, dock, notch, sidebar) en
  `layer.enabled: true; layer.effect: Shadow {}`. `Shadow.qml` es un
  `MultiEffect` con `shadowOpacity`, `shadowBlur`, `shadowX/YOffset` y
  `shadowColor` del tema. Esa sombra global existe siempre (se ve si
  `shadowOpacity > 0`; Frutiger Aqua la apaga con 0). Además, los widgets de
  barra llevan `enableShadow: root.shadowsEnabled` =
  `showBackground && (!C || keepBarShadow)`, con el mismo `Shadow` del tema;
  `BarBg`/docks no llevan sombra propia (la del dock está comentada). El
  fondo de la barra no lleva sombra propia; el notch tampoco. El marco no
  añade sombra específica.

---

## 3. Presets oficiales: valores efectivos y aspecto (pregunta 3)

Los valores de `bar.json`/`dock.json` que falten en Frutiger Aero se
completan con los defaults: `pillStyle: "default"`, `frameEnabled: false`,
`frameThickness: 6`, `containBar: false`, `keepBarBorder: false`,
`keepBarShadow: false`, `hoverRegionHeight: 8`, `hoverToReveal: true`,
`showPinButton: true`, `pinnedOnStartup: true`, `availableOnFullscreen:
false`; en dock, `keepHidden: false`, `availableOnFullscreen: false`.

### 3.1 Tabla de barra y marco

| Preset | R | enableCorners | frameEnabled / frameThickness | containBar / C efectivo | pillStyle | Pos. barra | srBarBg opacity → P | Bh | Inset lateral L | Radio fondo barra | Aspecto real de la barra |
|---|---:|---|---|---|---|---|---:|---:|---:|---:|---|
| **Dotsquared** | 0 | true (sin efecto) | false / 8 (ignorado) | false / false | `squished` (sin efecto, R=0) | top | 0 → P=0 | 36 | 4 | 0 | Fondo invisible; píldoras rectas 36 px con 4 px de hueco, borde 1 px `surfaceVariant`, trama halftone. Ancho `W−8`. Sin marco ni esquinas de pantalla (R=0). |
| **Frutiger Aero** | 16 | true | false / 6 (default, ignorado) | false / false | `default` | top | 0 → P=0 | 36 | 4 | 16 (invisible) | Fondo invisible; píldoras de widget 36 px radio 16, 4 px entre ellas, cristal radial azul/verde `srBg` opacidad 0.8, borde 0. Ancho `W−8`. |
| **Frutiger Aqua** | 16 | true | false / 8 (ignorado) | false / false | `default` | bottom | 0.81 → P=4 | 44 | 4 | 16 | Franja visible abajo, ancho `W−8`, alto 44, fondo `srBarBg` radial azul 0.81, radio 16, borde 0; píldoras de widget radio 16 **con borde 2 px `#4DA1DA`**; dock integrado centrado (36 px, radio 16, borde 2 px). Sin sombra de tema (`shadowOpacity 0`). |
| **GNOME** | 16 | true | true / 0 | true / **true** | `default` | top | 1 → P=4 | 44 | **0** | 20 | Barra contenida a ancho completo `W`, pegada al borde superior, alto 44, fondo negro `background` radio 20; píldoras radio 16 del mismo negro (se funden); sin borde de barra. Marco de grosor 0: pinta sólo las esquinas exteriores (recorte de contenido radio 20). Cuñas de pantalla de 21 px (20+1 por el clamp). |
| **Liquid Glass** | 14 | true | false / 8 (ignorado; `containBar:true` no aplica) | true / **false** | `default` | top | 0 → P=0 | 36 | 4 | 14 (invisible) | Fondo invisible; píldoras de widget radio 14, 4 px de hueco, cristal radial `srBg` opacidad 0.3, borde 0. Ancho `W−8`. Sin marco. Cuñas de pantalla 18 px. |
| **Manga** | 16 | true | true / 8 | **false** / false | `default` | top | 0 → P=0 | 36 | **12** (8+4) | 16 (invisible) | Marco blanco de 8 px con recorte interior radio 20; barra flotante dentro del marco a 12 px de todos los lados, ancho `W−24`, fondo invisible, píldoras blancas radio 16 sin borde, 4 px entre ellas. Cuñas negras de 28 px (20+8). |
| **Retro** | 0 | true (sin efecto) | true / 4 | true / **true** | `default` | bottom | 1 → P=4 | 44 | 4 | 0 | Barra contenida abajo: ocupa `W−8`, `y = H−48..H−4`, fondo `srBg` halftone `surfaceBright` cuadrado, borde 1 px `surfaceTint` (keepBarBorder), padding 4; píldoras cuadradas con borde 1 px `outline`; sombra dura 0.5/blur 0/offset(1,1). Marco de 4 px, recorte radio 0, banda inferior 52 px (4+44+4). Sin cuñas de pantalla (R=0). |
| *Ambxst Default* | 16 | true | false / 8 (ignorado) | false / false | `default` | top | 0 → P=0 | 36 | 4 | 16 (invisible) | Fondo invisible; píldoras 36 px radio 16, 4 px, `srBg` sólido; sin borde. Cuñas de pantalla 20 px. |
| *Caelestiax* | 16 | true | true / 8 | true / **true** | `squished` | left | 1 → P=4 | 44 (ancho) | 8 | 20 | Barra vertical izquierda, ancho 44, alto `H−16`, fondo `surface` radio 20, padding 4; píldoras interiores radio 8 y extremos exteriores 16; marco izquierdo de 60 px (8+44+8), resto 8, recorte radio 20; cuñas 28 px. |

Notas de la tabla:

- **Margen lateral sobrante en Ambxst**:
  - 4 px por lado en Dotsquared, Frutiger Aero, Frutiger Aqua, Liquid Glass,
    Ambxst Default (flotantes sin marco).
  - 0 px en GNOME (contenida con T=0, ancho completo).
  - 4 px en Retro (banda del marco de 4 px por lado; la barra ocupa `W−8`).
  - 12 px en Manga (8 px de marco + 4 px de `outerMargin` porque no está
    contenida).
  - Caelestiax: vertical de ancho 44, con 8 px de marco a la izquierda y
    `T` de margen arriba/abajo; no hay margen lateral a lo ancho porque es
    vertical.
- **Frutiger Aqua** es el único con `showBackground = true` y
  `C = false`: franja de 44 px con padding 4. **GNOME** y **Retro** son los
  únicos con `showBackground = true` y `C = true`: barra contenida en marco.
  **Frutiger Aqua/Retro** comparten tema de dock `integrated`, pero en Aqua la
  posición configurada `bottom` cae en `center` y en Retro `left` cae en
  `start`.

### 3.2 Tabla de dock, esquinas, ventanas y sombras

| Preset | Dock theme | Pos. config → efectiva | Margin | Separación al borde | Radio fondo / `cs` | Borde fondo dock | Cuñas pantalla Cs | Marco interior | Ventanas (rounding/borde) | Sombra de tema |
|---|---|---|---:|---:|---|---|---|---|---|---|
| **Dotsquared** | floating | left → left | 4 | 4 | 0 / 0 | 1 px `surfaceVariant` | — (R=0) | — | 0 / borde compositor 2 | op .5, blur 0, offset 1,1; sync opacity sí; borde ventana comp. 2 |
| **Frutiger Aero** | floating | bottom → bottom | 4 | 4 | 20 / 0 | 0 | 20 | — | 16 / borde 2 | op .25, blur 1, offset 0,0; sync opacity sí |
| **Frutiger Aqua** | integrated (center) | bottom → integrated | 4 (no usado) | — | 16 (barra) | 2 px `#4DA1DA` (`srBg`) | 20 | — | 16 / borde 2 | op 0 ⇒ sin sombra; sync opacity sí |
| **GNOME** | floating | bottom → bottom | 4 | 4 | 20 / 0 | 0 | 21 (20+1) | T=0, radio 20 | 16 / borde 2 | op .5, blur 1, offset 0,0; sync opacity no |
| **Liquid Glass** | floating | bottom → bottom | 4 | 4 | 18 / 0 | 0 | 18 | — | 14 / borde 2 | op .5, blur 1, offset 0,0 |
| **Manga** | default | bottom → bottom | 4 (ignorado) | 8 (frameOffset) | 20 / 20 | 0 | 28 | T=8, radio 20, banda 8 | 16 / borde 2 | op .5, blur 1, offset 0,0 |
| **Retro** | integrated (start) | left → integrated | 4 (no usado) | — | 0 | 1 px `outline` (`srBg`) | — (R=0) | T=4, radio 0, banda inf. 52 | 0 / borde sincronizado 1 | op .5, blur 0, offset 1,1; sync border width sí |
| *Ambxst Default* | default | bottom → bottom | 4 (ignorado) | 0 | 20 / 20 | 0 | 20 | — | 16 / borde 2 | op .5, blur 1, offset 0,0 |
| *Caelestiax* | default | bottom → bottom | 4 (ignorado) | 8 (frameOffset) | 20 / 20 | 0 | 28 | T=8, radio 20, banda izq. 60 | 16 / borde 2 | op .5, blur 0.96, offset 0,0 |

**Cómo se ve cada barra/dock resultante y si queda margen sobrante:**

- **Dotsquared**: barra superior de píldoras rectas de 36 px, 4 px entre sí,
  fondo invisible, 4 px de aire lateral/arriba; el borde de 1 px y la trama
  halftone los aporta cada píldora. Dock flotante a la izquierda: columna de
  48 px de ancho, contenido `Σ32px + spacing4 + padding`, 4 px del borde
  izquierdo, esquinas rectas, trama halftone con borde 1 px. Sin esquinas de
  pantalla ni redondeo de ventanas.
- **Frutiger Aero**: barra superior sólo de píldoras (fondo invisible) de
  36 px alto, radio 16, 4 px de aire y 4 px entre píldoras, cristal radial
  azul-verde al 80 %. Dock flotante inferior centrado, ancho del contenido,
  48 px alto, 4 px del borde inferior, radio 20, mismo cristal radial.
  Cuñas negras de 20 px en las 4 esquinas del monitor (aunque el preset sea
  claro, el `RoundCorner` de Ambxst es negro).
- **Frutiger Aqua**: barra inferior visible de 44 px, ancho `W−8`, a 4 px del
  borde inferior y laterales, fondo radial azul translúcido 81 %, radio 16;
  todas las píldoras de widget con borde azul de 2 px. El dock integrado es
  una cápsula de 36 px de alto centrada en el hueco libre de la barra, fondo
  azul/borde 2 px, iconos de 18 y 2 px entre ellos. No hay dock suelto ni
  reserva inferior de dock. Sin sombra de tema (opacidad 0).
- **GNOME**: barra negra opaca de 44 px a ancho completo (sin margen lateral
  ni superior), radio 20 en el fondo de barra; las píldoras interiores son
  negras radio 16 y se funden visualmente con la franja. El marco de grosor 0
  y las cuñas de 21 px dejan esquinas negras redondeadas en el monitor. Dock
  flotante inferior centrado, 4 px sobre el borde, 48 px alto, radio 20,
  negro, sin borde. Ventanas redondeadas a 16.
- **Liquid Glass**: barra superior de píldoras transparentes (cristal radial
  al 30 %), 36 px alto, radio 14, 4 px de aire/separación; `containBar: true`
  no hace nada porque no hay marco. Dock flotante inferior a 4 px, radio 18,
  fondo `srBg` al 30 %, sin borde. Cuñas de 18 px. Ventanas a 14.
- **Manga**: marco blanco de 8 px rodeando toda la pantalla con recorte
  interior de radio 20; la barra flota 12 px dentro del marco (8+4), ancho
  `W−24`, 36 px de alto, píldoras blancas radio 16 sin borde, 4 px entre
  ellas. Dock `default` inferior centrado: 48 px de alto, ancho contenido +
  40 px (dos faldones de 20), 8 px por encima del borde físico (apoyado en el
  borde interior del marco), esquinas superiores radio 20 y faldones
  cóncavos inferiores radio 20; fondo blanco. Cuñas negras de 28 px en las
  esquinas exteriores del marco.
- **Retro**: marco `surfaceBright` halftone de 4 px en todo el perímetro, con
  esquinas cuadradas (R=0, sin cuñas de pantalla); abajo la banda mide 52 px
  (4+44+4) y contiene la barra contenida de 44 px de alto y `W−8` de ancho,
  a 4 px de cada borde de esa banda. Barra y píldoras cuadradas con borde
  1 px (`surfaceTint` en barra, `outline` en píldoras), sombra dura 1,1 sin
  blur. Dock integrado cuadrado de 36 px al **inicio** del hueco central
  (mapeo `left`→`start`), borde 1 px. Ventanas cuadradas.
- **Ambxst Default / Caelestiax**: mismos patrones con R=16 y sin borde; el
  dock `default` inferior tiene 48 px alto, ancho contenido+40, esquinas
  superiores radio 20 y faldones inferiores radio 20; Caelestiax añade marco
  de 8 px, barra vertical izquierda de 44 px y `pillStyle: squished`
  (extremos exteriores 16, interiores 8).

---

## 4. Cómo replicar estas formas en Kabuto Shell (pregunta 4)

### 4.1 Diagnóstico del estado actual de Kabuto

> **Actualizado tras los cambios recientes:** la geometría de barra, las
> esquinas de pantalla y los perfiles ya no son los de la primera revisión.
> Se conserva el análisis de Ambxst de arriba como referencia.

- Métricas (`theme/Theme.qml`): `barHeight = 40`, `dockHeight = 52`,
  `shadowPad = 12`, `padH = 14`, `barWidthFrac = 0.88` (configurable 55–100 %
  en `BarDockPanel`), `radius = R`, `radiusTop = R + 2`,
  `radiusSmall = max(R−4,4)`, `radiusLarge = R + 4`,
  `radiusPill = round(R·0.75)`, `screenCornerColor = shadowColor`.
- Barra (`modules/bar/Bar.qml`):
  - La `PanelWindow` cubre todo el monitor (`margins` 0); `sideMargin =
    round(W · (1 − barWidthFrac) / 2)`; a 1920 con 0.88 da **115 px**.
  - `shapeSideInset` es **0**: `lip`, `contained` y `pill` comparten el mismo
    ancho visible `W − 2·sideMargin` centrado (en Modo Marea, 100 %). No hay
    sangrías laterales de 6 % + 48 px ni 18 px.
  - `shapeEdgeInset`: `lip` 0; `pill` 4; `contained` 4 o
    `min(barFrameBorderWidth,4)` si hay marco fino (`thinContainedFrame`).
  - `compactEdgePadding = 8`: en `contained`/`pill` los extremos del carril
    se separan `sideMargin + 8` y `verticalEndMargin = 8`; en `lip` se
    conserva `sideMargin + radiusTop + padH` (y `padH + radiusTop` en
    vertical). Ya no se suma `shadowPad` al margen de contenido no-labio.
  - `barRadius`: `lip` `R`; `contained` `R === 0 ? 0 : min(R,12)`; `pill`
    `R === 0 ? 0 : round(barHeight/2)` (20 en Kabuto).
  - El trazado de labio `GlassPath` dibuja borde pegado al filo con dos cuñas
    cóncavas `rt = R+2` y esquinas convexas `rb = R` solo para `lip` con
    superficie sólida (`classicBar`); si la superficie `lip` es degradado/
    halftone se dibuja con `StyledSurface` y `lipPath`. Los perfiles con
    `corners === "cut"` no pasan por `classicBar` por `Theme.corners` (ver
    pendiente en `analysis-ryoku-shapes.md`).
  - `bar.frame` **no** dibuja un marco perimetral: solo activa
    `barFrameOverlay` (un `Rectangle` de borde de hasta 4 px) cuando la
    superficie no trae borde propio. `bar.pillStyle`/`bar.contain`/
    `bar.squished` existen en `StyleProfiles.js` pero ningún QML de Kabuto los
    lee hoy (solo `shape`, `showBorder`, `frame`, `frameThickness`,
    `showShadow`; la posición efectiva sale de `ShellLayout`, no de
    `bar.position`). `shadowPad` sigue siendo aire de la ventana/sombra en el
    eje corto, no del ancho visible.
- Dock (`modules/dock/Dock.qml`):
  - `classicDock = variant === "default" && dockSurfaceKind === "solid"`.
    Usa `Shape`/`GlassPath` con `rt = R` (borde interior) y `rb = R+2`
    (borde pegado al filo), sobre `contentClip.width` = `dockWidth +
    2·shadowPad` (el cristal mide 24 px más que `dockWidth`, que es el ancho
    que usa la máscara/hitbox) y alto `dockHeight = 52`.
  - `floatingDock`: `floatingLift = clamp(margin+2, 6, 10)` y
    `dockSurfaceInset = misma`; para margen 4 da 6, no 4; la superficie
    flotante se encoge `2×inset` en X y `insetY=2` en Y, radio
    `min(dockHeight/2, R+4)`.
  - `integrated`: **no implementado dentro de la barra**. En `Dock.qml` no
    es `classicDock` ni `floatingDock`, así que cae en `StyledSurface` con
    `inset 0`, radio `R`, pegado al borde: sigue siendo un dock pegado al
    filo, no una cápsula dentro de la barra. `Bar.qml` no menciona
    `integrated` ni `Theme.dockVariant`.
- Esquinas y chrome de pantalla:
  - **Esquinas de pantalla implementadas** en `modules/corners/ScreenCorners.qml`
    y `ScreenCorner.qml`: una `PanelWindow` overlay por monitor, sin entrada
    (`focusable: false`, `mask` 0×0, `ExclusionMode.Ignore`,
    `WlrLayer.Overlay`), cuatro cuñas inversas de `Theme.roundness + 4`
    cuando `Theme.roundness > 0 && !Theme.cutCorners`, color
    `Theme.screenCornerColor` (nunca hex), ocultas si hay ventana a pantalla
    completa en esa pantalla. Se persisten en `ThemeStyle.screenCorners`
    (por defecto `true`) y se activan en `FormaPanel`; `shell.qml` monta una
    por pantalla.
  - **No hay marco perimetral** (`frame.enabled`/`ScreenFrameContent`) ni
    filetes inversos de dock `default`; `bar.frame` no tiene relación con
    `ScreenFrame`.
  - `StyledSurface` ya dibuja `chamferPath` (cut), `roundedPath` y `lipPath`,
    y expone overrides de borde (`borderWidth`/`borderColor`); las esquinas de
    los controles que aún usan `Rectangle { radius }` no son cut-aware.
- Ventanas: Kabuto ya tiene `caparazon-wm window-style` (niri:
  `geometry-corner-radius`, `gaps`, `borderWidth`, etc.) y un radio por
  defecto 12 en `integration/niri/config.d/30-window-rules.kdl`. No hay
  sincronización automática con `Theme.roundness` todavía.

### 4.2 Modelo de datos propuesto (sin romper perfiles actuales)

Separar en cada perfil de `theme/StyleProfiles.js`:

```js
// Ya existentes / reinterpretados con reglas de §4.3
roundness: R,                 // 0..20; R=0 también apaga esquinas de pantalla
corners: "round" | "cut",     // "cut" = chaflán Kabuto (Lithic); no existe en Ambxst
screenCorners: true | false,  // equivale a enableCorners de Ambxst (solo con R>0 y !cut)
frame: {                      // NUEVO: marco perimetral Ambxst, distinto del borde actual
    enabled: false,
    thickness: 0,
    containBar: false,
    colorRole: "bg"
},
bar: {
    shape: "lip" | "contained" | "pill",
    height: 40,               // 40 Kabuto; 44 franja Ambxst; 36 solo módulos
    margin: 4,                // outerMargin de barra flotante (Ambxst 4)
    radiusOffset: 0,          // 0 flotante, 4 contenida; "capsule" opcional en override pill
    transparent: true,        // srBarBg.opacity < 0.01 -> sin franja, módulos con fondo propio
    pillStyle: "default" | "squished",
    position: "top" | "bottom" | "left" | "right",
    showBorder: false, showShadow: false, keepBorder: false, keepShadow: false
},
dock: {
    variant: "default" | "floating" | "integrated",
    position: "bottom" | "left" | "right" | "top",
    height: 52,               // 52 Kabuto; 48 Ambxst
    iconSize: 24, spacing: 4, margin: 4,
    radiusOffset: 4           // dock activo: rad(4); no se usa en integrated
}
```

Compatibilidad: el `bar.frame` booleano actual se usa como pista de borde en
Kabuto (`barFrameOverlay`). Para no convertir por accidente Adwaita, Fluent o
Lithic en marcos perimetrales, **no reutilizar el booleano actual**: el marco
perimetral va en `frame.enabled`/`frame.containBar` o en un campo nuevo
`perimeterFrame`. El override de forma `contained`/`pill`/`lip` de
`ThemeStyle` sigue mandando sobre `bar.shape`. En la propuesta original se
planteaba no añadir el 6 % de `barWidthFrac` salvo en `lip`; **el estado actual
de Kabuto sí mantiene `barWidthFrac` en las tres formas** (ver §4.1 y §4.3).

### 4.3 Geometría maestra propuesta para Kabuto

> **Nota de estado:** esta sección conserva la geometría objetivo de Ambxst
> como referencia de diseño. Kabuto ya corrigió las sangrías dobles y el
> `edgeMargin` no-labio, pero mantiene la misma anchura fraccional en las tres
> formas; la adopción de `W − 2·inset` en `contained`/`pill` queda como
> alternativa explícita a decidir con tests.

Mantener `shadowPad = 12` como aire **sólo para la sombra**; nunca debe
formar parte del ancho visual ni iterarse en los márgenes de los módulos.
Definir en `Theme.qml`:

```
rad(o) = R > 0 ? max(R + o, 0) : 0        // idéntico a Ambxst
T      = frame.enabled ? clamp(round(frame.thickness), 0, 40) : 0
C      = frame.enabled && frame.containBar
M      = bar.margin                        // 4 por defecto (Ambxst)
P      = bar.transparent ? 0 : 4           // padding interior de franja
Bh     = bar.height                        // 40 Kabuto / 44 o 36 Ambxst
Dh     = dock.height                       // 52 Kabuto / 48 Ambxst
```

#### Barra por forma (coordenadas de monitor, sin `shadowPad`)

| Forma | Condición | Inset al filo | Inset lateral | Ancho | Alto | Radio de fondo | Superficie |
|---|---|---|---:|---:|---:|---:|---|
| **lip** | clásica Kabuto | 0 | `round(W·(1−barWidthFrac)/2)` (slider actual; 0 si 100 %) | `W·barWidthFrac` | `Bh` (40) | `GlassPath`: `rt=rad(2)`, `rb=rad(0)` | `StyledSurface variant "bar"` con `lip: true` o `GlassPath` sólido. Sin marco. |
| **contained** | `frame.enabled && C` (GNOME, Retro) | `T` | `T` | `W − 2T` | `Bh` (44 objetivo) | `clamp(rad(4), 0, Bh/2)` (GNOME 20, Retro 0) | Franja `variant "bar"` con padding `P`; marco perimetral §4.4; borde sólo si `keepBorder`/surface border. |
| **contained** | `frame.enabled && !C` (Manga) | `T + M` | `T + M` | `W − 2(T+M)` | `Bh` (36/40) | `rad(0)` (16) | Franja transparente/módulos; marco perimetral de grosor `T`; sin expansión en el lado de la barra. |
| **contained** | sin marco (Kabuto Adwaita/Lithic) | 6 | **0** | `W` | 40 | `min(rad(0),12)` o `rad(0)` según perfil | Franja completa sin espacios laterales; borde del perfil. |
| **pill** | flotante sin marco (Dotsquared, Aero, Aqua, Liquid Glass) | `M` (4) | `M` (4) | `W − 2M` (= `W−8`) | `Bh` (36 módulos / 44 franja) | por perfil: `rad(0)` (Ambxst: 16/14/0) o `Bh/2` si el override pide cápsula pura | Si `bar.transparent`: sin franja; cada módulo `StyledSurface variant "bg"` con padding/gap 4 y radios de §4.3.1. Si hay franja (Frutiger Aqua): `variant "bar"`, radio `rad(0)`, padding `P`. |
| **pill** | con marco y `!C` (si se elige pill para Manga) | `T+M` | `T+M` | `W−2(T+M)` | `Bh` | `rad(0)` | Igual que contained sin contener. |

Reglas clave para cumplir «sin espacios sobrantes a los lados»:

1. Para `contained` y `pill`, **eliminar `barWidthFrac` de la fórmula del
   ancho** (o aplicar el slider sólo a `lip`). El ancho es
   `W − 2·insetLateral`, con `insetLateral` de la tabla. Nada de
   `0.06·W` ni `max(48, 0.06·W)` añadido encima.
2. `edgeMargin` de los carriles deja de sumar `shadowPad + radiusTop + padH`
   por defecto: dentro de la franja, el primer/último módulo se separa sólo
   `P` (4 px) del borde interior de la superficie; el aire de sombra vive
   fuera de la ventana visible y no cuenta como margen de contenido.
3. Para una franja `contained` sin marco, el inset lateral es 0 (el borde de
   la forma contenida toca los laterales del monitor); el inset al filo es
   6 px. Si se prefiere el aspecto Ambxst «floating» sin marco, usar `pill`
   con `M=4`.
4. El alto recomendado para los perfiles Ambxst es el exacto: `44` con franja
   (padding 4 + contenido 36) y `36` sin franja; Kabuto puede conservar 40
   como métrica base si no quiere cambiar la altura táctil, pero entonces los
   módulos de 36 px se centran con 2 px arriba/abajo dentro de la franja y el
   ancho/inset siguen siendo exactos. No mezclar `shadowPad` en `Bh`.

##### 4.3.1 Modo módulos (`srBarBg.opacity = 0`)

Cuando el perfil tiene `bar.transparent: true` (Dotsquared, Frutiger Aero,
Liquid Glass, Manga; y Ambxst Default si se conserva), Kabuto debe reproducir
la barra de píldoras de Ambxst en vez de una sola pieza:

- La franja de barra no se pinta (ni borde ni sombra de franja).
- Cada módulo/píldora se envuelve en `StyledSurface variant: "bg"` (la
  superficie `bg` de Kabuto es el `srBg` de Ambxst) con el color/degradado/
  halftone/borde del perfil. Alto de píldora `Bh` (36) o `Bh−4` si se
  mantiene barra de 40 centrada; padding interior del chip 4–8 px según
  módulo.
- Separación entre píldoras: **4 px** (`Row.spacing: 4`).
- Radios por posición, con `outer = rad(0)` e
  `inner = pillStyle === "squished" ? rad(0)/2 : rad(0)`:
  - primera píldora: esquinas hacia el exterior `outer`, hacia dentro `inner`;
  - intermedias: todas `inner`;
  - última: hacia dentro `inner`, hacia fuera `outer`;
  - en vertical, lo mismo en eje superior/inferior.
  Con `R=0` (Dotsquared), todo 0 y el `squished` no se nota; con
  `R=16/14`, las píldoras quedan como en Aero/Liquid Glass.
- Con `bar.pillStyle: "default"` todas las píldoras tienen radio R; el hueco
  de 4 px sigue existiendo (no es un radio 0).
- Los módulos con ancho `fillWidth` (p. ej. reloj centrado) se alinean por
  carriles como ahora, pero los márgenes de los extremos son `M` (4 px) más
  el padding interno, no `M + 0.06W`.

##### 4.3.2 Modo franja (`srBarBg.opacity > 0`)

Frutiger Aqua, GNOME y Retro (y Kabuto clásico): se pinta una franja
`StyledSurface variant "bar"` con padding 4. Opcionalmente, para máxima
fidelidad, los widgets con borde propio de `srBg` (Frutiger Aqua borde 2,
Retro borde 1) pueden llevar su `StyledSurface variant "bg"` de fondo con
radio por posición; donde el color coincide con la franja (GNOME/Retro) el
efecto es indistinguible de la franja única. La franja de GNOME usa
`variant "bar"` (negro), radio `rad(4)=20`, sin borde; la de Retro usa
`variant "bar"` con halftone `surfaceBright`, radio 0 y borde 1 px
`surfaceTint` (porque `keepBorder` es true); la de Frutiger Aqua usa
`variant "bar"` radial azul 0.81, radio 16, sin borde, con padding 4.

### 4.4 Marco perimetral, esquinas de pantalla y ventanas (réplica de Ambxst)

1. **Marco perimetral (`frame.enabled`)**:
   - Dibujar por pantalla un anillo con recorte interior:
     - `top/Bottom/left/right` de la tabla §2.3 (con `T`, expandido en el lado
       de la barra por `T + Bh + T` si `C`), radio interior `rad(4)`,
       relleno `Theme.surfaces.bg` (o `frame.colorRole`), sin borde.
     - Con `T = 0` y `frame.enabled` (GNOME) reproducir el efecto de Ambxst:
       el recorte interior es la pantalla entera redondeada `rad(4)` y la
       máscara invertida pinta las cuatro esquinas exteriores con el color de
       fondo; opcionalmente puede omitirse si las cuñas de esquina ya pintan
       esas esquinas (visualmente equivalente si el color coincide).
   - **Reservas**: sustituir la reserva actual de barra/dock por una reserva
     por lado que sume el marco:
     ```
     top    = T + (C && barPos=="top"    ? Bh + T : 0) + (dock standalone arriba  ? Dh + gapDock : 0)
     bottom = T + (C && barPos=="bottom" ? Bh + T : 0) + (dock standalone abajo   ? Dh + gapDock : 0)
     left   = T + (C && barPos=="left"   ? Bw + T : 0) + (dock standalone izq.    ? Dh + gapDock : 0)
     right  = T + (C && barPos=="right"  ? Bw + T : 0) + (dock standalone der.    ? Dh + gapDock : 0)
     ```
     donde `gapDock = dockMargin` (4) si el dock es `floating`, `0` si es
     `default` (su borde ya queda dentro del marco con `frameOffset = T`),
     y no se añade nada si es `integrated`. Usar 4 ventanas de reserva
     transparentes por pantalla (como Ambxst) o una sola zona exclusiva por
     lado; no sumar dos zonas exclusivas distintas en el mismo borde si el
     compositor las trata como máximo en vez de suma.
   - **Orden de capas**: Kabuto tiene hoy `PanelWindow` separados para barra y
     dock. Un marco perimetral y las cuñas deben quedar **por debajo** de
     barra/dock y **por encima** de las ventanas. La forma robusta es una
     única ventana overlay por pantalla (patrón `UnifiedShellPanel` de
     Ambxst, reescrito en Kabuto) con `ScreenFrame` z=1, barra z=2, dock z=3,
     esquinas z=4; si se mantienen ventanas separadas, dibujar el marco en
     tiras de borde que no se solapen con la barra/dock y crear la ventana de
     marco antes que las de barra/dock, verificando stacking en KWin y niri.
   - **Fullscreen**: ocultar marco/cuñas cuando haya ventana a pantalla
     completa (Ambxst pone `thickness = 0` y oculta `ScreenCorners`); reutilizar
     el servicio de ventanas/estado existente o, como mínimo, `visible:
     !fullscreen` en la capa de chrome.

2. **Cuñas de esquina (`screenCorners` = `enableCorners` de Ambxst)**:
   - Activas sólo si `screenCorners === true && corners === "round" &&
     R > 0` (con `cut` o `square`/R=0, off).
   - Ventana overlay por pantalla: `anchors` a los 4 bordes, `color:
     "transparent"`, `WlrLayershell.layer: Overlay`, `exclusionMode: Ignore`,
     `mask: Region { item: null }`, sin foco. En KDE/niri de Kabuto usar la
     misma capa overlay que el resto del chrome.
   - Cuatro `Shape`/`Canvas` originales con la misma geometría de cuña
     inversa descrita en §2.3: cuadrado `Cs × Cs` en cada esquina física;
     `Cs = rad(4) + T` (recomendado unificar `T` con el marco; si se quiere
     clonar el bug de GNOME, `Tsc = max(1, T)` sólo para `Cs`, pero mejor
     `Cs = rad(4) + T`).
   - Color: no hardcodear `#000000` (norma de Kabuto). Añadir al perfil
     `screenCorners.color: "background" | "shadow"` y resolverlo con
     `Theme.m3Background`/`Theme.shadowColor`; para igualar exactamente a
     Ambxst usar negro (`shadowColor`/token `scrim`), para integrarlo con
     temas claros usar `m3Background` (Manga blanco, OLED negro). Documentar
     la diferencia.
   - No interceptar clic (`mask` vacío) y ocultar cuando la barra/dock estén
     en modo Marea o haya fullscreen.

3. **Filetes inversos del dock `default` y del notch**:
   - El dock `default` de Kabuto debe dejar de ser un `GlassPath` genérico y
     pasar a una silueta propia: rectángulo del contenido con esquinas
     interiores `rad(4)` + dos cuñas inversas de radio `rad(4)` en el borde
     del monitor, con `2·rad(4)` de ensanchamiento en el eje paralelo al
     borde. `cornerSize = rad(4)` (0 si R=0). El dock `floating` usa
     rectángulo redondeado `rad(4)` y el `integrated` usa los radios de
     píldora de la barra.
   - El notch (si se toca en otra fase) puede reutilizar la misma función de
     cuña inversa para el tema default: cuerpo con radio `rad(20)` abierto o
     `rad(4)` cerrado y cuñas laterales de `rad(4)`.

4. **Ventanas**:
   - Kabuto ya tiene `caparazon-wm window-style --set cornerRadius=N`
     (niri `geometry-corner-radius`; rango 0–64). Sincronizar el radio de
     ventana con `Theme.roundness`/`shapeCorners`: `round` → `R`; `square` →
     0; `cut` → 0 (niri no tiene chaflán; no fingir uno). Hacerlo desde el
     CLI/servicio, no escribiendo KDL desde QML (regla del repo).
   - Para que el marco y las ventanas encajen sin escalón: Ambxst usa
     `gapsOut = 4` y `innerRadius = R + 4`; la relación concéntrica es
     `radio_ventana = radio_recorte_marco − gapsOut`. En Kabuto, si el
     marco está activo, usar `innerRadius = rad(gapsOut)` (4 si se adopta
     `gapsOut=4` para perfiles Ambxst; si se mantiene el `gaps` 16 actual de
     niri, el recorte debería ser `R+16` o reducir `gapsOut` a 4 con
     `window-style --set gaps=4` para esos perfiles). En KWin el radio de
     ventana depende de la decoración/KWin, no de la shell; documentarlo y
     dejar el marco de la shell como aproximación.

### 4.5 Mapeo recomendado por perfil en Kabuto

Valores objetivo; `Bh` 40 se conserva si no se quiere cambiar la métrica
táctil de Kabuto, pero las fórmulas de inset/radio son las de Ambxst. Para los
perfiles Ambxst se propone usar los altos exactos 44 (franja) / 36 (sólo
módulos) y `Dh=48` salvo que se prefiera mantener 40/52 por compatibilidad.
**Estado actual:** Kabuto mantiene 40/52 y `barWidthFrac` en las 3 formas;
las cuñas de pantalla (`screenCorners`) ya están activas por defecto en
perfiles redondos con R > 0 (`ThemeStyle.screenCorners`), con tamaño
`roundness + 4` (20 px para R=16), color `Theme.screenCornerColor`.

| Perfil | R | corners / screenCorners | Barra (shape, marco, contain, T) | Inset barra / alto | pillStyle / modo | Dock (variant, pos, margen) | Notas de forma |
|---|---:|---|---|---|---|---|---|
| `kabuto` | 16 | round / off (opt-in) | `lip`, sin marco | `barWidthFrac` actual (slider); 40 | franja sólida; `default` | `default`, bottom, margin 4 (clásico Kabuto) | Conserva labio `GlassPath` y dock clásico; sin espacios laterales extra si el usuario sube el ancho a 100 %. |
| `dotsquared` | 0 | round (recto) / off | `pill`, sin marco, módulos | 4 / 36–40 | `squished` (R=0), módulos `bg` con borde 1 | `floating`, left, margin 4 | Radio 0 en todo; barra `W−8`; dock 48 alto, 4 px del borde; ventanas 0; sin cuñas. |
| `frutiger-aero` | 16 | round / **on** | `pill`, sin marco, módulos | 4 / 36–40 | `default`, módulos `bg` cristal radial .8 | `floating`, bottom, margin 4 | Fondo de barra transparente; píldoras radio 16 y 4 px de hueco; dock radio 20; cuñas 20; ventanas 16. |
| `frutiger-aqua` | 16 | round / **on** | `pill`, sin marco, franja visible, pos. bottom | 4 / 44 | `default`, franja `bar` + widgets `bg` borde 2 | `integrated`, bottom→**center**, margen 4 no usado | Quitar el `lip` actual; franja de 44 px radio 16 abajo; dock integrado de 36 px con iconos 18/spacing 2 y borde 2 px centrado; sombra 0; cuñas 20; ventanas 16. |
| `gnome` | 16 | round / **on** | `contained`, `frame.enabled=true`, `containBar=true`, T=0 | 0 / 44 | `default`, franja `bar` negra | `floating`, bottom, margin 4 | Barra ancho completo, radio 20, alto 44, borde 0; marco T=0 pinta esquinas; cuñas 20 (o 21 si se replica el clamp); dock radio 20 a 4 px; ventanas 16. |
| `liquid-glass` | 14 | round / **on** | `pill`, sin marco (`containBar:true` **no** se traduce a contained porque F=false), módulos | 4 / 36–40 | `default`, módulos `bg` cristal radial .3 | `floating`, bottom, margin 4 | Radio 14 en píldoras; dock radio 18 a 4 px; cuñas 18; ventanas 14; sin borde. |
| `manga` | 16 | round / **on** | `contained`, `frame.enabled=true`, `containBar=false`, T=8 | 12 / 36–40 | `default`, módulos `bg` blancos | `default`, bottom, margin 4 (borde 0 + frameOffset 8) | Marco blanco 8 px, recorte radio 20; barra flotante a 12 px; dock `default` con faldones de 20 px (cs=20) a 8 px del borde físico; cuñas 28; ventanas 16. |
| `retro` | 0 | round (recto) / off | `contained`, `frame.enabled=true`, `containBar=true`, T=4, pos. bottom | 4 / 44 | `default`, franja `bar` halftone + widgets `bg` borde 1 | `integrated`, left→**start**, margen 4 no usado | Cuadrado; marco 4 px, banda inferior 52 px; borde barra `surfaceTint` 1, widgets `outline` 1; sombra dura 1,1 blur 0; dock integrado 36 px cuadrado al inicio del hueco central; ventanas 0; sin cuñas. |
| `lithic` | 0 | **cut** / off | `contained` sin marco | 6 / 0 laterales; 40 | módulos/franja según perfil | `floating`, bottom, margin 6–8 | Chaflán 45° 8 px en `StyledSurface`; sin cuñas ni faldones redondeados; ventanas 0 (niri no tiene chaflán). |
| `material` | 24 | round / off | `pill`, sin marco | 4–6 / 40 | franja | `floating`, bottom, margin 6 | Mantener cápsula Kabuto (`radiusOffset: capsule` o `roundness` acotado) para su identidad Material; sin herencia del 6 %. |
| `adwaita` | 12 | round / off | `contained` sin marco | 6 / 0 laterales; 40 | franja | `floating`, bottom, margin 6 | Radio contenido ≤12; sin espacios laterales; sin marco perimetral (no confundir `bar.frame` actual con `frame.enabled`). |
| `fluent` | 8 | round / off | `pill`, sin marco | 4–8 / 40 | franja | `floating`, bottom, margin 6–8 | Radio 8; borde fino del perfil; sin cuñas. |

Notas de mapeo:

- **Dónde estaba el fallo de espacios**: en la revisión anterior, los
  perfiles `contained` (GNOME, Manga, Retro, Adwaita, Lithic) y `pill`
  (Dotsquared, Liquid Glass, Material, Fluent) heredaban el 6 % de
  `barWidthFrac` y encima sumaban `shapeSideInset` (6 % + 48 px o 18 px).
  Kabuto ya fijó `shapeSideInset = 0`, `shapeEdgeInset` 0/4 y
  `compactEdgePadding` 8; conserva `barWidthFrac` (0.88) en las tres formas.
  La tabla anterior describe la alternativa Ambxst, donde el margen lateral
  es `0` (contenida a ancho completo), `T` (contenida en marco), `T+4` (marco
  sin contener) o `4` (flotante).
- **Dotsquared y Retro** tienen `roundness 0`: cualquier fórmula `rad(offset)`
  debe devolver 0 (no convertir `rad(4)` en 4). En Retro el marco de 4 px no
  redondea nada, sólo dibuja banda y reserva; las cuñas de pantalla están
  apagadas por R=0.
- **GNOME**: con T=0, la barra va de `x=0` a `W` y de `y=0` a 44; el marco
  sólo pinta las esquinas exteriores. No añadir margen de 4 px por ser
  `contained`: `C=true` implica `outerMargin=0` en Ambxst.
- **Frutiger Aqua**: la franja visible abajo es `pill` (rectángulo redondeado
  con `rad(0)=16`), no `lip`; su dock es integrado (centrado), no un dock
  inferior suelto.
- **Manga**: `containBar` es false en Ambxst; el marco existe pero la barra
  flota 8+4=12 px dentro. No convertir Manga en `containBar=true` ni usar
  `frameThickness=0` (Kabuto actual tiene 2 y `contain=true`; Ambxst tiene 8 y
  `contain=false`).
- **Liquid Glass**: aunque el perfil actual de Kabuto tenga `contain:true`,
  Ambxst tiene `frameEnabled:false`, así que `containBar` no tiene efecto; la
  barra es flotante de 4 px con píldoras radio 14.
- **Overrides de Forma**: si el usuario fuerza `contained` en un perfil sin
  `frame.enabled`, aplicar la regla «sin marco» (inset superior 6, lateral 0,
  radio de perfil/contento) sin heredar el 6 % de ancho; si fuerza `pill`,
  inset 4 en todos lados y radio de perfil (o cápsula si el override lo pide
  explícitamente). `square` pone `roundness=0` y apaga `screenCorners`;
  `cut` mantiene chaflán y apaga cuñas/faldones redondeados; `round` en un
  perfil R=0 sube a 16 como ya hace `applyShape`.

### 4.6 Orden de implementación sugerido (estado y pendientes)

1. **Datos y helpers** (parcial): `StyleProfiles.js` ya tiene `pillStyle`,
   `frame`, `frameThickness`, `contain`, `squished`, `screenCorners` en
   `ThemeStyle`; faltan exponer `Theme.radiusOf(offset)`/marco perimetral y
   separar `bar.frame` actual (borde) de `frame.enabled` (perimetral).
2. **Barra** (geometría base corregida): ya no hay `shapeSideInset` doble ni
   `shadowPad`/`radiusTop` en `edgeMargin` no-labio; las tres formas usan
   `barWidthFrac` centrado, `shapeEdgeInset` 0/4 y `compactEdgePadding` 8.
   Pendiente: decidir si se adopta la fórmula Ambxst `W − 2·inset` en
   `contained`/`pill` (hoy no; requiere cambiar contrato/tests), e implementar
   modo módulos (`transparent` + `pillStyle`) si se desea.
3. **Dock** (pendiente): redibujar `default` con silueta de faldón inverso
   (`rad(4)` + `RoundCorner`/`Shape` propio) y borde unificado; corregir
   `floating` para que la superficie mida `dockWidth` (sin incluir
   `shadowPad`), `gap = margin` exacto y `radius = rad(4)`; implementar
   `integrated` en el hueco central de la barra con `bar`/`dock` surface y
   ocultar la ventana `Dock`/reserva cuando esté activo.
4. **Chrome de pantalla** (parcial): `ScreenCorners` ya existe (overlay por
   monitor, cuñas `roundness + 4`, color `Theme.screenCornerColor`, gate de
   fullscreen y `ThemeStyle.screenCorners`). Faltan `ScreenFrame` perimetral
   (geometría §4.4), reservas por lado y sincronizar ventanas vía
   `caparazon-wm window-style` (niri), documentando KWin.
5. **Contratos/tests** (parcial): los tests de barra ya fijan la geometría
   actual (`test_bar_dock_surfaces.py`, `test_bar_horizontal_centering.py`,
   `test_marea_mode.py`, `test_screen_corners.py`). Cualquier cambio de
   fórmula (incluida la alternativa Ambxst) debe actualizar esos tests
   deliberadamente y añadir casos puros (radios, insets, `rad(4)` con R=0,
   faldones, reservas y mapeo de perfiles) sin levantar la shell real, según
   `AGENTS.md`.

---

## Anexo A. Archivos de Ambxst revisados

- Configuración: `config/defaults/{theme,bar,dock,notch,compositor}.js`,
  `config/Config.qml` (adaptadores de theme/bar/dock y
  `compositorRounding`), `modules/services/PresetsService.qml`,
  `assets/presets/*/{theme,bar,dock,notch,compositor}.json`.
- Forma y chrome: `modules/bar/{Bar,BarContent,BarBg,BarBgShadow,
  IntegratedDock,IntegratedDockAppButton}.qml`,
  `modules/bar/workspaces/Workspaces.qml`,
  `modules/bar/{ControlsButton,ToolsButton,PowerProfileSelector}.qml`,
  `modules/bar/clock/Clock.qml`, `modules/bar/systray/SysTray.qml`,
  `modules/widgets/{dashboard/LauncherButton,presets/PresetsButton,
  powermenu/PowerButton}.qml`, `modules/components/{ToggleButton,StyledRect,
  Shadow,BgShadow}.qml`,
  `modules/dock/{Dock,DockContent,DockAppButton}.qml`,
  `modules/frame/{ScreenFrame,ScreenFrameContent}.qml`,
  `modules/corners/{RoundCorner,ScreenCorners,ScreenCornersContent}.qml`,
  `modules/notch/{Notch,NotchContent}.qml`,
  `modules/shell/{UnifiedShellPanel,ReservationWindows}.qml`,
  `modules/theme/Styling.qml`, `modules/theme/Colors.qml`,
  `modules/services/{CompositorConfig,CompositorTomlWriter}.qml`,
  `modules/widgets/dashboard/controls/{ThemePanel,ShellPanel}.qml`,
  `shell.qml`.
- Kabuto revisado: `theme/{Theme,ThemeStyle,ShellLayout,BarLayout}.qml`,
  `theme/StyleProfiles.js`, `components/{StyledSurface,HoverChip}.qml`,
  `modules/bar/{Bar,BarModuleSlot,LauncherButton,BarSmartHide}.qml/.js`,
  `modules/dock/{Dock,DockApp,DockFit,DockSmartHide}.qml/.js`,
  `modules/secondmenu/{FormaPanel,AppearancePanel,StyleProfilesPanel,
  BarDockPanel}.qml`, `integration/bin/caparazon-wm.py` (window-style),
  `integration/niri/config.d/30-window-rules.kdl`,
  `docs/{style-references,theme-application-ambxst,ambxst-survey}.md`,
  tests de forma/perfiles.

## Anexo B. Trampas y discrepancias encontradas

1. **`barColor` no se usa**: cualquier conclusión basada en `barColor` es
   falsa; la superficie real es `srBarBg`/`srBg`.
2. **`enableCorners` no controla los radios**: con `roundness = 16` y
   `enableCorners = false`, la barra, dock, notch, popup y marco siguen
   redondeados; sólo desaparecen las cuatro cuñas de monitor.
3. **Dock `default`/notch ignoran `enableCorners`**; el marco también.
4. **`BarBg` tiene una condición imposible** para sus esquinas adjuntas, y
   `BarBgShadow` no se instancia.
5. **Clamp asimétrico de `frameThickness`**: `ScreenFrameContent` 0–40,
   `ScreenCornersContent` 1–40, `BarContent`/`DockContent` sin clamp. GNOME
   (T=0) produce `Cs = 20 + 1 = 21`.
6. **`ScreenFrame.qml` no es la implementación activa** (usa 44 fijo para la
   barra); la activa es `ScreenFrameContent` dentro de `UnifiedShellPanel`,
   con `barSize` real.
7. **`Dock.qml` está desactivado** (`model: []`); todo el dock activo es
   `DockContent` dentro de `UnifiedShellPanel`.
8. **El dock `default` no tiene sombra propia** (`enableShadow` comentado);
   la sombra visible es la capa global `Shadow` de `visualContent`, más las
   sombras opcionales de widgets de barra.
9. **Kabuto actual no implementa `integrated` dentro de la barra**: el perfil
   lo declara, pero `Dock.qml` lo pinta como dock pegado al filo (no
   flotante); no hay ninguna referencia a `integrated` en `Bar.qml`.
10. **Kabuto actual usa `barWidthFrac` para las tres formas** con
    `shapeSideInset = 0` y ventana a lo ancho de todo el monitor; a 1920 deja
    115 px por lado en `lip`/`contained`/`pill` (no los 230/133 px de una
    revisión anterior). `shapeEdgeInset` es 0/4 y `compactEdgePadding` 8 en
    no-labio.
11. **Kabuto actual usa `bar.frame` como borde de barra**, no como marco
    perimetral; hay que añadir un campo separado para no convertir por error
    Adwaita/Fluent/Lithic en marcos de pantalla. `screenCorners` ya está
    implementado en `modules/corners/` y se persiste en `ThemeStyle`.
12. **Ambxst no tiene chaflán/cut**: `cut` es una forma propia de Kabuto
    (Lithic); no existe equivalente que copiar.
13. **Kabuto actual conserva `classicBar`/`classicDock` para sólidos** y no
    consultan `corners === "cut"`; el corte en barra/dock es todavía una
    deuda de forma (ver `analysis-ryoku-shapes.md`).
