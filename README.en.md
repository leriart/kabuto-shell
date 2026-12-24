<p align="center">
  <img src="assets/kabuto-logo.svg" alt="Kabuto Shell logo: white kanji 兜 (samurai helmet) on a dark ink seal" width="150">
</p>

<h1 align="center">Kabuto Shell</h1>

<p align="center">
  <strong>Quickshell desktop shell for KDE Plasma 6 · Wayland and niri (Alpha)</strong><br>
  Fork of <a href="https://github.com/ezku100/caparazon-shell">Caparazón Shell</a> · Built for SteamOS, ROG Ally and KDE desktops · GPL-3.0
</p>

<p align="center">
  <a href="LICENSE"><img alt="License GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-blue?style=for-the-badge"></a>
  <img alt="KDE Plasma 6 · Wayland" src="https://img.shields.io/badge/KDE_Plasma_6-Wayland-1d99f3?style=for-the-badge">
  <img alt="Quickshell 0.3+" src="https://img.shields.io/badge/Quickshell-0.3%2B-41cd52?style=for-the-badge">
  <img alt="niri Alpha" src="https://img.shields.io/badge/niri-Alpha-orange?style=for-the-badge">
  <img alt="SteamOS and ROG Ally" src="https://img.shields.io/badge/SteamOS-ROG_Ally-1a9fff?style=for-the-badge">
  <img alt="Fork of Caparazón Shell" src="https://img.shields.io/badge/fork-Caparaz%C3%B3n_Shell-ff2e8a?style=for-the-badge">
</p>

<p align="center">
  <strong>English</strong> · <a href="README.md">Español</a> · <a href="docs/kabuto-branding.md">Rebranding &amp; aliases (ES)</a> · <a href="FORK.md">Fork &amp; provenance (ES)</a>
</p>

---

<p align="center">
  <em>A modern, coherent desktop on KDE Plasma 6 (or niri), without configuring widget by widget.</em>
</p>

## Navigation

