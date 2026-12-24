# Forma, geometría y estilo en Ryoku: lectura para Kabuto Shell

Fecha: **2026-12-24**. Alcance: análisis de solo lectura de
`/tmp/kabuto-tmp/ryoku` (documentación y shell real), contrastado con el árbol
actual de `/home/deck/Documents/GitHub/kabuto-shell` y con los informes
`docs/ryoku-survey.md`, `docs/style-references.md` y
`docs/theme-application-ryoku.md`.

> **Licencia y alcance.** Ryoku y Kabuto son GPL-3.0. Este documento recoge
> patrones, valores de diseño y contratos de comportamiento; no copia código,
> shaders, assets ni tablas completas de Ryoku. Las propuestas para Kabuto se
> formulan como cambios de datos y de primitivas QML propias.
>
> Este informe **no modifica ningún archivo de Kabuto distinto de sí mismo**.

---

## 0. Resumen ejecutivo

1. **Ryoku no tiene “cuatro temas de color”, tiene cuatro lenguajes de forma y
   composición.** `style.json` define, para cada parte, un **corte** (Lithic) o
   un **radio** (Material, Adwaita, Fluent), además de colores por parte, tipo,
   sombra, movimiento y tamaños. El color es un eje aparte: una paleta propia o
   la del wallpaper nunca cambia una esquina, y cambiar de lenguaje nunca
   cambia la paleta.
2. **Una sola primitiva dibuja todo:** `CutRect`. En Lithic pinta un chaflán a
   45° real con `CutPlane`/shader y hombro suave; en los otros tres estilos el
   mismo `CutRect` se convierte en un `Rectangle` redondeado aplicando la tabla
   `steps`. Los widgets piden una **parte** (`button`, `card`, `menu`, `pane`,
   …), nunca un radio literal. Eso es lo que hace que un perfil `cut` no deje
   controles redondos sueltos.
3. **Los radios no son un único `roundness`:** Lithic usa cortes 3–14 px según
   la parte (y un corte nominal se ajusta al tamaño de la pieza); Material usa
   4 / 12 / 16 / 28 / píldora; Adwaita 6 / 9 / 12 / 15 / píldora; Fluent 4 / 8
   / píldora solo para switch, knob y sliders. El radio interior se deriva
   restando el padding al exterior.
4. **La barra real por defecto (Orpheus) sí sigue los cuatro lenguajes:** es un
   `BlobGroup` líquido de 36 px de alto, tres gotas dimensionadas por contenido
   (`islands`) o fusionadas (`fused`/`full`), con el radio calculado por
   `Look.corner()`: en la barra llena da **corte ~4 en Lithic**, **18 px en
   Material y Adwaita**, **8 px en Fluent**; borde/plano y movimiento también
   cambian por lenguaje. Las gotas que tocan el borde de pantalla tienen esa
   esquina recta para no dejar huecos; las ocultas miden cero y no dejan hueco.
5. **Quick settings / sidebar y los menús sí son totalmente sensibles al
   lenguaje:** el panel de 440 px usa `cutFrame`: **corte ~14 ajustado en
   Lithic, 28 px en Material, 18 px en Adwaita y 8 px en Fluent**; padding
   16/18/14/16, separación 13/12; sombra distinta (Lithic 5/20 frente a 10/36
   en los demás) y doble contorno en Fluent. Los azulejos tienen variantes
   propias por lenguaje (píldora Adwaita, píldora/tile Material, contorno
   Fluent, placa recortada Lithic).
6. **El dock propio de Ryoku es la excepción:** usa radios redondeados fijos
   (`radius_widget` 8 → 12 px), estilo propio seleccionable (`islands`, `rail`,
   `ledger`, `tanzaku`, `seal`) y solo consulta `Lithic.design` para el color de
   la marca activa en Lithic. Es una deuda reconocida en la propia tabla de
   `styles.md`; para Kabuto conviene **aplicar la tabla del lenguaje también
   al dock**, no imitar el dock redondeado fijo de Ryoku.
7. **Cómo evita Ryoku huecos sobrantes:** mide las superficies por su contenido
   (no fija tercios ni rellena al 100 % con aire muerto), oculta con tamaño 0,
   centra el contenido en la **forma visible** (no en el lienzo de sombra),
   añade el halo de sombra al lienzo pero fuera de la máscara de clic, pega a
   los bordes cuando la tarjeta “casi” los toca (`edgeSnap`), y separa las
   piezas de la barra por unos pocos píxeles con solape de 1 px al fundirlas.
8. **Kabuto ya separa los tres ejes** (perfil, paleta y
   `shapeBar`/`shapeDock`/`shapeCorners`, más `screenCorners`), pero la
   geometría todavía mezcla constantes del labio con las formas modernas y
   algunas piezas siguen fuera de un cálculo puro. Estado actual: Kabuto ya
   eliminó la doble sangría (`shapeSideInset = 0`), la ventana de barra cubre
   todo el monitor, las tres formas usan `barWidthFrac` centrado y
   `contained`/`pill` usan `shapeEdgeInset` 0/4 y `compactEdgePadding` 8;
   `edgeMargin` solo suma `radiusTop + padH` en `lip`. Quedan deudas: la
   máscara de la barra abarca todo el ancho (no solo la superficie visible),
   el dock sigue metiendo `shadowPad` en la superficie visible, `classicBar`/
   `classicDock` ignoran `corners = "cut"` y no hay radios/cortes por parte.
   La corrección de fondo sigue siendo **un único cálculo puro de rectángulos**
   (superficie visible, contenido, máscara y lienzo de sombra) y tablas de
   esquina por parte.

---

## 1. Cómo Ryoku organiza forma, estilo y color

### 1.1 Los dos ejes y el archivo de reglas

En Ryoku el aspecto se decide en dos planos independientes:

| Eje | Dónde vive | Qué decide | Qué no decide |
|---|---|---|---|
| **Lenguaje** | `theme.design` (`shell.json`) → `lithic`, `material`, `adwaita`, `fluent` | forma (corte o radio), tamaño, tipografía, movimiento y **qué rol pinta cada parte** | los valores de color, la paleta activa, claro/oscuro, contraste o tinte |
| **Color** | `theme.colours` (`ryoku` o `wallpaper`), `themePalette`, `matugen.json`, `contrast`, `tint` | valores de los roles | forma, radios, cortes, tamaño, tipografía ni layout |

Cada lenguaje es un `docs/<estilo>/style.json` con las mismas claves:

- `shape`: `cut` (Lithic) o `round` (los otros tres).
- `palette`: `own` (escalera Lithic) o `desktop` (roles Material 3).
- `steps`: conversión de corte a radio en estilos redondos.
- `corner`: valor de esquina de cada **parte** nombrada.
- `paint`: rol, rol con alfa (`fg@0.1`), `none` o par `oscuro|claro`
  (`stone4|ground`) de cada parte, incluidos trazo y tinta.
- `look`: “cara” de la parte sin nombrar el estilo (`rows`: `ruled`/`boxed`/
  `segmented`/`cards`, `ripple`, `engraved`, `slider`, `segments`, …).
- `shadow`: `[offsetY, blur, fuerza]` solo para piezas flotantes.
- `type`, `size`, `alpha`, `motion`, `spring`: escala tipográfica, medidas,
  fuerzas de estado, tiempos y curvas.

La biblioteca QML (`Lithic.qml`, `LithicStyles.qml`, `LithicTokens.qml`) consume
esas tablas. Un widget pregunta por `part` o por un flag de `look`, nunca
“¿es Material?”.

### 1.2 El motor de esquinas: cortes, partes y radios

**Parte nombrada (`part`).** El valor de `corner[part]` se usa directamente:
en Lithic es la longitud del corte; en los redondos es el radio final. `999`
significa “píldora” (se limita a la mitad del lado menor).

**Corte libre (`cut` sin `part`).** Se ajusta al tamaño de la pieza:

```
cutSize(cut, w, h):
  least = min(w, h)
  room  = least / (cut * 8)
  si room < 1:  max(min(cut, 4), cut * room²)      // encoge hasta 4, nunca por debajo
  si room >= 1: max(cut, min(14, cut * min(1.75, 1 + (room - 1) / 8)))
  resultado = min(resultado, least / 2)
```

En estilos redondos el corte se traduce por `steps` (se elige el primer umbral
mayor o igual al corte):

| Estilo | `steps` | Corte 3 | Corte 4 | Corte 6 | Corte 7/8 | Corte 12 | Corte 14+ |
|---|---|---:|---:|---:|---:|---:|---:|
| Lithic | — (es corte) | 3* | 4* | 4* | 4–14* | 8–14* | 14* |
| Material | `3→4, 5→8, 8→12, 12→16, resto→28` | 4 | 4 | 8 | 12 | 16 | 28 |
| Adwaita | `3→6, 5→9, 8→12, resto→18` | 6 | 6 | 9 | 12 | 18 | 18 |
| Fluent | `5→4, resto→8` | 4 | 4 | 8 | 8 | 8 | 8 |

\* En Lithic el resultado depende también del tamaño (véase la fórmula): un
corte 8 sobre un control de 32 px queda en 4; sobre un panel de 440×430 queda
en ~13,7.

**Radios por componente (valores de `style.json`).** `P` = píldora (mitad del
lado menor); `—` en la tabla de pulsado significa que no cambia o no aplica.

| Parte | Lithic corte (pulsado) | Material radio | Adwaita radio | Fluent radio |
|---|---|---|---:|---:|
| `badge` | 3 | P | P | P |
| `button` | 4 (6) | P (pulsado 8) | 9 | 4 |
| `iconButton` | 3 (5) | P (pulsado 8) | 9 | 4 |
| `chip` | 3 (5) | 12 (pulsado 8) | P | 4 |
| `chipOn` | 3 | P | P | 4 |
| `field` | 4 (6) | 4 | 9 | 4 |
| `search` | 8 | P | 9 | 4 |
| `segmentTrack` | 4 | P | 9 | 4 |
| `segment` | 4 (6) | 8 | 6 | 4 |
| `segmentOn` | 4 | P | 6 | 4 |
| `switchTrack` | 4 | P | P | P |
| `switchKnob` | 3 | P | P | P |
| `slider` | 4 | 8 | P | 2 |
| `row` | 8 | 16 | 12 | 4 |
| `rowHover` | 8 | 12 | 12 | 4 |
| `rowInner` | 3 | 4 | 0 | 4 |
| `card` | 8 | 12 | 12 | 4 |
| `tile` | 8 | 12 | 12 | 4 |
| `pane` | 14 | 16 | 0 | 8 |
| `menu` | 14 | 16 | 15 | 8 |
| `menuItem` | 4 | 4 | 9 | 4 |
| `menuItemEdge` | 8 | 12 | 9 | 4 |
| `dialog` | 14 | 28 | 15 | 8 |
| `drawer` | 14 | 16 | 15 | 8 |
| `snackbar` | 8 | 4 | P | 8 |
| `tooltip` | 4 | 4 | 9 | 4 |
| `toolbar` | 10 | P | 15 | 8 |
| `fab` | 8 (11) | 16 | 9 | 4 |
| `tab` | 4 | 0 (marca 3) | 9 | 4 |
| `progress` | 3 | P | P | 1,5 |
| `splitInner` | 3 (5) | 4 (pulsado 12) | 0 | 0 |

