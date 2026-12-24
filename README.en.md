<p align="center">
  <img src="assets/kabuto-logo.svg" alt="Kabuto Shell logo: black and magenta stylized samurai kabuto helmet" width="132">
</p>

<h1 align="center">Kabuto Shell</h1>

<p align="center">
  <strong>Quickshell desktop shell for KDE Plasma 6 · Wayland and niri (Alpha)</strong><br>
  Fork of <a href="https://github.com/ezku100/caparazon-shell">Caparazón Shell</a> · Keeps its style and base · GPL-3.0
</p>

<p align="center">
  <a href="LICENSE"><img alt="License GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-blue"></a>
  <a href="https://github.com/ezku100/caparazon-shell"><img alt="Fork of Caparazón Shell" src="https://img.shields.io/badge/fork-Caparaz%C3%B3n%20Shell-ff2e8a"></a>
  <img alt="KDE Plasma 6 · Wayland" src="https://img.shields.io/badge/KDE_Plasma-6_%C2%B7_Wayland-1d99f3">
  <img alt="Quickshell 0.3+" src="https://img.shields.io/badge/Quickshell-0.3%2B-41cd52">
  <img alt="Niri: Alpha" src="https://img.shields.io/badge/Niri-Alpha-orange">
  <img alt="SteamOS friendly" src="https://img.shields.io/badge/SteamOS-user-1a9fff">
</p>

<p align="center">
  <a href="README.md">Español</a> · <strong>English</strong> · <a href="docs/kabuto-branding.md">Rebranding plan (ES)</a> · <a href="FORK.md">Fork &amp; provenance (ES)</a>
</p>

---

## Quick install

```bash
curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell-1/main/install-curl.sh | bash
```