- [What is Kabuto Shell?](#what-is-kabuto-shell) · [Gallery](#gallery) · [Quick install](#quick-install)
- [Features](#features) · [Compatibility](#compatibility) · [Requirements and dependencies](#requirements-and-dependencies)
- [Detailed installation](#detailed-installation) · [Configuration](#configuration) · [Shortcuts and control](#shortcuts-and-control)
- [Kabuto Shell for Niri (Alpha)](#kabuto-shell-for-niri-alpha) · [Update and troubleshooting](#update-and-troubleshooting)
- [Development](#development) · [License](#license) · [Credits and inspirations](#credits-and-inspirations)

## What is Kabuto Shell?

**Kabuto Shell** is a fork of [Caparazón Shell](https://github.com/ezku100/caparazon-shell) written in QML with [Quickshell](https://github.com/quickshell-mirror/quickshell): an interface layer for **KDE Plasma 6 on Wayland** with an **Alpha** implementation for [niri](https://github.com/YaLTeR/niri). It brings together a floating bar, smart dock, menus, notifications, animated wallpapers with their own palette, visual styles inspired by Ambxst and the Lithic, Material, Adwaita and Fluent languages, and system tools in a single project.

**It does not replace KDE Plasma**: KWin and the Plasma services (power, displays, global shortcuts, accent color) remain the engine; Kabuto adds the interface, animations and a coherent experience on top. The `install.sh` / `install-curl.sh` installer works across many KDE distributions and sets up the runtime under `~/.local` on immutable systems such as SteamOS or Bazzite.

The goal: install, restart the session and get a modern desktop without configuring widget by widget.

> **Compatibility note:** the project is **Kabuto Shell**, but Caparazón's technical identifiers (`caparazon-wm`, `caparazon-shell.service`, `~/.config/caparazon`, `CAPARAZON_*` variables, etc.) are kept so existing installations do not break. The full inventory and installed aliases (`kabuto`, `kabuto-wm`, `kabuto-shell`, `kabuto-shell-ipc`, `kabuto-shell.service`, `KABUTO_*`) live in [`docs/kabuto-branding.md`](docs/kabuto-branding.md) (Spanish) and the management CLI in [`docs/kabuto-cli.md`](docs/kabuto-cli.md); legal provenance is in [`FORK.md`](FORK.md) and [`NOTICE`](NOTICE).

## Gallery

> Screenshots of the visual base inherited from Caparazón Shell on KDE Plasma with the Material style active; they are kept as documentation of the base Kabuto Shell is built on.

<div align="center">
  <a href="docs/screenshots/01-escritorio.png"><img src="docs/screenshots/01-escritorio.png" alt="Full desktop on KDE Plasma with floating bar and dock" width="100%"></a>
  <br><sub><strong>Desktop</strong> · floating bar and dock</sub>
</div>

<div align="center">
  <a href="docs/screenshots/02-menu-central.png"><img src="docs/screenshots/02-menu-central.png" alt="Central application menu with search and categories" width="32%"></a>
  <a href="docs/screenshots/03-dock-contextual.png"><img src="docs/screenshots/03-dock-contextual.png" alt="Smart Dock with context menu for a grouped app" width="32%"></a>
  <a href="docs/screenshots/04-ajustes-rapidos.png"><img src="docs/screenshots/04-ajustes-rapidos.png" alt="Quick settings panel" width="32%"></a>
  <br><sub>Central menu · Smart Dock · Quick settings</sub>
</div>

<div align="center">
  <a href="docs/screenshots/05-calendario.png"><img src="docs/screenshots/05-calendario.png" alt="Calendar panel" width="32%"></a>
  <a href="docs/screenshots/06-musica-compacto.png"><img src="docs/screenshots/06-musica-compacto.png" alt="Music panel in compact mode" width="32%"></a>
  <a href="docs/screenshots/06-musica-normal.png"><img src="docs/screenshots/06-musica-normal.png" alt="Music panel in normal mode" width="32%"></a>
  <br><sub>Calendar · Compact music · Normal music</sub>
</div>

<div align="center">
  <a href="docs/screenshots/07-monitor-sistema.png"><img src="docs/screenshots/07-monitor-sistema.png" alt="System monitor with historical graphs" width="32%"></a>
  <a href="docs/screenshots/08-configs.png"><img src="docs/screenshots/08-configs.png" alt="Kabuto Shell Configs panel" width="32%"></a>
  <br><sub>System monitor · Kabuto Shell Configs</sub>
</div>

## Quick install

```bash
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash
```

One command for **every KDE distribution** (Debian/Ubuntu, Arch and derivatives, Fedora and derivatives, openSUSE, Gentoo, Void, Alpine, SteamOS, Bazzite, NixOS…). The installer clones the fork into `~/.local/share/caparazon-shell`, detects your distribution, installs dependencies and runs `install.sh`; on immutable systems (SteamOS, Bazzite) the whole runtime stays under `~/.local` without touching the system.

- Pass installer options: `... | bash -s -- -y`
- Try the shell without restarting the session: `quickshell -p ~/.config/quickshell/caparazon`
- Full guide, variables and per-distro recipes: [Detailed installation](#detailed-installation)

> **About the repository:** `leriart/kabuto-shell` is currently private. If the remote URL is not reachable from your machine, use a local clone and run `./install.sh`, or run `install-curl.sh` from your copy pointing to your fork/branch with `KABUTO_REPO_URL` / `KABUTO_TARBALL_URL`:
>
> ```bash
> curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh \
>   | env KABUTO_REPO_URL=https://github.com/USER/kabuto-shell.git bash
> ```

## Features

### Floating bar

- **Drag & drop on the bar**: every module (clock, metric rings, tray, status icons, launcher, workspaces, active window…) can be dragged between the left, centre and right lanes or reordered within one; the clock stays centred in the bar (including when the bar width changes) and can be moved like any other module. While editing, a **Listo** button on the bar cancels any drag and turns off the rounded edit frames without closing **Bar and dock**; closing the panel or switching category also clears them immediately. Stored in `bar.json`.
- **Notifications** appear next to the clock on the side with free space, with their width clamped so they never cover other modules; they do not move the clock or the rest of the bar.
- Clock with calendar, ephemeral song-change notices, collapsible tray with remembered state, virtual desktop pager in kanji numerals, focused app, CPU/RAM/GPU/swap/network rings with tooltips, power profile, network, Bluetooth and volume.
- Top or bottom position per monitor; in dynamic mode it hides when a window approaches and reappears on a clear desktop or when the pointer reaches the edge.
- Battery indicator with charge ring and icon (UPower), battery alerts with configurable thresholds and details in the tooltip; clicking it opens **Quick settings**.
- **Unified appearance without presets**: one card with three independent tabs —**Shape**, **Visual style** and **Palette**. **Shape** chooses bar (lip, contained or pill), dock (classic, floating or integrated) and corners (rounded, square or 45° chamfer) separately, with a "From style" option and persistence in `style.json` (`shapeBar`, `shapeDock`, `shapeCorners`, `screenCorners`); lip keeps the classic fractional width while contained and pill use the full width with only their shape inset (no leftover side gaps), lip also works over gradient/halftone surfaces, and a switch adds Ambxst-style rounded screen corners (inputless overlay wedges hidden in fullscreen). **Visual style** gathers the 12 profiles (Kabuto, the 7 Ambxst styles with their colour roles, gradients and halftone, and Lithic, Material, Adwaita and Fluent) without changing the chosen palette or shape. **Palette** offers Material, OLED, Perla, Ghost and Mamba Negra with automatic mode. Ambxst profiles derive `surface`/`surfaceBright` and the `over*`, `*Container` and `*Fixed` roles like Ambxst Colors, and radial/halftone rendering follows its geometry and opacity; their control surfaces (`focus`, `primary`, `primaryFocus`, `internalbg`) bring the theme to buttons, toggles and chips too.
- Own iconography: 76 linear kanji-inspired icons in `assets/icons/line/` for the bar, launcher, secondary menu and Configs cards; a white kanji 兜 logo on a dark ink seal.

### Smart Dock

- Pinned apps and open windows grouped by application, with instance counter and context menu (new window, pin/unpin and `.desktop` actions); pinned apps can be reordered by dragging them in the dock.
- One click focuses; the next minimizes; if it was minimized, it restores.
- **Hidden** (auto-hide) by default: it tucks away when a window approaches its edge and slides out when the pointer reaches it; it can be set to **pinned** (always visible, reserving a strip) from **Bar and dock**.
- **Icons 20% larger** (29 px on a 44 px touch target), with their own **Dock size** slider in the Dock card of **Bar and dock** and auto-fit so they never overflow the monitor.
- **Full app icons, no circular theme masks**: the dock resolves icons against an index of square/icon themes (Papirus, Breeze, Adwaita, hicolor and Flatpak exports) before falling back to the session theme, avoiding Tela-circle glyphs and clipping.
- **Palette recolouring**: icons are visibly tinted with the active palette accent and their state (rest, running, focused, hovered, pressed) through fractional tinting and a halo. The Dock card can turn it off with **Recolour icons** or soften it with the **Tint strength** slider (`dockRecolorStrength` in `dock.json`).
- Auto-fit and scale configurable in `dock.json`: it automatically scales down when there are many apps. It lives on any of the four edges; on the sides it becomes a column with the compact music card.

### Menus and Configs

- **Central application menu**: search with categories, usage history, emojis, file search and clipboard; arrow keys, `Enter` and `Esc` navigation; right-click to pin to the dock or hide apps (`Ctrl+H` brings them back); **Meta** global shortcut on Plasma.
- **Calendar**: read-only Google Calendar events through a secret iCal address (no OAuth), recurrences, offline cache and notification history.
- **Music**: MPRIS with cover art, controls and mouse-wheel player switching; compact mode with vinyl and `cava` spectrum; background visualizer (bars, waves or solid) while music plays.
- **System monitor**: historical CPU/RAM/GPU/swap/network graphs, CPU temperature and model.
- **Kabuto Shell Configs**: a single **Appearance** card with **Shape** (bar, dock and corners), **Visual style** (Kabuto, 7 Ambxst, Lithic, Material, Adwaita and Fluent with live previews) and **Palette** (Material, OLED, Perla, Ghost and Mamba Negra, automatic mode) tabs; below it, Bar and dock, Battery, Scale, Music, Shell and updates. A shortcut opens the single **Bar and dock** panel. The dynamic bar uses the same slide-and-fade show/hide as the dock (and its grace timing) when the pointer approaches the edge.
- **Wallpapers**: wallpaper picker built into the secondary menu with a thumbnail gallery for still images, GIFs and muted looping videos; **user-selected wallpaper folders** (no hardcoded paths: added with the native `kdialog`/`zenity` picker and removed from the panel, persisted in `wallpaper.json`); Ax-Less-style two-layer transitions (120 ms settle, 3 s timeout, fade-out and zoomed fade-in, queued quick changes and outgoing layer cleanup) for still images, GIFs and video, with fade, zoom or slide modes, adjustable duration and optional Ken Burns zoom; on **KDE Plasma** the selected wallpaper is synced to the desktop automatically through the `org.kabuto.shell.wallpaper` plugin and `kde-wallpaper-sync.py` (the plugin draws and animates transitions; on niri the shell's own layer does it), with **Use KDE wallpaper** to release the engine; wallpaper colour extraction with matugen (9 schemes) applied to Kabuto's 5 palettes, with an ffmpeg/Python fallback.
- **Quick settings**: Wi-Fi (connect with password and forget networks), Bluetooth (pair and forget), per-app mixer, ear-bang protection, DDC/CI brightness, night light, screenshots and recording, power profile, profile card with weather and quote, persistent "do not disturb" and "keep awake".
- **Bar and dock**: single place for mode, position, monitors, sliding bar width, sliding dock size in its own card, optional recolouring with strength, module visibility/order and pinned apps; includes drag & drop directly on the bar (while the panel is open) and dock, with the **Listo** button on the bar to finish editing. The factory dock keeps the SteamOS **Modo Gaming** shortcut (`steamosctl switch-to-game-mode`).
- **Niri configs** (niri session only): monitors, windows, keyboard and compositor behavior.

### Notifications, theme and integration

- **Notifications**: the shell is an `org.freedesktop.Notifications` server; notices appear as a chip next to the clock (no toast overlay), dismiss themselves and are kept in a persistent history of the last 50 with actions; KDE event sounds with their own switch and notification volume.
- **Dynamic Material 3 theme**: palette generated from KDE's accent colour with [matugen](https://github.com/InioX/matugen) and [`accent-theme`](https://github.com/ezku100/accent-theme) or from Kabuto's wallpaper engine, live reload, five palettes, 12 visual profiles with solid/gradient/halftone surfaces and 45° cut corners, and consistent tinting; KDE/matugen/accent-theme dynamic accents with Kvantum, GTK and Konsole kept in sync.
- **Kabuto KDE global theme**: `./install.sh` installs the **Kabuto**, **Kabuto Claro** and **Kabuto Perla** global themes into `$XDG_DATA_HOME` for System Settings → Global Theme, with opaque Material 3 colour schemes synced to the shell's active palette. The Plasma styles (`kabuto`, `kabuto-light`, `kabuto-perla`) and Aurorae decorations (`Kabuto`, `KabutoLight`, `KabutoPerla`) are materialised from the complete **Colloid KDE** assets (GPL-3.0, vendored in `integration/kde/upstream/colloid/`): solid variant without blur, full panel/menu/widget artwork and dynamic recolouring with the Kabuto palette; the splash keeps the 兜 kanji. Resync with `kabuto-kde-theme --sync` and apply with `kabuto-kde-theme --apply`; see [`docs/kde-theme.md`](docs/kde-theme.md).
- **System integration**: power profile (`steamosctl` on SteamOS, Solid on Plasma, power-profiles-daemon on niri), displays and external brightness, night light, window and virtual desktop management, multi-monitor, session with Lock/Log out/Suspend/Restart/Shut down and a letter-by-letter Japanese farewell.
- **Tools**: unified `kabuto` CLI (`install`, `uninstall`/`goodbye`, `update`, `status`, `doctor`, `restart`/`quit`, `logs`, `style`, `wallpaper`, `panel`, `menu`, `ipc`, `wm`…), `caparazon-wm` CLI (alias `kabuto-wm`), `caparazon-shell-ipc`/`kabuto-shell-ipc` IPC, built-in updater with visual notice, render watchdog and repair script. See [`docs/kabuto-cli.md`](docs/kabuto-cli.md).

## Compatibility

| Implementation | Compositor | Status |
| --- | --- | --- |
| Kabuto Shell for KDE Plasma | KWin (Plasma 6, Wayland) | **Primary** |
| Kabuto Shell for Niri | niri ≥ 26.04 | **Alpha** (in development) |

| Base | KDE Plasma 6 | Niri |
| --- | --- | --- |
| **Tested:** [Soplos Linux](https://soploslinux.com/) (Debian Testing), [PikaOS 4](https://www.pikaos.com/) (Debian Sid), [Kubuntu 26.10](https://kubuntu.org/) | Installed and run | Installed and run |
| Other Debian Testing/Sid and Ubuntu 26.10 with Plasma 6 | Potentially compatible | Potentially compatible |
| Arch/CachyOS/EndeavourOS/Manjaro, Fedora KDE/Nobara/Rocky, openSUSE Tumbleweed, Gentoo, Void, Alpine | Potentially compatible | Potentially compatible |
| [SteamOS](https://store.steampowered.com/steamos) (Desktop Mode) and [Bazzite](https://bazzite.gg/) KDE | Potentially compatible (runtime under `~/.local`) | — |
| NixOS (no imperative manager; home-manager) | Potentially compatible | Potentially compatible |

- **Tested:** the project installs and runs on that base as documented in this README.
- **Potentially compatible:** meets the requirements (Qt 6, Quickshell 0.3+, Plasma 6 or niri 26.04) but has not been verified first-hand.

Requires **Plasma 6 on Wayland** (KWin, KGlobalAccel, Solid and kscreen) or **niri ≥ 26.04**. Does not support Plasma 5 or X11.

## Requirements and dependencies

### Prerequisites

- **KDE Plasma 6 on Wayland** (primary implementation) or **niri ≥ 26.04** (Alpha implementation). Does not work on X11 sessions.
- **Quickshell 0.3 or newer**: the engine that runs the shell.
- x86_64 architecture (the one used by the referenced external packages).

### Main dependencies

| Tool | APT package | What it is used for |
| --- | --- | --- |
| `quickshell` | `quickshell` | QML engine: runs the whole shell |
| Qt QML modules | `qml6-module-qtquick-effects`, `qml6-module-qtquick-layouts`, `qml6-module-qtquick-shapes`, `qml6-module-qtmultimedia` | Effects (`MultiEffect`, shadows and glass), layouts, shapes (dock `Shape`) and video for animated wallpapers; `quickshell` does not pull them in |
| `python3` | `python3` | Google Calendar (`gcal.py`), spectrum (`spectrumfeed.py`), clipboard history, desktops daemon |
| `bash` / `coreutils` / `sed` / `awk` | already present | Internal scripts (launcher, resource monitor, app launching) |
| Theme fonts | `fonts-noto-core` and `fonts-noto-cjk` | Noto Sans Display, Noto Serif and Noto Sans CJK JP for UI and kanji |

<details>
<summary><strong>Functional dependencies</strong> (without them the shell starts, but the related feature does not work)</summary>

| Tool | APT package | Functionality it enables | Implementation |
| --- | --- | --- | --- |
| `qdbus6` | `qdbus-qt6` | Power profile with Solid, logout, desktops bridge | Plasma (and detection on niri) |
| `dbus-monitor` | `dbus-bin` | Watching desktop changes for the KWin bridge | Both |
| `gdbus` | `libglib2.0-bin` | KWin window actions and live global shortcut | Plasma |
| `kscreen-doctor` | `libkscreen-bin` | Primary monitor and display status | Plasma |
| `kreadconfig6` / `kwriteconfig6` | `libkf6config-bin` | KDE accent and theme, theme sync, KWin night light | Plasma (and sync on niri) |
| `kbuildsycoca6` | `libkf6service-bin` | Refreshing the app cache; niri startup snippet | Both |
| `wl-paste` | `wl-clipboard` | Clipboard history (`wl-paste --watch`) | Both |
| `matugen` | `matugen` (Dux Labs on Debian/Ubuntu) | Material 3 palettes for the dynamic theme | Plasma (`accent-theme`); on niri uses the fallback palette |
| `inotifywait` | `inotify-tools` | Watcher for the `accent-theme` engine | Plasma |
| `flock` | `util-linux` | Lock for the updater and the history writer | Both |
| `git` | `git` | Cloning/updating `accent-theme` and the updater | Both |
| `python3-dateutil` | `python3-dateutil` | Calendar recurrences (weekly/monthly rules, `EXDATE`) | Both |
| `python3-gi` | `python3-gi` | Desktops daemon (`ezku-desktops-daemon.py`) | Both |
| `curl` | `curl` | Weather (Open-Meteo) and IP geolocation | Both |
| `cava` | `cava` | Spectrum for compact Music mode | Both |
| `mpv` | `mpv` | Notification and event sounds (XDG/KDE sound themes) | Both |
| `ddcutil` | `ddcutil` | External monitor brightness via DDC/CI | Both |
| `flatpak` | `flatpak` | Screen recording with GPU Screen Recorder (`com.dec05eba.gpu_screen_recorder`) | Both |
| `playerctl` | `playerctl` | Media keys in the niri `binds` block | Niri |
| `powerprofilesctl` | `power-profiles-daemon` | Power profile outside Plasma | Niri |
| `wlsunset` | `wlsunset` | Night light outside KWin | Niri |
| `xdg-user-dir` | `xdg-user-dirs` | Destination folders for recordings and screenshots | Both |
| `spectacle` | `kde-spectacle` | Screenshots (on niri native compositor capture is used) | Plasma |

</details>

<details>
<summary><strong>Integration dependencies</strong> (connect the shell to KDE Plasma, KWin and the desktop)</summary>

| Component | APT package | What it is used for |
| --- | --- | --- |
| KWin + Plasma 6 | `plasma-workspace` | Compositor, KGlobalAccel (`Meta`), power, accent color |
| KWin scripts | included in KWin | `KWinActiveTitle.js`, `KWinWindowAction.js` and `ezkudesktops` for windows, desktops and actions |
| KDE Polkit | `polkit-kde-agent-1` | Authentication dialogs (the niri dotfile starts `plasma-polkit-agent.service`) |
| PipeWire + WirePlumber | `pipewire`, `wireplumber` | Volume meters, devices and recording audio |
| NetworkManager | `network-manager` | Network and Wi-Fi panel (`Quickshell.Networking`) |
| BlueZ | `bluez` | Bluetooth panel (`Quickshell.Bluetooth`) |
| XDG portals | `xdg-desktop-portal-kde` (Plasma) · `xdg-desktop-portal-gnome` (niri) | File picker, printing, screenshots and permissions |

</details>

<details>
<summary><strong>Optional dependencies</strong> (only for specific features)</summary>

| Tool | APT package | Optional feature |
| --- | --- | --- |
| `wtype` | not in Debian; see [wtype](https://github.com/atx/wtype) | Paste the emoji into the focused app on niri; without it, it stays copied to the clipboard |
| `ydotool` | `ydotool` | Alternative to `wtype` for pasting the emoji on KWin |
| `steam`, `dolphin`, `flatpak`/Zen Browser, `waydroid` | per app | Sample dock pins; works with any `.desktop` |
| `xdg-desktop-portal-gnome` + `gnome-keyring` | same packages | Desktop portal and keyring in niri sessions |
| `waywallen-layer-shell` | [waywallen-display release](https://github.com/waywallen/waywallen-display/releases) | Waywallen animated wallpaper on niri |

</details>

## Detailed installation

### Manual install from the clone

```bash
# Requires access to the fork repository (currently private) or a local clone
git clone https://github.com/leriart/kabuto-shell.git
cd kabuto-shell
./install.sh

# Or, if you prefer the original Caparazón Shell upstream:
# git clone https://github.com/ezku100/caparazon-shell.git
```

If you already have a local clone, enter it and run `./install.sh`. The curl installer clones the fork into `~/.local/share/caparazon-shell` (or downloads the tarball if `git` is missing) and runs `install.sh` with your arguments.

`install-curl.sh` variables: `KABUTO_REPO_URL` / `CAPARAZON_REPO_URL` (repo source), `KABUTO_TARBALL_URL` / `CAPARAZON_TARBALL_URL` (alternative tarball), `KABUTO_HOME` / `CAPARAZON_HOME` (destination; defaults to `~/.local/share/caparazon-shell`) and `CAPARAZON_STEAMOS_SYSTEM=1` (authorizes `pacman` on SteamOS; not recommended). Log prefix is `[kabuto]`.

```bash
curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh \
  | env KABUTO_REPO_URL=https://github.com/USER/kabuto-shell.git \
        KABUTO_TARBALL_URL=https://github.com/USER/kabuto-shell/archive/refs/heads/main.tar.gz \
        KABUTO_HOME="$HOME/.local/share/kabuto-shell" \
        bash -s -- -y
```

### What the installer does

1. Checks `quickshell` and `python3-dateutil`; if missing, prints the exact `apt` command.
2. Copies the shell to `~/.config/quickshell/caparazon` (compatibility path; reuses the existing copy if startup already points to it).
3. Installs the `caparazon-shell.service` user unit, which starts with the session and restarts the shell if it crashes; the launcher (`scripts/caparazon-shell`) applies scale and session environment.
4. Installs into `~/.local/bin` (`kabuto`, `caparazon-wm`, `caparazon-shell-ipc`, `caparazon-shell-path`, watchdog, updater, `ezku-desktops` daemon) and the KWin script `ezkudesktops`; creates the `kabuto-*` aliases.
5. Registers the **Meta** global shortcut in `kglobalshortcutsrc` (moves Plasma's launcher to `Alt+F1`). On niri shortcuts live in the `binds` block.
6. Clones the [`accent-theme`](https://github.com/ezku100/accent-theme) engine, registers the templates for the five styles, generates the palettes and validates that no token is missing. On niri this is skipped and the shell uses its fallback palette.
7. Asks before copying the niri dotfile (only if `~/.config/niri/config.kdl` does not exist). On Plasma answer `n`.
8. Installs the automatic updater (`~/.config/caparazon/update.conf`).

### Options and variables

```bash
./install.sh                # installs (asks before copying the niri dotfile)
./install.sh -y             # installs without asking (accepts the niri dotfile)
./install.sh desinstalar    # removes everything it installed
./install.sh help           # help
```

| Variable | Effect |
| --- | --- |
| `CAPARAZON_ASSUME_YES=1` | Equivalent to `-y` (no questions) |
| `CAPARAZON_COMPOSITOR=kde\|niri` | Forces session detection |
| `CAPARAZON_SKIP_DEPS=1` / `CAPARAZON_ALLOW_UNSUPPORTED=1` | Skips dependencies / continues on unsupported environments at your own risk |
| `CAPARAZON_STEAMOS_SYSTEM=1` | On SteamOS authorizes `pacman` packages (not recommended: lost on updates) |
| `CAPARAZON_STEAMOS_BOOTSTRAP=0` / `CAPARAZON_USER_BOOTSTRAP=0` | Skips the user bootstrap on immutable systems |
| `CAPARAZON_QUICKSHELL_REF` / `CAPARAZON_MATUGEN_VERSION` | Pins the version/branch compiled or downloaded by the bootstrap |
| `ACCENT_THEME_REPO` / `ACCENT_THEME_SOURCE` | Point to another theme engine repo/copy |
| `CAPARAZON_HOME` / `KABUTO_HOME` | Clone destination in `install-curl.sh` (defaults to `~/.local/share/caparazon-shell`) |
| `KABUTO_REPO_URL` / `KABUTO_TARBALL_URL` | Alternative repo/tarball source in `install-curl.sh` |

### Per-distro recipes (KDE Plasma)

Common KDE/Plasma packages usually ship with the desktop; these recipes cover minimal installs. The curl installer automates the same purpose for the other families.

<details>
<summary><strong>Debian / Ubuntu (Soplos Linux, PikaOS, Kubuntu 26.10 and derivatives)</strong></summary>

Add the Dux Labs repository that provides `matugen` (and `quickshell` on Ubuntu): use `Debian_Testing` for Soplos, `Debian_Unstable` for plain Debian Sid or the `ppa:duxlabs/dux-repo` PPA on Ubuntu 26.10. PikaOS already ships `quickshell` and `matugen` in its repositories.

```bash
# 1) Dux Labs repository (switch Debian_Testing to Debian_Unstable on Sid)
sudo install -dm755 /etc/apt/keyrings
curl -fsSL https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/Release.key \
  | gpg --dearmor | sudo tee /etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg >/dev/null
echo 'deb [signed-by=/etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg] https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/ /' \
  | sudo tee /etc/apt/sources.list.d/dux-repo.list
# Ubuntu 26.10 / Kubuntu 26.10: sudo add-apt-repository -y ppa:duxlabs/dux-repo

# 2) Flathub (screen recording)
sudo apt install -y flatpak
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# 3) Everything Kabuto Shell needs on KDE Plasma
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

# 4) Screen recorder (Flatpak)
flatpak install -y flathub com.dec05eba.gpu_screen_recorder
```

Notes:

- Screen recording goes **through Flatpak** (`flatpak run com.dec05eba.gpu_screen_recorder`); the `gpu-screen-recorder` package from `universe` is not used by the shell.
- `kde-spectacle` ships with Kubuntu; add it if your installation is minimal.
- Do not install `power-profiles-daemon` on Plasma: powerdevil manages the profile and both may fight over the CPU governor. It is only needed on niri.

</details>

### Try the shell immediately

```bash
quickshell -p ~/.config/quickshell/caparazon
```

It works even without restarting the session; on the next login it starts on its own. If you installed while Plasma was already open, restart KWin or the session so it picks up the global shortcut.

### Manual global shortcut on KDE

The installer creates `~/.local/share/applications/net.local.quickshell-2.desktop` and writes the shortcut in `~/.config/kglobalshortcutsrc`, but KWin applies it when the session restarts. If **Meta** still opens Plasma's launcher:

1. Open **System Settings → Keyboard → Shortcuts**, look for **Kabuto Menu** (section **System Services**) and assign **Meta**.
2. Change **Activate Application Launcher** from **Meta** to **Alt+F1** or remove its shortcut: KGlobalAccel does not trigger two actions with the same key.
3. Or edit `~/.config/kglobalshortcutsrc` by hand:

   ```ini
   [services][net.local.quickshell-2.desktop]
   _launch=Meta
   ```

   Then run `kbuildsycoca6 --noincremental` and restart the session (or KWin).

The command the shortcut launches is `quickshell -p ~/.config/quickshell/caparazon ipc call menu toggle`.

### SteamOS, Bazzite and immutable systems

SteamOS (Steam Deck, ROG Ally and compatible consoles) has an **immutable, read-only** root: every update rewrites `/usr` and `/etc`, while `/home`, Flatpak and `/var` persist. That is why the Kabuto Shell runtime lives entirely under `/home` (`~/.config/quickshell/caparazon`, `~/.local/bin`, `systemd --user`).

The curl installer detects SteamOS and runs the user bootstrap (`packaging/user-bootstrap.sh` + `packaging/steamos-runtime.sh`): it extracts with `pacman -Sp` (no sudo) `quickshell`, `matugen`, `inotify-tools`, `wl-clipboard`, `python-dateutil`, `mpv`, `cava` and the `Tela-circle-black-dark`/`Papirus` icons into `~/.local`, without compiling or touching the system. Bazzite (Fedora Atomic) follows the same approach via `~/.local`/Homebrew and leaves `rpm-ostree` untouched.

- **Recommended:** enter Desktop Mode, do not run `steamos-readonly disable` or `pacman -S` over `/usr`, and run the regular curl command. To skip the bootstrap: `CAPARAZON_STEAMOS_BOOTSTRAP=0` or `CAPARAZON_USER_BOOTSTRAP=0`.
- **Survives:** `/home` (`~/.config`, `~/.local`), Flatpak, `/var` (watch out for bulky caches) and the `Meta` shortcut persisted in `kglobalshortcutsrc` (KWin applies it after a session restart).
- **Gets wiped:** `pacman`/AUR packages in `/usr` and changes in `/etc`. `CAPARAZON_STEAMOS_SYSTEM=1` authorizes `pacman` on SteamOS and is not recommended because it is lost on the next update.
- **Avoid:** persistent overlays over `/` (their own author advises against them) and large caches in `/var`; optional features without their tool (recording, `ddcutil`, `cava`, `wtype`) do not break the shell.
- **If you already disabled read-only mode:** reinstall Quickshell/`matugen` under `~/.local` (the bootstrap does this), run the curl command again without `CAPARAZON_STEAMOS_SYSTEM=1` and go back to `sudo steamos-readonly enable`.

Flathub for screen recording: `flatpak install flathub com.dec05eba.gpu_screen_recorder`.

## Configuration

Almost everything is adjusted from the shell itself, in **Kabuto Shell Configs** (kanji 猫) in the secondary menu. The files the shell writes are readable JSON in `~/.config/caparazon/` (compatibility path):

| File | Content |
| --- | --- |
| `display.json` | Bar position (`barPosition`) and dock position (`dockPosition`), screens showing bar and dock, anchored bar |
| `dock.json` | Anchored dock (`dockPinned`), scale (`dockScale`), recolouring and strength (`dockRecolor`, `dockRecolorStrength`) and pinned apps |
| `bar.json` | Visible modules and their order in the free `left`, `center` and `right` lanes |
| `hidden-apps.json` | Apps hidden from the menu (`Ctrl+H` shows them) |
| `tray.json` | Collapsed or expanded tray |
| `style.json` | Palette (Material, OLED, Perla, Ghost, Mamba Negra), visual profile (`profile`), palette source (`accent` or `wallpaper`), auto mode and shell shape (`shapeBar`, `shapeDock`, `shapeCorners`) |
| `wallpaper.json` | Kabuto wallpaper engine: current wallpaper, folders, matugen scheme, wallpaper colours, transition and slow zoom |
| `scale.env` | Interface scale (`QT_SCALE_FACTOR`, chosen with the scale selector) |
| `sound.json` | Event sounds switch and notification volume |
| `calendar.json` | Connected Google calendars (iCal addresses; permissions 600) |
| `weather.json` | Coordinates for weather (if missing, geolocated once by IP) |
| `record.json` | Recording options (resolution, fps, cursor, codec, audio) |
| `notifications.json` | Persistent history of the last 50 notifications (text, urgency, actions) |
| `quick.json` | Persistent "do not disturb" and "keep awake" state |
| `quick-settings.json` | Persistent Quick settings preferences (e.g. ear-bang protection) |
| `update.conf` | Clone path, branch and active copy for the updater |

In `~/.cache/caparazon/` live the generated palettes (`colors.json`, the per-style ones and the wallpaper's `colors-wallpaper-*.json`), wallpaper thumbnails, clipboard history, calendar and weather cache, and the updater log (`update.log`).

### Positions, monitors and scale

- **Bar**: top or bottom, per screen (primary and secondary separately); the primary monitor is resolved by `caparazon-wm primary-output`. The bar cannot be turned off on all screens; where it is off, its menus still open from the dock or shortcuts.
- **Dock**: four edges; on the sides it becomes a column. It can be hidden (slides out when the pointer approaches) or pinned; the dock can be turned off entirely.
- **Scale**: Configs → *Scale* applies a factor (`0.5`–`1.5`) in `~/.config/caparazon/scale.env` and reloads the systemd service, which reads it as an `EnvironmentFile`. If missing, it starts at scale 1.

### Theme and color styles

- The palette is generated by the `accent-theme` engine from KDE's accent color; the shell reads `~/.cache/caparazon/colors.json` and reloads live. Engine status: `~/.local/bin/accent-theme doctor`.
- Five palettes switchable live in Configs → *Appearance → Palette*: **Material**, **OLED**, **Perla** (light), **Ghost** and **Mamba Negra**; they combine with the visual style chosen in *Appearance → Visual style*.
- KDE/matugen/accent-theme dynamic accents are synced with Kvantum, GTK and Konsole. On niri, icon and cursor themes are changed from Configs (`caparazon-wm icon-theme --set Papirus`, `caparazon-wm cursor-theme --set …`); watching `kdeglobals` propagates KDE theme changes to niri and GTK.

### Battery and power profile

The bar shows a battery indicator with charge ring and icon (UPower): clicking it opens **Quick settings**, where charge status and remaining time also appear; percentage and time are shown in the tooltip. Battery alerts have configurable thresholds and fire once without a charger. The power profile chip changes the profile with a tap/click or with the wheel; manually:

```bash
caparazon-wm power-profile               # current status (JSON)
caparazon-wm power-profile --set balanced
```

On SteamOS it uses `steamosctl` (low-power / balanced / performance), on Plasma Solid (powerdevil) and on niri `power-profiles-daemon`; it only cycles through the profiles available on your hardware.

### Google Calendar

1. On [calendar.google.com](https://calendar.google.com/calendar/u/0/r/settings), go to **Integrate calendar** and copy the **Secret address in iCal format** (`…/basic.ics`). Treat it like a password.
2. In the shell: secondary menu → **Calendar** → **G** button.
3. **Paste** takes the address from the clipboard; give it a name and color and **Save**.

15-minute cache in `~/.cache/caparazon/calendar/`; without network it shows the last seen items. Read-only: it does not create or edit events.

### Music

- Cover art comes from MPRIS; for YouTube videos, from the video thumbnail (`xesam:url`). The wheel switches players and compact mode keeps the large cover with vinyl and `cava` spectrum.
- **Configs → Music** selects the background visualizer: **bars**, **waves** or **solid** rise from the bottom edge and fill the bottom quarter of the primary screen, over the wallpaper and behind bar, dock and windows. The solid style uses thin, closely packed opaque bars with the compact-mode gradient; each bar uses its own spectrum band and grows upward only. They disappear on pause or silence, and it only draws and runs `cava` while music is playing.
- The mode and visualizer choices are remembered in `~/.cache/caparazon/music-panel.json`.

## Shortcuts and control

### KDE Plasma

| Action | How |
| --- | --- |
| Open/close the central app menu | **Meta** key (global shortcut registered by the installer) |
| Navigate the central menu | Arrow keys `↑` `↓` `←` `→`, `Enter` to open, `Esc` to close or clear |
| Show/hide hidden apps in the menu | `Ctrl+H` with the menu open |
| Open the secondary menu | Click the clock in the bar |
| Close menus/panels | `Esc` |
| Change power profile | Click or scroll over the power/battery chip |
| Switch music players | Scroll over the music panel |
| Pin/unpin apps or open `.desktop` actions | Right-click an app in the dock |

If the **Meta** key still opens Plasma's launcher, see [Manual global shortcut on KDE](#manual-global-shortcut-on-kde).

### niri (Alpha)

They live in `integration/niri/config.d/70-binds.kdl` (shell shortcuts and the most used ones are shown):

| Shortcut | Action |
| --- | --- |
| `Mod+Space` | Central application menu (`Mod+D` maximizes the column) |
| `Mod+Shift+C` / `Mod+Shift+A` / `Mod+Shift+M` | Calendar / Music / System monitor |
| `Mod+Shift+S` / `Mod+Shift+E` / `Mod+Shift+P` | Kabuto Shell Configs / Session menu / Turn off monitors |
| `Mod+Q` | Close active window |
| `Mod+F` / `Mod+A` | Fullscreen / floating window |
| `Mod+1` … `Mod+9` | Go to desktop N |
| `Mod+Shift+1` … `Mod+Shift+9` | Move window to desktop N |
| `Mod+←` `→` `↑` `↓` / `Mod+Ctrl+←` `→` `↑` `↓` | Move window / move focus only |
| `Mod+H` `J` `K` `L` | Vim-style focus (columns/windows) |
| `Mod+Return` / `Mod+E` / `Mod+O` | Terminal (`kitty`) / Files (`Dolphin`) / Niri overview |
| `Mod+Shift+/` | Shortcut overlay |
| `Mod+Comma` / `Mod+Period` | Consume/expel window into/from column |

### IPC control (terminal or scripts)

Menus open from the terminal or scripts with `caparazon-shell-ipc` or its `kabuto-shell-ipc` alias:

```bash
caparazon-shell-ipc menu2 open configs     # Kabuto Shell Configs
caparazon-shell-ipc menu2 open fondos      # wallpaper picker
caparazon-shell-ipc menu toggle            # central menu
caparazon-shell-ipc power toggle           # session menu
```

More diagnostic commands in [Development](#development).

## Kabuto Shell for Niri (Alpha)

> **Status: ALPHA.** In active development; may change without notice. It is the same shell adapted to the [niri](https://github.com/YaLTeR/niri) compositor (≥ 26.04).

Kabuto Shell for Niri uses `niri msg --json` IPC instead of D-Bus/KWin, shortcuts live in the niri dotfile and the icon theme is set by the shell.

| | KDE Plasma | Niri (Alpha) |
| --- | --- | --- |
| Status | Primary | Alpha |
| Detection | `caparazon-wm detect` → `kwin` | `caparazon-wm detect` → `niri` |
| Dynamic theme | `accent-theme` + matugen engine | Fallback Material palette; KDE→niri/GTK sync via `kde-theme-sync` |
| Shortcuts | `kglobalshortcutsrc` (`Meta`) | Dotfile `binds` block |
| Desktops and windows | KWin scripts + `org.ezku.Desktops` | Native niri IPC |
| Second dock click | Minimizes | Does not minimize (niri exposes no minimize over IPC) |
| Screenshots | `spectacle` | Native niri capture |

### Niri-specific requirements

| Component | Package / source | What it is used for |
| --- | --- | --- |
| `niri` ≥ 26.04 | Dux Labs (Debian/Ubuntu) or your distro repos | Compositor; pulls `xwayland-satellite` for X11 apps |
| `playerctl` | `playerctl` | Media keys in the `binds` block |
| `power-profiles-daemon` | `power-profiles-daemon` | Power profile (no powerdevil on niri) |
| `papirus-icon-theme` | `papirus-icon-theme` | Default icon theme on niri |
| `wlsunset` | `wlsunset` | Night light outside KWin |
| `xdg-desktop-portal-gnome` | same package with `--no-install-recommends` | File picker, screenshots and permissions |
| `gnome-keyring` | `gnome-keyring` | Secret portal |
| `polkit-kde-agent-1` | `polkit-kde-agent-1` | Authentication dialogs (`plasma-polkit-agent.service`) |
| `kitty` | `kitty` | Terminal for `Mod+Return` (replace with yours) |
| `waywallen-layer-shell` | [waywallen-display release](https://github.com/waywallen/waywallen-display/releases) → `~/.local/bin` | Waywallen animated background (manual release) |

The Dux Labs repository is the same as in [Requirements and dependencies](#requirements-and-dependencies); on Debian use the `Debian_Testing`/`Debian_Unstable` OBS channel and on Ubuntu the `ppa:duxlabs/dux-repo` PPA. If you already added it for `matugen`, only these packages are missing:

```bash
sudo apt update
sudo apt install -y \
  niri playerctl power-profiles-daemon papirus-icon-theme wlsunset kitty \
  polkit-kde-agent-1 gnome-keyring
sudo apt install -y --no-install-recommends xdg-desktop-portal-gnome

# Waywallen background (optional): manual release
tar -xzf waywallen-layer-shell-<version>-<arch>.tar.gz
install -Dm755 waywallen-layer-shell-<version>-<arch>/waywallen-layer-shell ~/.local/bin/
```

`--no-install-recommends` avoids pulling `gnome-shell`, `gnome-settings-daemon` and `papers`. If you also use Plasma, install `power-profiles-daemon` only if you use niri daily: powerdevil and this daemon may fight over the CPU governor.

### Installation on niri

The same `./install.sh` detects the niri session and adapts everything:

- Does not install `accent-theme` (Plasma-only); uses the fallback Material palette.
- Does not touch `kglobalshortcutsrc`: shortcuts live in the dotfile's `binds` block.
- Asks before copying the dotfile to `~/.config/niri/config.kdl` and only if it does not exist (`./install.sh -y` accepts without asking; if one already exists, it suggests `diff`).
- Adjusts the icon theme in the niri config if the pointed theme does not exist (chooses among KDE's, `Papirus-Dark`, `Tela-circle-dark`, `Adwaita` and `breeze`) and validates the dotfile with `niri validate`.

Session startup is covered by `integration/niri/config.d/50-startup.kdl`: imports the environment for systemd, rebuilds the app cache (`kbuildsycoca6`), starts the Waywallen background if installed, lone-column maximization (`niri-solo-maximize`), the KDE polkit agent and the GNOME portal.

### Application theme on niri

On niri there is no Plasma to repaint GTK and Qt. The `accent-theme` engine generates the palette from the Waywallen wallpaper and writes the colors for GTK 3/4, Qt and `kdeglobals`. The wallpaper watcher is the `accent-theme` engine, which applies the palette without going through the shell; icon or cursor theme changes in KDE are read from `kdeglobals` and propagated to niri and GTK.

```bash
caparazon-wm theme status      # automatic theme status (JSON)
caparazon-wm kde-theme-sync    # brings KDE themes to niri and GTK
```

The installer copies the application templates (GTK 3/4, Qt5/Qt6 via `qt5ct`/`qt6ct` and Kvantum) to `~/.config/caparazon/app-theme/`. The commands `caparazon-wm app-theme` and `caparazon-wm app-theme --set <token>` write the palette to specific apps (cava, ghostty, kitty, konsole, Steam, Zen, Kate, Heroic) for diagnostics and scripts; the **Niri configs** panels (monitors, windows, keyboard and compositor behavior) no longer use them.

### Keyboard shortcuts on niri

They live in `integration/niri/config.d/70-binds.kdl`; the shell shortcut summary is in [Shortcuts and control](#shortcuts-and-control), and the dotfile also includes window, monitor, multimedia and screenshot shortcuts.

## Update and troubleshooting

### Updates and uninstall

The shell updates itself:

- Every hour (and 20 s after starting) it checks GitHub. If there are new commits, a chip with a red dot appears next to the clock.
- Clicking it opens Configs → **Update now**, which pulls the changes, runs `install.sh` and restarts the shell in a transient unit (`caparazon-update`).
- **Check for updates** queries immediately and shows the result in the row. If the clone has uncommitted local changes, the button is grayed out. Each attempt is logged in `~/.cache/caparazon/update.log`.

Manually:

```bash
cd kabuto-shell   # or your clone folder
git pull --ff-only
./install.sh
```

To uninstall: `./install.sh desinstalar`. It removes the installed copy, the systemd service, the binaries in `~/.local/bin`, the KWin script, the global shortcut and the theme engine registration. It does not touch your configuration or the niri dotfile.

### Troubleshooting

- **The shell does not appear after restarting:** `bash scripts/caparazon-repair` fixes launcher permissions, rewrites the service pointing to the current folder, reloads systemd and restarts the shell, leaving the report in `~/caparazon-repair.log`.
- **Status and logs:** `systemctl --user status caparazon-shell.service` and `journalctl --user -u caparazon-shell.service -f`. If the service got locked out, run `systemctl --user reset-failed caparazon-shell.service` and start it again.
- **No icons:** on Plasma, check that KDE's icon theme is installed. On niri, the shell uses `CAPARAZON_ICON_THEME` from the niri config; install `papirus-icon-theme` or choose another theme in Configs → *Icons*.
- **A specific feature is missing** (spectrum, recording, sounds, external brightness…): check the tables in [Requirements and dependencies](#requirements-and-dependencies).
- **The Meta key does not open the menu:** see [Manual global shortcut on KDE](#manual-global-shortcut-on-kde).
- **On SteamOS it does not start or libraries are missing:** the runtime must be under `~/.local`; repeat the bootstrap (without `CAPARAZON_STEAMOS_BOOTSTRAP=0`) and check that `~/.local/bin` is in the session's `PATH` (`10-caparazon-path.sh`). See [SteamOS, Bazzite and immutable systems](#steamos-bazzite-and-immutable-systems).
- **Broken dependencies after switching branches or updating:** run `./install.sh` again; if the clone has local changes, the automatic updater deliberately refuses to update.

## Development

### Repository structure

```text
kabuto-shell/
├── shell.qml              # entry point: global services and state
├── modules/
│   ├── bar/               # bar, tray, pagers, meters, session menu
│   ├── dock/              # dock, pinned apps, auto-fit, music widget
│   ├── appmenu/           # central menu, emojis, clipboard, pins
│   ├── secondmenu/        # calendar, music, system, configs, niri configs…
│   ├── music/             # spectrum, covers, vinyl, visualizer
│   ├── wallpaper/         # wallpaper engine, A/B layer, transitions and picker
│   ├── icons/             # icon resolution and theme watching
│   └── profile/           # user avatar and name
├── theme/                 # tokens, palettes, StyleProfiles.js, WallpaperSettings
├── components/            # shared visual pieces (StyledSurface, HoverChip)
├── scripts/               # launcher, repair, sounds, lyrics and wallpaper
├── integration/
│   ├── bin/               # kabuto, caparazon-wm, watchdog, updater, IPC
│   ├── kwin/              # KWin scripts (windows and desktops)
│   ├── niri/              # modular niri dotfile (config.d/)
│   ├── systemd/           # caparazon-shell.service user unit
│   ├── theme/             # accent-theme templates and descriptors
│   └── autostart/         # session startup bridges
├── assets/
│   ├── fonts/             # signature typography (Great Vibes, OFL)
│   ├── icons/bar/         # bar SVG icons
│   ├── icons/line/        # 76 linear kanji-inspired icons
│   └── kabuto-logo.svg    # fork logo: dark ink seal with white kanji 兜
├── docs/
│   ├── kabuto-branding.md # inventory, rebranding and compatibility aliases (ES)
│   ├── ambxst-survey.md   # Ambxst ideas survey (ES)
│   ├── ryoku-survey.md    # Ryoku ideas survey (ES)
│   ├── style-references.md # style references (Ryoku, Ambxst, Ax-Less, M3…) (ES)
│   └── screenshots/       # screenshots
├── tests/                 # pytest suite (QML, CLI and dotfile contracts)
├── AGENTS.md              # contribution guide and icon style guide
├── NOTICE / FORK.md       # fork attribution and provenance
├── pyproject.toml         # Python metadata (kabuto-shell)
└── install.sh / install-curl.sh
```

`shell.qml` creates a single instance of each service and distributes state to the bars and docks of each monitor. The shell never talks to the compositor directly: everything goes through `caparazon-wm` (`integration/bin/caparazon-wm.py` → `~/.local/bin/caparazon-wm`), which detects the session and dispatches to a KWin or niri backend.

### CLI and integration

```bash
kabuto status                  # service, live shell, compositor and config
kabuto doctor                  # dependency and service diagnostics
kabuto wallpaper set fondo.png # set wallpaper and extract its palette
kabuto style palette oled      # live palette switch
kabuto install                 # run the repository installer
kabuto logs --lines 50         # service journal

caparazon-wm detect            # kwin | niri
caparazon-wm workspaces        # desktops (same JSON in both)
caparazon-wm windows           # active window: appId, title, appIds
caparazon-wm primary-output    # primary monitor
caparazon-wm window-action …   # dock click: focus / minimize / restore
caparazon-wm monitors          # output status; --apply persists changes
caparazon-wm power-profile     # power profile
caparazon-wm brightness        # external monitor DDC/CI brightness
caparazon-wm nightlight        # night light
caparazon-wm screenshot        # screenshot (native niri / spectacle)
caparazon-wm record            # recording with GPU Screen Recorder (Flatpak)
caparazon-wm icon-theme        # icon themes (niri) and KDE sync
caparazon-wm keyboard-layout   # keyboard language (niri)
caparazon-wm logout            # log out according to the compositor
caparazon-wm theme status      # automatic theme status (JSON)
caparazon-wm kde-theme-sync    # sync KDE themes to niri and GTK
```

The watchers (`watch-workspaces`, `watch-windows`) emit one JSON line per event. On KWin the data travels through the compositor journal (`journalctl -f`); on niri, through the IPC `event-stream`.

### Development loop

Quickshell reloads on save:

```bash
quickshell -p ~/Documents/GitHub/kabuto-shell   # or your clone path
journalctl --user -f _COMM=quickshell
```

The repository is the source of truth: edit and commit here; the installer respects an existing copy. See `AGENTS.md` for the contribution guide, linear icon styles and project conventions.

Tests with pytest (venv in `.venv`, utilities with `uv`):

```bash
uv run pytest -q                     # full suite
.venv/bin/pytest tests/test_menus_animacion.py -q   # one file
uv run ruff check                    # Python lint
niri validate -c integration/niri/config.kdl        # niri dotfile
```

> **Name compatibility:** current tests pin `caparazon-*` technical names and `~/.config/caparazon` paths as canonical; they are kept with `kabuto-*` aliases so existing installations do not break. See [`docs/kabuto-branding.md`](docs/kabuto-branding.md) (Spanish).

## License

**GPL-3.0**. See [`LICENSE`](LICENSE) (full GNU GPL v3 text) and [`NOTICE`](NOTICE) for fork attribution and third-party assets. Kabuto Shell is a fork of [Caparazón Shell](https://github.com/ezku100/caparazon-shell) under the same license and is distributed **without warranty**, as stated by GPL-3.0. Credits and inspirations are in the next section.

## Credits and inspirations

Kabuto Shell is a fork of [Caparazón Shell](https://github.com/ezku100/caparazon-shell) (GPL-3.0, `ezku100` and contributors), from which it inherits the QML base, style and screenshots. Legal provenance in [`FORK.md`](FORK.md) and [`NOTICE`](NOTICE).

- **UX ideas and styles:** **Ambxst** ([Axenide/Ambxst](https://github.com/Axenide/Ambxst), AGPL-3.0) — battery ring and alerts, notifications, Quick settings, the 9 visual styles (colours, gradients, halftone and bar/dock shapes) and the matugen wallpaper engine; **Ryoku** ([Ryoku-dev/ryoku](https://github.com/Ryoku-dev/ryoku), GPL-3.0) — "Suspend" action, persistent state and its four design languages (Lithic, Material, Adwaita and Fluent) as profile inspiration; **Ax-Less / NothingLess** ([leriart/Ax-Less](https://github.com/leriart/Ax-Less), project by this fork's author) — reference for the two-layer crossfade and wallpaper transitions; **Matugen** ([InioX/matugen](https://github.com/InioX/matugen), GPL-2.0) — image-based palettes. All reimplemented without copying code; surveys and references in [`docs/ambxst-survey.md`](docs/ambxst-survey.md), [`docs/ryoku-survey.md`](docs/ryoku-survey.md), [`docs/style-references.md`](docs/style-references.md), [`docs/theme-application-ambxst.md`](docs/theme-application-ambxst.md) and [`docs/theme-application-ryoku.md`](docs/theme-application-ryoku.md) (Spanish).
- **Design:** Material 3, Hyprland, NothingOS and the Mamba Negra style inherited from Caparazón.
- **Ecosystem and dependencies:** KDE Plasma/KWin, Quickshell (LGPL-3.0), niri, matugen and accent-theme (MIT), Tela Circle and Papirus, Dux Labs; credits inherited from caelestia-dots/shell, ladybug-me/caelestia-kde and ekremx25/quickshell.
- **Assets:** Great Vibes font (SIL OFL 1.1, [`assets/fonts/OFL.txt`](assets/fonts/OFL.txt)), [`assets/kabuto-logo.svg`](assets/kabuto-logo.svg) logo (white kanji 兜 on a dark ink seal; outline derived from Noto Serif CJK JP, SIL OFL 1.1), the fork's linear icons (GPL-3.0; style guide in `AGENTS.md`) and inherited screenshots (GPL-3.0).

No literal code from Ambxst or Ryoku. Mentioned brands and projects belong to their respective authors; this fork is not affiliated with them.
