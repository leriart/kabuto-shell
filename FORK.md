# Fork de Kabuto Shell

**Kabuto Shell** (`Kabuto-shell`) es un fork de
[Caparazón Shell](https://github.com/ezku100/caparazon-shell), shell de
escritorio Quickshell para KDE Plasma 6 (Wayland) y niri creada por `ezku100` y
contribuidores y publicada bajo **GPL-3.0**.

## Procedencia

- **Upstream / base:** Caparazón Shell
  (<https://github.com/ezku100/caparazon-shell>), GPL-3.0.
- **Estado:** fork en rebranding. Conserva la arquitectura QML, los tokens de
  diseño, los scripts de integración y el instalador del proyecto original, y
  añade documentación y marca Kabuto Shell, además de mejoras en curso.
- **Licencia:** GPL-3.0, sin cambios. Ver [`LICENSE`](LICENSE) y
  [`NOTICE`](NOTICE).
- **Capturas:** las de `docs/screenshots/` corresponden a la base heredada de
  Caparazón Shell; se conservan como documentación y se actualizarán cuando el
  rebranding visual esté completo.

## Compatibilidad

Para no romper instalaciones existentes, los identificadores técnicos del
upstream (`caparazon-wm`, `caparazon-shell-ipc`, `caparazon-shell.service`,
`~/.config/caparazon`, `~/.config/quickshell/caparazon`,
`~/.cache/caparazon`, variables `CAPARAZON_*` y plantillas
`caparazon-shell*`) se mantienen por ahora. La estrategia completa de renombrado
y alias (`kabuto-wm`, `kabuto-shell`, `KABUTO_*`, migración de rutas y
servicio) está en [`docs/kabuto-branding.md`](docs/kabuto-branding.md).

## Inspiraciones y créditos

La procedencia detallada de código, ideas de UX y assets de terceros está en la
sección **Inspiraciones, fork y créditos** de [`README.md`](README.md) y
[`README.en.md`](README.en.md). En resumen:

- Base y código heredado: **Caparazón Shell** (GPL-3.0).
- Ideas de UX reimplementadas o catalogadas: **Ambxst** (AGPL-3.0, sin copia de
  código) y **Ryoku** (GPL-3.0, inspiración a integrar, sin copia de código).
- Inspiración visual y de lenguaje de diseño: **Material 3**, **Hyprland**,
  **NothingOS** y el estilo oscuro **Mamba Negra**.
- Ecosistema y dependencias externas: **KDE Plasma / KWin**, **Quickshell**,
  **niri**, **matugen**, **accent-theme**, **Tela Circle** y **Papirus**.
- Assets de terceros incluidos en el repo: fuente **Great Vibes** (SIL OFL
  1.1, ver `assets/fonts/OFL.txt`). El logo `assets/kabuto-logo.svg` es
  original del fork (GPL-3.0).

Este es un proyecto comunitario no oficial y no está afiliado a los proyectos
mencionados ni a sus autores.
