# Plan y registro de rebranding: Caparazón Shell → Kabuto Shell

Fecha: 2026-12-23
Alcance de este documento: inventario del nombre `Caparazón`/`caparazon` en el
repositorio, qué se renombra a **Kabuto Shell** (`kabuto-shell`) y qué se
conserva como alias de compatibilidad para no romper instalaciones existentes.

> **Resumen:** Kabuto Shell es un **fork** de Caparazón Shell (GPL-3.0). La
> marca visible pasa a Kabuto Shell; los identificadores técnicos que usan
> usuarios, servicios systemd, scripts, plantillas de tema y tests se mantienen
> como canónicos durante la transición y se exponen alias `kabuto-*`/`KABUTO_*`
> antes de plantear cualquier renombrado real.

## 1. Inventario del nombre en el repo

Levantamiento con `grep -rniI "caparaz"` (excluyendo `.git`, cachés y
binarios) al 2026-12-23:

- ~1.700 coincidencias totales de `caparazon`/`Caparazón`/`Caparazon`/
  `caparazón`/`CAPARAZON` en más de 100 archivos.
- Identificadores técnicos más repetidos:

| Identificador | Apariciones aprox. | Dónde vive | Decisión |
| --- | ---: | --- | --- |
| `caparazon-wm` | 509 | `integration/bin/caparazon-wm.py`, `modules/**`, `install.sh`, `tests/**` | **Se conserva** como CLI canónico; alias futuro `kabuto-wm` |
| `caparazon-shell` | 219 | `scripts/caparazon-shell`, servicio, plantillas, tests | **Se conserva** como nombre técnico/launcher; alias futuro `kabuto-shell` |
| `~/.config/caparazon` / `.config/caparazon` | ~88 | QML, Python, `install.sh`, tests | **Se conserva** como ruta de configuración |
| `~/.cache/caparazon` / `.cache/caparazon` | ~85 | QML, scripts, `install.sh`, tests | **Se conserva** como caché |
| `caparazon-shell-ipc` | 44 | `integration/bin/caparazon-shell-ipc.sh`, QML, niri binds, tests | **Se conserva**; alias futuro `kabuto-shell-ipc` |
| `CAPARAZON_ICON_THEME` | 40 | launcher, niri config, `caparazon-wm`, tests | **Se conserva**; leer también `KABUTO_ICON_THEME` |
| `caparazon.desktop` | 23 | autostart, tests | **Se conserva** archivo/ID; el `Name=` visible puede cambiar |
| `caparazon-shell-path` | 21 | helper IPC, tests | **Se conserva**; alias futuro `kabuto-shell-path` |
| `caparazon-shell-oled/perla/ghost/mamba-negra` | ~59 | `install.sh`, `integration/theme/`, tests | **Se conserva** ID de plantilla en `accent-theme` |
| `app-caparazon@autostart.service` | 16 | `install.sh`, tests de desinstalación | **Se conserva** por compatibilidad de limpieza |
| `caparazon-guardian` | 16 | `integration/bin/caparazon-guardian.sh`, autostart, `install.sh` | **Se conserva**; alias futuro `kabuto-guardian.sh` |
| `caparazon-app-*` | ~48 | `integration/theme/app-theme/templates.d/` | **Se conserva** descriptor de `accent-theme` |
| `caparazon-update*` / `caparazon-repair` | ~25 | `integration/bin/`, `scripts/`, `install.sh` | **Se conserva**; alias futuros `kabuto-update*`/`kabuto-repair` |
| `~/.local/opt/caparazon-steamos` / `10-caparazon-path.sh` | ~15 | bootstrap SteamOS, `install.sh`, tests | **Se conserva**; ruta nueva opcional solo con migración |
| `CAPARAZON_*` (resto de variables) | 96 en total | instalador, bootstrap, CLI, guardian | **Se conserva**; añadir lectura `KABUTO_*` con fallback |
| `net.local.quickshell-2` | tests/install | atajo global KDE | **Se conserva para siempre** (ID en `kglobalshortcutsrc`) |

Nombres que **no** son marca Caparazón y no se tocan:

- `ezku-desktops`, `ezku-desktops-daemon.py`, `ezkudesktops`,
  `org.ezku.Desktops`, `KWinActiveTitle.js`, `KWinWindowAction.js`: puente de
  escritorios/ventanas de KWin heredado del ecosistema upstream/Ezku.
- `accent-theme`: motor externo de temas.
- Nombres de terceros en dependencias y créditos (KDE, KWin, Quickshell, niri,
  matugen, Tela Circle, Papirus, Ambxst, Ryoku, etc.).

