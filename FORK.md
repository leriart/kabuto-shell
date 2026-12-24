# Fork de Kabuto Shell

**Kabuto Shell** (`Kabuto-shell`) es un fork de
[Caparazón Shell](https://github.com/ezku100/caparazon-shell), shell de
escritorio Quickshell para KDE Plasma 6 (Wayland) y niri creada por `ezku100` y
contribuidores y publicada bajo **GPL-3.0**.

- **Repositorio del fork:** <https://github.com/leriart/kabuto-shell>

## Procedencia

- **Upstream / base:** Caparazón Shell
  (<https://github.com/ezku100/caparazon-shell>), GPL-3.0.
- **Estado:** fork activo de Kabuto Shell. Conserva la arquitectura QML, los
  tokens de diseño, los scripts de integración y el instalador del proyecto
  original, y añade marca propia, documentación, aliases compatibles y mejoras
  inspiradas en Ambxst y Ryoku.
- **Licencia:** GPL-3.0, sin cambios. Ver [`LICENSE`](LICENSE) y
  [`NOTICE`](NOTICE).
- **Capturas:** las de `docs/screenshots/` corresponden a la base heredada de
  Caparazón Shell; se conservan como documentación de la base heredada.

## Compatibilidad

Para no romper instalaciones existentes, los identificadores técnicos del
upstream (`caparazon-wm`, `caparazon-shell-ipc`, `caparazon-shell.service`,
`~/.config/caparazon`, `~/.config/quickshell/caparazon`,
`~/.cache/caparazon`, variables `CAPARAZON_*` y plantillas
`caparazon-shell*`) se mantienen como canónicos por compatibilidad. El
instalador crea los alias `kabuto-wm`, `kabuto-shell`, `kabuto-shell-ipc`,
`kabuto-shell-path`, `kabuto-guardian.sh`, `kabuto-update`,
`kabuto-update-check.sh` y `kabuto-shell.service`; la estrategia completa está
en [`docs/kabuto-branding.md`](docs/kabuto-branding.md).

## Inspiraciones y créditos

La procedencia detallada de código, ideas de UX y assets de terceros está en la
sección **Inspiraciones, fork y créditos** de [`README.md`](README.md) y
[`README.en.md`](README.en.md). En resumen:

- Base y código heredado: **Caparazón Shell** (GPL-3.0).
- Ideas de UX y estilos reimplementados o catalogados: **Ambxst** (AGPL-3.0,
  sin copia de código: presets visuales, superficie y motor de fondos con
  matugen), **Ryoku** (GPL-3.0, levantamiento documentado y lenguajes de diseño
  como inspiración de perfiles) y **Ax-Less / NothingLess** (proyecto del autor
  del fork, AGPL-3.0, referencia para el crossfade de wallpapers); ver
  `docs/style-references.md`. Sin copia de código literal.
- Inspiración visual y de lenguaje de diseño: **Material 3**, **Hyprland**,
  **NothingOS** y el estilo oscuro **Mamba Negra**.
- Ecosistema y dependencias externas: **KDE Plasma / KWin**, **Quickshell**,
  **niri**, **matugen**, **accent-theme**, **Tela Circle** y **Papirus**.
- Assets de terceros incluidos en el repo: fuente **Great Vibes** (SIL OFL
  1.1, ver `assets/fonts/OFL.txt`). El logo `assets/kabuto-logo.svg` es
  original del fork (GPL-3.0): un sello de tinta oscura con el kanji 兜
  (kabuto, casco samurái) en blanco, cuyo contorno vectorial deriva de Noto
  Serif CJK JP Black (SIL OFL 1.1).

Este es un proyecto comunitario no oficial y no está afiliado a los proyectos
mencionados ni a sus autores.
