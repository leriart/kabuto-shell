# DESIGN.md — Kabuto Shell

Estado: extraído del código existente el 2026-11-22. Este documento describe el sistema visual ya en uso; no propone un rediseño.

Kabuto Shell (GPL-3.0) es un shell propio para KDE Plasma 6 Wayland, con
identidad de **laca, tinta y sello 兜**. Nació como fork de Caparazón Shell y
conserva su procedencia legal en [`FORK.md`](FORK.md) y [`NOTICE`](NOTICE),
pero su lenguaje visual, su arquitectura actual y su rumbo se definen en
[`PHILOSOPHY.es.md`](../../PHILOSOPHY.es.md) y en este documento. Todos los identificadores
técnicos usan la marca `kabuto-*` (`kabuto-wm`, `kabuto-shell.service`,
`~/.config/kabuto`, etc.).

## Principios

- **Identidad Kabuto:** la base es Material 3 opaco y tonal, presidida por el sello 兜, los iconos lineales-kanji y acentos usados con disciplina. La pantalla de sesión es un sello radial alrededor del mon central; los menús y tarjetas hablan el mismo idioma sin adornos prestados.
- **Autonomía:** ninguna pieza depende de Caparazón Shell en ejecución; las referencias al upstream quedan en licencia, créditos y encabezados GPL de código adaptado.

- La fuente visual es `theme/Theme.qml` junto con los perfiles de `theme/StyleProfiles.js` y las superficies de `components/StyledSurface.qml`. Los componentes no inventan colores, tamaños ni animaciones nuevas.
- El submenú usa un solo `Flickable`; los paneles hijo crecen por `implicitHeight`. No se anidan scrolls.
- La interacción se construye con `QtQuick` básico: `Rectangle`, `Text`, `MouseArea`, `Grid`, `Column`, `Repeater` y el compartido `SegmentedChoice`. No se usa `QtQuick.Controls`.
- QML nunca habla con el sistema directamente para tareas de sistema: usa `kabuto-wm`/`kabuto` (backend Go que delega en KDE), los servicios de Quickshell o los ayudantes Go mínimos (`kabuto-wallpaper`, `kabuto-state`, `kabuto-kde-theme`).

## Color

Tokens de `Theme.qml`, todos opacos:

- Superficies: `m3Surface`, `m3SurfaceContainer`, `m3SurfaceContainerLow/High/Highest`.
- Texto: `m3OnSurface` (`Theme.text`), `m3OnSurfaceVariant` (`Theme.textDim`).
- Acento: `m3Primary`, `m3OnPrimary`, `m3Tertiary`.
- Bordes: `m3Outline`, `m3OutlineVariant` (`Theme.hairline`).
- Estado: `m3Error`, `m3ErrorContainer`, `m3OnErrorContainer`.
- Atajos usados por widgets: `chip = m3SurfaceContainerHigh`, `chipHover = m3SurfaceContainerHighest`.

Reglas:

- Fondo de panel: superficie del tema; selección fuerte: `m3SurfaceContainerHighest`.
- Elemento activo: borde de 2 px de `m3Primary` o relleno `m3Primary` con texto `m3OnPrimary`.
- Error: `m3Error`. Aviso o ayuda: `Theme.textDim`.
- El perfil por defecto (`kabuto`) mantiene superficies opacas. Los perfiles visuales pueden declarar degradados, tramas halftone, bordes y opacidades de fondo a través de `StyledSurface`; los widgets siguen sin inventar colores ni transparencias propias. La sombra y el glow viven en `Theme.qml`.

## Tipografía

- Familia: `Theme.fontUI` (`Noto Sans Display` por defecto; cada perfil visual puede elegir otra familia con respaldo del sistema); CJK: `Theme.fontJP`.
- Tamaños en uso: 11 px para ayuda/etiquetas, 13 px para controles y texto de lista, 15 px para cabeceras de categoría, 16 px para títulos de panel.
- Pesos: `Font.DemiBold` para cabeceras, títulos y selección; `Font.Normal` para el resto.
- El texto secundario usa `Theme.textDim` y `wrapMode: Text.WordWrap` cuando puede crecer.

## Forma y espacio

- Radio general: `Theme.radius`, derivado del perfil activo (`16` en kabuto, `14` en Liquid Glass, `8/12/24` en Fluent/Adwaita/Material, `0` en Dotsquared/Retro/Lithic). Segmentos: radio 12.
- Los perfiles con `corners: "cut"` (Lithic) dibujan chaflanes a 45° (`chamferPath` de `StyledSurface`) en lugar de esquinas redondeadas.
- Las esquinas de pantalla (`modules/corners/ScreenCorner.qml` + `ScreenCorners.qml`) se dibujan con `QtQuick.Shapes` en cuatro `PanelWindow` mínimas (`cornerSize × cornerSize`, una por esquina) de capa `WlrLayer.Overlay` (`namespace: "utility"`, mask 0) para permanecer visibles sobre ventanas a pantalla completa sin mantener una superficie transparente a pantalla completa por monitor, con color de bisel `Theme.screenCornerColor` y tamaño `Theme.roundness + 4`.
- Espaciado típico: 4 px entre listas, 6 px entre chips, 8 px dentro de controles, 10 px entre bloques del `Column` raíz.
- Alturas recurrentes: 22 px cabecera de categoría, 28 px fila de lista/chip/botón pequeño, 34 px botón principal, 44 px `SegmentedChoice`.
- Padding lateral: 8 px dentro de chips; 14 px global (`Theme.padH`) cuando aplique.
- Un separador de 1 px usa `Theme.m3OutlineVariant`.

## Iconografía

- **Familia lineal propia:** `assets/icons/line/*.svg` sigue una rejilla de
  24×24, trazo de 1,8 px con remates redondeados, sin rellenos ni gradientes y
  geometría inspirada en kanjis. Se tiñe con `Theme.iconTint*`/`m3OnPrimary` y
  se usa mediante `LineIcon`; el detalle de estilo y cómo añadir iconos vive
  en [`DEVELOPMENT.md`](DEVELOPMENT.md).
