<div align="center">

# Kabuto Shell

**QML desktop shell for KDE Plasma 6 on Wayland**

[![GPL-3.0 license](https://img.shields.io/badge/license-GPL--3.0-3b82f6?style=flat-square)](LICENSE)
[![KDE Plasma 6](https://img.shields.io/badge/KDE-Plasma%206-1d99f3?style=flat-square)](https://kde.org)
[![Wayland](https://img.shields.io/badge/Wayland-native-16a34a?style=flat-square)](https://wayland.freedesktop.org)

[Español](README.md) · **English** · [KDE theme](docs/kde-theme.md) · [CLI](docs/kabuto-cli.md)

</div>

---

Kabuto Shell is a QML interface layer for **KDE Plasma 6 on Wayland**. It does not replace Plasma: KWin and KDE services remain the desktop engine; Kabuto adds a floating bar, a smart dock, its own menus, notifications, animated wallpapers and a theme synchronized with the active palette.

> **Naming compatibility:** historical identifiers (`caparazon-wm`, `caparazon-shell.service`, `~/.config/caparazon`, `CAPARAZON_*`) are preserved for existing installs. See [`docs/kabuto-branding.md`](docs/kabuto-branding.md) for aliases and [`FORK.md`](FORK.md) / [`NOTICE`](NOTICE) for legal provenance.

## Features

| Area | What you get |
| --- | --- |
| **Bar and dock** | Configurable bar with workspaces, active window, media, system, network, audio, battery and tray modules. Dock with pinned apps, auto-hide, anchored mode and size controls from **Kabuto Shell Configs**. |
| **Menus and session** | Central searchable menu, app launcher, calendar, music, system monitor, configs, wallpapers and power menu. |
| **Appearance** | Single card with **Shape**, **Visual style** and **Palette** tabs: visual profiles, light/dark palettes, corners and consistent shadows. |
| **Line icons** | Original family of SVG line icons inspired by kanji strokes, always tinted from the theme. |
| **Wallpapers** | QML engine for still images, GIFs and video with overlapping transitions, palette extraction and KDE wallpaper sync. |
| **Music** | Panel with vinyl or compact cassette, cover art, synchronized lyrics, MPRIS controls and a background audio visualizer with 16 styles and full settings. |
| **Battery and power** | `UPower`-based battery indicator, configurable low/critical battery alerts and power profiles. |
| **KDE theme** | `Kabuto` global theme with light and Perla variants, rounded decoration, dynamic color scheme, custom splash and sync with the latest wallpaper. |
| **CLI** | `kabuto` and `caparazon-wm` for status, diagnostics, wallpapers, style, panels, IPC shortcuts and maintenance. |

## Installation

```sh
git clone https://github.com/leriart/kabuto-shell.git
cd kabuto-shell
./install.sh
```

The installer detects the distribution and keeps everything in user space (`~/.local`, `~/.config/caparazon`, `~/.cache/caparazon`). On immutable systems such as SteamOS or Bazzite it does not modify the system and never needs `sudo`.

Non-interactive install:

```sh
./install.sh -y
```

When finished, restart the session or reload the service:

```sh
systemctl --user restart caparazon-shell.service
```

### Installer options

| Option | Purpose |
| --- | --- |
| `./install.sh` · `./install.sh -y` | Install; `-y` (or `CAPARAZON_ASSUME_YES=1`) skips prompts. |
| `CAPARAZON_SKIP_DEPS=1` | Skip dependency installation. |
| `CAPARAZON_STEAMOS_BOOTSTRAP=0` · `CAPARAZON_USER_BOOTSTRAP=0` | Skip user bootstrap on immutable systems. |
| `./install.sh desinstalar` | Remove what the script installed. |

### Requirements

- **KDE Plasma 6 on Wayland**. Plasma 5 and X11 are not supported.
- Qt 6, KDE Frameworks and the shell QML runtime (the installer checks and prepares user-space dependencies).
- **Go** to build Kabuto Shell's minimal backend during installation (on immutable systems the installer stages it in user space too).
- `ffmpeg` for animated wallpapers and thumbnails.

## Configuration

Most settings live in **Kabuto Shell Configs** (secondary menu, 猫 icon). Configuration is stored in `~/.config/caparazon/` as readable JSON and cache in `~/.cache/caparazon/`.

- **Appearance → Shape / Visual style / Palette:** bar, dock, rounded corners, visual profile and palette.
- **Kabuto Shell Configs → Bar and dock:** bar modules and placement, visibility mode (hidden, anchored or auto-hide), dock and apps.
- **Kabuto Shell Configs → Audio visualizer:** dedicated full-width card with all 16 styles, per-screen placement, color, shape, playback and aura field settings.
- **Kabuto Shell Configs → Shell:** event sounds, update status and diagnostics.
- **Wallpapers:** gallery, color scheme, transition and palette extraction. Animated wallpapers use a single QML engine; KDE receives a still fallback image to avoid duplicate decoders.
- **Battery:** low and critical battery thresholds and `UPower` charging status.

Style, palette and wallpaper changes sync with the KDE global theme and boot splash.

### Shortcuts and CLI

Default global shortcut: **Meta** opens the central menu. Shortcuts can be changed in **System Settings → Keyboard → Shortcuts**.

```sh
kabuto status                     # overall status
kabuto doctor                     # diagnostics
kabuto wallpaper list             # available wallpapers
kabuto wallpaper set <file>       # change wallpaper
kabuto style source wallpaper     # palette from wallpaper
caparazon-wm windows              # window list
caparazon-shell-ipc menu toggle   # open central menu
caparazon-shell-ipc menu2 open configs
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

The shell never talks to D-Bus or KWin directly: the Go backend delegates to KWin, KConfig, PowerDevil, KScreen, KGlobalAccel and the rest of KDE. QML consumes `caparazon-wm`, `kabuto` or the shell's own QML services.

## Documentation

| Document | Contents |
| --- | --- |
| [`docs/kde-theme.md`](docs/kde-theme.md) | KDE global theme, variants, colors, splash and wallpaper plugin. |
| [`docs/kde-shell-integration.md`](docs/kde-shell-integration.md) | KDE Plasma, KWin, D-Bus integration and known limits. |
| [`docs/kabuto-cli.md`](docs/kabuto-cli.md) | `kabuto` CLI, `caparazon-wm`, IPC and shortcuts. |
| [`docs/AGENTS-estilo-caparazon.md`](docs/AGENTS-estilo-caparazon.md) | Material 3 style and menu guide. |
| [`docs/kabuto-branding.md`](docs/kabuto-branding.md) · [`FORK.md`](FORK.md) · [`NOTICE`](NOTICE) | Branding, aliases and legal provenance. |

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
