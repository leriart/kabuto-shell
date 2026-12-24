<p align="center">
  <img src="assets/kabuto-logo.svg" alt="Logo de Kabuto Shell: sello de tinta oscura con el kanji 兜 (casco samurái) en blanco" width="150">
</p>

<h1 align="center">Kabuto Shell</h1>

<p align="center">
  <strong>Shell de escritorio Quickshell para KDE Plasma 6 · Wayland y niri (Alpha)</strong><br>
  Fork de <a href="https://github.com/ezku100/caparazon-shell">Caparazón Shell</a> · Pensado para SteamOS, ROG Ally y escritorios KDE · GPL-3.0
</p>

<p align="center">
  <a href="LICENSE"><img alt="Licencia GPL-3.0" src="https://img.shields.io/badge/licencia-GPL--3.0-blue?style=for-the-badge"></a>
  <img alt="KDE Plasma 6 · Wayland" src="https://img.shields.io/badge/KDE_Plasma_6-Wayland-1d99f3?style=for-the-badge">
  <img alt="Quickshell 0.3+" src="https://img.shields.io/badge/Quickshell-0.3%2B-41cd52?style=for-the-badge">
  <img alt="niri Alpha" src="https://img.shields.io/badge/niri-Alpha-orange?style=for-the-badge">
  <img alt="SteamOS y ROG Ally" src="https://img.shields.io/badge/SteamOS-ROG_Ally-1a9fff?style=for-the-badge">
  <img alt="Fork de Caparazón Shell" src="https://img.shields.io/badge/fork-Caparaz%C3%B3n_Shell-ff2e8a?style=for-the-badge">
</p>

<p align="center">
  <strong>Español</strong> · <a href="README.en.md">English</a> · <a href="docs/kabuto-branding.md">Rebranding y alias</a> · <a href="FORK.md">Fork y procedencia</a>
</p>

---

<p align="center">
  <em>Un escritorio moderno y coherente sobre KDE Plasma 6 (o niri), sin configurar widget a widget.</em>
</p>

## Navegación