- **Logo:** `assets/kabuto-logo.svg` es un sello de tinta oscura (`#111318`)
  con aro sutil y el kanji 兜 (kabuto, casco samurái) en blanco puro
  (`#ffffff`), vectorizado como path para no depender de fuentes. Se lee igual
  sobre fondos claros y oscuros.
- **Dock:** los iconos de app miden 29 px sobre un contenedor táctil de 44 px y se resuelven con `IconResolver.appIcon()` contra un índice de temas rectangulares (Papirus, Breeze, Adwaita, hicolor y exports de Flatpak) antes de caer al tema de la sesión, para no mostrar los glifos circulares de Tela-circle; el índice prioriza el icono de mayor rango (tema preferido, tamaño/vectorial) y `DockApp` pide `sourceSize` 128 px con `smooth`/`mipmap` + `Image` directo para que los SVG no se rastericen a 29 px y se vean pixelados con escalado 1.25/1.5. `DockRecolor.js` + `DockTint.qml` + `shaders/docktint.frag` (qsb) aplican un plan perceptual en OKLab: separan neutros y acentos, preservan luminancia/detalle, aplican suelo de contraste WCAG y conservan el alfa; estilos `auto`, `tint`, `duotone`, `mono`, `glow` y `original` en `dockIconStyle`, además de `dockRecolor: false` y `dockRecolorStrength` (0.2–1.0) en `dock.json`. `DockTint` se carga de forma perezosa sólo con `tintActive` y pinta la paleta de 26 colores en un único `Canvas`. El menú contextual (`DockMenu.qml`) es un `PopupWindow` xdg_popup con `grabFocus`/`onClosed` y ofrece anclar/desanclar, mover, acciones del `.desktop`, abrir nueva ventana y «Cerrar app» cuando está abierta (`kabuto-wm close-app`, que cierra todas sus ventanas); el capturador de toque del dock no se mapea con el menú abierto para no tapar sus opciones.
- **Iconos de menús y tarjetas:** 107 SVG lineales-kanji en `assets/icons/line/` y 155 pixel 16×16 en `assets/icons/pixel/` (78 de ReCord intactos Apache-2.0 y 77 originales Kabuto GPL-3.0, con redibujados `kabuto-*` para los que se leían mal) cubren barra, lanzador, menú secundario, tarjetas de Configs, Pomodoro, modo handheld, clima y el icono de fondos; `LineIcon` elige pixel/lineal según `Theme.iconStyle` (`pixel` por defecto en ReCore/ReCore Paper, o el override global Automático/Lineales/Pixel en `style.json`) con caída al catálogo lineal, y `ConfigIcon`/`RailButton`/`PillButton` lo usan con respaldo del tema. En ReCore/ReCore Paper el avatar del héroe es cuadrado con borde y el micrófono de la barra sólo aparece con captura activa real (`MicState.js`, enlaces/grupos PipeWire activos trackeados). La auditoría de símbolos de ReCord/ReCore añadió originales `check`, `info`, `warning`, `plus`, `minus`, `copy`, `user`, `headphones`, `download` y `external-link` (sin copiar iconos Solar/Lucide del kit ni marcas ajenas; el set pixel propio de ReCord va con su licencia Apache-2.0); Monitores usa `star` y Barra y dock usan `chevron-up`/`chevron-down`, y el estado al día de Shell y los botones −/+ del volumen usan `LineIcon`. El modo touch añade `handheld`, `minimize`, `maximize`, `restore` y `close` para el notch lateral, que usa `grid` para abrir la vista general de KDE (escritorios y programas, como Super+Tab), se despliega deslizando el asa del borde y comparte las formas labio/contenida/píldora (el labio con cuñas cóncavas reales) y la superficie `dock` con sombra del perfil de la barra. En touch, el launcher apila búsqueda y pestañas en dos filas y amplía campos, filas y tarjetas; Configs pasa a una columna con Modo touch primero y los controles compartidos crecen para el pulgar sin alterar el modo normal. El perfil de energía muestra el velocímetro lineal propio también en Rendimiento. En modo touch, la pulsación larga replica el clic derecho del lanzador, el perfil de energía y las herramientas de captura del reloj; volumen y micrófono abren un desplegable con deslizador, −/+ y mute/activar.
- **Barra:** los módulos viven en tres carriles libres (`left`, `center`,
  `right`) definidos en `bar.json`. El reloj se ancla al centro exacto de la
  barra (su caja, no el grupo entero) y se mantiene centrado al cambiar el
  ancho; cualquier módulo puede moverse entre carriles o reordenarse con drag
  & drop en modo edición. Mientras dura la edición, la propia barra muestra un
  botón táctil **Listo** que cancela el arrastre y apaga `BarLayout.editMode`
  sin cerrar el panel; al cerrar o cambiar de categoría también se apaga y
  desaparecen marcos y fantasma de arrastre. Las notificaciones activas forman
  una cola FIFO en el chip que se superpone junto al reloj en el lado con
  hueco libre, con ancho acotado y un contador discreto `n/total` (badge en
  barra vertical), sin desplazarlo ni tapar otros módulos; cada aviso se
  muestra al menos su tiempo antes de avanzar. El módulo opcional **Clima**
  pinta icono lineal y temperatura actual junto al reloj (o sólo icono en
  vertical) y abre Calendario con el pronóstico. Configs rápidas incorpora
  Actividades de KDE y accesos directos a KRunner y Vista general. El chip de
  ventana activa abre el selector de ventanas abiertas (`WindowSwitcher`),
  que enfoca y restaura con `kabuto-wm window-focus`.

## Estilos visuales y fondos

