# Referencias de estilo para Kabuto Shell

Fecha de consulta: **2026-12-23**. Alcance: investigación de solo lectura sobre
Kabuto/Caparazón, los checkouts locales `/tmp/opencode/ambxst`,
`/tmp/opencode/ryoku` y `/tmp/opencode/Ax-Less`, y documentación pública en
internet. Kabuto es **GPL-3.0**; este documento recoge ideas y patrones, no
código ni assets para copiar.

## 1. Fuentes consultadas

| Fuente | URL / ejemplar local | Licencia | Qué aporta |
|---|---|---|---|
| Ryoku (docs de theming, UI/UX y 4 estilos) | https://github.com/Ryoku-dev/ryoku/tree/main/docs · `/tmp/opencode/ryoku/docs` | GPL-3.0 | Lenguajes Lithic, Material, Adwaita y Fluent; roles de color, paleta desde wallpaper, tipografía, corte, movimiento y Ryogami |
| Ambxst | https://github.com/Axenide/Ambxst · `/tmp/opencode/ambxst` (1.4.2) | AGPL-3.0 | 9 presets visuales, superficies con degradado/halftone, motor de wallpapers, miniaturas y Matugen |
| Ax-Less / NothingLess | https://github.com/leriart/Ax-Less · `/tmp/opencode/Ax-Less` | AGPL-3.0 | Crossfade de dos capas, seguridad de `ready`/timeout, interpolación de vídeo y `axvideo` |
| Matugen | https://github.com/InioX/matugen · https://iniox.github.io/docs/matugen | GPL-2.0 | Paletas Material You desde imagen/color, esquemas, contraste y plantillas |
| Material 3 Expressive | https://m3.material.io/styles/shape/overview · https://m3.material.io/styles/motion/overview/how-it-works · https://developer.android.com/design | Apache-2.0 (docs/código de referencia) | Formas redondeadas y morphing, muelles espaciales/efectos, color dinámico |
| libadwaita / GNOME HIG | https://github.com/GNOME/libadwaita/blob/main/doc/styles-and-appearance.md · https://gnome.pages.gitlab.gnome.org/libadwaita/doc/1-latest/boxed-lists.html | LGPL-2.1+ / docs | Planos grises, boxed lists, relleno con tinta, un solo botón sugerido |
| Fluent 2 / WinUI 3 | https://fluent2.microsoft.design/material · https://learn.microsoft.com/en-us/windows/apps/design/style/mica | Docs Microsoft | Mica/Acrylic, esquinas 4/8, contorno de 1 px, capas y movimiento corto |
| Apple HIG (Liquid Glass) | https://developer.apple.com/design/human-interface-guidelines/materials | Docs Apple | Material de navegación, jerarquía y legibilidad sobre contenido dinámico |
| Omarchy | https://github.com/basecamp/omarchy · `docs/theming.md` | MIT | Tema como carpeta estable `current/theme/`, `colors.toml` y plantillas |
| Caelestia / end-4 | https://github.com/caelestia-dots/shell · https://github.com/end-4/dots-hyprland | GPL-3.0 | Shells Quickshell Material 3, color desde wallpaper, tokens de forma/movimiento, widgets |
| Frutiger Aero / Neo-brutalismo / Nothing OS | https://www.adobe.com/uk/express/learn/blog/what-is-frutiger-aero · https://www.nngroup.com/articles/neobrutalism · https://madegooddesigns.com/nothing-brand-guidelines | Fuentes editoriales | Gloss azul-verde y nostalgia; bordes gruesos y sombra dura; monocromo + rojo y trama de puntos |

Los presets de Ambxst revisados están en `/tmp/opencode/ambxst/assets/presets`
(Dotsquared, Frutiger Aero/Aqua, GNOME, Liquid Glass, Manga, Retro), con
`theme.json` por preset, gradientes/halftone y
`info.json` de autor. El motor observado está en
`modules/widgets/dashboard/wallpapers/{Wallpaper,VideoWallpaper,WallpapersTab}.qml`,
`modules/theme/Colors.qml` y `assets/matugen/config.toml`.

## 2. Qué aporta cada referencia

