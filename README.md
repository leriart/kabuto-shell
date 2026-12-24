<p align="center">
  <img src="assets/kabuto-logo.svg" alt="Logo de Kabuto Shell: casco samurái kabuto negro y magenta" width="132">
</p>

<h1 align="center">Kabuto Shell</h1>

<p align="center">
  <strong>Shell de escritorio Quickshell para KDE Plasma 6 · Wayland y niri (Alpha)</strong><br>
  Fork de <a href="https://github.com/ezku100/caparazon-shell">Caparazón Shell</a> · Conserva su estilo y base · GPL-3.0
</p>

<p align="center">
  <a href="LICENSE"><img alt="Licencia GPL-3.0" src="https://img.shields.io/badge/licencia-GPL--3.0-blue"></a>
  <a href="https://github.com/ezku100/caparazon-shell"><img alt="Fork de Caparazón Shell" src="https://img.shields.io/badge/fork-Caparaz%C3%B3n%20Shell-ff2e8a"></a>
  <img alt="KDE Plasma 6 · Wayland" src="https://img.shields.io/badge/KDE_Plasma-6_%C2%B7_Wayland-1d99f3">
  <img alt="Quickshell 0.3+" src="https://img.shields.io/badge/Quickshell-0.3%2B-41cd52">
  <img alt="Niri: Alpha" src="https://img.shields.io/badge/Niri-Alpha-orange">
  <img alt="SteamOS friendly" src="https://img.shields.io/badge/SteamOS-usuario-1a9fff">
</p>

<p align="center">
  <strong>Español</strong> · <a href="README.en.md">English</a> · <a href="docs/kabuto-branding.md">Plan de rebranding</a> · <a href="FORK.md">Fork y procedencia</a>
</p>

---

## Instalación rápida

```bash
curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell-1/main/install-curl.sh | bash
```