**Regla de esquinas anidadas:** radio interior = radio exterior − padding. Si la
suma es ≤ 0, el hijo es recto. Ejemplos de Ryoku: 28 con padding 8 → 20; 28
con 24 → 4; 16 con 4 → 12; 12 con 12 → 0. En un grupo de botones solo se
redondea el exterior; los interiores usan un paso menor.

**Valores de esquina de la biblioteca que no están en `corner`:** Lithic
`cut.token=3`, `toggleTrack=4`, `toggleKnob=2`, `segment=5`, `small/mid/large/
menu/overlay/placard=8`, `notch=12`. Orpheus pasa cortes propios por
`Look.corner()`: `cutToken=3`, `cutSm=6`, `cutMd=7`, `cutLg=8`, `cutXl=16`.
Los resultados típicos al aplicar esos cortes a tamaños reales son:

| Caso (tamaño) | Lithic | Material | Adwaita | Fluent |
|---|---:|---:|---:|---:|
| Barra Orpheus, corte 16 sobre 400×36 | **4** (chaflán) | **18** (píldora 36/2) | **18** | **8** |
| Barra “square”, corte 6 sobre 200×40 | 4,17 | 12 | 12 | 8 |
| Botón, corte 4 sobre 120×40 | 4,13 | 8 | 9 | 4 |
| Chip, corte 3 sobre 80×28 | 3,06 | 4 | 6 | 4 |
| Fila/tarjeta/tile, corte 8 sobre 360×52 | 5,28 | 12 | 12 | 8 |
| Panel/menú/diálogo, corte 14 sobre 440×300 | 14 | **28** (clamp) | **18** | **8** |
| Sidebar de 440×430 (`cutFrame`) | ~13,7 | 28 | 18 | 8 |
| Tooltip/flotante, corte 4–8 | 4–9 | 4–12 | 9–12 | 4–8 |

Esto importa porque Kabuto hoy tiene un solo `chamfer: 8` para todas las
piezas de Lithic y un solo `roundness` para cada perfil redondo; con eso no se
puede reproducir la jerarquía 3/4/8/14 ni que un diálogo sea 28 y un botón sea
píldora en Material.

> **Cuidado con los cortes libres en los estilos redondos:** en Fluent, todo
> corte > 5 colapsa al escalón 8. Por eso muchas piezas del shell que pasan
> `cut.small`/8 (tiles, acciones de notificación, controles) acaban en 8 px
> aunque la tabla de `corner` diga `button: 4`/`card: 4`. Si Kabuto quiere la
> identidad Fluent de 4 px en controles y tarjetas, debe usar `part` o radios
> por parte, no reutilizar un corte libre 8 para todo.

### 1.3 Cómo se dibuja el corte y el redondeo en Ryoku

- **`CutRect`** es la primitiva única:
  - En estilos redondos dibuja un `Rectangle` con `topLeftRadius`,
    `topRightRadius`, etc., pasando el corte por `steps`/`cornerRadius`.
  - En Lithic dibuja `CutPlane`, un `ShaderEffect` (`cut.frag`) con cuatro
    cortes independientes `cuts = vector4d(tl, tr, br, bl)`. El borde se pinta
    **por dentro** del contorno; el corte interior se reduce en
    `grosor × (2 − √2)` (≈ 0,5858 × grosor) para que el trazo tenga el mismo
    ancho en el chaflán que en los lados. Kabuto ya aplica esta corrección
    geométrica en `StyledSurface` para el borde centrado (`half × 0,5858`).
  - Lithic dibuja un hombro suave donde el chaflán se encuentra con el lado
    (avance sobre el lado 0,27 del corte; hacia dentro 0,19; equivalente a un
    arco de 0,65 × corte). Kabuto hoy dibuja un octógono de vértices rectos.
  - Cada esquina puede tener un corte distinto (`cutTopLeft` etc.), lo que se
    usa para pegar una pieza a un borde: esquina exterior recta, esquinas
    interiores recortadas/redondeadas.
  - `morph`/`partTo` interpolan entre la esquina de dos partes (pulsado,
    selección, Expressive). `pressCutGrow` (2 en Lithic) y `pressSink` (1 px)
    profundizan el corte y hunden el contenido al pulsar; `Ripple` solo se
    activa si `look.ripple` (Material).
  - La sombra de estilo (`shadow`) solo se dibuja si la pieza es redonda y la
    fuerza > 0. En Lithic, cuyas sombras de tabla son `[0,0,0]`, las sombras
    que se ven en el shell (notificaciones, sidebar) son sombras manuales
    `RectangularShadow` con radio `cut/2`; no salen de `shadow` de la tabla.
- **`CutClip`** recorta contenido con el mismo contorno: en Lithic usa un
  cuadrado girado 45° para hacer de plantilla sin máscara; en redondos repinta
  las esquinas con el color de fondo. No se recorta a mano con radios distintos
  al contorno.
- **`BlobGroup` / `BlobRect`** (barra Orpheus, popouts, launcher) unen formas
  con smooth-min. El flag `cutCorners` sólo se activa en Lithic; en los demás
  el radio del blob se calcula también con `Look.corner()`/`cornerRadius` y se
  suaviza con `smoothing` (Material 16, Adwaita 13, Lithic 12, Fluent 9; forma
  square: Fluent 4, resto 5). Las formas que tocan un borde de pantalla tienen
  esa esquina a 0 para fundirse con el borde.
- **`StyleRect`** (`shell/barkit/StyleRect.qml`) envuelve la misma idea para
  contribuciones de terceros: interpreta `radius` como corte lógico, acepta
  `design` / `DesignScope` / `"native"` para el modo de subshell autoral y usa
  `CutRect` para el fondo, el degradado y, si hace falta, la máscara de
  contenido.

**Advertencia para replicar:** no se debe pasar un radio ya calculado en el
campo `cut` de `CutRect`. En el propio Ryoku, `Tile.qml` de Material pasa
`cut: height/2` cuando el azulejo está activo para “hacerlo píldora”; como
`CutRect` lo trata como corte y lo pasa por `steps`, 36 sobre 72 px cae en el
escalón 28, no en 36. La intención se cumple usando `part` o un radio directo
cuando el estilo ya es redondo.

---

## 2. Los cuatro lenguajes en detalle

### 2.1 Comparativa rápida

| | **Lithic** | **Material** | **Adwaita** | **Fluent** |
|---|---|---|---|---|
| **Forma** | Chaflán 45° en todo el cromo, sin radios redondos | Redondeo por pasos: controles pequeños 4/8, tarjetas 12, paneles/menús 16, diálogos 28, botones/buscador/chips activos píldora | Redondeo medio: controles 9, tarjetas 12, ventanas/menús/diálogos 15, filas internas 0, chips/switch píldora | Esquinas pequeñas: controles/tarjetas 4, menús/paneles/diálogos 8, píldora solo switch/knob/slider |
| **Bordes** | Hairline `vein` de 1 px alrededor de lo que flota y campos; `edge` para controles | Sin contornos en superficies; controles por tono/relleno y capa de estado | Sin contorno fuerte; separación por tonos y washes de tinta; borde de sombra muy tenue en bordes de ventana/popover | Contorno de 1 px `vein` (0,7 en tarjetas); doble contorno interior tenue en sidebar/OSD/notificación |
| **Superficies** | Escalera propia `ground→stone1..4→slab/field`, planos por tono; tarjetas `slab`, flotantes `stone4`, campos `field` | Roles M3 por contenedores; tarjetas/página por tono; sin líneas; menús/diálogos `surfaceContainerHigh`/`Low` | Grises/washes: claro sidebar < ventana < tarjeta; oscuro vista < ventana < sidebar < tarjeta; listas boxed | Capas Mica sólidas: base, contenido, tarjeta; tinte sutil de acento; sin blur obligatorio |
| **Sombras** | Tabla en cero; shell usa sombras manuales contenidas (sidebar 5/20, notificación 8/24) | Solo flotantes: menú `[2,6,.3]`, diálogo/snackbar `[4,12,.3]`; notificación con dos capas (clave+ambiente) | Muy suaves de dos capas: tarjeta 1/3,07 y 2/6,03; menú 2/10,.2; diálogo 2/14,.25 | Solo flotantes: menú 8/16,.2; tooltip 4/8,.2; diálogo 32/64,.28; `blur` mayor que el máximo actual de Kabuto (32) |
| **Acento** | `sel` marca lugar; `gold` es **la** acción consecuente; minerales jade/lapis/amber/jasper solo con palabra/icono | `primary`/contenedores por rol; seleccionados en listas/nav usan `secondaryContainer`; menús usan `tertiaryContainer`; ripple | Un solo azul `sel`; botón sugerido azul; selección de sidebar en gris (tinta 10 %) | Acento escaso; un solo acento; selección por tinta 6–12 %; nunca solo por color |
| **Tipografía** | Geologica + Martian Mono; etiquetas/índices mono, mayúsculas espaciadas (tracking 1,2–1,6); gran jerarquía de peso (hasta Bold) | Geologica + mono; pesos suaves (400–500), títulos 16, `name` 36; sin mayúsculas de estilo | Geologica + mono; títulos/labels en negrita (700), filas en regular; sin mayúsculas ni itálicas | Geologica + mono; dos pesos (regular/semibold), 12–14 para cuerpo, títulos 20/28/40; sin tracking |
| **Movimiento** | Curva `(0.2,0,0,1)`, 80 ms press, 130 hover, muescas, “blade”, sin ripple | Muelles espaciales con overshoot, morphing de esquina, ripple, 175 ms press/effects | OutCubic/OutBack cortos, 200 ms, crossfades, **menús/popovers instantáneos (0 ms)** | `(0,0,0,1)` desaceleración, 83/167/250 ms, reveal light, foco de dos anillos |
| **Lo único** | Corte, hombro, retícula/reglas/numeración/trama, una acción dorada, modo “papel” | Píldoras y morphing de esquina, capas de estado, elevación por tono antes que sombra, Expressive | Listas boxed, controles rellenos con tinta 10–15 %, un solo botón sugerido, sobriedad GNOME | Capas + contorno de 1 px, Mica sólido, doble contorno, esquinas 4/8, foco de dos anillos |

### 2.2 Lithic

- **Forma:** todo es `CutRect`; no hay radio redondo en el cromo. Escala de
  cortes por parte en la tabla de §1.2: controles 3–4, tarjetas/filas/buscador 8,
  menús/diálogos/paneles 14, tooltips 4, barras flotantes 10. Un corte nominal
  se ajusta al tamaño (mínimo 4, máximo 14). Las esquinas exteriores que tocan
  un borde quedan rectas; se recortan las interiores.