- **Ryoku**: separa dos decisiones independientes —**estilo de diseño**
  (Lithic/Material/Adwaita/Fluent) y **fuente de color** (paleta propia o la
  del wallpaper vía Matugen). El estilo decide forma, tamaño, tipografía,
  movimiento y qué rol pinta cada parte; el color no cambia al cambiar de
  estilo. Incluye contraste estándar/alto, tinte solo en Lithic con colores
  del wallpaper, y un lenguaje muy documentado de roles y accesibilidad.
- **Ambxst**: presets como carpetas de JSON por dominio; `Wallpaper.qml`
  como `PanelWindow` de fondo (`WlrLayer.Background`, transparente, sin foco),
  un `VideoWallpaper` con `MediaPlayer` + `VideoOutput` silenciado y en bucle,
  pausa en pantalla completa/modo juego, miniaturas para vídeo y Matugen
  ejecutado sobre la imagen o sobre la miniatura del vídeo.
- **Ax-Less / NothingLess**: crossfade entre dos capas con fuente propia en
  cada una, inicio solo tras señal de contenido listo, espera de asentamiento
  de 120 ms, timeout de seguridad de 3 s, zoom suave 0.97→1.0 y liberación de
  la capa saliente. La interpolación de fotogramas es opcional y pesada
  (vectores de movimiento del decodificador, shader y `axvideo`/`axprobe`).
- **Material 3 Expressive**: formas expresivas (píldoras, morphing), muelles
  para posición/tamaño y curvas para color/opacidad; un solo botón relleno por
  vista; separar por tono antes que por líneas.
- **Adwaita**: un plano gris suave, controles sin contorno (tinta al
  10/15/30 %), listas en cajas con esquinas exteriores redondeadas y filas
  interiores rectas, un único acento y menús/popovers que aparecen sin
  animación.
- **Fluent 2 / WinUI 3**: Mica (fondo opaco teñido por el wallpaper una vez,
  con fallback sólido) y Acrylic (según el sistema, solo superficies
  transitorias); en Ryoku se traduce a capas claras, contorno de 1 px, acento
  escaso, marca de selección de 3 px y duraciones 83/167/250 ms.
- **Liquid Glass, Frutiger Aero, Neo-brutalismo, Nothing OS**: referencias
  útiles para tonos y texturas, pero **ya cubiertas en gran parte** por los
  perfiles existentes de Kabuto (`liquid-glass`, `frutiger-aero/aqua`,
  `dotsquared`, `manga`, `retro`). No conviene duplicarlas; sí tomar la
  disciplina de Nothing (monocromo + un rojo) o el contraste duro de
  Neo-brutalismo como criterio de revisión.

### 2.1 Cómo aplica Ambxst sus colores (revisado para Kabuto)

- **Paleta completa:** `assets/matugen/colors.json` + `modules/theme/Colors.qml`
  exponen `background`, `surface`, `surfaceBright`, `surfaceDim`,
  `surfaceVariant`, `surfaceTint`, `over*` (`overBackground`,
  `overSurfaceVariant`, `overPrimary`, `overError`…), `*Container` y `*Fixed`.
  Con `oledMode` el fondo es `#000000`; con `lightMode` la paleta de Matugen es
  clara y `oledMode` se desactiva.
- **Derivación de superficies:** `background` es el color base; `surface` =
  `Qt.tint(background, overBackground al 10 %)` y `surfaceBright` = tint al
  20 %. Por eso `background` ≠ `surface` ≠ `surfaceBright` y los halftones que
  usan `dotColor: background` sobre `backgroundColor: surface` se ven.
- **Superficies (`config/defaults/theme.js` y `assets/presets/*/theme.json`):**
  cada preset define `srBg`, `srPopup`, `srInternalBg`, `srBarBg`, `srPane`,
  `srCommon`, `srFocus`, `srPrimary`… con `gradient` (roles o hex literales),
  `gradientType` (`linear`/`radial`/`halftone`), `opacity` (aplicada sólo al
  fondo), `border: [rol, grosor]` e `itemColor`.
- **Render (`modules/components/StyledRect.qml` y shaders):**
  - `linear`: dirección `(sin(angle), cos(angle))`; angle 0 = arriba→abajo.
  - `radial`: distancia en coordenadas normalizadas `qt_TexCoord0` (0..1),
    radio 1; centro en `gradientCenterX/Y`.
  - `halftone`: rejilla de celdas `2 × dotMax`; radio que interpola
    `dotMax → dotMin` según la proyección del gradiente; antes de `start`
    crece y después de `end` desaparece.
  - `opacity` se aplica al fondo, nunca a los hijos; el borde se pinta aparte.
