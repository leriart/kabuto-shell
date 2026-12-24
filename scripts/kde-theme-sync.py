#!/usr/bin/env python3
"""Sincroniza el tema global Kabuto para KDE Plasma 6.

Instala el paquete de tema global ``org.kabuto.shell.desktop`` (y sus
variantes clara y Perla), los temas de Plasma ``kabuto``/``kabuto-light``/
``kabuto-perla``, las decoraciones Aurorae ``Kabuto``/``KabutoLight``/
``KabutoPerla`` y los esquemas de color ``Kabuto*.colors`` en
``$XDG_DATA_HOME``.  Los temas de Plasma y Aurorae se materializan a partir
de los recursos de Colloid KDE (GPL-3.0, ver ``integration/kde/upstream``)
aplicándoles la paleta Material 3 de Kabuto; el sincronizador regenera
``Kabuto.colors`` y los SVG de ``kabuto``/``Kabuto`` desde la paleta activa
de Kabuto Shell (``~/.cache/caparazon/colors*.json``) y puede aplicar el
tema a la sesión con las herramientas estándar de Plasma.

Sólo usa la biblioteca estándar de Python 3.  Nunca llama a ``sudo`` ni a
``systemctl``; las herramientas externas de Plasma sólo se ejecutan con
``--apply`` y se pueden desactivar con ``--no-apply`` o con
``KABUTO_NO_SYSTEMCTL=1``.
"""

from __future__ import annotations

import argparse
import gzip
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent
SOURCE_DIR = REPO_ROOT / "integration" / "kde"

THEME_NAME = "Kabuto"
PLASMA_THEME = "kabuto"
DECORATION_NAME = "Kabuto"
DECORATION_LIBRARY = "org.kde.kwin.aurorae"
DECORATION_KEY = f"__aurorae__svg__{DECORATION_NAME}"
COLLOID_SOURCE_DIR = "upstream/colloid"
WALLPAPER_PLUGIN_ID = "org.kabuto.shell.wallpaper"
WALLPAPER_PLUGIN_SOURCE = "plasma/wallpapers"
SOUND_FALLBACK = "ocean"
CURSOR_FALLBACK = "breeze_cursors"
ICON_FALLBACK = "breeze"

VARIANT_ORDER = ("kabuto", "light", "perla")

# Paletas Material 3 opacas de respaldo.  La base oscura es la del perfil
# kabuto de la shell (lavanda #d0bcff y superficies Kabuto); las variantes
# clara y Perla son estáticas y se regeneran junto al esquema.
BASE_DARK: dict[str, str] = {
    "surface": "#141218",
    "surfaceContainerLowest": "#0f0d13",
    "surfaceContainerLow": "#1d1b20",
    "surfaceContainer": "#211f26",
    "surfaceContainerHigh": "#2b2930",
    "surfaceContainerHighest": "#36343b",
    "fgSurface": "#e6e0e9",
    "fgSurfaceVariant": "#cac4d0",
    "outline": "#938f99",
    "outlineVariant": "#49454f",
    "primary": "#d0bcff",
    "fgPrimary": "#381e72",
    "secondary": "#ccc2dc",
    "tertiary": "#efb8c8",
    "error": "#f2b8b5",
    "errorContainer": "#8c1d18",
    "fgErrorContainer": "#f9dedc",
}

BASE_LIGHT: dict[str, str] = {
    "surface": "#fef7ff",
    "surfaceContainerLowest": "#ffffff",
    "surfaceContainerLow": "#f7f2fa",
    "surfaceContainer": "#f3edf7",
    "surfaceContainerHigh": "#ece6f0",
    "surfaceContainerHighest": "#e6e0e9",
    "fgSurface": "#1d1b20",
    "fgSurfaceVariant": "#49454f",
    "outline": "#79747e",
    "outlineVariant": "#cac4d0",
    "primary": "#6750a4",
    "fgPrimary": "#ffffff",
    "secondary": "#625b71",
    "tertiary": "#7d5260",
    "error": "#b3261e",
    "errorContainer": "#f9dedc",
    "fgErrorContainer": "#410e0b",
}

BASE_PERLA: dict[str, str] = {
    "surface": "#faf9f6",
    "surfaceContainerLowest": "#ffffff",
    "surfaceContainerLow": "#f4f2ed",
    "surfaceContainer": "#edeae4",
    "surfaceContainerHigh": "#e5e1da",
    "surfaceContainerHighest": "#dbd6cd",
    "fgSurface": "#1c1b19",
    "fgSurfaceVariant": "#56534d",
    "outline": "#9b968c",
    "outlineVariant": "#d6d1c7",
    "primary": "#6750a4",
    "fgPrimary": "#ffffff",
    "secondary": "#625b71",
    "tertiary": "#7d5260",
    "error": "#b3261e",
    "errorContainer": "#f9dedc",
    "fgErrorContainer": "#410e0b",
}

PALETTE_KEYS = tuple(BASE_DARK.keys())

STYLE_TO_FILE = {
    "material": "colors.json",
    "oled": "colors-oled.json",
    "perla": "colors-perla.json",
    "ghost": "colors-ghost.json",
    "mamba-negra": "colors-mamba-negra.json",
}

VARIANTS: dict[str, dict[str, Any]] = {
    "kabuto": {
        "look_and_feel": "org.kabuto.shell.desktop",
        "scheme": "Kabuto",
        "display": "Kabuto",
        "plasma_theme": "kabuto",
        "decoration": "Kabuto",
        "description": (
            "Tema global Kabuto: Material 3 oscuro opaco, acento lavanda "
            "#d0bcff, superficies sólidas y decoración Aurorae redondeada."
        ),
        "palette": BASE_DARK,
        "canonical_icon": "Papirus-Dark",
        "icon_candidates": (
            "Papirus-Dark",
            "Papirus",
            "breeze-dark",
            "breeze",
            "Adwaita",
            "hicolor",
        ),
    },
    "light": {
        "look_and_feel": "org.kabuto.shell.light.desktop",
        "scheme": "KabutoLight",
        "display": "Kabuto Claro",
        "plasma_theme": "kabuto-light",
        "decoration": "KabutoLight",
        "description": (
            "Variante clara de Kabuto: Material 3 opaco, acento lavanda "
            "profundo y superficies claras."
        ),
        "palette": BASE_LIGHT,
        "canonical_icon": "Papirus",
        "icon_candidates": (
            "Papirus",
            "Papirus-Light",
            "breeze",
            "breeze-dark",
            "Adwaita",
            "hicolor",
        ),
    },
    "perla": {
        "look_and_feel": "org.kabuto.shell.perla.desktop",
        "scheme": "KabutoPerla",
        "display": "Kabuto Perla",
        "plasma_theme": "kabuto-perla",
        "decoration": "KabutoPerla",
        "description": (
            "Variante Perla de Kabuto: papel cálido, tinta oscura y acento "
            "lavanda profundo, todo opaco."
        ),
        "palette": BASE_PERLA,
        "canonical_icon": "Papirus",
        "icon_candidates": (
            "Papirus",
            "Papirus-Light",
            "breeze",
            "breeze-dark",
            "Adwaita",
            "hicolor",
        ),
    },
}

SOUND_CANDIDATES = ("ocean", "oxygen", "freedesktop", "breeze")
CURSOR_CANDIDATES = ("breeze_cursors", "Adwaita", "breeze", "WhiteSur-cursors")

_HEX_RE = re.compile(r"^#[0-9a-fA-F]{6}$")


class KdeThemeError(Exception):
    """Error controlado con mensaje legible para stderr."""


# ---------------------------------------------------------------------------
# Entorno XDG
# ---------------------------------------------------------------------------