## 2. Marca visible vs identificador técnico

### 2.1 Marca visible (se renombra)

| Lugar | Antes | Después |
| --- | --- | --- |
| Título/descripción README (`README.md`, `README.en.md`) | Caparazón Shell | **Kabuto Shell** (fork de Caparazón Shell) |
| Título y texto de diseño (`DESIGN.md`) | Caparazón Shell / Configs de Caparazón Shell | **Kabuto Shell** / Configs de Kabuto Shell |
| Metadatos Python (`pyproject.toml`) | `name = "caparazon-shell"` | `name = "kabuto-shell"` + URLs upstream/source |
| Instalador curl (`install-curl.sh`) | prefijo `[caparazon]`, textos «Caparazón Shell» | prefijo `[kabuto]`, textos «Kabuto Shell» |
| Logo y assets | — | `assets/kabuto-logo.svg` original del fork: sello de tinta con el kanji 兜 blanco |
| Atribución legal | solo `LICENSE` GPL-3.0 | `NOTICE`, `FORK.md`, `LICENSE` intacto |
| UI QML (pendiente del maestro) | `Configs de Caparazón Shell`, textos en `modules/secondmenu/SecondMenu.qml`, `ShellConfigPanel.qml`, etc. | `Configs de Kabuto Shell` (actualizar tests que fijan el literal) |
| `.desktop` / systemd visibles (pendiente) | `Name=Caparazón`, `Name=Caparazon Menu`, `Description=Caparazón ...` | `Name=Kabuto Shell`, `Name=Kabuto Menu`, `Description=Kabuto Shell ...` manteniendo nombres de archivo |
| Ayudas/comentarios de `install.sh`, `scripts/`, `packaging/` (pendiente) | «Caparazon»/«Caparazón» | Kabuto Shell (sin tocar identificadores) |
| `uv.lock` (pendiente del maestro) | `name = "caparazon-shell"` | regenerar con `uv lock` tras cambiar `pyproject.toml` |

### 2.2 Identificadores técnicos (se conservan)

No se renombran en esta fase para que una instalación existente siga
arrancando y para no romper contratos de tests:

- **CLI y binarios:** `kabuto` (CLI unificado de gestión, `integration/bin/kabuto-cli.py`), `caparazon-wm`, `caparazon-shell-ipc`,
  `caparazon-shell-path`, `caparazon-guardian.sh`, `caparazon-update`,
  `caparazon-update-check.sh`, `caparazon-repair`.
- **Lanzador:** `scripts/caparazon-shell` (nombre de archivo y `ExecStart=`).
- **Servicio systemd:** `caparazon-shell.service`, drop-in
  `caparazon-shell.service.d/`, `scale.conf`; unidad transitoria
  `caparazon-update`.
- **Autostart:** `caparazon.desktop`, `caparazon-guardian.desktop`.
- **Rutas:** `~/.config/quickshell/caparazon`,
  `~/.config/caparazon/` (`update.conf`, `app-theme/`, `scale.env`, JSON de
  configuración, incluidos los nuevos `notifications.json`, `quick.json` y
  `quick-settings.json`), `~/.cache/caparazon/`,
  `~/.local/opt/caparazon-steamos`,
  `~/.config/plasma-workspace/env/10-caparazon-path.sh`,
  `~/.local/share/caparazon-shell` (destino por defecto de `install-curl.sh`).
- **Temas:** `accent-theme` apps/plantillas `caparazon-shell`,
  `caparazon-shell-oled`, `-perla`, `-ghost`, `-mamba-negra`; descriptores
  `templates.d/caparazon-shell*.toml`; plantillas app `caparazon-app-*`.
- **Variables de entorno:** todas las `CAPARAZON_*` existentes (`ASSUME_YES`,
  `COMPOSITOR`, `ICON_THEME`, `SKIP_DEPS`, `ALLOW_UNSUPPORTED`, `HOME`,
  `OS_RELEASE`, `SERVICE`, `STEAMOS_SYSTEM`, `STEAMOS_BOOTSTRAP`,
  `USER_BOOTSTRAP`, `QUICKSHELL_REF`, `MATUGEN_VERSION`, `BACKLIGHT_DIR`,
  `WINDOW_ACTION`, `ACTIVE`, etc.).
- **Atajo global:** ID `net.local.quickshell-2.desktop` y sección
  `[services][net.local.quickshell-2.desktop]` en `kglobalshortcutsrc`.