> **Un solo comando para todas las distros KDE** (Debian/Ubuntu, Arch y
> derivadas, Fedora y derivadas, openSUSE, Gentoo, Void, Alpine, SteamOS,
> Bazzite, NixOS…). Clona el fork, detecta tu distro y prepara las
> dependencias; en sistemas inmutables (SteamOS, Bazzite) **no toca el
> sistema**: deja todo el runtime en `~/.local`. Pasa opciones con
> `... | bash -s -- -y` y consulta las variables en
> [Instalación](#9-instalación).
>
> **URL del fork:** `leriart/caparazon-shell-1` es el remoto público actual de
> Kabuto Shell mientras se completa el renombrado a `kabuto-shell`. Si el repo
> se muda, sustituye la URL del `curl` o indica el nuevo origen con
> `KABUTO_REPO_URL`:
>
> ```bash
> curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell-1/main/install-curl.sh \
>   | env KABUTO_REPO_URL=https://github.com/USUARIO/kabuto-shell.git bash
> ```

![Escritorio de Kabuto Shell (base visual heredada de Caparazón Shell) en KDE Plasma: barra flotante y dock](docs/screenshots/01-escritorio.png)

---

## Índice

1. [¿Qué es Kabuto Shell?](#1-qué-es-kabuto-shell)
2. [Inspiraciones, fork y créditos](#2-inspiraciones-fork-y-créditos)
3. [Filosofía y objetivos](#3-filosofía-y-objetivos)
4. [Características](#4-características)
5. [Galería de capturas](#5-galería-de-capturas)
6. [Atajos y control rápido](#6-atajos-y-control-rápido)
7. [Compatibilidad](#7-compatibilidad)
8. [Requisitos y dependencias](#8-requisitos-y-dependencias)
9. [Instalación](#9-instalación)
10. [Personalización y configuración](#10-personalización-y-configuración)
11. [Kabuto Shell para Niri — Alpha](#11-kabuto-shell-para-niri--alpha)
12. [Actualización y mantenimiento](#12-actualización-y-mantenimiento)
13. [Solución de problemas](#13-solución-de-problemas)
14. [Para desarrolladores](#14-para-desarrolladores)
15. [Licencia](#15-licencia)

---

## 1. ¿Qué es Kabuto Shell?

**Kabuto Shell** (`Kabuto-shell`) es un fork de
[Caparazón Shell](https://github.com/ezku100/caparazon-shell): una capa de
interfaz escrita en QML con [Quickshell](https://github.com/quickshell-mirror/quickshell)
para **KDE Plasma 6 en Wayland** (y con implementación **Alpha** para
[niri](https://github.com/YaLTeR/niri)). Incluye barra flotante, dock
inteligente con agrupación de ventanas, menú central de aplicaciones, menú
secundario con paneles (calendario, música, monitor del sistema, ajustes
rápidos y configuración), notificaciones, tema dinámico Material 3 y
herramientas de sistema en un solo proyecto.

**No sustituye KDE Plasma**: KWin y los servicios de Plasma (energía,
pantallas, atajos globales, acento de color) siguen siendo el motor. Kabuto
aporta la interfaz, las animaciones y una experiencia coherente encima,
conservando el estilo y la base del proyecto original y ampliando opciones de
forma progresiva.

El objetivo: instalar, reiniciar la sesión y tener un escritorio moderno sin
configurar widget a widget.

> **Nota de compatibilidad:** el proyecto se está rebautizando a Kabuto Shell,
> pero los identificadores técnicos de Caparazón (`caparazon-wm`,
> `caparazon-shell.service`, `~/.config/caparazon`, variables `CAPARAZON_*`,
> etc.) se mantienen para no romper instalaciones existentes. El inventario
> completo y los alias instalados (`kabuto-wm`, `kabuto-shell`, `kabuto-shell-ipc`,
> `kabuto-shell.service`, `KABUTO_*`) están
> en [`docs/kabuto-branding.md`](docs/kabuto-branding.md); la procedencia legal
> del fork está en [`FORK.md`](FORK.md) y [`NOTICE`](NOTICE).

## 2. Inspiraciones, fork y créditos

Kabuto Shell no parte de cero: es un **fork directo de Caparazón Shell** y
reutiliza su base con atribución. Además, varias decisiones de UX y de
lenguaje visual se inspiran en otros proyectos. Esta tabla distingue con
honestidad qué es código heredado, qué son ideas reimplementadas o
pendientes, qué son dependencias externas y qué assets de terceros hay en el
repositorio.

| Fuente | Tipo de relación | Qué aporta / de dónde viene | Atribución y licencia |
| --- | --- | --- | --- |
| **Caparazón Shell** ([ezku100/caparazon-shell](https://github.com/ezku100/caparazon-shell)) | **Upstream / base del fork** | Arquitectura QML, barra, dock, menús, tema Material 3, scripts de integración, instalador, documentación y capturas originales. Kabuto conserva su estilo y base y añade marca, documentación y mejoras del fork | Código original de `ezku100` y contribuidores; **GPL-3.0**. Ver [`NOTICE`](NOTICE) y [`FORK.md`](FORK.md) |
| **Ambxst** ([Axenide/Ambxst](https://github.com/Axenide/Ambxst)) | **Ideas de UX reimplementadas parcialmente / catálogo futuro** | Inspiración para el indicador de batería con anillo y avisos de batería baja (20 % / 10 %), el chip de notificaciones que asoma cuando la barra auto-ocultada se aparta y su animación, el perfil energético, el historial persistente de notificaciones con acciones y «no molestar», Wi-Fi con contraseña/olvidar, Bluetooth emparejar/olvidar, mezclador por aplicación, protección auditiva y pulsación larga táctil. El resto de ideas (modo juego, editor de mosaicos, widgets…) está en [`docs/ambxst-survey.md`](docs/ambxst-survey.md). Los avisos siguen apareciendo en la barra, **sin toast superpuesto**, por decisión de diseño | **AGPL-3.0**. **Sin copia literal de código**: solo se reimplementan patrones/ideas con QML y arquitectura propios |
| **Ryoku** ([Ryoku-dev/ryoku](https://github.com/Ryoku-dev/ryoku)) | **Inspiración de UX / catálogo futuro** | Levantamiento completo en [`docs/ryoku-survey.md`](docs/ryoku-survey.md) (centro de notificaciones, búsqueda en Configs, widgets, notas, lanzador con `qalc`/`fd`, portapapeles, escenas, modo juego, OSDs…). De momento se portó el patrón de **«Suspender»** en el menú de sesión y se tomaron ideas para el estado persistente/acciones de notificaciones; el resto queda documentado como propuestas, no como features anunciadas | **GPL-3.0**. Solo inspiración de ideas/arquitectura; sin código copiado |
| **Material 3** (Material Design 3) | **Inspiración de diseño** | Sistema de color dinámico, superficies tonales, formas y jerarquía visual adoptada por el tema de la shell y por los cinco estilos de color | Lenguaje de diseño de Google; no se distribuye código de Material 3 |
| **Hyprland** | **Inspiración estética/UX** | Referencia visual de escritorios dinámicos y ligeros (barras flotantes, docks que se ocultan, foco en el contenido). Kabuto **no** es un plugin de Hyprland ni depende de él | Proyecto externo; sin código ni dependencia |
| **NothingOS** | **Inspiración estética** | Referencia de minimalismo, monocromo y jerarquía limpia de iconos/indicadores, compatible con los estilos Ghost, OLED y Mamba Negra | Proyecto/marca externa; sin código ni assets copiados |
| **Mamba Negra** | **Estilo propio del proyecto** | Uno de los cinco estilos de color integrados (superficies OLED puras con acentos saturados), inspirado en la estética oscura de alto contraste. Heredado de la base Caparazón | Estilo definido en `theme/` y plantillas de `accent-theme` del proyecto; GPL-3.0 |
| **KDE Plasma / KWin** | **Plataforma y dependencia externa** | Motor de escritorio: compositor, KGlobalAccel (atajo Meta), Solid, kscreen, portales, temas de sonido XDG, KWin scripting y `kdeglobals` | Proyecto KDE; licencias propias. Kabuto se integra con él, no lo modifica |
| **Quickshell** ([quickshell-mirror/quickshell](https://github.com/quickshell-mirror/quickshell)) | **Motor QML externo** | Ejecuta toda la shell (`shell.qml`, ventanas de capa, servicios Quickshell, IPC) | Proyecto externo (LGPL-3.0); dependencia, no se incluye en el repo |
| **matugen** ([WillPower3309/matugen](https://github.com/InioX/matugen)) y **accent-theme** ([ezku100/accent-theme](https://github.com/ezku100/accent-theme)) | **Motor de tema externo** | `matugen` genera paletas Material 3 desde el acento de KDE; `accent-theme` orquesta plantillas, vigila cambios y escribe paletas de la shell y de apps | Proyectos externos; `accent-theme` de `ezku100` (MIT). Se clonan/instalan, no se copian al repo |
| **niri** ([YaLTeR/niri](https://github.com/YaLTeR/niri)) | **Compositor alternativo (Alpha)** | Implementación alternativa mediante `niri msg --json` y dotfile modular en `integration/niri/` | Proyecto externo; dependencia opcional |
| **Tela Circle** y **Papirus** | **Temas de iconos externos** | Temas de iconos recomendados y extraídos por el bootstrap de SteamOS (`Tela-circle-black-dark`, `Papirus-Dark`, `Papirus-Light`) | Proyectos externos; no se incluyen sus iconos en el repo |
| **caelestia-dots/shell** y **ladybug-me/caelestia-kde** | **Crédito heredado del upstream** | Ideas adaptadas que ya venían acreditadas en Caparazón Shell | Créditos originales de Caparazón Shell; licencias de sus proyectos |
| **ekremx25/quickshell** | **Crédito heredado del upstream** | Inspiración para el dock y la gestión de ventanas | Licencia MIT (según créditos originales de Caparazón) |
| **Dux Labs** ([duxlabs-dev/dux-repo](https://github.com/duxlabs-dev/dux-repo)) | **Distribución de paquetes** | Repositorio para instalar `niri`, `quickshell` y `matugen` en Debian/Ubuntu vía OBS/PPA | Infraestructura de terceros; no es código del proyecto |
| **Great Vibes** (`assets/fonts/GreatVibes-Regular.ttf`) | **Asset de terceros incluido** | Tipografía de firma usada en la interfaz | Copyright 2015 The Great Vibes Pro Project Authors; **SIL OFL 1.1**, texto en [`assets/fonts/OFL.txt`](assets/fonts/OFL.txt) |
| **Logo de Kabuto** (`assets/kabuto-logo.svg`) | **Asset original del fork** | Casco samurái kabuto estilizado en negro y magenta | Creado para Kabuto Shell; **GPL-3.0** |
| **Capturas** (`docs/screenshots/`) | **Assets heredados** | Capturas de la base Caparazón Shell que se conservan como documentación; se actualizarán cuando el rebranding visual esté completo | Proceden del proyecto upstream; **GPL-3.0** |

**Resumen de autoría:**

- **Código heredado y modificaciones del fork:** QML, Python y Bash de
  Caparazón Shell más los cambios de Kabuto Shell, bajo **GPL-3.0**.
- **Ideas de terceros:** Ambxst y Ryoku se citan como inspiración; no se ha
  copiado código suyo. Cualquier adaptación futura debe ser reimplementación
  propia respetando la GPL-3.0 de Kabuto y sin mezclar código incompatible.
- **Marcas y proyectos citados:** pertenecen a sus respectivos autores; este
  fork es no oficial y no está afiliado a ellos.

Gracias también a las comunidades de KDE, Quickshell, niri y a quienes
mantienen el proyecto original del que parte este fork.

## 3. Filosofía y objetivos

- **Complementaria, no sustituta.** Se apoya en Plasma; todo el contacto con
  el compositor pasa por `caparazon-wm` (el CLI conserva su nombre por
  compatibilidad; el instalador crea el alias equivalente `kabuto-wm`).
- **Experiencia unificada.** Barra, dock, menús, avisos y paneles comparten
  tokens de diseño, animaciones y comportamiento.
- **Dinámica por defecto.** La paleta Material 3 sale del acento de KDE y se
  recarga en caliente.
- **Lista para usar.** El instalador deja la shell arrancando con la sesión,
  registra el atajo global e instala el tema dinámico.
- **Honestidad técnica.** Cada dependencia está documentada, incluidas las
  opcionales de cada función, y cada inspiración se acredita con su
  procedencia.
- **Evolución sin rupturas.** Las mejoras y el rebranding se hacen con alias
  de compatibilidad para que una instalación existente siga funcionando.

## 4. Características

### Barra flotante

- **Origen**: nace del borde superior (o inferior) con curvas cóncavas, sombra
  difusa y un 88 % del ancho del monitor; se adapta sola a pantallas estrechas.
- Reloj con calendario, avisos efímeros de notificaciones y de cambio de
  canción, bandeja del sistema plegable (con estado recordado), pager de
  escritorios virtuales en números kanji, icono y nombre de la app enfocada,
  anillos de CPU/RAM/GPU/swap/red con tooltips, selector de perfil energético,
  estado de red y Bluetooth, y control de volumen.
- Posición configurable: arriba o abajo, por monitor. En modo dinámico se
  oculta sola cuando una ventana se acerca a su borde, reaparece en un
  escritorio despejado y el puntero en el filo la revela al instante.
- Batería con anillo de carga, icono y avisos al 20 % / 10 %; el detalle sale
  en el tooltip (idea inspirada en Ambxst).

### Smart Dock

- **Contenido**: apps ancladas y ventanas abiertas agrupadas por aplicación,
  con contador de instancias y menú contextual al clic derecho: abrir nueva
  ventana, anclar/desanclar y las acciones del `.desktop`.
- Un clic enfoca la ventana; el siguiente la minimiza; si estaba minimizada la
  restaura.
- Inteligente: visible en un escritorio sin ventanas cerca, se oculta solo si
  una ventana se acerca o se mueve junto a su borde, y sale al acercar el
  puntero al filo donde vive. Puede pasarse a **anclado** (siempre visible,
  reservando franja) desde Configs.
- Vive en cualquiera de los cuatro bordes; en los laterales pasa a columna con
  la tarjeta de música compacta.

### Menú central de aplicaciones

- **Buscador** con categorías, historial de uso, emojis y búsqueda de
  archivos.
- Navegable con flechas y `Enter`; `Esc` cierra o limpia.
- Clic derecho sobre una app: menú flotante con acciones, **anclar al dock** y
  **ocultar app** (`Ctrl+H` la trae de vuelta).
- Historial del portapapeles integrado.
- Atajo global en Plasma: la tecla **Meta** lo abre y lo cierra.

### Menú secundario y ajustes rápidos

Un segundo panel con pestañas (clic en el reloj o atajo) que incluye:

- **Calendario**: eventos de Google Calendar en solo lectura vía dirección
  iCal secreta (sin OAuth), con recurrencias, caché sin conexión e historial
  de notificaciones en la sesión.
- **Música**: carátula, título, artista y controles del reproductor MPRIS
  activo; cambio de reproductor con la rueda; modo compacto con vinilo y
  espectro de audio en vivo; visualizador de fondo (barras, ondas o barras
  sólidas) en el cuarto inferior del monitor principal.
- **Monitor del sistema**: gráficas históricas de CPU/RAM/GPU/swap/red,
  temperatura y modelo de CPU.
- **Configs de Kabuto Shell** (el identificador interno sigue siendo
  `caparazon`): escala de la interfaz, estilos de color, posiciones de barra y
  dock, opciones de música, actualizaciones y más.
- **Configs rápidas**: Wi-Fi (conectar redes seguras con contraseña y olvidar
  redes guardadas), Bluetooth (emparejar y olvidar dispositivos), dispositivos
  de audio con mezclador de volumen por aplicación y protección auditiva
  (limita subidas bruscas de volumen), brillo de monitores externos, luz
  nocturna, capturas de pantalla, grabación de pantalla, perfil energético,
  tarjeta de perfil con clima y frase del día, «no molestar» y «mantener
  despierto».
- **Niri configs** (solo en sesión niri): monitores, ventanas, teclado y
  comportamiento del compositor.

### Tema dinámico Material 3

- **Paleta**: sale del acento de KDE mediante
  [matugen](https://github.com/InioX/matugen) y el motor
  [`accent-theme`](https://github.com/ezku100/accent-theme), y se recarga en
  caliente.
- Cinco estilos de color listos para usar: **Material**, **OLED**, **Perla**
  (claro), **Ghost** y **Mamba Negra**; se cambian en vivo desde Configs.
- Tintado coherente de iconos según la superficie de cada estilo.

### Notificaciones y sonido

- **Servidor de notificaciones**: la shell actúa como servidor
  (`org.freedesktop.Notifications`): los avisos aparecen como chip junto al
  reloj y se van solos; con la barra auto-oculta, el chip se asoma con
  animación tipo Ambxst.
- Historial de notificaciones persistente (últimas 50) en el panel de
  calendario, con acciones de la notificación activa, limpieza y estado «no
  molestar» / «mantener despierto» persistentes entre reinicios.
- Sonidos de evento con los temas de sonido estándar de KDE (XDG sound
  theme), con interruptor y volumen propios para las notificaciones.

### Integración con el sistema

- **Energía**: indicador de batería (UPower) con anillo de carga y avisos al
  20 % / 10 %; al pulsarlo abre Configs rápidas. El perfil energético
  (ahorro/equilibrado/rendimiento) se cambia al pulsar o rodar sobre su chip,
  con `steamosctl` en SteamOS, Solid de KDE en Plasma o power-profiles-daemon
  en niri. Inspirado en Ambxst.
- **Pantallas**: monitor principal, ajustes de monitores (niri), brillo de
  monitores externos vía DDC/CI y luz nocturna.
- **Ventanas**: enfocar, minimizar, restaurar, mover entre escritorios y
  estilos de ventana según el compositor.
- **Escritorios virtuales**: pager por pantalla con halo del activo y marca de
  ocupados.
- **Multi-monitor**: barra y dock por pantalla, con interruptores
  independientes para principal y secundarios.
- **Sesión**: bloquear, cerrar sesión, suspender, reiniciar y apagar desde el
  menú de sesión, con despedida en japonés letra a letra antes de ejecutar.
  La acción «Suspender» está inspirada en Ryoku.

### Herramientas incluidas

- `caparazon-wm`: CLI único de contacto con el compositor (KWin o niri), que
  también expone subcomandos para diagnósticos y scripts.
- Actualizador integrado con aviso visual y actualización en caliente.
- Guardián del render que reinicia la shell si el driver gráfico pierde el
  contexto GL, y un script de reparación del arranque.
- Control por IPC de los menús desde la terminal o atajos.

## 5. Galería de capturas

> Capturas de la base visual heredada de Caparazón Shell en KDE Plasma con el
> estilo Material activo. Se conservan las rutas originales; se actualizarán
> cuando el rebranding visual de Kabuto esté completo.

### Escritorio

![Escritorio completo en KDE Plasma](docs/screenshots/01-escritorio.png)

### Menú central de aplicaciones

![Menú central abierto con el buscador y categorías](docs/screenshots/02-menu-central.png)

### Smart Dock

![Dock con menú contextual de una app agrupada](docs/screenshots/03-dock-contextual.png)

### Ajustes rápidos

![Panel de ajustes rápidos](docs/screenshots/04-ajustes-rapidos.png)

### Calendario

![Panel de calendario](docs/screenshots/05-calendario.png)

### Música

Modo compacto:

![Panel de música en modo compacto](docs/screenshots/06-musica-compacto.png)

Modo normal:

![Panel de música en modo normal](docs/screenshots/06-musica-normal.png)

### Monitor del sistema

![Monitor del sistema con las gráficas históricas](docs/screenshots/07-monitor-sistema.png)

### Configs

![Panel Configs de Kabuto Shell (base Caparazón Shell)](docs/screenshots/08-configs.png)

## 6. Atajos y control rápido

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

Si la tecla **Meta** sigue abriendo el lanzador de Plasma, consulta
[Atajo global manual en KDE](#9-instalación).

### niri (Alpha)

Vienen en `integration/niri/config.d/70-binds.kdl` (se muestran los atajos de
la shell y los más usados):

| Atajo | Acción |
| --- | --- |
| `Mod+Space` | Menú central de aplicaciones (`Mod+D` maximiza la columna) |
| `Mod+Shift+C` | Calendario (menú secundario) |
| `Mod+Shift+A` | Panel de música |
| `Mod+Shift+M` | Monitor del sistema |
| `Mod+Shift+S` | Configs de Kabuto Shell |
| `Mod+Shift+E` | Menú de sesión |
| `Mod+Shift+P` | Apagar los monitores |
| `Mod+Q` | Cerrar la ventana activa |
| `Mod+F` / `Mod+A` | Pantalla completa / ventana flotante |
| `Mod+1` … `Mod+9` | Ir al escritorio N |
| `Mod+Shift+1` … `Mod+Shift+9` | Mover la ventana al escritorio N |
| `Mod+←` `→` `↑` `↓` | Mover la ventana (orientación invertida a propósito) |
| `Mod+Ctrl+←` `→` `↑` `↓` | Mover solo el foco |
| `Mod+H` `J` `K` `L` | Foco estilo vim (columnas/ventanas) |
| `Mod+Return` | Terminal (`kitty`) |
| `Mod+E` | Archivos (`Dolphin`) |
| `Mod+O` | Vista general de niri |
| `Mod+Shift+/` | Overlay de atajos |
| `Mod+Comma` / `Mod+Period` | Consumir/expulsar ventana en columna |

### Control por IPC (terminal o scripts)

Los menús se abren desde la terminal o scripts con `caparazon-shell-ipc` o su
alias `kabuto-shell-ipc`:

```bash
caparazon-shell-ipc menu2 open configs     # Configs de Kabuto Shell
caparazon-shell-ipc menu toggle            # menú central
caparazon-shell-ipc power toggle           # menú de sesión
```

Otros comandos útiles de diagnóstico están en
[Para desarrolladores](#14-para-desarrolladores).

## 7. Compatibilidad

Kabuto Shell hereda **dos implementaciones** dentro del mismo proyecto:

| Implementación | Compositor | Estado |
| --- | --- | --- |
| Kabuto Shell para KDE Plasma | KWin (Plasma 6, Wayland) | **Principal** |
| Kabuto Shell para Niri | niri ≥ 26.04 | **Alpha** (en desarrollo) |

Distribuciones de referencia:

| Distribución | Base | KDE Plasma | Niri |
| --- | --- | --- | --- |
| [Soplos Linux](https://soploslinux.com/) (Tyson) | Debian Testing | Probada | Probada |
| Otras Debian Testing con Plasma 6 | Debian Testing | Potencialmente compatible | Potencialmente compatible |
| [PikaOS](https://www.pikaos.com/) 4 | Debian Sid | Probada | Probada |
| Otras Debian Sid con Plasma 6 | Debian Sid | Potencialmente compatible | Potencialmente compatible |
| [Kubuntu 26.10](https://kubuntu.org/) | Ubuntu 26.10 | Probada | Probada |
| Otras Ubuntu 26.10 con Plasma 6 | Ubuntu 26.10 | Potencialmente compatible | Potencialmente compatible |
| Arch / CachyOS / EndeavourOS / Manjaro | Arch (`pacman`, quickshell en `[extra]`) | Potencialmente compatible | Potencialmente compatible |
| Fedora KDE (≥44 oficial; antes COPR) / Nobara / Rocky | Fedora (`dnf`) | Potencialmente compatible | Potencialmente compatible |
| openSUSE Tumbleweed | openSUSE (`zypper`) | Potencialmente compatible | Potencialmente compatible |
| Gentoo / Void / Alpine | `emerge` / `xbps` / `apk` | Potencialmente compatible | Potencialmente compatible |
| [SteamOS](https://store.steampowered.com/steamos) (Desktop Mode) | Inmutable (Arch/Holo) — runtime en `~/.local` | Potencialmente compatible | — |
| [Bazzite](https://bazzite.gg/) (KDE) | Fedora Atomic inmutable — runtime vía Homebrew/`~/.local` | Potencialmente compatible | — |
| NixOS | Sin gestor imperativo (home-manager) | Potencialmente compatible | Potencialmente compatible |

- **Probada**: la shell se instala y ejecuta en esa base tal como documenta
  este README.
- **Potencialmente compatible**: cumple los requisitos (Qt 6, Quickshell 0.3+,
  Plasma 6 o niri 26.04) pero no se ha verificado de primera mano.

Requiere Plasma 6 sobre Wayland (usa KWin, KGlobalAccel, Solid y kscreen). No
soporta Plasma 5 ni X11.

## 8. Requisitos y dependencias

### Requisitos previos

- **KDE Plasma 6 sobre Wayland** (implementación principal) o **niri ≥ 26.04**
  (implementación Alpha). No funciona en sesiones X11.
- **Quickshell 0.3 o superior**: el motor que ejecuta la shell.
- Arquitectura x86_64 (la que usan los paquetes externos referenciados).

### Dependencias principales

Necesarias para ejecutar correctamente la shell en cualquier implementación.

| Herramienta | Paquete APT | Para qué se usa |
| --- | --- | --- |
| `quickshell` | `quickshell` | Motor QML: ejecuta toda la shell |
| Módulos QML de Qt | `qml6-module-qtquick-effects`, `qml6-module-qtquick-layouts`, `qml6-module-qtquick-shapes` | Efectos (`MultiEffect`, sombras y cristal), layouts y formas (`Shape` del dock). `quickshell` **no** los arrastra como dependencia |
| `python3` | `python3` | Calendario de Google (`gcal.py`), espectro (`spectrumfeed.py`), historial de portapapeles, demonio de escritorios |
| `bash` / `coreutils` / `sed` / `awk` | ya presentes en cualquier sistema | Scripts internos (lanzador, monitor de recursos, lanzamiento de apps) |
| Fuentes del tema | `fonts-noto-core` (Noto Sans Display, Noto Serif) y `fonts-noto-cjk` (Noto Sans CJK JP) | Tipografía de la interfaz y kanjis del pager y despedidas |

<details>
<summary><strong>Dependencias funcionales</strong> (sin ellas la shell arranca, pero la función asociada no trabaja)</summary>

| Herramienta | Paquete APT | Funcionalidad que habilita | Implementación |
| --- | --- | --- | --- |
| `qdbus6` | `qdbus-qt6` | Perfil energético con Solid, cierre de sesión, arranque del puente de escritorios | Plasma (y detección en niri) |
| `dbus-monitor` | `dbus-bin` | Vigilancia de cambios de escritorios para el puente KWin | Ambas |
| `gdbus` | `libglib2.0-bin` | Acciones de ventana de KWin y aplicación del atajo global en caliente | Plasma |
| `kscreen-doctor` | `libkscreen-bin` | Monitor principal y estado de pantallas | Plasma |
| `kreadconfig6` / `kwriteconfig6` | `libkf6config-bin` | Lectura del acento y tema de KDE, sincronización de temas, luz nocturna de KWin | Plasma (y sincronía en niri) |
| `kbuildsycoca6` | `libkf6service-bin` | Refresco de la caché de apps tras registrar el atajo; snippet de arranque de niri | Ambas |
| `wl-paste` | `wl-clipboard` | Historial del portapapeles (`wl-paste --watch`) | Ambas |
| `matugen` | `matugen` (repo de Dux Labs en Debian/Ubuntu; ver [Instalación](#9-instalación)) | Genera las paletas Material 3 del tema dinámico | Plasma (motor `accent-theme`); en niri la shell usa su paleta de reserva |
| `inotifywait` | `inotify-tools` | Vigilante del motor de tema `accent-theme` | Plasma |
| `flock` | `util-linux` | Bloqueo del actualizador y del escritor del historial | Ambas |
| `git` | `git` | Clonar/actualizar el motor `accent-theme` y el propio actualizador | Ambas |
| `python3-dateutil` | `python3-dateutil` | Expansión de recurrencias del calendario (reglas semanales/mensuales, `EXDATE`) | Ambas |
| `python3-gi` | `python3-gi` | Demonio de escritorios (`ezku-desktops-daemon.py` usa PyGObject/GLib) | Ambas |
| `curl` | `curl` | Clima (Open-Meteo) y geolocalización por IP en el panel de perfil | Ambas |
| `cava` | `cava` | Espectro de audio del modo compacto de Música (`spectrumfeed.py` lee su FIFO) | Ambas |
| `mpv` | `mpv` | Sonidos de notificación y eventos (temas de sonido XDG/KDE) | Ambas |
| `ddcutil` | `ddcutil` | Brillo de monitores externos por DDC/CI | Ambas |
| `flatpak` | `flatpak` | Grabación de pantalla: `caparazon-wm` lanza GPU Screen Recorder desde Flathub (`flatpak install flathub com.dec05eba.gpu_screen_recorder`) | Ambas |
| `playerctl` | `playerctl` | Teclas multimedia (`XF86AudioPlay/Next/Prev`) del bloque `binds` de niri | Niri |
| `powerprofilesctl` | `power-profiles-daemon` | Perfil energético cuando la sesión no es Plasma | Niri (en Plasma lo lleva Solid) |
| `wlsunset` | `wlsunset` | Luz nocturna fuera de KWin | Niri |
| `xdg-user-dir` | `xdg-user-dirs` | Carpetas de destino de grabaciones y capturas | Ambas |
| `spectacle` | `kde-spectacle` | Capturas de pantalla (en niri se usa la captura nativa del compositor) | Plasma (incluido en Plasma; instala solo si tu sesión es mínima) |

</details>

<details>
<summary><strong>Dependencias de integración</strong> (comunican la shell con KDE Plasma, KWin y el escritorio)</summary>

| Componente | Paquete APT | Para qué |
| --- | --- | --- |
| KWin + Plasma 6 | `plasma-workspace` (sesión Plasma) | Compositor, KGlobalAccel (atajo global `Meta`), servicios de energía, acento de color |
| `kwin` scripting | incluido en KWin | Scripts `KWinActiveTitle.js`, `KWinWindowAction.js` y `ezkudesktops` que publica ventanas, escritorios y acciones |
| Polkit agent de KDE | `polkit-kde-agent-1` | Diálogos de autenticación con el estilo de Plasma (el dotfile de niri arranca `plasma-polkit-agent.service`) |
| PipeWire + WirePlumber | `pipewire`, `wireplumber` | Audio: medidores de volumen, dispositivos, audio de la grabación |
| NetworkManager | `network-manager` | Panel de red y Wi-Fi de la shell (`Quickshell.Networking`) |
| BlueZ | `bluez` | Panel de Bluetooth (`Quickshell.Bluetooth`) |
| Portales XDG | Plasma: `xdg-desktop-portal-kde` (incluido) · Niri: `xdg-desktop-portal-gnome` | Selector de archivos, impresión, capturas y permisos de las apps |

</details>

<details>
<summary><strong>Dependencias opcionales</strong> (solo para funciones concretas)</summary>

| Herramienta | Paquete APT | Función opcional |
| --- | --- | --- |
| `wtype` | `wtype` (no está en Debian; alternativa abajo) | Pegar el emoji elegido directamente en la app enfocada (niri expone el protocolo de teclado virtual). Sin él (o sin la alternativa), el emoji queda copiado al portapapeles |
| `ydotool` | `ydotool` | Alternativa a `wtype` para pegar el emoji en KWin, que no expone ese protocolo |
| `steam`, `dolphin`, `flatpak`/Zen Browser, `waydroid` | según app | Anclajes de ejemplo del dock por defecto; el dock funciona con cualquier `.desktop` |
| `xdg-desktop-portal-gnome` + `gnome-keyring` | mismos paquetes | Portal de escritorio y llavero en sesiones niri (ver [sección Niri](#11-kabuto-shell-para-niri--alpha)) |
| `waywallen-layer-shell` | binario externo (release) | Fondo de pantalla animado de Waywallen en niri (ver [sección Niri](#11-kabuto-shell-para-niri--alpha)) |

</details>

`wtype` no tiene paquete en Debian/Ubuntu; se compila desde
[wtype en GitHub](https://github.com/atx/wtype). Sin él, el emoji se copia al
portapapeles.

## 9. Instalación

### 9.1 Un solo comando (curl) — todas las distros

```bash
curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell-1/main/install-curl.sh | bash
```

El script `install-curl.sh`:

- clona (o actualiza) el fork en `~/.local/share/caparazon-shell` —o descarga
  el tarball si no hay `git`—;
- detecta la distro y la familia (Debian/Ubuntu, Arch y derivadas, Fedora y
  derivadas, openSUSE, Gentoo, Void, Alpine, SteamOS, Bazzite, NixOS…);
- instala las dependencias que falten con el gestor correcto (`apt`/`pacman`/
  `dnf`/`zypper`/`emerge`/`xbps`/`apk`), sin tocar el sistema en inmutables;
- ejecuta `install.sh` con los argumentos que le pases.

Para pasar opciones al instalador: `... | bash -s -- -y`. Para apuntar a otro
fork/rama o cambiar el destino de la descarga:

```bash
curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell-1/main/install-curl.sh \
  | env KABUTO_REPO_URL=https://github.com/USUARIO/kabuto-shell.git \
        KABUTO_TARBALL_URL=https://github.com/USUARIO/kabuto-shell/archive/refs/heads/main.tar.gz \
        KABUTO_HOME="$HOME/.local/share/kabuto-shell" \
        bash -s -- -y
```

Variables aceptadas por `install-curl.sh`: `KABUTO_REPO_URL` /
`CAPARAZON_REPO_URL`, `KABUTO_TARBALL_URL` / `CAPARAZON_TARBALL_URL`,
`KABUTO_HOME` / `CAPARAZON_HOME` (destino del clon; por defecto
`~/.local/share/caparazon-shell` por compatibilidad), `CAPARAZON_STEAMOS_SYSTEM=1`
(autoriza `pacman` en SteamOS; no recomendado), y las variables de
`install.sh` que se listan en [9.4](#94-opciones-y-variables). El instalador
curl conserva el prefijo de log `[kabuto]`.

> **Sobre la URL del fork:** `leriart/caparazon-shell-1` es el remoto público
> actual del fork; `kabuto-shell` todavía no existe como repo público. Cuando
> el repo se renombre o se publique en otra URL, sustituye la URL del `curl`
> (y `KABUTO_REPO_URL` si usas una copia intermedia). En el repo local el
> instalador también se puede ejecutar directamente; ver [9.2](#92-instalación-manual-desde-el-clon).

**SteamOS y Bazzite** tienen su protocolo propio (raíz inmutable,
actualizaciones atómicas): el runtime se deja en tu espacio de usuario y
persiste. En SteamOS se extraen los paquetes del propio repositorio de SteamOS
(`quickshell`, `matugen`, `inotify-tools`, `wl-clipboard`, `python-dateutil`,
`mpv`, `cava` y `papirus-icon-theme`) dentro de `~/.local`, sin sudo y sin
compilar. Lee
[Instalación en SteamOS](#98-steamos-y-bazzite--que-no-se-borre-nada) antes de
ejecutar nada ahí.

### 9.2 Instalación manual desde el clon

```bash
# Fork actual de Kabuto Shell
git clone https://github.com/leriart/caparazon-shell-1.git
cd caparazon-shell-1
./install.sh

# O, si prefieres el upstream original de Caparazón Shell:
# git clone https://github.com/ezku100/caparazon-shell.git
```

Si ya tienes un clon local (por ejemplo en `~/Projects/caparazon-shell`), basta
con entrar en él y ejecutar `./install.sh`.

### 9.3 Qué hace el instalador

1. Comprueba `quickshell` y `python3-dateutil`; si faltan, indica el `apt`
   exacto.
2. Copia la shell a `~/.config/quickshell/caparazon` (ruta de compatibilidad;
   reutiliza la copia existente si el arranque ya apunta a ella).
3. Instala el servicio de usuario `caparazon-shell.service`, que arranca con
   la sesión y reinicia la shell si cae. El lanzador
   (`scripts/caparazon-shell`) aplica la escala y el entorno de sesión.
4. Instala en `~/.local/bin` (`caparazon-wm`, `caparazon-shell-ipc`,
   `caparazon-shell-path`, guardián, actualizador, demonio `ezku-desktops`) y
   el script de KWin `ezkudesktops`.
5. Registra el atajo global **Meta** en `kglobalshortcutsrc` (mueve el
   lanzador de Plasma a `Alt+F1`). En niri los atajos van en el bloque `binds`.
6. Clona el motor [`accent-theme`](https://github.com/ezku100/accent-theme),
   registra las plantillas de los cinco estilos, genera las paletas y valida
   que no falte ningún token. En niri se salta y la shell usa su paleta de
   reserva.
7. Pregunta antes de copiar el dotfile de niri (solo si
   `~/.config/niri/config.kdl` no existe). En Plasma responde `n`.
8. Instala el actualizador automático (`~/.config/caparazon/update.conf`).

### 9.4 Opciones y variables

```bash
./install.sh                # instala (pregunta antes de copiar el dotfile de niri)
./install.sh -y             # instala sin preguntar (acepta el dotfile de niri)
CAPARAZON_ASSUME_YES=1 ./install.sh   # equivalente, no interactivo
./install.sh desinstalar    # quita todo lo que instaló
./install.sh help           # ayuda
```

| Variable | Efecto |
| --- | --- |
| `CAPARAZON_ASSUME_YES=1` | Equivale a `-y` (no pregunta) |
| `CAPARAZON_COMPOSITOR=kde\|niri` | Fuerza la detección de sesión |
| `CAPARAZON_SKIP_DEPS=1` | No instala dependencias; solo avisa |
| `CAPARAZON_ALLOW_UNSUPPORTED=1` | Continúa en entornos no soportados bajo tu responsabilidad |
| `CAPARAZON_STEAMOS_SYSTEM=1` | En SteamOS autoriza paquetes con `pacman` (no recomendado: se pierden en updates) |
| `CAPARAZON_STEAMOS_BOOTSTRAP=0` / `CAPARAZON_USER_BOOTSTRAP=0` | Salta el bootstrap de usuario en sistemas inmutables |
| `CAPARAZON_QUICKSHELL_REF` / `CAPARAZON_MATUGEN_VERSION` | Fija versión/rama a compilar o descargar en el bootstrap |
| `ACCENT_THEME_REPO` / `ACCENT_THEME_SOURCE` | Apuntan a otro repo/copia del motor de tema |
| `CAPARAZON_HOME` / `KABUTO_HOME` | Destino del clon en `install-curl.sh` (por defecto `~/.local/share/caparazon-shell`) |
| `KABUTO_REPO_URL` / `KABUTO_TARBALL_URL` | Origen alternativo del repo/tarball en `install-curl.sh` |

### 9.5 Dependencias por distribución (KDE Plasma)

Los paquetes comunes de KDE/Plasma suelen venir con el escritorio; estas
recetas cubren instalaciones mínimas. El instalador curl automatiza el mismo
propósito en el resto de familias.

<details>
<summary><strong>Debian Testing (Soplos Linux y derivadas)</strong></summary>

```bash
# 1) Repositorio de Dux Labs (aporta matugen)
sudo install -dm755 /etc/apt/keyrings
curl -fsSL https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/Release.key \
  | gpg --dearmor | sudo tee /etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg >/dev/null
echo 'deb [signed-by=/etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg] https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/ /' \
  | sudo tee /etc/apt/sources.list.d/dux-repo.list

# 2) Flathub (grabación de pantalla)
sudo apt install -y flatpak
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# 3) Todo lo que necesita Kabuto Shell en KDE Plasma
sudo apt update
sudo apt install -y \
  quickshell \
  qml6-module-qtquick-effects qml6-module-qtquick-layouts qml6-module-qtquick-shapes \
  qdbus-qt6 dbus-bin libglib2.0-bin libkscreen-bin libkf6config-bin libkf6service-bin \
  wl-clipboard python3 python3-dateutil python3-gi matugen \
  inotify-tools util-linux git curl xdg-utils xdg-user-dirs procps \
  ddcutil cava mpv flatpak \
  network-manager bluez pipewire wireplumber \
  fonts-noto-core fonts-noto-cjk

# 4) Grabadora de pantalla (Flatpak)
flatpak install -y flathub com.dec05eba.gpu_screen_recorder
```

</details>

<details>
<summary><strong>Debian Sid (PikaOS y derivadas)</strong></summary>

PikaOS trae `quickshell` y `matugen` en sus propios repositorios. Si tu base
es Debian Sid pura (u otra derivada sin esos paquetes), añade el canal OBS de
Dux Labs para `Debian_Unstable`:

```bash
# 1) Repositorio de Dux Labs (aporta matugen)
sudo install -dm755 /etc/apt/keyrings
curl -fsSL https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Unstable/Release.key \
  | gpg --dearmor | sudo tee /etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg >/dev/null
echo 'deb [signed-by=/etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg] https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Unstable/ /' \
  | sudo tee /etc/apt/sources.list.d/dux-repo.list

# 2) Flathub (grabación de pantalla)
sudo apt install -y flatpak
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# 3) Todo lo que necesita Kabuto Shell en KDE Plasma
sudo apt update
sudo apt install -y \
  quickshell \
  qml6-module-qtquick-effects qml6-module-qtquick-layouts qml6-module-qtquick-shapes \
  qdbus-qt6 dbus-bin libglib2.0-bin libkscreen-bin libkf6config-bin libkf6service-bin \
  wl-clipboard python3 python3-dateutil python3-gi matugen \
  inotify-tools util-linux git curl xdg-utils xdg-user-dirs procps \
  ddcutil cava mpv flatpak \
  network-manager bluez pipewire wireplumber \
  fonts-noto-core fonts-noto-cjk

# 4) Grabadora de pantalla (Flatpak)
flatpak install -y flathub com.dec05eba.gpu_screen_recorder
```

</details>

<details>
<summary><strong>Ubuntu 26.10 (Kubuntu 26.10 y derivadas)</strong></summary>

Probada sobre Kubuntu 26.10 con KDE Plasma y con la sesión niri de la
[sección 11](#11-kabuto-shell-para-niri--alpha).

```bash
# 1) PPA de Dux Labs (aporta quickshell y matugen; soporta 26.04 y 26.10)
sudo add-apt-repository -y ppa:duxlabs/dux-repo

# 2) Flathub (grabación de pantalla)
sudo apt install -y flatpak
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# 3) Todo lo que necesita Kabuto Shell en KDE Plasma
sudo apt update
sudo apt install -y \
  quickshell \
  qml6-module-qtquick-effects qml6-module-qtquick-layouts qml6-module-qtquick-shapes \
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

- La grabadora va **vía Flatpak** (`flatpak run
  com.dec05eba.gpu_screen_recorder`); el paquete `gpu-screen-recorder` de
  `universe` no lo usa la shell.
- `kde-spectacle` viene con Kubuntu; añádelo si tu instalación es mínima.
- No instales `power-profiles-daemon` en Plasma: el perfil lo lleva powerdevil
  y los dos motores pueden pelear por el governor de la CPU. Solo hace falta
  en [niri](#11-kabuto-shell-para-niri--alpha).

</details>

### 9.6 Probar la shell al momento

```bash
quickshell -p ~/.config/quickshell/caparazon
```

Funciona aunque no hayas reiniciado sesión. En el siguiente inicio de sesión
arranca sola. Si instalaste con Plasma ya abierto, reinicia KWin (o la sesión)
para que recoja el atajo global.

### 9.7 Atajo global manual en KDE

El instalador crea
`~/.local/share/applications/net.local.quickshell-2.desktop` y escribe el
atajo en `~/.config/kglobalshortcutsrc`, pero KWin lo aplica al reiniciar la
sesión. Si la tecla **Meta** sigue abriendo el lanzador de Plasma o no abre el
menú:

1. Abre **Configuración del sistema → Teclado → Atajos de teclado**, busca
   **Caparazon Menu** (sección **Servicios del sistema**; pasará a llamarse
   **Kabuto Menu** cuando se aplique el rebranding visible) y asígnale
   **Meta**.
2. Cambia **Activar lanzador de aplicaciones** (Plasma) de **Meta** a
   **Alt+F1** o quítale el atajo: KGlobalAccel no dispara dos acciones con la
   misma tecla.
3. Si prefieres editarlo a mano, deja en `~/.config/kglobalshortcutsrc`:

   ```ini
   [services][net.local.quickshell-2.desktop]
   _launch=Meta
   ```

   después ejecuta `kbuildsycoca6 --noincremental` y reinicia la sesión (o
   KWin).

El comando que lanza el atajo (útil para probarlo o crear el `.desktop` si
falta, con `X-KDE-GlobalAccel-CommandShortcut=true`):

```bash
quickshell -p ~/.config/quickshell/caparazon ipc call menu toggle
```

### 9.8 SteamOS y Bazzite — que no se borre nada

SteamOS (Steam Deck y consolas compatibles) no es una Arch normal: su raíz es
**inmutable y de solo lectura**, y cada actualización del sistema escribe una
imagen nueva. Eso decide qué sobrevive y qué no:

| Zona | En una actualización de SteamOS |
| --- | --- |
| `/usr` y el resto de la raíz (incl. `/etc`) | **Se reescribe.** Todo lo instalado con `pacman` ahí desaparece. |
| `/home` (tu usuario, `~/.config`, `~/.local`) | **Persiste.** Es tu espacio: no lo toca el actualizador atómico. |
| `/var` | **Persiste**, pero ojo: también guarda cachés voluminosas. |
| Flatpak (usuario y sistema) | **Persiste.** |
| Particiones `overlay`/`varoverlay` (overlayfs sobre `/`) | Persiste, pero **no recomendado**: su propio autor lo desaconseja (ver abajo). |

La regla, entonces, es simple: **no instales nada del sistema; deja todo el
runtime de Kabuto Shell dentro de `/home`.** Kabuto ya está diseñado así: la
shell se copia en `~/.config/quickshell/caparazon`, los scripts en
`~/.local/bin` y el servicio es de usuario (`systemd --user`).

#### La forma que persiste (recomendada)

1. **Entra en Desktop Mode** (no en Game Mode: ahí manda Gamescope y una shell
   de escritorio no tiene sentido) y abre Konsole. Si `sudo` te pide
   contraseña y aún no tienes una, créala con `passwd`.
2. **No desactives el solo-lectura.** Nada de `steamos-readonly disable` ni de
   `pacman -S` sobre `/usr`: eso es justo lo que la próxima actualización
   borra.
3. **El paso 3 ya va incluido en el instalador.** Al detectar SteamOS, el
   bootstrap de usuario (`packaging/user-bootstrap.sh` +
   `packaging/steamos-runtime.sh`) consulta los paquetes del repositorio de
   SteamOS con `pacman -Sp` (sin sudo) y extrae lo necesario en `~/.local`
   antes de copiar nada:
   - **Quickshell 0.3+**: se extrae su paquete de SteamOS junto con
     `cpptrace`/`libdwarf` en `~/.local/opt/caparazon-steamos`, con el módulo
     QML `Quickshell` y un envoltorio en `~/.local/bin/quickshell` que fija
     `LD_LIBRARY_PATH` y `QML_IMPORT_PATH`. No hace falta Homebrew, `cmake` ni
     compilar nada.
   - **`matugen`**: se extrae del repositorio de SteamOS a
     `~/.local/bin/matugen` (si no estuviera, se descarga el tarball oficial).
   - **Utilidades**: `inotify-tools`, `wl-clipboard`, `python-dateutil`,
     `mpv` y `cava` también se extraen en `~/.local` (envoltorios en
     `~/.local/bin` y librerías en `~/.local/opt/caparazon-steamos/lib`).
   - **Iconos**: se extraen `tela-circle-icon-theme-black` y
     `papirus-icon-theme` en `~/.local/share/icons/` (`Tela-circle-black-dark`
     como tema principal y `Papirus`/`Papirus-Dark`/`Papirus-Light` como
     respaldo).
   - **Módulos QML de Qt6** (`QtQuick.Effects/Layouts/Shapes`): si el sistema
     no los trae, el bootstrap avisa y deja la ruta exacta
     (`~/.local/lib/qt6/qml/`) donde copiarlos desde un sistema equivalente.
   - `~/.local/bin` se añade al `PATH` de Plasma con
     `~/.config/plasma-workspace/env/10-caparazon-path.sh` y el atajo global
     usa la ruta absoluta de `quickshell`.

   Para saltar el bootstrap (p. ej. ya tienes todo instalado a mano):
   `CAPARAZON_STEAMOS_BOOTSTRAP=0` (o `CAPARAZON_USER_BOOTSTRAP=0`). Todo lo
   extraído vive en `/home` y persiste tras actualizar SteamOS; solo hay que
   repetir el bootstrap si Valve cambia de versión mayor de Qt.
4. **Instala Kabuto Shell** con el comando curl. El instalador detecta
   SteamOS, corre primero el bootstrap de usuario (paso 3) y **no toca el
   sistema** (sin `CAPARAZON_STEAMOS_SYSTEM=1` no instala paquetes con
   `pacman` ni desactiva el solo-lectura):

   ```bash
   curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell-1/main/install-curl.sh | bash
   ```

   Copia la shell a `~/.config/quickshell/caparazon`, instala scripts en
   `~/.local/bin`, el servicio `caparazon-shell.service` de usuario y el motor
   `accent-theme` en `~/.local/share/accent-theme` — todo en `/home`, todo
   persistente.

#### Qué sí se pierde (para que no te sorprenda)

- **Paquetes de `pacman` en `/usr`** (incluidos los de AUR): desaparecen en
  cuanto Valve publique la siguiente actualización.
- **Cambios en `/etc`** (servicios del sistema, reglas udev, etc.): idem.
- **El atajo global `Meta`**: el instalador lo registra en
  `~/.config/kglobalshortcutsrc` (persiste), pero KWin solo lo aplica al
  reiniciar la sesión; si alguna vez deja de abrir el menú, reasígnalo en
  *Configuración del sistema → Teclado → Atajos de teclado* (sección
  *Servicios del sistema → Caparazon Menu*).
- **Funciones opcionales sin su herramienta**: grabación (GPU Screen
  Recorder), `ddcutil`, `cava` o `wtype` seguirán sin funcionar mientras no
  estén en `~/.local/bin`; no rompen la shell.

#### Lo que no debes hacer (aunque funcione hoy)

- **`sudo steamos-readonly disable` + `pacman -S …`**: instala "bien" hoy y se
  pierde entero en la próxima actualización. Es la trampa habitual.
- **Overlayfs persistente sobre `/`** (tipo
  [SteamDeckPersistentRootFs](https://github.com/Chloe-ko/SteamDeckPersistentRootFs)):
  sí persiste, pero su propio autor lo desaconseja — el archivo modificado
  tapa el nuevo de la actualización y termina rompiendo funciones tras varias
  actualizaciones. Solo si sabes exactamente qué estás haciendo.
- **Escribir cachés en `/var`** para binarios grandes: `/var` persiste, pero
  también se llena; apunta `CacheDir` a `~/` si instalas cosas a mano.

#### Ruta rápida si ya desactivaste el solo-lectura

Si ya corriste `steamos-readonly disable` e instalaste con `pacman`, todo eso
vive en `/usr` y morirá en la próxima actualización. Para migrar a la forma
persistente: reinstala Quickshell/`matugen` con prefijo `~/.local` (paso 3),
vuelve a ejecutar el comando curl sin `CAPARAZON_STEAMOS_SYSTEM=1` y deja que
el sistema vuelva a solo lectura (`sudo steamos-readonly enable`).

**Bazzite** es inmutable (rpm-ostree): el instalador deja el runtime en tu
espacio de usuario (`~/.local`/Homebrew) y no usa `dnf` sobre `/usr`.

## 10. Personalización y configuración

Casi todo se ajusta desde la propia shell, en **Configs de Kabuto Shell**
(kanji 猫) del menú secundario. Los archivos que la shell escribe son JSON
legibles en `~/.config/caparazon/` (ruta de compatibilidad):

| Archivo | Contenido |
| --- | --- |
| `display.json` | Posición de barra (`barPosition`) y dock (`dockPosition`), qué pantallas muestran barra y dock, barra anclada |
| `dock.json` | Dock anclado (`dockPinned`) y apps ancladas |
| `hidden-apps.json` | Apps ocultas del menú (`Ctrl+H` las muestra) |
| `tray.json` | Bandeja plegada o desplegada |
| `style.json` | Estilo de color activo (Material, OLED, Perla, Ghost, Mamba Negra) |
| `scale.env` | Escala de la interfaz (`QT_SCALE_FACTOR`, elegida con el selector de escala) |
| `sound.json` | Interruptor de sonidos de evento y volumen de las notificaciones |
| `calendar.json` | Calendarios de Google conectados (direcciones iCal; permisos 600) |
| `weather.json` | Coordenadas para el clima (si faltan, se geolocaliza por IP una vez) |
| `record.json` | Opciones de grabación (resolución, fps, cursor, códec, audio) |
| `notifications.json` | Historial persistente de las últimas 50 notificaciones (texto, urgencia, acciones) |
| `quick.json` | Estado persistente de «no molestar» y «mantener despierto» |
| `quick-settings.json` | Preferencias persistentes de Configs rápidas (p. ej. protección auditiva) |
| `update.conf` | Ruta del clon, rama y copia activa para el actualizador |

En `~/.cache/caparazon/` viven las paletas generadas (`colors.json` y las de
cada estilo), el historial del portapapeles, la caché del calendario y del
clima, y el registro del actualizador (`update.log`).

### Posiciones y monitores

- **Barra**: arriba o abajo, por pantalla (principal y secundarias por
  separado).
- **Dock**: cuatro bordes; en laterales pasa a columna. Anclado u oculto
  (salida al acercar el puntero).
- El monitor principal lo resuelve `caparazon-wm primary-output` (prioridad de
  kscreen en Plasma, de los outputs de niri en niri).
- La barra no puede apagarse en todas las pantallas (es la entrada a los
  paneles); el dock sí. Donde la barra está apagada, sus menús siguen
  abriéndose desde el dock o los atajos.

### Escala de la interfaz

Configs → *Escala* aplica un factor (`0.5`–`1.5`) en
`~/.config/caparazon/scale.env` y recarga el servicio de systemd, que lo lee
como `EnvironmentFile`. Si el archivo falta, arranca con escala 1.

### Tema y estilos de color

- La paleta la genera el motor `accent-theme` desde el acento de KDE; la shell
  solo lee `~/.cache/caparazon/colors.json` (recarga en caliente).
- Cinco estilos conmutables en vivo en Configs → *Apariencia*: Material, OLED,
  Perla, Ghost y Mamba Negra.
- Estado del motor: `~/.local/bin/accent-theme doctor`.
- En niri, los temas de iconos y de cursor se cambian desde Configs
  (`caparazon-wm icon-theme --set Papirus`, `caparazon-wm cursor-theme --set …`);
  la vigilancia de `kdeglobals` propaga a niri y GTK los cambios de tema de
  KDE.

### Batería y perfil energético

La barra muestra un indicador de batería con anillo de carga e icono (UPower):
al pulsarlo se abren Configs rápidas, donde también aparece el estado de carga
y el tiempo restante; el porcentaje y el tiempo también salen en el tooltip.
Al bajar del 20 % o del 10 % sin cargador se lanza un aviso una sola vez. El
chip de perfil energético cambia el perfil con un toque/clic o con la rueda; a
mano:

```bash
caparazon-wm power-profile               # estado actual (JSON)
caparazon-wm power-profile --set balanced
```

En SteamOS usa `steamosctl` (low-power / balanced / performance), en Plasma
Solid (powerdevil) y en niri `power-profiles-daemon`; solo cicla por los
perfiles que el motor declara disponibles en tu hardware.

### Calendario de Google

1. En [calendar.google.com](https://calendar.google.com/calendar/u/0/r/settings),
   entra en **Integrar calendario** y copia la **Dirección secreta en formato
   iCal** (`…/basic.ics`). Trátala como una contraseña.
2. En la shell: menú secundario → **Calendario** → botón **G**.
3. **Pegar** toma la dirección del portapapeles; ponle nombre y color y
   **Guardar**.

Caché de 15 minutos en `~/.cache/caparazon/calendar/`; sin red muestra lo
último visto. Solo lectura: no crea ni edita eventos.

### Música

- La carátula sale de MPRIS; para vídeos de YouTube, de la miniatura del vídeo
  (`xesam:url`).
- La rueda cambia de reproductor; el modo compacto (botón de pantalla
  completa) deja la carátula grande con el vinilo y el espectro de `cava`.
- En **Configs → Música** se elige el visualizador de fondo (o se quita):
  **barras**, **ondas** o **sólidas** nacen del borde inferior y ocupan un
  cuarto del alto de la pantalla principal a todo el ancho, sobre el wallpaper
  y detrás de barra, dock y ventanas. Las sólidas son barras finas, juntas y
  opacas con el degradado del modo compacto; cada una usa su propia banda del
  espectro y se mueve por separado, crecen solo hacia arriba y su base no
  muestra redondeo al nacer del borde. En pausa o silencio desaparecen por
  completo. Solo pinta y gasta `cava` mientras hay música sonando.
- La elección de modo y del visualizador se recuerda en
  `~/.cache/caparazon/music-panel.json`.

## 11. Kabuto Shell para Niri — Alpha

> **Estado: ALPHA.** En desarrollo activo; puede cambiar sin aviso. Es la
> misma shell adaptada al compositor [niri](https://github.com/YaLTeR/niri)
> (≥ 26.04).

Kabuto Shell para Niri usa IPC `niri msg --json` en lugar de D-Bus/KWin, los
atajos viven en el dotfile de niri y el tema de iconos lo fija la shell.

| | KDE Plasma | Niri (Alpha) |
| --- | --- | --- |
| Estado | Principal | Alpha |
| Detección | `caparazon-wm detect` → `kwin` | `caparazon-wm detect` → `niri` |
| Tema dinámico | Motor `accent-theme` + matugen | Paleta Material de reserva (el motor es exclusivo de Plasma); sincronía de temas KDE→niri/GTK vía `kde-theme-sync` |
| Atajos | `kglobalshortcutsrc` (`Meta`) | Bloque `binds` del dotfile |
| Escritorios y ventanas | Scripts de KWin + `org.ezku.Desktops` | IPC nativo de niri |
| Segundo clic en el dock | Minimiza | No minimiza (niri no expone minimize por IPC; el primer clic siempre enfoca) |
| Capturas | `spectacle` | Captura nativa de niri |

### Requisitos y dependencias específicas de niri

| Componente | Paquete / origen | Para qué |
| --- | --- | --- |
| `niri` ≥ 26.04 | Repositorio de Dux Labs (Debian/Ubuntu) o repos de tu distro | Compositor. Arrastra `xwayland-satellite` para apps X11 |
| `playerctl` | `playerctl` | Teclas multimedia del bloque `binds` |
| `power-profiles-daemon` | `power-profiles-daemon` | Perfil energético (en niri no hay powerdevil) |
| `papirus-icon-theme` | `papirus-icon-theme` | Tema de iconos por defecto en niri |
| `wlsunset` | `wlsunset` | Luz nocturna fuera de KWin |
| `xdg-desktop-portal-gnome` | `xdg-desktop-portal-gnome` (con `--no-install-recommends`) | Selector de archivos, capturas y permisos |
| `gnome-keyring` | `gnome-keyring` | Portal Secret |
| `polkit-kde-agent-1` | `polkit-kde-agent-1` | Diálogos de autenticación (`plasma-polkit-agent.service`) |
| `kitty` | `kitty` | Terminal de `Mod+Return` (cámbialo por la tuya) |
| `waywallen-layer-shell` | [Release de waywallen-display](https://github.com/waywallen/waywallen-display/releases) → `~/.local/bin` | Fondo animado de Waywallen (release manual) |

El repositorio de Dux Labs es el mismo que en la sección 8; si ya lo añadiste
para `matugen`, solo te faltan los paquetes:

```bash
# Debian Testing (Soplos y derivadas): canal OBS de Dux Labs
sudo install -dm755 /etc/apt/keyrings
curl -fsSL https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/Release.key \
  | gpg --dearmor | sudo tee /etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg >/dev/null
echo 'deb [signed-by=/etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg] https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/ /' \
  | sudo tee /etc/apt/sources.list.d/dux-repo.list

# Debian Sid (PikaOS y derivadas): misma receta con Debian_Unstable
#   .../home:/duxlabs-dev:/dux-repo/Debian_Unstable/Release.key
# Ubuntu 26.10 / Kubuntu 26.10: PPA
#   sudo add-apt-repository -y ppa:duxlabs/dux-repo

sudo apt update
sudo apt install -y \
  niri playerctl power-profiles-daemon papirus-icon-theme wlsunset kitty \
  polkit-kde-agent-1 gnome-keyring
sudo apt install -y --no-install-recommends xdg-desktop-portal-gnome

# Fondo de Waywallen (opcional): release manual
tar -xzf waywallen-layer-shell-<version>-<arch>.tar.gz
install -Dm755 waywallen-layer-shell-<version>-<arch>/waywallen-layer-shell ~/.local/bin/
```

`--no-install-recommends` evita arrastrar `gnome-shell`,
`gnome-settings-daemon` y `papers`.

Si convives con Plasma, instala `power-profiles-daemon` solo si vas a usar
niri a diario: powerdevil y este daemon pueden pelear por el governor de la
CPU.

### Instalación en niri

El mismo `./install.sh` detecta la sesión niri y adapta todo:

- No instala `accent-theme` (exclusivo de Plasma); usa la paleta Material por
  defecto.
- No toca `kglobalshortcutsrc`: los atajos van en el bloque `binds` del
  dotfile.
- Pregunta antes de copiar el dotfile a `~/.config/niri/config.kdl` y solo si
  no existe (`./install.sh -y` lo acepta sin preguntar; si ya hay uno, sugiere
  `diff`).
- Ajusta el tema de iconos en el config de niri si el que apunta no existe
  (elige entre el de KDE, `Papirus-Dark`, `Tela-circle-dark`, `Adwaita` y
  `breeze`).
- Valida el dotfile con `niri validate`.

El arranque de la sesión lo cubre `integration/niri/config.d/50-startup.kdl`:
importa el entorno para systemd, reconstruye la caché de apps
(`kbuildsycoca6`), levanta el fondo de Waywallen si está instalado, el
maximizado de columna solitaria (`niri-solo-maximize`), el agente polkit de
KDE y el portal de GNOME.

### Tema de aplicaciones en niri

En niri no hay Plasma que repinte GTK y Qt. El motor `accent-theme` genera la
paleta desde el wallpaper de Waywallen y escribe los colores de GTK 3/4, Qt y
`kdeglobals`. El vigilante de wallpaper es el motor `accent-theme`, que aplica
la paleta sin pasar por la shell; los cambios de tema de iconos o cursor en
KDE se leen de `kdeglobals` y se propagan a niri y GTK.

```bash
caparazon-wm theme status      # estado del tema automático (JSON)
caparazon-wm kde-theme-sync    # lleva a niri y a GTK los temas de KDE
```

El instalador copia las plantillas de aplicaciones (GTK 3/4, Qt5/Qt6 vía
`qt5ct`/`qt6ct` y Kvantum) a `~/.config/caparazon/app-theme/`. Los comandos
`caparazon-wm app-theme` y `caparazon-wm app-theme --set <token>` vuelcan la
paleta a apps concretas (cava, ghostty, kitty, konsole, Steam, Zen, Kate,
Heroic) para diagnósticos y scripts; los paneles de **Niri configs** ya no
los usan.

### Atajos de teclado en niri

Están en `integration/niri/config.d/70-binds.kdl`; el resumen de atajos de la
shell está en [Atajos y control rápido](#6-atajos-y-control-rápido), y el
dotfile incluye además atajos de ventana, monitores, multimedia y capturas.

## 12. Actualización y mantenimiento

La shell se actualiza sola:

- Cada hora (y a los 20 s de arrancar) consulta GitHub. Si hay commits nuevos,
  aparece un chip con punto rojo junto al reloj.
- Al pulsarlo se abre Configs → **Actualizar ahora**, que trae los cambios,
  ejecuta `install.sh` y reinicia la shell en una unidad transitoria
  (`caparazon-update`).
- **Buscar actualizaciones** consulta al momento y muestra el resultado en la
  fila.
- Si el clon tiene cambios locales sin commit, el botón queda en gris. Cada
  intento se registra en `~/.cache/caparazon/update.log`.

A mano:

```bash
cd caparazon-shell   # o la carpeta de tu clon, p. ej. caparazon-shell-1
git pull --ff-only
./install.sh
```

Para desinstalar:

```bash
./install.sh desinstalar
```

Quita la copia instalada, el servicio de systemd, los binarios de
`~/.local/bin`, el script de KWin, el atajo global y el registro del motor de
tema. No toca tu configuración ni el dotfile de niri.

## 13. Solución de problemas

- **La shell no aparece tras reiniciar.** Ejecuta el script de reparación desde
  el clon; arregla permisos del lanzador, reescribe el servicio apuntando a la
  carpeta actual, recarga systemd y reinicia la shell dejando el informe en
  `~/caparazon-repair.log`:

  ```bash
  bash scripts/caparazon-repair
  ```

- **Ver el estado y los logs.**

  ```bash
  systemctl --user status caparazon-shell.service
  journalctl --user -u caparazon-shell.service -f
  ```

- **El servicio quedó bloqueado** por fallos repetidos ("start request repeated
  too quickly"): `systemctl --user reset-failed caparazon-shell.service` y
  vuelve a arrancarlo.

- **No hay iconos.** En Plasma, revisa que el tema de iconos de KDE esté
  instalado. En niri, la shell usa `CAPARAZON_ICON_THEME` del config de niri;
  instala `papirus-icon-theme` o elige otro tema desde Configs → *Iconos*.

- **Falta una función concreta** (espectro, grabación, sonidos, brillo de
  monitor externo…): revisa la tabla de
  [dependencias funcionales](#8-requisitos-y-dependencias); cada fila dice qué
  herramienta habilita qué.

- **La tecla Meta no abre el menú** o sigue abriendo el lanzador de Plasma:
  revisa [Atajo global manual en KDE](#9-instalación).

- **En SteamOS no arranca o faltan bibliotecas:** el runtime debe estar en
  `~/.local`; repite el bootstrap (sin `CAPARAZON_STEAMOS_BOOTSTRAP=0`) y
  comprueba que `~/.local/bin` esté en el `PATH` de la sesión
  (`10-caparazon-path.sh`). Consulta
  [SteamOS y Bazzite](#98-steamos-y-bazzite--que-no-se-borre-nada).

- **Dependencias rotas tras cambiar de rama o actualizar:** vuelve a ejecutar
  `./install.sh`; si el clon tiene cambios locales, el actualizador automático
  se bloquea a propósito.

## 14. Para desarrolladores

### Estructura del repositorio

```text
caparazon-shell/           # nombre de carpeta heredado; el proyecto es Kabuto Shell
├── shell.qml              # punto de entrada: servicios globales y estado
├── modules/
│   ├── bar/               # barra, bandeja, pagers, medidores, menú de sesión
│   ├── dock/              # dock, apps ancladas, widget de música
│   ├── appmenu/           # menú central, emojis, portapapeles, anclajes
│   ├── secondmenu/        # paneles: calendario, música, sistema, configs…
│   ├── music/             # espectro, carátulas, vinilo
│   ├── icons/             # resolución de iconos y vigilancia de temas
│   └── profile/           # avatar y nombre del usuario
├── theme/                 # tokens Material 3, paletas y estilos
├── components/            # piezas visuales compartidas
├── scripts/               # lanzador de la shell, reparación, sonidos, lyrics
├── integration/
│   ├── bin/               # caparazon-wm, guardián, actualizador, IPC
│   ├── kwin/              # scripts de KWin (ventanas y escritorios)
│   ├── niri/              # dotfile modular de niri (config.d/)
│   ├── systemd/           # unit de usuario caparazon-shell.service
│   ├── theme/             # plantillas y descriptores de accent-theme
│   └── autostart/         # puentes de arranque de sesión
├── assets/
│   ├── fonts/             # tipografía de firma (Great Vibes, OFL)
│   └── kabuto-logo.svg    # logo del fork
├── docs/
│   ├── kabuto-branding.md # plan de rebranding y alias de compatibilidad
│   ├── ambxst-survey.md   # levantamiento de ideas de Ambxst
│   └── screenshots/       # capturas
├── tests/                 # suite pytest (contratos QML, CLI y dotfiles)
├── NOTICE / FORK.md       # atribución y procedencia del fork
├── pyproject.toml         # metadatos Python (kabuto-shell)
└── install.sh / install-curl.sh
```

`shell.qml` crea una sola instancia de cada servicio y reparte el estado a las
barras y docks de cada monitor.

### Integración con el compositor

La shell nunca habla con el compositor de forma directa: todo pasa por
`caparazon-wm` (`integration/bin/caparazon-wm.py` → `~/.local/bin/caparazon-wm`),
que detecta la sesión y despacha a un backend KWin o niri:

```bash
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

Los watchers (`watch-workspaces`, `watch-windows`) emiten una línea JSON por
evento. En KWin los datos viajan por el journal del compositor
(`journalctl -f`); en niri, por el `event-stream` del IPC.

### Bucle de desarrollo

Quickshell recarga al guardar:

```bash
quickshell -p ~/Projects/caparazon-shell   # o la ruta de tu clon
journalctl --user -f _COMM=quickshell
```

El repositorio es la fuente de verdad: edita y commitea aquí. El instalador
respeta una copia existente y no crea una segunda.

Tests con pytest (venv en `.venv`, utilidades con `uv`):

```bash
uv run pytest -q                     # suite completa
.venv/bin/pytest tests/test_menus_animacion.py -q   # un archivo
uv run ruff check                    # lint de Python
niri validate -c integration/niri/config.kdl        # dotfile de niri
```

> **Rebranding en curso:** los tests actuales fijan nombres técnicos
> `caparazon-*` y rutas `~/.config/caparazon`; no los renombres sin actualizar
> tests y alias. Ver [`docs/kabuto-branding.md`](docs/kabuto-branding.md).

## 15. Licencia

**GPL-3.0**. Ver [`LICENSE`](LICENSE) (texto completo de la GNU GPL v3) y
[`NOTICE`](NOTICE) para la atribución del fork y de los assets de terceros.
Kabuto Shell es un fork de [Caparazón Shell](https://github.com/ezku100/caparazon-shell)
bajo la misma licencia; las inspiraciones y créditos están en la
[sección 2](#2-inspiraciones-fork-y-créditos).

Este programa se distribuye **sin garantías**, tal como indica la GPL-3.0.
