<div align="center">

<img src="assets/kabuto-logo.svg" alt="Kabuto Shell logo: dark ink seal with the white kanji 兜" width="132">

# Kabuto Shell

**A lightweight, Material 3 desktop shell for KDE Plasma 6 on Wayland**

[![License GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-e94221?style=flat-square)](LICENSE)
[![KDE Plasma 6](https://img.shields.io/badge/KDE-Plasma%206-1d99f3?style=flat-square)](https://kde.org)
[![Wayland native](https://img.shields.io/badge/Wayland-native-16a34a?style=flat-square)](https://wayland.freedesktop.org)
[![QML and Qt 6](https://img.shields.io/badge/QML-Qt%206-41cd52?style=flat-square)](https://www.qt.io)
[![Go backend](https://img.shields.io/badge/backend-Go-00ADD8?style=flat-square)](backend)
[![Quickshell engine](https://img.shields.io/badge/engine-Quickshell-ff7a45?style=flat-square)](https://github.com/quickshell-mirror/quickshell)

[**English**](README.md) · [Español](README.es.md)

[Philosophy](#philosophy) · [Highlights](#highlights) · [Gallery](#gallery) · [Profiles](#visual-profiles) · [Install](#installation) · [Configuration](#configuration) · [CLI](#shortcuts-and-cli) · [Credits](#license-and-credits)

</div>

---

**Kabuto Shell** adds a polished desktop layer on top of **KDE Plasma 6 Wayland** without replacing Plasma: KWin and KDE services remain the engine of the desktop. Kabuto provides a floating bar, a smart dock, its own menus, notifications, animated wallpapers, an audio visualizer, and a KDE global theme synchronized with the active palette.

> Everything is configured from **Kabuto Shell Settings** and **Quick Settings**. Configuration lives in `~/.config/kabuto/` and cache in `~/.cache/kabuto/`; legal provenance and credits are in [`FORK.md`](FORK.md), [`NOTICE`](NOTICE), and at the end of this document.

## Philosophy

Kabuto Shell is not a theme or a copy: it is its **own desktop shell for KDE Plasma 6** with a lacquer, ink, and 兜 seal identity. The full manifesto is in [`PHILOSOPHY.md`](PHILOSOPHY.md).

- **KDE native**: KWin, KConfig, PowerDevil, KScreen, and KGlobalAccel stay in charge; Kabuto organizes and dresses the desktop without replacing it.
- **Lacquer and seal**: opaque tonal Material 3, the 兜 kanji as the brand, linear-kanji icons, and its own radial session seal.
- **Calm operation**: hierarchy through tone, space, and typography; motion only when it explains a change.
- **Transparent tools**: a minimal Go backend, readable JSON files, and atomic writes.
- **Resource budget**: lazy loading, visualizers that sleep in silence, and Game Mode that turns off what is disposable.
- **Appearance workshop**: 44 visual profiles, editable overrides, and `rice-*` themes built right into the shell.
- **Keyboard, mouse, and touch**: visible focus, full navigation, and a handheld mode that truly rearranges the interface.

## Highlights

| | |
| --- | --- |
| **Bar and dock** | Configurable bar with workspaces, active window (and open-window switcher), media, system monitor, optional weather, network, volume, battery, and tray; queued live notifications next to the clock. Dock with pinned apps, auto-hide, anchored mode, adjustable size, context menu (pin, move, new window, close app), and icon recoloring via OKLab projection with Auto, Projection, Duotone, Monochrome, Glow, and Original styles. Optional hot corner for the launcher. |
| **Menus and session** | Central launcher with search (Readline-style editing shortcuts) and system actions (`:` prefix: screenshots, night light, color, lock; `@` open windows to focus), emoji with categories and recent items, clipboard with pinnable entries, wallpaper gallery with favorites, random, online wallpapers, and right-click, calendar with local events and reminders, Audio category with per-app mixer, music, system monitor, Settings, persistent focus Pomodoro in Quick Settings, and a **radial session seal** with the 兜 kanji to lock, suspend, reboot, log out, or shut down. Brief native OSD for shell actions (Do Not Disturb, keep awake, night light, recording, radios, gaming). |
| **Appearance** | **Shape**, **Visual style**, **Editor**, **Palette**, and **Effects**: 44 visual profiles (including ReCore, ReCore Paper, Nothing, Waybar, Tablero, Breeze, Comic, Neon Glass, Mamba Glass, Mamba Ink, Anime Crystal, Mamba Anime, Pixel 8-bit, Pixel Mamba, Ink Watercolor, Mamba Watercolor, CRT Terminal, Texture with editable image/GIF/video/link, and eight original anime, arcade, and art-inspired languages), `rice-*` themes, direct editing of any theme with persistent overrides and factory reset. Profiles can use their own palette, the active palette, or the wallpaper-extracted palette; CRT and KWin/KScreen ICC screen filters are optional. |
| **Icons and typography** | Its own family of SVG line icons inspired by kanji strokes, always tinted from the theme, plus a 16×16 pixel set for ReCore/ReCore Paper; configurable fonts and shadows per profile. |
| **Music and visualizer** | Panel with compact vinyl or cassette, artwork, synced lyrics, and MPRIS controls. Background visualizer with 29 styles (including Lightning, the ambient Swell, LED, Aurora, Embers, and Sparkles fields, and the GPU crystal, digital rain, oscilloscope, lava, and retrowave styles), placement, color, shape, aura field, and wallpaper palette. |
| **Wallpapers** | QML engine for still images, GIFs, and video with overlapping transitions, configurable fit (crop, fit, stretch, tile, or pad), cached H.264 light copy for video and GIF (max width and fps, never upscaled), favorites, automatic rotation—optionally restricted to favorites—paused on fullscreen, online wallpapers from Wallhaven and MotionBGs from the launcher and panel, palette extraction, and synchronization with the KDE wallpaper. The wallpaper can feed the theme palette, the visualizer palette, and the Music ambient background. Includes support for the **Wallpaper Engine Steam Workshop (431960)**: native WE videos with light caching and scenes/web pages with a static preview or an optional KDE engine (`linux-wallpaperengine-kde` in `~/.local/opt`). |
| **Touch/handheld mode** | Touch UI with a slide-out side notch (left or right) that appears only where there is an active window: KDE Overview, minimize, maximize/restore, pin to all desktops, and close. Includes notch shapes, enlarged menus, virtual keyboard, and automatic dwindle tiling. |
| **KDE and SteamOS** | File search with Baloo, KRunner, Overview, and KDE activities from the launcher and Quick Settings; automatic Game Mode on fullscreen and manual Game Mode (Do Not Disturb + performance profile, restoring previous values); switching to SteamOS Game Mode when available. Manual/forget/disconnect WiFi and Bluetooth with connect/disconnect/forget. KDE global theme `Kabuto` with light and Perla variants, rounded decoration, custom splash, `ReCore` sound theme, and synchronization with the active palette and wallpaper. |
| **Battery and power** | Battery indicator based on `UPower`, configurable low/critical battery alerts, and power profiles. |
| **CLI and backend** | `kabuto` and `kabuto-wm` for status, diagnostics, wallpapers, style, panels, IPC shortcuts, and maintenance; a minimal Go backend that delegates to KWin, KConfig, PowerDevil, KScreen, and KGlobalAccel. |

## Gallery

<div align="center">
  <a href="docs/screenshots/01-escritorio.png"><img src="docs/screenshots/01-escritorio.png" alt="Kabuto Shell desktop with floating bar, dock, and background visualizer" width="100%"></a>
  <br><sub><strong>Desktop</strong> · floating bar, dock, and background visualizer</sub>
</div>

<div align="center">
  <a href="docs/screenshots/02-menu-central.png"><img src="docs/screenshots/02-menu-central.png" alt="Central application launcher with search and categories" width="32%"></a>
  <a href="docs/screenshots/03-escritorio-visualizador.png"><img src="docs/screenshots/03-escritorio-visualizador.png" alt="Desktop with background audio visualizer" width="32%"></a>
  <a href="docs/screenshots/04-ajustes-rapidos.png"><img src="docs/screenshots/04-ajustes-rapidos.png" alt="Quick Settings panel" width="32%"></a>
  <br><sub>Launcher · Background visualizer · Quick Settings</sub>
</div>

<div align="center">
  <a href="docs/screenshots/05-calendario.png"><img src="docs/screenshots/05-calendario.png" alt="Calendar panel" width="32%"></a>
  <a href="docs/screenshots/06-musica.png"><img src="docs/screenshots/06-musica.png" alt="Music panel" width="32%"></a>
  <a href="docs/screenshots/07-configs.png"><img src="docs/screenshots/07-configs.png" alt="Kabuto Shell bar and dock settings panel" width="32%"></a>
  <br><sub>Calendar · Music · Kabuto Shell Settings</sub>
</div>

## Features

### Bar, dock, and session

- **Floating bar** with reorderable modules, smart auto-hide, anchored mode, active-window chip, and an open-window switcher.
- **Smart dock** with pinned apps, context actions, anchor toggle, and OKLab icon recoloring (`auto`, `tint`, `duotone`, `mono`, `glow`, `original`).
- **Launcher and menus** with `:`, `@`, `/`, `>`, `=`, and `<` search prefixes, clipboard pins, emoji categories, PowerMenu radial seal, and native OSD.
- **Audio panel** with sink, microphone, and per-application stream cards; **music panel** with synced lyrics; **system monitor**; **calendar** with local events; **persistent Pomodoro**.

### Appearance workshop

- **44 visual profiles** grouped by family:
  - **Base**: Kabuto (opaque Material 3, Lip bar).
  - **Classics**: Dotsquared, Frutiger Aero, Frutiger Aqua, GNOME, Liquid Glass, Manga, Retro.
  - **Form languages**: Lithic, Material, Adwaita, Fluent.
  - **Originals**: Neon, Aurora, Nord, Tokyo Night, Gruvbox, Brutalist.
  - **ReCore**: ReCore (dark terminal) and ReCore Paper (warm paper).
  - **Shells**: Nothing (inspired by Nothing Phone/OS), Waybar, Tablero (widget dashboard), and Breeze (KDE Plasma).
  - **Texture**: Texture (image, GIF, video, or direct link under the theme's tonal veil).
  - **Shader languages**: Comic, Ink Watercolor, Pixel 8-bit, Pixel Mamba, Mamba Watercolor, CRT Terminal, Neon Glass, Mamba Glass, Anime Crystal, Mamba Anime, Ukiyo Tide, Umbral Moss, Pastel Dream, Iron Oni, Arcade Duel, Orbital HUD, Lunar Nacre, and Light Channel.
- **Palette source**: Own, Active, or Wallpaper. The editor exposes M3 colors, extra roles, all 13 surfaces, borders, shadows, typography, icon style (line or pixel), bar, dock, and hero media; every built-in profile can be edited as an override, reset to factory, or duplicated as a `rice-*` theme.
- **Effects**: optional per-profile CRT layer and KWin/KScreen ICC screen filters (warm light, eye care, cool, grayscale, invert, sepia, contrast, HDR, chroma, vivid, noir, amber, matrix, and custom).

### Wallpaper and audio

- **Wallpaper engine**: still images, GIFs, and muted video with overlapped transitions, Ken Burns/zoom, per-screen placement, and fit modes.
- **Light cache**: `kabuto-wallpaper optimize` creates a cached H.264 copy for heavy videos and GIFs (configurable max width and fps); cached playback swaps in without restarting or flashing.
- **Online library**: Wallhaven and MotionBGs search/download from the launcher and wallpaper panel.
- **Visualizer**: 29 styles including bars, wave, ribbon, curtain, radial, orb, spiral, petals, aura, lightning, ambient fields, and GPU shader styles, with a shared spectrum feed that sleeps when silent.

### Touch, KDE, and SteamOS

- **Handheld mode**: slide-out notch, virtual keyboard, touch-optimized panels, and automatic dwindle tiling.
- **KDE integration**: Baloo file search, KRunner, Overview, activities, `kabuto-kde-theme`, `kabuto-kde-wallpaper`, and synchronized app themes.
- **Game Mode**: automatic on fullscreen and manual from Quick Settings; suppresses notifications and visualizer work, switches to the performance profile, and restores previous state on exit.
- **SteamOS**: user-space bootstrap on immutable systems, Game Mode switching, and no root writes.

## Visual profiles

In **Kabuto Shell Settings → Appearance → Visual style** there are 44 built-in appearances with real previews. Each one changes surfaces, shape, typography, shadows, and bar/dock layout; any profile can be edited directly (saved as an override) or duplicated as a `rice-*` theme. The **Appearance texture** card lets you choose an image, animated GIF, local video, or direct `http(s)` link and its opacity for the **Texture** profile and its rices.

The style palette is chosen from **Own** (profile colors), **Active** (Appearance palette), or **Wallpaper** (extracted from the wallpaper). The editor lets you touch M3 colors and extra roles, all 13 surfaces, borders, shadows, typography, line or pixel icons, bar, dock, and hero media.

## Installation

### Quick install with curl

```sh
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash
```

The script downloads or updates Kabuto Shell in `~/.local/share/kabuto-shell` and runs the installer. It detects your distribution and uses its package manager: Debian/Ubuntu and derivatives, Arch and derivatives, Fedora and derivatives, openSUSE, Gentoo, Void, Alpine, SteamOS, Bazzite, and NixOS. If `git` is missing, it downloads a tarball; if the session lacks `bash` (for example Alpine), it can run with `sh`. On immutable systems (SteamOS, Bazzite, NixOS) it never touches the system root and keeps the runtime in user space.

Every run refreshes the checkout before installing: in a git copy it runs `pull --ff-only` (or a clean `fetch` + `reset` if the branch changed or diverged) and **stops with an error** if there are uncommitted local changes instead of running stale code (`KABUTO_FORCE_CLONE=1` replaces it with a clean copy); a tarball install is marked and refreshed automatically. When Kani is enabled (`KABUTO_RUNTIME=kani`), the installer also replaces its runtime whenever the version pinned by Kabuto changes (for example when moving to 0.1.29 with touch masks reapplied at any scale), so upgrades never leave old binaries behind.

Non-interactive install:

```sh
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash -s -- -y
```

On Plasma 6.7/SteamOS where `plasmanotify` is unavailable, the installer routes the Flatpak app notification portal to the GTK backend in `~/.config/xdg-desktop-portal/portals.conf` (without touching system files); restart the session to apply it.

The destination, repository, or branch can be changed with `KABUTO_HOME`, `KABUTO_REPO_URL`, `KABUTO_BRANCH`, and `KABUTO_TARBALL_URL`. On SteamOS, `KABUTO_STEAMOS_SYSTEM=1` authorizes using system `pacman` (not recommended; changes are lost on OS updates).

### From source

```sh
git clone https://github.com/leriart/kabuto-shell.git
cd kabuto-shell
./install.sh
```

The installer prepares the runtime in user space (`~/.local`, `~/.config/kabuto`, `~/.cache/kabuto`) and currently uses the system **quickshell** C++ engine by default. Kani remains available as an opt-in with `KABUTO_RUNTIME=kani`, installed in `~/.local/opt/kabuto-kani/` and verified by SHA-256. For an unattended install use `./install.sh -y`. When finished, restart the session or reload the service:

```sh
systemctl --user restart kabuto-shell.service
```

### Installer options

| Option | Purpose |
| --- | --- |
| `./install.sh` · `./install.sh -y` | Installs; `-y` (or `KABUTO_ASSUME_YES=1`) asks nothing. |
| `KABUTO_SKIP_DEPS=1` | Skips dependency installation. |
| `KABUTO_STEAMOS_BOOTSTRAP=0` · `KABUTO_USER_BOOTSTRAP=0` | Skips user bootstrap on immutable systems. |
| `./install.sh desinstalar` | Removes everything installed by the script. |
| `KABUTO_RUNTIME=kani` | Opts into Kani ([github.com/leriart/kani](https://github.com/leriart/kani), consumed by release) installed only in `<prefix>/opt/kabuto-kani/` and removed on uninstall. For now the default runtime is the system **quickshell** C++ binary; see `runtime/README.md`. `KABUTO_RUNTIME_BIN` forces the executable path; `KABUTO_KANI_TARBALL`/`KABUTO_KANI_SHA256` select and verify a local bundle; `KABUTO_KANI_URL` overrides the release URL; `KABUTO_QSRS_VERSION` pins the expected version. |

To build the Kani bundle in user space (without `sudo`) and measure resource use:

```sh
scripts/build-kani.sh            # bundle + sha256 in dist/ (needs QT_DIR or the user toolchain)
scripts/bench-kani.sh --service kabuto-shell.service --seconds 8
```

### Requirements

- **KDE Plasma 6 on Wayland**. Plasma 5 and X11 are not supported.
- Qt 6, KDE Frameworks, and the QML runtime for the shell (the installer checks and prepares what is needed in the user prefix).
- **Go** to build the minimal Kabuto Shell backend during installation (the installer also prepares it in user space on immutable systems).
- `ffmpeg` for animated wallpapers and thumbnails.
- Optional: `ddcutil` for external monitor brightness over DDC/CI (internal sysfs brightness does not need it).

### Distribution compatibility

Kabuto needs **KDE Plasma 6 Wayland** and **Qt 6.6 or newer**. The installer detects the family, adds repositories only when compatible with your version, and, when no package exists, builds the runtime in `~/.local` on mutable systems.

| Distribution | How the shell runtime and palette tools are obtained |
| --- | --- |
| **Ubuntu 26.04/26.10**, **Linux Mint 23** (Ubuntu 26 base) | Dux Labs PPA added automatically using `UBUNTU_CODENAME` (also works on derivatives with another `VERSION_CODENAME`). |
| **Debian 14 (forky)** and **sid** | Official Debian runtime and `matugen` from the Dux Labs OBS (Qt 6.11). |
| **Debian 13 (trixie)** | The current OBS needs Qt 6.11 and is not added to Qt 6.8; the installer installs build headers and builds the runtime in `~/.local` with the system Qt, and downloads official `matugen`. |
| **Ubuntu 24.04 / Linux Mint 22** | Ships Qt 6.4, older than the runtime's 6.6 minimum: the installer detects this, warns, and does not break the system. Use Ubuntu 26/Mint 23, a container with Qt 6.6+, or install the runtime separately. |
| **Arch, CachyOS, EndeavourOS, Manjaro** | Official Arch packages `quickshell` and `matugen` (`qt6-declarative` and `qt6-multimedia` for QML). |
| **Fedora 44/45**, **Nobara**, **Ultramarine** | Official `quickshell` and `matugen` packages; older Fedora uses the shell COPR and the `matugen` tarball. |
| **Void Linux** | Official `quickshell` and `matugen` packages. |
| **openSUSE Tumbleweed/Leap**, **Alpine**, **Gentoo** | No official package: the bootstrap installs build dependencies and builds in `~/.local` (on Gentoo the GURU overlay can also be used). On openSUSE, QML imports come from `qt6-declarative-imports` and `qt6-multimedia-imports`. |
| **SteamOS** | Extracts the runtime from SteamOS packages into `~/.local` without touching `/usr` or disabling `steamos-readonly`. |
| **Bazzite / Fedora Atomic** | Immutable root: the entire runtime goes in user space; if the image lacks the runtime, the bootstrap reports what is missing or you can use a container with Qt 6.6+. |
| **NixOS** | Installs `quickshell`, `matugen`, and `go` in the user profile with `nix profile`/`nix-env` (or add them to `home-manager`). |

## Configuration

Almost everything is adjusted from **Kabuto Shell Settings** (secondary menu, 猫 icon) and **Quick Settings**. Configuration lives in `~/.config/kabuto/` as readable JSON files and cache in `~/.cache/kabuto/`.

To keep panels uncluttered, **Kabuto Shell Settings** is split into four tabs (**Appearance**, **Interface**, **Music**, and **System**), **Wallpapers** into **Gallery**, **Settings**, and **Online**, and **Bar and dock** into **Bar** and **Dock**.

| Section | What it adjusts |
| --- | --- |
| **Appearance → Shape** | Bar, dock, and notch geometry, corners, screen wedges, background opacity (40–100%), and global accent edge (width and optional color, disabled on shader profiles). |
| **Appearance → Visual style** | 44 visual profiles with search and filters; mask shader cards are marked **High consumption**; Texture profile media (path or URL of image, GIF, or video and opacity), style palette (Own, Active, or Wallpaper), shell icons (Auto, Line, or Pixel), and profile editing/duplication. |
| **Appearance → Editor** | Identity, M3 colors and extra roles, palette sources, surfaces, shape, shadows, typography, bar, dock, and media per profile or rice; automatic saving and per-field reset. |
| **Appearance → Palette** | Material 3 palettes (`material`, `oled`, `perla`, `ghost`, `mamba-negra`), automatic hour-based mode, and style palette source. |
| **Appearance → Effects** | Optional CRT per profile/rice and per-output KWin/KScreen ICC screen filters (warm light, eye care, cool, grayscale, invert, sepia, contrast, HDR, chroma, vivid, noir, amber, matrix, and custom). |
| **Bar and dock** | Bar modules and placement (including Weather), appearance mode (hidden, anchored, or auto-hide), dock, pinned apps, icon recoloring, and launcher hot corner. |
| **Touch / handheld mode** | Enables the touch UI, chooses the notch side, and automatic tiling (`kabuto-wm handheld --set enabled=true side=right tiling=true`). In touch mode KWin's virtual keyboard appears when a text field is touched and hides when tapping outside. |
| **Audio visualizer** | Full-width card with all 29 styles (including Lightning, ambient Swell, LED, Aurora, Embers, and Sparkles, and GPU crystal, digital rain, oscilloscope, lava, and retrowave styles), density/speed, per-screen placement, color, shape, playback, aura field, and wallpaper palette. |
| **Shell** | Event sounds with the active KDE theme (`ReCore` by default), update status, and diagnostics. |
| **Wallpapers** | Gallery, online wallpapers from Wallhaven and MotionBGs, color scheme, transition, image fit, slow zoom, light cache for video/GIF (max width and fps), automatic rotation (optionally favorites only), fullscreen pause, and palette extraction. |
| **Battery** | Low/critical battery warning thresholds and charging state from `UPower`. |

Style, palette, and wallpaper changes synchronize with the **KDE global theme**, its **palette**, and the boot **splash**.

## Shortcuts and CLI

Default global shortcut: **Meta** opens the central menu through `kabuto-shell-ipc` (entry `net.local.kabuto-menu.desktop`). Shortcuts can be changed in **System Settings → Keyboard → Shortcuts**.

### Launcher search prefixes

| Prefix | Action |
| --- | --- |
| `<` | Search emojis and recent items |
| `=` | Quick calculator |
| `>` | Clipboard with pinned entries |
| `/` | System files and folders |
| `:` | System actions (screenshots, night light, color, KRunner, Overview, activities…) |
| `@` | Open windows to focus or restore |

### Common commands

```sh
kabuto status                     # overall status
kabuto doctor                     # diagnostics
kabuto wallpaper list             # available wallpapers
kabuto wallpaper set <file>       # change wallpaper
kabuto style source wallpaper     # palette from wallpaper
kabuto style profile nothing      # apply a visual profile
kabuto-wm windows                 # public windows
kabuto-shell-ipc menu toggle      # open/close central menu
kabuto-shell-ipc menu2 open configs
kabuto handheld status            # touch/handheld mode and tiling status
kabuto handheld on                # enable/disable touch UI
kabuto handheld side left         # notch on the left or right
kabuto handheld tiling off        # disable automatic tiling
kabuto-wm steamos status          # SteamOS session (game-mode/desktop-mode)
kabuto-wm activities status       # KDE activities (next/prev/set <id>)
kabuto-wm krunner toggle          # open or close KRunner
```

More commands with `kabuto --help` and `kabuto-wm --help`.

## Integration notes

- **KDE Plasma 6 Wayland only**: Kabuto does not replace KWin or Plasma services; it is not designed for other desktops or compositors.
- **Immutable systems**: on SteamOS, Bazzite, and NixOS the whole runtime lives in `~/.local`; no `sudo` is used and `/usr` is never modified. On SteamOS `steamos-readonly` stays untouched.
- **Flatpak notifications**: if the `plasmanotify` backend is missing on your Plasma, the installer prepares the user GTK portal; just restart the session or `xdg-desktop-portal`.
- **Screen filters**: ICC profiles are generated and applied per output with KScreen/KWin; disabling a filter restores each monitor's original profiles.
- **Updates**: `kabuto` and the Settings card show pending changes and warn when the repository has uncommitted local changes.

## Repository structure

```text
.
├── shell.qml                 # shell entry point
├── modules/                  # bar, dock, menus, music, wallpapers, notifications, icons
├── theme/                    # Material 3 tokens, profiles, and theme state
├── components/               # reusable surfaces, controls, shaders, and widgets
├── assets/                   # SVG icons, fonts, and logo
├── backend/                  # minimal Go backend (CLI, wallpapers, theme, services)
├── integration/              # KDE theme, app theme, and system resources
├── runtime/                  # Kani runtime integration contract
├── scripts/                  # launcher, backend build, Kani build, and diagnostics
├── tests/                    # pytest suite and logic harnesses
├── docs/screenshots/         # shell screenshots
└── docs/social-preview.png   # GitHub social preview (1280×640)
```

The shell does not talk to D-Bus or KWin directly: the Go backend delegates to KWin, KConfig, PowerDevil, KScreen, KGlobalAccel, and the rest of KDE services. QML consumes `kabuto-wm`, `kabuto`, or the shell QML services. For now the default runtime is the system **quickshell** C++ binary; `KABUTO_RUNTIME=kani` opts into Kani.

## Documentation

| Document | Contents |
| --- | --- |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Project rules, visual contracts, architecture, installer, and contributor guide. |
| [`DESIGN.md`](DESIGN.md) | Visual system, tokens, components, and layout (English summary; full Spanish design in [`docs/es/DESIGN.md`](docs/es/DESIGN.md)). |
| [`PHILOSOPHY.md`](PHILOSOPHY.md) | Identity, principles, and direction of Kabuto Shell (also in [`PHILOSOPHY.es.md`](PHILOSOPHY.es.md)). |
| [`runtime/README.md`](runtime/README.md) | Kani runtime selection, bootstrap, bundle build, and resource measurement. |
| [`integration/kde/README.md`](integration/kde/README.md) | KDE global theme structure and installation. |
| [`FORK.md`](FORK.md) · [`NOTICE`](NOTICE) | Legal provenance and project credits. |
| [`README.es.md`](README.es.md) | Spanish version of this document. |

## Development and tests

```sh
python3 -m pytest -q
cd backend && go test ./...
```

The suite never launches the real shell or touches user configuration: QML/JS modules are validated with pytest and Node harnesses, and the backend with Go tests.

## License and credits

**GPL-3.0**. See [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE). Kabuto Shell was born as a fork of [Caparazón Shell](https://github.com/ezku100/caparazon-shell) (GPL-3.0), whose authorship and original code are recognized and credited; its identity, architecture, and current evolution are its own (see [`PHILOSOPHY.md`](PHILOSOPHY.md)) and it is distributed without warranty. KDE global themes are built from **Colloid KDE** resources (GPL-3.0, included in `integration/kde/upstream/colloid/`). Great Vibes is SIL OFL 1.1 (`assets/fonts/OFL.txt`); Pixel Operator is CC0 1.0 (`assets/fonts/LICENSE-PixelOperator.txt`); the RECORD Signal Pack is CC0 1.0 (`assets/sounds/recore/LICENSE.txt`); the ReCord pixel icon subset is Apache-2.0 (`assets/icons/pixel/LICENSE-ReCord-Apache-2.0.txt`) and new original pixel icons are GPL-3.0. Solar/Lucide icons and third-party brand marks are not copied. The social preview (`docs/social-preview.svg` and `docs/social-preview.png`) is original Kabuto Shell artwork using its own logo, the Pixel Operator typeface (CC0), and a full-color project screenshot.

Credits and inspirations: **Ambxst** (Axenide, AGPL-3.0), **Ryoku** (Ryoku-dev, GPL-3.0), **Brain_Shell** (AGPL-3.0, screen-filter idea reimplemented without code copying), **Quickshell** (LGPL-3.0), **accent-theme**, **Tela Circle**, **Papirus**, and **KDE Plasma/KWin**. The **Kani** engine is a separate project by the same author, consumed by release and licensed under AGPL-3.0. Names and marks belong to their respective authors; this fork is not affiliated with them.