- **Trazo y sombra:** hairlines `vein` de 1 px por dentro; sin sombra de tabla
  en el cromo; sin blur. El shell añade sombra manual a sidebar/notificaciones
  sólo para separar del wallpaper, no como token del lenguaje.
- **Color:** su propia escalera de luminosidad; los planos no comparten tono
  (side `ground`, pane `stone2`, card `slab`, flotante `stone4`, campo `field`).
  El wallpaper sólo tiñe hue/croma OKLCH sin mover la escalera.
- **Tipo:** Geologica para leer; Martian Mono para datos, numeración y
  cabeceras; etiquetas micro en mayúsculas con tracking; peso DemiBold marca
  selección. La jerarquía va de `detail` 13/18 a `name` 52/56.
- **Rasgos:** muescas (`Notch`), sellos, placas “quiet/line/gold/tonal/
  danger/on”; la acción consecuente es `gold`, el resto casi todo es quieto.
  Un botón pulsado **profundiza el corte** (4→6, 3→5) y hunde 1 px.

### 2.3 Material

- **Forma:** escala de radios Material 3 Expressive: extra-small 4 (campos,
  tooltip), small 8/12 (chips, tarjetas, tiles), medium 12/16, large 16/20,
  extra-large 28 (diálogo, menú ancho), extra-extra-large 32 (no usado en la
  tabla), full = píldora. **No se redondea a píldora cualquier cosa baja**: una
  fila es 16, un campo 4, un tooltip 4, un botón/buscador/chip activo/switch sí
  son píldora. El radio se transforma al pulsar/seleccionar (p. ej.
  `buttonPress 8`, `chipPress 8`, `segmentPress 4`); el ripple es opcional.
- **Superficies y color:** tono antes que línea; sin contorno en tarjetas,
  menús, diálogos ni campos (`cardStroke/menuStroke/dialogStroke` = none);
  páginas y tarjetas se separan por `surfaceContainer*`; campos y estados usan
  capa de tinta (hover 0,08; foco/pulsado 0,10; deshabilitado 0,38).
- **Sombra:** solo en lo que flota (menú 2/6/.3, diálogo y snackbar 4/12/.3);
  nunca en tarjeta, fila o botón en reposo. En el shell las sombras de
  notificación son dos `RectangularShadow`: una clave ajustada (2/10) y una
  ambiente ancha (1/3) para simular nivel 2.
- **Tipo:** Geologica + mono; pesos 400/500 salvo títulos de sección/sentence
  en 700; `name` 36/400; sin mayúsculas de estilo; cifras tabulares.
- **Rasgos:** píldoras y morphing de esquina; en Quick settings los icon buttons
  son círculos que se vuelven cuadrados redondeados al pulsar; `slider` de dos
  barras; `segment` unido; `tab` sin radio con marca de 3 px; movimiento
  con muelles (324/213/446 ms).

### 2.4 Adwaita

- **Forma:** controles 9, chips y switch/slider píldora, filas 12 (con
  `rowInner: 0` para filas interiores de lista boxed), tarjetas/tiles 12,
  `pane` 0 (la página es plana), menús/popovers/diálogos/toolbars 15,
  alert dialog 18 en HIG, `segmented` exterior 9/interior 6, `tab` 9.
- **Superficies y color:** grises de ventana y tarjetas; casi todos los estados
  son tinta sobre el plano (10 % reposo/relleno, 15 % hover, 20–30 % pulsado;
  en claro se multiplica por 0,8 porque la tinta es negra al 80 %). Sin
  contorno en tarjetas/menús; bordes de sombra muy tenues en ventana/popover.
- **Sombras:** pequeñas y de dos capas (contacto + ambiente); tarjeta
  1/3,07 y 2/6,03; menú 2/10,.2; diálogo 2/14,.25. La notificación del shell
  usa contacto 1/3,.3 y ambiente 4/22,.5 (oscuro) / .1 (claro), como
  libadwaita.
- **Tipo:** títulos/labels/botones en negrita 700 y filas/cuerpo en regular;
  `name` 32/700, `sentence` 24/700, `body` 15, `label` 14/700; sin mayúsculas
  de estilo; el rol `mono` solo para código/datos.
- **Rasgos:** listas boxed (un contenedor redondeado con filas interiores
  rectas separadas por 1 px de `vein`), azulejos en píldora con botón dividido
  (seam de 2 px), un solo botón sugerido; **menús y popovers aparecen sin
  animación (0 ms)**.

### 2.5 Fluent

- **Forma:** 8 para ventana/menú/flyout/diálogo/panel/toolbar/tooltip flotante
  (tooltip 4), 4 para botones, campos, tarjetas, filas, tiles, chips, tabs,
  checkbox; 3/2/1,5 para radios internos de progreso/scroll/slider; píldora
  solo en switch, knob de slider, radio, badge. Las mitades de split button y
  las piezas pegadas usan esquina 0 en el lado común.
- **Superficies y color:** capas Mica sólidas (sin transparencia ni blur): base,
  contenido, tarjeta/flotante. Todo borde de tarjeta/menú/diálogo lleva 1 px de
  `vein` (0,7 en tarjeta); en el shell se añade un segundo contorno interior de
  tinta 5–6 % en sidebar, OSD y notificación. Los controles usan rellenos con
  alfa de tinta (`fg@0.06` oscuro, blanco 0,70 claro) y `fillShift: fade`.
- **Sombra:** tarjeta sin sombra; menú/flyout `[8,16,.2]`, tooltip `[4,8,.2]`,
  diálogo `[32,64,.28]`; el shell usa además sombras más contenidas para
  sidebar/OSD/notificación (10/36 o 4/14). Las sombras de Fluent superan el
  `blurMax: 32` que Kabuto usa hoy en `MultiEffect`.
- **Foco:** dos anillos (exterior 2 px `fg`, interior 1 px `ground`), margen
  −3; en el shell se implementa con `FocusFrame`/`CutRect` y en Fluent el
  foco normal es `fg` + `ground`.
- **Tipo:** cuerpo 14/20, labels 14/400, títulos 20/700, `name` 40/700,
  `detail` 12/16; dos pesos (regular/semibold, aunque Geologica sólo trae
  400/500/700 y se usa 700); sin tracking ni mayúsculas; cifras tabulares.
- **Rasgos:** contorno + capas hacen la jerarquía; el fondo de tarjeta/OSD/
  notificación puede llevar un tinte de acento muy bajo y un `noise.png`
  estático (Acrylic sólido); reveal light al abrir; botones/texto en
  `body`/`caption`; sin sombra en barra/cards en reposo.

---

## 3. Cómo se aplica en el shell real de Ryoku

### 3.1 Barra superior (Orpheus)

El estilo por defecto del shell es **Orpheus**. Es un `PanelWindow` superior de
ancho completo, transparente, con `exclusiveZone = barH` cuando no se auto-oculta.
El dibujo vive en `Body.qml` y los tokens en `kit/Style.qml` y `kit/Look.qml`:

- **Métricas:** `barH = round(36 × scale)` (escala 0,85–1,3, por defecto 1);
  `barPad = 12 × scale`; `barGap = 4 × scale`; `hitPad = 6 × scale`; opacidad
  de reposo 0,94; `rim` 1 px. En `Scene.qml`: `inset = 8 × scale`,
  `clearance = 10 × scale`; separación de burbujas 8.
- **Geometría de contenido:** cada zona (izquierda/centro/derecha) mide su
  contenido (`lane.contentWidth`). Una zona vacía mide 0 y no dibuja gota. La
  gota mide `contentWidth + 2 × barPad`; las gotas laterales que tocan el
  borde/cuadrado suman `inset` como papel extra por el lado de pantalla y
  colocan el contenido a `barPad` del borde interior. En `islands` hay tres
  gotas independientes con `clearance` entre ellas; la gota central se centra
  si cabe y se encoge a `islandsVoiceRoom` si no. En `fused` las tres gotas se
  fusionan con solape de 1 px y se centran como una sola banda; en `full` la
  banda ocupa todo el ancho y el contenido usa `pad + inset` a los lados,
  centrándose con clamp. La barra **no** reserva un 88 % fijo ni deja aire
  muerto a los lados: islas/`fused` en `full` miden lo que miden las zonas.
- **Forma y lenguaje:**
  - En `islands`/`fused` la altura es `barH`; el radio se calcula con
    `Look.cornerAt(cutXl=16, 400, barH, scale)` (en `square` con
    `cutSm=6`). Resultado con `barH=36`: **Lithic chaflán 4; Material 18;
    Adwaita 18; Fluent 8**; en `square`: 4,17 / 12 / 12 / 8.
  - `BlobGroup` usa `cutCorners: Look.lithic`; en los demás el suavizado es
    16 Material / 13 Adwaita / 12 Lithic / 9 Fluent. El borde exterior de una
    gota que toca la pantalla tiene esa esquina a radio 0 (`edgeRadius()`),
    para no dejar una muesca entre la barra y el cristal; las esquinas
    inferiores interiores sí se redondean/recortan. Las gotas y la tarjeta
    comparten un `BlobGroup`, así que la tarjeta se suelda a la gota con un
    cuello de `barH + smoothing`.
  - **Planos y color:** el color viene de `Theme`/`ui/Tokens`, no de Lithic;
    el lenguaje decide dónde hay hairline y si la tarjeta sube de tono:
    Lithic y Fluent llevan hairline en cuerpo/tarjeta/hoja; Material y Adwaita
    separan por tono (`tonalCards`). En Fluent el plano se tiñe levemente con
    el acento (`acrylic`). En Adwaita se añade una sombra de borde
    (`shadeAlpha` 0,5 oscuro / 0,14 claro). En Lithic se dibujan glifos kanji,
    etiquetas mono con tracking 1,2 y microetiquetas en mayúsculas; en los
    demás el tracking es 0.
  - **Tipografía de barra:** `Style.barText = round(13 × scale)`,
    `barSub = round(11 × scale)`, `barIcon = round(18 × scale)`; `Label.qml`
    usa `Style.mono` para etiquetas técnicas y `Style.font` para texto; pesos
    `strong` según rol; cifras tabulares en cifras numéricas.
  - **Sombras:** el `BlobGroup` de la barra lleva `shadowStrength: 0` y
    `shadowSize: 0`; la barra no proyecta sombra. (`Body` usa sombra de borde
    tenue `rim` si está activo.)
- **Tarjetas/menús de barra:** el ancho máximo de tarjeta es 560 (launcher
  880), alto máximo 640; el contenido se mide (`implicitWidth/Height`), el
  ancho es el del contenido acotado, y el borde se pega a pantalla si queda a
  menos de `2 × smoothing`. Los botones/controles internos usan `Kit.Shape`
  (un `CutRect` con `cutSize` de `Look.cutSm/Md/Lg/Token`), de modo que un
  botón es placa recortada en Lithic y radio 8/12 en los demás.