- **Perfiles (`theme/StyleProfiles.js`):** 44 perfiles agrupados en Kabuto,
  7 inspirados en Ambxst (Dotsquared, Frutiger Aero, Frutiger Aqua, GNOME,
  Liquid Glass, Manga, Retro), Lithic, Material, Adwaita, Fluent, los seis
  originales Neón (`neon`), Aurora (`aurora`), Nord (`nord`), Tokyo Night
  (`tokyo-night`), Gruvbox (`gruvbox`) y Brutalista (`brutalist`), la pareja
  ReCore (`recore`) y ReCore Paper (`recore-paper`) basada en ReCord/ReCore,
  cuatro inspirados en otras shells: Nothing (`nothing`, Nothing Phone/OS),
  Waybar (`waybar`), Tablero (`dashboard`, widgets Eww/AGS) y Breeze
  (`breeze`, KDE Plasma), las siete apariencias de Caparazon Shell: Cómic
  (`comic`, trama Ben-Day con zona limpia arriba a la izquierda), Neón sobre
  cristal (`neon-glass`, vidrio oscuro translúcido con borde luminoso del
  acento activo), Vidrio Mamba (`vidrio-mamba`), Tinta Mamba (`tinta-mamba`),
  Cristal Anime (`cristal-anime`), Mamba Anime (`mamba-anime`), Pixel 8 Bits
  (`pixel`), Pixel Mamba (`pixel-mamba`), Tinta Acuarela (`acuarela`), Acuarela
  Mamba (`acuarela-mamba`) y Terminal CRT (`crt`), y ocho lenguajes originales: Marea Ukiyo (`marea-ukiyo`),
  Musgo Umbrío (`musgo-umbrio`), Yume Pastel (`yume-pastel`), Tetsu-Oni
  (`tetsu-oni`), Duelo Arcade (`duelo-arcade`), HUD Orbital (`hud-orbital`),
  Nácar lunar (`nacar-lunar`), Cauce de luz (`cauce-de-luz`) y Textura
  (`texture`, imagen, GIF, vídeo o enlace directo editable por el usuario).
  El módulo declara `.pragma library` para que todos los QML compartan el
  mismo estado; los rices propios (`rice-*`) se registran en `CUSTOM_PROFILES`
  y los cambios de perfiles integrados en `builtinOverrides` (ambos desde
  `rices.json`); `factoryProfile(id)` conserva el original para restablecer.
  Cada perfil/override/rice guarda `paletteMode` (`profile` propia, `active`
  paleta activa o `wallpaper` paleta M3 del fondo extraída en
  `colors-wallpaper-<style>.json`, con caída a la activa), editable en Estilo
  visual (tarjeta «Paleta del estilo»), Editor (fuente de paleta, deshabilitando
  los colores propios latentes) y la pestaña Paleta. El perfil `liquid-glass`
  conserva su cristal radial `background → overBackground` de `StyledSurface`;
  los perfiles `comic`, `pixel`, `pixel-mamba`, `acuarela`, `acuarela-mamba`,
  `crt` y `neon-glass` usan los shaders de máscara originales de Caparazon
  Shell (`ComicSurface`, `PixelSurface`, `AcuarelaSurface`, `CrtSurface` y
  `NeonGlass` con `liquidglass.frag`) sobre la silueta que dibuja
  `StyledSurface`, con el acento oscurecido en superficies exteriores y el
  shader suave de tarjeta en las interiores, igual que el shell original.
  Los ocho perfiles originales restantes (`marea-ukiyo`, `musgo-umbrio`,
  `yume-pastel`, `tetsu-oni`, `duelo-arcade`, `hud-orbital`, `nacar-lunar` y
  `cauce-de-luz`) tienen shaders de máscara propios (grabado xilográfico,
  musgo con rocío, cristal pastel con cintas y estrellas, acero cepillado con
  tinta, HUD arcade, telemetría orbital, nácar iridiscente y canales de luz)
  con su `.vert/.frag/.qsb`; toman el relleno de la receta de superficie y los
  acentos de la paleta del perfil. Tinta Mamba y las variantes Anime
  reutilizan los shaders de Cómic y Neón (`anime-glass`) y Vidrio Mamba usa el
  cristal radial de Liquid Glass. Los 18 perfiles con shader se marcan como
  «Alto consumo» en el selector (`StyleProfiles.isHighConsumption`), igual
  que sus rices derivados.
  Cada perfil
  declara `icons`, `media` y `crt`; `ThemeStyle.iconStyle` elige globalmente
  iconos automáticos, lineales o pixel. Los ReCore pueden recolorear su acento
  con `RECORE_ACCENTS`/`withAccent` y editar cualquier rol directamente.
  Ambxst
  Default y Caelestiax se retiraron por ser equivalentes a Kabuto; la escena
  Sumi usa el perfil Kabuto con paleta OLED. Cada perfil define paleta
  (dinámica o fija), `roundness`/`corners`/`chamfer`, sombras, tipografía,
  forma de barra (`lip`, `contained`, `pill`, `island`, `bezel`), variante de
  dock (`default`, `floating`, `integrated`, `pill`, `bezel`) y superficies
  por variante (`bg`, `popup`, `bar`,
  `dock`, `rail`, `card`, `chip`, `pane`, `common`) con relleno sólido,
  degradado lineal/radial o halftone, opacidad y borde. Además de las nueve
  superficies de panel, cada perfil define cuatro superficies de control
  (`focus`, `primary`, `primaryFocus`, `internalbg`) con su `itemColor` para
  que botones, toggles y chips sigan el tema activo.
- **`StyledSurface` (`components/StyledSurface.qml`):** pinta la superficie del
  perfil activo con `Canvas` (o la de `profileId` en vistas previas), respeta
  el radio/chaflán y no atenúa a los hijos. Barra, dock, menús, `ConfigCard`,
  raíles y el selector de estilos lo usan; kabuto conserva el labio (`GlassPath`)
  y el cristal clásicos del dock. Las superficies que llevan sombra se dibujan
  visibles y aplican `MultiEffect` como `layer.effect` (no como fuente de un
  item oculto), evitando fondos transparentes al cambiar de perfil/opacidad.