- [¿Qué es Kabuto Shell?](#qué-es-kabuto-shell) · [Galería de capturas](#galería-de-capturas) · [Instalación rápida](#instalación-rápida)
- [Características](#características) · [Compatibilidad](#compatibilidad) · [Requisitos y dependencias](#requisitos-y-dependencias)
- [Instalación detallada](#instalación-detallada) · [Configuración](#configuración) · [Atajos y control](#atajos-y-control)
- [Kabuto Shell para Niri (Alpha)](#kabuto-shell-para-niri-alpha) · [Actualización y solución de problemas](#actualización-y-solución-de-problemas)
- [Desarrollo](#desarrollo) · [Licencia](#licencia) · [Créditos e inspiraciones](#créditos-e-inspiraciones)

## ¿Qué es Kabuto Shell?

**Kabuto Shell** es un fork de [Caparazón Shell](https://github.com/ezku100/caparazon-shell) escrito en QML con [Quickshell](https://github.com/quickshell-mirror/quickshell): una capa de interfaz para **KDE Plasma 6 sobre Wayland** con una implementación **Alpha** para [niri](https://github.com/YaLTeR/niri). Reúne barra flotante, dock inteligente, menús, notificaciones, fondos animados con paleta propia, estilos visuales inspirados en Ambxst y en los lenguajes Lithic, Material, Adwaita y Fluent, y herramientas de sistema en un solo proyecto.

**No sustituye a KDE Plasma**: KWin y los servicios de Plasma (energía, pantallas, atajos globales, acento de color) siguen siendo el motor; Kabuto aporta la interfaz, las animaciones y una experiencia coherente encima. El instalador `install.sh` / `install-curl.sh` funciona en múltiples distros KDE y prepara el runtime en `~/.local` en sistemas inmutables como SteamOS o Bazzite.

El objetivo: instalar, reiniciar la sesión y tener un escritorio moderno sin configurar widget a widget.

> **Nota de compatibilidad:** el proyecto es **Kabuto Shell**, pero los identificadores técnicos de Caparazón (`caparazon-wm`, `caparazon-shell.service`, `~/.config/caparazon`, variables `CAPARAZON_*`, etc.) se mantienen para no romper instalaciones existentes. El inventario completo y los alias instalados (`kabuto-wm`, `kabuto-shell`, `kabuto-shell-ipc`, `kabuto-shell.service`, `KABUTO_*`) están en [`docs/kabuto-branding.md`](docs/kabuto-branding.md); la procedencia legal del fork está en [`FORK.md`](FORK.md) y [`NOTICE`](NOTICE).

## Galería de capturas

> Capturas de la base visual heredada de Caparazón Shell en KDE Plasma con el estilo Material activo; se conservan como documentación de la base sobre la que se construye Kabuto Shell.

<div align="center">
  <a href="docs/screenshots/01-escritorio.png"><img src="docs/screenshots/01-escritorio.png" alt="Escritorio completo en KDE Plasma con barra flotante y dock" width="100%"></a>
  <br><sub><strong>Escritorio</strong> · barra flotante y dock</sub>
</div>

<div align="center">
  <a href="docs/screenshots/02-menu-central.png"><img src="docs/screenshots/02-menu-central.png" alt="Menú central de aplicaciones con buscador y categorías" width="32%"></a>
  <a href="docs/screenshots/03-dock-contextual.png"><img src="docs/screenshots/03-dock-contextual.png" alt="Smart Dock con menú contextual de una app agrupada" width="32%"></a>
  <a href="docs/screenshots/04-ajustes-rapidos.png"><img src="docs/screenshots/04-ajustes-rapidos.png" alt="Panel de Configs rápidas" width="32%"></a>
  <br><sub>Menú central · Smart Dock · Configs rápidas</sub>
</div>

<div align="center">
  <a href="docs/screenshots/05-calendario.png"><img src="docs/screenshots/05-calendario.png" alt="Panel de calendario" width="32%"></a>
  <a href="docs/screenshots/06-musica-compacto.png"><img src="docs/screenshots/06-musica-compacto.png" alt="Panel de música en modo compacto" width="32%"></a>
  <a href="docs/screenshots/06-musica-normal.png"><img src="docs/screenshots/06-musica-normal.png" alt="Panel de música en modo normal" width="32%"></a>
  <br><sub>Calendario · Música compacta · Música normal</sub>
</div>

<div align="center">
  <a href="docs/screenshots/07-monitor-sistema.png"><img src="docs/screenshots/07-monitor-sistema.png" alt="Monitor del sistema con gráficas históricas" width="32%"></a>
  <a href="docs/screenshots/08-configs.png"><img src="docs/screenshots/08-configs.png" alt="Panel Configs de Kabuto Shell" width="32%"></a>
  <br><sub>Monitor del sistema · Configs de Kabuto Shell</sub>
</div>

## Instalación rápida

```bash
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash
```

Un solo comando para **todas las distros KDE** (Debian/Ubuntu, Arch y derivadas, Fedora y derivadas, openSUSE, Gentoo, Void, Alpine, SteamOS, Bazzite, NixOS…). El instalador clona el fork en `~/.local/share/caparazon-shell`, detecta la distro, instala las dependencias y ejecuta `install.sh`; en sistemas inmutables (SteamOS, Bazzite) deja todo el runtime en `~/.local` sin tocar el sistema.

- Pasar opciones al instalador: `... | bash -s -- -y`
- Probar la shell sin reiniciar sesión: `quickshell -p ~/.config/quickshell/caparazon`
- Guía completa, variables y recetas por distro: [Instalación detallada](#instalación-detallada)

> **Sobre el repositorio:** `leriart/kabuto-shell` es privado actualmente. Si la URL remota no es accesible desde tu equipo, usa un clon local y ejecuta `./install.sh`, o ejecuta `install-curl.sh` desde tu copia indicando tu fork/rama con `KABUTO_REPO_URL` / `KABUTO_TARBALL_URL`:
>
> ```bash
> curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh \
>   | env KABUTO_REPO_URL=https://github.com/USUARIO/kabuto-shell.git bash
> ```

## Características

### Barra flotante

- **Barra dinámica con el show/hide del dock**: al estar en modo dinámico se desliza fuera de pantalla por su borde con fundido corto (la misma animación y gracia que el dock) y vuelve al tocar el filo o al aparecer una notificación; en modo anclado sigue fija y reservando su franja.
- **Drag & drop en la barra**: todos los módulos (reloj, anillos de métricas, bandeja, iconos de estado, lanzador, escritorios, ventana activa…) se pueden arrastrar entre los carriles izquierdo, centro y derecho o reordenar dentro de uno; el reloj queda centrado en la barra (también al cambiar su ancho) y se puede mover como cualquier otro. Mientras dura la edición aparece en la propia barra un botón **Listo** que cancela el arrastre y apaga los marcos redondeados sin necesidad de cerrar **Barra y dock**; al cerrar o cambiar de categoría el panel también los apaga al instante. Se guarda en `bar.json`.
- Las **notificaciones** aparecen junto al reloj en el lado con hueco libre, con ancho limitado para no tapar otros módulos; no desplazan el reloj ni el resto de la barra.
- Reloj con calendario, avisos efímeros de cambios de canción, bandeja plegable con estado recordado, pager de escritorios en números kanji, app enfocada, anillos de CPU/RAM/GPU/swap/red con tooltips, perfil energético, red, Bluetooth y volumen.
- Posición arriba o abajo por monitor; en modo dinámico se oculta al acercarse una ventana y reaparece en un escritorio despejado o al llevar el puntero al borde.
- Indicador de batería con anillo e icono (UPower), avisos de batería con umbrales configurables y detalle en el tooltip; al pulsarlo abre **Configs rápidas**.
- **Apariencia unificada sin presets**: una sola tarjeta con tres pestañas independientes —**Forma**, **Estilo visual** y **Paleta**—. **Forma** elige barra (labio, contenida o píldora) y dock (clásico, isla o integrado) por separado con tarjetas de vista previa dibujadas, además de las esquinas (redondeadas, rectas o chaflán a 45°), con opción «Del estilo» y persistencia en `style.json` (`shapeBar`, `shapeDock`, `shapeCorners`, `screenCorners`) —por ejemplo, barra con labio y dock con isla—; Labio conserva el ancho fraccional clásico, mientras Contenida y Píldora ocupan el ancho completo con sólo su inset de forma (sin espacios laterales sobrantes), el labio se dibuja también sobre superficies con degradado o halftone y un interruptor añade las cuatro **esquinas redondeadas de pantalla** de Ambxst (cuñas overlay sin entrada, ocultas en pantalla completa). **Estilo visual** reúne los 12 perfiles (Kabuto, los 7 estilos de Ambxst con sus roles de color, degradados y halftone, y Lithic, Material, Adwaita y Fluent) sin cambiar la paleta ni la forma elegida; cada perfil tiene identidad propia (Aero, Aqua, GNOME, Manga, Retro, Lithic, Adwaita y Fluent conservan su paleta característica; Kabuto, Dotsquared, Material y Liquid Glass siguen la paleta elegida) y los cambios de `style.json` se aplican en caliente sin reiniciar. **Paleta** ofrece Material, OLED, Perla, Ghost y Mamba Negra con modo automático. Los estilos de Ambxst derivan `surface`/`surfaceBright` y los roles `over*`, `*Container` y `*Fixed` igual que Ambxst Colors, y el render radial/halftone sigue su misma geometría y opacidad; sus superficies de control (`focus`, `primary`, `primaryFocus`, `internalbg`) llevan el tema también a botones, toggles y chips.
- Iconografía propia: 76 iconos lineales inspirados en kanjis en `assets/icons/line/` para barra, lanzador, menú secundario y tarjetas de Configs; logo blanco con el kanji 兜 sobre un sello de tinta.

### Smart Dock

- Apps ancladas y ventanas abiertas agrupadas por aplicación, con contador de instancias y menú contextual (nueva ventana, anclar/desanclar y acciones `.desktop`); las apps ancladas se reordenan arrastrándolas en el dock.
- Un clic enfoca; el siguiente minimiza; si estaba minimizada, restaura.
- **Oculto** (auto-ocultado) por defecto: se esconde si una ventana se acerca a su borde y sale al acercar el puntero; puede dejarse **anclado** (siempre visible, reservando franja) desde **Barra y dock**.
- **Iconos un 20 % más grandes** (29 px sobre contenedor táctil de 44 px), con su propio deslizador **Tamaño del dock** en la tarjeta Dock de **Barra y dock** y auto-fit para no salirse del monitor.
- **Iconos de app completos, sin círculos del tema**: el dock resuelve los iconos contra un índice de temas rectangulares (Papirus, Breeze, Adwaita, hicolor y exports de Flatpak) antes de caer al tema de la sesión; así evita los glifos circulares de Tela-circle y los recortes.
- **Iconos del dock nítidos**: `IconResolver.appIcon()` elige el icono de mayor rango (tema rectangular y vectorial) y `DockApp` decodifica la fuente a alta resolución (`sourceSize` 128 px, `mipmap`/`smooth`) antes de aplicar el recolor, evitando iconos pixelados de Steam o Dolphin en pantallas con escala.
- **Recoloreado con la paleta**: los iconos se tiñen de forma visible con el acento de la paleta activa y su estado (reposo, abierta, foco, hover, pulsada) con mezcla fraccional y halo. La tarjeta Dock permite apagarlo con **Recolorear iconos** o suavizarlo con el deslizador **Intensidad del tinte** (`dockRecolorStrength` en `dock.json`).
- Auto-fit y escala configurables en `dock.json`: reduce su escala automáticamente cuando hay muchas apps. Vive en cualquiera de los cuatro bordes; en laterales pasa a columna con la tarjeta de música compacta.

### Menús y Configs

- **Menú central de aplicaciones**: buscador con categorías, historial de uso, emojis, búsqueda de archivos y portapapeles; navegación con flechas, `Enter` y `Esc`; clic derecho para anclar al dock u ocultar apps (`Ctrl+H` las recupera); atajo global **Meta** en Plasma.
- **Calendario**: eventos de Google Calendar en solo lectura vía iCal secreto (sin OAuth), recurrencias, caché sin conexión e historial de notificaciones.
- **Música**: MPRIS con carátula, controles y cambio de reproductor con la rueda; modo compacto con vinilo y espectro `cava`; visualizador de fondo (barras, ondas o sólidas) mientras hay música.
- **Monitor del sistema**: gráficas históricas de CPU/RAM/GPU/swap/red, temperatura y modelo de CPU.
- **Configs de Kabuto Shell**: tarjeta única **Apariencia** con pestañas **Forma** (barra, dock y esquinas), **Estilo visual** (Kabuto, 7 de Ambxst, Lithic, Material, Adwaita y Fluent con vista previa real) y **Paleta** (Material, OLED, Perla, Ghost y Mamba Negra, modo automático); debajo, Barra y dock, Batería, Escala, Música, Shell y actualizaciones. Un acceso directo lleva al panel único **Barra y dock**. La barra dinámica usa el mismo show/hide deslizante con fundido que el dock al acercar el puntero al filo.
- **Fondos**: selector de wallpapers integrado en el menú secundario con galería y miniaturas de imágenes, GIF y vídeos en bucle silenciados; **carpetas de fondos elegidas por el usuario** (sin rutas fijas: se añaden con el selector nativo `kdialog`/`zenity` y se quitan desde el panel, persistidas en `wallpaper.json`); transiciones de dos capas estilo Ax-Less (asentamiento de 120 ms, timeout de 3 s, salida fundida y entrada con zoom, cola de cambios rápidos y limpieza de la capa saliente) para fondos fijos, GIF y vídeo, con modos fundido, zoom o deslizamiento, duración ajustable y Ken Burns opcional; en **KDE Plasma** el fondo elegido se sincroniza automáticamente con el escritorio mediante el plugin `org.kabuto.shell.wallpaper` y `kde-wallpaper-sync.py` (el plugin dibuja y anima las transiciones; en niri las dibuja la capa propia de Quickshell), con opción **Usar fondo de KDE** para soltar el motor; extracción de paleta del fondo con matugen (9 esquemas) aplicada a las 5 paletas de Kabuto, con fallback ffmpeg/Python.
- **Configs rápidas**: Wi-Fi (conectar con contraseña y olvidar redes), Bluetooth (emparejar y olvidar), mezclador por aplicación, protección auditiva, brillo DDC/CI, luz nocturna, capturas y grabación, perfil energético, tarjeta de perfil con clima y frase, «no molestar» y «mantener despierto» persistentes.
- **Barra y dock**: punto único para modo, posición, monitores, ancho deslizante de la barra, tamaño deslizante del dock en su propia tarjeta, recoloreado opcional con intensidad, visibilidad/orden de módulos y apps ancladas; incluye arrastrar y soltar directamente sobre la barra y el dock, con el botón **Listo** en la barra para terminar la edición. El dock de fábrica conserva el atajo **Modo Gaming** de SteamOS (`steamosctl switch-to-game-mode`).
- **Niri configs** (solo sesión niri): monitores, ventanas, teclado y comportamiento del compositor.

### Notificaciones, tema e integración

- **Notificaciones**: la shell es servidor `org.freedesktop.Notifications`; los avisos salen como chip junto al reloj (sin toast overlay), se ocultan solos y quedan en un historial persistente de las últimas 50 con acciones; sonidos de evento KDE con interruptor y volumen propios.
- **Tema dinámico Material 3**: paleta generada desde el acento de KDE con [matugen](https://github.com/InioX/matugen) y [`accent-theme`](https://github.com/ezku100/accent-theme) o desde el wallpaper del motor de Kabuto, recarga en caliente, cinco paletas, 12 perfiles visuales con superficies sólidas/degradadas/halftone y cortes a 45°, y tintado coherente; acentos dinámicos KDE/matugen/accent-theme con Kvantum, GTK y Konsole sincronizados.
- **Tema global de KDE Kabuto**: `./install.sh` instala en `$XDG_DATA_HOME` los temas globales **Kabuto**, **Kabuto Claro** y **Kabuto Perla** para Configuración del Sistema → Tema global, con esquemas de color Material 3 opacos sincronizados con la paleta activa de la shell. Los temas Plasma (`kabuto`, `kabuto-light`, `kabuto-perla`) y las decoraciones Aurorae (`Kabuto`, `KabutoLight`, `KabutoPerla`) se materializan desde los recursos completos de **Colloid KDE** (GPL-3.0, incluido en `integration/kde/upstream/colloid/`): variante sólida sin blur, dibujos completos de paneles/menús/widgets y recolor dinámico con la paleta Kabuto; el splash conserva el kanji 兜. Se resincroniza con `kabuto-kde-theme --sync` y se aplica con `kabuto-kde-theme --apply`; detalle en [`docs/kde-theme.md`](docs/kde-theme.md).
- **Integración con el sistema**: perfil energético (`steamosctl` en SteamOS, Solid en Plasma, power-profiles-daemon en niri), monitores y brillo externo, luz nocturna, gestión de ventanas y escritorios virtuales, multi-monitor, sesión con Bloq/Cerrar/Suspender/Reiniciar/Apagar y despedida en japonés letra a letra.
- **Herramientas**: CLI unificado `kabuto` (`install`, `uninstall`/`goodbye`, `update`, `status`, `doctor`, `restart`/`quit`, `logs`, `style`, `wallpaper`, `panel`, `menu`, `ipc`, `wm`…), CLI `caparazon-wm` (alias `kabuto-wm`), IPC `caparazon-shell-ipc`/`kabuto-shell-ipc`, actualizador integrado con aviso visual, guardián del render y script de reparación. Detalles en [`docs/kabuto-cli.md`](docs/kabuto-cli.md).

## Compatibilidad

| Implementación | Compositor | Estado |
| --- | --- | --- |
| Kabuto Shell para KDE Plasma | KWin (Plasma 6, Wayland) | **Principal** |
| Kabuto Shell para Niri | niri ≥ 26.04 | **Alpha** (en desarrollo) |

| Base | KDE Plasma 6 | Niri |
| --- | --- | --- |
| **Probadas:** [Soplos Linux](https://soploslinux.com/) (Debian Testing), [PikaOS 4](https://www.pikaos.com/) (Debian Sid), [Kubuntu 26.10](https://kubuntu.org/) | Instalada y ejecutada | Instalada y ejecutada |
| Otras Debian Testing/Sid y Ubuntu 26.10 con Plasma 6 | Potencialmente compatible | Potencialmente compatible |
| Arch/CachyOS/EndeavourOS/Manjaro, Fedora KDE/Nobara/Rocky, openSUSE Tumbleweed, Gentoo, Void, Alpine | Potencialmente compatible | Potencialmente compatible |
| [SteamOS](https://store.steampowered.com/steamos) (Desktop Mode) y [Bazzite](https://bazzite.gg/) KDE | Potencialmente compatible (runtime en `~/.local`) | — |
| NixOS (sin gestor imperativo; home-manager) | Potencialmente compatible | Potencialmente compatible |

- **Probada:** el proyecto se instala y ejecuta en esa base tal como documenta este README.
- **Potencialmente compatible:** cumple los requisitos (Qt 6, Quickshell 0.3+, Plasma 6 o niri 26.04), pero no se ha verificado de primera mano.

Requiere **Plasma 6 sobre Wayland** (KWin, KGlobalAccel, Solid y kscreen) o **niri ≥ 26.04**. No soporta Plasma 5 ni X11.

## Requisitos y dependencias

### Requisitos previos

- **KDE Plasma 6 sobre Wayland** (implementación principal) o **niri ≥ 26.04** (implementación Alpha). No funciona en sesiones X11.
- **Quickshell 0.3 o superior**: el motor que ejecuta la shell.
- Arquitectura x86_64 (la que usan los paquetes externos referenciados).

### Dependencias principales

| Herramienta | Paquete APT | Para qué se usa |
| --- | --- | --- |
| `quickshell` | `quickshell` | Motor QML: ejecuta toda la shell |
| Módulos QML de Qt | `qml6-module-qtquick-effects`, `qml6-module-qtquick-layouts`, `qml6-module-qtquick-shapes`, `qml6-module-qtmultimedia` | Efectos (`MultiEffect`, sombras y cristal), layouts, formas (`Shape` del dock) y vídeo de los fondos animados; `quickshell` no los arrastra |
| `python3` | `python3` | Calendario de Google (`gcal.py`), espectro (`spectrumfeed.py`), historial de portapapeles, demonio de escritorios |
| `bash` / `coreutils` / `sed` / `awk` | ya presentes | Scripts internos (lanzador, monitor de recursos, apertura de apps) |
| Fuentes del tema | `fonts-noto-core` y `fonts-noto-cjk` | Noto Sans Display, Noto Serif y Noto Sans CJK JP para interfaz y kanjis |

<details>
<summary><strong>Dependencias funcionales</strong> (sin ellas la shell arranca, pero la función asociada no trabaja)</summary>

| Herramienta | Paquete APT | Funcionalidad que habilita | Implementación |
| --- | --- | --- | --- |
| `qdbus6` | `qdbus-qt6` | Perfil energético con Solid, cierre de sesión, puente de escritorios | Plasma (y detección en niri) |
| `dbus-monitor` | `dbus-bin` | Vigilancia de cambios de escritorios para el puente KWin | Ambas |
| `gdbus` | `libglib2.0-bin` | Acciones de ventana de KWin y atajo global en caliente | Plasma |
| `kscreen-doctor` | `libkscreen-bin` | Monitor principal y estado de pantallas | Plasma |
| `kreadconfig6` / `kwriteconfig6` | `libkf6config-bin` | Acento y tema de KDE, sincronía de temas, luz nocturna de KWin | Plasma (y sincronía en niri) |
| `kbuildsycoca6` | `libkf6service-bin` | Refresco de la caché de apps; snippet de arranque de niri | Ambas |
| `wl-paste` | `wl-clipboard` | Historial del portapapeles (`wl-paste --watch`) | Ambas |
| `matugen` | `matugen` (Dux Labs en Debian/Ubuntu) | Paletas Material 3 del tema dinámico | Plasma (`accent-theme`); en niri usa la paleta de reserva |
| `inotifywait` | `inotify-tools` | Vigilante del motor `accent-theme` | Plasma |
| `flock` | `util-linux` | Bloqueo del actualizador y del historial | Ambas |
| `git` | `git` | Clonar/actualizar `accent-theme` y el actualizador | Ambas |
| `python3-dateutil` | `python3-dateutil` | Recurrencias del calendario (reglas semanales/mensuales, `EXDATE`) | Ambas |
| `python3-gi` | `python3-gi` | Demonio de escritorios (`ezku-desktops-daemon.py`) | Ambas |
| `curl` | `curl` | Clima (Open-Meteo) y geolocalización por IP | Ambas |
| `cava` | `cava` | Espectro del modo compacto de Música | Ambas |
| `mpv` | `mpv` | Sonidos de notificación y eventos (temas XDG/KDE) | Ambas |
| `ddcutil` | `ddcutil` | Brillo de monitores externos por DDC/CI | Ambas |
| `flatpak` | `flatpak` | Grabación de pantalla con GPU Screen Recorder (`com.dec05eba.gpu_screen_recorder`) | Ambas |
| `playerctl` | `playerctl` | Teclas multimedia del bloque `binds` de niri | Niri |
| `powerprofilesctl` | `power-profiles-daemon` | Perfil energético fuera de Plasma | Niri |
| `wlsunset` | `wlsunset` | Luz nocturna fuera de KWin | Niri |
| `xdg-user-dir` | `xdg-user-dirs` | Carpetas de destino de grabaciones y capturas | Ambas |
| `spectacle` | `kde-spectacle` | Capturas de pantalla (en niri se usa la captura nativa) | Plasma |

</details>

<details>
<summary><strong>Dependencias de integración</strong> (comunican la shell con KDE Plasma, KWin y el escritorio)</summary>

| Componente | Paquete APT | Para qué |
| --- | --- | --- |
| KWin + Plasma 6 | `plasma-workspace` | Compositor, KGlobalAccel (`Meta`), energía, acento de color |
| Scripts de KWin | incluidos en KWin | `KWinActiveTitle.js`, `KWinWindowAction.js` y `ezkudesktops` para ventanas, escritorios y acciones |
| Polkit KDE | `polkit-kde-agent-1` | Diálogos de autenticación (el dotfile de niri arranca `plasma-polkit-agent.service`) |
| PipeWire + WirePlumber | `pipewire`, `wireplumber` | Medidores de volumen, dispositivos y audio de grabación |
| NetworkManager | `network-manager` | Panel de red y Wi-Fi (`Quickshell.Networking`) |
| BlueZ | `bluez` | Panel de Bluetooth (`Quickshell.Bluetooth`) |
| Portales XDG | `xdg-desktop-portal-kde` (Plasma) · `xdg-desktop-portal-gnome` (niri) | Selector de archivos, impresión, capturas y permisos |

</details>

<details>
<summary><strong>Dependencias opcionales</strong> (solo para funciones concretas)</summary>

| Herramienta | Paquete APT | Función opcional |
| --- | --- | --- |
| `wtype` | no está en Debian; ver [wtype](https://github.com/atx/wtype) | Pegar el emoji en la app enfocada en niri; sin él queda copiado al portapapeles |
| `ydotool` | `ydotool` | Alternativa a `wtype` para pegar el emoji en KWin |
| `steam`, `dolphin`, `flatpak`/Zen Browser, `waydroid` | según app | Anclajes de ejemplo del dock; funciona con cualquier `.desktop` |
| `xdg-desktop-portal-gnome` + `gnome-keyring` | mismos paquetes | Portal de escritorio y llavero en sesiones niri |
| `waywallen-layer-shell` | [release de waywallen-display](https://github.com/waywallen/waywallen-display/releases) | Fondo de pantalla animado de Waywallen en niri |

</details>

## Instalación detallada

### Instalación manual desde el clon

```bash
# Requiere acceso al repositorio del fork (privado actualmente) o un clon local
git clone https://github.com/leriart/kabuto-shell.git
cd kabuto-shell
./install.sh

# O, si prefieres el upstream original de Caparazón Shell:
# git clone https://github.com/ezku100/caparazon-shell.git
```

Si ya tienes un clon local, entra en él y ejecuta `./install.sh`. El instalador curl clona el fork en `~/.local/share/caparazon-shell` (o descarga el tarball si no hay `git`) y ejecuta `install.sh` con tus argumentos.

Variables de `install-curl.sh`: `KABUTO_REPO_URL` / `CAPARAZON_REPO_URL` (origen del repo), `KABUTO_TARBALL_URL` / `CAPARAZON_TARBALL_URL` (tarball alternativo), `KABUTO_HOME` / `CAPARAZON_HOME` (destino; por defecto `~/.local/share/caparazon-shell`) y `CAPARAZON_STEAMOS_SYSTEM=1` (autoriza `pacman` en SteamOS; no recomendado). El prefijo de log es `[kabuto]`.

```bash
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh \
  | env KABUTO_REPO_URL=https://github.com/USUARIO/kabuto-shell.git \
        KABUTO_TARBALL_URL=https://github.com/USUARIO/kabuto-shell/archive/refs/heads/main.tar.gz \
        KABUTO_HOME="$HOME/.local/share/kabuto-shell" \
        bash -s -- -y
```

### Qué hace el instalador

1. Comprueba `quickshell` y `python3-dateutil`; si faltan, indica el `apt` exacto.
2. Copia la shell a `~/.config/quickshell/caparazon` (ruta de compatibilidad; reutiliza la copia existente si el arranque ya apunta a ella).
3. Instala el servicio de usuario `caparazon-shell.service`, que arranca con la sesión y reinicia la shell si cae; el lanzador (`scripts/caparazon-shell`) aplica escala y entorno.
4. Instala en `~/.local/bin` (`kabuto`, `caparazon-wm`, `caparazon-shell-ipc`, `caparazon-shell-path`, guardián, actualizador, demonio `ezku-desktops`) y el script de KWin `ezkudesktops`; crea los alias `kabuto-*`.
5. Registra el atajo global **Meta** en `kglobalshortcutsrc` (mueve el lanzador de Plasma a `Alt+F1`). En niri los atajos van en el bloque `binds`.
6. Clona el motor [`accent-theme`](https://github.com/ezku100/accent-theme), registra las plantillas de los cinco estilos, genera las paletas y valida que no falte ningún token. En niri se salta y la shell usa su paleta de reserva.
7. Pregunta antes de copiar el dotfile de niri (solo si `~/.config/niri/config.kdl` no existe). En Plasma responde `n`.
8. Instala el actualizador automático (`~/.config/caparazon/update.conf`).

### Opciones y variables

```bash
./install.sh                # instala (pregunta antes de copiar el dotfile de niri)
./install.sh -y             # instala sin preguntar (acepta el dotfile de niri)
./install.sh desinstalar    # quita todo lo instalado
./install.sh help           # ayuda
```

| Variable | Efecto |
| --- | --- |
| `CAPARAZON_ASSUME_YES=1` | Equivale a `-y` (no pregunta) |
| `CAPARAZON_COMPOSITOR=kde\|niri` | Fuerza la detección de sesión |
| `CAPARAZON_SKIP_DEPS=1` / `CAPARAZON_ALLOW_UNSUPPORTED=1` | Omite dependencias / continúa en entornos no soportados bajo tu responsabilidad |
| `CAPARAZON_STEAMOS_SYSTEM=1` | En SteamOS autoriza paquetes con `pacman` (no recomendado: se pierden en updates) |
| `CAPARAZON_STEAMOS_BOOTSTRAP=0` / `CAPARAZON_USER_BOOTSTRAP=0` | Salta el bootstrap de usuario en sistemas inmutables |
| `CAPARAZON_QUICKSHELL_REF` / `CAPARAZON_MATUGEN_VERSION` | Fija versión/rama a compilar o descargar en el bootstrap |
| `ACCENT_THEME_REPO` / `ACCENT_THEME_SOURCE` | Apuntan a otro repo/copia del motor de tema |
| `CAPARAZON_HOME` / `KABUTO_HOME` | Destino del clon en `install-curl.sh` (por defecto `~/.local/share/caparazon-shell`) |
| `KABUTO_REPO_URL` / `KABUTO_TARBALL_URL` | Origen alternativo del repo/tarball en `install-curl.sh` |

### Recetas por distribución (KDE Plasma)

Los paquetes comunes de KDE/Plasma suelen venir con el escritorio; estas recetas cubren instalaciones mínimas. El instalador curl automatiza el mismo propósito en el resto de familias.

<details>
<summary><strong>Debian / Ubuntu (Soplos Linux, PikaOS, Kubuntu 26.10 y derivadas)</strong></summary>

Añade el repositorio de Dux Labs que aporta `matugen` (y `quickshell` en Ubuntu): usa `Debian_Testing` para Soplos, `Debian_Unstable` para Debian Sid pura o el PPA `ppa:duxlabs/dux-repo` en Ubuntu 26.10. PikaOS ya trae `quickshell` y `matugen` en sus repositorios.

```bash
# 1) Repositorio de Dux Labs (cambia Debian_Testing por Debian_Unstable si usas Sid)
sudo install -dm755 /etc/apt/keyrings
curl -fsSL https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/Release.key \
  | gpg --dearmor | sudo tee /etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg >/dev/null
echo 'deb [signed-by=/etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg] https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/ /' \
  | sudo tee /etc/apt/sources.list.d/dux-repo.list
# Ubuntu 26.10 / Kubuntu 26.10: sudo add-apt-repository -y ppa:duxlabs/dux-repo

# 2) Flathub (grabación de pantalla)
sudo apt install -y flatpak
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# 3) Todo lo que necesita Kabuto Shell en KDE Plasma
sudo apt update
sudo apt install -y \
  quickshell \
  qml6-module-qtquick-effects qml6-module-qtquick-layouts qml6-module-qtquick-shapes \
  qml6-module-qtmultimedia \
  qdbus-qt6 dbus-bin libglib2.0-bin libkscreen-bin libkf6config-bin libkf6service-bin \
  wl-clipboard python3 python3-dateutil python3-gi matugen \
  inotify-tools util-linux git curl xdg-utils xdg-user-dirs procps \
  ddcutil cava mpv flatpak \
  network-manager bluez pipewire wireplumber \
  fonts-noto-core fonts-noto-cjk

# 4) Grabadora de pantalla (Flatpak)
flatpak install -y flathub com.dec05eba.gpu_screen_recorder
```

Notas:

- La grabadora va **vía Flatpak** (`flatpak run com.dec05eba.gpu_screen_recorder`); el paquete `gpu-screen-recorder` de `universe` no lo usa la shell.
- `kde-spectacle` viene con Kubuntu; añádelo si tu instalación es mínima.
- No instales `power-profiles-daemon` en Plasma: powerdevil lleva el perfil y ambos pueden pelear por el governor de la CPU. Solo hace falta en niri.

</details>

### Probar la shell al momento

```bash
quickshell -p ~/.config/quickshell/caparazon
```

Funciona aunque no hayas reiniciado sesión; en el siguiente inicio arranca sola. Si instalaste con Plasma ya abierto, reinicia KWin o la sesión para que recoja el atajo global.

### Atajo global manual en KDE

El instalador crea `~/.local/share/applications/net.local.quickshell-2.desktop` y escribe el atajo en `~/.config/kglobalshortcutsrc`, pero KWin lo aplica al reiniciar la sesión. Si **Meta** sigue abriendo el lanzador de Plasma:

1. Abre **Configuración del sistema → Teclado → Atajos de teclado**, busca **Kabuto Menu** (sección **Servicios del sistema**) y asígnale **Meta**.
2. Cambia **Activar lanzador de aplicaciones** de **Meta** a **Alt+F1** o quítale el atajo: KGlobalAccel no dispara dos acciones con la misma tecla.
3. O edita a mano `~/.config/kglobalshortcutsrc`:

   ```ini
   [services][net.local.quickshell-2.desktop]
   _launch=Meta
   ```

   Después ejecuta `kbuildsycoca6 --noincremental` y reinicia la sesión (o KWin).

El comando que lanza el atajo es `quickshell -p ~/.config/quickshell/caparazon ipc call menu toggle`.

### SteamOS, Bazzite y sistemas inmutables

SteamOS (Steam Deck, ROG Ally y consolas compatibles) tiene raíz **inmutable y de solo lectura**: cada actualización reescribe `/usr` y `/etc`, mientras que `/home`, Flatpak y `/var` persisten. Por eso el runtime de Kabuto Shell vive completo en `/home` (`~/.config/quickshell/caparazon`, `~/.local/bin`, `systemd --user`).

El instalador curl detecta SteamOS y ejecuta el bootstrap de usuario (`packaging/user-bootstrap.sh` + `packaging/steamos-runtime.sh`): extrae con `pacman -Sp` (sin sudo) `quickshell`, `matugen`, `inotify-tools`, `wl-clipboard`, `python-dateutil`, `mpv`, `cava` y los iconos `Tela-circle-black-dark`/`Papirus` en `~/.local`, sin compilar ni tocar el sistema. Bazzite (Fedora Atomic) sigue la misma idea vía `~/.local`/Homebrew y `rpm-ostree` no se toca.

- **Recomendado:** entra en Desktop Mode, no ejecutes `steamos-readonly disable` ni `pacman -S` sobre `/usr`, y lanza el comando curl normal. Para saltar el bootstrap: `CAPARAZON_STEAMOS_BOOTSTRAP=0` o `CAPARAZON_USER_BOOTSTRAP=0`.
- **Se conserva:** `/home` (`~/.config`, `~/.local`), Flatpak, `/var` (ojo con cachés voluminosas) y el atajo `Meta` persistido en `kglobalshortcutsrc` (KWin lo aplica al reiniciar sesión).
- **Se pierde:** paquetes `pacman`/AUR en `/usr` y cambios en `/etc`. `CAPARAZON_STEAMOS_SYSTEM=1` autoriza `pacman` en SteamOS y no se recomienda porque se pierde en la siguiente actualización.
- **Evita:** overlays persistentes sobre `/` (su propio autor los desaconseja) y cachés grandes en `/var`; las funciones opcionales sin herramienta (grabación, `ddcutil`, `cava`, `wtype`) no rompen la shell.
- **Si ya desactivaste la solo lectura:** reinstala Quickshell/`matugen` en `~/.local` (el bootstrap lo hace), repite el curl sin `CAPARAZON_STEAMOS_SYSTEM=1` y vuelve a `sudo steamos-readonly enable`.

Flathub para grabación de pantalla: `flatpak install flathub com.dec05eba.gpu_screen_recorder`.

## Configuración

Casi todo se ajusta desde la propia shell, en **Configs de Kabuto Shell** (kanji 猫) del menú secundario. Los archivos que la shell escribe son JSON legibles en `~/.config/caparazon/` (ruta de compatibilidad):

| Archivo | Contenido |
| --- | --- |
| `display.json` | Posición de barra (`barPosition`) y dock (`dockPosition`), pantallas que muestran barra y dock, barra anclada |
| `dock.json` | Dock anclado (`dockPinned`), escala (`dockScale`), recoloreado e intensidad (`dockRecolor`, `dockRecolorStrength`) y apps ancladas |
| `bar.json` | Módulos visibles y su orden en los carriles libres `left`, `center` y `right` |
| `hidden-apps.json` | Apps ocultas del menú (`Ctrl+H` las muestra) |
| `tray.json` | Bandeja plegada o desplegada |
| `style.json` | Paleta (Material, OLED, Perla, Ghost, Mamba Negra), perfil visual (`profile`), fuente de paleta (`accent` o `wallpaper`), modo automático y forma del shell (`shapeBar`, `shapeDock`, `shapeCorners`) |
| `wallpaper.json` | Motor de fondos de Kabuto: fondo actual, carpetas, esquema matugen, colores del fondo, transición y zoom lento |
| `scale.env` | Escala de la interfaz (`QT_SCALE_FACTOR`, elegida con el selector de escala) |
| `sound.json` | Interruptor de sonidos de evento y volumen de las notificaciones |
| `calendar.json` | Calendarios de Google conectados (direcciones iCal; permisos 600) |
| `weather.json` | Coordenadas para el clima (si faltan, se geolocaliza por IP una vez) |
| `record.json` | Opciones de grabación (resolución, fps, cursor, códec, audio) |
| `notifications.json` | Historial persistente de las últimas 50 notificaciones (texto, urgencia, acciones) |
| `quick.json` | Estado persistente de «no molestar» y «mantener despierto» |
| `quick-settings.json` | Preferencias persistentes de Configs rápidas (p. ej. protección auditiva) |
| `update.conf` | Ruta del clon, rama y copia activa para el actualizador |

En `~/.cache/caparazon/` viven las paletas generadas (`colors.json`, las de cada estilo y `colors-wallpaper-*.json` del fondo), las miniaturas de wallpapers, el historial del portapapeles, la caché del calendario y del clima, y el registro del actualizador (`update.log`).

### Posiciones, monitores y escala

- **Barra**: arriba o abajo, por pantalla (principal y secundarias por separado); el monitor principal lo resuelve `caparazon-wm primary-output`. La barra no puede apagarse en todas las pantallas; donde esté apagada, sus menús siguen abriéndose desde el dock o los atajos.
- **Dock**: cuatro bordes; en laterales pasa a columna. Puede estar oculto (sale al acercar el puntero) o anclado; el dock sí puede apagarse por completo.
- **Escala**: Configs → *Escala* aplica un factor (`0.5`–`1.5`) en `~/.config/caparazon/scale.env` y recarga el servicio de systemd, que lo lee como `EnvironmentFile`. Si falta, arranca con escala 1.

### Tema y estilos de color

- La paleta la genera el motor `accent-theme` desde el acento de KDE; la shell lee `~/.cache/caparazon/colors.json` y recarga en caliente. Estado del motor: `~/.local/bin/accent-theme doctor`.
- Cinco paletas conmutables en vivo en Configs → *Apariencia → Paleta*: **Material**, **OLED**, **Perla** (claro), **Ghost** y **Mamba Negra**; se combinan con el estilo visual elegido en *Apariencia → Estilo visual*.
- Los acentos dinámicos de KDE/matugen/accent-theme se sincronizan con Kvantum, GTK y Konsole. En niri, los temas de iconos y cursor se cambian desde Configs (`caparazon-wm icon-theme --set Papirus`, `caparazon-wm cursor-theme --set …`); la vigilancia de `kdeglobals` propaga los cambios de tema de KDE a niri y GTK.

### Batería y perfil energético

La barra muestra un indicador de batería con anillo de carga e icono (UPower): al pulsarlo se abren **Configs rápidas**, donde también aparecen estado de carga y tiempo restante; el porcentaje y el tiempo salen en el tooltip. Los avisos de batería tienen umbrales configurables y se lanzan una sola vez sin cargador. El chip de perfil energético cambia el perfil con un toque/clic o con la rueda; a mano:

```bash
caparazon-wm power-profile               # estado actual (JSON)
caparazon-wm power-profile --set balanced
```

En SteamOS usa `steamosctl` (low-power / balanced / performance), en Plasma Solid (powerdevil) y en niri `power-profiles-daemon`; solo cicla por los perfiles disponibles en tu hardware.

### Calendario de Google

1. En [calendar.google.com](https://calendar.google.com/calendar/u/0/r/settings), entra en **Integrar calendario** y copia la **Dirección secreta en formato iCal** (`…/basic.ics`). Trátala como una contraseña.
2. En la shell: menú secundario → **Calendario** → botón **G**.
3. **Pegar** toma la dirección del portapapeles; ponle nombre y color y **Guardar**.

Caché de 15 minutos en `~/.cache/caparazon/calendar/`; sin red muestra lo último visto. Solo lectura: no crea ni edita eventos.

### Música

- La carátula sale de MPRIS; para vídeos de YouTube, de la miniatura (`xesam:url`). La rueda cambia de reproductor y el modo compacto deja la carátula grande con vinilo y espectro de `cava`.
- En **Configs → Música** se elige el visualizador de fondo: **barras**, **ondas** o **sólidas** nacen del borde inferior y ocupan un cuarto del alto de la pantalla principal, sobre el wallpaper y detrás de barra, dock y ventanas. Las sólidas son barras finas, juntas y opacas con el degradado del modo compacto; cada una usa su banda del espectro y crece solo hacia arriba. En pausa o silencio desaparecen, y solo se pinta y ejecuta `cava` mientras hay música.
- La elección de modo y visualizador se recuerda en `~/.cache/caparazon/music-panel.json`.

## Atajos y control

### KDE Plasma

| Acción | Cómo |
| --- | --- |
| Abrir/cerrar el menú central de apps | Tecla **Meta** (atajo global registrado por el instalador) |
| Navegar el menú central | Flechas `↑` `↓` `←` `→`, `Enter` para abrir, `Esc` para cerrar o limpiar |
| Mostrar/ocultar apps ocultas en el menú | `Ctrl+H` con el menú abierto |
| Abrir el menú secundario | Clic en el reloj de la barra |
| Cerrar menús/paneles | `Esc` |
| Cambiar perfil energético | Clic o rueda sobre el chip de perfil/batería |
| Cambiar de reproductor | Rueda sobre el panel de música |
| Anclar/desanclar apps o abrir acciones `.desktop` | Clic derecho sobre una app del dock |

Si la tecla **Meta** sigue abriendo el lanzador de Plasma, consulta [Atajo global manual en KDE](#atajo-global-manual-en-kde).

### niri (Alpha)

Vienen en `integration/niri/config.d/70-binds.kdl` (se muestran los atajos de la shell y los más usados):

| Atajo | Acción |
| --- | --- |
| `Mod+Space` | Menú central de aplicaciones (`Mod+D` maximiza la columna) |
| `Mod+Shift+C` / `Mod+Shift+A` / `Mod+Shift+M` | Calendario / Música / Monitor del sistema |
| `Mod+Shift+S` / `Mod+Shift+E` / `Mod+Shift+P` | Configs de Kabuto Shell / Menú de sesión / Apagar monitores |
| `Mod+Q` | Cerrar la ventana activa |
| `Mod+F` / `Mod+A` | Pantalla completa / ventana flotante |
| `Mod+1` … `Mod+9` | Ir al escritorio N |
| `Mod+Shift+1` … `Mod+Shift+9` | Mover la ventana al escritorio N |
| `Mod+←` `→` `↑` `↓` / `Mod+Ctrl+←` `→` `↑` `↓` | Mover la ventana / mover solo el foco |
| `Mod+H` `J` `K` `L` | Foco estilo vim (columnas/ventanas) |
| `Mod+Return` / `Mod+E` / `Mod+O` | Terminal (`kitty`) / Archivos (`Dolphin`) / Vista general de niri |
| `Mod+Shift+/` | Overlay de atajos |
| `Mod+Comma` / `Mod+Period` | Consumir/expulsar ventana en columna |

### Control por IPC (terminal o scripts)

Los menús se abren desde la terminal o scripts con `caparazon-shell-ipc` o su alias `kabuto-shell-ipc`:

```bash
caparazon-shell-ipc menu2 open configs     # Configs de Kabuto Shell
caparazon-shell-ipc menu2 open fondos      # selector de fondos de pantalla
caparazon-shell-ipc menu toggle            # menú central
caparazon-shell-ipc power toggle           # menú de sesión
```

Más comandos de diagnóstico en [Desarrollo](#desarrollo).

## Kabuto Shell para Niri (Alpha)

> **Estado: ALPHA.** En desarrollo activo; puede cambiar sin aviso. Es la misma shell adaptada al compositor [niri](https://github.com/YaLTeR/niri) (≥ 26.04).

Kabuto Shell para Niri usa IPC `niri msg --json` en lugar de D-Bus/KWin, los atajos viven en el dotfile de niri y el tema de iconos lo fija la shell.

| | KDE Plasma | Niri (Alpha) |
| --- | --- | --- |
| Estado | Principal | Alpha |
| Detección | `caparazon-wm detect` → `kwin` | `caparazon-wm detect` → `niri` |
| Tema dinámico | Motor `accent-theme` + matugen | Paleta Material de reserva; sincronía KDE→niri/GTK vía `kde-theme-sync` |
| Atajos | `kglobalshortcutsrc` (`Meta`) | Bloque `binds` del dotfile |
| Escritorios y ventanas | Scripts de KWin + `org.ezku.Desktops` | IPC nativo de niri |
| Segundo clic en el dock | Minimiza | No minimiza (niri no expone minimize por IPC) |
| Capturas | `spectacle` | Captura nativa de niri |

### Requisitos específicos de niri

| Componente | Paquete / origen | Para qué |
| --- | --- | --- |
| `niri` ≥ 26.04 | Dux Labs (Debian/Ubuntu) o repos de tu distro | Compositor; arrastra `xwayland-satellite` para apps X11 |
| `playerctl` | `playerctl` | Teclas multimedia del bloque `binds` |
| `power-profiles-daemon` | `power-profiles-daemon` | Perfil energético (en niri no hay powerdevil) |
| `papirus-icon-theme` | `papirus-icon-theme` | Tema de iconos por defecto en niri |
| `wlsunset` | `wlsunset` | Luz nocturna fuera de KWin |
| `xdg-desktop-portal-gnome` | mismo paquete con `--no-install-recommends` | Selector de archivos, capturas y permisos |
| `gnome-keyring` | `gnome-keyring` | Portal Secret |
| `polkit-kde-agent-1` | `polkit-kde-agent-1` | Diálogos de autenticación (`plasma-polkit-agent.service`) |
| `kitty` | `kitty` | Terminal de `Mod+Return` (cámbialo por la tuya) |
| `waywallen-layer-shell` | [release de waywallen-display](https://github.com/waywallen/waywallen-display/releases) → `~/.local/bin` | Fondo animado de Waywallen (release manual) |

El repositorio de Dux Labs es el mismo de [Requisitos y dependencias](#requisitos-y-dependencias); en Debian usa el canal OBS `Debian_Testing`/`Debian_Unstable` y en Ubuntu el PPA `ppa:duxlabs/dux-repo`. Si ya lo añadiste para `matugen`, solo faltan los paquetes:

```bash
sudo apt update
sudo apt install -y \
  niri playerctl power-profiles-daemon papirus-icon-theme wlsunset kitty \
  polkit-kde-agent-1 gnome-keyring
sudo apt install -y --no-install-recommends xdg-desktop-portal-gnome

# Fondo de Waywallen (opcional): release manual
tar -xzf waywallen-layer-shell-<version>-<arch>.tar.gz
install -Dm755 waywallen-layer-shell-<version>-<arch>/waywallen-layer-shell ~/.local/bin/
```

`--no-install-recommends` evita arrastrar `gnome-shell`, `gnome-settings-daemon` y `papers`. Si convives con Plasma, instala `power-profiles-daemon` solo si vas a usar niri a diario: powerdevil y este daemon pueden pelear por el governor de la CPU.

### Instalación en niri

El mismo `./install.sh` detecta la sesión niri y adapta todo:

- No instala `accent-theme` (exclusivo de Plasma); usa la paleta Material de reserva.
- No toca `kglobalshortcutsrc`: los atajos van en el bloque `binds` del dotfile.
- Pregunta antes de copiar el dotfile a `~/.config/niri/config.kdl` y solo si no existe (`./install.sh -y` lo acepta sin preguntar; si ya hay uno, sugiere `diff`).
- Ajusta el tema de iconos en el config de niri si el que apunta no existe (elige entre el de KDE, `Papirus-Dark`, `Tela-circle-dark`, `Adwaita` y `breeze`) y valida el dotfile con `niri validate`.

El arranque de la sesión lo cubre `integration/niri/config.d/50-startup.kdl`: importa el entorno para systemd, reconstruye la caché de apps (`kbuildsycoca6`), levanta el fondo de Waywallen si está instalado, el maximizado de columna solitaria (`niri-solo-maximize`), el agente polkit de KDE y el portal de GNOME.

### Tema de aplicaciones en niri

En niri no hay Plasma que repinte GTK y Qt. El motor `accent-theme` genera la paleta desde el wallpaper de Waywallen y escribe los colores de GTK 3/4, Qt y `kdeglobals`. El vigilante de wallpaper es el motor `accent-theme`, que aplica la paleta sin pasar por la shell; los cambios de tema de iconos o cursor en KDE se leen de `kdeglobals` y se propagan a niri y GTK.

```bash
caparazon-wm theme status      # estado del tema automático (JSON)
caparazon-wm kde-theme-sync    # lleva a niri y a GTK los temas de KDE
```

El instalador copia las plantillas de aplicaciones (GTK 3/4, Qt5/Qt6 vía `qt5ct`/`qt6ct` y Kvantum) a `~/.config/caparazon/app-theme/`. Los comandos `caparazon-wm app-theme` y `caparazon-wm app-theme --set <token>` vuelcan la paleta a apps concretas (cava, ghostty, kitty, konsole, Steam, Zen, Kate, Heroic) para diagnósticos y scripts; los paneles de **Niri configs** (monitores, ventanas, teclado y comportamiento del compositor) ya no los usan.

### Atajos de teclado en niri

Están en `integration/niri/config.d/70-binds.kdl`; el resumen de atajos de la shell está en [Atajos y control](#atajos-y-control), y el dotfile incluye además atajos de ventana, monitores, multimedia y capturas.

## Actualización y solución de problemas

### Actualización y desinstalación

La shell se actualiza sola:

- Cada hora (y a los 20 s de arrancar) consulta GitHub. Si hay commits nuevos, aparece un chip con punto rojo junto al reloj.
- Al pulsarlo se abre Configs → **Actualizar ahora**, que trae los cambios, ejecuta `install.sh` y reinicia la shell en una unidad transitoria (`caparazon-update`).
- **Buscar actualizaciones** consulta al momento y muestra el resultado en la fila. Si el clon tiene cambios locales sin commit, el botón queda en gris. Cada intento se registra en `~/.cache/caparazon/update.log`.

A mano:

```bash
cd kabuto-shell   # o la carpeta de tu clon
git pull --ff-only
./install.sh
```

Para desinstalar: `./install.sh desinstalar`. Quita la copia instalada, el servicio de systemd, los binarios de `~/.local/bin`, el script de KWin, el atajo global y el registro del motor de tema. No toca tu configuración ni el dotfile de niri.

### Solución de problemas

- **La shell no aparece tras reiniciar:** `bash scripts/caparazon-repair` arregla permisos del lanzador, reescribe el servicio apuntando a la carpeta actual, recarga systemd y reinicia la shell dejando el informe en `~/caparazon-repair.log`.
- **Estado y logs:** `systemctl --user status caparazon-shell.service` y `journalctl --user -u caparazon-shell.service -f`. Si el servicio quedó bloqueado, ejecuta `systemctl --user reset-failed caparazon-shell.service` y vuelve a arrancarlo.
- **No hay iconos:** en Plasma, revisa que el tema de iconos de KDE esté instalado. En niri, la shell usa `CAPARAZON_ICON_THEME` del config de niri; instala `papirus-icon-theme` o elige otro tema en Configs → *Iconos*.
- **Falta una función concreta** (espectro, grabación, sonidos, brillo externo…): revisa las tablas de [Requisitos y dependencias](#requisitos-y-dependencias).
- **La tecla Meta no abre el menú:** revisa [Atajo global manual en KDE](#atajo-global-manual-en-kde).
- **En SteamOS no arranca o faltan bibliotecas:** el runtime debe estar en `~/.local`; repite el bootstrap (sin `CAPARAZON_STEAMOS_BOOTSTRAP=0`) y comprueba que `~/.local/bin` esté en el `PATH` de la sesión (`10-caparazon-path.sh`). Consulta [SteamOS, Bazzite y sistemas inmutables](#steamos-bazzite-y-sistemas-inmutables).
- **Dependencias rotas tras cambiar de rama o actualizar:** vuelve a ejecutar `./install.sh`; si el clon tiene cambios locales, el actualizador automático se bloquea a propósito.

## Desarrollo

### Estructura del repositorio

```text
kabuto-shell/
├── shell.qml              # punto de entrada: servicios globales y estado
├── modules/
│   ├── bar/               # barra, bandeja, pagers, medidores, menú de sesión
│   ├── dock/              # dock, apps ancladas, auto-fit, widget de música
│   ├── appmenu/           # menú central, emojis, portapapeles, anclajes
│   ├── secondmenu/        # calendario, música, sistema, configs, niri configs…
│   ├── music/             # espectro, carátulas, vinilo, visualizador
│   ├── wallpaper/         # motor de fondos, capa A/B, transiciones y selector
│   ├── icons/             # resolución de iconos y vigilancia de temas
│   └── profile/           # avatar y nombre del usuario
├── theme/                 # tokens, paletas, StyleProfiles.js, WallpaperSettings
├── components/            # piezas visuales compartidas (StyledSurface, HoverChip)
├── scripts/               # lanzador, reparación, sonidos, lyrics y wallpaper
├── integration/
│   ├── bin/               # kabuto, caparazon-wm, guardián, actualizador, IPC
│   ├── kwin/              # scripts de KWin (ventanas y escritorios)
│   ├── niri/              # dotfile modular de niri (config.d/)
│   ├── systemd/           # unit de usuario caparazon-shell.service
│   ├── theme/             # plantillas y descriptores de accent-theme
│   └── autostart/         # puentes de arranque de sesión
├── assets/
│   ├── fonts/             # tipografía de firma (Great Vibes, OFL)
│   ├── icons/bar/         # iconos SVG de la barra
│   ├── icons/line/        # 76 iconos lineales inspirados en kanjis
│   └── kabuto-logo.svg    # logo del fork: sello de tinta con el kanji 兜 blanco
├── docs/
│   ├── kabuto-branding.md # inventario, rebranding y alias de compatibilidad
│   ├── ambxst-survey.md   # levantamiento de ideas de Ambxst
│   ├── ryoku-survey.md    # levantamiento de ideas de Ryoku
│   ├── style-references.md # referencias de estilos (Ryoku, Ambxst, Ax-Less, M3…)
│   └── screenshots/       # capturas
├── tests/                 # suite pytest (contratos QML, CLI y dotfiles)
├── AGENTS.md              # guía de contribución y estilos de iconos
├── NOTICE / FORK.md       # atribución y procedencia del fork
├── pyproject.toml         # metadatos Python (kabuto-shell)
└── install.sh / install-curl.sh
```

`shell.qml` crea una sola instancia de cada servicio y reparte el estado a las barras y docks de cada monitor. La shell nunca habla con el compositor de forma directa: todo pasa por `caparazon-wm` (`integration/bin/caparazon-wm.py` → `~/.local/bin/caparazon-wm`), que detecta la sesión y despacha a un backend KWin o niri.

### CLI e integración

```bash
kabuto status                  # servicio, shell viva, compositor y configuración
kabuto doctor                  # diagnóstico de dependencias y servicio
kabuto wallpaper set fondo.png # cambia el fondo y extrae su paleta
kabuto style palette oled      # paleta en caliente
kabuto install                 # ejecuta el instalador del repositorio
kabuto logs --lines 50         # journal del servicio

caparazon-wm detect            # kwin | niri
caparazon-wm workspaces        # escritorios (mismo JSON en ambos)
caparazon-wm windows           # ventana activa: appId, título, appIds
caparazon-wm primary-output    # monitor principal
caparazon-wm window-action …   # clic del dock: enfocar / minimizar / restaurar
caparazon-wm monitors          # estado de salidas; --apply persiste cambios
caparazon-wm power-profile     # perfil energético
caparazon-wm brightness        # brillo DDC/CI de monitores externos
caparazon-wm nightlight        # luz nocturna
caparazon-wm screenshot        # captura (niri nativo / spectacle)
caparazon-wm record            # grabación con GPU Screen Recorder (Flatpak)
caparazon-wm icon-theme        # temas de iconos (niri) y sincronía con KDE
caparazon-wm keyboard-layout   # idioma de teclado (niri)
caparazon-wm logout            # cerrar sesión según el compositor
caparazon-wm theme status      # estado del tema automático (JSON)
caparazon-wm kde-theme-sync    # sincroniza temas de KDE con niri y GTK
```

Los watchers (`watch-workspaces`, `watch-windows`) emiten una línea JSON por evento. En KWin los datos viajan por el journal del compositor (`journalctl -f`); en niri, por el `event-stream` del IPC.

### Bucle de desarrollo

Quickshell recarga al guardar:

```bash
quickshell -p ~/Documents/GitHub/kabuto-shell   # o la ruta de tu clon
journalctl --user -f _COMM=quickshell
```

El repositorio es la fuente de verdad: edita y commitea aquí; el instalador respeta una copia existente. Consulta `AGENTS.md` para la guía de contribución, estilos de iconos lineales y convenciones del proyecto.

Tests con pytest (venv en `.venv`, utilidades con `uv`):

```bash
uv run pytest -q                     # suite completa
.venv/bin/pytest tests/test_menus_animacion.py -q   # un archivo
uv run ruff check                    # lint de Python
niri validate -c integration/niri/config.kdl        # dotfile de niri
```

> **Compatibilidad de nombres:** los tests actuales fijan nombres técnicos `caparazon-*` y rutas `~/.config/caparazon` como canónicos; se conservan con alias `kabuto-*` para no romper instalaciones. Ver [`docs/kabuto-branding.md`](docs/kabuto-branding.md).

## Licencia

**GPL-3.0**. Ver [`LICENSE`](LICENSE) (texto completo de la GNU GPL v3) y [`NOTICE`](NOTICE) para la atribución del fork y de los assets de terceros. Kabuto Shell es un fork de [Caparazón Shell](https://github.com/ezku100/caparazon-shell) bajo la misma licencia y se distribuye **sin garantías**, tal como indica la GPL-3.0. Los créditos e inspiraciones están en la sección siguiente.

## Créditos e inspiraciones

Kabuto Shell es un fork de [Caparazón Shell](https://github.com/ezku100/caparazon-shell) (GPL-3.0, `ezku100` y contribuidores), del que hereda la base QML, el estilo y las capturas. Procedencia legal en [`FORK.md`](FORK.md) y [`NOTICE`](NOTICE).

- **Ideas de UX y estilos:** **Ambxst** ([Axenide/Ambxst](https://github.com/Axenide/Ambxst), AGPL-3.0) — batería con anillo y avisos, notificaciones, Configs rápidas, los 9 estilos visuales (colores, degradados, halftone y formas de barra/dock) y el motor de fondos con matugen; **Ryoku** ([Ryoku-dev/ryoku](https://github.com/Ryoku-dev/ryoku), GPL-3.0) — acción «Suspender», estado persistente y sus cuatro lenguajes de diseño (Lithic, Material, Adwaita y Fluent) como inspiración de perfiles; **Ax-Less / NothingLess** ([leriart/Ax-Less](https://github.com/leriart/Ax-Less), proyecto del autor de este fork) — referencia para el crossfade de dos capas y las transiciones de wallpaper; **Matugen** ([InioX/matugen](https://github.com/InioX/matugen), GPL-2.0) — paletas desde imagen. Todo reimplementado sin copiar código; levantamientos y referencias en [`docs/ambxst-survey.md`](docs/ambxst-survey.md), [`docs/ryoku-survey.md`](docs/ryoku-survey.md), [`docs/style-references.md`](docs/style-references.md), [`docs/theme-application-ambxst.md`](docs/theme-application-ambxst.md) y [`docs/theme-application-ryoku.md`](docs/theme-application-ryoku.md).
- **Diseño:** Material 3, Hyprland, NothingOS y el estilo Mamba Negra heredado de Caparazón.
- **Ecosistema y dependencias:** KDE Plasma/KWin, Quickshell (LGPL-3.0), niri, matugen y accent-theme (MIT), Tela Circle y Papirus, Dux Labs; créditos heredados de caelestia-dots/shell, ladybug-me/caelestia-kde y ekremx25/quickshell.
- **Assets:** fuente Great Vibes (SIL OFL 1.1, [`assets/fonts/OFL.txt`](assets/fonts/OFL.txt)), logo [`assets/kabuto-logo.svg`](assets/kabuto-logo.svg) (kanji 兜 en blanco sobre sello de tinta; contorno derivado de Noto Serif CJK JP, SIL OFL 1.1), iconos lineales del fork (GPL-3.0; guía de estilo en `AGENTS.md`) y capturas heredadas (GPL-3.0).

Sin código literal de Ambxst ni Ryoku. Las marcas y proyectos citados pertenecen a sus autores; este fork no está afiliado a ellos.