- **Tests:** rutas y aserciones actuales sobre `caparazon-wm`,
  `caparazon-shell.service`, `~/.config/caparazon`, `caparazon-shell-ipc`,
  plantillas `caparazon-shell*`, etc. (p. ej. `tests/test_shell_style.py`,
  `tests/test_install_compositor_agnostic.py`, `tests/test_theme_install_contract.py`,
  `tests/test_niri_binds.py`, `tests/test_shell_discovery.py`,
  `tests/test_scale_wiring.py`, `tests/test_config_panel_design.py`,
  `tests/test_positions.py`).

## 3. Plan de alias de compatibilidad (para el maestro)

Regla de oro: **añadir alias antes de retirar nada**. Durante toda la
transición deben funcionar tanto los nombres nuevos como los antiguos.

### 3.1 Comandos CLI y scripts

| Nuevo alias | Destino / comportamiento | Notas |
| --- | --- | --- |
| `kabuto-wm` | wrapper/`exec` de `caparazon-wm` o symlink en `~/.local/bin` | Instalar ambos; QML puede seguir llamando `caparazon-wm` hasta actualizar tests. El script Python puede aceptar `argv[0]` indistinto |
| `kabuto-shell` | wrapper de `scripts/caparazon-shell` | Mantener `scripts/caparazon-shell` como archivo real |
| `kabuto-shell-ipc` | wrapper de `caparazon-shell-ipc` | Idem para `kabuto-shell-path` |
| `kabuto-guardian.sh` | wrapper de `caparazon-guardian.sh` | Usar `KABUTO_SERVICE` con fallback `CAPARAZON_SERVICE`; no lanzar dos guardianes |
| `kabuto-update`, `kabuto-update-check.sh`, `kabuto-repair` | wrappers de los actuales | Mantener rutas de log/caché actuales o aceptar ambas |
| `kabuto-battery-alert` | nombre de app D-Bus opcional en avisos | Solo cosmético; no afecta notificaciones |

Implementación sugerida: envoltorios mínimos en `~/.local/bin` (y en el repo si
se desea) del tipo:

```sh
#!/bin/sh
exec "$(dirname "$0")/caparazon-wm" "$@"
```

No duplicar la lógica del CLI: un solo `caparazon-wm.py` sigue siendo la
fuente de verdad.

### 3.2 Variables de entorno

Añadir lectura con alias, **sin quitar** las antiguas. Orden recomendado:
`KABUTO_X` si está definida; si no, `CAPARAZON_X`; si no, defecto.

| Nueva | Compatibilidad |
| --- | --- |
| `KABUTO_COMPOSITOR` | fallback `CAPARAZON_COMPOSITOR` |
| `KABUTO_ASSUME_YES` | fallback `CAPARAZON_ASSUME_YES` |
| `KABUTO_ICON_THEME` | fallback `CAPARAZON_ICON_THEME`; el launcher exporta también la antigua para QML/tests |
| `KABUTO_SKIP_DEPS`, `KABUTO_ALLOW_UNSUPPORTED` | fallback `CAPARAZON_*` |
| `KABUTO_STEAMOS_SYSTEM`, `KABUTO_STEAMOS_BOOTSTRAP`, `KABUTO_USER_BOOTSTRAP` | fallback `CAPARAZON_*` |
| `KABUTO_QUICKSHELL_REF`, `KABUTO_MATUGEN_VERSION` | fallback `CAPARAZON_*` |
| `KABUTO_SERVICE`, `KABUTO_OS_RELEASE`, `KABUTO_HOME` | fallback `CAPARAZON_*`; `KABUTO_HOME` ya aceptado en `install-curl.sh` |
| `KABUTO_REPO_URL`, `KABUTO_TARBALL_URL` | novedades solo en `install-curl.sh` para apuntar a otro fork/rama |
| `KABUTO_BACKLIGHT_DIR`, `KABUTO_WINDOW_ACTION`, `KABUTO_ACTIVE` | fallback `CAPARAZON_*` en el CLI |

Conviene exportar también la variable antigua cuando el código nuevo escriba
config de niri (`CAPARAZON_ICON_THEME`), porque
`tests/test_install_compositor_agnostic.py` comprueba ese literal. Cuando los
tests se actualicen, se podrá escribir solo `KABUTO_ICON_THEME` manteniendo la
lectura de ambas.

### 3.3 Servicio systemd, autostart y actualizador