- **Traslado a Kabuto:** `StyleProfiles.js` deriva esos mismos roles en
  `resolvePalette()`, los perfiles Ambxst portan sus superficies reales
  (usando `bg` para la barra cuando `srBarBg` es transparente, porque Kabuto
  pinta una sola pieza en vez de cápsulas por widget, y `bg` para el dock como
  en Ambxst), y `StyledSurface.qml` reproduce la geometría radial normalizada
  y la rejilla/radios del halftone. Kabuto mantiene su capa M3 de 17 tokens sin
  romper las plantillas de `accent-theme`.

## 3. Los cuatro estilos de Ryoku y su encaje en Kabuto

| Estilo | Color y superficies | Forma | Tipografía / movimiento | Pistas de barra y dock |
|---|---|---|---|---|
| **Lithic** | Papel/ladera tonal: `ground`, `stone1..4`, `slab`, `field`, `vein`; tinta `fg/fg2/fg3`; un acento (`sel`) y un oro (`gold`) para la única acción consecuente; minerales fijos jade/lapis/amber/jaspe. Sin sombra ni blur en el cromo | **Corte a 45°** (`CutRect`): página/menú/diálogo 14, tarjeta/fila/búsqueda 8, botón/campo/pestaña 4 (pulsado 6), chip 3 (5); sin radios redondos | Geologica (texto) + Martian Mono (datos/números); muelles grande/small, marca que se desliza, filetes cada 8 px, retícula de registro, placas con dither 1-bit Bayer 4×4 y glifos kanji tras ajuste | Barra tipo tira de instrumentos en mono con `·`, numeración cero-padded y acento en el espacio activo; dock como placa recortada con pozo de icono y borde de 1 px |
| **Material** | Roles Material 3 tal como los escribe Matugen; acentos y contenedores en pares; planos por tono | Redondeada: campo 4, tarjeta 12, grupo 16, diálogo 28, botón/búsqueda píldora (`999`); morphing de esquina en Expressive | Geologica/Martian Mono en Ryoku; muelles espaciales/efectos; hover 0.08, foco/pulsado 0.10; sin ornamentos de Lithic | Superficies limpias, elevación solo en flotantes; píldoras y controles expresivos |
| **Adwaita** | Gris suave; en claro sidebar `#EBEBED` < ventana `#FAFAFB` < tarjeta `#FFFFFF`; en oscuro vista `#1D1D20`, ventana `#222226`, sidebar `#2E2E32`, tarjeta `#343437`; acento azul `#3584E4` | Redondeada: ventana/diálogo 15, tarjeta 12, control 9, interior 6; filas internas rectas | Adwaita Sans (Ryoku usa Geologica); títulos en negrita; crossfades cortos; menús/popovers instantáneos; diálogo con ligero overshoot | Listas boxed, barra superior sobria, dock flotante, un solo botón sugerido |
| **Fluent** | Capas claras: base `#F3F3F3`, contenido `#F9F9F9`, tarjeta `#FDFDFD`; oscuro `#202020`/`#282828`/`#333333`; contorno de 1 px; acento escaso; en Windows Mica/Acrylic | Redondeada: controles 4, superficies flotantes 8; bordes que se tocan rectos | Geologica en Ryoku (Segoe UI Variable en Windows); contorno más fuerte arriba en oscuro/abajo en claro; foco de dos anillos; movimiento 83/167/250 ms `(0,0,0,1)` | Capas y contorno definen jerarquía; sombra solo bajo menús/flyouts/diálogos; selección con marca de 3 px |

**Relación con los 7 estilos de Ambxst portados**: no sustituyen a
`dotsquared`, `frutiger-aero`, `frutiger-aqua`, `gnome`, `liquid-glass`,
`manga` ni `retro` (Ambxst Default y Caelestiax se retiraron por ser
equivalentes a `kabuto`); cubren huecos distintos:

- `ryoku-lithic` aporta papel, corte, dither, kanji gated y disciplina de
  acción única; no se parece a los halftone de Dotsquared/Manga/Retro.
- `ryoku-material` aporta Material 3 Expressive con píldoras y muelles, frente
  al Material oscuro y sólido de `kabuto`.
- `ryoku-adwaita` aporta GNOME **claro y gris suave** con boxed lists, frente a
  `gnome`, que es OLED negro puro.