def env_home(env: dict[str, str] | None = None) -> Path:
    source = os.environ if env is None else env
    return Path(source.get("HOME") or str(Path.home())).expanduser()


def env_data_home(env: dict[str, str] | None = None) -> Path:
    source = os.environ if env is None else env
    value = (source.get("XDG_DATA_HOME") or "").strip()
    if value:
        return Path(value).expanduser()
    return env_home(source) / ".local" / "share"


def env_config_home(env: dict[str, str] | None = None) -> Path:
    source = os.environ if env is None else env
    value = (source.get("XDG_CONFIG_HOME") or "").strip()
    if value:
        return Path(value).expanduser()
    return env_home(source) / ".config"


def env_cache_homes(env: dict[str, str] | None = None) -> list[Path]:
    source = os.environ if env is None else env
    result: list[Path] = []
    value = (source.get("XDG_CACHE_HOME") or "").strip()
    if value:
        result.append(Path(value).expanduser())
    result.append(env_home(source) / ".cache")
    unique: list[Path] = []
    for path in result:
        if path not in unique:
            unique.append(path)
    return unique


def source_dir() -> Path:
    override = os.environ.get("KABUTO_KDE_SOURCE", "").strip()
    if override:
        return Path(override).expanduser()
    return SOURCE_DIR


def no_external_commands(env: dict[str, str] | None = None) -> bool:
    source = os.environ if env is None else env
    value = (source.get("KABUTO_NO_SYSTEMCTL") or "").strip().lower()
    return value in {"1", "true", "yes", "on"}


# ---------------------------------------------------------------------------
# Color: utilidades Material 3 opacas
# ---------------------------------------------------------------------------


def normalize_hex(value: Any, fallback: str | None = None) -> str:
    if isinstance(value, str):
        text = value.strip()
        if _HEX_RE.match(text):
            return text.lower()
    if fallback is not None:
        return fallback
    raise KdeThemeError(f"color inválido: {value!r}")


def parse_hex(value: str) -> tuple[int, int, int]:
    text = normalize_hex(value)
    return (int(text[1:3], 16), int(text[3:5], 16), int(text[5:7], 16))


def rgb_to_hex(red: int, green: int, blue: int) -> str:
    channels = []
    for channel in (red, green, blue):
        channels.append(max(0, min(255, int(round(channel)))))
    return "#{:02x}{:02x}{:02x}".format(*channels)


def rgb_csv(hex_color: str) -> str:
    red, green, blue = parse_hex(hex_color)
    return f"{red},{green},{blue}"


def mix_hex(first: str, second: str, weight: float) -> str:
    """Mezcla lineal en sRGB; weight=0 da first y weight=1 da second."""
    value = max(0.0, min(1.0, float(weight)))
    a = parse_hex(first)
    b = parse_hex(second)
    return rgb_to_hex(
        a[0] * (1.0 - value) + b[0] * value,
        a[1] * (1.0 - value) + b[1] * value,
        a[2] * (1.0 - value) + b[2] * value,
    )


def relative_luminance(hex_color: str) -> float:
    channels = []
    for value in parse_hex(hex_color):
        srgb = value / 255.0
        if srgb <= 0.04045:
            channels.append(srgb / 12.92)
        else:
            channels.append(((srgb + 0.055) / 1.055) ** 2.4)
    return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]


def contrast_ratio(first: str, second: str) -> float:
    lum_a = relative_luminance(first)
    lum_b = relative_luminance(second)
    high = max(lum_a, lum_b)
    low = min(lum_a, lum_b)
    return (high + 0.05) / (low + 0.05)


def ensure_contrast(
    candidate: str,
    background: str,
    fallback: str,
    minimum: float = 4.5,
) -> str:
    if contrast_ratio(candidate, background) >= minimum:
        return candidate
    if contrast_ratio(fallback, background) >= minimum:
        return fallback
    return candidate


def normalize_palette(raw: Any, fallback: dict[str, str] | None = None) -> dict[str, str]:
    base = dict(fallback or BASE_DARK)
    if not isinstance(raw, dict):
        return base
    result: dict[str, str] = {}
    for key in PALETTE_KEYS:
        fallback_value = base[key]
        result[key] = normalize_hex(raw.get(key), fallback_value)
    return result


def load_palette_file(path: Path, fallback: dict[str, str] | None = None) -> dict[str, str]:
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise KdeThemeError(f"no se puede leer la paleta {path}: {exc}") from exc
    try:
        raw = json.loads(text)
    except ValueError as exc:
        raise KdeThemeError(f"paleta JSON inválida en {path}: {exc}") from exc
    if not isinstance(raw, dict):
        raise KdeThemeError(f"la paleta {path} no es un objeto JSON")
    return normalize_palette(raw, fallback)


