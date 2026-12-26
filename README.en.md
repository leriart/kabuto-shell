<div align="center">

<p>
  <img src="assets/kabuto-logo.svg" alt="Kabuto Shell logo: ink seal with the 兜 kanji" width="140">
</p>

# Kabuto Shell

**QML desktop shell for KDE Plasma 6 on Wayland**

[![GPL-3.0 license](https://img.shields.io/badge/license-GPL--3.0-3b82f6?style=flat-square)](LICENSE)
[![KDE Plasma 6](https://img.shields.io/badge/KDE-Plasma%206-1d99f3?style=flat-square)](https://kde.org)
[![Wayland](https://img.shields.io/badge/Wayland-native-16a34a?style=flat-square)](https://wayland.freedesktop.org)

[Español](README.md) · **English** · [Agent guide](AGENTS.md) · [Design](DESIGN.md)

</div>

---

Kabuto Shell is a QML interface layer for **KDE Plasma 6 on Wayland**. It does not replace Plasma: KWin and KDE services remain the desktop engine; Kabuto adds a floating bar, a smart dock, its own menus, notifications, animated wallpapers and a theme synchronized with the active palette.

> **Kabuto Shell** uses `kabuto-*` identifiers throughout the shell (`kabuto-wm`, `kabuto-shell.service`, `~/.config/kabuto`, `~/.cache/kabuto`, `KABUTO_*`). Legal provenance and credits are in [`FORK.md`](FORK.md), [`NOTICE`](NOTICE) and at the end of this document.

## Screenshot gallery

<div align="center">
  <a href="docs/screenshots/01-escritorio.png"><img src="docs/screenshots/01-escritorio.png" alt="Kabuto Shell desktop with floating bar, dock and background visualizer" width="100%"></a>
  <br><sub><strong>Desktop</strong> · floating bar, dock and visualizer</sub>
</div>

<div align="center">
  <a href="docs/screenshots/02-menu-central.png"><img src="docs/screenshots/02-menu-central.png" alt="Central app menu with search and categories" width="32%"></a>
  <a href="docs/screenshots/03-escritorio-visualizador.png"><img src="docs/screenshots/03-escritorio-visualizador.png" alt="Desktop with background audio visualizer" width="32%"></a>
  <a href="docs/screenshots/04-ajustes-rapidos.png"><img src="docs/screenshots/04-ajustes-rapidos.png" alt="Quick settings panel" width="32%"></a>
  <br><sub>Central menu · Background visualizer · Quick settings</sub>
</div>

<div align="center">
  <a href="docs/screenshots/05-calendario.png"><img src="docs/screenshots/05-calendario.png" alt="Calendar panel" width="32%"></a>
  <a href="docs/screenshots/06-musica.png"><img src="docs/screenshots/06-musica.png" alt="Music panel" width="32%"></a>
  <a href="docs/screenshots/07-configs.png"><img src="docs/screenshots/07-configs.png" alt="Kabuto Shell bar and dock configuration panel" width="32%"></a>
  <br><sub>Calendar · Music · Kabuto Shell Configs</sub>
</div>

## Features

| Area | What you get |
| --- | --- |
| **Bar and dock** | Configurable bar with workspaces, active window, media, system, network, audio, battery and tray modules. Dock with pinned apps, auto-hide, anchored mode, size controls and icon recoloring by projection onto the active palette (AmBXST style) from **Kabuto Shell Configs**. Optional hot corner to open the central menu. |
| **Menus and session** | Central menu with search and system actions (prefix `:`: screenshots, night light, color, lock), app launcher, wallpaper gallery accessible by right-clicking the launcher, calendar, music, system monitor, configs, persistent focus Pomodoro in Quick Settings and power menu. |
| **Appearance** | Single card with **Shape**, **Visual style** and **Palette** tabs: visual profiles, light/dark palettes, corners, consistent shadows and animations using AmBXST curves (`OutQuart`, `OutBack`). |
| **Touch/handheld mode** | Toggleable touch UI with a swipeable left/right side notch that only appears where the active window is: open-windows picker, minimize, maximize/restore and close; lip/contained/pill shapes in Appearance → Shape; larger menus and automatic Hyprland-style dwindle tiling, with switches in Configs. |
| **Line icons** | Original family of SVG line icons inspired by kanji strokes, always tinted from the theme. |
| **Wallpapers** | QML engine for still images, GIFs and video with overlapping transitions, palette extraction and KDE wallpaper sync. |
| **Music** | Panel with vinyl or compact cassette, cover art, synchronized lyrics, MPRIS controls and a background audio visualizer with 17 styles (including Lightning) and full settings. |
| **Battery and power** | `UPower`-based battery indicator, configurable low/critical battery alerts and power profiles. |
| **KDE theme** | `Kabuto` global theme with light and Perla variants, rounded decoration, dynamic color scheme, custom splash and sync with the latest wallpaper. |
| **CLI** | `kabuto` and `kabuto-wm` for status, diagnostics, wallpapers, style, panels, IPC shortcuts and maintenance. |

## Installation

### Quick installation with curl

```sh
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash
```

The script downloads or updates Kabuto Shell in `~/.local/share/kabuto-shell` and runs the installer. It detects the distribution and uses its package manager: Debian/Ubuntu and derivatives, Arch and derivatives, Fedora and derivatives, openSUSE, Gentoo, Void, Alpine, SteamOS, Bazzite and NixOS. Without `git`, it downloads the repository tarball; if `bash` is not available (for example on Alpine), it can be run with `sh`. On immutable systems (SteamOS, Bazzite, NixOS) it does not touch the system root and keeps the runtime in user space.

Non-interactive installation:

```sh
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash -s -- -y
```

The destination, repository and branch can be changed with `KABUTO_HOME`, `KABUTO_REPO_URL`, `KABUTO_BRANCH` and `KABUTO_TARBALL_URL`. On SteamOS, `KABUTO_STEAMOS_SYSTEM=1` allows system `pacman` packages (not recommended; lost on update).

### Installation from source

```sh
git clone https://github.com/leriart/kabuto-shell.git
cd kabuto-shell
./install.sh
```

The installer detects the distribution and keeps the runtime in user space (`~/.local`, `~/.config/kabuto`, `~/.cache/kabuto`). Non-interactive install:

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
- **Kabuto Shell Configs → Bar and dock:** bar modules and placement, visibility mode (hidden, anchored or auto-hide), dock, apps and launcher hot corner.
- **Quick Settings → Pomodoro:** focus and break timer (25/5 min by default, adjustable) that keeps running with the menu closed and alerts on phase changes.
- **Kabuto Shell Configs → Touch/handheld mode:** enable or disable the touch UI, choose the notch side and toggle Hyprland-style automatic tiling (`kabuto-wm handheld --set enabled=true side=right tiling=true`).
- **Kabuto Shell Configs → Audio visualizer:** dedicated full-width card with all 17 styles (including Lightning), per-screen placement, color, shape, playback and aura field settings.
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
kabuto handheld status         # touch/handheld mode and tiling status
kabuto handheld on             # enable touch UI (off to disable)
kabuto handheld side left      # move the notch to the left or right
kabuto handheld tiling off     # disable automatic tiling
```

More commands with `kabuto --help` and `kabuto-wm --help`.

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
└── docs/screenshots/        # shell screenshots
```

The shell never talks to D-Bus or KWin directly: the Go backend delegates to KWin, KConfig, PowerDevil, KScreen, KGlobalAccel and the rest of KDE. QML consumes `kabuto-wm`, `kabuto` or the shell's own QML services.

## Documentation

| Document | Contents |
| --- | --- |
| [`AGENTS.md`](AGENTS.md) | Project rules, visual style, architecture, installer and agent guide. |
| [`DESIGN.md`](DESIGN.md) | Visual system, tokens, components and layout. |
| [`integration/kde/README.md`](integration/kde/README.md) | KDE global theme structure and installation. |
| [`FORK.md`](FORK.md) · [`NOTICE`](NOTICE) | Legal provenance and project credits. |

## Development and tests

```sh
python3 -m pytest -q
```

The suite never launches the real shell or touches user configuration: QML/JS modules are checked with pytest and node harnesses.

## License and credits

**GPL-3.0**. See [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE). Kabuto Shell is a fork of [Caparazón Shell](https://github.com/ezku100/caparazon-shell) (GPL-3.0), distributed without warranty. KDE global themes are built from **Colloid KDE** resources (GPL-3.0, bundled in `integration/kde/upstream/colloid/`). The Great Vibes font is SIL OFL 1.1 (`assets/fonts/OFL.txt`).

Thanks and inspirations: **Ambxst** (Axenide, AGPL-3.0), **Ryoku** (Ryoku-dev, GPL-3.0), **Quickshell** (LGPL-3.0), **accent-theme**, **Tela Circle**, **Papirus** and **KDE Plasma/KWin**. Cited marks belong to their authors and this fork is not affiliated with them.
