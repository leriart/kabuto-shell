# Contributing to Kabuto Shell

Kabuto Shell (兜) is a desktop shell for **KDE Plasma 6 on Wayland** built with
**QML / Qt 6** and a minimal **Go** backend. Its default runtime is **Kani**,
consumed as an external project and installed in its own user prefix
(`<prefix>/opt/kabuto-kani/`). The C++ reference runtime remains an explicit
escape hatch through `KABUTO_RUNTIME=quickshell`.

Project documentation is English-first with Spanish secondary versions
(`README.es.md`, `PHILOSOPHY.es.md`, and `docs/es/`). Code identifiers keep the
`kabuto-*` brand (`kabuto-wm`, `kabuto-shell.service`, `~/.config/kabuto`,
`~/.cache/kabuto`, `KABUTO_*`).

## Ground rules

- **Do not touch the live session.** Tests and development scripts must never
  run installers, `systemctl`, the real shell, KWin, or graphical apps, and
  must not write outside temporary directories.
- **Never use `sudo`** in tests or scripts that are not explicitly installation
  scripts. Immutable systems (SteamOS, Bazzite, NixOS) keep everything in the
  user prefix; `steamos-readonly` stays untouched.
- **No hardcoded UI colors, durations, or shadows.** All visual values come
  from `theme/Theme.qml`, `theme/ThemeStyle.qml`, and `theme/StyleProfiles.js`.
  Hex colors are allowed only as data in profile palettes or third-party
  integration assets.
- **No `QtQuick.Controls`.** Use `QtQuick` primitives, `QtQuick.Effects`,
  `QtQuick.Shapes`, `QtQuick.Layouts`, and the project components in
  `components/`.
- **QML never talks to D-Bus or KWin directly.** System operations go through
  the Go binaries in `backend/cmd/` or Quickshell-compatible services.
- **New QML types in `modules/icons`** must be registered in
  `modules/icons/qmldir`.
- **Comments and UI strings** are Spanish in the shell by convention; project
  documentation is English-first. Keep both readable and concise.
- **License:** GPL-3.0. New assets must be original or license-compatible; keep
  upstream notices and provenance in `NOTICE`, `FORK.md`, and the headers of
  adapted files.

## Architecture

| Path | Responsibility |
| --- | --- |
| `shell.qml` | Shell entry point and service wiring |
| `modules/bar`, `modules/dock`, `modules/appmenu`, `modules/secondmenu` | Bar, dock, launcher, and settings panels |
| `modules/music`, `modules/wallpaper`, `modules/notifications`, `modules/osd`, `modules/touch`, `modules/corners` | Media, wallpaper engine, notifications, OSD, handheld mode, and screen corners |
| `modules/icons` | Linear-kanji and pixel icon catalogs and components |
| `theme/` | Material 3 tokens, profile registry, theme state, and persisted JSON state |
| `components/` | Shared surfaces, controls, shaders, and widgets |
| `backend/` | Minimal Go backend and CLI tools (`kabuto-wm`, `kabuto`, `kabuto-state`, `kabuto-wallpaper`, `kabuto-kde-theme`, ...) |
| `integration/` | KDE global theme, app theme templates, KWin scripts, and desktop bridge |
| `runtime/` | Kani runtime integration contract and bootstrap notes |
| `scripts/` | Launcher, backend/Kani builds, benchmark, and repair helpers |
| `tests/` | Pytest contracts and pure JS harnesses |

### Runtime: Kani by default

`packaging/user-bootstrap.sh` installs the published Kani release into
`<prefix>/opt/kabuto-kani/` from `KABUTO_KANI_TARBALL`, `dist/`, the GitHub
release URL, or an optional source checkout, always verified by SHA-256. The
launcher and IPC resolve Kani from that prefix; they never install a bare
`kani`/`qs` on the PATH. `install.sh` checks for the Kani prefix and reports a
clear warning if it is missing; `KABUTO_RUNTIME=quickshell` is the explicit
fallback. Uninstalling Kabuto removes the Kani prefix with it.

### Visual contracts

- **Material 3 opaque base:** `profileId == "kabuto"` is canonical. Surfaces
  are solid and hierarchy comes from `surfaceContainer*` tones, typography,
  and spacing. Optional profiles may use gradients, halftone, glass, chamfered
  corners, and hard shadows without contaminating the base.
- **Motion curves:** `OutQuart` is the standard curve for opacity, color,
  size, position, lists, controls, sliders, menus, and closing transitions.
  `OutBack` is used for opening pops with a small overshoot. `OutCubic` is
  reserved for bar and dock sliding. Ambient loops use `InOutSine`; short
  oscillations use `OutQuad`/`InOutQuad`. `InCubic` and `OutQuint` are not used
  in normal UI. The curve language follows AmBXST.
- **Hover by opacity:** never interpolate toward `"transparent"`; paint two
  layers and animate opacity with `Theme.durFast`.
- **One Flickable per panel:** submenu content grows through `implicitHeight`;
  nested scrolls and fixed content heights are forbidden.
- **Shadow recipes:** menu card, bar/dock, and tray/dock bubbles have fixed
  recipes in `MultiEffect`; cards, tiles, and rows do not cast shadows.
- **Borders only when they separate:** menu cards use a 1 px outline variant;
  floating menus and dialogs use a 1 px outline; focus uses the primary color.
  The settings cards and rails are separated by tone.
- **Icons:** `LineIcon` for shell chrome and states, `IconResolver`/`IconImage`
  for app and external theme icons. ReCore/ReCore Paper use the 16×16 pixel
  catalog. App icons keep their original color.
