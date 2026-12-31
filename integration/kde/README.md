# Kabuto KDE Plasma 6 Theme

Source content for the **Kabuto** global theme for Plasma 6. The complete
guide (architecture, materialization from Colloid, dynamic palette, fallbacks,
and limits) is in [`CONTRIBUTING.md`](../../CONTRIBUTING.md).

Plasma and Aurorae themes are built at install time from
[`upstream/colloid/`](upstream/colloid/) (Colloid KDE by Vinceliuice, GPL-3.0;
see `SOURCE.md`, `LICENSE`, and `AUTHORS`): the solid variant, the Kabuto
Material 3 palette, and Plasma 6 metadata are applied. Original Colloid files
are kept unmodified for traceability.

Installation summary (no `sudo`, everything in `$XDG_DATA_HOME`):

```sh
kabuto-kde-theme --install --sync --no-apply
kabuto-kde-theme --print-config
# Apply when desired (System Settings → Global Theme → Kabuto or standard
# Plasma tools):
kabuto-kde-theme --apply --variant kabuto
```

Fallbacks if Papirus is missing: the synchronizer patches the installed copy
of `contents/defaults` and picks in order `Papirus-Dark` → `Papirus` →
`breeze-dark` → `breeze` → `Adwaita` → `hicolor` (dark) and `Papirus` →
`Papirus-Light` → `breeze` → `breeze-dark` → `Adwaita` → `hicolor`
(light/Perla). Pointers: `breeze_cursors` → `Adwaita`; sounds: `recore`
(custom theme with the CC0 ReCord/ReCore RECORD Signal Pack in
`integration/sounds/recore/`) → `ocean` → `oxygen` → `freedesktop` →
`breeze`. No third-party icons or pointers are copied.

Main files:

- `look-and-feel/org.kabuto.shell*.desktop/`: Kabuto, Kabuto Light, and
  Kabuto Perla global themes with `contents/defaults`, custom splash (兜
  kanji), and preview.
- `upstream/colloid/`: complete Colloid KDE resources (Plasma theme, applet
  icons, and rounded Aurorae decoration) with their GPL-3.0 license.
- `color-schemes/Kabuto*.colors`: opaque Material 3 schemes; `--sync`
  updates `Kabuto.colors` from the shell's active palette.
- `plasma/wallpapers/org.kabuto.shell.wallpaper/`: native Plasma 6 QML
  wallpaper plugin. It always paints a static fallback image (still wallpaper
  or cached first frame of GIF/video) under the QML `WallpaperLayer.qml`
  layer, which is the only animated and transition engine;
  `contents/config/main.xml` defines `Path`, `Transition`, `DurationMs`,
  `KenBurns`, and `FillMode`. It installs to
  `$XDG_DATA_HOME/plasma/wallpapers/org.kabuto.shell.wallpaper/` with
  `kabuto-kde-theme --install` and is removed with `--uninstall`; it uses no
  `QtQuick.Controls` or third-party code.
- `../sounds/recore/`: `recore` XDG sound theme (leriart/ReCord RECORD Signal
  Pack, CC0 1.0) that `kabuto-kde-theme --install` copies to
  `$XDG_DATA_HOME/sounds/recore/`; Plasma uses it for system events and
  `scripts/playsound.sh` for shell notifications.

`$XDG_DATA_HOME` receives `desktoptheme/kabuto`, `kabuto-light`, and
`kabuto-perla`, the `Kabuto`, `KabutoLight`, and `KabutoPerla` Aurorae
decorations, the three global themes, color schemes, the wallpaper plugin, and
the `recore` sound theme.

The wallpaper chosen in Kabuto Shell is propagated to Plasma with
`kabuto-kde-wallpaper` (from `theme/WallpaperSettings.qml` or manually):
it applies `org.kabuto.shell.wallpaper` through
`org.kde.PlasmaShell.evaluateScript` using `qdbus6`/`gdbus`/`dbus-send`, or
falls back to `org.kde.image` if the plugin is not installed. It never writes
files or acts outside a Plasma session.
