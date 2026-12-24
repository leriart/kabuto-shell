<div align="center">

<p>
  <img src="assets/kabuto-logo.svg" alt="Kabuto Shell logo: ink seal with the 兜 kanji" width="140">
</p>

# Kabuto Shell

**QML desktop shell for KDE Plasma 6 on Wayland**

[![GPL-3.0 license](https://img.shields.io/badge/license-GPL--3.0-3b82f6?style=flat-square)](LICENSE)
[![KDE Plasma 6](https://img.shields.io/badge/KDE-Plasma%206-1d99f3?style=flat-square)](https://kde.org)
[![Wayland](https://img.shields.io/badge/Wayland-native-16a34a?style=flat-square)](https://wayland.freedesktop.org)

[Español](README.md) · **English** · [KDE theme](docs/kde-theme.md) · [CLI](docs/kabuto-cli.md)

</div>

---

Kabuto Shell is a QML interface layer for **KDE Plasma 6 on Wayland**. It does not replace Plasma: KWin and KDE services remain the desktop engine; Kabuto adds a floating bar, a smart dock, its own menus, notifications, animated wallpapers and a theme synchronized with the active palette.

> **Kabuto Shell** uses `kabuto-*` identifiers throughout the shell (`kabuto-wm`, `kabuto-shell.service`, `~/.config/kabuto`, `~/.cache/kabuto`, `KABUTO_*`). Legal provenance and credits are in [`FORK.md`](FORK.md), [`NOTICE`](NOTICE) and at the end of this document.

## Screenshot gallery

<div align="center">
  <a href="docs/screenshots/01-escritorio.png"><img src="docs/screenshots/01-escritorio.png" alt="Full desktop on KDE Plasma with floating bar and dock" width="100%"></a>
  <br><sub><strong>Desktop</strong> · floating bar and dock</sub>
</div>

<div align="center">
  <a href="docs/screenshots/02-menu-central.png"><img src="docs/screenshots/02-menu-central.png" alt="Central app menu with search and categories" width="32%"></a>
  <a href="docs/screenshots/03-dock-contextual.png"><img src="docs/screenshots/03-dock-contextual.png" alt="Smart dock with grouped app context menu" width="32%"></a>
  <a href="docs/screenshots/04-ajustes-rapidos.png"><img src="docs/screenshots/04-ajustes-rapidos.png" alt="Quick settings panel" width="32%"></a>
  <br><sub>Central menu · Smart dock · Quick settings</sub>
</div>

<div align="center">
  <a href="docs/screenshots/05-calendario.png"><img src="docs/screenshots/05-calendario.png" alt="Calendar panel" width="32%"></a>
  <a href="docs/screenshots/06-musica-compacto.png"><img src="docs/screenshots/06-musica-compacto.png" alt="Compact music panel" width="32%"></a>
  <a href="docs/screenshots/06-musica-normal.png"><img src="docs/screenshots/06-musica-normal.png" alt="Full music panel" width="32%"></a>
  <br><sub>Calendar · Compact music · Full music</sub>
</div>

<div align="center">
  <a href="docs/screenshots/07-monitor-sistema.png"><img src="docs/screenshots/07-monitor-sistema.png" alt="System monitor with historical graphs" width="32%"></a>
  <a href="docs/screenshots/08-configs.png"><img src="docs/screenshots/08-configs.png" alt="Kabuto Shell configuration panel" width="32%"></a>
  <br><sub>System monitor · Kabuto Shell Configs</sub>
</div>

## Features

| Area | What you get |
| --- | --- |
| **Bar and dock** | Configurable bar with workspaces, active window, media, system, network, audio, battery and tray modules. Dock with pinned apps, auto-hide, anchored mode, size controls and icon recoloring by projection onto the active palette (AmBXST style) from **Kabuto Shell Configs**. |
| **Menus and session** | Central searchable menu, app launcher, wallpaper gallery accessible by right-clicking the launcher, calendar, music, system monitor, configs and power menu. |
| **Appearance** | Single card with **Shape**, **Visual style** and **Palette** tabs: visual profiles, light/dark palettes, corners, consistent shadows and animations using AmBXST curves (`OutQuart`, `OutBack`). |
| **Line icons** | Original family of SVG line icons inspired by kanji strokes, always tinted from the theme. |
| **Wallpapers** | QML engine for still images, GIFs and video with overlapping transitions, palette extraction and KDE wallpaper sync. |
| **Music** | Panel with vinyl or compact cassette, cover art, synchronized lyrics, MPRIS controls and a background audio visualizer with 16 styles and full settings. |
| **Battery and power** | `UPower`-based battery indicator, configurable low/critical battery alerts and power profiles. |
| **KDE theme** | `Kabuto` global theme with light and Perla variants, rounded decoration, dynamic color scheme, custom splash and sync with the latest wallpaper. |
| **CLI** | `kabuto` and `kabuto-wm` for status, diagnostics, wallpapers, style, panels, IPC shortcuts and maintenance. |

## Installation

```sh
git clone https://github.com/leriart/kabuto-shell.git
cd kabuto-shell
./install.sh
```

The installer detects the distribution and keeps everything in user space (`~/.local`, `~/.config/kabuto`, `~/.cache/kabuto`). On immutable systems such as SteamOS or Bazzite it does not modify the system and never needs `sudo`.

Non-interactive install:

```sh
./install.sh -y
```

When finished, restart the session or reload the service:

```sh
systemctl --user restart kabuto-shell.service
```

### Installer options

| Option | Purpose |
| --- | --- |
| `./install.sh` · `./install.sh -y` | Install; `-y` (or `KABUTO_ASSUME_YES=1`) skips prompts. |
| `KABUTO_SKIP_DEPS=1` | Skip dependency installation. |
| `KABUTO_STEAMOS_BOOTSTRAP=0` · `KABUTO_USER_BOOTSTRAP=0` | Skip user bootstrap on immutable systems. |
| `./install.sh desinstalar` | Remove what the script installed. |

### Requirements

- **KDE Plasma 6 on Wayland**. Plasma 5 and X11 are not supported.
- Qt 6, KDE Frameworks and the shell QML runtime (the installer checks and prepares user-space dependencies).
- **Go** to build Kabuto Shell's minimal backend during installation (on immutable systems the installer stages it in user space too).
- `ffmpeg` for animated wallpapers and thumbnails.

## Configuration

Most settings live in **Kabuto Shell Configs** (secondary menu, 猫 icon). Configuration is stored in `~/.config/kabuto/` as readable JSON and cache in `~/.cache/kabuto/`.

- **Appearance → Shape / Visual style / Palette:** bar, dock, rounded corners, visual profile and palette.
- **Kabuto Shell Configs → Bar and dock:** bar modules and placement, visibility mode (hidden, anchored or auto-hide), dock and apps.
- **Kabuto Shell Configs → Audio visualizer:** dedicated full-width card with all 16 styles, per-screen placement, color, shape, playback and aura field settings.
- **Kabuto Shell Configs → Shell:** event sounds, update status and diagnostics.
- **Wallpapers:** gallery, color scheme, transition and palette extraction. Animated wallpapers use a single QML engine; KDE receives a still fallback image to avoid duplicate decoders.
- **Battery:** low and critical battery thresholds and `UPower` charging status.

Style, palette and wallpaper changes sync with the KDE global theme and boot splash.

### Shortcuts and CLI

Default global shortcut: **Meta** opens the central menu through `kabuto-shell-ipc` (entry `net.local.kabuto-menu.desktop`). Shortcuts can be changed in **System Settings → Keyboard → Shortcuts**.

```sh
kabuto status                     # overall status
kabuto doctor                     # diagnostics
kabuto wallpaper list             # available wallpapers
kabuto wallpaper set <file>       # change wallpaper
kabuto style source wallpaper     # palette from wallpaper
kabuto-wm windows              # window list
kabuto-shell-ipc menu toggle   # open central menu (also abrir/cerrar/alternar)
kabuto-shell-ipc menu2 open configs
```

More commands in [`docs/kabuto-cli.md`](docs/kabuto-cli.md).

## Repository layout

```text
.
├── shell.qml                 # shell entry point
├── modules/                  # bar, dock, menus, music, wallpapers, notifications, icons
├── theme/                    # Material 3 tokens, profiles and theme state
├── components/               # reusable surfaces, controls and widgets
├── assets/                   # SVG line icons and brand font
├── backend/                  # minimal Go backend (CLI, wallpapers, theme, services)
├── integration/              # KDE theme, app theme and system resources
├── scripts/                  # launcher, backend build and diagnostics
├── tests/                    # pytest suite and logic harnesses
└── docs/                     # technical documentation and style guides
```

The shell never talks to D-Bus or KWin directly: the Go backend delegates to KWin, KConfig, PowerDevil, KScreen, KGlobalAccel and the rest of KDE. QML consumes `kabuto-wm`, `kabuto` or the shell's own QML services.

## Documentation

| Document | Contents |
| --- | --- |
| [`docs/kde-theme.md`](docs/kde-theme.md) | KDE global theme, variants, colors, splash and wallpaper plugin. |
| [`docs/kde-shell-integration.md`](docs/kde-shell-integration.md) | KDE Plasma, KWin, D-Bus integration and known limits. |
| [`docs/kabuto-cli.md`](docs/kabuto-cli.md) | `kabuto` CLI, `kabuto-wm`, IPC and shortcuts. |
| [`docs/AGENTS-estilo-kabuto.md`](docs/AGENTS-estilo-kabuto.md) | Material 3 style and menu guide. |
| [`FORK.md`](FORK.md) · [`NOTICE`](NOTICE) | Legal provenance and project credits. |

## Development and tests

```sh
env -u XDG_CONFIG_HOME -u XDG_CACHE_HOME -u XDG_DATA_HOME \
    -u XDG_DATA_DIRS -u XDG_STATE_HOME -u XDG_CURRENT_DESKTOP \
    PATH="/tmp/opencode/node/bin:$PATH" \
    PYTHONPATH="/tmp/opencode/pydeps" \
    python3 -m pytest -q
```

The suite never launches the real shell or touches user configuration: QML/JS modules are checked with pytest and node harnesses.

## License and credits

**GPL-3.0**. See [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE). Kabuto Shell is a fork of [Caparazón Shell](https://github.com/ezku100/caparazon-shell) (GPL-3.0), distributed without warranty. KDE global themes are built from **Colloid KDE** resources (GPL-3.0, bundled in `integration/kde/upstream/colloid/`). The Great Vibes font is SIL OFL 1.1 (`assets/fonts/OFL.txt`).

Thanks and inspirations: **Ambxst** (Axenide, AGPL-3.0), **Ryoku** (Ryoku-dev, GPL-3.0), **Ax-Less** (leriart), **NothingLess**, **Matugen** (InioX, GPL-2.0), **Quickshell** (LGPL-3.0), **accent-theme**, **Tela Circle**, **Papirus** and **KDE Plasma/KWin**. Cited marks belong to their authors and this fork is not affiliated with them.