- `ryoku-fluent` aporta Windows 11 claro con capas y contorno de 1 px, frente a
  `liquid-glass`, que es cristal oscuro translúcido.

## 4. Perfiles adicionales propuestos para Kabuto

Implementados en `theme/StyleProfiles.js` como `ryoku-lithic`,
`ryoku-material`, `ryoku-adwaita` y `ryoku-fluent` (con chaflanes a 45° en
`components/StyledSurface.qml`); estos son los valores de partida compatibles
con el esquema del perfil (paleta M3 resuelta, `roundness`,
`surfaces`, `shadows`, `fonts`, `bar`, `dock`). Evitar copiar archivos de Ryoku
o instalar fuentes nuevas sin licencia verificada: usar `Noto Sans Display` /
`Roboto Condensed` y `Roboto Mono` como respaldo si Geologica/Martian Mono no
están disponibles, o empaquetarlas solo si se confirma su licencia OFL.

| Perfil | Paleta | Forma | Textura y sombra | Fuentes | Barra / dock |
|---|---|---|---|---|---|
| `ryoku-lithic` | Fija oscura (firma): `ground #0E0A07`, `stone1 #17130E`, `stone2 #211C16`, `slab #2E2820`, `stone4 #352E26`, `field #3D352C`, `outline #6D6357`, `outlineVariant #4A4138`, `fg #ECE2D7`, `fg2 #CAC1B6`, `gold/sel #CE5E32`, `onGold/onSel #000000`, `jasper #F16B7D`; minerales `#7AB8A0/#8AA2D6/#D8AD52` | `roundness: 0` como aproximación; ideal: añadir `shape: "cut"` con corte 14/8/4/3 al motor | Todo `solid`, sin degradados ni halftone; borde `outlineVariant` de 1 px en barra/cards; `shadows: {opacity:0, blur:0, offsetX:0, offsetY:0}`; opcional trama de puntos muy sutil para fondo si se implementa | Geologica + Martian Mono; respaldo Noto Sans Display + Roboto Mono; tamaño 13–15 | `bar`: arriba, `shape: "contained"`, `frame: false`, `showBorder: true`, `showShadow: false`; `dock`: `floating`, abajo, margen 6, spacing 4 |
| `ryoku-material` | `palette: "material"`, `colors: null` para seguir la paleta extraída del wallpaper; roles M3 sin sobrescribir | `roundness: 16`; expresivo y redondeado (píldoras en chips/botones) | `solid` sobre `surfaceContainer*`; sin halftone; sombra suave solo en flotantes (`opacity .3`, `blur .55`, `offsetY 2`) | Noto Sans Display o Geologica; mono Roboto Mono; tamaño 14 | `bar`: `shape: "pill"`, arriba, `frame: false`, `showBorder: false`; `dock`: `floating`, abajo, margen 6 |
| `ryoku-adwaita` | Fija clara: `background/surface #FAFAFB`, `surfaceContainer #F3F3F5`, `surfaceContainerHigh #EBEBED`, tarjetas `#FFFFFF`, `fg #1D1D20`, `fgVariant #5E5E62`, `outline #8B8B90`, `outlineVariant #C8C8CC`, `primary #3584E4`, `fgPrimary #FFFFFF`, `secondary #2EC27E`, `tertiary #9141AC`, `error #E01B24`, `errorContainer #FDE7E9` | `roundness: 12` (tarjeta/lista; `radiusSmall`≈8, `radiusLarge`≈16); ideal: radios por parte 15/12/9/6 | `solid`; controles rellenos con tinta al 10–15 % (por rol), borde fino `outlineVariant` solo donde haga falta; sombra casi imperceptible `opacity .16, blur .35, offsetY 1` | Noto Sans Display (o Adwaita Sans si existe); títulos negrita; tamaño 14–15 | `bar`: `contained` arriba, `frame: false`, `showBorder: false`, `showShadow: false`; `dock`: `floating`, abajo, margen 6 |
| `ryoku-fluent` | Fija clara WinUI: base `#F3F3F3`, contenido `#F9F9F9`, tarjeta `#FDFDFD`, `fg #1A1A1A`, `fgVariant #5C5C5C`, `outline #8A8A8A`, `outlineVariant #D6D6D6`, acento `#0067C0`, `fgPrimary #FFFFFF`, `secondary #0F7B0F`, `tertiary #8764B8`, `error #C42B1C`, `errorContainer #FDE7E9` | `roundness: 8` (controles 4 y flotantes 8 aproximados con `radiusSmall`/`radiusLarge`) | `solid`; contorno de 1 px `outlineVariant` en barra/cards/dock; sin degradados; sombra solo en menús/diálogos (`opacity .2`, `blur .5`, `offsetY 2`) | Noto Sans Display (respaldo de Segoe UI Variable); tamaño 13–14; etiquetas medium | `bar`: `contained` arriba, `frame: false`, `showBorder: true`, `showShadow: false`; `dock`: `floating`, abajo, margen 6, borde 1 px |