- **KWin layer-shell scopes:** `WlrLayershell.namespace` maps through KWin's
  `scopeToType`. Bar, dock, and touch notch use `dock` with
  `WlrLayer.Overlay`; menus, overlays, `PowerMenu.qml`, `WallpaperLayer.qml`,
  screen corners, and popups use `utility` in `WlrLayer.Top` (or Overlay where
  required). Never use `notification`/`critical-notification`: KWin 6.7
  enables `slidingnotifications`, which slides those surfaces. Overview's
  window heap excludes `Dock` surfaces; showing the bar inside Overview is
  tracked upstream in KWin bug 489791.

### KDE integration

`kabuto-kde-theme` materializes the KDE global themes
`org.kabuto.shell.desktop`, `org.kabuto.shell.light.desktop`, and
`org.kabuto.shell.perla.desktop` from Colloid KDE resources in
`integration/kde/upstream/colloid/`, together with Plasma themes, Aurorae
decorations, color schemes, the `kabuto` plugin
`org.kabuto.shell.wallpaper`, and the `ReCore` sound theme. Supported commands:
`--install --sync --no-apply`, `--sync`, `--apply`, `--uninstall`, and
`--print-config`. Icons fall back through `Papirus-Dark` to the light/dark
system chains; if a resource is missing the sync writes a consistent fallback
and leaves `kdeglobals` and app themes synchronized. The boot splash lives in
`Splash.qml`. Wallpaper selection is propagated by `kabuto-kde-wallpaper`
through Plasma's evaluate script API, with a plain image fallback. KDE theme
code is GPL-3.0 and keeps upstream licenses and notices.

### Wallpapers

The QML wallpaper engine renders still images, GIFs, and muted video with
overlapped transitions. Heavy video and GIF files use a cached light copy
built by `kabuto-wallpaper optimize` with `ffmpeg`; settings live in
`wallpaper.json` as `optimizeMedia`, `optimizeWidth`, and `optimizeFps`. The
cached file is served when ready and swapped in without restarting playback.
Fullscreen pause, favorites, rotation, online search, palette extraction, and
the Wallpaper Engine catalog follow the contracts in their module tests.

### Visualizer and audio

The 29 visualizer styles include GPU shader fields, ambient Canvas fields
(Swell/Oleaje, LED, Aurora, Brasas/Embers, Destellos/Sparkles), Lightning, and
the 16-style Ryoku lineage (`spectrum.frag`, `aura.frag`, GPL-3.0), with
`aura.frag` originating from iNiR (GPL-3.0) and additional styles adapted from
Caparazón Shell (GPL-3.0). Keep attribution headers. `AuraField.qml` and
`SpectrumField.qml` consume the shared smoothed motion feed; the background
visualizer unmaps when paused or silent.

Cava launches as `cava -p <config>` under `kabuto-spectrumfeed`, which writes
normalized 128-band frames to `waves.json`. `packaging/user-cava.sh` installs a
real user-space cava
in `~/.local/opt/cava` with a wrapper in `~/.local/bin/cava`; an existing
`cava.shim` is preserved. Requirements include curl/wget, the distro
extraction tools or a C toolchain with fftw3/iniparser, and PipeWire/PulseAudio.
Known limits: no official static Linux binary, package ABI may need a rebuild
after system updates, and SteamOS never uses root. The ASCII shim remains the
fallback.

## Testing

The suite is pure pytest and never starts the shell. Reference command:
create a disk-backed temporary directory if `/tmp` is small, then run:

```sh
TMPDIR=/path/to/tmp python3 -m pytest -q --basetemp=/path/to/pytest
cd backend && go test ./...
```

Run the targeted tests for every area you touch:

- UI, menus, themes, profiles: `test_menus_no_blur.py`,
  `test_menus_animacion.py`, `test_config_panel_design.py`,
  `test_quick_settings_qml.py`, `test_category_rail_contrast.py`,
  `test_theme_tokens.py`, `test_shell_style.py`, `test_menu_surfaces.py`,
  `test_style_profiles.py`, `test_style_selector.py`, `test_theme_editor.py`,
  `test_shell_shape.py`, `test_recore_effect.py`, `test_screen_filters.py`,
  `test_bar_dock_surfaces.py`, `test_buttons_theme_appmenu_bar_dock.py`,
  `test_buttons_theme_secondmenu_music.py`.
- Icons and bar: `test_line_icons.py`, `test_pixel_icons.py`,
  `test_bar_icon_wiring.py`, `test_bar_icons.py`,
  `test_battery_indicator.py`, `test_icon_tint.py`, `test_icon_names.py`,
  `test_bar_layout.py`, `test_touch_controls.py`, `test_dock_recolor.py`,
  `test_dock_recolor_settings.py`.
- KDE, wallpapers, runtime: `test_kde_theme.py`, `test_wallpaper_qml.py`,
  `test_wallpaper_kde.py`, `test_wallpaper_optimize.py`,
  `test_kani_runtime.py`, `test_capabilities*`, and `go test ./...` in
  `backend/`.
- Installer: `test_distro_kde.py`, `test_steamos_runtime.py`,
  `test_install_compositor_agnostic.py`, `test_theme_install_contract.py`,
  `test_shell_service.py`, `test_launcher_session_env.py`.
- Visualizer: `test_visualizer_qml_contract.py`,
  `test_visualizer_calibration.py`, `test_visualizer_ryoku_math.py`,
  `test_desktop_visualizer.py`, `test_music_runtime_guards.py`.

Do not weaken a test assertion to bypass a regression: update the contract if
the requirement genuinely changed and add a canonical test for new visual
rules. Tests must not touch the host or invoke real session tools.