- **Fase 1 (recomendada ahora):** mantener `caparazon-shell.service` como
  unidad canónica. Cambiar solo `Description=` visible a Kabuto Shell y el
  `Name=` de `caparazon.desktop`/`caparazon-menu.desktop.in` (los nombres de
  archivo y el ID `net.local.quickshell-2` no cambian).
- **Fase 2 (opcional):** ofrecer `kabuto-shell.service` como alias de la unidad
  antigua (`Alias=` o symlink de systemd de usuario). Nunca habilitar y
  arrancar las dos a la vez: el instalador debe detectar una unidad
  `caparazon-shell.service` existente y reutilizarla/migrarla antes de crear la
  nueva.
- Al migrar de nombre de unidad:
  1. `systemctl --user disable --now caparazon-shell.service`
  2. mover/renombrar drop-ins `caparazon-shell.service.d/` →
     `kabuto-shell.service.d/` y `scale.conf`/`EnvironmentFile` con fallback.
  3. `systemctl --user daemon-reload && systemctl --user enable --now kabuto-shell.service`
  4. conservar el log/estado de la unidad antigua o crear symlink de alias.
- `caparazon-repair` y `caparazon-guardian.sh` deben buscar primero la unidad
  nueva y caer a la antigua; el actualizador debe respetar la unidad activa.
- El atajo global `net.local.quickshell-2.desktop` y su sección en
  `kglobalshortcutsrc` no se tocan (evita perder el atajo Meta existente).

### 3.4 Rutas de configuración y caché

Propuesta para una fase posterior, **no ejecutada en esta ola**:

| Ruta actual (canónica) | Ruta nueva propuesta | Estrategia |
| --- | --- | --- |
| `~/.config/caparazon/` | `~/.config/kabuto/` | Leer nueva si existe; si no, antigua. Migración explícita, nunca mover en silencio. Symlink opcional `kabuto -> caparazon` |
| `~/.config/quickshell/caparazon/` | `~/.config/quickshell/kabuto/` | El instalador detecta una copia existente y no crea una segunda shell viva; alias/symlink o migración con aviso |
| `~/.cache/caparazon/` | `~/.cache/kabuto/` | Mismo criterio; aceptar ambas al leer |
| `~/.local/opt/caparazon-steamos/` | `~/.local/opt/kabuto-steamos/` | El bootstrap puede instalar en la nueva, con fallback a la antigua y sin duplicar runtime |
| `~/.config/plasma-workspace/env/10-caparazon-path.sh` | `10-kabuto-path.sh` | Generar el nuevo; conservar/limpiar el antiguo en desinstalación |
| `~/.config/accent-theme/templates/caparazon-shell*` y `templates.d/caparazon-shell*.toml` | `kabuto-shell*` | Registrar ambos juegos o mantener el ID antiguo; los tests fijan los nombres actuales |
| `~/.local/share/caparazon-shell` (clon de `install-curl.sh`) | `~/.local/share/kabuto-shell` | Default actual intacto; `KABUTO_HOME` ya permite otro destino |

Mientras los tests sigan fijando `~/.config/caparazon` (p. ej.
`tests/test_shell_style.py`), cualquier cambio de ruta por defecto romperá la
suite: hacer primero los tests tolerantes a alias o mantener la ruta antigua
como canónica.

### 3.5 Plantillas de tema y `accent-theme`

- Mantener los nombres `caparazon-shell`, `caparazon-shell-oled`,
  `caparazon-shell-perla`, `caparazon-shell-ghost`,
  `caparazon-shell-mamba-negra` registrados en `accent-theme`: son IDs
  persistidos en `~/.config/accent-theme/templates.d/` y comprobados por
  `tests/test_theme_install_contract.py`.
- Si se quiere marca nueva, registrar además `kabuto-shell*` apuntando a las
  mismas plantillas y aceptar ambas apps al leer paletas; no borrar los
  descriptores antiguos.
- Los archivos `templates.d/caparazon-app-*.toml` y el directorio
  `~/.config/caparazon/app-theme/` se mantienen.

### 3.6 Instalador curl y URLs del fork

Estado verificado el 2026-12-23:

- Remoto `origin`: `https://github.com/leriart/kabuto-shell.git` (público;
  renombrado desde `leriart/caparazon-shell-1`, que redirige al nuevo nombre).
  `raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh`
  responde 200.
- Remoto `upstream`: `https://github.com/ezku100/caparazon-shell.git`
  (existe; su raw de `main/install-curl.sh` devolvió 404 en la comprobación,
  aunque el repo git responde).