- **Cómo evita huecos:** contenido con `width = implicitWidth`; widget oculto
  con ancho 0 y host oculto con ancho 0; gotas que no existen miden 0; la
  gota lateral añade papel **en el borde de pantalla**, no entre gotas; el
  ancho de la gota central se recorta a la sala disponible; las tarjetas se
  ajustan al borde (`edgeSnap`) en vez de quedar “a medias”; el alto del
  panel se deriva de `barH` y del contenido, no de un valor fijo; la máscara
  de entrada solo incluye las rectas visibles (y la franja de 4 px para
  revelar la barra oculta).

> **Kairos** (la otra barra incluida) es un diseño autoral de islas/píldoras
> que no consulta los cuatro lenguajes; `styles.md` lo clasifica como “look
> propio”. No es el modelo a seguir para la forma por lenguaje.

### 3.2 Panel de Quick settings / sidebar

Es el panel que abre `Super+Esc` (en `shell/modules/sidebar/`). Aquí el
lenguaje sí controla toda la forma y el espaciado:

- **Panel:** ancho fijo 440 (`QsLook.width`); el alto se mide por contenido
  (`fittedHeight = 2×pad + head + headGap + board`) y se acota al área de
  trabajo; el `PanelWindow` mide `wantedWidth + halo` (o `gap + halo` según
  anclaje) y `halo = ceil(shadowBlur + shadowY)` para que la sombra no se
  corte. El área de clic descarta el `columnX/columnWidth` del panel.
- **Padding y separación:** `QsLook.pad` = **16 Lithic, 18 Material, 14
  Adwaita, 16 Fluent**; `QsLook.gap` = **13 Lithic, 12 resto**; `headGap` =
  10 Lithic / 12 resto; la cabecera mide 36 Lithic, 40 resto (58 en Material
  con reloj/identidad); `width` de filetes/divisores 1 px escalado.
- **Forma:** `SidebarFrame` pinta `CutRect` con `cut = QsLook.frameCut`
  (`Look.cutFrame`): **Lithic `cut.large` 8 (que al ajustarse a 440×430 queda
  ~13,7), Material 99 → radio 28, Adwaita 12 → radio 18, Fluent 12 → radio 8**.
  El marco de Fluent añade un segundo `CutRect` interior a 1 px de margen con
  el corte reducido en 1 y tinta 5–6 %; los demás no tienen segundo contorno.
  La sombra del marco usa `shadowY/shadowBlur` = **Lithic 5/20; resto 10/36**;
  el radio de sombra es `cut/2` en Lithic y el radio calculado en los demás.
  En Material el marco usa `stone4`; en Adwaita el plano + borde de sombra
  tenue; en Fluent el plano `pane` + borde `paneStroke` + contorno interior.
- **Cabecera y tipografía:** en Lithic hay másthead mono 9–10 con tracking
  1,2, kanji de glosa y regla de ticks cada 8 px; el nombre de página mide
  14–16 en sans Medium/DemiBold, el secundario va en mono 10. En Material el
  reloj es una pieza de 30 px sans con cifras tabulares y el avatar 40 px; en
  Adwaita el reloj es 13 Medium y los títulos van DemiBold; en Fluent los
  títulos también DemiBold (14–16) y el secundario en sans 12 (no mono).
- **Azulejos:** cada diseño tiene su componente:
  - **Lithic:** `CutRect` con `cut = tileCut` (8 para small/mid) ajustado al
    tile (≈5,3 en un tile de 52 alto); fondo `container` si está activo o el
    plano de tarjeta si no; trazo `sel@0.6` activo / `vein` inactivo; el
    icono activo va en `sel`; muesca `Notch` de 9 px en la esquina superior
    izquierda activa; pulsado profundiza el corte en `pressCutGrow` (2) y
    hunde 1 px; nombres 13 Medium, detalle mono 10.
  - **Material:** `CutRect` con `cut` calculado por `QsLook.tileCut` (20
    nominal) o `height/2` si está activo y 12 si se pulsa; relleno `field`
    inactivo / `sel` activo con tinta `onSel`; sin contorno; capa de estado
    7 % hover / 12 % pressed; icono en un `CutRect` cuadrado de 48 con corte
    24 (círculo) que se contrae a 12 al pulsar; texto 14; altura 72 grande /
    64 pequeño; columnas 2 (4 en small); etiqueta 32 para caption en Fluent.
  - **Adwaita:** píldora pura (`radius = height/2`), botón dividido con
    costura de 2 px y radio exterior en curva; relleno tinta 10 % oscuro /
    8 % claro inactivo, `sel` activo; sin contorno; icono 17, nombre 13
    DemiBold; altura 52 grande / 44 pequeño.
  - **Fluent:** `Rectangle` con radio `Look.corner(tileCut)` (8 en la
    práctica para `cut.small`), borde 1 px `fg@0.09` oscuro / `0.12` claro
    si está inactivo, sin borde si está activo; relleno `fg@0.06` oscuro /
    `0.045` claro (o acento si está activo); pulsado escala 0,97 con curva
    Fluent; icono centrado 20, caption 12 debajo; 3 columnas; altura 48 +
    32 de etiqueta; el foco dibuja `CutRect` con el corte del tile.
- **Foco:** `FocusFrame` es un `CutRect` transparente de 2 px (`focusColor`:
  `fg2` Lithic, `secondary` Material, `sel` Adwaita, `fg` Fluent) con
  margen exterior 4 y corte aumentado en 4; en píldoras/iconos redondos usa
  `Rectangle` con radio `height/2`.
- **Sin huecos sobrantes:** el panel deriva su alto de las secciones activas
  (`implicitHeight`), oculta y no instancia bloques apagados, y mide el halo
  de sombra en el lienzo pero no en el plástico del panel ni en la máscara de
  clic; la tarjeta se ancla a `gap` y el halo se suma solo por fuera.

### 3.3 Menús, popouts, OSD y notificaciones

- **Menús de referencia de la librería:**
  - **Lithic:** `stone4`, corte **14** (`style.json` `menu: 14` y la librería
    usa `part: "menu"`; la prosa de `components.md` que cita 8 está
    desactualizada frente a la tabla, y `cut.menu`/8 queda para formas
    libres), borde `vein` 1 px, padding vertical 6, ítems de 40 px con inset
    4 y corte 4, icono 20, separación 12, ancho 220–360; el hover/pulsado es
    un plano recortado dentro.
  - **Material:** contenedor 16 (radio de `style.json`), padding 4, ítems de
    44 px con radio 4 (esquinas exteriores 12 en primero/último), grupos 8,
    sin borde, elevación 2 con `[2,6,.3]`; ancho 220–280.
  - **Adwaita:** contenedor 15, margen 6, ítems de 32 px con radio 9 y
    padding lateral 12, separado por divisores de 1 px, sin borde, sombra
    `[2,10,.2]`, apertura instantánea; ancho 160–360.
  - **Fluent:** contenedor 8, relleno `stone4|ground`, contorno 1 px `vein`,
    padding 4, ítems de 32 px con radio 4, padding 11/4/11/5, icono 16,
    separador a ancho completo, sombra `[8,16,.2]`; ancho 220–360.
- **Popouts del shell:** `Popout.qml`/`PopoutCard.qml` son anteriores a la
  librería y usan `Theme.radiusWindow` (8) y `Theme.borderWidth` (2) con
  borde `Theme.outline`; algunos crecen del marco con `BlobRect` y radio
  `Theme.radiusWidget`. Es una zona mixta: la forma del popout hereda el radio
  fijo 8, no la tabla del lenguaje; en Kabuto conviene unificarla con las
  partes `menu`/`dialog`/`tooltip`.
- **OSD (volumen/brillo), por lenguaje:**
  - **Lithic:** lengüeta superior de 30 px de alto pegada a la barra, corte 6
    sólo en las esquinas inferiores (superiores rectas), `stone4`, línea de
    `vein` por lados y fondo, sombra manual 3/10; tipografía sans 13/Medium
    + mono 7 para la etiqueta; forma de onda `WaveFill`.
  - **Material:** píldora que se expande desde un punto de 10 px hasta 44 px
    de alto / ancho variable; radio = mitad del lado menor; plano `stone4`;
    sombra 3/10; sin borde; cifra 12,5 DemiBold tabular y etiqueta 14; el
    slider de Material es una barra rellena.
  - **Adwaita:** píldora centrada de 44 px de alto y ancho fijo variable;
    radio = altura/2; plano `card` (`stone4|ground`), sin borde; sombra
    4/14; icono 20, cifra 12/13, título 14 Bold; barra de 6 px con marcas
    de unidad.
  - **Fluent:** tarjeta de 48 px, radio 8 (`cut.large`), tinte de acento
    `mix(card, sel, 0.035)`, borde exterior `vein` 1 px + borde interior
    `fg@0.06` a 1 px; sombra 4/14; icono Material Symbols Outlined 16,
    etiqueta 13 DemiBold; slider de raíl 4 px y asa circular 14 px con
    anillo de acento.
- **Notificaciones, por lenguaje:** mismo patrón que OSD: Lithic `CutRect`
  corte 8, `stone4`, borde `vein`, sombra manual 8/24, cabecera mono
  mayúsculas 10 con tracking 1,4, acciones placa 26 px; Material tarjeta
  redonda 28 (limitada a `height/2`), `stone4`, sin borde, dos sombras de
  nivel 2, padding 16, avatar 44, acciones píldora 32; Adwaita radio 15,
  fondo `ground` en claro / gris cálido en oscuro, borde de sombra 1 px,
  sombras 4/22 y 1/3, padding 14, cabecera 14 Bold, acciones 40 px con
  separador; Fluent radio 8, tinte de acento, doble contorno 1 px + 1 px,
  sombra 8/28, `noise.png` en las zonas sin esquina, padding 14, acciones
  32 px con radio 8 (`control = cornerRadius(cut.small)`, no el 4 de la parte
  `button`; en Kabuto conviene usar la parte para que un botón Fluent sea 4).
- **Selector de color y luces de estado:** en todos los estilos el acento se
  reserva para selección/estado; los minerales jade/lapis/amber/jasper no
  cambian con la paleta y siempre van acompañados de palabra o icono.

### 3.4 El dock propio de Ryoku: caso real y cómo traducirlo

En `/tmp/kabuto-tmp/ryoku/ryoku/shell/quickshell/shell/modules/dock/` el dock
`ryoku` es una superficie de primera clase, independiente de la barra, con
**cinco formas de usuario** (`islands`, `rail`, `ledger`, `tanzaku`, `seal`),
no ligadas a los cuatro lenguajes. Sus números por defecto:

- `baseSize = clamp(size, 28, 72) + 2` = **46 px** (con `size` 44);
  `iconSize = baseSize − 16` = **30 px**; `gap = max(10, round(baseSize ×
  0.35))` = **16**; separador 15 px; `radius = radius_widget + 4` = **12 px**
  (config `theme.attributes.sizing.radius_widget` = 8); `edgeGap = max(0,
  8 + configuredEdgeGap)` = **8 px** por defecto; etiqueta al pasar 22 px de
  alto, radio 6, borde 1 px tinta 12 %, fondo `surfaceContainerHigh` 96 %;
  borde de placa 1 px tinta 12 %, `frost` opacidad 0,60 o 0,94, sombra
  `RectangularShadow` blur 12, offset ±2, negro 50 %.
- **Formas:**
  - `islands`: una píldora redondeada de 46 px con radio 12 por app; activo
    invierte a `inverseSurface`; marca de ejecución: hasta 3 puntos de 4 px
    (radio 2), o barra de 14×4 si hay 4+ ventanas; borde 1 px.
  - `rail`: una sola placa detrás de todo el run; **recta en el lado del
    borde de pantalla y redondeada sólo en el lado interior** (radio 12),
    filete de 1 px en el lado interior; marca de app = línea de 1/2 px en el
    borde exterior; sin borde de caja.
  - `ledger`: placa con borde 1 px y radio 12 en las cuatro esquinas; celdas
    con divisores de 1 px, índice mono de 2 cifras (8 px) y celda activa
    invertida en `bone`, con esquinas redondeadas sólo en los extremos de la
    placa.
  - `tanzaku`: tiras individuales por app, **rectas en el borde de pantalla
    y redondeadas en el lado interior**, extendidas hasta el borde
    (`edgeReach = reservedDepth − baseSize`), borde 1 px, abreviatura mono de
    2 letras a 9 px; activo invierte a `bone`.
  - `seal`: placa cuadrada radio 0 con borde 1 px y muesca en L de 9×2 px en
    la esquina de la app activa; el icono inactivo se desatura a silueta.
- **Lenguaje:** el dock sólo comprueba `Lithic.design === "lithic"` para
  pintar la marca/silueta con `Theme.primary`/`onSurface` en lugar de
  `bone`; el resto de radios, bordes y sombras no cambia entre lenguajes.
  `styles.md` lo sitúa bajo “shell Theme” que sí sigue el diseño, pero en el
  código observado esto es una excepción/deuda técnica.

**Traducción recomendada para Kabuto (dock sí sensible al lenguaje):** usar
la misma tabla por lenguaje que el resto del shell, y mantener las cinco
formas de Ryoku sólo como inspiración para variantes/perfiles propios de
Kabuto, no como eje de los cuatro lenguajes. Valores de partida coherentes con `style.json` y
los radios de shell:

| Lenguaje | `floating` (cápsula/placa separada) | `default` (unido al borde) | `integrated` (franja pegada) |
|---|---|---|---|
| **Lithic** | Placa `CutRect` corte 8 (ajustado ~5–6 en 46 px de alto, o 8 en dock grande), borde `vein` 1 px, sin blur; padding interior 10–12, margen 6–8 | Labio sólo si el perfil es de labio; para Lithic, franja pegada con esquinas exteriores rectas e interiores cortadas 8, borde `vein` | Igual que `default` pero sin lift; lados exteriores rectos, interiores cortados; sin sombra |
| **Material** | Píldora (`radio = altura/2` o 28 en docks de 52–56), sin borde, elevación 2 suave (2/6/.3), padding 12–16, margen 6 | Sin labio: banda pegada, esquinas interiores 16/28, exteriores rectas, sin borde | Banda pegada con esquinas superiores 16 (o 28 si es baja) e inferiores rectas, sin borde ni sombra |
| **Adwaita** | Radio 12 (tarjeta) o 15 (popover), borde de sombra 1 px ~12–16 %, sombra de dos capas suave, padding 12, margen 6 | Radio interior 12, exterior recto, borde de sombra 1 px | Radio superior 12, inferior recto, borde de sombra 1 px, sin sombra |
| **Fluent** | Radio 8, borde 1 px `vein` (+ interior tenue opcional), sombra `[8,16,.2]` suave, padding 8–12, margen 8 | Radio interior 8, exterior recto, borde 1 px `vein` | Radio superior 8, inferior recto, borde 1 px `vein`, sin sombra |

Nota: los botones/iconos internos del dock (fondo activo del icono, etiqueta)
deben usar la misma tabla de partes que el resto (`tile`/`chip`/`menuItem`):
p. ej. en Material el icono activo puede ser píldora, en Adwaita píldora de
tinta, en Fluent tile de radio 4 con contorno, en Lithic placa cortada 3/4.

### 3.5 Tipografía, superficies y espaciado en el shell real

- **Fuentes:** la librería carga **Geologica** (400/500/700) y **Martian
  Mono** (400/700) para todos los lenguajes; no hay Segoe UI ni Roboto
  obligatorios. Los iconos son Material Symbols Sharp en Lithic y Rounded en
  Material/Adwaita (Fluent usa Outlined en varias superficies propias, con
  peso 300; `Look.qml` de sidebar usa Rounded para los cuatro salvo casos
  puntuales).
- **Escala de tipo por lenguaje (`type` de `style.json`):**

| Rol | Lithic | Material | Adwaita | Fluent |
|---|---:|---:|---:|---:|
| `body` | 14/20/400 | 14/20/400 | 15/20/400 | 14/20/400 |
| `detail` | 13/18/400 | 14/20/400 | 13/18/400 | 12/16/400 |
| `label` | 13/16/500 | 14/20/500 | 14/20/700 | 14/20/400 |
| `title` | 15/20/500 | 16/24/500 | 15/20/700 | 14/20/500 |
| `row` | 15/20/500 | 16/24/400 | 15/20/400 | 14/20/400 |
| `section` | 21/28/700 | 22/28/400 | 16/22/700 | 20/28/700 |
| `sentence` | 34/40/700 | 28/36/400 | 24/32/700 | 28/36/700 |
| `name` | 52/56/700 | 36/44/400 | 32/40/700 | 40/52/700 |
| `caption` | 12/16/400 | 12/16/400 | 12/16/400 | 12/16/400 |
| `group` | 12/16/500 | 14/20/500 | 13/18/700 | 14/20/500 |
| `mono` | 10/16/400 | 11/16/400 | 11/16/400 | 11/16/400 |

- **Espaciado (`space`):**
  - Lithic: 4, 8, 13, 21, 34, 55. Usa 13 entre filas, 21 de inset de slab,
    24–34 de padding de diálogo, 55 de margen lateral de página amplia.
  - Material: rejilla de 8 con 4 interior: 4, 8, 12, 16, 24, 32, 56.
  - Adwaita: múltiplos de 6 y mitades: 3, 6, 9, 12, 14, 24, 36.
  - Fluent: múltiplos de 4: 4, 8, 12, 16, 24, 56; ópticos 2/6/10/20 dentro de
    controles.
- **Shell (valores propios):** barra Orpheus 36 alto, pad 12, gap 4, inset 8,
  clearance 10; sidebar 440 ancho, pad 16/18/14/16, gap 13/12; azulejos con
  alturas 72/64 Material, 52/44 Adwaita, 52/40 Lithic, 48+32 Fluent, separación
  6 Lithic / 8 resto. El diseño de shell no usa literalmente `tokens.json`
  `space` en todo (el propio `ui-ux.md` y el código de sidebar usan sus
  medidas); lo importante es que cada lenguaje tenga su ritmo, no mezclar 13
  con 12 y 8 en la misma franja.

---

## 4. Cómo combina Ryoku paleta externa, estilo y forma

1. **La paleta no escribe geometría.** `style.json` no tiene colores; una
   paleta (`colors.json` de Matugen, un `themePalette` fijo o la tabla propia
   de Ryoku) solo rellena roles. `style.paint` dice qué rol pinta cada parte.
   Cambiar de paleta no toca `corner`, `steps`, `type`, `size` ni `motion`.
2. **Dos modos de paleta en `Lithic.qml`:**
   - `palette: "own"` (Lithic): la luminosidad y el contraste salen de su
     escalera (`tone.dark/darkHigh/light/lightHigh`); si se elige wallpaper,
     `_toned()` tiñe cada paso con OKLCH (hue/croma con topes y gamut sRGB),
     sin cambiar la distancia tonal. `tint` (low/medium) sube la croma del
     neutro sólo en este caso.
   - `palette: "desktop"` (Material, Adwaita, Fluent): `_materialFrom()` toma
     los roles Material 3 del escritorio tal cual (`surface`,
     `surfaceContainer*`, `onSurface*`, `primary`, `error`,
     `secondaryContainer`, `tertiaryContainer`, `inverse*`) y los mapea a la
     capa semántica (`stone*`, `fg*`, `sel`, `container`, etc.). Si no hay
     paleta válida, usa la tabla propia `material/colours.json`/`_ownRoles`.
     El contraste alto de Ryoku no reescribe los roles Matugen (deuda
     conocida).
3. **La capa de compatibilidad `Theme`/`StylePalette`:** las superficies
   antiguas piden nombres Material; `StylePalette._lithicRoles` los traduce
   para Lithic (surface = `stone1` en “sheets” o `ground`; containers =
   `stone*`/`slab`; `inverseSurface` = placa invertida), y para los estilos
   redondos `materialRoles` inyecta los roles M3 reales. Así un mismo
   `Theme.surface/primary/inverseSurface` sirve para los cuatro lenguajes sin
   que el widget sepa cuál está activo.
4. **`theme.subshellDesign`:** con `system` las piezas compartidas usan la
   tabla del lenguaje; con `original` conservan la forma y tipografía propias
   del subshell/barra/dock (p. ej. radios propios) pero **siguen leyendo la
   paleta, claro/oscuro y contraste del escritorio**, no crean colores
   privados. `StyleRect` acepta `design: "native"`, y
   `Theme.designRadius(authored, shared)` / `designFont()` eligen entre el
   valor autoral y el compartido.
5. **Previsualización:** `DesignScope.lithicDesign` permite dibujar controles
   reales con otro lenguaje; `rolesFor(design)` da los roles de ese lenguaje
   sin cambiar el escritorio. `Lithic.styleOf(item)` busca el `DesignScope`
   más cercano. Kabuto ya tiene la idea equivalente con `profileId` en
   `StyledSurface` y `Theme.surfacesFor(id)`.
6. **Regla de oro para Kabuto:** un archivo de perfil/estilo no debe guardar
   colores y una paleta no debe guardar forma. Kabuto ya cumple esto en lo
   esencial (`profile` + `palette/style` + `shapeOverrides`); lo que falta es
   que la **forma** sea una tabla de partes y no un `roundness` único, y que
   el color llegue también a controles (los informes previos ya describen
   esa brecha).

---

## 5. Estado actual de Kabuto y brechas concretas