> **One command for every KDE distro** (Debian/Ubuntu, Arch and derivatives,
> Fedora and derivatives, openSUSE, Gentoo, Void, Alpine, SteamOS, Bazzite,
> NixOS…). It clones the fork, detects your distro and sets up the
> dependencies; on immutable systems (SteamOS, Bazzite) it **does not touch
> the system**: the whole runtime stays in `~/.local`. Pass options with
> `... | bash -s -- -y` and see the variables in
> [Installation](#9-installation).
>
> **Fork URL:** `leriart/caparazon-shell-1` is the current public remote of
> Kabuto Shell while the rename to `kabuto-shell` is completed. If the repo
> moves, replace the `curl` URL or point it to the new source with
> `KABUTO_REPO_URL`:
>
> ```bash
> curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell-1/main/install-curl.sh \
>   | env KABUTO_REPO_URL=https://github.com/USER/kabuto-shell.git bash
> ```

![Kabuto Shell desktop (visual base inherited from Caparazón Shell) on KDE Plasma: floating bar and dock](docs/screenshots/01-escritorio.png)

---

## Table of contents

1. [What is Kabuto Shell?](#1-what-is-kabuto-shell)
2. [Inspirations, fork and credits](#2-inspirations-fork-and-credits)
3. [Philosophy and goals](#3-philosophy-and-goals)
4. [Features](#4-features)
5. [Screenshot gallery](#5-screenshot-gallery)
6. [Shortcuts and quick control](#6-shortcuts-and-quick-control)
7. [Compatibility](#7-compatibility)
8. [Requirements and dependencies](#8-requirements-and-dependencies)
9. [Installation](#9-installation)
10. [Customization and configuration](#10-customization-and-configuration)
11. [Kabuto Shell for Niri — Alpha](#11-kabuto-shell-for-niri--alpha)
12. [Updates and maintenance](#12-updates-and-maintenance)
13. [Troubleshooting](#13-troubleshooting)
14. [For developers](#14-for-developers)
15. [License](#15-license)

---

## 1. What is Kabuto Shell?

**Kabuto Shell** (`Kabuto-shell`) is a fork of
[Caparazón Shell](https://github.com/ezku100/caparazon-shell): an interface
layer written in QML with [Quickshell](https://github.com/quickshell-mirror/quickshell)
for **KDE Plasma 6 on Wayland** (plus an **Alpha** implementation for
[niri](https://github.com/YaLTeR/niri)). It includes a floating bar, smart
dock with window grouping, central application menu, secondary menu with
panels (calendar, music, system monitor, quick settings and configuration),
notifications, dynamic Material 3 theming and system tools in a single
project.

**It does not replace KDE Plasma**: KWin and the Plasma services (power,
displays, global shortcuts, accent color) remain the engine. Kabuto provides
the interface, animations and a coherent experience on top, keeping the style
and base of the original project while progressively adding options.

The goal: install, restart the session and get a modern desktop without
configuring widget by widget.

> **Compatibility note:** the project is being rebranded to Kabuto Shell, but
> Caparazón's technical identifiers (`caparazon-wm`,
> `caparazon-shell.service`, `~/.config/caparazon`, `CAPARAZON_*` variables,
> etc.) are kept so existing installations do not break. The full inventory
> and installed aliases (`kabuto-wm`, `kabuto-shell`, `kabuto-shell-ipc`,
> `kabuto-shell.service`, `KABUTO_*`) live in
> [`docs/kabuto-branding.md`](docs/kabuto-branding.md) (Spanish); legal
> provenance is in [`FORK.md`](FORK.md) and [`NOTICE`](NOTICE).

## 2. Inspirations, fork and credits

Kabuto Shell does not start from scratch: it is a **direct fork of Caparazón
Shell** and reuses its base with attribution. Several UX and visual-language
decisions are also inspired by other projects. This table honestly separates
inherited code, reimplemented or planned ideas, external dependencies and
third-party assets bundled in the repository.

| Source | Relationship | What it provides / where it comes from | Attribution and license |
| --- | --- | --- | --- |
| **Caparazón Shell** ([ezku100/caparazon-shell](https://github.com/ezku100/caparazon-shell)) | **Upstream / fork base** | QML architecture, bar, dock, menus, Material 3 theme, integration scripts, installer, documentation and original screenshots. Kabuto keeps its style and base and adds fork branding, docs and improvements | Original code by `ezku100` and contributors; **GPL-3.0**. See [`NOTICE`](NOTICE) and [`FORK.md`](FORK.md) |
| **Ambxst** ([Axenide/Ambxst](https://github.com/Axenide/Ambxst)) | **Partially reimplemented UX ideas / future catalog** | Inspiration for the battery ring indicator and low-battery alerts (20% / 10%), the notification chip that peeks out when the auto-hidden bar slides away and its animation, the power-profile selector, persistent notification history with actions and "do not disturb", Wi-Fi with password/forget, Bluetooth pair/forget, per-app volume mixer, ear-bang protection and touch long-press. The remaining ideas (game mode, tile editor, widgets…) are in [`docs/ambxst-survey.md`](docs/ambxst-survey.md). Notifications stay in the bar, **with no overlay toast**, by design decision | **AGPL-3.0**. **No literal code copied**: only patterns/ideas are reimplemented with this project's own QML and architecture |
| **Ryoku** ([Ryoku-dev/ryoku](https://github.com/Ryoku-dev/ryoku)) | **UX inspiration / future catalog** | Full survey in [`docs/ryoku-survey.md`](docs/ryoku-survey.md) (notification center, Configs search, widgets, notes, launcher with `qalc`/`fd`, clipboard, scenes, game mode, OSDs…). So far the **"Suspend"** pattern was ported to the session menu and ideas were taken for persistent notification state/actions; the rest is documented as proposals, not announced features | **GPL-3.0**. Ideas/architecture inspiration only; no code copied |
| **Material 3** (Material Design 3) | **Design inspiration** | Dynamic color system, tonal surfaces, shapes and visual hierarchy used by the shell theme and its five color styles | Google's design language; no Material 3 code is bundled |
| **Hyprland** | **Aesthetic/UX inspiration** | Visual reference for dynamic, lightweight desktops (floating bars, hide-on-demand docks, focus on content). Kabuto is **not** a Hyprland plugin and does not depend on it | External project; no code or dependency |
| **NothingOS** | **Aesthetic inspiration** | Reference for minimalism, monochrome palettes and clean icon/indicator hierarchy, in line with the Ghost, OLED and Mamba Negra styles | External project/brand; no copied code or assets |
| **Mamba Negra** | **Project's own style** | One of the five built-in color styles (pure OLED surfaces with saturated accents), inspired by high-contrast dark aesthetics. Inherited from the Caparazón base | Style defined in `theme/` and the project's `accent-theme` templates; GPL-3.0 |
| **KDE Plasma / KWin** | **Platform and external dependency** | Desktop engine: compositor, KGlobalAccel (Meta shortcut), Solid, kscreen, portals, XDG sound themes, KWin scripting and `kdeglobals` | KDE project; its own licenses. Kabuto integrates with it, does not modify it |
| **Quickshell** ([quickshell-mirror/quickshell](https://github.com/quickshell-mirror/quickshell)) | **External QML engine** | Runs the whole shell (`shell.qml`, layer windows, Quickshell services, IPC) | External project (LGPL-3.0); dependency, not bundled in this repo |
| **matugen** ([WillPower3309/matugen](https://github.com/InioX/matugen)) and **accent-theme** ([ezku100/accent-theme](https://github.com/ezku100/accent-theme)) | **External theme engine** | `matugen` generates Material 3 palettes from KDE's accent color; `accent-theme` orchestrates templates, watches changes and writes shell/app palettes | External projects; `accent-theme` by `ezku100` (MIT). Cloned/installed, not copied into this repo |
| **niri** ([YaLTeR/niri](https://github.com/YaLTeR/niri)) | **Alternative compositor (Alpha)** | Alternative implementation through `niri msg --json` and a modular dotfile in `integration/niri/` | External project; optional dependency |
| **Tela Circle** and **Papirus** | **External icon themes** | Recommended icon themes and extracted by the SteamOS bootstrap (`Tela-circle-black-dark`, `Papirus-Dark`, `Papirus-Light`) | External projects; their icons are not included in this repo |
| **caelestia-dots/shell** and **ladybug-me/caelestia-kde** | **Credit inherited from upstream** | Adapted ideas already credited in Caparazón Shell | Original Caparazón Shell credits; their projects' licenses |
| **ekremx25/quickshell** | **Credit inherited from upstream** | Inspiration for the dock and window management | MIT license (per Caparazón's original credits) |
| **Dux Labs** ([duxlabs-dev/dux-repo](https://github.com/duxlabs-dev/dux-repo)) | **Package distribution** | Repository to install `niri`, `quickshell` and `matugen` on Debian/Ubuntu via OBS/PPA | Third-party infrastructure; not project code |
| **Great Vibes** (`assets/fonts/GreatVibes-Regular.ttf`) | **Bundled third-party asset** | Signature typeface used in the interface | Copyright 2015 The Great Vibes Pro Project Authors; **SIL OFL 1.1**, full text in [`assets/fonts/OFL.txt`](assets/fonts/OFL.txt) |
| **Kabuto logo** (`assets/kabuto-logo.svg`) | **Original fork asset** | Stylized black and magenta samurai kabuto helmet | Created for Kabuto Shell; **GPL-3.0** |
| **Screenshots** (`docs/screenshots/`) | **Inherited assets** | Screenshots from the Caparazón Shell base kept as documentation; they will be updated once visual rebranding is complete | From the upstream project; **GPL-3.0** |

**Authorship summary:**

- **Inherited code and fork changes:** QML, Python and Bash from Caparazón
  Shell plus Kabuto Shell's changes, under **GPL-3.0**.
- **Third-party ideas:** Ambxst and Ryoku are cited as inspiration; no code
  has been copied from them. Any future adaptation must be a clean-room
  reimplementation that respects Kabuto's GPL-3.0 and avoids mixing
  incompatible code.
- **Mentioned brands and projects:** they belong to their respective authors;
  this is an unofficial fork and is not affiliated with them.

Thanks also to the KDE, Quickshell and niri communities and to everyone
maintaining the original project this fork is based on.

## 3. Philosophy and goals

- **Complementary, not a replacement.** It builds on Plasma; all contact with
  the compositor goes through `caparazon-wm` (the CLI keeps its name for
  compatibility; the installer provides the equivalent `kabuto-wm` alias).
- **Unified experience.** Bar, dock, menus, notices and panels share design
  tokens, animations and behavior.
- **Dynamic by default.** The Material 3 palette comes from KDE's accent color
  and reloads live.
- **Ready to use.** The installer leaves the shell starting with the session,
  registers the global shortcut and installs the dynamic theme.
- **Technical honesty.** Every dependency is documented, including optional
  ones for each feature, and every inspiration is credited with its source.
- **Evolution without breakage.** Improvements and rebranding use
  compatibility aliases so existing installations keep working.

## 4. Features

### Floating bar

- **Origin**: rises from the top (or bottom) edge with concave curves, soft
  shadow and 88% of the monitor width; adapts by itself to narrow screens.
- Clock with calendar, ephemeral notification and song-change notices,
  collapsible system tray (with remembered state), virtual desktop pager in
  kanji numerals, focused app icon and name, CPU/RAM/GPU/swap/network rings
  with tooltips, power profile selector, network and Bluetooth status, and
  volume control.
- Configurable position: top or bottom, per monitor. In dynamic mode it hides
  itself when a window approaches its edge, reappears on a clear desktop and
  the pointer at the edge reveals it instantly.
- Battery with charge ring, icon and 20% / 10% alerts; details appear in the
  tooltip (idea inspired by Ambxst).

### Smart Dock

- **Contents**: pinned apps and open windows grouped by application, with
  instance counter and right-click context menu: open new window, pin/unpin
  and the `.desktop` actions.
- One click focuses the window; the next minimizes it; if it was minimized it
  restores it.
- Smart: visible on a desktop with no windows nearby, hides itself when a
  window approaches or moves next to its edge, and appears when the pointer
  reaches the edge where it lives. It can be switched to **pinned** (always
  visible, reserving a strip) from Configs.
- Lives on any of the four edges; on the sides it becomes a column with the
  compact music card.

### Central application menu

- **Search** with categories, usage history, emojis and file search.
- Navigable with arrow keys and `Enter`; `Esc` closes or clears.
- Right-click on an app: floating menu with actions, **pin to dock** and
  **hide app** (`Ctrl+H` brings it back).
- Built-in clipboard history.
- Plasma global shortcut: the **Meta** key opens and closes it.

### Secondary menu and quick settings

A second panel with tabs (clock click or shortcut) that includes:

- **Calendar**: read-only Google Calendar events through a secret iCal
  address (no OAuth), with recurrences, offline cache and notification
  history for the current session.
- **Music**: cover art, title, artist and controls for the active MPRIS
  player; wheel switches players; compact mode with vinyl and live audio
  spectrum; background visualizer (bars, waves or solid bars) in the bottom
  quarter of the primary monitor.
- **System monitor**: historical CPU/RAM/GPU/swap/network graphs, CPU
  temperature and model.
- **Kabuto Shell Configs** (internal identifier still `caparazon`): interface
  scale, color styles, bar and dock positions, music options, updates and
  more.
- **Quick settings**: Wi-Fi (connect secure networks with a password and
  forget saved networks), Bluetooth (pair and forget devices), audio devices
  with per-application volume mixer and ear-bang protection (limits sudden
  volume jumps), external monitor brightness, night light, screenshots, screen
  recording, power profile, profile card with weather and quote of the day,
  "do not disturb" and "keep awake".
- **Niri configs** (niri sessions only): monitors, windows, keyboard and
  compositor behavior.

### Dynamic Material 3 theme

- **Palette**: generated from KDE's accent color through
  [matugen](https://github.com/InioX/matugen) and the
  [`accent-theme`](https://github.com/ezku100/accent-theme) engine, and
  reloads live.
- Five ready-to-use color styles: **Material**, **OLED**, **Perla** (light),
  **Ghost** and **Mamba Negra**; switch them live from Configs.
- Consistent icon tinting based on each style's surfaces.

### Notifications and sound

- **Notification server**: the shell acts as the server
  (`org.freedesktop.Notifications`): notifications appear as a chip next to
  the clock and dismiss themselves; with the auto-hidden bar, the chip peeks
  out with an Ambxst-style animation.
- Persistent notification history (last 50) in the calendar panel, with
  actions for the active notification, clear-all and persistent "do not
  disturb" / "keep awake" state across restarts.
- Event sounds using KDE's standard sound themes (XDG sound theme), with their
  own switch and notification volume.

### System integration

- **Power**: battery indicator (UPower) with charge ring and 20% / 10%
  alerts; clicking it opens Quick settings. Power profile
  (saver/balanced/performance) is changed by clicking or scrolling over its
  chip, using `steamosctl` on SteamOS, KDE Solid on Plasma or
  power-profiles-daemon on niri. Inspired by Ambxst.
- **Displays**: primary monitor, monitor settings (niri), external monitor
  brightness via DDC/CI and night light.
- **Windows**: focus, minimize, restore, move between workspaces and window
  styles according to the compositor.
- **Virtual desktops**: per-screen pager with active halo and occupied marker.
- **Multi-monitor**: bar and dock per screen, with independent toggles for
  primary and secondary screens.
- **Session**: lock, log out, suspend, restart and shut down from the session
  menu, with a letter-by-letter Japanese farewell before executing. The
  "Suspend" action is inspired by Ryoku.

### Included tools

- `caparazon-wm`: single CLI for contacting the compositor (KWin or niri),
  which also exposes subcommands for diagnostics and scripts.
- Built-in updater with visual notice and live update.
- Render watchdog that restarts the shell if the graphics driver loses the GL
  context, plus a boot repair script.
- IPC control of the menus from the terminal or shortcuts.

## 5. Screenshot gallery

> Screenshots of the visual base inherited from Caparazón Shell on KDE Plasma
> with the Material style active. Original paths are preserved; they will be
> updated when Kabuto's visual rebranding is complete.

### Desktop

![Full desktop on KDE Plasma](docs/screenshots/01-escritorio.png)

### Central application menu

![Central menu open with search and categories](docs/screenshots/02-menu-central.png)

### Smart Dock

![Dock with context menu for a grouped app](docs/screenshots/03-dock-contextual.png)

### Quick settings

![Quick settings panel](docs/screenshots/04-ajustes-rapidos.png)

### Calendar

![Calendar panel](docs/screenshots/05-calendario.png)

### Music

Compact mode:

![Music panel in compact mode](docs/screenshots/06-musica-compacto.png)

Normal mode:

![Music panel in normal mode](docs/screenshots/06-musica-normal.png)

### System monitor

![System monitor with historical graphs](docs/screenshots/07-monitor-sistema.png)

### Configs

![Kabuto Shell Configs panel (Caparazón Shell base)](docs/screenshots/08-configs.png)

## 6. Shortcuts and quick control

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

If the **Meta** key still opens Plasma's launcher, see
[Manual global shortcut on KDE](#9-installation).

### niri (Alpha)

They come from `integration/niri/config.d/70-binds.kdl` (shell shortcuts and
the most used ones are shown):

| Shortcut | Action |
| --- | --- |
| `Mod+Space` | Central application menu (`Mod+D` maximizes the column) |
| `Mod+Shift+C` | Calendar (secondary menu) |
| `Mod+Shift+A` | Music panel |
| `Mod+Shift+M` | System monitor |
| `Mod+Shift+S` | Kabuto Shell Configs |
| `Mod+Shift+E` | Session menu |
| `Mod+Shift+P` | Turn off monitors |
| `Mod+Q` | Close active window |
| `Mod+F` / `Mod+A` | Fullscreen / floating window |
| `Mod+1` … `Mod+9` | Go to desktop N |
| `Mod+Shift+1` … `Mod+Shift+9` | Move window to desktop N |
| `Mod+←` `→` `↑` `↓` | Move window (orientation deliberately reversed) |
| `Mod+Ctrl+←` `→` `↑` `↓` | Move focus only |
| `Mod+H` `J` `K` `L` | Vim-style focus (columns/windows) |
| `Mod+Return` | Terminal (`kitty`) |
| `Mod+E` | Files (`Dolphin`) |
| `Mod+O` | Niri overview |
| `Mod+Shift+/` | Shortcut overlay |
| `Mod+Comma` / `Mod+Period` | Consume/expel window into/from column |

### IPC control (terminal or scripts)

Menus also open from the terminal or scripts with `caparazon-shell-ipc` or its
`kabuto-shell-ipc` alias:

```bash
caparazon-shell-ipc menu2 open configs     # Kabuto Shell Configs
caparazon-shell-ipc menu toggle            # central menu
caparazon-shell-ipc power toggle           # session menu
```

More diagnostic commands are listed in
[For developers](#14-for-developers).

## 7. Compatibility

Kabuto Shell inherits **two implementations** inside the same project:

| Implementation | Compositor | Status |
| --- | --- | --- |
| Kabuto Shell for KDE Plasma | KWin (Plasma 6, Wayland) | **Primary** |
| Kabuto Shell for Niri | niri ≥ 26.04 | **Alpha** (in development) |

Reference distributions:

| Distribution | Base | KDE Plasma | Niri |
| --- | --- | --- | --- |
| [Soplos Linux](https://soploslinux.com/) (Tyson) | Debian Testing | Tested | Tested |
| Other Debian Testing with Plasma 6 | Debian Testing | Potentially compatible | Potentially compatible |
| [PikaOS](https://www.pikaos.com/) 4 | Debian Sid | Tested | Tested |
| Other Debian Sid with Plasma 6 | Debian Sid | Potentially compatible | Potentially compatible |
| [Kubuntu 26.10](https://kubuntu.org/) | Ubuntu 26.10 | Tested | Tested |
| Other Ubuntu 26.10 with Plasma 6 | Ubuntu 26.10 | Potentially compatible | Potentially compatible |
| Arch / CachyOS / EndeavourOS / Manjaro | Arch (`pacman`, quickshell in `[extra]`) | Potentially compatible | Potentially compatible |
| Fedora KDE (≥44 official; previously COPR) / Nobara / Rocky | Fedora (`dnf`) | Potentially compatible | Potentially compatible |
| openSUSE Tumbleweed | openSUSE (`zypper`) | Potentially compatible | Potentially compatible |
| Gentoo / Void / Alpine | `emerge` / `xbps` / `apk` | Potentially compatible | Potentially compatible |
| [SteamOS](https://store.steampowered.com/steamos) (Desktop Mode) | Immutable (Arch/Holo) — runtime in `~/.local` | Potentially compatible | — |
| [Bazzite](https://bazzite.gg/) (KDE) | Immutable Fedora Atomic — runtime via Homebrew/`~/.local` | Potentially compatible | — |
| NixOS | No imperative manager (home-manager) | Potentially compatible | Potentially compatible |

- **Tested**: the shell installs and runs on that base as documented in this
  README.
- **Potentially compatible**: meets the requirements (Qt 6, Quickshell 0.3+,
  Plasma 6 or niri 26.04) but has not been verified first-hand.

Requires Plasma 6 on Wayland (uses KWin, KGlobalAccel, Solid and kscreen).
Does not support Plasma 5 or X11.

## 8. Requirements and dependencies

### Prerequisites

- **KDE Plasma 6 on Wayland** (primary implementation) or **niri ≥ 26.04**
  (Alpha implementation). Does not work on X11 sessions.
- **Quickshell 0.3 or newer**: the engine that runs the shell.
- x86_64 architecture (the one used by the referenced external packages).

### Main dependencies

Necessary to run the shell correctly in any implementation.

| Tool | APT package | What it is used for |
| --- | --- | --- |
| `quickshell` | `quickshell` | QML engine: runs the whole shell |
| Qt QML modules | `qml6-module-qtquick-effects`, `qml6-module-qtquick-layouts`, `qml6-module-qtquick-shapes` | Effects (`MultiEffect`, shadows and glass), layouts and shapes (dock `Shape`). `quickshell` does **not** pull them in as a dependency |
| `python3` | `python3` | Google Calendar (`gcal.py`), spectrum (`spectrumfeed.py`), clipboard history, desktops daemon |
| `bash` / `coreutils` / `sed` / `awk` | already present on any system | Internal scripts (launcher, resource monitor, app launching) |
| Theme fonts | `fonts-noto-core` (Noto Sans Display, Noto Serif) and `fonts-noto-cjk` (Noto Sans CJK JP) | Interface typography and kanji for the pager and farewells |

<details>
<summary><strong>Functional dependencies</strong> (without them the shell starts, but the related feature does not work)</summary>

| Tool | APT package | Functionality it enables | Implementation |
| --- | --- | --- | --- |
| `qdbus6` | `qdbus-qt6` | Power profile with Solid, logout, starting the desktops bridge | Plasma (and detection on niri) |
| `dbus-monitor` | `dbus-bin` | Watching desktop changes for the KWin bridge | Both |
| `gdbus` | `libglib2.0-bin` | KWin window actions and live global shortcut application | Plasma |
| `kscreen-doctor` | `libkscreen-bin` | Primary monitor and display status | Plasma |
| `kreadconfig6` / `kwriteconfig6` | `libkf6config-bin` | Reading KDE's accent and theme, theme synchronization, KWin night light | Plasma (and sync on niri) |
| `kbuildsycoca6` | `libkf6service-bin` | Refreshing the app cache after registering the shortcut; niri startup snippet | Both |
| `wl-paste` | `wl-clipboard` | Clipboard history (`wl-paste --watch`) | Both |
| `matugen` | `matugen` (Dux Labs repo on Debian/Ubuntu; see [Installation](#9-installation)) | Generates the Material 3 palettes for the dynamic theme | Plasma (`accent-theme` engine); on niri the shell uses its fallback palette |
| `inotifywait` | `inotify-tools` | Watcher for the `accent-theme` theme engine | Plasma |
| `flock` | `util-linux` | Lock for the updater and the history writer | Both |
| `git` | `git` | Cloning/updating the `accent-theme` engine and the updater itself | Both |
| `python3-dateutil` | `python3-dateutil` | Calendar recurrence expansion (weekly/monthly rules, `EXDATE`) | Both |
| `python3-gi` | `python3-gi` | Desktops daemon (`ezku-desktops-daemon.py` uses PyGObject/GLib) | Both |
| `curl` | `curl` | Weather (Open-Meteo) and IP geolocation in the profile panel | Both |
| `cava` | `cava` | Audio spectrum for the compact Music mode (`spectrumfeed.py` reads its FIFO) | Both |
| `mpv` | `mpv` | Notification and event sounds (XDG/KDE sound themes) | Both |
| `ddcutil` | `ddcutil` | External monitor brightness via DDC/CI | Both |
| `flatpak` | `flatpak` | Screen recording: `caparazon-wm` launches GPU Screen Recorder from Flathub (`flatpak install flathub com.dec05eba.gpu_screen_recorder`) | Both |
| `playerctl` | `playerctl` | Media keys (`XF86AudioPlay/Next/Prev`) in the niri `binds` block | Niri |
| `powerprofilesctl` | `power-profiles-daemon` | Power profile when the session is not Plasma | Niri (on Plasma, Solid handles it) |
| `wlsunset` | `wlsunset` | Night light outside KWin | Niri |
| `xdg-user-dir` | `xdg-user-dirs` | Destination folders for recordings and screenshots | Both |
| `spectacle` | `kde-spectacle` | Screenshots (on niri the compositor's native capture is used) | Plasma (included in Plasma; install only if your session is minimal) |

</details>

<details>
<summary><strong>Integration dependencies</strong> (connect the shell to KDE Plasma, KWin and the desktop)</summary>

| Component | APT package | What it is used for |
| --- | --- | --- |
| KWin + Plasma 6 | `plasma-workspace` (Plasma session) | Compositor, KGlobalAccel (`Meta` global shortcut), power services, accent color |
| `kwin` scripting | included in KWin | `KWinActiveTitle.js`, `KWinWindowAction.js` and `ezkudesktops` scripts that expose windows, desktops and actions |
| KDE Polkit agent | `polkit-kde-agent-1` | Authentication dialogs with Plasma styling (the niri dotfile starts `plasma-polkit-agent.service`) |
| PipeWire + WirePlumber | `pipewire`, `wireplumber` | Audio: volume meters, devices, recording audio |
| NetworkManager | `network-manager` | Network and Wi-Fi panel (`Quickshell.Networking`) |
| BlueZ | `bluez` | Bluetooth panel (`Quickshell.Bluetooth`) |
| XDG portals | Plasma: `xdg-desktop-portal-kde` (included) · Niri: `xdg-desktop-portal-gnome` | File picker, printing, screenshots and app permissions |

</details>

<details>
<summary><strong>Optional dependencies</strong> (only for specific features)</summary>

| Tool | APT package | Optional feature |
| --- | --- | --- |
| `wtype` | `wtype` (not in Debian; alternative below) | Paste the chosen emoji directly into the focused app (niri exposes the virtual keyboard protocol). Without it (or the alternative), the emoji stays copied to the clipboard |
| `ydotool` | `ydotool` | Alternative to `wtype` for pasting the emoji in KWin, which does not expose that protocol |
| `steam`, `dolphin`, `flatpak`/Zen Browser, `waydroid` | per app | Default sample dock pins; the dock works with any `.desktop` |
| `xdg-desktop-portal-gnome` + `gnome-keyring` | same packages | Desktop portal and keyring in niri sessions (see [Niri section](#11-kabuto-shell-for-niri--alpha)) |
| `waywallen-layer-shell` | external binary (release) | Waywallen animated wallpaper on niri (see [Niri section](#11-kabuto-shell-for-niri--alpha)) |

</details>

`wtype` has no Debian/Ubuntu package; build it from
[wtype on GitHub](https://github.com/atx/wtype). Without it, the emoji is
copied to the clipboard.

## 9. Installation

### 9.1 One command (curl) — every distro

```bash
curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell-1/main/install-curl.sh | bash
```

The `install-curl.sh` script:

- clones (or updates) the fork into `~/.local/share/caparazon-shell` —or
  downloads the tarball if `git` is missing—;
- detects the distribution and family (Debian/Ubuntu, Arch and derivatives,
  Fedora and derivatives, openSUSE, Gentoo, Void, Alpine, SteamOS, Bazzite,
  NixOS…);
- installs missing dependencies with the right package manager
  (`apt`/`pacman`/`dnf`/`zypper`/`emerge`/`xbps`/`apk`), without touching the
  system on immutable ones;
- runs `install.sh` with the arguments you pass.

To pass installer options: `... | bash -s -- -y`. To point to another
fork/branch or change the clone destination:

```bash
curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell-1/main/install-curl.sh \
  | env KABUTO_REPO_URL=https://github.com/USER/kabuto-shell.git \
        KABUTO_TARBALL_URL=https://github.com/USER/kabuto-shell/archive/refs/heads/main.tar.gz \
        KABUTO_HOME="$HOME/.local/share/kabuto-shell" \
        bash -s -- -y
```

Variables accepted by `install-curl.sh`: `KABUTO_REPO_URL` /
`CAPARAZON_REPO_URL`, `KABUTO_TARBALL_URL` / `CAPARAZON_TARBALL_URL`,
`KABUTO_HOME` / `CAPARAZON_HOME` (clone destination; defaults to
`~/.local/share/caparazon-shell` for compatibility),
`CAPARAZON_STEAMOS_SYSTEM=1` (authorizes `pacman` on SteamOS; not
recommended), and the `install.sh` variables listed in
[9.4](#94-options-and-variables). The curl installer keeps the `[kabuto]` log
prefix.

> **About the fork URL:** `leriart/caparazon-shell-1` is the current public
> remote of the fork; `kabuto-shell` does not exist as a public repo yet. Once
> the repo is renamed or published elsewhere, replace the `curl` URL (and
> `KABUTO_REPO_URL` if you use an intermediate copy). Locally you can also run
> the installer directly; see [9.2](#92-manual-install-from-the-clone).

**SteamOS and Bazzite** have their own protocol (immutable root, atomic
updates): the runtime stays in your user space and persists. On SteamOS,
packages are extracted from SteamOS's own repository (`quickshell`, `matugen`,
`inotify-tools`, `wl-clipboard`, `python-dateutil`, `mpv`, `cava` and
`papirus-icon-theme`) into `~/.local`, with no sudo and no compiling. Read
[SteamOS and Bazzite](#98-steamos-and-bazzite--so-nothing-gets-wiped) before
running anything there.

### 9.2 Manual install from the clone

```bash
# Current Kabuto Shell fork
git clone https://github.com/leriart/caparazon-shell-1.git
cd caparazon-shell-1
./install.sh

# Or, if you prefer the original Caparazón Shell upstream:
# git clone https://github.com/ezku100/caparazon-shell.git
```

If you already have a local clone (for example in
`~/Projects/caparazon-shell`), just enter it and run `./install.sh`.

### 9.3 What the installer does

1. Checks `quickshell` and `python3-dateutil`; if missing, prints the exact
   `apt` command.
2. Copies the shell to `~/.config/quickshell/caparazon` (compatibility path;
   reuses the existing copy if startup already points to it).
3. Installs the `caparazon-shell.service` user service, which starts with the
   session and restarts the shell if it crashes. The launcher
   (`scripts/caparazon-shell`) applies the scale and session environment.
4. Installs into `~/.local/bin` (`caparazon-wm`, `caparazon-shell-ipc`,
   `caparazon-shell-path`, watchdog, updater, `ezku-desktops` daemon) and the
   KWin script `ezkudesktops`.
5. Registers the **Meta** global shortcut in `kglobalshortcutsrc` (moves
   Plasma's launcher to `Alt+F1`). On niri the shortcuts live in the `binds`
   block.
6. Clones the [`accent-theme`](https://github.com/ezku100/accent-theme) engine,
   registers the templates for the five styles, generates the palettes and
   validates that no token is missing. On niri this is skipped and the shell
   uses its fallback palette.
7. Asks before copying the niri dotfile (only if
   `~/.config/niri/config.kdl` does not exist). On Plasma answer `n`.
8. Installs the automatic updater (`~/.config/caparazon/update.conf`).

### 9.4 Options and variables

```bash
./install.sh                # installs (asks before copying the niri dotfile)
./install.sh -y             # installs without asking (accepts the niri dotfile)
CAPARAZON_ASSUME_YES=1 ./install.sh   # equivalent, non-interactive
./install.sh desinstalar    # removes everything it installed
./install.sh help           # help
```

| Variable | Effect |
| --- | --- |
| `CAPARAZON_ASSUME_YES=1` | Equivalent to `-y` (no questions) |
| `CAPARAZON_COMPOSITOR=kde\|niri` | Forces session detection |
| `CAPARAZON_SKIP_DEPS=1` | Does not install dependencies; only warns |
| `CAPARAZON_ALLOW_UNSUPPORTED=1` | Continues on unsupported environments at your own risk |
| `CAPARAZON_STEAMOS_SYSTEM=1` | On SteamOS, authorizes `pacman` packages (not recommended: lost on updates) |
| `CAPARAZON_STEAMOS_BOOTSTRAP=0` / `CAPARAZON_USER_BOOTSTRAP=0` | Skips the user bootstrap on immutable systems |
| `CAPARAZON_QUICKSHELL_REF` / `CAPARAZON_MATUGEN_VERSION` | Pins the version/branch compiled or downloaded by the bootstrap |
| `ACCENT_THEME_REPO` / `ACCENT_THEME_SOURCE` | Point to another theme engine repo/copy |
| `CAPARAZON_HOME` / `KABUTO_HOME` | Clone destination in `install-curl.sh` (defaults to `~/.local/share/caparazon-shell`) |
| `KABUTO_REPO_URL` / `KABUTO_TARBALL_URL` | Alternative repo/tarball source in `install-curl.sh` |

### 9.5 Dependencies per distribution (KDE Plasma)

Common KDE/Plasma packages usually ship with the desktop; these recipes cover
minimal installs. The curl installer automates the same purpose for the other
families.

<details>
<summary><strong>Debian Testing (Soplos Linux and derivatives)</strong></summary>

```bash
# 1) Dux Labs repository (provides matugen)
sudo install -dm755 /etc/apt/keyrings
curl -fsSL https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/Release.key \
  | gpg --dearmor | sudo tee /etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg >/dev/null
echo 'deb [signed-by=/etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg] https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/ /' \
  | sudo tee /etc/apt/sources.list.d/dux-repo.list

# 2) Flathub (screen recording)
sudo apt install -y flatpak
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# 3) Everything Kabuto Shell needs on KDE Plasma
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

# 4) Screen recorder (Flatpak)
flatpak install -y flathub com.dec05eba.gpu_screen_recorder
```

</details>

<details>
<summary><strong>Debian Sid (PikaOS and derivatives)</strong></summary>

PikaOS ships `quickshell` and `matugen` in its own repositories. If your base
is plain Debian Sid (or another derivative without them), add the Dux Labs OBS
channel for `Debian_Unstable`:

```bash
# 1) Dux Labs repository (provides matugen)
sudo install -dm755 /etc/apt/keyrings
curl -fsSL https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Unstable/Release.key \
  | gpg --dearmor | sudo tee /etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg >/dev/null
echo 'deb [signed-by=/etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg] https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Unstable/ /' \
  | sudo tee /etc/apt/sources.list.d/dux-repo.list

# 2) Flathub (screen recording)
sudo apt install -y flatpak
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# 3) Everything Kabuto Shell needs on KDE Plasma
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

# 4) Screen recorder (Flatpak)
flatpak install -y flathub com.dec05eba.gpu_screen_recorder
```

</details>

<details>
<summary><strong>Ubuntu 26.10 (Kubuntu 26.10 and derivatives)</strong></summary>

Tested on Kubuntu 26.10 with KDE Plasma and with the niri session from
[section 11](#11-kabuto-shell-for-niri--alpha).

```bash
# 1) Dux Labs PPA (provides quickshell and matugen; supports 26.04 and 26.10)
sudo add-apt-repository -y ppa:duxlabs/dux-repo

# 2) Flathub (screen recording)
sudo apt install -y flatpak
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# 3) Everything Kabuto Shell needs on KDE Plasma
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

# 4) Screen recorder (Flatpak)
flatpak install -y flathub com.dec05eba.gpu_screen_recorder
```

Notes:

- Screen recording goes **through Flatpak** (`flatpak run
  com.dec05eba.gpu_screen_recorder`); the `gpu-screen-recorder` package from
  `universe` is not used by the shell.
- `kde-spectacle` ships with Kubuntu; add it if your install is minimal.
- Do not install `power-profiles-daemon` on Plasma: powerdevil handles the
  profile and both engines may fight over the CPU governor. It is only needed
  on [niri](#11-kabuto-shell-for-niri--alpha).

</details>

### 9.6 Try the shell immediately

```bash
quickshell -p ~/.config/quickshell/caparazon
```

It works even without restarting the session. On the next login it starts on
its own. If you installed with Plasma already open, restart KWin (or the
session) so it picks up the global shortcut.

### 9.7 Manual global shortcut on KDE

The installer creates
`~/.local/share/applications/net.local.quickshell-2.desktop` and writes the
shortcut in `~/.config/kglobalshortcutsrc`, but KWin applies it when the
session restarts. If the **Meta** key still opens Plasma's launcher or does not
open the menu:

1. Open **System Settings → Keyboard → Shortcuts**, look for **Caparazon Menu**
   (section **System Services**; it will be renamed **Kabuto Menu** once
   visible branding is applied) and assign **Meta**.
2. Change **Activate Application Launcher** (Plasma) from **Meta** to
   **Alt+F1** or remove its shortcut: KGlobalAccel does not trigger two actions
   with the same key.
3. If you prefer to edit it by hand, leave this in
   `~/.config/kglobalshortcutsrc`:

   ```ini
   [services][net.local.quickshell-2.desktop]
   _launch=Meta
   ```

   then run `kbuildsycoca6 --noincremental` and restart the session (or KWin).

The command the shortcut launches (useful for testing or creating the
`.desktop` if missing, with `X-KDE-GlobalAccel-CommandShortcut=true`):

```bash
quickshell -p ~/.config/quickshell/caparazon ipc call menu toggle
```

### 9.8 SteamOS and Bazzite — so nothing gets wiped

SteamOS (Steam Deck and compatible consoles) is not a regular Arch: its root
is **immutable and read-only**, and every system update writes a fresh image.
That decides what survives and what does not:

| Area | On a SteamOS update |
| --- | --- |
| `/usr` and the rest of the root (incl. `/etc`) | **Rewritten.** Anything installed there with `pacman` disappears. |
| `/home` (your user, `~/.config`, `~/.local`) | **Persists.** It is your space and the atomic updater leaves it alone. |
| `/var` | **Persists**, but careful: it also holds bulky caches. |
| Flatpak (user and system) | **Persists.** |
| `overlay`/`varoverlay` partitions (overlayfs over `/`) | Persists, but **not recommended**: its own author advises against it (see below). |

The rule is simple: **do not install anything system-wide; keep the whole
Kabuto Shell runtime under `/home`.** Kabuto is already designed that way:
the shell is copied to `~/.config/quickshell/caparazon`, scripts to
`~/.local/bin`, and the service is a user unit (`systemd --user`).

#### The way that persists (recommended)

1. **Enter Desktop Mode** (not Game Mode: Gamescope rules there and a desktop
   shell makes no sense) and open Konsole. If `sudo` asks for a password and
   you do not have one yet, create it with `passwd`.
2. **Do not disable read-only mode.** No `steamos-readonly disable` and no
   `pacman -S` over `/usr`: that is exactly what the next update wipes.
3. **Step 3 is already included in the installer.** When SteamOS is detected,
   the user bootstrap (`packaging/user-bootstrap.sh` +
   `packaging/steamos-runtime.sh`) queries SteamOS's repository packages with
   `pacman -Sp` (no sudo) and extracts what is needed into `~/.local` before
   copying anything:
   - **Quickshell 0.3+**: its SteamOS package is extracted together with
     `cpptrace`/`libdwarf` into `~/.local/opt/caparazon-steamos`, with the
     `Quickshell` QML module and a wrapper in `~/.local/bin/quickshell` that
     sets `LD_LIBRARY_PATH` and `QML_IMPORT_PATH`. No Homebrew, `cmake` or
     compiling required.
   - **`matugen`**: extracted from the SteamOS repository into
     `~/.local/bin/matugen` (otherwise the official tarball is downloaded).
   - **Utilities**: `inotify-tools`, `wl-clipboard`, `python-dateutil`,
     `mpv` and `cava` are also extracted into `~/.local` (wrappers in
     `~/.local/bin` and libraries in `~/.local/opt/caparazon-steamos/lib`).
   - **Icons**: `tela-circle-icon-theme-black` and `papirus-icon-theme` are
     extracted into `~/.local/share/icons/` (`Tela-circle-black-dark` as the
     main theme and `Papirus`/`Papirus-Dark`/`Papirus-Light` as fallbacks).
   - **Qt6 QML modules** (`QtQuick.Effects/Layouts/Shapes`): if the system
     lacks them, the bootstrap warns and prints the exact path
     (`~/.local/lib/qt6/qml/`) to copy them from an equivalent system.
   - `~/.local/bin` is added to Plasma's `PATH` via
     `~/.config/plasma-workspace/env/10-caparazon-path.sh`, and the global
     shortcut uses the absolute path to `quickshell`.

   To skip the bootstrap (for example if you already installed everything by
   hand): `CAPARAZON_STEAMOS_BOOTSTRAP=0` (or `CAPARAZON_USER_BOOTSTRAP=0`).
   Everything extracted lives in `/home` and survives SteamOS updates; the
   bootstrap only needs repeating if Valve changes a major Qt version.
4. **Install Kabuto Shell** with the curl command. The installer detects
   SteamOS, runs the user bootstrap first (step 3) and **does not touch the
   system** (without `CAPARAZON_STEAMOS_SYSTEM=1` it installs no `pacman`
   packages and does not disable read-only):

   ```bash
   curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell-1/main/install-curl.sh | bash
   ```

   It copies the shell to `~/.config/quickshell/caparazon`, installs scripts
   into `~/.local/bin`, the `caparazon-shell.service` user unit and the
   `accent-theme` engine in `~/.local/share/accent-theme` — all under `/home`,
   all persistent.

#### What does get lost (so it does not surprise you)

- **`pacman` packages in `/usr`** (including AUR ones): gone as soon as Valve
  ships the next update.
- **Changes in `/etc`** (system services, udev rules, etc.): same.
- **The global `Meta` shortcut**: the installer registers it in
  `~/.config/kglobalshortcutsrc` (persists), but KWin only applies it after a
  session restart; if it ever stops opening the menu, reassign it in
  *System Settings → Keyboard → Shortcuts* (section
  *System Services → Caparazon Menu*).
- **Optional features without their tool**: recording (GPU Screen Recorder),
  `ddcutil`, `cava` or `wtype` will keep not working until they are in
  `~/.local/bin`; they do not break the shell.

#### What you should not do (even if it works today)

- **`sudo steamos-readonly disable` + `pacman -S …`**: installs "correctly"
  today and is wiped in the next update. That is the usual trap.
- **Persistent overlayfs over `/`** (like
  [SteamDeckPersistentRootFs](https://github.com/Chloe-ko/SteamDeckPersistentRootFs)):
  it does persist, but its own author advises against it — the modified file
  covers the new one from the update and ends up breaking features after
  several updates. Only if you know exactly what you are doing.
- **Writing caches to `/var`** for large binaries: `/var` persists, but it
  also fills up; point `CacheDir` to `~/` if you install things by hand.

#### Quick path if you already disabled read-only mode

If you already ran `steamos-readonly disable` and installed with `pacman`, all
that lives in `/usr` and will die on the next update. To migrate to the
persistent way: reinstall Quickshell/`matugen` under `~/.local` (step 3), run
the curl command again without `CAPARAZON_STEAMOS_SYSTEM=1`, and let the system
go back to read-only (`sudo steamos-readonly enable`).

**Bazzite** is immutable (rpm-ostree): the installer keeps the runtime in
your user space (`~/.local`/Homebrew) and does not use `dnf` over `/usr`.

## 10. Customization and configuration

Almost everything is adjusted from the shell itself, in **Kabuto Shell
Configs** (kanji 猫) in the secondary menu. The files the shell writes are
readable JSON in `~/.config/caparazon/` (compatibility path):

| File | Content |
| --- | --- |
| `display.json` | Bar position (`barPosition`) and dock position (`dockPosition`), which screens show bar and dock, anchored bar |
| `dock.json` | Pinned dock (`dockPinned`) and pinned apps |
| `hidden-apps.json` | Apps hidden from the menu (`Ctrl+H` shows them) |
| `tray.json` | Collapsed or expanded tray |
| `style.json` | Active color style (Material, OLED, Perla, Ghost, Mamba Negra) |
| `scale.env` | Interface scale (`QT_SCALE_FACTOR`, chosen with the scale selector) |
| `sound.json` | Event sounds switch and notification volume |
| `calendar.json` | Connected Google calendars (iCal addresses; permissions 600) |
| `weather.json` | Coordinates for weather (if missing, geolocated once by IP) |
| `record.json` | Recording options (resolution, fps, cursor, codec, audio) |
| `notifications.json` | Persistent history of the last 50 notifications (text, urgency, actions) |
| `quick.json` | Persistent "do not disturb" and "keep awake" state |
| `quick-settings.json` | Persistent Quick settings preferences (e.g. ear-bang protection) |
| `update.conf` | Clone path, branch and active copy for the updater |

In `~/.cache/caparazon/` live the generated palettes (`colors.json` and the
ones for each style), clipboard history, calendar and weather cache, and the
updater log (`update.log`).

### Positions and monitors

- **Bar**: top or bottom, per screen (primary and secondary separately).
- **Dock**: four edges; on the sides it becomes a column. Pinned or hidden
  (slides out when the pointer approaches).
- The primary monitor is resolved by `caparazon-wm primary-output` (kscreen
  priority on Plasma, niri outputs on niri).
- The bar cannot be turned off on all screens (it is the entry to the panels);
  the dock can. Where the bar is off, its menus still open from the dock or
  shortcuts.

### Interface scale

Configs → *Scale* applies a factor (`0.5`–`1.5`) in
`~/.config/caparazon/scale.env` and reloads the systemd service, which reads it
as an `EnvironmentFile`. If the file is missing, it starts at scale 1.

### Theme and color styles

- The palette is generated by the `accent-theme` engine from KDE's accent
  color; the shell only reads `~/.cache/caparazon/colors.json` (live reload).
- Five styles switchable live in Configs → *Appearance*: Material, OLED,
  Perla, Ghost and Mamba Negra.
- Engine status: `~/.local/bin/accent-theme doctor`.
- On niri, icon and cursor themes are changed from Configs
  (`caparazon-wm icon-theme --set Papirus`, `caparazon-wm cursor-theme --set …`);
  watching `kdeglobals` propagates KDE theme changes to niri and GTK.

### Battery and power profile

The bar shows a battery indicator with charge ring and icon (UPower):
clicking it opens Quick settings, where charge status and remaining time also
appear; percentage and time are also in the tooltip. Below 20% or 10% without
a charger, an alert fires once. The power profile chip changes the profile
with a tap/click or with the wheel; manually:

```bash
caparazon-wm power-profile               # current status (JSON)
caparazon-wm power-profile --set balanced
```

On SteamOS it uses `steamosctl` (low-power / balanced / performance), on
Plasma Solid (powerdevil) and on niri `power-profiles-daemon`; it only cycles
through the profiles the engine declares available on your hardware.

### Google Calendar

1. On [calendar.google.com](https://calendar.google.com/calendar/u/0/r/settings),
   go to **Integrate calendar** and copy the **Secret address in iCal format**
   (`…/basic.ics`). Treat it like a password.
2. In the shell: secondary menu → **Calendar** → **G** button.
3. **Paste** takes the address from the clipboard; give it a name and color
   and **Save**.

15-minute cache in `~/.cache/caparazon/calendar/`; without network it shows the
last seen items. Read-only: it does not create or edit events.

### Music

- Cover art comes from MPRIS; for YouTube videos, from the video thumbnail
  (`xesam:url`).
- The wheel switches players; compact mode (⛶ button) leaves the large cover
  with vinyl and the `cava` spectrum.
- **Configs → Music** selects the background visualizer (or turns it off):
  **bars**, **waves** or **solid** rise from the bottom edge and fill the
  bottom quarter of the primary screen across its full width, over the
  wallpaper and behind the bar, dock and windows. The solid style uses thin,
  closely packed opaque bars with the compact mode gradient; each bar uses
  its own spectrum band and moves independently, grows upward only with no
  visible rounding at the bottom edge. They disappear entirely on pause or
  silence. It only draws and runs `cava` while music is playing.
- The mode and visualizer choices are remembered in
  `~/.cache/caparazon/music-panel.json`.

## 11. Kabuto Shell for Niri — Alpha

> **Status: ALPHA.** In active development; may change without notice. It is
> the same shell adapted to the [niri](https://github.com/YaLTeR/niri)
> compositor (≥ 26.04).

Kabuto Shell for Niri uses `niri msg --json` IPC instead of D-Bus/KWin,
shortcuts live in the niri dotfile and the icon theme is set by the shell.

| | KDE Plasma | Niri (Alpha) |
| --- | --- | --- |
| Status | Primary | Alpha |
| Detection | `caparazon-wm detect` → `kwin` | `caparazon-wm detect` → `niri` |
| Dynamic theme | `accent-theme` + matugen engine | Fallback Material palette (the engine is Plasma-only); KDE→niri/GTK theme sync via `kde-theme-sync` |
| Shortcuts | `kglobalshortcutsrc` (`Meta`) | Dotfile `binds` block |
| Desktops and windows | KWin scripts + `org.ezku.Desktops` | Native niri IPC |
| Second dock click | Minimizes | Does not minimize (niri exposes no minimize over IPC; first click always focuses) |
| Screenshots | `spectacle` | Native niri capture |

### Niri-specific requirements and dependencies

| Component | Package / source | What it is used for |
| --- | --- | --- |
| `niri` ≥ 26.04 | Dux Labs repo (Debian/Ubuntu) or your distro repos | Compositor. Pulls `xwayland-satellite` for X11 apps |
| `playerctl` | `playerctl` | Media keys in the `binds` block |
| `power-profiles-daemon` | `power-profiles-daemon` | Power profile (no powerdevil on niri) |
| `papirus-icon-theme` | `papirus-icon-theme` | Default icon theme on niri |
| `wlsunset` | `wlsunset` | Night light outside KWin |
| `xdg-desktop-portal-gnome` | `xdg-desktop-portal-gnome` (with `--no-install-recommends`) | File picker, screenshots and permissions |
| `gnome-keyring` | `gnome-keyring` | Secret portal |
| `polkit-kde-agent-1` | `polkit-kde-agent-1` | Authentication dialogs (`plasma-polkit-agent.service`) |
| `kitty` | `kitty` | Terminal for `Mod+Return` (replace with yours) |
| `waywallen-layer-shell` | [waywallen-display release](https://github.com/waywallen/waywallen-display/releases) → `~/.local/bin` | Waywallen animated background (manual release) |

The Dux Labs repository is the same as in section 8; if you already added it
for `matugen`, you only need the remaining packages:

```bash
# Debian Testing (Soplos and derivatives): Dux Labs OBS channel
sudo install -dm755 /etc/apt/keyrings
curl -fsSL https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/Release.key \
  | gpg --dearmor | sudo tee /etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg >/dev/null
echo 'deb [signed-by=/etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg] https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/Debian_Testing/ /' \
  | sudo tee /etc/apt/sources.list.d/dux-repo.list

# Debian Sid (PikaOS and derivatives): same recipe with Debian_Unstable
#   .../home:/duxlabs-dev:/dux-repo/Debian_Unstable/Release.key
# Ubuntu 26.10 / Kubuntu 26.10: PPA
#   sudo add-apt-repository -y ppa:duxlabs/dux-repo

sudo apt update
sudo apt install -y \
  niri playerctl power-profiles-daemon papirus-icon-theme wlsunset kitty \
  polkit-kde-agent-1 gnome-keyring
sudo apt install -y --no-install-recommends xdg-desktop-portal-gnome

# Waywallen background (optional): manual release
tar -xzf waywallen-layer-shell-<version>-<arch>.tar.gz
install -Dm755 waywallen-layer-shell-<version>-<arch>/waywallen-layer-shell ~/.local/bin/
```

`--no-install-recommends` avoids pulling `gnome-shell`,
`gnome-settings-daemon` and `papers`.

If you also use Plasma, install `power-profiles-daemon` only if you use niri
daily: powerdevil and this daemon may fight over the CPU governor.

### Installation on niri

The same `./install.sh` detects the niri session and adapts everything:

- Does not install `accent-theme` (Plasma-only); uses the default Material
  palette.
- Does not touch `kglobalshortcutsrc`: shortcuts live in the dotfile's `binds`
  block.
- Asks before copying the dotfile to `~/.config/niri/config.kdl` and only if it
  does not exist (`./install.sh -y` accepts without asking; if one already
  exists, it suggests `diff`).
- Adjusts the icon theme in the niri config if the pointed theme does not exist
  (chooses among KDE's, `Papirus-Dark`, `Tela-circle-dark`, `Adwaita` and
  `breeze`).
- Validates the dotfile with `niri validate`.

Session startup is covered by `integration/niri/config.d/50-startup.kdl`:
imports the environment for systemd, rebuilds the app cache
(`kbuildsycoca6`), starts the Waywallen background if installed, lone-column
maximization (`niri-solo-maximize`), the KDE polkit agent and the GNOME portal.

### Application theme on niri

On niri there is no Plasma to repaint GTK and Qt. The `accent-theme` engine
generates the palette from the Waywallen wallpaper and writes the colors for
GTK 3/4, Qt and `kdeglobals`. The wallpaper watcher is the `accent-theme`
engine, which applies the palette without going through the shell; icon or
cursor theme changes in KDE are read from `kdeglobals` and propagated to niri
and GTK.

```bash
caparazon-wm theme status      # automatic theme status (JSON)
caparazon-wm kde-theme-sync    # brings KDE themes to niri and GTK
```

The installer copies the application templates (GTK 3/4, Qt5/Qt6 via
`qt5ct`/`qt6ct` and Kvantum) to `~/.config/caparazon/app-theme/`. The commands
`caparazon-wm app-theme` and `caparazon-wm app-theme --set <token>` write the
palette to specific apps (cava, ghostty, kitty, konsole, Steam, Zen, Kate,
Heroic) for diagnostics and scripts; the **Niri configs** panels no longer use
them.

### Keyboard shortcuts on niri

They live in `integration/niri/config.d/70-binds.kdl`; the shell shortcut
summary is in [Shortcuts and quick control](#6-shortcuts-and-quick-control),
and the dotfile also includes window, monitor, multimedia and screenshot
shortcuts.

## 12. Updates and maintenance

The shell updates itself:

- Every hour (and 20 s after starting) it checks GitHub. If there are new
  commits, a chip with a red dot appears next to the clock.
- Clicking it opens Configs → **Update now**, which pulls the changes, runs
  `install.sh` and restarts the shell in a transient unit (`caparazon-update`).
- **Check for updates** queries immediately and shows the result in the row.
- If the clone has uncommitted local changes, the button is grayed out. Each
  attempt is logged in `~/.cache/caparazon/update.log`.

Manually:

```bash
cd caparazon-shell   # or your clone folder, e.g. caparazon-shell-1
git pull --ff-only
./install.sh
```

To uninstall:

```bash
./install.sh desinstalar
```

Removes the installed copy, the systemd service, the binaries in
`~/.local/bin`, the KWin script, the global shortcut and the theme engine
registration. It does not touch your configuration or the niri dotfile.

## 13. Troubleshooting

- **The shell does not appear after restarting.** Run the repair script from
  the clone; it fixes launcher permissions, rewrites the service pointing to
  the current folder, reloads systemd and restarts the shell leaving the report
  in `~/caparazon-repair.log`:

  ```bash
  bash scripts/caparazon-repair
  ```

- **View status and logs.**

  ```bash
  systemctl --user status caparazon-shell.service
  journalctl --user -u caparazon-shell.service -f
  ```

- **The service got locked out** due to repeated failures ("start request
  repeated too quickly"): `systemctl --user reset-failed caparazon-shell.service`
  and start it again.

- **No icons.** On Plasma, check that KDE's icon theme is installed. On niri,
  the shell uses `CAPARAZON_ICON_THEME` from the niri config; install
  `papirus-icon-theme` or choose another theme from Configs → *Icons*.

- **A specific feature is missing** (spectrum, recording, sounds, external
  monitor brightness…): check the
  [requirements and dependencies](#8-requirements-and-dependencies) tables;
  each row says which tool enables which feature.

- **The Meta key does not open the menu** or still opens Plasma's launcher:
  see [Manual global shortcut on KDE](#9-installation).

- **On SteamOS it does not start or libraries are missing:** the runtime must
  be under `~/.local`; repeat the bootstrap (without
  `CAPARAZON_STEAMOS_BOOTSTRAP=0`) and check that `~/.local/bin` is in the
  session's `PATH` (`10-caparazon-path.sh`). See
  [SteamOS and Bazzite](#98-steamos-and-bazzite--so-nothing-gets-wiped).

- **Broken dependencies after switching branches or updating:** run
  `./install.sh` again; if the clone has local changes, the automatic updater
  deliberately refuses to update.

## 14. For developers

### Repository structure

```text
caparazon-shell/           # inherited folder name; the project is Kabuto Shell
├── shell.qml              # entry point: global services and state
├── modules/
│   ├── bar/               # bar, tray, pagers, meters, session menu
│   ├── dock/              # dock, pinned apps, music widget
│   ├── appmenu/           # central menu, emojis, clipboard, pins
│   ├── secondmenu/        # panels: calendar, music, system, configs…
│   ├── music/             # spectrum, covers, vinyl
│   ├── icons/             # icon resolution and theme watching
│   └── profile/           # user avatar and name
├── theme/                 # Material 3 tokens, palettes and styles
├── components/            # shared visual pieces
├── scripts/               # shell launcher, repair, sounds, lyrics
├── integration/
│   ├── bin/               # caparazon-wm, watchdog, updater, IPC
│   ├── kwin/              # KWin scripts (windows and desktops)
│   ├── niri/              # modular niri dotfile (config.d/)
│   ├── systemd/           # caparazon-shell.service user unit
│   ├── theme/             # accent-theme templates and descriptors
│   └── autostart/         # session startup bridges
├── assets/
│   ├── fonts/             # signature typography (Great Vibes, OFL)
│   └── kabuto-logo.svg    # fork logo
├── docs/
│   ├── kabuto-branding.md # rebranding plan and compatibility aliases (ES)
│   ├── ambxst-survey.md   # Ambxst ideas survey (ES)
│   └── screenshots/       # screenshots
├── tests/                 # pytest suite (QML, CLI and dotfile contracts)
├── NOTICE / FORK.md       # fork attribution and provenance
├── pyproject.toml         # Python metadata (kabuto-shell)
└── install.sh / install-curl.sh
```

`shell.qml` creates a single instance of each service and distributes state to
the bars and docks of each monitor.

### Compositor integration

The shell never talks to the compositor directly: everything goes through
`caparazon-wm` (`integration/bin/caparazon-wm.py` → `~/.local/bin/caparazon-wm`),
which detects the session and dispatches to a KWin or niri backend:

```bash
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

The watchers (`watch-workspaces`, `watch-windows`) emit one JSON line per
event. On KWin the data travels through the compositor journal
(`journalctl -f`); on niri, through the IPC `event-stream`.

### Development loop

Quickshell reloads on save:

```bash
quickshell -p ~/Projects/caparazon-shell   # or your clone path
journalctl --user -f _COMM=quickshell
```

The repository is the source of truth: edit and commit here. The installer
respects an existing copy and does not create a second one.

Tests with pytest (venv in `.venv`, utilities with `uv`):

```bash
uv run pytest -q                     # full suite
.venv/bin/pytest tests/test_menus_animacion.py -q   # one file
uv run ruff check                    # Python lint
niri validate -c integration/niri/config.kdl        # niri dotfile
```

> **Rebranding in progress:** current tests pin `caparazon-*` technical names
> and `~/.config/caparazon` paths; do not rename them without updating tests
> and adding aliases. See [`docs/kabuto-branding.md`](docs/kabuto-branding.md)
> (Spanish).

## 15. License

**GPL-3.0**. See [`LICENSE`](LICENSE) (full GNU GPL v3 text) and
[`NOTICE`](NOTICE) for fork attribution and third-party assets. Kabuto Shell
is a fork of [Caparazón Shell](https://github.com/ezku100/caparazon-shell)
under the same license; inspirations and credits are in
[section 2](#2-inspirations-fork-and-credits).

This program is distributed **without warranty**, as stated by GPL-3.0.