- `leriart/kabuto-shell`: creado renombrando `leriart/caparazon-shell-1` el
  2026-12-23.

`install-curl.sh` usa por defecto el repositorio oficial
`leriart/kabuto-shell` y acepta:

```bash
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh \
  | env KABUTO_REPO_URL=https://github.com/USUARIO/kabuto-shell.git bash
```

Cambios ya aplicados en `install-curl.sh` (propiedad de esta tarea):

- Cabecera, prefijo de log `[kabuto]` y textos visibles «Kabuto Shell».
- `REPO_URL`/`TARBALL_URL` por defecto al fork actual, sobreescribibles con
  `KABUTO_REPO_URL`/`KABUTO_TARBALL_URL` (se aceptan también
  `CAPARAZON_REPO_URL`/`CAPARAZON_TARBALL_URL` como alias de entorno).
- `DEST` acepta `KABUTO_HOME` con prioridad y conserva
  `CAPARAZON_HOME` y el valor por defecto `~/.local/share/caparazon-shell`.
- La extracción del tarball ya no depende del nombre de la carpeta
  (`caparazon-shell-main/`): detecta la carpeta que contiene `install.sh` y
  `shell.qml`, así funcionará también con `kabuto-shell-main/`.
- Se conservan `tarball`, `bazzite`, `/dev/tty` y `GIT_TERMINAL_PROMPT`
  (contratos de `tests/test_distro_kde.py`).

**Acciones completadas el 2026-12-23:**

1. Commit `74a338d` publicado y repositorio renombrado en GitHub a
   `leriart/kabuto-shell`.
2. Actualizadas las URLs por defecto de `install-curl.sh`, `README.md`,
   `README.en.md`, `pyproject.toml` y documentación al nuevo nombre; la URL
   antigua de GitHub redirige automáticamente.
3. Verificado que `raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh`
   sirve el script nuevo (hash idéntico al local).
4. `install.sh` no necesita cambios para `curl | bash`: `REPO` se resuelve
   desde `BASH_SOURCE` y las rutas instaladas siguen siendo las de
   compatibilidad. Los alias CLI y el alias de servicio `kabuto-shell.service`
   ya se instalan; las variables `KABUTO_*` de la sección 3.2 quedan como
   mejora opcional futura.

### 3.7 Tests a actualizar cuando se cambie la UI visible

No se han tocado tests en esta tarea (propiedad de otros). Para el maestro:

- `tests/test_positions.py` fija `"Configs de Caparazón Shell"` (rail de
  `SecondMenu.qml`).
- `tests/test_config_panel_design.py` menciona el texto antiguo del panel.
- `tests/test_theme_install_contract.py` fija nombres `caparazon-shell*`,
  `caparazon-app-*` y rutas de plantillas.
- `tests/test_shell_style.py`, `tests/test_install_compositor_agnostic.py`,
  `tests/test_shell_discovery.py`, `tests/test_scale_wiring.py`,
  `tests/test_niri_binds.py`, `tests/test_icon_theme_session.py` y
  `tests/test_launcher_session_env.py` fijan rutas/binarios/unidad
  `caparazon-*`.
- `tests/test_calendar_google.py`, `tests/test_music_compact.py`,
  `tests/test_shell_discovery.py` mencionan «Caparazón» en docstrings/textos.

## 4. Registro de cambios de esta tarea (Fase 0)

Archivos creados:

- `assets/kabuto-logo.svg` — logo original para README y documentación:
  sello cuadrado redondeado de tinta oscura (`#111318`) con aro sutil y el
  kanji 兜 (kabuto, casco samurái) en blanco puro (`#ffffff`) como path
  vectorial, derivado de Noto Serif CJK JP Black (SIL OFL 1.1).
- `NOTICE` — atribución del fork y del asset OFL.
- `FORK.md` — resumen legal y de procedencia del fork.
- `docs/kabuto-branding.md` — este documento.

Archivos modificados (solo propiedad de esta tarea):

- `README.md`, `README.en.md` — reescritura con marca Kabuto Shell, sección
  prominente de inspiraciones/créditos, curl de instalación funcional y
  documentación completa conservando las capturas existentes.
- `DESIGN.md` — título y referencias visibles a Kabuto Shell; identificadores
  técnicos intactos.
- `pyproject.toml` — `name = "kabuto-shell"`, descripción del fork y URLs
  (`Homepage`/`Source` al fork actual, `Upstream` a Caparazón Shell).
- `install-curl.sh` — textos de marca, prefijo `[kabuto]`, defaults al fork
  actual, variables `KABUTO_*` y extracción de tarball independiente del nombre
  de carpeta.