### 5.1 Ejes actuales

- `theme/ThemeStyle.qml`: `shapeBar` ∈ `auto|lip|contained|pill`,
  `shapeDock` ∈ `auto|default|floating|integrated`, `shapeCorners` ∈
  `auto|round|square|cut` y `screenCorners` (bool, por defecto `true`);
  persisten en `style.json`, independientes de `profile` y de la paleta.
- `theme/StyleProfiles.js`: 12 perfiles; cada uno define `roundness`,
  `corners` (`round`/`cut`), `chamfer`, `shadows`, `fonts`, `bar` (`shape`,
  `pillStyle`, `frame`, `frameThickness`, `contain`, `squished`, `showBorder`,
  `showShadow`, …), `dock` (`variant`, `margin`, `spacing`, …) y superficies
  por variante con `itemColor`. Ids/nombres visibles de los cuatro lenguajes:
  `lithic`, `material`, `adwaita`, `fluent` (sin prefijo «Ryoku»;
  `ryoku-lithic`/`ryoku-material`/`ryoku-adwaita`/`ryoku-fluent` solo son
  alias legacy de lectura).
- `theme/Theme.qml`: `radius = roundness`, `radiusTop = roundness + 2`,
  `radiusSmall = max(roundness − 4, 4)`, `radiusLarge = roundness + 4`,
  `radiusCard = roundness`, `radiusPill = round(roundness × 0.75)`,
  `shadowPad = 12`, `padH = 14`, `barHeight = 40`, `dockHeight = 52`,
  `screenCornerColor = shadowColor`.
- `modules/corners/ScreenCorners.qml` + `ScreenCorner.qml`: overlay por
  monitor con cuatro cuñas inversas de `roundness + 4`, color de token, sin
  entrada y ocultas en fullscreen; montadas desde `shell.qml` y activadas por
  `ThemeStyle.screenCorners` (switch en `FormaPanel`).
- `components/StyledSurface.qml`: dibuja con `Canvas` la superficie resuelta
  (solid/linear/radial/halftone) con `roundedPath`, `chamferPath` (octógono
  de 8 vértices) o `lipPath`; borde con corrección de chaflán
  `chamfer − half × 0.5858` y overrides `borderWidth`/`borderColor`; no
  recorta hijos ni dibuja sombra.
- Perfiles de los cuatro lenguajes (estado actual):

| Perfil | Forma | Barra | Dock | Sombra | Superficies |
|---|---|---|---|---|---|
| `lithic` | `cut`, chamfer 8, roundness 0 | `contained`, frame sí, borde 1, sombra sí | `floating`, margen 8 | `.45`, blur 0, offset 2/2 | papel claro fijo; `bar/dock` sólidos `surfaceContainerLow` + `outline` 1; `card/rail/bg` halftone; `pane` linear |
| `material` | `round`, roundness 24 | `pill`, sin borde, sombra sí | `floating`, margen 6 | `.28`, blur .7, offsetY 3 | paleta dinámica; `bar/dock` linear, `card/pane` radial, sin bordes; sin halftone |
| `adwaita` | `round`, roundness 12 | `contained`, frame sí, borde 1, sombra sí | `floating`, margen 6 | `.22`, blur .55, offsetY 2 | clara fija; todo sólido; borde 1 en casi todo |
| `fluent` | `round`, roundness 8 | `pill`, borde 1, sombra sí | `floating`, margen 8 | `.38`, blur .75, offsetY 4 | oscura fija tipo Mica; gradientes linear/radial; borde 1 |

### 5.2 Brechas de forma/geometría

1. **Sin radios por parte.** `Theme.radius*` derivan de un solo `roundness`;
   un perfil de 8 px (Fluent) no puede tener controles 4 y menús 8; Adwaita
   no puede tener controles 9, tarjetas 12 y diálogos 15; Material no puede
   tener campo 4, tarjeta 12, diálogo 28 y botón píldora; Lithic aplica
   `chamfer: 8` a todo (incluso chips y botones pequeños que deberían ser
   3–4).
2. **El corte sólo vive en el fondo de `StyledSurface`.** `SecondMenu`,
   `AppMenu`, `QuickSettingsPanel`, `CalendarPanel`, `MusicPanel`,
   `NotificationHistory`, `DropdownChoice`, `SettingSwitch`, etc. siguen
   usando `Rectangle { radius: … }` literal; en un perfil `cut` quedan
   redondeados dentro de un fondo recortado; en un perfil `roundness: 0`
   quedan radios 8–19 sueltos. `barFrame` (`Rectangle radius: bar.barRadius`)
   y `dockMenu`/etiquetas también ignoran el corte.
3. **Geometría de barra (corregida en gran parte; quedan máscara y
   vertical).** En `modules/bar/Bar.qml`:
   - La ventana cubre todo el monitor (márgenes 0) y `sideMargin = round(W ·
     (1 − barWidthFrac) / 2)`; las tres formas (`lip`/`contained`/`pill`)
     comparten el mismo ancho visible `parent.width − 2·sideMargin` centrado.
     `shapeSideInset` es **0** (ya no hay doble sangría ni 76 %).
   - `shapeEdgeInset` es 0 en `lip`, 4 en `pill` y 4 (o
     `min(barFrameBorderWidth,4)` con marco fino) en `contained`.
     `compactEdgePadding = 8`; `edgeMargin` es `sideMargin + radiusTop + padH`
     solo en `lip` y `sideMargin + 8` en `contained`/`pill`; en vertical,
     `verticalEndMargin` usa `padH + radiusTop` en labio o 8 en no-labio. El
     contenido no-labio ya no suma `shadowPad`.
   - El `glass`/`barSurface` se coloca en `x = sideMargin` (o el inset de
     forma en vertical) y el `MultiEffect` usa la misma superficie; el
     `frame` de la ventana incluye `shadowPad` solo en el eje corto.
   - **Pendiente**: la máscara (`hitArea`, `BarSmartHide.maskRect`) recibe
     `surfaceWidth = screen.width` y no recorta los `sideMargin` laterales,
     así que puede tragar clics en las zonas transparentes; y el carril
     vertical todavía coloca los grupos top/bottom con `verticalEndMargin`
     pero el hitbox/centro debe revisarse si se cambia la geometría.
   - La propuesta de §6.3 (ancho por contenido / `W − 2·inset` sin
     `barWidthFrac` en no-labio) sigue siendo una alternativa, no el estado
     actual.
4. **`corners=cut` no se aplica a los caminos clásicos.** `classicBar` sólo
   mira `barShape === "lip" && surface.kind === "solid"`: si en `kabuto` se
   fuerza `shapeCorners = cut`, sigue dibujando `GlassPath` con arcos
   redondeados y además `StyledSurface` está oculto. Igual pasa con
   `classicDock` (`default` + sólido): el `Shape` del cristal ignora `cut`.
   `applyShape` con `corners: "round"` sobre un perfil `cut` pone
   `roundness = 16` global; sobre `square` pone `roundness = 0`; no conserva
   una escala por parte.
5. **Dock con aire de sombra dentro de la superficie visible.** En
   `modules/dock/Dock.qml`, `frame.width = dockWidth + 2 × shadowPad`;
   `contentClip`/`glass`/`dockSurface` miden el ancho del `frame`. En
   `floating` se recorta `2 × dockSurfaceInset` (8–10 px) pero el contenido
   se centra respecto al `frame`, no a la superficie; en `integrated` y
   `default` el ancho visible incluye los 2×12 px de `shadowPad` además del
   padding `padH`/`+16` de `dockWidth` (unos 26–34 px de aire interior por
   lado). `integrated` pinta `StyledSurface` con `radius` en las cuatro
   esquinas aunque esté pegado al borde inferior, dejando las esquinas
   inferiores redondeadas contra el filo.
6. **`radiusPill = roundness × 0.75`** no es una píldora: en un perfil de 24
   da 18 px para una barra de 40 (debería ser 20) y en uno de 0 da 0. Los
   controles que sí usan `height/2` (botones de la barra, etc.) no siguen la
   misma regla.
7. **Sombra plana y sin partes.** `Theme.shadow*` es una sola sombra global
   (opacidad, blur 0..1, offset) usada por barra y dock con `MultiEffect`
   `blurMax: 32`; no hay sombras distintas para tarjeta, menú, diálogo o
   tooltip, ni un `RectangularShadow` acorde a la forma, ni la sombra Fluent
   de diálogo (blur 64). En Lithic la sombra dura 2/2 de Kabuto no coincide
   con la tabla cero de Ryoku (aunque Kabuto puede conservarla como rasgo de
   su perfil si se decide así; conviene documentarlo como decisión de perfil).
8. **Bordes y superficies de los cuatro perfiles son una lectura propia de
   Kabuto, no la de Ryoku:** Material y Fluent de Kabuto llevan degradados
   donde Ryoku usa tonos planos (Material) o capas planas (Fluent); Adwaita
   de Kabuto pone borde 1 en todas las superficies donde Ryoku no lo hace
   (solo sombra tenue); Lithic de Kabuto es papel claro y oro `#B8892E`,
   mientras Ryoku por defecto es papel oscuro y sol `#CE5E32` (los tests
   actuales de Kabuto fijan los valores claros y `#B8892E`). Conviene decidir
   explícitamente si se alinean o se mantienen como interpretación Kabuto y
   actualizar tests sólo si el requisito cambia.

---

## 6. Recomendaciones concretas para Kabuto

### 6.1 Modelo de forma por parte (datos, no condicionales)

1. **Añadir una tabla de esquinas por perfil** manteniendo `roundness` como
   respaldo/legado (los tests actuales comprueban `lithic=0`, `material=24`,
   `adwaita=12`, `fluent=8`, `lithic chamfer=8`; no romperlos sin cambiar el
   contrato):
   - `shape`: `"cut" | "round"` (ya existe como `corners`).
   - `corner`: mapa de partes (`button`, `iconButton`, `chip`, `field`,
     `search`, `segment`, `segmentTrack`, `tab`, `row`, `rowInner`, `card`,
     `tile`, `pane`, `menu`, `menuItem`, `dialog`, `tooltip`, `toolbar`,
     `snackbar`, `switchTrack`, `switchKnob`, `slider`, `badge`, `bar`,
     `dock`, `panel`, `popover`…) con el valor de la tabla de §1.2.
   - `steps`: tabla de conversión para cuando una pieza pide un corte libre
     en un perfil redondo.
   - `cutScale`/`cutTokens` para Lithic (`token 3`, `small/mid 8`, `notch
     12`, `large 14`, …) y `cutShoulder` opcional.
   - Funciones puras en `StyleProfiles.js`: `partCorner(profile, part, w, h)`
     y `cornerRadius(profile, cut, w, h)`, equivalentes a las de Ryoku. Que
     `Theme` exponga `Theme.radiusFor(part, w, h)` / `Theme.cutFor(part)`.