Notas de implementación:

- Si se busca variante **Mica** para `ryoku-fluent`, usar `palette: "material"`
  y derivar los grises del wallpaper, pero mantener el fallback sólido y no
  introducir blur obligatorio; Mica es opaco y se calcula una vez, no por
  fotograma.
- El motor actual de `StyleProfiles.js` solo tiene un `roundness` global y
  `kind` `solid|linear|radial|halftone`. Para acercarse de verdad a Lithic y a
  la jerarquía de esquinas, ampliar el esquema con `cornerStyle`/radios por
  variante y, si se desea, textura de papel/dither; hacerlo con datos y sin
  romper los perfiles existentes.
- No añadir perfiles extra de Neo-brutalismo o Nothing: `dotsquared`, `manga`
  y `retro` ya ocupan ese territorio; es preferible pulir estos cuatro.

## 5. Motor de wallpapers animados y extracción de color

### Lecciones aprovechables

- **Ambxst**: escaneo de imágenes/GIF/vídeos; miniaturas cacheadas para la
  galería y para Matugen (en vídeo, la miniatura es la fuente de color); una
  superficie de fondo por monitor; reproducción silenciada en bucle; pausa en
  pantalla completa/modo juego; Matugen con `--source-color-index 0`,
  `-t scheme-tonal-spot` y `-m light|dark`, más una ejecución con config
  propia; `colors.json` observado con recarga en caliente.
- **Ax-Less/NothingLess**: dos capas alternas, cada una con **su propia
  fuente**; la nueva se carga en la capa inactiva mientras la actual sigue
  visible; el intercambio espera `ready` + 120 ms de asentamiento y tiene
  timeout de 3 s; fundido de salida `InOutCubic` y entrada `OutCubic` con zoom
  0.97→1.0 `OutBack` (duración ≈ `animDuration * 4/3`); al terminar se vacía
  la fuente de la capa saliente. La interpolación (x2–x5) usa vectores de
  movimiento del decodificador y un helper Go/FFmpeg; es un extra pesado, no
  un requisito.
- **Ryoku/Ryogami**: prioridad workspace > pantalla > todas > defecto; la
  vista previa no confirma ni cambia paleta; los vídeos publican póster antes
  de reproducir y mantienen como máximo un reproductor por salida; animación
  desactivada con movimiento reducido; se liberan capturas en reposo. En
  color: modo oscuro/claro/automático/sol, contraste estándar/alto, tinte
  bajo/medio solo en Lithic con colores del wallpaper; en Lithic el wallpaper
  solo tiñe tono/croma (no cambia la escalera de luminosidad), y un wallpaper
  casi neutro cae a la paleta firma.
- **Matugen**: una paleta desde imagen o color, esquema configurable y
  plantillas; Kabuto ya lo usa vía `accent-theme` y `MatugenPalette.qml`, con
  archivos `~/.cache/caparazon/colors*.json` observados con `FileView`.

### Recomendaciones para Kabuto (Plasma/KWin/SteamOS, sin dependencias pesadas)

1. **Reutilizar la tubería existente de color**: el motor de wallpapers debe
   ser solo la fuente; la extracción sigue en `caparazon-wm`/`accent-theme` +
   Matugen, con publicación atómica (`staging -> rename`) y selección de
   archivo según `ThemeStyle.style`. QML no escribe archivos ni habla con
   Matugen directamente.
2. **Fuente de extracción**: para imágenes, el archivo; para vídeos/GIF, un
   póster cacheado en `~/.cache/caparazon/wallpapers/` (clave por ruta + mtime/
   tamaño o hash). Extraer con debounce (300–500 ms), descartar resultados
   obsoletos si cambia la selección y conservar la última paleta válida ante
   errores o imágenes casi neutras.
