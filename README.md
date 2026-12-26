<div align="center">

<p>
  <img src="assets/kabuto-logo.svg" alt="Logo de Kabuto Shell: sello de tinta con el kanji 兜" width="140">
</p>

# Kabuto Shell

**Shell de escritorio QML para KDE Plasma 6 sobre Wayland**

[![Licencia GPL-3.0](https://img.shields.io/badge/licencia-GPL--3.0-3b82f6?style=flat-square)](LICENSE)
[![KDE Plasma 6](https://img.shields.io/badge/KDE-Plasma%206-1d99f3?style=flat-square)](https://kde.org)
[![Wayland](https://img.shields.io/badge/Wayland-nativo-16a34a?style=flat-square)](https://wayland.freedesktop.org)

[Español](README.md) · [English](README.en.md) · [Guía de agentes](AGENTS.md) · [Diseño](DESIGN.md)

</div>

---

Kabuto Shell es una capa de interfaz QML para **KDE Plasma 6 sobre Wayland**. No sustituye a Plasma: KWin y los servicios de KDE siguen siendo el motor del escritorio; Kabuto aporta una barra flotante, un dock inteligente, menús propios, notificaciones, fondos animados y un tema sincronizado con la paleta activa.

> **Kabuto Shell** usa la marca y los identificadores `kabuto-*` en toda la shell (`kabuto-wm`, `kabuto-shell.service`, `~/.config/kabuto`, `~/.cache/kabuto`, `KABUTO_*`). La procedencia legal y los créditos están en [`FORK.md`](FORK.md), [`NOTICE`](NOTICE) y al final de este documento.

## Galería de capturas

<div align="center">
  <a href="docs/screenshots/01-escritorio.png"><img src="docs/screenshots/01-escritorio.png" alt="Escritorio de Kabuto Shell con barra flotante, dock y visualizador de fondo" width="100%"></a>
  <br><sub><strong>Escritorio</strong> · barra flotante, dock y visualizador</sub>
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

## Características

| Área | Qué incluye |
| --- | --- |
| **Barra y dock** | Barra configurable con módulos de escritorios, ventana activa, multimedia, sistema, red, sonido, batería y bandeja. Dock con apps ancladas, auto-ocultado, modo anclado, tamaño ajustable y recoloreado de iconos por proyección a la paleta activa (estilo AmBXST) desde **Configs de Kabuto Shell**. Esquina activa opcional para abrir el menú central. |
| **Menús y sesión** | Menú central con búsqueda y acciones del sistema (prefijo `:`: capturas, luz nocturna, color, bloqueo), lanzador de apps, galería de fondos accesible con clic derecho en el lanzador, calendario, música, monitor del sistema, configuraciones, Pomodoro de enfoque persistente en Configs rápidas y menú de energía. |
| **Apariencia** | Tarjeta única con pestañas **Forma**, **Estilo visual** y **Paleta**: perfiles visuales, paletas claras/oscuras, esquinas, sombras coherentes y animaciones con las curvas de AmBXST (`OutQuart`, `OutBack`). |
| **Modo touch/handheld** | Interfaz táctil activable con notch lateral deslizable (izquierda o derecha) que sólo aparece donde hay ventana activa: selector de ventanas abiertas, minimizar, maximizar/restaurar y cerrar; formas de labio, contenida o píldora en Apariencia → Forma; menús más grandes y mosaico automático dwindle estilo Hyprland, con interruptores en Configs. |
| **Iconos lineales** | Familia propia de iconos SVG lineales inspirados en trazos de kanji, teñidos siempre desde el tema. |
| **Fondos** | Motor QML de fondos fijos, GIF y vídeo con transiciones solapadas, extractor de paleta y sincronización con el fondo de KDE. |
| **Música** | Panel con vinilo o cassette compacto, carátula, letra sincronizada, controles MPRIS y visualizador de audio de fondo con 17 estilos (incluido Rayos) y ajustes completos. |
| **Batería y energía** | Indicador de batería basado en `UPower`, avisos configurables de batería baja/crítica y perfiles de energía. |
| **Tema KDE** | Tema global `Kabuto` con variantes clara y Perla, decoración redondeada, esquema de color dinámico, splash propio y sincronización con el último fondo. |
| **CLI** | `kabuto` y `kabuto-wm` para estado, diagnóstico, fondos, estilo, paneles, atajos IPC y mantenimiento. |

## Instalación

### Instalación rápida con curl

```sh
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash
```

El script descarga o actualiza Kabuto Shell en `~/.local/share/kabuto-shell` y ejecuta el instalador. Detecta la distribución y usa su gestor de paquetes: Debian/Ubuntu y derivadas, Arch y derivadas, Fedora y derivadas, openSUSE, Gentoo, Void, Alpine, SteamOS, Bazzite y NixOS. Si no hay `git`, descarga el tarball del repositorio; si la sesión no tiene `bash` (por ejemplo Alpine), se puede ejecutar con `sh`. En sistemas inmutables (SteamOS, Bazzite, NixOS) no toca la raíz del sistema y deja el runtime en el espacio de usuario.

Instalación no interactiva:

```sh
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash -s -- -y
```

Se puede cambiar el destino, el repositorio o la rama con `KABUTO_HOME`, `KABUTO_REPO_URL`, `KABUTO_BRANCH` y `KABUTO_TARBALL_URL`. En SteamOS, `KABUTO_STEAMOS_SYSTEM=1` autoriza el uso de `pacman` del sistema (no recomendado, se pierde al actualizar).

### Instalación desde el código fuente

```sh
git clone https://github.com/leriart/kabuto-shell.git
cd kabuto-shell
./install.sh
```

El instalador detecta la distribución y prepara el runtime en el espacio de usuario (`~/.local`, `~/.config/kabuto`, `~/.cache/kabuto`). Para reinstalar sin preguntas:

```sh
./install.sh -y
```

Al terminar, reinicia la sesión o recarga el servicio:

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

### Requisitos

- **KDE Plasma 6 sobre Wayland**. No es compatible con Plasma 5 ni X11.
- Qt 6, KDE Frameworks y el runtime QML de la shell (el instalador comprueba y prepara lo necesario en el prefijo de usuario).
- **Go** para compilar el backend mínimo de Kabuto Shell durante la instalación (el instalador lo prepara también en espacio de usuario en sistemas inmutables).
- Para fondos animados y miniaturas: `ffmpeg`.

## Configuración

Casi todo se ajusta desde **Configs de Kabuto Shell** (menú secundario, icono 猫). La configuración vive en `~/.config/kabuto/` en archivos JSON legibles y la caché en `~/.cache/kabuto/`.

- **Apariencia → Forma / Estilo visual / Paleta:** barra, dock, esquinas redondeadas, perfil visual y paleta.
- **Configs de Kabuto Shell → Barra y dock:** módulos y colocación de la barra, modo de aparición (oculto, anclado o auto-ocultado), dock, apps y esquina activa del lanzador.
- **Configs rápidas → Pomodoro:** temporizador de enfoque y descanso (25/5 min por defecto, ajustables) que sigue activo con el menú cerrado y avisa al cambiar de fase.
- **Configs de Kabuto Shell → Modo touch / handheld:** activa o desactiva la UI táctil, elige el lado del notch y el mosaico automático estilo Hyprland (`kabuto-wm handheld --set enabled=true side=right tiling=true`).
- **Configs de Kabuto Shell → Visualizador de audio:** tarjeta propia a ancho completo con los 17 estilos (incluido Rayos), colocación por pantalla, color, forma, reproducción y campo aura.
- **Configs de Kabuto Shell → Shell:** sonidos de eventos, estado de actualizaciones y diagnóstico.
- **Fondos:** galería de fondos, esquema de color, transición y extracción de paleta. Los fondos animados usan un único motor QML; KDE recibe una imagen fija de respaldo para no duplicar decodificadores.
- **Batería:** umbrales de aviso de batería baja y crítica y estado de carga desde `UPower`.

Los cambios de estilo, paleta y fondo se sincronizan con el tema global de KDE y el splash de arranque.

### Atajos y CLI

Atajo global por defecto: **Meta** abre el menú central mediante `kabuto-shell-ipc` (entrada `net.local.kabuto-menu.desktop`). Los atajos pueden modificarse desde **Configuración del sistema → Teclado → Atajos**.

```sh
kabuto status                     # estado general
kabuto doctor                     # diagnóstico
kabuto wallpaper list             # fondos disponibles
kabuto wallpaper set <archivo>    # cambiar fondo
kabuto style source wallpaper     # paleta desde el fondo
kabuto-wm windows              # ventanas públicas
kabuto-shell-ipc menu toggle   # abrir menú central (también abrir/cerrar/alternar)
kabuto-shell-ipc menu2 open configs
kabuto handheld status         # estado del modo touch/handheld y mosaico
kabuto handheld on             # activar la UI touch (off para desactivarla)
kabuto handheld side left      # notch a la izquierda o derecha
kabuto handheld tiling off     # desactivar el mosaico automático
```

Más comandos con `kabuto --help` y `kabuto-wm --help`.

## Estructura del repositorio

```text
.
├── shell.qml                 # entrada de la shell
├── modules/                  # barra, dock, menús, música, fondos, notificaciones, iconos
├── theme/                    # tokens Material 3, perfiles y estado de tema
├── components/               # superficies, controles y widgets reutilizables
├── assets/                   # iconos lineales SVG y fuente de marca
├── backend/                  # backend mínimo en Go (CLI, fondos, tema, servicios)
├── integration/              # tema KDE, tema de apps y recursos del sistema
├── scripts/                  # lanzador, build del backend y diagnóstico
├── tests/                    # suite pytest y harnesss de lógica
└── docs/screenshots/        # capturas de la shell
```

La shell no habla directamente con D-Bus ni con KWin: el backend Go delega en KWin, KConfig, PowerDevil, KScreen, KGlobalAccel y el resto de servicios de KDE. El QML consume `kabuto-wm`, `kabuto` o los servicios QML de la shell.

## Documentación

| Documento | Contenido |
| --- | --- |
| [`AGENTS.md`](AGENTS.md) | Reglas del proyecto, estilo visual, arquitectura, instalador y guía para agentes. |
| [`DESIGN.md`](DESIGN.md) | Sistema visual, tokens, componentes y layout. |
| [`integration/kde/README.md`](integration/kde/README.md) | Estructura e instalación del tema global de KDE. |
| [`FORK.md`](FORK.md) · [`NOTICE`](NOTICE) | Procedencia legal y créditos del proyecto. |

## Desarrollo y pruebas

```sh
python3 -m pytest -q
```

La suite no levanta la shell real ni toca la configuración del usuario: los módulos QML/JS se validan con pytest y harnesss de node.

## Licencia y créditos

**GPL-3.0**. Ver [`LICENSE`](LICENSE) y [`NOTICE`](NOTICE). Kabuto Shell es un fork de [Caparazón Shell](https://github.com/ezku100/caparazon-shell) (GPL-3.0) y se distribuye sin garantías. Los temas globales de KDE se construyen a partir de recursos de **Colloid KDE** (GPL-3.0, incluidos en `integration/kde/upstream/colloid/`). La fuente Great Vibes es SIL OFL 1.1 (`assets/fonts/OFL.txt`).

Agradecimientos e inspiraciones: **Ambxst** (Axenide, AGPL-3.0), **Ryoku** (Ryoku-dev, GPL-3.0), **Quickshell** (LGPL-3.0), **accent-theme**, **Tela Circle**, **Papirus** y **KDE Plasma/KWin**. Las marcas citadas pertenecen a sus autores y este fork no está afiliado a ellos.
