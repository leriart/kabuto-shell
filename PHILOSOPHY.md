# Kabuto Shell Philosophy

**Kabuto Shell** (兜) is its own desktop shell for **KDE Plasma 6 Wayland**.
It was born as a fork of Caparazón Shell to build on a free GPL-3.0 QML base,
but its identity, visual language, execution architecture, and product
decisions belong to Kabuto. Legal provenance is preserved in [`FORK.md`](FORK.md),
[`NOTICE`](NOTICE), and [`LICENSE`](LICENSE); the project **does not depend**
on Caparazón Shell to install, run, or evolve.

## The name

兜 (*kabuto*) is the samurai helmet: a piece that protects without getting in
the way and is recognized by its silhouette before its ornament. That is the
ambition of Kabuto Shell: a calm command layer over KDE, with its own
character, that feels solid and lets you work.

## Principles

1. **KDE native, not a desktop inside another.** KWin, KConfig, PowerDevil,
   KScreen, KGlobalAccel, and Plasma services remain the engine. The shell
   does not reimplement the desktop: it organizes it, dresses it, and makes it
   fast.
2. **Lacquer, ink and seal.** The base is Kabuto's opaque tonal Material 3,
   but the identity comes from the 兜 seal and kanji strokes: clean surfaces,
   linear strokes, high-contrast ink, and disciplined accents. The session
   screen is a **radial seal** around the central mon, not a generic row of
   buttons.
3. **Calm operation.** Less visual noise, fewer layers, fewer things covering
   others. Hierarchy is built with tone, space, and typography; motion exists
   to explain a change, not to decorate it.
4. **Transparent tools.** System operations pass through small, explicit Go
   binaries (`kabuto-wm`, `kabuto`, `kabuto-state`, `kabuto-wallpaper`, ...),
   with atomic writes and no hidden magic in QML. Configuration files are
   readable and repairable.
5. **Resource budget.** Every window, shadow, shader, and timer has a cost.
   Visualizers sleep in silence, high-consumption profiles are marked, menus
   load lazily, and Game Mode turns off what is disposable.
6. **An appearance workshop.** The `kabuto` profile is the canonical base and
   the other styles are deliberate options. With the editor, overrides, and
   `rice-*` themes, any profile can become another without leaving the shell.
7. **Keyboard, mouse, and finger.** Controls have visible focus, keyboard
   navigation, sufficiently large touch targets in handheld mode, and
   accessible labels. Touch mode is not a cut-down version: it rearranges the
   interface for the thumb.
8. **Provenance without dependency.** GPL-3.0 and the fork credits are always
   respected, but no new decision is made for "parity" with Caparazón Shell:
   Kabuto's identity and architecture come first.

## What Kabuto is not

- It is not a Caparazón Shell theme or an imitation exercise.
- It is not a compositor or a Plasma replacement: it is KDE's command layer.
- It is not a collection of effects without a performance budget.
- It is not a single-screen project: bar, dock, menus, wallpapers, visualizer,
  notifications, calendar, and settings speak the same language.

## How it translates into code

- `theme/Theme.qml`, `theme/ThemeStyle.qml`, and `theme/StyleProfiles.js` are
  the visual source of truth; `components/StyledSurface.qml` is the shared
  brush.
- The Go backend in `backend/` is the system boundary; QML does not talk to
  D-Bus or KWin directly.
- Native icons live in `assets/icons/line/` (linear-kanji) and
  `assets/icons/pixel/` (16×16 pixel for ReCore); the reusable mon
  `components/KabutoSeal.qml` (兜 kanji + "KABUTO" legend) is the brand.
- The shell runs on the **Kani** runtime by default (consumed as an external
  release and installed in its own prefix), with the C++ runtime as an
  explicit escape hatch.
- Operational documentation lives in [`CONTRIBUTING.md`](CONTRIBUTING.md) and
  [`DESIGN.md`](DESIGN.md); this document sets the direction.