- **Colores de Ambxst:** `resolvePalette()` deriva los roles que usan los
  presets originales: `background` como base, `surface` = background teñido
  con `overBackground` al 10 %, `surfaceBright` al 20 %, `surfaceVariant`,
  `surfaceTint`, `over*`, `*Container` y `*Fixed`. Así los halftones de
  Dotsquared/Manga/Retro no colapsan al mismo color y Liquid Glass recupera
  el cristal radial `background → overBackground` / `overSurfaceVariant` con
  sus opacidades 0.3/0.2. `StyledSurface` reproduce el radial en coordenadas
  normalizadas y el halftone con celdas de `2 × dotMax` y radio `dotMax→dotMin`.
- **Selector, editor y efectos:** Configs → **Apariencia** reúne en una
  sola tarjeta cinco pestañas con Loader perezoso: **Forma** (barra, dock,
  notch y esquinas, con `style.json` → `shapeBar`, `shapeDock`, `shapeNotch`,
  `shapeCorners`, `shellOpacity` y el filo de énfasis global `shellOutline` con grosor y color opcional, deshabilitado en perfiles con shader), **Estilo visual** (los 44 perfiles con
  vista previa real con el catálogo primero: buscador y chips de familia en
  `Flow` (sin desplegable), rejilla `Flow` de celdas fijas y badges
  «Actual»/«Modificado»/«Alto consumo»; debajo, en dos columnas, selector
  global de iconos Automático/Lineales/Pixel y fuente de paleta, más la
  tarjeta de textura multimedia para el perfil Textura
  (`ThemeStyle.textureSource`/`textureOpacity` con selector nativo kdialog/
  zenity); acceso al editor), **Editor** (`ThemeEditorPanel` + `ThemeColorField`,
  organizado en secciones internas Perfil/Colores/Superficies/Estilo/
  Interfaz: identidad, colores M3 y extras, acento ReCore hex y presets, 13
  superficies, forma, sombras, tipografía, iconos globales y del perfil,
  barra, dock y medios; **cualquier integrado se edita directamente** con un
  override persistente en `rices.json` que conserva su id —ReCore sigue
  siendo ReCore— y se restablece por campo o de fábrica; duplicar crea un rice
  `rice-*` aparte), **Paleta** (Material, OLED, Perla, Ghost, Mamba Negra y
  modo automático) y **Efectos** (CRT/Filtros en sub-pestañas, CRT opcional
  desactivado por defecto con tokens `Theme.crt*` y filtros de pantalla
  aplicados con un perfil ICC de salida de KWin/KScreen vía
  `ScreenFilterSettings`; ajustes avanzados plegados). Elegir un estilo no cambia la paleta ni la forma; elegir una
  paleta no devuelve el perfil a `kabuto`. `BarDockPanel`, `FormaPanel` y
  `ShellConfigPanel` agrupan sus opciones avanzadas en `ExpandableBlock` para
  no mostrar muros de controles.
- **ReCore / ReCore Paper:** paleta fija de ReCord/ReCore, superficies
  planas con línea de 1 px (sin halftone ni lavados teal), `roundness: 0`,
  Pixel Operator, iconos pixel 16×16, tintas propias (ash/faint/bone/cream),
  tinte de panel en el héroe (sin la carátula tiñendo el terminal) y avatar
  cuadrado con borde. El CRT global es opcional y arranca apagado en todos
  los perfiles; su brillo es señal, no teal central.
- **Fondos:** las carpetas no están fijas en código: se añaden con el selector nativo (`kdialog`/`zenity`) y se quitan desde `WallpaperPanel`, persistiendo en `wallpaper.json`; `theme/WallpaperSettings.qml` + `modules/wallpaper/` montan una
  capa `PanelWindow` en `WlrLayer.Background` por pantalla (sin foco ni
  entrada), con dos capas A/B para crossfade/zoom/deslizamiento, imágenes,
  GIF (`AnimatedImage`) y vídeo (`MediaPlayer` + `VideoOutput`, silenciado y
  en bucle), Ken Burns opcional y pantalla de respaldo oscura. La opción
  «Pausar en pantalla completa» (`pauseFullscreen`, activada por defecto)
  detiene vídeo, GIF, Ken Burns y el visualizador de audio de cada monitor
  mientras una ventana a pantalla completa lo cubre, reanudando al salir sin
  recargar el medio. El selector
  «Fondos» del menú secundario explora las carpetas configuradas mediante
  `kabuto-wallpaper scan`, que cachea miniaturas; `extract` obtiene la
  paleta con matugen (9 esquemas) o fallback ffmpeg/Go y escribe
  `colors-wallpaper-<paleta>.json` y `wallpaper-palette.json` (swatches ricos
  para degradados); `ThemeStyle.paletteSource` elige entre `accent` y
  `wallpaper`. El visualizador de audio, las barras de `Spectrum`/Marea y el
  fondo ambiental de Música pueden usar esos swatches mediante el ajuste
  «Paleta del fondo» (`vizWallpaperPalette`), sin pisar colores personalizados.
  **Wallpaper Engine (Steam Workshop 431960):** `kabuto-wallpaper we-scan`
  descubre bibliotecas Steam (`libraryfolders.vdf`, Flatpak/Snap) y valida
  `project.json` en Go (presets con tope 32, tipos scene/video/web, rutas
  confinadas, sin ejecutar contenido). Los vídeos WE exponen su archivo real
  y usan el motor QML, la caché H.264 y la pausa existentes; escenas/web se
  delegan a `kabuto-wallpaper we-render` con el motor KDE opcional
  `linux-wallpaperengine-kde` en `~/.local/opt` (pausa KWin, `--disable-mouse`,
  `--screen-root` por monitor) y caen a la vista previa estática si falta o
  falla; `kabuto-kde-wallpaper`, `Frame` y `extract` resuelven el ítem a su
  preview. Inspirado en el descubrimiento de bibliotecas de Ryoku (GPL-3.0)
  con enfoque nativo para vídeo y específico de KDE para escenas/web.