2. **Valores de partida recomendados para los cuatro perfiles de Kabuto**
   (sin tocar colores/tests de paleta; respetando el estado actual de
   `profile["bar"]["shape"]`, etc. o cambiándolo de forma deliberada):

| Aspecto | Lithic | Material | Adwaita | Fluent |
|---|---|---|---|---|
| Barra `auto` | `contained`: corte ~8 al ajustar a 40×1920 (o chaflán 8–14), borde `vein` 1, sin blur | `pill`: radio `height/2` (20), sin borde, sombra suave solo si flota | `contained`: radio 15 (toolbar) o 12, borde sombra tenue 1, sombra suave | `contained`: radio 8, borde `vein` 1, sin sombra en barra |
| Dock `auto` | `floating`: corte 8 (ajustado ~5–6 en 46 px o 8 en 52–56), borde `vein` 1, sin blur, margen 6–8 | `floating`: píldora `height/2` (26) o 28, sin borde, sombra 2/6/.3, margen 6 | `floating`: radio 12 (o 15), borde sombra 1, sombra suave, margen 6 | `floating`: radio 8, borde `vein` 1, sombra 8/16/.2, margen 8 |
| Panel/sidebar | corte 14 (ajustado), borde `vein` 1 | radio 28 (o 16 si el panel es grande y bajo), sin borde | radio 15/18, borde sombra tenue | radio 8, borde `vein` 1 + contorno interior tenue |
| Tarjeta / tile | corte 8 (ajustado) | radio 12 | radio 12 | radio 4 |
| Control / botón | corte 4 (pulsado 6) | píldora (`height/2`), pulsado 8 | radio 9 | radio 4 |
| Chip | corte 3 (pulsado 5) | radio 12; activo píldora | píldora | radio 4 |
| Campo / búsqueda | corte 4; búsqueda 8 | campo 4; búsqueda píldora | campo/búsqueda 9 | campo/búsqueda 4 |
| Menú / diálogo | corte 14 / 14 (ítem 4) | menú 16 / diálogo 28 (ítem 4) | 15 / 15 (ítem 9) | 8 / 8 (ítem 4) |
| Tooltip | corte 4 | 4 | 9 | 4 |
| Píldora | **no aplica**: si se fuerza `bar=pill` o `dock` cápsula con `corners=cut`, usar corte 8/14 o degradar a placa recortada, nunca radio | `height/2` | `height/2` solo chips/switch/slider; en barras/docks usar 15/12 | solo switch/knob/slider; evitar píldoras en botones/barras |
| Borde | 1 px `vein`/`edge` interior | 0 en superficies; controles por relleno/capa | 0–1 px sombra tenue, no `outlineVariant` fuerte | 1 px `vein` (0,7 tarjetas), doble contorno interior en superficies flotantes |
| Sombra flotante | 0 (o sombra dura manual muy contenida si se mantiene firma Kabuto), nunca blur | tarjeta 0; menú 2/6/.3; diálogo/snackbar 4/12/.3 | tarjeta 1/3,.07 + 2/6,.03; menú 2/10,.2; diálogo 2/14,.25 | tarjeta 0; menú 8/16,.2; tooltip 4/8,.2; diálogo 32/64,.28 |

3. **`applyShape`:** mantener los ejes independientes; para `corners`:
   - `auto`: tabla del perfil.
   - `square`: todo 0, `shape: "round"`, `roundness: 0` (compatibilidad).
   - `cut`: `shape: "cut"`, usar `cutTokens` del perfil (por defecto 3/4/8/14)
     en vez de un único `chamfer` global; conservar `chamfer` como alias del
     corte base de barras/paneles (8 en Lithic).
   - `round`: si el perfil ya es redondo, conservar su tabla; si era `cut`,
     elegir una tabla redonda coherente (p. ej. 4/8/14/píldora, o la escala
     Ambxst si se ofrece explícitamente) y no un 16 global para todo. Los
     tests que fijan `lithicRound.roundness == 16` se pueden conservar
     poniendo `roundness: 16` como respaldo mientras `corner` manda en el
     dibujo; si se quiere cambiar el contrato, actualizar el test a
     conciencia.
4. **`Theme`:** sustituir la familia `radius/radiusSmall/radiusLarge/
   radiusPill` por `radiusFor(part, w, h)`; dejar los alias actuales como
   fachada para no romper QML existente. Arreglar `radiusPill` a
   `min(w, h) / 2` cuando el perfil sea redondo (no `roundness × 0.75`).

### 6.2 Primitive de dibujo y recorte

1. **Un `CutSurface`/extensión de `StyledSurface` con `part` y corte por
   esquina**, que dibuje:
   - contorno único para relleno, degradado/halftone, borde y **clip de
     hijos** (o un `CutClip` propio);
   - en `corners === "cut"`, chaflán a 45° con hombro opcional (0,27/0,19) y
     borde interior con corrección `2 − √2` (ya está la base en
     `StyledSurface`);
   - en `round`, radio por parte y por tamaño con `steps`; admite
     `morph`/`pressGrow`/`sink` (opcional, para Material);
   - sombra por parte (`RectangularShadow`/`MultiEffect` con blur en píxeles
     y radio acorde; subir `blurMax` a 64 o usar dos capas para Fluent).
2. **Reemplazar gradualmente los `Rectangle radius` de controles por
   `StyledSurface`/`ControlSurface`** con variantes semánticas (`button`,
   `chip`, `field`, `row`, `menuItem`, `tab`, `panel`…). En perfiles `cut`
   deberían recortarse también los contenidos/hijos y los fondos activos,
   no solo la tarjeta exterior. Prioridad: barra (`barFrame`, arrastre,
   botón Listo), dock (etiqueta, menú, tarjetas), SecondMenu/QuickSettings,
   AppMenu, menús WiFi/BT, música, notificaciones.
3. **Bordes y trazos:** el borde de `StyledSurface` ya se pinta por dentro;
   extenderlo a todos los controles y añadir el foco (`FocusRing` 2 px,
   `outset 4`, corte+4) y la capa de estado por tinta/mezcla según lenguaje
   (como ya documenta `theme-application-ryoku.md`).

### 6.3 Geometría de barra sin espacios sobrantes

> **Nota de estado:** Kabuto ya aplicó la parte de eliminar la doble sangría,
> el `shadowPad` en `edgeMargin` no-labio y el inset de forma 0/4 con padding
> compacto 8, pero **mantiene `barWidthFrac` (0.88) en las tres formas**. Las
> reglas de abajo que proponen medir por contenido o `W − 2·inset` en
> `contained`/`pill` son la alternativa Ryoku/Ambxst a decidir con tests, no
> una descripción del código actual.

Objetivo: **una sola función pura** (`BarGeometry.js` o similar) que devuelva
`{ window, surface, content, mask, center }` a partir de pantalla, `barHeight`,
`barShape`, perfil y `barWidthFrac`; el lienzo de sombra sólo añade `shadowPad`
al `window`, nunca al `surface` ni al `content`.

Reglas por forma (horizontal; vertical es transposición exacta):

1. **`lip` (sólo perfiles con labio: `kabuto`, `frutiger-aero/aqua`, o si se
   quiere permitir explícitamente):**
   - La superficie nace del borde; ancho = `screenWidth × barWidthFrac` (o
     100 % si se prefiere labio de ancho completo; respetar la preferencia
     actual de 0.88 si el usuario la eligió). No hay `outerGap` lateral.
   - `shadowPad` sólo agranda el `window` y el `mask` excluye ese aire.
   - `content.left = surface.left + padH + lipCornerClearance` (donde
     `lipCornerClearance = radiusTop` sólo si el labio lo necesita para que
     los botones no pisen la curva); nunca sumar `shadowPad` ni un
     `shapeSideInset`. El centro vertical del contenido es
     `surface.top + barHeight/2`; el centro horizontal del carril central es
     `surface.centerX` (no `window.centerX`).
   - `exclusiveZone` = `barHeight` (la superficie toca el borde).
2. **`contained`:**
   - `surface` es un rectángulo propio centrado, con `outerGapY` (6 px
     respecto al borde) y `outerGapX` opcional (si se quiere más estrecho que
     `barWidthFrac`); **no** volver a restar `shapeSideInset`.
   - Ancho: `surfaceW = min(screen×maxFrac, max(minW, contentW + 2×padH))` si
     se opta por contenido (recomendado, como las islas Orpheus), o bien
     `screen×barWidthFrac` si se mantiene una barra de ancho configurado. La
     clave es que `barWidthFrac` y el inset lateral sean **el mismo margen**,
     no dos.
   - Radio/corte por perfil: Lithic corte 8 (ajustado al alto), Material 16,
     Adwaita 15 (o 12), Fluent 8; borde según tabla; altura 40 (o 36–40 por
     perfil).
   - `content.left = surface.left + padH` (12–16 según perfil); sin
     `radiusTop` ni `shadowPad`. Los módulos se centran verticalmente en
     `surface.centerY`.
   - `exclusiveZone` = `outerGapY + barHeight` si está anclada (para que las
     ventanas no invadan el hueco flotante); máscara = `surface` (+ botones
     flotantes si se edita), no la ventana con sombra.
3. **`pill`:**
   - Cápsula centrada, altura `barHeight` (40 → radio 20), `outerGapY` 6,
     ancho por contenido (`contentW + 2×padH`) acotado a `screen×maxFrac`, o
     `screen×barWidthFrac` si se prefiere; **sin** `shapeSideInset` extra de
     18 px ni `radiusTop` en el contenido. `content.left = surface.left +
     padH` y el centro coincide con `surface.center`.
   - En perfiles `cut` (Lithic con `corners=cut`), una “píldora” no puede ser
     redonda: definir que `pill` + `cut` sea una placa de extremos recortados
     (corte 8–14 ajustado al alto) o impedir la combinación; no dibujar una
     cápsula redonda en un perfil de chaflán.
4. **Máscara, sombra y ocultación:**
   - `window` = `surface` expandida por `shadowPad` (aire de sombra).
   - `mask` = `surface` visible (y franja de revelado caliente si está
     oculta); nunca incluir el `shadowPad` ni los márgenes transparentes.
   - `MultiEffect`/sombra se dimensiona con la misma silueta que `surface`
     (mismo `radius`/corte, no un rectángulo redondeado distinto).
   - El ocultado desplaza `surface` fuera de pantalla; el ancho/largo de la
     cápsula no cambia.
5. **Contenido:** conservar `padH` 12–16 y los gaps actuales (izquierda 10,
   centro 8, derecha 4 conviene unificarlos o hacerlos por perfil); evitar
   que el carril izquierdo/derecho use `edgeMargin` con constantes del
   labio. Para modo Marea (ancho 100 % y transparente) la superficie pasa a
   `surface = screen` y la máscara sigue siendo la superficie; no cambia el
   resto de medidas.

### 6.4 Geometría de dock sin espacios sobrantes