- `LICENSE` — **sin cambios** (texto GPL-3.0 íntegro; la atribución del fork va
  en `NOTICE` y `FORK.md`).

Pendiente (fuera de esta propiedad):

- UI visible QML/`.desktop`/systemd/ayudas de `install.sh`/scripts y tests
  asociados.
- `uv.lock` (regenerar por cambio de `name` en `pyproject.toml`).
- Alias `kabuto-wm`, `kabuto-shell`, `kabuto-shell-ipc`,
  `kabuto-shell-path`, `KABUTO_*` y, si se decide, migración de servicio/rutas.
- URL definitiva pública del repo Kabuto Shell y push del `install-curl.sh`
  actualizado.

## 5. Verificación de la Fase 0

Comprobaciones ejecutadas en sandbox (sin tocar servicios del host):

- Enlaces relativos, imágenes, anclas internas y ficheros referenciados de
  `README.md`, `README.en.md`, `DESIGN.md`, `FORK.md`, `NOTICE` y este
  documento: OK (incluidas todas las capturas de `docs/screenshots/`).
- `pyproject.toml` parseable con `tomllib`; `assets/kabuto-logo.svg` XML/SVG
  válido y renderizado con `rsvg-convert`.
- `install-curl.sh`: `bash -n` OK; probado extremo a extremo con repo local
  simulado (rama git) y con tarball simulado sin `git` en el `PATH`,
  verificando `KABUTO_REPO_URL`, `KABUTO_TARBALL_URL` y `KABUTO_HOME`, la
  extracción con carpeta `kabuto-shell-main/` y la conservación de los textos
  que exige `tests/test_distro_kde.py`.
- `tests/test_distro_kde.py`, `tests/test_positions.py` y
  `tests/test_shell_style.py`: OK.
- URLs públicas comprobadas: raw de `install-curl.sh` y tarball del fork
  `leriart/kabuto-shell` responden 200; `ezku100/caparazon-shell` existe
  como upstream; `matugen` enlaza a `InioX/matugen` (el enlace antiguo
  `WillPower3309/matugen` devolvía 404).
- Las URLs de ejemplo con `USUARIO`/`USER` en README son marcadores
  intencionales para `KABUTO_REPO_URL`/`KABUTO_TARBALL_URL`; no son enlaces
  clicables y se explican junto al comando curl.

## 6. Fase 1 aplicada por el maestro (2026-12-23)

- **UI y metadatos visibles:** `Configs de Kabuto Shell`, notificación de
  batería `Kabuto`, user-agent de letras `Kabuto (quickshell)`, `Name=` de
  autostart/atajo, `Description=` del servicio y comentarios del instalador.
- **Alias CLI instalados por `install.sh` en `~/.local/bin`:** `kabuto-wm`,
  `kabuto-shell` (wrapper del lanzador), `kabuto-shell-ipc`,
  `kabuto-shell-path`, `kabuto-guardian.sh`, `kabuto-update`,
  `kabuto-update-check.sh`. Son symlinks/wrappers; los archivos canónicos
  `caparazon-*` siguen siendo la única implementación.
- **Servicio:** sigue siendo `caparazon-shell.service` (con todos sus
  drop-ins `scale.conf`, `20-kvantum.conf`, etc.); se crea el alias systemd
  `~/.config/systemd/user/kabuto-shell.service` → `caparazon-shell.service`
  y `Alias=kabuto-shell.service` en la plantilla. No se habilitan dos
  procesos.
- **Rutas de configuración/caché:** sin cambios (`~/.config/caparazon`,
  `~/.cache/caparazon`, `~/.config/quickshell/caparazon`) para conservar
  datos y servicios del host.
- **Plantillas accent-theme:** se conservan los IDs `caparazon-shell*` y se
  añadieron los descriptores Kvantum dinámicos `caparazon-kvantum-config` y
  `caparazon-kvantum-svg`.
- **`uv.lock`:** actualizado a `name = "kabuto-shell"`.
- **Logo:** `assets/kabuto-logo.svg` rediseñado como sello de tinta oscura con
  el kanji 兜 en blanco puro, centrado y legible sobre fondos claros y oscuros;
  el glifo va vectorizado en un `<path>` (sin `<text>` ni fuentes externas).
- **Pendiente:** publicar el commit con `install-curl.sh` actualizado en el
  remoto público del fork; migración de rutas/servicio a nombres `kabuto-*`
  queda como fase futura opcional.