- **Forma por elemento:** Apariencia → Forma ofrece tarjetas con vista previa
  dibujada para elegir la barra (Labio, Contenida, Píldora, Isla, Bisel o Del
  estilo), el dock (Labio, Isla, Integrado, Píldora, Banda o Del estilo) y
  el notch táctil (Labio, Contenida, Píldora, Pestaña, Isla o Del estilo) de
  forma independiente; el labio del dock (`default`) también se llama
  «Labio», e «Isla» es el nombre visible del dock flotante
  (`floating`, con alias `island` en `style.json`). Las esquinas y las cuñas
  de pantalla se eligen aparte. La rejilla adapta sus columnas para que las
  seis opciones no desborden el panel. En la misma pestaña, el deslizador
  «Opacidad del fondo» (40–100 %) ajusta el fondo de barra, dock y notch sin
  atenuar iconos ni textos; se guarda como `shellOpacity` en `style.json` y
  usa la ruta alfa del `Canvas` de `StyledSurface` cuando baja del 100 %,
  multiplicándose con la opacidad propia de perfiles como Liquid Glass.
  Debajo, el interruptor «Filo de énfasis» (`shellOutline`, `shellOutlineWidth`
  de 1 a 4 px y `shellOutlineColor` hex opcional) añade un trazo de acento a
  barra, dock, menú y tarjeta principal (`StyledSurface` variantes `bar`,
  `dock`, `popup` y `bg`); se desactiva en perfiles con shader de máscara.
- **Audio, eventos locales y Modo Gaming:** el submenú suma la categoría
  **Audio** (`AudioPanel.qml`) con tarjetas verticales de volumen, micrófono y
  streams de aplicación, más desplegables de salida/entrada; el **Calendario**
  añade eventos locales propios (`theme/LocalEvents.qml`,
  `local-events.json`, anuales o puntuales, con recordatorios por
  notificación) listados y borrables junto a los de Google; **Configs
  rápidas** incorpora el tile «Modo Gaming» (`theme/GameMode.qml`) que se
  activa solo en pantalla completa o a mano, silencia el sampler y los
  visualizadores, apaga shaders y animaciones, activa No molestar temporal y
  cambia el perfil de energía a `performance` restaurando ambos al salir.
- **Fondos en KDE Plasma:** el fondo elegido se sincroniza con
  `kabuto-kde-wallpaper` mediante el plugin QML de usuario
  `org.kabuto.shell.wallpaper` (instalado por `kabuto-kde-theme`), que pinta la
  imagen fija o el primer fotograma de respaldo; `modules/wallpaper/WallpaperLayer.qml`
  es el único motor de imagen, GIF, vídeo y transiciones Ax-Less de dos capas. Las superficies
  glass con forma Labio usan la silueta cóncava de `StyledSurface` corregida.
  Las escenas/presets dejaron de mostrarse en Apariencia; la forma se edita
  directamente en la pestaña Forma y el atajo **Modo Gaming** de SteamOS
  (`steamosctl switch-to-game-mode`, icono `gaming-return`) sigue en el dock
  de fábrica.

## Tema global de KDE

`integration/kde/` contiene los temas globales **Kabuto**, **Kabuto Claro** y **Kabuto Perla** para Plasma 6, los temas Plasma `kabuto`/`kabuto-light`/`kabuto-perla`, las decoraciones Aurorae `Kabuto`/`KabutoLight`/`KabutoPerla` y los esquemas `Kabuto*.colors`. Los temas Plasma y Aurorae se materializan en la instalación desde los recursos completos de **Colloid KDE** (GPL-3.0, en `integration/kde/upstream/colloid/`): variante sólida sin blur, metadatos Plasma 6, nombres Kabuto y recolor con la paleta Material 3 activa. `kabuto-kde-theme` (backend Go) los instala en `$XDG_DATA_HOME`, sincroniza `Kabuto.colors`, los SVG de `kabuto`/`Kabuto` y el tema de apps con la paleta activa de la shell, y puede aplicar el tema sin `sudo`; `install.sh` compila el backend y lo ejecuta con `--install --sync --no-apply`. Reglas y guía operativa: [`DEVELOPMENT.md`](DEVELOPMENT.md).

### Sonido

`assets/sounds/recore/` guarda los 32 WAV originales del **RECORD Signal Pack** (CC0 1.0, leriart/ReCord, incluido en ReCore). `integration/sounds/recore/` es el tema de sonido XDG/KDE `recore` (`index.theme` + 91 eventos en `stereo/`: los 32 nombres del pack más los eventos estándar de KDE/XDG como `message-new-instant`, `dialog-error`, `dialog-warning`, `dialog-information`, `completion-success` y `audio-volume-change`). `kabuto-kde-theme --install` lo copia a `$XDG_DATA_HOME/sounds/recore/` y lo elige por defecto; `--uninstall` retira sólo ese tema. La shell reproduce sus eventos con `scripts/playsound.sh`, que lee `[Sounds] Theme` de `kdeglobals` en cada reproducción y cae a `freedesktop`/`ocean`/`oxygen`/`recore`; Configs → Shell muestra el tema activo con su nombre legible (`ReCore`).

## Componentes

### `StyledSurface`

Archivo: `components/StyledSurface.qml`.

- Propiedades: `variant` (`bg`/`popup`/`bar`/`dock`/`rail`/`card`/`chip`/
  `pane`/`common`/`focus`/`primary`/`primaryFocus`/`internalbg`), `radius`
  (`-1` usa `Theme.radius` o el del perfil), `color` opcional, `showBorder`,
  `backgroundOpacity` (0–1, sólo fondo de barra/dock/notch; se multiplica por
  la opacidad propia del perfil), `lip`/`lipSide`, `flushSide`, `fused*` y
  `repaintToken`, además de `profileId` para vistas previas.