def resolve_active_palette(
    env: dict[str, str] | None = None,
    *,
    explicit: str | None = None,
    style: str | None = None,
    palette_source: str | None = None,
    variant: str = "kabuto",
) -> tuple[dict[str, str], Path | None]:
    """Devuelve la paleta activa de Kabuto y el archivo del que salió."""
    source_env = os.environ if env is None else env
    if explicit:
        path = Path(explicit).expanduser()
        if not path.is_file():
            raise KdeThemeError(f"no existe la paleta indicada: {path}")
        return load_palette_file(path), path

    info = VARIANTS[variant]
    fallback = info["palette"]

    # style.json vive en ~/.config/caparazon (ThemeStyle.qml).  Se admite
    # también XDG_CONFIG_HOME/caparazon por si el usuario lo redirige.
    style_json: dict[str, Any] = {}
    candidates_style = [
        env_config_home(source_env) / "caparazon" / "style.json",
        env_home(source_env) / ".config" / "caparazon" / "style.json",
    ]
    for style_path in candidates_style:
        if not style_path.is_file():
            continue
        try:
            data = json.loads(style_path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            data = None
        if isinstance(data, dict):
            style_json = data
            break

    current_style = str(style_json.get("style") or "material")
    current_source = str(style_json.get("paletteSource") or "accent")
    if style:
        current_style = style
    if palette_source:
        current_source = palette_source
    if current_style not in STYLE_TO_FILE:
        current_style = "material"
    if current_source not in {"accent", "wallpaper"}:
        current_source = "accent"

    if current_source == "wallpaper":
        filename = f"colors-wallpaper-{current_style}.json"
    else:
        filename = STYLE_TO_FILE[current_style]

    cache_roots = [root / "caparazon" for root in env_cache_homes(source_env)]
    filenames = [filename]
    if filename != "colors.json":
        filenames.append("colors.json")
    if current_style != "material":
        filenames.append("colors-wallpaper-material.json")
    for cache in cache_roots:
        for name in filenames:
            path = cache / name
            if path.is_file():
                try:
                    return load_palette_file(path, fallback), path
                except KdeThemeError:
                    continue
    return dict(fallback), None


def resolve_variant_palette(
    env: dict[str, str] | None = None,
    *,
    variant: str,
    explicit: str | None = None,
    style: str | None = None,
    palette_source: str | None = None,
) -> tuple[dict[str, str], Path | None]:
    """Paleta para aplicar/mostrar una variante del tema global.

    ``kabuto`` sigue la paleta activa de la shell; las variantes clara y Perla
    usan su paleta base estática para que ``KabutoLight.colors`` y
    ``KabutoPerla.colors`` coincidan siempre con el esquema que se aplica.
    """
    if variant == "kabuto":
        return resolve_active_palette(
            env,
            explicit=explicit,
            style=style,
            palette_source=palette_source,
            variant="kabuto",
        )
    return dict(VARIANTS[variant]["palette"]), None


def build_color_sections(
    palette: dict[str, str],
    scheme_name: str,
    display_name: str,
) -> dict[str, dict[str, str]]:
    p = normalize_palette(palette)

    def normal_group(bg: str, alt: str, fg: str | None = None) -> dict[str, str]:
        text = fg or p["fgSurface"]
        primary_fg = ensure_contrast(p["primary"], bg, text, 4.5)
        hover_decoration = ensure_contrast(
            mix_hex(p["primary"], p["fgSurface"], 0.15), bg, text, 4.5
        )
        return {
            "BackgroundAlternate": rgb_csv(alt),
            "BackgroundNormal": rgb_csv(bg),
            "DecorationFocus": rgb_csv(p["primary"]),
            "DecorationHover": rgb_csv(hover_decoration),
            "ForegroundActive": rgb_csv(primary_fg),
            "ForegroundInactive": rgb_csv(
                ensure_contrast(p["fgSurfaceVariant"], bg, text, 4.5)
            ),
            "ForegroundLink": rgb_csv(primary_fg),
            "ForegroundNegative": rgb_csv(
                ensure_contrast(p["error"], bg, text, 4.5)
            ),
            "ForegroundNeutral": rgb_csv(
                ensure_contrast(p["secondary"], bg, text, 4.5)
            ),
            "ForegroundNormal": rgb_csv(text),
            "ForegroundPositive": rgb_csv(
                ensure_contrast(p["tertiary"], bg, text, 4.5)
            ),
            "ForegroundVisited": rgb_csv(
                ensure_contrast(
                    mix_hex(p["primary"], p["tertiary"], 0.35), bg, text, 4.5
                )
            ),
        }

    selection_bg = p["primary"]
    selection_fg = p["fgPrimary"]

    def selection_foreground(candidate: str) -> str:
        return ensure_contrast(candidate, selection_bg, selection_fg, 4.5)

    selection = {
        "BackgroundAlternate": rgb_csv(
            mix_hex(selection_bg, p["surfaceContainer"], 0.15)
        ),
        "BackgroundNormal": rgb_csv(selection_bg),
        "DecorationFocus": rgb_csv(selection_bg),
        "DecorationHover": rgb_csv(
            mix_hex(selection_bg, p["fgSurface"], 0.15)
        ),
        "ForegroundActive": rgb_csv(selection_foreground(p["primary"])),
        "ForegroundInactive": rgb_csv(
            ensure_contrast(
                mix_hex(selection_fg, selection_bg, 0.22),
                selection_bg,
                selection_fg,
                4.5,
            )
        ),
        "ForegroundLink": rgb_csv(selection_foreground(p["primary"])),
        "ForegroundNegative": rgb_csv(selection_foreground(p["error"])),
        "ForegroundNeutral": rgb_csv(selection_foreground(p["secondary"])),
        "ForegroundNormal": rgb_csv(selection_fg),
        "ForegroundPositive": rgb_csv(selection_foreground(p["tertiary"])),
        "ForegroundVisited": rgb_csv(
            selection_foreground(mix_hex(p["primary"], p["tertiary"], 0.35))
        ),
    }

    disabled_base = mix_hex(p["surfaceContainer"], p["fgSurface"], 0.18)
    inactive_base = mix_hex(p["surfaceContainer"], p["fgSurface"], 0.38)

    sections: dict[str, dict[str, str]] = {
        "ColorEffects:Disabled": {
            "Color": rgb_csv(disabled_base),
            "ColorAmount": "0",
            "ColorEffect": "0",
            "ContrastAmount": "0.65",
            "ContrastEffect": "1",
            "IntensityAmount": "0.1",
            "IntensityEffect": "2",
        },
        "ColorEffects:Inactive": {
            "ChangeSelectionColor": "false",
            "Color": rgb_csv(inactive_base),
            "ColorAmount": "0.025",
            "ColorEffect": "2",
            "ContrastAmount": "0.1",
            "ContrastEffect": "2",
            "Enable": "false",
            "IntensityAmount": "0",
            "IntensityEffect": "0",
        },
        "Colors:Button": normal_group(
            p["surfaceContainerHigh"], p["surfaceContainerHighest"]
        ),
        "Colors:Complementary": normal_group(
            p["surfaceContainerLow"], p["surfaceContainerLowest"]
        ),
        "Colors:Header": normal_group(
            p["surfaceContainer"], p["surfaceContainerHigh"]
        ),
        "Colors:Header][Inactive": normal_group(
            p["surfaceContainerLow"], p["surfaceContainer"],
            fg=p["fgSurfaceVariant"],
        ),
        "Colors:Selection": selection,
        "Colors:Tooltip": normal_group(
            p["surfaceContainerHigh"], p["surfaceContainerHighest"]
        ),
        "Colors:View": normal_group(p["surface"], p["surfaceContainerLow"]),
        "Colors:Window": normal_group(
            p["surfaceContainer"], p["surfaceContainerHigh"]
        ),
        "General": {
            "ColorScheme": scheme_name,
            "Name": display_name,
            "shadeSortColumn": "true",
        },
        "KDE": {
            "contrast": "4",
            "frameContrast": "0.2",
        },
        "WM": {
            "activeBackground": rgb_csv(p["surfaceContainerHigh"]),
            "activeBlend": rgb_csv(p["fgSurface"]),
            "activeForeground": rgb_csv(p["fgSurface"]),
            "inactiveBackground": rgb_csv(p["surfaceContainer"]),
            "inactiveBlend": rgb_csv(p["fgSurfaceVariant"]),
            "inactiveForeground": rgb_csv(p["fgSurfaceVariant"]),
        },
    }
    return sections


def render_kconfig(sections: dict[str, dict[str, str]]) -> str:
    lines: list[str] = []
    for name, values in sections.items():
        lines.append(f"[{name}]")
        for key, value in values.items():
            lines.append(f"{key}={value}")
        lines.append("")
    return "\n".join(lines).rstrip("\n") + "\n"


def render_color_scheme(
    palette: dict[str, str],
    scheme_name: str = "Kabuto",
    display_name: str = "Kabuto",
) -> str:
    return render_kconfig(build_color_sections(palette, scheme_name, display_name))


def render_kdeglobals(
    palette: dict[str, str],
    scheme_name: str = "Kabuto",
    display_name: str = "Kabuto",
    *,
    icon_theme: str = "Papirus-Dark",
    sound_theme: str = SOUND_FALLBACK,
) -> str:
    sections = build_color_sections(palette, scheme_name, display_name)
    sections["KDE"]["widgetStyle"] = "Breeze"
    sections["Icons"] = {"Theme": icon_theme}
    sections["Sounds"] = {"Theme": sound_theme}
    return render_kconfig(sections)


# ---------------------------------------------------------------------------
# Look-and-feel, defaults y descubrimiento de temas instalados
# ---------------------------------------------------------------------------


def canonical_choices(variant: str) -> dict[str, str]:
    info = VARIANTS[variant]
    return {
        "icon": info["canonical_icon"],
        "cursor": CURSOR_FALLBACK,
        "sound": SOUND_FALLBACK,
    }


def data_search_dirs(env: dict[str, str] | None = None) -> list[Path]:
    source = os.environ if env is None else env
    dirs: list[Path] = [
        env_data_home(source),
        env_home(source) / ".local" / "share",
    ]
    raw_dirs = (source.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").strip()
    for entry in raw_dirs.split(":"):
        if entry:
            dirs.append(Path(entry).expanduser())
    unique: list[Path] = []
    for path in dirs:
        if path not in unique:
            unique.append(path)
    return unique


def _theme_available(
    dirs: list[Path], candidate: str, markers: tuple[str, ...]
) -> bool:
    for base in dirs:
        for marker in markers:
            if (base / candidate / marker).exists():
                return True
    return False


def detect_choices(variant: str, env: dict[str, str] | None = None) -> dict[str, str]:
    source = os.environ if env is None else env
    info = VARIANTS[variant]
    data_dirs = data_search_dirs(source)
    # Los temas de iconos y punteros viven en <data>/icons/<tema>/ (y ~/.icons).
    icon_dirs = [base / "icons" for base in data_dirs] + [
        env_home(source) / ".icons"
    ]
    cursor_dirs = list(icon_dirs)

    icon_override = (source.get("KABUTO_KDE_ICON_THEME") or "").strip()
    cursor_override = (source.get("KABUTO_KDE_CURSOR_THEME") or "").strip()
    sound_override = (source.get("KABUTO_KDE_SOUND_THEME") or "").strip()

    icon = icon_override
    if not icon:
        for candidate in info["icon_candidates"]:
            if _theme_available(icon_dirs, candidate, ("index.theme",)):
                icon = candidate
                break
    if not icon:
        icon = ICON_FALLBACK

    cursor = cursor_override
    if not cursor:
        for candidate in CURSOR_CANDIDATES:
            if _theme_available(cursor_dirs, candidate, ("cursors",)):
                cursor = candidate
                break
    if not cursor:
        cursor = CURSOR_FALLBACK

    sound = sound_override
    if not sound:
        sound_root_dirs = [base / "sounds" for base in data_dirs]
        for candidate in SOUND_CANDIDATES:
            if any((root / candidate).is_dir() for root in sound_root_dirs):
                sound = candidate
                break
    if not sound:
        sound = SOUND_FALLBACK

    return {"icon": icon, "cursor": cursor, "sound": sound}


def render_look_and_feel_defaults(
    variant: str, choices: dict[str, str] | None = None
) -> str:
    info = VARIANTS[variant]
    selected = canonical_choices(variant)
    if choices:
        selected.update(choices)
    scheme = info["scheme"]
    lf_id = info["look_and_feel"]
    return (
        "[kdeglobals][KDE]\n"
        "widgetStyle=Breeze\n"
        "\n"
        "[kdeglobals][General]\n"
        f"ColorScheme={scheme}\n"
        "\n"
        "[kdeglobals][Icons]\n"
        f"Theme={selected['icon']}\n"
        "\n"
        "[kdeglobals][Sounds]\n"
        f"Theme={selected['sound']}\n"
        "\n"
        "[plasmarc][Theme]\n"
        f"name={info['plasma_theme']}\n"
        "\n"
        "[kcminputrc][Mouse]\n"
        f"cursorTheme={selected['cursor']}\n"
        "cursorSize=24\n"
        "\n"
        "[kwinrc][org.kde.kdecoration2]\n"
        f"library={DECORATION_LIBRARY}\n"
        f"theme=__aurorae__svg__{info['decoration']}\n"
        "\n"
        "[ksplashrc][KSplash]\n"
        "Engine=KSplashQML\n"
        f"Theme={lf_id}\n"
    )


# ---------------------------------------------------------------------------
# Escritura atómica y KConfig
# ---------------------------------------------------------------------------


def write_atomic_text(path: Path, content: str, mode: int | None = None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    existing_mode: int | None = None
    if path.exists():
        try:
            existing_mode = path.stat().st_mode & 0o777
        except OSError:
            existing_mode = None
    fd, temp_name = tempfile.mkstemp(
        prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent)
    )
    temp_path = Path(temp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
        if mode is not None:
            os.chmod(temp_path, mode)
        elif existing_mode is not None:
            os.chmod(temp_path, existing_mode)
        else:
            os.chmod(temp_path, 0o644)
        os.replace(temp_path, path)
    except BaseException:
        try:
            temp_path.unlink()
        except OSError:
            pass
        raise


def merge_kconfig_text(existing: str, updates: dict[str, dict[str, str]]) -> str:
    """Fusiona claves en un archivo KConfig conservando el resto de claves."""
    pending = {section: dict(values) for section, values in updates.items()}
    output: list[str] = []
    lines = existing.splitlines()
    current_section: str | None = None
    seen_sections: set[str] = set()

    def flush_section(section: str | None) -> None:
        if section is None or section not in pending:
            return
        for key, value in pending[section].items():
            output.append(f"{key}={value}")
        pending.pop(section, None)

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            flush_section(current_section)
            current_section = stripped[1:-1]
            seen_sections.add(current_section)
            output.append(line)
            continue
        if (
            current_section is not None
            and current_section in pending
            and "=" in line
            and not stripped.startswith("#")
        ):
            key = line.split("=", 1)[0].strip()
            if key in pending[current_section]:
                value = pending[current_section].pop(key)
                output.append(f"{key}={value}")
                continue
        output.append(line)

    flush_section(current_section)

    # Claves que no existían dentro de secciones ya presentes.
    for section in list(updates.keys()):
        remaining = pending.get(section)
        if not remaining:
            continue
        # Buscar la sección en la salida actual y añadir sus claves al final.
        try:
            start = output.index(f"[{section}]")
        except ValueError:
            continue
        end = len(output)
        for index in range(start + 1, len(output)):
            candidate = output[index].strip()
            if candidate.startswith("[") and candidate.endswith("]"):
                end = index
                break
        insert_at = end
        while insert_at > start + 1 and output[insert_at - 1] == "":
            insert_at -= 1
        additions = [f"{key}={value}" for key, value in remaining.items()]
        output[insert_at:insert_at] = additions
        pending.pop(section, None)

    while output and output[-1] == "":
        output.pop()

    for section, values in pending.items():
        if not values:
            continue
        if output:
            output.append("")
        output.append(f"[{section}]")
        for key, value in values.items():
            output.append(f"{key}={value}")

    return "\n".join(output).rstrip("\n") + "\n"


def apply_config_files(
    config_home: Path,
    palette: dict[str, str],
    variant: str,
    choices: dict[str, str],
) -> list[Path]:
    info = VARIANTS[variant]
    scheme = info["scheme"]
    lf_id = info["look_and_feel"]
    kdeglobals_sections = build_color_sections(
        palette, scheme, info["display"]
    )
    kdeglobals_sections["KDE"]["widgetStyle"] = "Breeze"
    kdeglobals_sections["Icons"] = {"Theme": choices["icon"]}
    kdeglobals_sections["Sounds"] = {"Theme": choices["sound"]}
    updates: dict[str, dict[str, dict[str, str]]] = {
        "kdeglobals": kdeglobals_sections,
        "plasmarc": {"Theme": {"name": info["plasma_theme"]}},
        "kwinrc": {
            "org.kde.kdecoration2": {
                "library": DECORATION_LIBRARY,
                "theme": f"__aurorae__svg__{info['decoration']}",
            }
        },
        "kcminputrc": {
            "Mouse": {
                "cursorTheme": choices["cursor"],
                "cursorSize": "24",
            }
        },
        "ksplashrc": {
            "KSplash": {
                "Engine": "KSplashQML",
                "Theme": lf_id,
            }
        },
    }
    written: list[Path] = []
    for filename, sections in updates.items():
        target = config_home / filename
        existing = ""
        if target.is_file():
            try:
                existing = target.read_text(encoding="utf-8")
            except OSError:
                existing = ""
        merged = merge_kconfig_text(existing, sections)
        write_atomic_text(target, merged)
        written.append(target)
    return written


def build_external_commands(
    variant: str, choices: dict[str, str]
) -> list[list[str]]:
    """Órdenes que se ejecutarían con las herramientas estándar de Plasma."""
    info = VARIANTS[variant]
    lf_id = info["look_and_feel"]
    scheme = info["scheme"]
    commands: list[list[str]] = []

    if shutil.which("plasma-apply-lookandfeel"):
        commands.append(["plasma-apply-lookandfeel", "--apply", lf_id])
    if shutil.which("plasma-apply-colorscheme"):
        commands.append(["plasma-apply-colorscheme", scheme])
    if shutil.which("kwriteconfig6"):
        keys = (
            ("kdeglobals", "General", "ColorScheme", scheme),
            ("kdeglobals", "KDE", "widgetStyle", "Breeze"),
            ("kdeglobals", "Icons", "Theme", choices["icon"]),
            ("kdeglobals", "Sounds", "Theme", choices["sound"]),
            ("plasmarc", "Theme", "name", info["plasma_theme"]),
            ("kwinrc", "org.kde.kdecoration2", "library", DECORATION_LIBRARY),
            (
                "kwinrc",
                "org.kde.kdecoration2",
                "theme",
                f"__aurorae__svg__{info['decoration']}",
            ),
            ("kcminputrc", "Mouse", "cursorTheme", choices["cursor"]),
            ("kcminputrc", "Mouse", "cursorSize", "24"),
            ("ksplashrc", "KSplash", "Engine", "KSplashQML"),
            ("ksplashrc", "KSplash", "Theme", lf_id),
        )
        for filename, group, key, value in keys:
            commands.append(
                [
                    "kwriteconfig6",
                    "--file",
                    filename,
                    "--group",
                    group,
                    "--key",
                    key,
                    "--type",
                    "string",
                    value,
                ]
            )
    return commands


def run_external_commands(
    variant: str,
    choices: dict[str, str],
    env: dict[str, str] | None = None,
) -> list[list[str]]:
    source = os.environ if env is None else env
    commands = build_external_commands(variant, choices)
    executed: list[list[str]] = []
    for command in commands:
        try:
            result = subprocess.run(
                command,
                check=False,
                capture_output=True,
                text=True,
                timeout=60,
                env=source if env is not None else None,
            )
        except (OSError, subprocess.SubprocessError) as exc:
            print(
                f"kde-theme-sync: aviso: no se pudo ejecutar "
                f"{' '.join(command)}: {exc}",
                file=sys.stderr,
            )
            continue
        executed.append(command)
        if result.returncode != 0:
            detail = (result.stderr or result.stdout or "").strip()
            print(
                f"kde-theme-sync: aviso: {' '.join(command)} terminó con "
                f"código {result.returncode}"
                + (f": {detail}" if detail else ""),
                file=sys.stderr,
            )
    return executed


# ---------------------------------------------------------------------------
# Instalación / sincronización / desinstalación
# ---------------------------------------------------------------------------


def install_tree(source: Path, target: Path) -> None:
    if not source.is_dir():
        raise KdeThemeError(f"falta el directorio de origen: {source}")
    target.parent.mkdir(parents=True, exist_ok=True)
    temp_target = target.parent / f".{target.name}.tmp-{os.getpid()}"
    if temp_target.exists():
        shutil.rmtree(temp_target)
    try:
        shutil.copytree(source, temp_target, symlinks=False)
        if target.exists():
            shutil.rmtree(target)
        os.replace(temp_target, target)
    except BaseException:
        if temp_target.exists():
            shutil.rmtree(temp_target, ignore_errors=True)
        raise


def look_and_feel_path(data_home: Path, variant: str) -> Path:
    return (
        data_home
        / "plasma"
        / "look-and-feel"
        / VARIANTS[variant]["look_and_feel"]
    )


def installed_scheme_path(data_home: Path, scheme: str) -> Path:
    return data_home / "color-schemes" / f"{scheme}.colors"


def desktoptheme_path(data_home: Path, theme_id: str = PLASMA_THEME) -> Path:
    return data_home / "plasma" / "desktoptheme" / theme_id


def aurorae_path(data_home: Path, theme_id: str = DECORATION_NAME) -> Path:
    return data_home / "aurorae" / "themes" / theme_id


def wallpaper_plugin_source_dir() -> Path:
    return source_dir() / WALLPAPER_PLUGIN_SOURCE / WALLPAPER_PLUGIN_ID


def wallpaper_plugin_path(
    data_home: Path, plugin_id: str = WALLPAPER_PLUGIN_ID
) -> Path:
    return data_home / "plasma" / "wallpapers" / plugin_id


def palette_is_light(palette: dict[str, str]) -> bool:
    return relative_luminance(palette["surface"]) > 0.5


def variant_is_light(variant: str, palette: dict[str, str]) -> bool:
    if variant != "kabuto":
        return True
    return palette_is_light(palette)


def colloid_source_dir() -> Path:
    return source_dir() / COLLOID_SOURCE_DIR


def role_colors(palette: dict[str, str]) -> dict[str, str]:
    """Colores Material 3 de Kabuto para las clases ColorScheme de KSvg."""
    p = normalize_palette(palette)
    surface = p["surfaceContainer"]
    text = p["fgSurface"]
    view_hover = mix_hex(p["primary"], surface, 0.88)
    return {
        "Text": text,
        "Background": surface,
        "Highlight": p["primary"],
        "ViewText": text,
        "ViewBackground": p["surface"],
        "ViewHover": view_hover,
        "ViewFocus": p["primary"],
        "ButtonText": text,
        "ButtonBackground": p["surfaceContainerHigh"],
        "ButtonHover": p["surfaceContainerHighest"],
        "ButtonFocus": p["primary"],
        "HeaderBackground": p["surfaceContainer"],
        "Frame": p["outlineVariant"],
        "NeutralText": ensure_contrast(p["secondary"], surface, text, 4.5),
        "PositiveText": ensure_contrast(p["tertiary"], surface, text, 4.5),
        "NegativeText": ensure_contrast(p["error"], surface, text, 4.5),
    }


def recolor_svg_text(text: str, palette: dict[str, str]) -> str:
    """Reescribe las clases ColorScheme-* y acentos heredados de Colloid.

    KSvg sustituye las clases ColorScheme-* con el esquema activo; además se
    actualizan los valores de respaldo del bloque ``<style>`` y los acentos
    fijos de Colloid para que el SVG renderizado coincida con la paleta de
    Kabuto incluso antes de que KSvg aplique el esquema.
    """
    p = normalize_palette(palette)
    roles = role_colors(p)
    accents = {
        "#3daee9": p["primary"],
        "#3daee6": p["primary"],
        "#3476cf": p["primary"],
        "#1e92ff": p["primary"],
        "#3281ea": p["primary"],
        "#93cee9": roles["ViewHover"],
        "#9abbe7": roles["ViewHover"],
        "#2ecc71": p["primary"],
    }

    def replace_rule(match: re.Match[str]) -> str:
        name = match.group(1)
        color = roles.get(name)
        if not color:
            return match.group(0)
        block = match.group(0)
        block = re.sub(
            r"(color\s*:\s*)#[0-9A-Fa-f]{3,8}",
            lambda found: found.group(1) + color,
            block,
        )
        block = re.sub(
            r"(stop-color\s*:\s*)#[0-9A-Fa-f]{3,8}",
            lambda found: found.group(1) + color,
            block,
        )
        return block

    text = re.sub(
        r"\.ColorScheme-([A-Za-z]+)\s*\{[^{}]*\}",
        replace_rule,
        text,
    )

    def replace_hex(match: re.Match[str]) -> str:
        return accents.get(match.group(0).lower(), match.group(0))

    return re.sub(r"#[0-9A-Fa-f]{6}", replace_hex, text)


def read_svg_text(path: Path) -> str:
    if path.suffix == ".svgz":
        with gzip.open(path, "rt", encoding="utf-8") as handle:
            return handle.read()
    return path.read_text(encoding="utf-8")


def write_svg_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.suffix == ".svgz":
        data = text.encode("utf-8")
        with path.open("wb") as raw:
            with gzip.GzipFile(fileobj=raw, mode="wb", mtime=0) as handle:
                handle.write(data)
    else:
        path.write_text(text, encoding="utf-8")


def recolor_svg_tree(root: Path, palette: dict[str, str]) -> None:
    for path in sorted(root.rglob("*")):
        if not path.is_file() or path.suffix not in {".svg", ".svgz"}:
            continue
        text = read_svg_text(path)
        write_svg_text(path, recolor_svg_text(text, palette))


def replace_directory(temp_target: Path, target: Path) -> None:
    if target.exists():
        if target.is_dir():
            shutil.rmtree(target)
        else:
            target.unlink()
    os.replace(temp_target, target)


def render_desktoptheme_metadata(
    theme_id: str,
    display_name: str,
    description: str,
) -> tuple[str, str, str]:
    metadata_json = json.dumps(
        {
            "KPackageStructure": "Plasma/Theme",
            "KPlugin": {
                "Authors": [
                    {"Name": "Kabuto Shell"},
                    {
                        "Name": "Vinceliuice",
                        "Email": "vinceliuice@hotmail.com",
                    },
                ],
                "Category": "Plasma Theme",
                "Description": description,
                "EnabledByDefault": True,
                "Id": theme_id,
                "License": "GPL-3.0-or-later",
                "Name": display_name,
                "Version": "1.0.0",
                "Website": "https://github.com/leriart/kabuto-shell",
            },
            "X-Plasma-API": "5.0",
        },
        ensure_ascii=False,
        indent=4,
    ) + "\n"
    metadata_desktop = (
        "[Desktop Entry]\n"
        f"Name={display_name}\n"
        f"Comment={description}\n"
        "X-KDE-PluginInfo-Author=Kabuto Shell; Vinceliuice\n"
        "X-KDE-PluginInfo-Email=vinceliuice@hotmail.com\n"
        f"X-KDE-PluginInfo-Name={theme_id}\n"
        "X-KDE-PluginInfo-Version=1.0.0\n"
        "X-KDE-PluginInfo-Category=Plasma Theme\n"
        "X-KDE-PluginInfo-Depends=\n"
        "X-KDE-PluginInfo-License=GPL-3.0-or-later\n"
        "X-KDE-PluginInfo-EnabledByDefault=true\n"
        "X-Plasma-API=5.0\n"
        "\n"
        "[ContrastEffect]\n"
        "enabled=false\n"
        "contrast=0.2\n"
        "intensity=1.4\n"
        "saturation=10\n"
        "\n"
        "[AdaptiveTransparency]\n"
        "enabled=false\n"
    )
    plasmarc = (
        "[AdaptiveTransparency]\n"
        "enabled=false\n"
        "\n"
        "[ContrastEffect]\n"
        "enabled=false\n"
    )
    return metadata_json, metadata_desktop, plasmarc


def build_desktoptheme(
    dest: Path,
    *,
    theme_id: str,
    display_name: str,
    scheme_name: str,
    description: str,
    palette: dict[str, str],
    light: bool | None = None,
) -> None:
    """Materializa un tema Plasma a partir de Colloid y la paleta Kabuto.

    Usa la base Colloid-dark y superpone Colloid-light cuando corresponde
    (el mismo esquema que el instalador de Colloid).  Las capas ``solid/``
    se aplican como principales para que paneles, menús y tooltips queden
    opacos, sin blur ni transparencia adaptativa.
    """
    colloid = colloid_source_dir() / "plasma" / "desktoptheme"
    dark_source = colloid / "Colloid-dark"
    light_source = colloid / "Colloid-light"
    icons_source = colloid / "icons"
    for required in (dark_source, light_source, icons_source):
        if not required.is_dir():
            raise KdeThemeError(f"no existe el recurso de Colloid: {required}")

    effective_light = palette_is_light(palette) if light is None else light
    dest.parent.mkdir(parents=True, exist_ok=True)
    temp_target = dest.parent / f".{dest.name}.tmp-{os.getpid()}"
    if temp_target.exists():
        shutil.rmtree(temp_target)
    try:
        shutil.copytree(dark_source, temp_target, symlinks=False)
        if effective_light:
            shutil.copytree(
                light_source,
                temp_target,
                dirs_exist_ok=True,
                symlinks=False,
            )
        shutil.copytree(
            icons_source,
            temp_target / "icons",
            dirs_exist_ok=True,
            symlinks=False,
        )
        # Variante sólida de Colloid como principal (sin translucidez).
        for sub in ("widgets", "dialogs"):
            solid = temp_target / "solid" / sub
            if solid.is_dir():
                for entry in solid.iterdir():
                    if entry.is_file():
                        shutil.copy2(entry, temp_target / sub / entry.name)
        for removed in ("solid", "translucent"):
            folder = temp_target / removed
            if folder.is_dir():
                shutil.rmtree(folder)
        recolor_svg_tree(temp_target, palette)

        metadata_json, metadata_desktop, plasmarc = (
            render_desktoptheme_metadata(theme_id, display_name, description)
        )
        write_atomic_text(temp_target / "metadata.json", metadata_json)
        write_atomic_text(temp_target / "metadata.desktop", metadata_desktop)
        write_atomic_text(temp_target / "plasmarc", plasmarc)
        write_atomic_text(
            temp_target / "colors",
            render_color_scheme(palette, scheme_name, display_name),
        )
        replace_directory(temp_target, dest)
    except BaseException:
        if temp_target.exists():
            shutil.rmtree(temp_target, ignore_errors=True)
        raise


def rgb_xml(hex_color: str) -> str:
    red, green, blue = parse_hex(hex_color)
    return f"{red},{green},{blue}"


def render_aurorae_rc(template: str, palette: dict[str, str]) -> str:
    p = normalize_palette(palette)
    replacements = {
        "ActiveTextColor": rgb_xml(p["fgSurface"]),
        "InactiveTextColor": rgb_xml(p["fgSurfaceVariant"]),
        "ActiveFocusedTabColor": rgb_xml(p["surfaceContainerHigh"]),
        "ActiveUnfocusedTabColor": rgb_xml(p["surfaceContainer"]),
        "InactiveFocusedTabColor": rgb_xml(p["surfaceContainer"]),
        "InactiveUnfocusedTabColor": rgb_xml(p["surfaceContainer"]),
    }
    for key, value in replacements.items():
        template = re.sub(
            rf"(?m)^{re.escape(key)}=.*$",
            f"{key}={value}",
            template,
        )
    return template


def render_aurorae_metadata(
    theme_id: str,
    display_name: str,
    description: str,
) -> tuple[str, str]:
    metadata_json = json.dumps(
        {
            "KPackageStructure": "KWin/Aurorae",
            "KPlugin": {
                "Authors": [
                    {"Name": "Kabuto Shell"},
                    {
                        "Name": "Vinceliuice",
                        "Email": "vinceliuice@hotmail.com",
                    },
                ],
                "Category": "Plasma 6 Window Decorations",
                "Description": description,
                "EnabledByDefault": True,
                "Id": theme_id,
                "License": "GPL-3.0-or-later",
                "Name": display_name,
                "ServiceTypes": ["KWin/Aurorae"],
                "Version": "1.0.0",
                "X-KDE-PluginInfo-blur": False,
            },
        },
        ensure_ascii=False,
        indent=4,
    ) + "\n"
    metadata_desktop = (
        "[Desktop Entry]\n"
        f"Name={display_name}\n"
        f"Comment={description}\n"
        "X-KDE-PluginInfo-Author=Kabuto Shell; Vinceliuice\n"
        "X-KDE-PluginInfo-Email=vinceliuice@hotmail.com\n"
        f"X-KDE-PluginInfo-Name={theme_id}\n"
        "X-KDE-PluginInfo-Version=1.0.0\n"
        "X-KDE-PluginInfo-Category=Plasma 6 Window Decorations\n"
        "X-KDE-PluginInfo-Depends=\n"
        "X-KDE-PluginInfo-License=GPL-3.0-or-later\n"
        "X-KDE-PluginInfo-EnabledByDefault=true\n"
        "X-KDE-PluginInfo-blur=false\n"
    )
    return metadata_json, metadata_desktop


def build_aurorae_theme(
    dest: Path,
    *,
    theme_id: str,
    display_name: str,
    description: str,
    palette: dict[str, str],
    light: bool | None = None,
) -> None:
    """Materializa la decoración Aurorae de Kabuto desde Colloid."""
    colloid = colloid_source_dir() / "aurorae"
    dark_source = colloid / "Colloid-dark-round"
    light_source = colloid / "Colloid-light-round"
    common_source = colloid / "common"
    for required in (dark_source, light_source, common_source):
        if not required.is_dir():
            raise KdeThemeError(f"no existe el recurso Aurorae de Colloid: {required}")

    effective_light = palette_is_light(palette) if light is None else light
    source = light_source if effective_light else dark_source
    dest.parent.mkdir(parents=True, exist_ok=True)
    temp_target = dest.parent / f".{dest.name}.tmp-{os.getpid()}"
    if temp_target.exists():
        shutil.rmtree(temp_target)
    try:
        shutil.copytree(source, temp_target, symlinks=False)
        for entry in common_source.iterdir():
            if entry.is_file():
                shutil.copy2(entry, temp_target / entry.name)
        # Plantilla rc original (antes de borrar los archivos de Colloid).
        rc_template = ""
        for candidate in temp_target.iterdir():
            if (
                candidate.is_file()
                and candidate.name.endswith("rc")
                and candidate.name not in {"metadata.desktop"}
            ):
                rc_template = candidate.read_text(encoding="utf-8")
                candidate.unlink()
        if not rc_template:
            raise KdeThemeError("la plantilla Aurorae de Colloid no tiene rc")
        for name in ("metadata.desktop", "metadata.json"):
            target = temp_target / name
            if target.exists():
                target.unlink()
        recolor_svg_tree(temp_target, palette)
        write_atomic_text(
            temp_target / f"{theme_id}rc",
            render_aurorae_rc(rc_template, palette),
        )
        metadata_json, metadata_desktop = render_aurorae_metadata(
            theme_id, display_name, description
        )
        write_atomic_text(temp_target / "metadata.json", metadata_json)
        write_atomic_text(temp_target / "metadata.desktop", metadata_desktop)
        replace_directory(temp_target, dest)
    except BaseException:
        if temp_target.exists():
            shutil.rmtree(temp_target, ignore_errors=True)
        raise


def install_assets(
    data_home: Path,
    env: dict[str, str] | None = None,
) -> None:
    source = source_dir()
    lf_source = source / "look-and-feel"
    if not lf_source.is_dir():
        raise KdeThemeError(f"no existe el recurso del tema: {lf_source}")
    if not colloid_source_dir().is_dir():
        raise KdeThemeError(
            f"no existe el origen de Colloid en {colloid_source_dir()}"
        )

    plugin_source = wallpaper_plugin_source_dir()
    if not plugin_source.is_dir():
        raise KdeThemeError(
            f"no existe el plugin de fondos de Kabuto: {plugin_source}"
        )

    active_palette, _ = resolve_active_palette(env, variant="kabuto")
    for variant in VARIANT_ORDER:
        info = VARIANTS[variant]
        lf_id = info["look_and_feel"]
        install_tree(lf_source / lf_id, look_and_feel_path(data_home, variant))
        choices = detect_choices(variant, env)
        write_atomic_text(
            look_and_feel_path(data_home, variant) / "contents" / "defaults",
            render_look_and_feel_defaults(variant, choices),
        )
        palette = active_palette if variant == "kabuto" else info["palette"]
        light = variant_is_light(variant, palette)
        build_desktoptheme(
            desktoptheme_path(data_home, info["plasma_theme"]),
            theme_id=info["plasma_theme"],
            display_name=info["display"],
            scheme_name=info["scheme"],
            description=info["description"],
            palette=palette,
            light=light,
        )
        build_aurorae_theme(
            aurorae_path(data_home, info["decoration"]),
            theme_id=info["decoration"],
            display_name=info["display"],
            description=(
                "Decoración de ventanas "
                f"{info['display']} para Plasma 6 (base Aurorae Colloid, "
                "GPL-3.0), esquinas redondeadas y botones lineales."
            ),
            palette=palette,
            light=light,
        )
        scheme_path = installed_scheme_path(data_home, info["scheme"])
        write_atomic_text(
            scheme_path,
            render_color_scheme(palette, info["scheme"], info["display"]),
        )
    # Plugin QML de fondo propio de Kabuto para Plasma 6 (imagen, GIF y
    # vídeo con transiciones de dos capas). Vive en el XDG del usuario.
    install_tree(plugin_source, wallpaper_plugin_path(data_home))


def sync_color_scheme(
    data_home: Path,
    palette: dict[str, str],
) -> list[Path]:
    written: list[Path] = []
    scheme_path = installed_scheme_path(data_home, "Kabuto")
    write_atomic_text(
        scheme_path,
        render_color_scheme(palette, "Kabuto", "Kabuto"),
    )
    written.append(scheme_path)

    light = variant_is_light("kabuto", palette)
    theme = desktoptheme_path(data_home, "kabuto")
    if theme.is_dir():
        build_desktoptheme(
            theme,
            theme_id="kabuto",
            display_name="Kabuto",
            scheme_name="Kabuto",
            description=VARIANTS["kabuto"]["description"],
            palette=palette,
            light=light,
        )
        written.append(theme / "colors")

    decoration = aurorae_path(data_home, "Kabuto")
    if decoration.is_dir():
        build_aurorae_theme(
            decoration,
            theme_id="Kabuto",
            display_name="Kabuto",
            description=(
                "Decoración de ventanas Kabuto para Plasma 6 (base Aurorae "
                "Colloid, GPL-3.0), esquinas redondeadas y botones lineales."
            ),
            palette=palette,
            light=light,
        )
        written.append(decoration / "metadata.json")
    return written


def uninstall_assets(data_home: Path) -> list[Path]:
    removed: list[Path] = []
    targets: list[Path] = []
    for variant in VARIANT_ORDER:
        info = VARIANTS[variant]
        targets.append(look_and_feel_path(data_home, variant))
        targets.append(desktoptheme_path(data_home, info["plasma_theme"]))
        targets.append(aurorae_path(data_home, info["decoration"]))
        targets.append(installed_scheme_path(data_home, info["scheme"]))
    targets.append(wallpaper_plugin_path(data_home))
    for target in targets:
        if target.is_dir():
            shutil.rmtree(target)
            removed.append(target)
        elif target.exists():
            target.unlink()
            removed.append(target)
    return removed


def print_config_payload(
    env: dict[str, str] | None = None,
    *,
    variant: str = "kabuto",
    palette_explicit: str | None = None,
    style: str | None = None,
    palette_source: str | None = None,
) -> dict[str, Any]:
    source = os.environ if env is None else env
    info = VARIANTS[variant]
    palette, palette_path = resolve_variant_palette(
        source,
        variant=variant,
        explicit=palette_explicit,
        style=style,
        palette_source=palette_source,
    )
    choices = detect_choices(variant, source)
    data_home = env_data_home(source)
    config_home = env_config_home(source)
    payload: dict[str, Any] = {
        "variant": variant,
        "data_home": str(data_home),
        "config_home": str(config_home),
        "look_and_feel": {
            "id": info["look_and_feel"],
            "name": info["display"],
            "path": str(look_and_feel_path(data_home, variant)),
        },
        "color_scheme": {
            "name": info["scheme"],
            "display_name": info["display"],
            "path": str(installed_scheme_path(data_home, info["scheme"])),
            "source": str(palette_path) if palette_path else "base",
            "palette": palette,
        },
        "plasma_theme": info["plasma_theme"],
        "plasma_theme_path": str(
            desktoptheme_path(data_home, info["plasma_theme"])
        ),
        "window_decoration": {
            "library": DECORATION_LIBRARY,
            "theme": f"__aurorae__svg__{info['decoration']}",
            "path": str(aurorae_path(data_home, info["decoration"])),
        },
        "icon_theme": choices["icon"],
        "cursor_theme": choices["cursor"],
        "sound_theme": choices["sound"],
        "splash_theme": info["look_and_feel"],
        "wallpaper_plugin": {
            "id": WALLPAPER_PLUGIN_ID,
            "path": str(wallpaper_plugin_path(data_home)),
        },
        "external_apply_disabled": no_external_commands(source),
        "kdeglobals": render_kdeglobals(
            palette,
            info["scheme"],
            info["display"],
            icon_theme=choices["icon"],
            sound_theme=choices["sound"],
        ),
    }
    return payload


def apply_theme(
    data_home: Path,
    config_home: Path,
    env: dict[str, str] | None,
    *,
    variant: str,
    palette: dict[str, str],
    dry_run: bool,
) -> list[str]:
    info = VARIANTS[variant]
    choices = detect_choices(variant, env)
    installed_lf = look_and_feel_path(data_home, variant)
    if not (installed_lf / "contents" / "defaults").is_file():
        raise KdeThemeError(
            f"el tema global {info['look_and_feel']} no está instalado en "
            f"{data_home}; ejecuta antes --install"
        )

    executed: list[str] = []
    external_disabled = dry_run or no_external_commands(env)
    if not external_disabled:
        for command in run_external_commands(variant, choices, env):
            executed.append(" ".join(command))

    written = apply_config_files(config_home, palette, variant, choices)
    for path in written:
        executed.append(f"config:{path}")
    return executed


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="kde-theme-sync.py",
        description=(
            "Instala y sincroniza el tema global Kabuto para KDE Plasma 6 "
            "sin tocar el sistema (todo vive en XDG del usuario)."
        ),
    )
    parser.add_argument(
        "--install",
        action="store_true",
        help="instala el paquete de tema global, Plasma, Aurorae y esquemas",
    )
    parser.add_argument(
        "--sync",
        action="store_true",
        help="regenera Kabuto.colors desde la paleta activa de Kabuto",
    )
    parser.add_argument(
        "--uninstall",
        action="store_true",
        help="elimina los archivos del tema instalados en XDG_DATA_HOME",
    )
    parser.add_argument(
        "--print-config",
        action="store_true",
        help="imprime en JSON la configuración efectiva sin escribir nada",
    )
    parser.add_argument(
        "--apply",
        action="store_true",
        help=(
            "aplica el tema con plasma-apply-lookandfeel, "
            "plasma-apply-colorscheme y kwriteconfig6 si están disponibles, "
            "y escribe la configuración KDE del usuario"
        ),
    )
    parser.add_argument(
        "--no-apply",
        action="store_true",
        help=(
            "no ejecuta herramientas externas de Plasma (sí escribe la "
            "configuración si se pasó --apply)"
        ),
    )
    parser.add_argument(
        "--variant",
        choices=list(VARIANT_ORDER),
        default="kabuto",
        help="variante del tema global a aplicar (por defecto kabuto)",
    )
    parser.add_argument(
        "--palette",
        default=None,
        help="ruta explícita a un JSON de paleta de Kabuto",
    )
    parser.add_argument(
        "--style",
        choices=list(STYLE_TO_FILE.keys()),
        default=None,
        help="fuerza el estilo de paleta (material, oled, perla, ghost, mamba-negra)",
    )
    parser.add_argument(
        "--palette-source",
        choices=["accent", "wallpaper"],
        default=None,
        help="fuerza la fuente de paleta (accent o wallpaper)",
    )
    return parser


def main(argv: list[str] | None = None, env: dict[str, str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    source_env = os.environ if env is None else env
    data_home = env_data_home(source_env)
    config_home = env_config_home(source_env)

    try:
        if args.print_config:
            payload = print_config_payload(
                source_env,
                variant=args.variant,
                palette_explicit=args.palette,
                style=args.style,
                palette_source=args.palette_source,
            )
            sys.stdout.write(
                json.dumps(payload, ensure_ascii=False, indent=2) + "\n"
            )
            return 0

        did_something = False

        if args.uninstall:
            removed = uninstall_assets(data_home)
            did_something = True
            print(f"kde-theme-sync: desinstalados {len(removed)} elementos")
            if args.install or args.sync or args.apply:
                print(
                    "kde-theme-sync: --uninstall tiene prioridad; se omite el resto",
                    file=sys.stderr,
                )
            return 0

        if args.install:
            install_assets(data_home, source_env)
            did_something = True
            print(
                "kde-theme-sync: tema Kabuto instalado en "
                f"{data_home}"
            )

        # La paleta activa de la shell alimenta siempre Kabuto.colors; las
        # variantes clara y Perla conservan su base estática al aplicarse.
        sync_palette: dict[str, str] | None = None
        if args.sync or args.install:
            sync_palette, _ = resolve_active_palette(
                source_env,
                explicit=args.palette,
                style=args.style,
                palette_source=args.palette_source,
                variant="kabuto",
            )

        if args.sync and not args.install:
            assert sync_palette is not None
            written = sync_color_scheme(data_home, sync_palette)
            did_something = True
            print(
                "kde-theme-sync: esquema Kabuto sincronizado en "
                f"{written[0]}"
            )
        elif args.install and sync_palette is not None:
            # Al instalar se sincroniza siempre Kabuto.colors con la paleta
            # activa, pero los esquemas claro y Perla conservan su base.
            sync_color_scheme(data_home, sync_palette)

        if args.apply:
            apply_palette, _ = resolve_variant_palette(
                source_env,
                variant=args.variant,
                explicit=args.palette,
                style=args.style,
                palette_source=args.palette_source,
            )
            executed = apply_theme(
                data_home,
                config_home,
                source_env,
                variant=args.variant,
                palette=apply_palette,
                dry_run=args.no_apply,
            )
            did_something = True
            print(
                f"kde-theme-sync: tema {VARIANTS[args.variant]['look_and_feel']} "
                f"aplicado ({len(executed)} acciones)"
            )

        if not did_something:
            # Sin acción explícita, imprimir la configuración es seguro y
            # no modifica nada.
            payload = print_config_payload(
                source_env,
                variant=args.variant,
                palette_explicit=args.palette,
                style=args.style,
                palette_source=args.palette_source,
            )
            sys.stdout.write(
                json.dumps(payload, ensure_ascii=False, indent=2) + "\n"
            )
        return 0
    except KdeThemeError as exc:
        print(f"kde-theme-sync: error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
