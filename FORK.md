# Origen y autonomía de Kabuto Shell

**Kabuto Shell** (`Kabuto-shell`) es un shell de escritorio propio para KDE
Plasma 6 (Wayland), construido sobre Quickshell y Qt 6 / QML. Su origen legal
es un fork de [Caparazón Shell](https://github.com/ezku100/caparazon-shell),
shell creada por `ezku100` y contribuidores y publicada bajo **GPL-3.0**.

- **Repositorio:** <https://github.com/leriart/kabuto-shell>
- **Manifiesto de identidad:** [`PHILOSOPHY.md`](PHILOSOPHY.md)

## Procedencia legal

- **Upstream original:** Caparazón Shell
  (<https://github.com/ezku100/caparazon-shell>), GPL-3.0; se conservan sus
  avisos de copyright, licencia y atribución donde corresponde.
- **Estado:** proyecto propio y activo. Kabuto mantiene su propio backend Go,
  su integración KDE-only, su sistema de 44 perfiles visuales, rices, editor,
  iconos lineales-kanji y pixel, modo handheld y lenguaje de superficies. No
  depende de Caparazón Shell para instalarse, ejecutarse ni evolucionar.
- **Licencia:** GPL-3.0, sin cambios. Ver [`LICENSE`](LICENSE) y
  [`NOTICE`](NOTICE).
- **Capturas:** las de `docs/screenshots/` son capturas propias de Kabuto Shell.

## Nombres

Kabuto Shell usa la marca y los identificadores `kabuto-*` en todo el
proyecto: binarios (`kabuto-wm`, `kabuto`, `kabuto-kde-theme`, …), servicio
`kabuto-shell.service`, lanzador `scripts/kabuto-shell`, configuración
`~/.config/kabuto`, caché `~/.cache/kabuto` y variables `KABUTO_*`.

## Inspiraciones y créditos

La procedencia detallada de código, ideas de UX y assets de terceros está en la
section **License and credits** of [`README.md`](README.md) and
[`README.es.md`](README.es.md). En resumen:

- Base y código heredado con atribución GPL: **Caparazón Shell** (GPL-3.0).
  La identidad y la arquitectura actual de Kabuto se describen en
  [`PHILOSOPHY.md`](PHILOSOPHY.md).
- Ideas de UX y estilos reimplementados o catalogados: **Ambxst** (AGPL-3.0,
  sin copia de código: presets visuales, superficie y motor de fondos con
  matugen), **Ryoku** (GPL-3.0, levantamiento documentado y lenguajes de diseño
  como inspiración de perfiles) y **Ax-Less / NothingLess** (proyecto del autor
  del fork, AGPL-3.0, referencia para el crossfade de wallpapers); ver
  `CONTRIBUTING.md`. Sin copia de código literal.
- Inspiración visual y de lenguaje de diseño: **Material 3**, **Hyprland**,
  **NothingOS** y el estilo oscuro **Mamba Negra**.
- Ecosistema y dependencias externas: **KDE Plasma / KWin**, **Quickshell**,
  **matugen**, **accent-theme**, **Tela Circle** y **Papirus**.
- Assets de terceros incluidos en el repo: fuentes **Great Vibes** (SIL OFL
  1.1, ver `assets/fonts/OFL.txt`) y **Pixel Operator / Pixel Operator Mono**
  de Jayvee Enaguas (CC0 1.0, ver
  `assets/fonts/LICENSE-PixelOperator.txt`), estas últimas para la apariencia
  **ReCore** inspirada en los proyectos **ReCord** (Apache-2.0) y **ReCore**
  (GPL-3.0-or-later) de leriart. También se incluye el **RECORD Signal Pack**
  de leriart/ReCord/ReCore (CC0 1.0, ver `assets/sounds/recore/LICENSE.txt`),
  usado por el tema de sonido XDG/KDE `recore` de `integration/sounds/recore/`.
  También se incluye el subconjunto de iconos pixel 16×16 propio de ReCord
  (`assets/icons/pixel/`, Apache-2.0, ver
  `LICENSE-ReCord-Apache-2.0.txt` y `README.md`); los iconos pixel
  originales de Kabuto (incluidos los `kabuto-*` redibujados para mejor
  lectura a 15 px) son GPL-3.0. No se copian iconos Solar/Lucide del kit
  de ReCore ni marcas de terceros. El generador de perfiles ICC de filtros de
  pantalla es original de Kabuto (GPL-3.0-or-later), inspirado sólo en la
  idea de filtros de pantalla de Brain_Shell (AGPL-3.0). El logo
  `assets/kabuto-logo.svg` es
  original del fork (GPL-3.0): un sello de tinta oscura con el kanji 兜
  (kabuto, casco samurái) en blanco, cuyo contorno vectorial deriva de Noto
  Serif CJK JP Black (SIL OFL 1.1).

Este es un proyecto comunitario no oficial y no está afiliado a los proyectos
mencionados ni a sus autores.