- Dibuja con `Canvas` la superficie resuelta de `Theme.surfaces[variant]`
  (sólido, degradado lineal/radial multitono o halftone) con recorte por radio
  o chaflán a 45° y borde; la opacidad se aplica sólo al fondo. Las superficies
  sólidas opacas simples usan un `Rectangle` nativo (`fastSolid`), pero el
  `Canvas` repinta al hacerse visible, al salir de `fastSolid`, al cambiar la
  superficie/perfil/paleta (`onSurfaceChanged`) o con `repaintToken` para no
  quedar en blanco al cambiar de estilo con la superficie oculta. Las máscaras
  de perfiles con shader viven en un único Loader asíncrono que sólo instancia
  el tipo activo; el relleno sólido cubre la carga y en `kabuto`/Modo Gaming no
  se crea ninguna máscara dormida.
- Los hijos entran por la propiedad por defecto. No usa `QtQuick.Controls` ni
  colores hardcodeados.

### `ConfigCard`

- Raíz `Item` sin relleno propio; el fondo es un `StyledSurface` con
  `variant: "card"` y `radius: Theme.radiusCard`.
- Cabecera con badge (`ConfigIcon` basado en `LineIcon` o `glyph` kanji),
  título, subtítulo y acción opcional; el contenido se inyecta en
  `ColumnLayout`.

### `SegmentedChoice`

Archivo: `modules/secondmenu/SegmentedChoice.qml`.

- Fila de segmentos con `options: [{ key, label }]`, `value` y señal `picked(key)`.
- Activo: fondo `m3Primary`, texto `m3OnPrimary`. Inactivo: `Theme.chip`, texto `Theme.text`.
- Transición de color con `Theme.durFast`.
- No recorta etiquetas: usar textos cortos. Para catálogos más grandes, usar `Grid` + `Repeater` de chips.

### Chips de lista

- `Rectangle` con `radius: Theme.radius`, `height: 28`, fondo `Theme.chip`.
- Activo: `m3SurfaceContainerHighest`, borde `m3Primary` de 2 px, texto `Font.DemiBold`.
- Interacción: `MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor }`.

### `DropdownChoice`

Archivo: `modules/secondmenu/DropdownChoice.qml`.

- Desplegable compacto sin `QtQuick.Controls`: cabecera de 30 px (26 px con
  `compact: true`) con valor actual sobre `Theme.chipHover` y borde
  `Theme.m3OutlineVariant` (o `m3Primary` abierto), y lista flotante
  superpuesta que se cierra al elegir o al pulsar de nuevo la cabecera. No
  empuja el resto de la tarjeta ni crea scroll interno.
- La lista sigue el mismo lenguaje que el `FloatingMenu` de Configs rápidas:
  relleno `Theme.chip`, borde `Theme.m3Outline`, radio `Theme.radius + 4`,
  margen interior de 8 px y entrada animada con `Theme.dur` (opacidad,
  `scale` 0.96→1 y desplazamiento de -5 px, o +5 px con `opensUpward: true`
  para los selectores de la fila inferior). El panel que la contiene sube de
  capa (`z`) mientras está abierta para no quedar tapado por la tarjeta vecina.
- Las opciones pueden llevar `swatch` (`#rrggbb`): se pinta una muestra de
  color junto al texto, tanto en la cabecera como en cada fila.
- Muestra como mucho 6 filas centradas en el valor actual; si hay más
  opciones (resoluciones), se navega con la rueda o con las flechas ▴/▾ de los
  extremos.
- Activo: cabecera `Theme.chipHover` con borde `m3Primary`; opción actual con
  fondo `m3Primary` y texto `m3OnPrimary`.

### `SettingSwitch`

Archivo: `modules/secondmenu/SettingSwitch.qml`.

- Fila de 46 px con etiqueta, nota opcional y muestra de color opcional junto
  al asa; `compact: true` la reduce a 30 px con nota (24 px sin ella) para las
  tarjetas 2×2 de Niri.
- Relleno `Theme.chipHover` (nunca negro puro). Interruptor de 38×22 px
  (34×20 en compacto): pista `m3Primary` cuando está activo y `Theme.chip`
  con borde `m3OutlineVariant` cuando no; asa de 14 px con
  `m3OnPrimary`/`textDim`.
- Uso: ajustes booleanos de Ventanas y Comportamiento (en Comportamiento dos
  filas fijas con aire debajo) y el interruptor de monitor principal en
  Monitores; en Ventanas la muestra de color va a la izquierda del asa.

### `SettingSlider`

Archivo: `modules/secondmenu/SettingSlider.qml`.

- Deslizador sin controles de Qt: etiqueta, valor con sufijo y pista de 8 px
  con relleno `m3Primary`; `compact: true` reduce la fila a 23 px, deja
  etiqueta, pista y valor en una sola línea sobre la tarjeta (sin caja) y usa
  pista de 4 px con asa de 12 px `Theme.chip` y borde `m3Outline`.
- La variante no compacta mantiene fondo `Theme.chipHover`. Nunca usa
  superficies negras puras.
- Mientras se arrastra emite `moved(value)` para actualizar la vista previa;
  al soltar emite `committed(value)` una sola vez para llamar al CLI.

### `ScalePicker`

Archivo: `modules/secondmenu/ScalePicker.qml`.

- Deslizador de escala continuo o discreto (`options` opcional) con `value`,
  `from`, `to`, `step`, `valueScale`, `suffix` y señales `moved`, `picked`,
  `committed` y `canceled`; para el tamaño global va de 0.5 a 2.0 (50–200 %)
  con paso 0.05 (5 %) y muestra el porcentaje entero.
