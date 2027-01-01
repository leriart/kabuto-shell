<div align="center">

<img src="assets/kabuto-logo.svg" alt="Logo de Kabuto Shell: sello de tinta oscura con el kanji 兜 en blanco" width="132">

# Kabuto Shell

**Una shell de escritorio QML, ligera y Material 3, para KDE Plasma 6 sobre Wayland**

[![Licencia GPL-3.0](https://img.shields.io/badge/licencia-GPL--3.0-e94221?style=flat-square)](LICENSE)
[![KDE Plasma 6](https://img.shields.io/badge/KDE-Plasma%206-1d99f3?style=flat-square)](https://kde.org)
[![Wayland nativo](https://img.shields.io/badge/Wayland-nativo-16a34a?style=flat-square)](https://wayland.freedesktop.org)
[![QML y Qt 6](https://img.shields.io/badge/QML-Qt%206-41cd52?style=flat-square)](https://www.qt.io)
[![Backend Go](https://img.shields.io/badge/backend-Go-00ADD8?style=flat-square)](backend)
[![Motor Quickshell](https://img.shields.io/badge/motor-Quickshell-ff7a45?style=flat-square)](https://github.com/quickshell-mirror/quickshell)

[English](README.md) · [**Español**](README.es.md)

[Filosofía](#filosofía-kabuto) · [Características](#características) · [Galería](#galería) · [Perfiles](#perfiles-visuales) · [Instalación](#instalación) · [Configuración](#configuración) · [CLI](#atajos-y-cli) · [Créditos](#licencia-y-créditos)

</div>

---

**Kabuto Shell** añade una capa de interfaz moderna sobre **KDE Plasma 6 Wayland** sin sustituir a Plasma: KWin y los servicios de KDE siguen siendo el motor del escritorio. Kabuto aporta una barra flotante, un dock inteligente, menús propios, notificaciones, fondos animados, visualizador de audio y un tema global de KDE sincronizado con la paleta activa.

> Casi todo se configura desde **Configs de Kabuto Shell** y **Configs rápidas**. La configuración vive en `~/.config/kabuto/` y la caché en `~/.cache/kabuto/`; la procedencia legal y los créditos están en [`FORK.md`](FORK.md), [`NOTICE`](NOTICE) y al final de este documento.

## Filosofía Kabuto

Kabuto Shell no es un tema ni una copia: es un **shell de escritorio propio para KDE Plasma 6** con identidad de laca, tinta y sello 兜. Su manifiesto completo está en [`PHILOSOPHY.es.md`](PHILOSOPHY.es.md) (y en inglés en [`PHILOSOPHY.md`](PHILOSOPHY.md)).

- **KDE nativo**: KWin, KConfig, PowerDevil, KScreen y KGlobalAccel siguen siendo el motor; Kabuto ordena y viste el escritorio sin sustituirlo.
- **Laca y sello**: Material 3 tonal y opaco, kanji 兜 como marca, iconos lineales-kanji y una pantalla de sesión radial propia.
- **Calma operativa**: jerarquía por tono, espacio y tipografía; movimiento sólo cuando explica un cambio.
- **Herramientas transparentes**: backend Go mínimo, archivos JSON legibles y escrituras atómicas.
- **Presupuesto de recursos**: carga perezosa, visualizadores que duermen en silencio y Modo Gaming que apaga lo prescindible.
- **Taller de apariencia**: 44 perfiles, overrides y rices `rice-*` editables desde la propia shell.
- **Teclado, ratón y tacto**: foco visible, navegación completa y modo handheld que reorganiza la interfaz de verdad.

## Características

| | |
| --- | --- |
| **Barra y dock** | Barra configurable con escritorios, ventana activa (y selector de ventanas abiertas), multimedia, sistema, clima opcional, red, volumen, batería y bandeja; notificaciones activas en cola junto al reloj. Dock con apps ancladas, auto-ocultado, modo anclado, tamaño ajustable, menú contextual (anclar, mover, nueva ventana y cerrar app) y recoloreado de iconos por proyección OKLab con estilos Auto, Proyección, Duotono, Monocromo, Brillo y Original. Esquina activa opcional para el lanzador. |
| **Menús y sesión** | Menú central con buscador (atajos de edición tipo Readline) y acciones del sistema (prefijo `:`: capturas, luz nocturna, color, bloqueo; `@` ventanas abiertas para enfocarlas), emojis con categorías y recientes, portapapeles con entradas fijables, lanzador, galería de fondos con favoritas, aleatorio, fondos online y clic derecho, calendario con eventos locales y recordatorios, categoría Audio con mezclador de aplicaciones, música, monitor del sistema, Configs, Pomodoro de enfoque persistente en Configs rápidas y **sello radial de sesión** con el kanji 兜 para bloquear, suspender, reiniciar, cerrar sesión o apagar. OSD breve propio para acciones de la shell (No molestar, despierto, luz nocturna, grabación, radios, juego). |
| **Apariencia** | **Forma**, **Estilo visual**, **Editor**, **Paleta** y **Efectos**: 44 perfiles visuales (incluidos ReCore, ReCore Paper, Nothing, Waybar, Tablero, Breeze, Cómic, Neón sobre cristal, Vidrio Mamba, Tinta Mamba, Cristal Anime, Mamba Anime, Pixel 8 Bits, Pixel Mamba, Tinta Acuarela, Acuarela Mamba, Terminal CRT, Textura con imagen/GIF/vídeo/enlace editable y ocho lenguajes originales de anime, videojuegos y arte), rices `rice-*`, edición directa de cualquier tema con override persistente y restablecimiento a fábrica. Los perfiles pueden usar su paleta propia, la paleta activa o la extraída del fondo de pantalla; el CRT y los filtros de pantalla ICC de KWin/KScreen son opcionales. |
| **Iconos y tipografía** | Familia propia de iconos SVG lineales inspirados en trazos de kanji, siempre teñidos desde el tema, más un set pixel 16×16 para ReCore/ReCore Paper; tipografías y sombras configurables por perfil. |
| **Música y visualizador** | Panel con vinilo o cassette compacto, carátula, letra sincronizada y controles MPRIS. Visualizador de fondo con 29 estilos (incluidos Rayos, los ambientales Oleaje, LED, Aurora, Brasas y Destellos y los GPU de cristal, lluvia digital, osciloscopio, lava y retrowave), colocación, color, forma, campo aura y paleta del fondo. |
| **Fondos** | Motor QML de fondos fijos, GIF y vídeo con transiciones solapadas, encaje configurable (rellenar, ajustar, estirar, mosaico o centrar), copia ligera H.264 cacheada para vídeo y GIF (ancho y fps máximos, sin ampliar), favoritos, rotación automática —también restringida a favoritas— pausada en pantalla completa, fondos online de Wallhaven y MotionBGs desde el lanzador y el panel, extracción de paleta y sincronización con el fondo de KDE. El fondo puede alimentar la paleta del tema, del visualizador y del ambiente de Música. Incluye soporte para el **Steam Workshop de Wallpaper Engine (431960)**: vídeos WE nativos con caché ligera y escenas/web con vista previa o motor KDE opcional (`linux-wallpaperengine-kde` en `~/.local/opt`). |
| **Modo touch/handheld** | UI táctil con notch lateral deslizable (izquierda o derecha) que sólo aparece donde hay ventana activa: vista general de KDE, minimizar, maximizar/restaurar, fijar en todos los escritorios y cerrar. Incluye formas de notch, menús ampliados, teclado virtual y mosaico automático dwindle. |
| **KDE y SteamOS** | Búsqueda de archivos con Baloo, KRunner, Vista general y actividades de KDE desde lanzador y Configs rápidas; Modo Gaming automático en pantalla completa y manual (No molestar + perfil de rendimiento restaurando lo previo); cambio a Modo juego de SteamOS cuando está disponible. WiFi manual/olvidar/desconectar y Bluetooth con conectar/desconectar/olvidar. Tema global de KDE `Kabuto` con variantes clara y Perla, decoración redondeada, splash propio, tema de sonido `ReCore` y sincronización con la paleta y el fondo. |
| **Batería y energía** | Indicador de batería basado en `UPower`, avisos configurables de batería baja/crítica y perfiles de energía. |
| **CLI y backend** | `kabuto` y `kabuto-wm` para estado, diagnóstico, fondos, estilo, paneles, atajos IPC y mantenimiento; backend mínimo en Go que delega en KWin, KConfig, PowerDevil, KScreen y KGlobalAccel. |

## Galería

<div align="center">
  <a href="docs/screenshots/01-escritorio.png"><img src="docs/screenshots/01-escritorio.png" alt="Escritorio de Kabuto Shell con barra flotante, dock y visualizador de fondo" width="100%"></a>
  <br><sub><strong>Escritorio</strong> · barra flotante, dock y visualizador de fondo</sub>
</div>

<div align="center">
  <a href="docs/screenshots/02-menu-central.png"><img src="docs/screenshots/02-menu-central.png" alt="Menú central de aplicaciones con buscador y categorías" width="32%"></a>
  <a href="docs/screenshots/03-escritorio-visualizador.png"><img src="docs/screenshots/03-escritorio-visualizador.png" alt="Escritorio con visualizador de audio de fondo" width="32%"></a>
  <a href="docs/screenshots/04-ajustes-rapidos.png"><img src="docs/screenshots/04-ajustes-rapidos.png" alt="Panel de Configs rápidas" width="32%"></a>
  <br><sub>Menú central · Visualizador de fondo · Configs rápidas</sub>
</div>

<div align="center">
  <a href="docs/screenshots/05-calendario.png"><img src="docs/screenshots/05-calendario.png" alt="Panel de calendario" width="32%"></a>
  <a href="docs/screenshots/06-musica.png"><img src="docs/screenshots/06-musica.png" alt="Panel de música" width="32%"></a>
  <a href="docs/screenshots/07-configs.png"><img src="docs/screenshots/07-configs.png" alt="Panel de configuración de barra y dock de Kabuto Shell" width="32%"></a>
  <br><sub>Calendario · Música · Configs de Kabuto Shell</sub>
</div>

## Perfiles visuales

En **Configs de Kabuto Shell → Apariencia → Estilo visual** hay 44 apariencias integradas con vista previa real. Cada una cambia superficies, forma, tipografía, sombras y disposición de barra/dock; cualquier perfil se puede editar directamente (se guarda como override) o duplicar como rice `rice-*`. La tarjeta **Textura de la apariencia** permite elegir una imagen, GIF animado, vídeo local o enlace directo `http(s)` y su opacidad para el perfil **Textura** y sus rices.

| Familia | Perfiles |
| --- | --- |
| **Base** | **Kabuto** (Material 3 opaco, barra Labio) |
| **Clásicos** | Dotsquared, Frutiger Aero, Frutiger Aqua, GNOME, Liquid Glass, Manga, Retro |
| **Lenguajes de forma** | Lithic, Material, Adwaita, Fluent |
| **Originales** | Neón, Aurora, Nord, Tokyo Night, Gruvbox, Brutalista |
| **ReCore** | ReCore (terminal oscuro) y ReCore Paper (papel cálido) |
| **Shells** | Nothing (inspirado en Nothing Phone/OS), Waybar, Tablero (widgets) y Breeze (KDE Plasma) |
| **Textura** | Textura (imagen, GIF, vídeo o enlace directo propio bajo el velo tonal del tema) |
| **Lenguajes shader** | Cómic, Tinta Acuarela, Pixel 8 Bits, Pixel Mamba, Acuarela Mamba, Terminal CRT, Neón sobre cristal, Vidrio Mamba, Cristal Anime, Mamba Anime, Marea Ukiyo, Musgo Umbrío, Yume Pastel, Tetsu-Oni, Duelo Arcade, HUD Orbital, Nácar lunar y Cauce de luz |

La paleta del estilo se elige entre **Propia** (colores del perfil), **Activa** (la paleta de Apariencia) o **Fondo** (extraída del wallpaper). El editor permite tocar colores M3 y roles extra, las 13 superficies, bordes, sombras, tipografía, iconos lineales o pixel, barra, dock y medios del héroe.

## Instalación

### Instalación rápida con curl

```sh
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash
```

El script descarga o actualiza Kabuto Shell en `~/.local/share/kabuto-shell` y ejecuta el instalador. Detecta tu distribución y usa su gestor de paquetes: Debian/Ubuntu y derivadas, Arch y derivadas, Fedora y derivadas, openSUSE, Gentoo, Void, Alpine, SteamOS, Bazzite y NixOS. Si no hay `git`, descarga el tarball; si la sesión no tiene `bash` (por ejemplo Alpine), se puede ejecutar con `sh`. En sistemas inmutables (SteamOS, Bazzite, NixOS) no toca la raíz del sistema y deja el runtime en el espacio de usuario.

Cada ejecución deja la copia al día antes de instalar: en una copia git hace `pull --ff-only` (o `fetch` + `reset` limpio si la rama cambió o divergió) y **se detiene con error** si hay cambios locales sin commit en vez de seguir con código viejo (`KABUTO_FORCE_CLONE=1` la reemplaza por una limpia); una copia instalada desde tarball se marca y se refresca sola. Cuando Kani está activado (`KABUTO_RUNTIME=kani`), el instalador además reemplaza su runtime cuando la versión fijada por Kabuto cambia (por ejemplo al subir a 0.1.29 con las máscaras táctiles reaplicadas a cualquier escala), así que una actualización no deja binarios viejos.

Instalación no interactiva:

```sh
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash -s -- -y
```

En Plasma 6.7/SteamOS donde `plasmanotify` no está disponible, el instalador enruta el portal de notificaciones de apps Flatpak al backend GTK en `~/.config/xdg-desktop-portal/portals.conf` (sin tocar archivos del sistema); reinicia la sesión para aplicarlo.

Se puede cambiar el destino, el repositorio o la rama con `KABUTO_HOME`, `KABUTO_REPO_URL`, `KABUTO_BRANCH` y `KABUTO_TARBALL_URL`. En SteamOS, `KABUTO_STEAMOS_SYSTEM=1` autoriza el uso de `pacman` del sistema (no recomendado, se pierde al actualizar).

### Desde el código fuente

```sh
git clone https://github.com/leriart/kabuto-shell.git
cd kabuto-shell
./install.sh
```

El instalador prepara el runtime en el espacio de usuario (`~/.local`, `~/.config/kabuto`, `~/.cache/kabuto`) y de momento usa el motor **quickshell** C++ del sistema por defecto. Kani queda disponible como opt-in con `KABUTO_RUNTIME=kani`, instalado en `~/.local/opt/kabuto-kani/` y verificado con SHA-256. Para reinstalar sin preguntas usa `./install.sh -y`. Al terminar, reinicia la sesión o recarga el servicio:

```sh
systemctl --user restart kabuto-shell.service
```

### Opciones del instalador

| Opción | Uso |
| --- | --- |
| `./install.sh` · `./install.sh -y` | Instala; `-y` (o `KABUTO_ASSUME_YES=1`) no pregunta nada. |
| `KABUTO_SKIP_DEPS=1` | Omite la instalación de dependencias. |
| `KABUTO_STEAMOS_BOOTSTRAP=0` · `KABUTO_USER_BOOTSTRAP=0` | Salta el bootstrap de usuario en sistemas inmutables. |
| `./install.sh desinstalar` | Retira lo instalado por el script. |
| `KABUTO_RUNTIME=kani` | Activa Kani (proyecto aparte en [github.com/leriart/kani](https://github.com/leriart/kani), consumido por release), instalado solo en `<prefijo>/opt/kabuto-kani/` y borrado al desinstalar. De momento el runtime por defecto es **quickshell** C++ del sistema; ver `runtime/README.md`. `KABUTO_RUNTIME_BIN` fuerza la ruta del ejecutable; `KABUTO_KANI_TARBALL`/`KABUTO_KANI_SHA256` eligen y verifican el bundle local; `KABUTO_KANI_URL` sobreescribe la URL del release; `KABUTO_QSRS_VERSION` fija la versión esperada. |

Para compilar el bundle de Kani en espacio de usuario (sin `sudo`) y medir su consumo:

```sh
scripts/build-kani.sh            # bundle + sha256 en dist/ (requiere QT_DIR o el toolchain de usuario)
scripts/bench-kani.sh --service kabuto-shell.service --seconds 8
```

### Requisitos

- **KDE Plasma 6 sobre Wayland**. No es compatible con Plasma 5 ni X11.
- Qt 6, KDE Frameworks y el runtime QML de la shell (el instalador comprueba y prepara lo necesario en el prefijo de usuario).
- **Go** para compilar el backend mínimo de Kabuto Shell durante la instalación (el instalador lo prepara también en espacio de usuario en sistemas inmutables).
- Para fondos animados y miniaturas: `ffmpeg`.
- Opcional: `ddcutil` para el brillo de monitores externos por DDC/CI (el brillo interno por sysfs no lo necesita).

### Compatibilidad por distribución

Kabuto necesita **KDE Plasma 6 Wayland** y **Qt 6.6 o superior**. El instalador detecta la familia, añade repositorios solo si son compatibles con tu versión y, cuando no hay paquete, compila el runtime en `~/.local` en sistemas mutables.

| Distribución | Cómo consigue el runtime de la shell y `matugen` |
| --- | --- |
| **Ubuntu 26.04/26.10**, **Linux Mint 23** (base Ubuntu 26) | PPA de Dux Labs añadido automáticamente usando `UBUNTU_CODENAME` (funciona también en derivadas con otro `VERSION_CODENAME`). |
| **Debian 14 (forky)** y **sid** | Runtime oficial de Debian y `matugen` desde el OBS de Dux Labs (Qt 6.11). |
| **Debian 13 (trixie)** | El OBS actual necesita Qt 6.11 y no se añade a Qt 6.8; el instalador instala las cabeceras de compilación y compila el runtime en `~/.local` con el Qt del sistema, y descarga `matugen` oficial. |
| **Ubuntu 24.04 / Linux Mint 22** | Traen Qt 6.4, anterior al mínimo 6.6 del runtime: el instalador lo detecta, avisa y no rompe el sistema. Usa Ubuntu 26/Mint 23, un contenedor con Qt 6.6+ o instala el runtime aparte. |
| **Arch, CachyOS, EndeavourOS, Manjaro** | Paquetes oficiales `quickshell` y `matugen` de Arch (`qt6-declarative` y `qt6-multimedia` para QML). |
| **Fedora 44/45**, **Nobara**, **Ultramarine** | Paquetes oficiales `quickshell` y `matugen`; en Fedora anteriores se usa el COPR de la shell y el tarball de `matugen`. |
| **Void Linux** | Paquetes oficiales `quickshell` y `matugen`. |
| **openSUSE Tumbleweed/Leap**, **Alpine**, **Gentoo** | Sin paquete oficial: el bootstrap instala las dependencias de compilación y compila en `~/.local` (en Gentoo también puede usarse el overlay GURU). En openSUSE las importaciones QML se instalan con `qt6-declarative-imports` y `qt6-multimedia-imports`. |
| **SteamOS** | Extrae el runtime de los paquetes de SteamOS en `~/.local` sin tocar `/usr` ni desactivar `steamos-readonly`. |
| **Bazzite / Fedora Atomic** | Raíz inmutable: todo el runtime va a espacio de usuario; si la imagen no trae el runtime, el bootstrap avisa de lo que falte o puedes usar un contenedor con Qt 6.6+. |
| **NixOS** | Instala `quickshell`, `matugen` y `go` en el perfil de usuario con `nix profile`/`nix-env` (o añádelos a `home-manager`). |

## Configuración

Casi todo se ajusta desde **Configs de Kabuto Shell** (menú secundario, icono 猫) y **Configs rápidas**. La configuración vive en `~/.config/kabuto/` en archivos JSON legibles y la caché en `~/.cache/kabuto/`.

Para no saturar los paneles, **Configs de Kabuto Shell** se divide en cuatro pestañas (**Apariencia**, **Interfaz**, **Música** y **Sistema**), **Fondos** en **Galería**, **Ajustes** y **Online**, y **Barra y dock** en **Barra** y **Dock**.

| Sección | Qué ajusta |
| --- | --- |
| **Apariencia → Forma** | Geometría de barra, dock y notch, esquinas, cuñas de pantalla, opacidad del fondo (40–100 %) y filo de énfasis global (grosor y color opcional, desactivado en perfiles con shader). |
| **Apariencia → Estilo visual** | 44 perfiles visuales con buscador y filtros; las tarjetas con shaders de máscara se marcan como **Alto consumo**; textura multimedia de la apariencia Textura (ruta o URL de imagen, GIF o vídeo y opacidad), paleta del estilo (Propia, Activa o Fondo), iconos del shell (Automático, Lineales o Pixel) y edición/duplicado de perfiles. |
| **Apariencia → Editor** | Identidad, colores M3 y roles extra, fuentes de paleta, superficies, forma, sombras, tipografía, barra, dock y medios por perfil o rice; guardado automático y restablecimiento por campo. |
| **Apariencia → Paleta** | Paletas Material 3 (`material`, `oled`, `perla`, `ghost`, `mamba-negra`), modo automático por hora y fuente de la paleta del estilo. |
| **Apariencia → Efectos** | CRT opcional por perfil/rice y filtros de pantalla por perfil ICC de KWin/KScreen (luz cálida, cuidado ocular, frío, gris, inversión, sepia, contraste, HDR, cromático, vívido, noir, ámbar, matriz y personalizado). |
| **Barra y dock** | Módulos y colocación de la barra (incluido Clima), modo de aparición (oculto, anclado o auto-ocultado), dock, apps ancladas, recoloreado de iconos y esquina activa del lanzador. |
| **Modo touch / handheld** | Activa la UI táctil, elige el lado del notch y el mosaico automático (`kabuto-wm handheld --set enabled=true side=right tiling=true`). En modo touch el teclado virtual de KWin aparece al tocar un campo de texto y se oculta al tocar fuera. |
| **Visualizador de audio** | Tarjeta propia a ancho completo con los 29 estilos (incluidos Rayos, los ambientales Oleaje, LED, Aurora, Brasas y Destellos y los GPU de cristal, lluvia digital, osciloscopio, lava y retrowave), densidad/velocidad, colocación por pantalla, color, forma, reproducción, campo aura y paleta del fondo. |
| **Shell** | Sonidos de eventos con el tema activo de KDE (por defecto `ReCore`), estado de actualizaciones y diagnóstico. |
| **Fondos** | Galería, fondos online de Wallhaven y MotionBGs, esquema de color, transición, encaje de la imagen, zoom lento, copia ligera de vídeo/GIF (ancho y fps máximos), rotación automática (con opción de solo favoritas), pausa en pantalla completa y extracción de paleta. |
| **Batería** | Umbrales de aviso de batería baja/crítica y estado de carga desde `UPower`. |

Los cambios de estilo, paleta y fondo se sincronizan con el **tema global de KDE**, su **paleta** y el **splash** de arranque.

## Atajos y CLI

Atajo global por defecto: **Meta** abre el menú central mediante `kabuto-shell-ipc` (entrada `net.local.kabuto-menu.desktop`). Los atajos pueden modificarse en **Configuración del sistema → Teclado → Atajos**.

### Prefijos del buscador central

| Prefijo | Qué hace |
| --- | --- |
| `<` | Busca emojis y recientes |
| `=` | Calculadora rápida |
| `>` | Portapapeles con entradas fijadas |
| `/` | Archivos y carpetas del sistema |
| `:` | Acciones del sistema (capturas, luz nocturna, color, KRunner, Vista general, actividades…) |
| `@` | Ventanas abiertas para enfocarlas o restaurarlas |

### Comandos habituales

```sh
kabuto status                     # estado general
kabuto doctor                     # diagnóstico
kabuto wallpaper list             # fondos disponibles
kabuto wallpaper set <archivo>    # cambiar fondo
kabuto style source wallpaper     # paleta desde el fondo
kabuto style profile nothing      # aplicar un perfil visual
kabuto-wm windows                 # ventanas públicas
kabuto-shell-ipc menu toggle      # abrir/cerrar el menú central
kabuto-shell-ipc menu2 open configs
kabuto handheld status            # estado del modo touch/handheld y mosaico
kabuto handheld on                # activar/desactivar la UI touch
kabuto handheld side left         # notch a la izquierda o derecha
kabuto handheld tiling off        # desactivar el mosaico automático
kabuto-wm steamos status          # sesión SteamOS (game-mode/desktop-mode)
kabuto-wm activities status       # actividades de KDE (next/prev/set <id>)
kabuto-wm krunner toggle          # abrir o cerrar KRunner
```

Más comandos con `kabuto --help` y `kabuto-wm --help`.

## Notas de integración

- **Solo KDE Plasma 6 Wayland**: Kabuto no reemplaza a KWin ni a los servicios de Plasma; si cambias de escritorio o de compositor, la shell no está pensada para ese entorno.
- **Sistemas inmutables**: en SteamOS, Bazzite y NixOS todo el runtime vive en `~/.local`; no se usa `sudo` ni se modifica `/usr`. En SteamOS se mantiene `steamos-readonly` intacto.
- **Notificaciones Flatpak**: si el backend `plasmanotify` no existe en tu Plasma, el instalador prepara el portal GTK de usuario; basta reiniciar la sesión o `xdg-desktop-portal`.
- **Filtros de pantalla**: los perfiles ICC se generan y aplican por salida con KScreen/KWin; al desactivar un filtro se restauran los perfiles originales de cada monitor.
- **Actualizaciones**: `kabuto` y la tarjeta de Configs muestran si hay cambios pendientes y avisan si el repositorio tiene cambios locales sin confirmar.

## Estructura del repositorio

```text
.
├── shell.qml                 # entrada de la shell
├── modules/                  # barra, dock, menús, música, fondos, notificaciones, iconos
├── theme/                    # tokens Material 3, perfiles y estado de tema
├── components/               # superficies, controles, shaders y widgets reutilizables
├── assets/                   # iconos SVG, fuentes y logo
├── backend/                  # backend mínimo en Go (CLI, fondos, tema, servicios)
├── integration/              # tema KDE, tema de apps y recursos del sistema
├── runtime/                  # contrato de integración del motor Kani
├── scripts/                  # lanzador, build del backend, build de Kani y diagnóstico
├── tests/                    # suite pytest y harnesss de lógica
├── docs/screenshots/         # capturas de la shell
└── docs/social-preview.png   # vista previa social de GitHub (1280×640)
```

La shell no habla directamente con D-Bus ni con KWin: el backend Go delega en KWin, KConfig, PowerDevil, KScreen, KGlobalAccel y el resto de servicios de KDE. El QML consume `kabuto-wm`, `kabuto` o los servicios QML de la shell. De momento el runtime por defecto es **quickshell** C++ del sistema; `KABUTO_RUNTIME=kani` activa Kani.

## Documentación

| Documento | Contenido |
| --- | --- |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Reglas del proyecto, contratos visuales, arquitectura, instalador y guía de contribución (en inglés). |
| [`DESIGN.md`](DESIGN.md) | Sistema visual, tokens, componentes y layout (resumen en inglés; diseño completo en [`docs/es/DESIGN.md`](docs/es/DESIGN.md)). |
| [`PHILOSOPHY.es.md`](PHILOSOPHY.es.md) | Identidad, principios y rumbo propio de Kabuto Shell (también en [`PHILOSOPHY.md`](PHILOSOPHY.md)). |
| [`runtime/README.md`](runtime/README.md) | Selección del runtime Kani, bootstrap, compilación del bundle y medición de consumo. |
| [`integration/kde/README.md`](integration/kde/README.md) | Estructura e instalación del tema global de KDE. |
| [`FORK.md`](FORK.md) · [`NOTICE`](NOTICE) | Procedencia legal y créditos del proyecto. |
| [`README.md`](README.md) | Versión en inglés de este documento. |

## Desarrollo y pruebas

```sh
python3 -m pytest -q
cd backend && go test ./...
```

La suite no levanta la shell real ni toca la configuración del usuario: los módulos QML/JS se validan con pytest y harnesss de node, y el backend con las pruebas de Go.

## Licencia y créditos

**GPL-3.0**. Ver [`LICENSE`](LICENSE) y [`NOTICE`](NOTICE). Kabuto Shell nació como fork de [Caparazón Shell](https://github.com/ezku100/caparazon-shell) (GPL-3.0), cuya autoría y código original se reconocen y atribuyen; su identidad, arquitectura y evolución actual son propias (ver [`PHILOSOPHY.es.md`](PHILOSOPHY.es.md)) y se distribuye sin garantías. Los temas globales de KDE se construyen a partir de recursos de **Colloid KDE** (GPL-3.0, incluidos en `integration/kde/upstream/colloid/`). La fuente Great Vibes es SIL OFL 1.1 (`assets/fonts/OFL.txt`); Pixel Operator es CC0 1.0 (`assets/fonts/LICENSE-PixelOperator.txt`); el RECORD Signal Pack es CC0 1.0 (`assets/sounds/recore/LICENSE.txt`); el subconjunto de iconos pixel de ReCord está bajo Apache-2.0 (`assets/icons/pixel/LICENSE-ReCord-Apache-2.0.txt`) y los iconos pixel originales nuevos son GPL-3.0. No se copian iconos Solar/Lucide ni marcas de terceros. La vista previa social (`docs/social-preview.svg` y `docs/social-preview.png`) es original de Kabuto Shell y usa el logo propio, la tipografía Pixel Operator (CC0) y una captura a color del proyecto.

Agradecimientos e inspiraciones: **Ambxst** (Axenide, AGPL-3.0), **Ryoku** (Ryoku-dev, GPL-3.0), **Brain_Shell** (AGPL-3.0, idea de filtros de pantalla reimplementada sin copia de código), **Quickshell** (LGPL-3.0), **accent-theme**, **Tela Circle**, **Papirus** y **KDE Plasma/KWin**. El motor **Kani** es un proyecto independiente del mismo autor, consumido por release y licenciado bajo AGPL-3.0. Las marcas citadas pertenecen a sus autores y este fork no está afiliado a ellos.