3. **Opciones de tema**: exponer `dark|light|auto|sun` (auto por luminancia del
   wallpaper, sol por hora) y contraste estándar/alto. Mantener la elección
   independiente del perfil: los perfiles con `colors` fijos (Lithic,
   Adwaita, Fluent) no deben verse afectados por el wallpaper; los dinámicos
   (Material y los actuales basados en paleta) sí. Valorar un tinte bajo/medio
   solo para perfiles de escalera fija si se implementa el teñido OKLCH.
4. **Visualización en Plasma**: para el fondo real, un **plugin QML de
   wallpaper de Plasma** instalado en usuario (`~/.local/share/plasma/wallpapers/`)
   es la vía más compatible con KWin/SteamOS: no requiere root, conserva
   iconos/escritorio de Plasma y no pelea por el orden de capas. Alternativa
   dentro de Quickshell (`PanelWindow` en `WlrLayer.Background`/`Bottom`, como
   hace `DesktopVisualizer`): válida para niri o modo shell, pero en Plasma
   verificar que no tape iconos ni compita con el containment; usar
   `exclusionMode: Ignore`, `focusable: false`, `mask` 0×0 y no montar ambas
   superficies a la vez.
5. **Reproducción**: imágenes con `Image` asíncrono y `PreserveAspectCrop`;
   vídeo/GIF con `MediaPlayer` + `VideoOutput` (silenciado, bucle) si el
   runtime trae QtMultimedia; ante códec no soportado o error, dejar el póster
   estático. Un reproductor por salida; pausar al suspender/bloquear o con la
   sesión inactiva y, si se puede detectar con los servicios existentes, en
   pantalla completa/modo juego. Evitar decodificar vídeo en la rejilla de
   miniaturas.
6. **Transiciones**: implementar el patrón de dos capas de Ax-Less con fuente
   propia por capa, `contentReady`/timeout 3 s y asentamiento ~120 ms; zoom
   0.97→1.0 y duración derivada de `Theme.dur`; limpiar la capa saliente.
   Con movimiento reducido o modo juego, corte directo. No portar el shader de
   interpolación ni `axvideo` salvo que se compruebe rendimiento y necesidad:
   añade Go/FFmpeg/libav y complejidad a SteamOS.
7. **Miniaturas y caché**: JPEG/PNG pequeños por hash en
   `~/.cache/caparazon/wallpapers/thumbs/`; generarlos una vez (FFmpeg si está
   disponible o póster de QtMultimedia) y cargarlos de forma perezosa. Limpiar
   huérfanos. Guardar selección/estado en
   `~/.config/caparazon/wallpapers.json` mediante el CLI.
8. **Legibilidad sobre fondo animado**: las superficies de Kabuto son opacas,
   así que barra/dock/menús no deben depender de blur para leerse; si algún
   texto flota directamente sobre el wallpaper, aplicar contraste/velo según
   la luminancia de la zona (patrón `Ink.legible` de Ryoku) o mantenerlo sobre
   una superficie del tema. No usar blur de pantalla completa por fotograma.
9. **Multi-monitor**: una instancia por pantalla con su propio wallpaper y
   póster; la paleta se extrae solo de la pantalla principal para no competir
   entre monitores. En Plasma delegar la colocación en el plugin; en
   Quickshell usar `Variants { model: Quickshell.screens }`, nunca
   `screens[0]` fijo.

## 6. Licencias y límites

- Kabuto Shell es **GPL-3.0**; Ambxst y Ax-Less/NothingLess son
  **AGPL-3.0**; Ryoku es **GPL-3.0**; Matugen es **GPL-2.0**. Este documento
  solo recoge ideas y cifras de diseño; **no se copia código, shaders, QML,
  presets, fuentes, iconos ni wallpapers literales** de esos proyectos.
- Cualquier implementación nueva debe ser original, con assets propios o de
  licencia compatible, y mantener los créditos/`NOTICE` cuando corresponda.
  Las marcas y logos ajenos (Ambxst, Ryoku, Nothing) no se usan como marca de
  Kabuto.
- Antes de añadir una fuente o asset externo, verificar su licencia y su
  inclusión en el instalador; si no, usar las fuentes ya disponibles en
  Kabuto. No se requieren paquetes nuevos del sistema ni permisos de root.