- Superficie `StyledSurface` `internalbg` con radio `Theme.radius`, pista
  `Theme.m3OutlineVariant`, relleno/asa `primary` y foco visible de 1 px
  `Theme.m3Primary`; en modo táctil (`HandheldMode.enabled`) crece la fila y
  la zona de arrastre a 44 px.
- Teclado (`Left`/`Right`/`Home`/`End`), rueda, `Accessible.role:
  Accessible.Slider` con nombre/descripción e `increase`/`decrease`. Configs
  sólo escribe `scale.env` al confirmar (`committed`); mientras se arrastra
  actualiza una vista previa local.

### `StepperInput`

Archivo: `modules/secondmenu/StepperInput.qml`.

- Entrada numérica de 30 px (24 px en compacto) sobre `Theme.chipHover` con
  borde `Theme.m3OutlineVariant`, flechas arriba/abajo y confirmación con
  Intro o al perder el foco; emite `valueEdited(value)` sin escribir por su
  cuenta. En compacto oculta la etiqueta y centra el número.

### Botón de acción

- `Rectangle` de 34 px, radio `Theme.radius`, fondo `m3Primary`, texto `m3OnPrimary` 12 px `DemiBold`.
- Deshabilitado o en curso: `Theme.chip` con `Theme.text`.
-Texto: verbos cortos en español (`Aplicar`, `Aplicando…`).

### Hosts de panel

- `Item` con `width: parent.width` y `height: loader.item ? loader.item.implicitHeight : 0`.
- `Loader { anchors.fill: parent; sourceComponent: ... }`.
- Nunca alturas fijas como `360` ni `Math.max(280, ...)` para contenido.

## Layout del submenú

- Raíz: `Flickable` con `clip: true`, `contentWidth: width`, `contentHeight: body.implicitHeight`, `boundsBehavior: Flickable.StopAtBounds` e `interactive: contentHeight > height`.
- `Column id: body` con `width: root.width`, `spacing: 10`.
- Cabecera: `Row id: header`, altura 22, texto 15 px `DemiBold`.
- **Niri configs** usa un tablero 2×2 de tarjetas sin cabecera ni pie de categoría: Monitores y Ventanas a la izquierda (columna más ancha, ~66 %) y Teclado y Comportamiento a la derecha (~34 %). El alto de las tarjetas se deriva de todo el alto visible del submenú (`boardHeight`, `topRowHeight`, `bottomRowHeight`), como en Configs de Kabuto Shell, y los controles usan sus variantes compactas para que las cuatro tarjetas entren sin bajar por la categoría en el tamaño normal del submenú (700×514).
- Las listas largas usan `Grid` + `Repeater` sin `GridView` interactivo.

### Configs de Kabuto Shell

- La categoría usa el rail global del menú secundario; no añade otra barra
  lateral dentro del panel.
- La categoría se organiza en cuatro pestañas superiores con visibilidad
  exclusiva: **Apariencia** (tarjeta `AppearancePanel.qml` con **Forma**,
  **Estilo visual**, **Editor**, **Paleta** y **Efectos**), **Interfaz**
  (Modo touch y Barra y dock a la izquierda; Pantalla y escala a la derecha,
  con las dos columnas repartidas a mitades en escritorio y apiladas en
  touch; la tarjeta Escala usa un `ScalePicker` continuo de 50–200 % con paso
  del 5 %, sin chips de porcentaje, y los controles acotan/eliden el texto
  para no desbordar la tarjeta), **Música**
  (tarjeta de Música y Visualizador de audio con sus secciones plegadas por
  defecto) y **Sistema** (Batería, actualizaciones/sonidos y Portapapeles).
  Todo comparte el único `Flickable` del panel y el cambio de pestaña vuelve
  arriba.
- **Fondos** separa **Galería** (por defecto), **Ajustes** y **Online** en
  pestañas; **Barra y dock** usa un selector global **Barra | Dock** que
  muestra Disposición + Módulos o Disposición + Dock según corresponda.
- `ConfigCard` centraliza la cabecera con badge, título y subtítulo opcional
  (las tarjetas de Niri configs no lo usan para no repetir en texto lo que ya
  muestran los controles). Todo el
  color sale de `Theme.qml`; no se conserva la paleta violeta fija de la
  propuesta.
- **Sello radial de sesión (`modules/bar/PowerMenu.qml`):** sobre un velo
  oscuro con el escritorio desenfocado, un mon central con el kanji 兜 y la
  leyenda «KABUTO» (`components/KabutoSeal.qml`, reutilizable) ocupa el centro,
  entre la cabecera «Sesión» y la pista de la acción actual; cinco acciones
  (bloquear, cerrar sesión, suspender, apagar, reiniciar) orbitan un anillo de
  tokens con su icono lineal y etiqueta. La geometría queda acotada a pantallas
  estrechas y touch; el foco de teclado usa un anillo exterior de 1 px
  `m3Primary`, separado del hover, y la despedida mantiene el sello sobre una
  frase en serif CJK JP, con fundido y sin desplazamiento ni escala. Sustituye
  a la antigua fila de círculos sin tarjeta.
- Las miniaturas de estilo muestran las superficies y el acento reales de
  cada paleta. La pestaña **Estilo visual** pinta vistas previas reales con
  `StyledSurface` y `profileId`; **Paleta** pinta las cinco paletas cacheadas;
  **Forma** aplica los overrides de barra, dock y esquinas en caliente. La
  vista previa de barra y dock usa las posiciones guardadas.
- Los controles nuevos (`CompactToggle`, `PositionPicker` y `ScalePicker`)
  son compactos, pero conservan el contrato funcional del panel anterior.

### Niri configs

- Tablero 2×2 dentro del único `Flickable` de la categoría, sin scrolls
  anidados ni cabecera/pie propios: `MonitorsPanel`, `KeyboardLayoutPanel`,
  `WindowStylePanel` y `WindowBehaviorPanel`, cada uno con raíz `ConfigCard`.
  `boardHeight = Math.max(455, root.height)`; en el submenú de 1920×1080
  (700×514) `contentHeight` coincide con el alto e `interactive` queda en
  falso; si la ventana baja del mínimo, el `Flickable` sigue disponible.