1. **Separar `surface` de `frame`:** `frame.width = surface.width +
   2×shadowPad` sólo como lienzo; `surface` = rectángulo visible; `content` =
   `surface` menos `dockPadX`/`dockPadY` (10–14 px por lado según perfil). El
   `Row`/`Column` se centra en **`surface`**, no en `frame`.
2. **Ancho del contenido:** `targetWidth = contentLength×scale +
   2×dockPadX` (eliminar el `+16` y el `2×shadowPad` implícitos del ancho
   visible); en vertical igual. Así el padding visible es exactamente el
   elegido y no 26–34 px por lado.
3. **Por variante:**
   - `floating`: `lift = outerGap` 6–8; superficie separada del borde; las
     cuatro esquinas según el perfil; sombra de flotante sólo fuera de la
     superficie.
   - `default`: mantener el labio clásico **sólo** cuando el perfil sea de
     labio y `corners !== "cut"`; en los demás perfiles, comportarse como
     “unido al borde” con la forma del perfil: esquinas del lado de pantalla
     rectas y las interiores redondeadas/cortadas. `lift = 0`.
   - `integrated`: `lift = 0`, sin labio; banda pegada al borde; esquinas
     exteriores (lado pantalla y laterales) rectas o sólo las laterales
     rectas y las interiores con la forma del perfil; nunca redondear las
     esquinas inferiores contra el filo de pantalla. Sin sombra o sombra
     mínima; borde de 1 px en Fluent/Lithic, ninguno en Material, sombra
     tenue en Adwaita.
   - `classicDock`/`classicBar` deben exigir también
     `Theme.corners === "round"` (o que su `ShapePath` soporte el corte) para
     que `shapeCorners=cut` no sea ignorado.
4. **Máscara e `exclusiveZone`:** `mask = Region { item: visibleSurface }`
   (más la franja sensible oculta si aplica); `exclusiveZone = dockHeight +
   outerGap` cuando no está auto-oculto; al ocultarse, el desplazamiento usa
   la profundidad visible + `outerGap`, no el `shadowPad` interior.
5. **Dock y estilos de usuario:** si Kabuto quiere las variantes de Ryoku
   (`islands/rail/ledger/tanzaku/seal`), modelarlas como *forma de dock*
   independiente dentro de cada lenguaje (como hace Ryoku con `dock.style`)
   y aplicarles la tabla de esquinas/bordes/sombra del lenguaje; no mezclar
   el radio fijo 12 de Ryoku con los perfiles.

### 6.5 Encajar las esquinas redondeadas tipo Ambxst con los cuatro estilos

Ambxst no tiene tabla de partes: usa un **único `roundness` global**
(`Config.roundness`, 16 por defecto; 14 en Liquid Glass; 0 en Dotsquared/Retro)
y deriva todo con offsets: `Styling.radius(offset) = max(roundness + offset,
0)`; por ejemplo `radius(0)` para superficies/popup, `radius(+4)` para
búsqueda, `radius(-4)` para segmentado, `radius(-8)` para tooltip, `radius(-6)`
para ítems/hijos interiores. Kabuto ya tiene siete perfiles inspirados en
Ambxst con `roundness` 14–16 o 0 y `radiusSmall/Large` como aproximación; la
forma de encajarlo con Lithic/Material/Adwaita/Fluent es:

1. **No usar el `roundness` de Ambxst como tabla por defecto de los cuatro
   lenguajes.** Cada perfil de lenguaje lleva su tabla (`corner`/`cut`) de
   §6.1; los perfiles Ambxst conservan su `roundness`+offsets como firma
   propia. Así “Material” nunca hereda 16 px para un campo (debe ser 4) ni
   “Lithic” hereda 16 px para un botón (debe ser chaflán).
2. **Si se quiere un modo “redondeo Ambxst” sobre un lenguaje** (por ejemplo
   `corners=round` en Lithic, o una variante de forma), modelarlo como una
   escala explícita independiente, no como un `roundness: 16` suelto:
   - `radioExterior` = `R` (p. ej. 16) para barra/dock/panel/tarjeta;
   - `radioControl` = `max(R − 4, 4)` (12);
   - `radioInterior` = `max(R − 6, 0)` (10) o `max(radioExterior − padding,
     0)` para hijos;
   - `radioGrande` = `R + 4` (20) para contenedores grandes;
   - **píldora = `min(w, h) / 2`** (no `roundness × 0.75`);
   - el redondeo grande de Ambxst (R 14–16, botones/segmentos casi píldora)
     encaja de forma natural en **Material** (que ya es píldora/12/16/28) y
     **Adwaita** (12/15/9/6); en **Fluent** debe atenuarse a 4/8 (o como
     máximo 8/12 si el usuario fuerza una variante “redondeada”) para no
     perder la identidad Windows; en **Lithic** sólo como override de
     `corners=round` con escala derivada similar a 4/8/14/píldora, o bien
     como perfil Ambxst aparte; nunca mezclar chaflán y radio en la misma
     superficie.
3. **Regla de radios anidados:** al adoptar R tipo Ambxst, aplicar
   `interior = max(exterior − padding, 0)` (Ryoku y libadwaita coinciden);
   no poner píldora dentro de una tarjeta de esquina grande ni redondear
   cada fila de una lista: sólo la primera/última fila heredan la esquina
   exterior.
4. **Datos y compatibilidad:** conservar `roundness` y `radius*` para los
   perfiles existentes (y sus tests), añadir `cornerScale`/`corner` opcional;
   el selector **Forma** sigue teniendo tres opciones (`round/square/cut`) y
   el perfil decide con qué números se dibujan, de modo que elegir Ambxst o
   Material no cambie la paleta y elegir una paleta no cambie la forma.

### 6.6 Orden de implementación sugerido (estado y pendientes)

1. **Datos y funciones puras** (pendiente): añadir
   `corner`/`steps`/`cutTokens` a los cuatro perfiles (y valores por defecto
   derivados para el resto), funciones `partCorner`/`cornerRadius`/`applyShape`
   en `StyleProfiles.js`, y tests Node de tablas (ampliar los contratos
   actuales de `test_ryoku_styles.py`, `test_shell_shape.py`,
   `test_style_profiles.py` sólo cuando el requisito cambie). Los nombres
   visibles ya son `lithic`/`material`/`adwaita`/`fluent` sin prefijo Ryoku.
2. **Primitiva de dibujo** (parcial): `StyledSurface` ya tiene `cut`/
   `chamferPath`, `lipPath` y overrides de borde (`borderWidth`/
   `borderColor`); faltan `part`, cortes por esquina, recorte de contenido y
   sombra por parte, más un `FocusRing`/`CutClip` reutilizable y una función
   de geometría de barra y dock (`BarGeometry.js`/`DockGeometry.js`) con tests
   Node para todos los ejes y orientaciones.
3. **Barra y dock** (parcial): Kabuto ya desacopló `shadowPad` del contenido
   no-labio, eliminó la doble sangría lateral y añadió `screenCorners`
   (`modules/corners/`). Faltan: recortar la máscara de la barra a la
   superficie visible, desacoplar `shadowPad` de la superficie visible del
   dock, aplicar la geometría de §6.3/§6.4 (medida por contenido/inset) si se
   decide, y corregir `classicBar`/`classicDock` para no ignorar
   `corners=cut`. Actualizar de forma deliberada los tests que fijan
   geometría (`test_bar_dock_surfaces.py`, `test_bar_horizontal_centering.py`,
   `test_marea_mode.py`, `test_dock_layout.py`, etc.) solo cuando el
   requisito cambie.
4. **Superficies internas** (parcial): `AppMenu`, `SecondMenu`, `ConfigCard`,
   `QuickSettingsPanel`, `CalendarPanel`, `MusicPanel`,
   `NotificationHistory` y muchos controles ya usan `StyledSurface` con
   variantes semánticas; faltan las piezas que aún usan `Rectangle { radius }`
   literal (células de calendario, celdas de tablas, bordes/etiquetas de dock)
   y las tablas de radios/cortes por parte y tamaño.
5. **Ambxst y ambientes:** mantener los perfiles Ambxst como están
   (roundness+offsets) y, si se desea, añadir una variante de forma “Ambxst
   redondeado” como datos; nunca acoplar color a forma. `screenCorners` ya se
   persiste como eje independiente (`ThemeStyle.screenCorners`).

---

## 7. Anexo: mapa rápido de referencias

- Lenguajes y tablas: `/tmp/kabuto-tmp/ryoku/docs/{lithic,material,adwaita,fluent}/style.json`,
  `design.md`, `components.md`, `layout.md`, `palette.md`;
  `docs/lithic/styles.md`, `ui-ux.md`.
- Motor QML: `/tmp/kabuto-tmp/ryoku/docs/lithic/library/qml/Lithic/Lithic.qml`,
  `LithicStyles.qml`, `LithicTokens.qml`, `CutRect.qml`, `CutPlane.qml`,
  `CutClip.qml`.
- Barra real: `/tmp/kabuto-tmp/ryoku/ryoku/shell/quickshell/shell/subshells/orpheus/qml/`
  (`kit/Look.qml` 32–121, `kit/Style.qml` 58–80, `components/Body.qml` 43–399,
  `Scene.qml` 851–945, `Metrics.js`).
- Sidebar/paneles: `.../shell/modules/sidebar/` (`QsLook.qml`,
  `SidebarFrame.qml`, `SidebarChrome.qml`, `Sidebar.qml`, `Tile.qml`,
  `SidebarSegments.qml`, `CornerButton.qml`, `FocusFrame.qml`).
- Menús/popouts/OSD/notificaciones: `.../shell/modules/bar/FrameMenu.qml`,
  `.../modules/bar/popouts/`, `.../modules/bar/framebars/menus/`,
  `.../modules/osd/designs/`, `.../modules/notifications/designs/`.
- Dock real: `.../shell/modules/dock/` (`DockSurface.qml`,
  `DockBand.qml`, `DockItem.qml`, `DockItemChrome.qml`, `DockBackdrop.qml`,
  `UniversalDockHost.qml`, `services/Dock.qml`).
- Color/estilo compartido: `.../ui/Singletons/StylePalette.qml`,
  `.../shell/services/Theme.qml`, `.../shell/services/Scheme.qml`,
  `.../shell/barkit/StyleRect.qml`.
- Kabuto: `theme/StyleProfiles.js`, `theme/Theme.qml`,
  `theme/ThemeStyle.qml`, `theme/ShellLayout.qml`,
  `components/StyledSurface.qml`, `modules/bar/Bar.qml`,
  `modules/dock/Dock.qml`, `modules/secondmenu/FormaPanel.qml`; tests
  `tests/test_ryoku_styles.py`, `tests/test_shell_shape.py`,
  `tests/test_bar_dock_surfaces.py`, `tests/test_style_profiles.py`,
  `tests/test_bar_horizontal_centering.py`, `tests/test_marea_mode.py`.