- Columnas asimétricas como en la referencia: izquierda
  `leftColumnWidth = Math.max(260, Math.round((width - 10) * 0.66))`
  (Monitores y Ventanas) y derecha `rightColumnWidth = Math.max(180,
  width - columnGap - leftColumnWidth)` (Teclado y Comportamiento).
- Ningún elemento dentro de las tarjetas usa negro puro: se prefieren
  `Theme.chip`, `Theme.chipHover`, `Theme.m3OutlineVariant` y
  `Qt.darker(Theme.chip, 1.45)` para la vista previa de Monitores.
- Las cuatro tarjetas de Niri configs omiten subtítulos y notas explicativas
  que repetían el estado visible (recuento de monitores, valores de los
  deslizadores, idioma activo, estado de los interruptores o “sigue al
  ratón”): sólo quedan título, controles y mensajes de estado transitorios.
- Las tarjetas interiores (vista previa de Monitores, miniaturas y ventanas
  de la vista previa de Ventanas) no llevan borde neutro
  `m3OutlineVariant`; sólo conservan el borde de estado (`m3Primary` en la
  miniatura seleccionada y el color de borde efectivo en la ventana activa).
- **Monitores**: píldora numerada en la cabecera; vista previa de 132 px a la
  izquierda sin borde, con miniaturas numeradas, la seleccionada con borde
  `m3Primary` y tinte primario (las demás sin borde) y estrella de principal;
  a la derecha interruptor compacto de monitor principal, resolución en
  desplegable compacto, rotación segmentada compacta y fila final con
  steppers x/y compactos y botón Aplicar. La vista previa absorbe el alto.
- **Teclado**: chips oscuros (`Theme.chipHover`, activo `m3Primary`) en tres
  filas fijas de dos (`quickRows`: Español/Latinoamérica, English (US)/English
  (UK), Français/Deutsch), cada fila centrada con `Layout.alignment:
  Qt.AlignHCenter`; dos espaciadores `Layout.fillHeight` simétricos centran el
  bloque completo (chips, desplegable compacto de variante y botón Aplicar)
  en el alto de la tarjeta; mensaje de estado al pie con `elide:
  Text.ElideRight`.
- **Ventanas**: vista previa de 132 px a la izquierda con degradado
  `m3Primary`→`m3Secondary` (redondeado) y dos ventanas verticales de relleno
  `Theme.chip` (la activa con el color de borde efectivo; la inactiva sin
  borde); a la derecha una
  columna que ocupa todo el alto (`Layout.fillHeight`) y reparte el espacio
  entre los tres `SettingSlider` compactos en una línea (Redondeo, Separación,
  Borde, todos con `Layout.fillHeight`) y la fila “Color del borde” con un
  `DropdownChoice` que abre hacia arriba (`opensUpward: true`) y ofrece
  “Automático” más colores manuales derivados de `Theme.qml` (Acento,
  Secundario, Terciario, Error, Claro) con muestra visual; “Automático” envía
  `borderAuto=true` y un color envía `borderColor=#rrggbb` (y conserva el
  color personalizado si el config ya traía uno). La vista previa refleja el
  color elegido. Se aplica al soltar o elegir.
- **Comportamiento**: dos `SettingSwitch` de 46 px (Enfoque automático y
  Centrar ventanas), sin notas ni relleno sobrante, aplicados al instante.
- `ConfigCard` expone `contentSpacing` (8 px por defecto; 0-6 px en las
  tarjetas densas) y los mensajes de error/aviso van en una línea con
  `elide: Text.ElideRight`. `Theme.qml` expone `m3Secondary` para el
  degradado de la vista previa de Ventanas.
- El CLI expone `window-style` y `window-behavior` (lectura JSON y
  `--set clave=valor`). El snippet `config.d/26-shell-window-style.kdl` se
  incluye después de `25-border-accent.kdl`; con borde automático sólo fija la
  anchura para no pisar el acento. El centrado de ventanas se guarda siempre
  en un layout persistente (`20-layout-and-overview.kdl` o el config raíz),
  nunca en ese snippet generado, para que sobreviva a cambios de borde y
  reinicios; el teclado se escribe en el dueño del bloque `xkb` y se relee al
  arrancar la shell.
- Los tests de contrato de paneles están en `tests/test_niri_configs_panel.py`,
  `test_monitors_panel.py`, `test_keyboard_layout_panel.py`,
  `test_niri_window_panels.py` y `tests/test_niri_window_style_cli.py` (que
  cubre la persistencia entre procesos y la regeneración del snippet del
  acento).

## Interacción y feedback

- Un clic cambia selección pendiente; un botón **Aplicar** confirma los cambios persistentes.
- En Niri configs, Monitores y Teclado llevan botón Aplicar porque modifican el config; los ajustes de Ventanas y Comportamiento se aplican al instante.
- Los mensajes de estado van al final del panel, con error en `m3Error` y aviso en `Theme.textDim`.
- No se anuncian reinicios de shell cuando la acción sólo recarga niri.
- No se agrega sonido, vibración ni animación nueva; si hace falta, usar `Theme.durFast`/`Theme.dur`.

## Límites

- QML puede leer/escribir estado del sistema únicamente mediante `Process { command: ["kabuto-wm", ...] }`.
- Prohibido en QML de paneles: `FileView`, `.config/niri`, `~/.config`, `niri msg`, `localectl`, `kwriteconfig6`.
- La config de niri, KDE y autostart se modifica sólo desde la CLI, con escritura atómica y validación.
- No se toca `40-environment.kdl` ni `~/.config/autostart/kabuto.desktop`.

## Verificación visual

El QA visual lo hace el usuario de forma manual cuando lo pida. No se mueve el mouse ni se capturan pantallas sin permiso explícito.
