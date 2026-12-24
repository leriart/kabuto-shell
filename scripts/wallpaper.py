#!/usr/bin/env python3
"""Backend de wallpapers y paletas extraídas de Kabuto Shell.

Expone dos subcomandos que imprimen JSON limpio por stdout y errores JSON por
stderr (con código de salida distinto de cero):

* ``scan``: recorre carpetas de wallpapers, clasifica imágenes fijas, GIF y
  vídeos, deduplica por ruta real y genera miniaturas cacheadas para GIF y
  vídeo usando ``ffmpeg`` si está disponible.
* ``extract``: extrae una paleta de colores a partir de una imagen fija, GIF o
  vídeo. Usa ``matugen`` (``--dry-run -j hex``) cuando está disponible y, si
  no, calcula una paleta determinista en Python puro a partir de píxeles RGB
  obtenidos con ``ffmpeg``. Publica las cinco paletas de Kabuto de forma
  atómica en la caché.

Sólo usa la biblioteca estándar de Python 3. Las paletas y metadatos JSON se
escriben de forma atómica (temporal en el mismo directorio + ``os.replace``);
nunca escribe fuera de la caché indicada (``--cache`` o
``$XDG_CACHE_HOME/caparazon``).
"""

from __future__ import annotations

import argparse
import colorsys
import hashlib
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

STYLES = ("material", "oled", "perla", "ghost", "mamba-negra")

PALETTE_KEYS = (
    "surface",
    "surfaceContainerLowest",
    "surfaceContainerLow",
    "surfaceContainer",
    "surfaceContainerHigh",
    "surfaceContainerHighest",
    "fgSurface",
    "fgSurfaceVariant",
    "outline",
    "outlineVariant",
    "primary",
    "fgPrimary",
    "secondary",
    "tertiary",
    "error",
    "errorContainer",
    "fgErrorContainer",
)

EXTENSION_KINDS = {
    ".jpg": "image",
    ".jpeg": "image",
    ".png": "image",
    ".webp": "image",
    ".bmp": "image",
    ".tif": "image",
    ".tiff": "image",
    ".svg": "image",
    ".gif": "animated",
    ".mp4": "video",
    ".webm": "video",
    ".mov": "video",
    ".avi": "video",
    ".mkv": "video",
}

MAX_WALLPAPERS = 500
MAX_SOURCE_BYTES = 512 * 1024 * 1024

FFMPEG_TIMEOUT = 25
MATUGEN_TIMEOUT = 30

_HEX_RE = re.compile(r"^#[0-9a-fA-F]{6}$")
_SCHEME_RE = re.compile(r"^[a-z][a-z0-9-]*$")

# Superficies fijas de las plantillas de integration/theme/quickshell-*.json.
FIXED_SURFACES: dict[str, dict[str, str]] = {
    "oled": {
        "surface": "#000000",
        "surfaceContainerLowest": "#000000",
        "surfaceContainerLow": "#080808",
        "surfaceContainer": "#0F0F0F",
        "surfaceContainerHigh": "#161616",
        "surfaceContainerHighest": "#1E1E1E",
        "fgSurface": "#F2F2F2",
        "fgSurfaceVariant": "#B8B8B8",
        "outline": "#6E6E6E",
        "outlineVariant": "#2A2A2A",
    },
    "perla": {
        "surface": "#FAF9F6",
        "surfaceContainerLowest": "#FFFFFF",
        "surfaceContainerLow": "#F4F2ED",
        "surfaceContainer": "#EDEAE4",
        "surfaceContainerHigh": "#E5E1DA",
        "surfaceContainerHighest": "#DBD6CD",
        "fgSurface": "#1C1B19",
        "fgSurfaceVariant": "#56534D",
        "outline": "#9B968C",
        "outlineVariant": "#D6D1C7",
    },
    "ghost": {
        "surface": "#FFFFFF",
        "surfaceContainerLowest": "#FFFFFF",
        "surfaceContainerLow": "#F8F7F4",
        "surfaceContainer": "#F1F0EC",
        "surfaceContainerHigh": "#EAE8E3",
        "surfaceContainerHighest": "#E2E0DA",
        "fgSurface": "#1C1B19",
        "fgSurfaceVariant": "#56534D",
        "outline": "#9B968C",
        "outlineVariant": "#D6D1C7",
    },
    "mamba-negra": {
        "surface": "#000000",
        "surfaceContainerLowest": "#000000",
        "surfaceContainerLow": "#000000",
        "surfaceContainer": "#000000",
        "surfaceContainerHigh": "#161616",
        "surfaceContainerHighest": "#1E1E1E",
        "fgSurface": "#F2F2F2",
        "fgSurfaceVariant": "#B8B8B8",
        "outline": "#6E6E6E",
        "outlineVariant": "#2A2A2A",
    },
}

# Superficies neutras oscuras para Material cuando se usa el fallback puro.
FALLBACK_MATERIAL_SURFACES: dict[str, str] = {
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
}


class WallpaperError(Exception):
    """Error controlado del CLI con mensaje para stderr."""

    def __init__(self, message: str, code: int = 1) -> None:
        super().__init__(message)
        self.message = message
        self.code = code


class JsonArgumentParser(argparse.ArgumentParser):
    """ArgumentParser que informa de los errores como JSON por stderr."""

    def error(self, message: str) -> None:  # type: ignore[override]
        raise WallpaperError(message, 2)


# ---------------------------------------------------------------------------
# Utilidades de rutas, JSON y procesos
# ---------------------------------------------------------------------------


def cache_dir_for(explicit: str | None) -> Path:
    """Caché de Kabuto: ``--cache`` literal o ``$XDG_CACHE_HOME/caparazon``."""
    if explicit:
        return Path(os.path.abspath(os.path.expanduser(explicit)))
    xdg = os.environ.get("XDG_CACHE_HOME", "").strip()
    base = Path(os.path.expanduser(xdg)) if xdg else Path.home() / ".cache"
    return Path(os.path.abspath(str(base / "caparazon")))


def default_scan_dirs() -> list[Path]:
    """Carpetas de wallpapers razonables del usuario."""
    home = Path.home()
    return [
        home / "Pictures" / "Wallpapers",
        home / "Pictures",
        home / ".local" / "share" / "wallpapers",
    ]


def _atomic_write_json(path: Path, payload: Any) -> None:
    """Escribe JSON con temporal en el mismo directorio y ``os.replace``."""
    target = Path(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{target.name}-", suffix=".tmp", dir=str(target.parent)
    )
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, ensure_ascii=False, separators=(",", ":"))
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        try:
            os.chmod(tmp_path, 0o644)
        except OSError:
            pass
        os.replace(tmp_path, target)
    finally:
        try:
            tmp_path.unlink()
        except FileNotFoundError:
            pass
        except OSError:
            pass


def _emit_stdout(payload: Any) -> None:
    sys.stdout.write(
        json.dumps(payload, ensure_ascii=False, separators=(",", ":")) + "\n"
    )
    sys.stdout.flush()


def _emit_error(message: str) -> None:
    sys.stderr.write(
        json.dumps({"error": message}, ensure_ascii=False, separators=(",", ":"))
        + "\n"
    )
    sys.stderr.flush()


def _run_binary(
    command: list[str],
    *,
    timeout: int,
    text: bool = False,
) -> subprocess.CompletedProcess[Any] | None:
    """Ejecuta un subproceso con timeout; nunca propaga OSError/Timeout."""
    try:
        return subprocess.run(  # noqa: S603
            command,
            capture_output=True,
            text=text,
            timeout=timeout,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None


# ---------------------------------------------------------------------------
# Escaneo y miniaturas
# ---------------------------------------------------------------------------


def _sha1_text(value: str) -> str:
    return hashlib.sha1(value.encode("utf-8", "surrogateescape")).hexdigest()


def _thumbnail_cache_valid(
    meta_path: Path,
    thumb_path: Path,
    source: Path,
    mtime_ns: int,
    size: int,
) -> bool:
    try:
        if not thumb_path.is_file():
            return False
    except OSError:
        return False
    try:
        data = json.loads(meta_path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return False
    return (
        isinstance(data, dict)
        and data.get("source") == str(source)
        and data.get("mtime_ns") == mtime_ns
        and data.get("size") == size
    )


def generate_thumbnail(source: Path, cache: Path, ffmpeg: str | None) -> str:
    """Genera o reutiliza la miniatura JPEG cacheada de un GIF/vídeo."""
    if not ffmpeg:
        return ""
    try:
        info = source.stat()
    except OSError:
        return ""

    key = _sha1_text(os.path.realpath(str(source)))
    thumbs_dir = cache / "wallpapers" / "thumbs"
    target = thumbs_dir / f"{key}.jpg"
    meta = thumbs_dir / f"{key}.json"

    if _thumbnail_cache_valid(meta, target, source, info.st_mtime_ns, info.st_size):
        return str(target)

    try:
        thumbs_dir.mkdir(parents=True, exist_ok=True)
    except OSError:
        return ""

    generated = False
    try:
        for with_seek in (True, False):
            command = [ffmpeg, "-y"]
            if with_seek:
                command += ["-ss", "1"]
            command += [
                "-i",
                str(source),
                "-frames:v",
                "1",
                "-vf",
                "scale=320:-1",
                "-q:v",
                "4",
                str(target),
            ]
            result = _run_binary(command, timeout=FFMPEG_TIMEOUT)
            if result is None or result.returncode != 0:
                try:
                    target.unlink()
                except OSError:
                    pass
                continue
            try:
                if not target.is_file():
                    continue
            except OSError:
                continue
            generated = True
            break
    except Exception:  # noqa: BLE001 - una miniatura nunca tumba el scan
        generated = False

    if not generated:
        for stale in (target, meta):
            try:
                stale.unlink()
            except OSError:
                pass
        return ""

    try:
        _atomic_write_json(
            meta,
            {
                "source": str(source),
                "mtime_ns": info.st_mtime_ns,
                "size": info.st_size,
            },
        )
    except OSError:
        # La miniatura existe; si mañana falta el sidecar se regenera.
        pass
    return str(target)


def _collect_scan_dirs(raw_dirs: list[str] | None) -> list[Path]:
    candidates = (
        [Path(os.path.expanduser(item)) for item in raw_dirs]
        if raw_dirs
        else default_scan_dirs()
    )
    folders: list[Path] = []
    seen: set[str] = set()
    for candidate in candidates:
        try:
            if not candidate.is_dir():
                continue
            real = os.path.realpath(str(candidate))
        except OSError:
            continue
        if real in seen:
            continue
        seen.add(real)
        folders.append(Path(os.path.abspath(str(candidate))))
    return folders


def scan_wallpapers(
    dirs: list[str] | None,
    cache: Path,
) -> dict[str, Any]:
    """Recorre las carpetas indicadas y devuelve el catálogo JSON."""
    folders = _collect_scan_dirs(dirs)
    ffmpeg = shutil.which("ffmpeg")
    wallpapers: list[dict[str, str]] = []
    seen_files: set[str] = set()

    for folder in folders:
        if len(wallpapers) >= MAX_WALLPAPERS:
            break
        try:
            walker = os.walk(
                str(folder), topdown=True, onerror=lambda _err: None, followlinks=False
            )
            for root, dirnames, filenames in walker:
                if len(wallpapers) >= MAX_WALLPAPERS:
                    break
                dirnames[:] = sorted(
                    name
                    for name in dirnames
                    if not name.startswith(".")
                    and not os.path.islink(os.path.join(root, name))
                )
                for filename in sorted(filenames):
                    if len(wallpapers) >= MAX_WALLPAPERS:
                        break
                    if filename.startswith("."):
                        continue
                    full = os.path.join(root, filename)
                    if os.path.islink(full):
                        continue
                    kind = EXTENSION_KINDS.get(Path(filename).suffix.lower())
                    if kind is None:
                        continue
                    try:
                        if not os.path.isfile(full):
                            continue
                        real = os.path.realpath(full)
                        if real in seen_files:
                            continue
                        real_path = Path(real)
                        real_path.stat()
                    except OSError:
                        continue
                    seen_files.add(real)
                    if kind == "image":
                        thumb = str(real_path)
                    else:
                        try:
                            thumb = generate_thumbnail(real_path, cache, ffmpeg)
                        except Exception:  # noqa: BLE001
                            thumb = ""
                    wallpapers.append(
                        {
                            "path": str(real_path),
                            "name": real_path.stem or real_path.name,
                            "kind": kind,
                            "thumb": thumb,
                            "folder": str(real_path.parent),
                        }
                    )
        except OSError:
            continue

    wallpapers.sort(
        key=lambda item: (
            item["name"].casefold(),
            item["name"],
            item["path"],
        )
    )
    return {
        "wallpapers": wallpapers,
        "folders": [str(folder) for folder in folders],
    }


# ---------------------------------------------------------------------------
# Paletas: matugen y fallback determinista
# ---------------------------------------------------------------------------


def _normalize_hex(value: Any) -> str:
    if not isinstance(value, str):
        raise ValueError("color no textual")
    text = value.strip()
    if not _HEX_RE.match(text):
        raise ValueError(f"color inválido: {value!r}")
    return text.lower()


def _compose_palette(
    surfaces: dict[str, str], accents: dict[str, str]
) -> dict[str, str]:
    palette: dict[str, str] = {}
    for key in PALETTE_KEYS:
        if key in surfaces:
            palette[key] = surfaces[key]
        else:
            palette[key] = accents[key]
    for key in PALETTE_KEYS:
        _normalize_hex(palette[key])
    return palette


def _matugen_role(colors: dict[str, Any], role: str, mode: str) -> str:
    try:
        node = colors[role]
    except KeyError as exc:
        raise ValueError(f"falta el rol {role}") from exc
    if not isinstance(node, dict):
        raise ValueError(f"rol inválido: {role}")
    try:
        variant = node[mode]
    except KeyError as exc:
        raise ValueError(f"falta {role}.{mode}") from exc
    if isinstance(variant, str):
        return _normalize_hex(variant)
    if isinstance(variant, dict):
        for key in ("color", "hex", "value"):
            if key in variant:
                return _normalize_hex(variant[key])
    raise ValueError(f"formato inválido en {role}.{mode}")


def _accents_from_matugen(colors: dict[str, Any], mode: str) -> dict[str, str]:
    return {
        "primary": _matugen_role(colors, "primary", mode),
        "fgPrimary": _matugen_role(colors, "on_primary", mode),
        "secondary": _matugen_role(colors, "secondary", mode),
        "tertiary": _matugen_role(colors, "tertiary", mode),
        "error": _matugen_role(colors, "error", mode),
        "errorContainer": _matugen_role(colors, "error_container", mode),
        "fgErrorContainer": _matugen_role(colors, "on_error_container", mode),
    }


def _surfaces_material_from_matugen(colors: dict[str, Any]) -> dict[str, str]:
    return {
        "surface": _matugen_role(colors, "surface", "dark"),
        "surfaceContainerLowest": _matugen_role(
            colors, "surface_container_lowest", "dark"
        ),
        "surfaceContainerLow": _matugen_role(
            colors, "surface_container_low", "dark"
        ),
        "surfaceContainer": _matugen_role(colors, "surface_container", "dark"),
        "surfaceContainerHigh": _matugen_role(
            colors, "surface_container_high", "dark"
        ),
        "surfaceContainerHighest": _matugen_role(
            colors, "surface_container_highest", "dark"
        ),
        "fgSurface": _matugen_role(colors, "on_surface", "dark"),
        "fgSurfaceVariant": _matugen_role(colors, "on_surface_variant", "dark"),
        "outline": _matugen_role(colors, "outline", "dark"),
        "outlineVariant": _matugen_role(colors, "outline_variant", "dark"),
    }


def build_palettes_from_matugen(data: Any) -> dict[str, dict[str, str]]:
    """Convierte la salida JSON de matugen en las cinco paletas de Kabuto."""
    if not isinstance(data, dict):
        raise ValueError("salida de matugen sin objeto raíz")
    colors = data.get("colors")
    if not isinstance(colors, dict):
        raise ValueError("salida de matugen sin colors")
    dark = _accents_from_matugen(colors, "dark")
    light = _accents_from_matugen(colors, "light")
    material_surfaces = _surfaces_material_from_matugen(colors)
    return {
        "material": _compose_palette(material_surfaces, dark),
        "oled": _compose_palette(FIXED_SURFACES["oled"], dark),
        "perla": _compose_palette(FIXED_SURFACES["perla"], light),
        "ghost": _compose_palette(FIXED_SURFACES["ghost"], dark),
        "mamba-negra": _compose_palette(FIXED_SURFACES["mamba-negra"], light),
    }


def _hex_from_hsl(hue: float, saturation: float, lightness: float) -> str:
    def clamp(value: float, low: float = 0.0, high: float = 1.0) -> float:
        return max(low, min(high, value))

    red, green, blue = colorsys.hls_to_rgb(
        hue % 1.0, clamp(lightness), clamp(saturation)
    )
    return "#{:02x}{:02x}{:02x}".format(
        int(round(clamp(red) * 255)),
        int(round(clamp(green) * 255)),
        int(round(clamp(blue) * 255)),
    )


def _hue_distance(first: float, second: float) -> float:
    diff = abs(first - second) % 1.0
    return min(diff, 1.0 - diff)


def _accent_seeds_from_rgb(
    rgb_bytes: bytes,
) -> tuple[float, float, float, float, float, float]:
    """Obtiene tonos/saturaciones dominantes de unos píxeles RGB.

    Devuelve ``(h_primary, s_primary, h_secondary, s_secondary,
    h_tertiary, s_tertiary)`` de forma totalmente determinista.
    """
    data = bytes(rgb_bytes)
    if len(data) < 3:
        raise ValueError("se necesitan al menos 3 bytes RGB")
    pixel_count = min(len(data) // 3, 4096)

    buckets: dict[int, dict[str, float]] = {}
    for index in range(pixel_count):
        offset = index * 3
        red = data[offset] / 255.0
        green = data[offset + 1] / 255.0
        blue = data[offset + 2] / 255.0
        hue, saturation, value = colorsys.rgb_to_hsv(red, green, blue)
        if saturation < 0.18 or value < 0.15:
            continue
        bucket_index = int(hue * 12) % 12
        bucket = buckets.get(bucket_index)
        if bucket is None:
            bucket = {
                "weight": 0.0,
                "cos": 0.0,
                "sin": 0.0,
                "sat": 0.0,
            }
            buckets[bucket_index] = bucket
        angle = 2.0 * math.pi * hue
        weight = saturation * (0.35 + 0.65 * value)
        bucket["weight"] += weight
        bucket["cos"] += math.cos(angle) * weight
        bucket["sin"] += math.sin(angle) * weight
        bucket["sat"] += saturation * weight

    if not buckets:
        return 0.58, 0.55, 0.64, 0.34, 0.10, 0.50

    ordered = sorted(
        buckets.items(), key=lambda item: (-item[1]["weight"], item[0])
    )
    candidates: list[tuple[float, float]] = []
    for _index, bucket in ordered:
        weight = bucket["weight"]
        if weight <= 0.0:
            continue
        hue = (math.atan2(bucket["sin"], bucket["cos"]) / (2.0 * math.pi)) % 1.0
        saturation = max(0.0, min(1.0, bucket["sat"] / weight))
        if all(_hue_distance(hue, known[0]) >= 0.08 for known in candidates):
            candidates.append((hue, saturation))

    primary_h, primary_s = candidates[0]
    if len(candidates) >= 2:
        secondary_h, secondary_s = candidates[1]
    else:
        secondary_h, secondary_s = primary_h, primary_s
    if len(candidates) >= 3:
        tertiary_h, tertiary_s = candidates[2]
    else:
        tertiary_h = (primary_h + 1.0 / 6.0) % 1.0
        tertiary_s = primary_s
    return (
        primary_h,
        primary_s,
        secondary_h,
        secondary_s,
        tertiary_h,
        tertiary_s,
    )


def fallback_accents_from_rgb(
    rgb_bytes: bytes,
) -> tuple[dict[str, str], dict[str, str]]:
    """Construye acentos oscuros y claros (formato Matugen) desde píxeles."""
    (
        primary_h,
        primary_s,
        secondary_h,
        secondary_s,
        tertiary_h,
        tertiary_s,
    ) = _accent_seeds_from_rgb(rgb_bytes)

    def clamp(value: float, low: float, high: float) -> float:
        return max(low, min(high, value))

    dark = {
        "primary": _hex_from_hsl(
            primary_h, clamp(0.45 + 0.40 * primary_s, 0.45, 0.82), 0.72
        ),
        "fgPrimary": _hex_from_hsl(
            primary_h, clamp(0.35 + 0.35 * primary_s, 0.35, 0.70), 0.18
        ),
        "secondary": _hex_from_hsl(
            secondary_h, clamp(0.20 + 0.30 * secondary_s, 0.20, 0.50), 0.74
        ),
        "tertiary": _hex_from_hsl(
            tertiary_h, clamp(0.40 + 0.35 * tertiary_s, 0.40, 0.78), 0.76
        ),
        "error": _hex_from_hsl(0.01, 0.78, 0.78),
        "errorContainer": _hex_from_hsl(0.01, 0.72, 0.25),
        "fgErrorContainer": _hex_from_hsl(0.01, 0.82, 0.88),
    }
    light = {
        "primary": _hex_from_hsl(
            primary_h, clamp(0.55 + 0.35 * primary_s, 0.55, 0.90), 0.38
        ),
        "fgPrimary": _hex_from_hsl(primary_h, 0.25, 0.97),
        "secondary": _hex_from_hsl(
            secondary_h, clamp(0.25 + 0.30 * secondary_s, 0.25, 0.55), 0.42
        ),
        "tertiary": _hex_from_hsl(
            tertiary_h, clamp(0.45 + 0.30 * tertiary_s, 0.45, 0.78), 0.40
        ),
        "error": _hex_from_hsl(0.01, 0.75, 0.42),
        "errorContainer": _hex_from_hsl(0.01, 0.80, 0.86),
        "fgErrorContainer": _hex_from_hsl(0.01, 0.70, 0.22),
    }
    return dark, light


def build_fallback_palettes(rgb_bytes: bytes) -> dict[str, dict[str, str]]:
    """Paleta determinista en Python puro para las cinco variantes."""
    dark, light = fallback_accents_from_rgb(rgb_bytes)
    return {
        "material": _compose_palette(FALLBACK_MATERIAL_SURFACES, dark),
        "oled": _compose_palette(FIXED_SURFACES["oled"], dark),
        "perla": _compose_palette(FIXED_SURFACES["perla"], light),
        "ghost": _compose_palette(FIXED_SURFACES["ghost"], dark),
        "mamba-negra": _compose_palette(FIXED_SURFACES["mamba-negra"], light),
    }


# ---------------------------------------------------------------------------
# Primer fotograma fijo para fondos animados
# ---------------------------------------------------------------------------


def _frame_cache_valid(
    meta_path: Path,
    frame_path: Path,
    source: Path,
    mtime_ns: int,
    size: int,
) -> bool:
    try:
        if not frame_path.is_file() or frame_path.stat().st_size <= 0:
            return False
        data = json.loads(meta_path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return False
    return (
        isinstance(data, dict)
        and data.get("source") == str(source)
        and data.get("mtime_ns") == mtime_ns
        and data.get("size") == size
    )


def extract_first_frame(
    source_arg: str,
    *,
    cache: Path,
    ffmpeg_arg: str | None = None,
) -> dict[str, Any]:
    """Devuelve una imagen fija con el primer fotograma de un GIF o vídeo.

    Los fondos fijos se devuelven tal cual. El fotograma se cachea en
    ``<cache>/wallpapers/frames`` para que KDE reciba siempre una imagen
    estática y no un segundo GIF/vídeo reproduciéndose.
    """
    raw = str(source_arg or "").strip()
    if not raw:
        raise WallpaperError("Falta la ruta del wallpaper.", 2)
    source = Path(os.path.abspath(os.path.expanduser(raw)))
    try:
        info = source.stat()
        if not source.is_file():
            raise WallpaperError(f"No es un archivo válido: {source}")
    except OSError as exc:
        raise WallpaperError(f"No se puede leer el wallpaper {source}: {exc}") from exc
    kind = EXTENSION_KINDS.get(source.suffix.lower())
    if kind is None:
        raise WallpaperError(
            f"Formato de wallpaper no reconocido: {source.suffix or source.name}"
        )
    if kind == "image":
        return {
            "ok": True,
            "source": str(source),
            "path": str(source),
            "kind": "image",
            "cached": False,
        }

    ffmpeg = _resolve_tool(ffmpeg_arg, "ffmpeg")
    if not ffmpeg:
        raise WallpaperError(
            "Se necesita ffmpeg para extraer el primer fotograma de "
            f"{source.name}."
        )

    real_source = Path(os.path.realpath(str(source)))
    key = _sha1_text(str(real_source))
    frames_dir = cache / "wallpapers" / "frames"
    ext = ".png" if kind == "animated" else ".jpg"
    target = frames_dir / f"{key}{ext}"
    meta = frames_dir / f"{key}.json"
    if _frame_cache_valid(meta, target, real_source, info.st_mtime_ns, info.st_size):
        return {
            "ok": True,
            "source": str(source),
            "path": str(target),
            "kind": "image",
            "cached": True,
        }

    try:
        frames_dir.mkdir(parents=True, exist_ok=True)
    except OSError as exc:
        raise WallpaperError(
            f"No se pudo preparar la caché de fotogramas: {exc}"
        ) from exc

    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{key}-", suffix=ext, dir=str(frames_dir)
    )
    os.close(fd)
    tmp_path = Path(tmp_name)
    command = [ffmpeg, "-y", "-i", str(source), "-frames:v", "1"]
    if kind == "video":
        command += ["-q:v", "2"]
    command.append(str(tmp_path))
    result = _run_binary(command, timeout=FFMPEG_TIMEOUT)
    try:
        if (
            result is None
            or result.returncode != 0
            or not tmp_path.is_file()
            or tmp_path.stat().st_size <= 0
        ):
            raise WallpaperError(
                "No se pudo extraer el primer fotograma del wallpaper "
                f"{source.name} con ffmpeg."
            )
        os.replace(tmp_path, target)
        _atomic_write_json(
            meta,
            {
                "source": str(real_source),
                "mtime_ns": info.st_mtime_ns,
                "size": info.st_size,
                "frame": target.name,
            },
        )
    finally:
        try:
            if tmp_path.exists():
                tmp_path.unlink()
        except OSError:
            pass

    return {
        "ok": True,
        "source": str(source),
        "path": str(target),
        "kind": "image",
        "cached": False,
    }


# ---------------------------------------------------------------------------
# Extracción de color
# ---------------------------------------------------------------------------


def _resolve_tool(explicit: str | None, name: str) -> str | None:
    if explicit:
        return os.path.expanduser(explicit)
    return shutil.which(name)


def _parse_matugen_output(stdout: str) -> Any:
    try:
        return json.loads(stdout)
    except ValueError:
        start = stdout.find("{")
        end = stdout.rfind("}")
        if start >= 0 and end > start:
            try:
                return json.loads(stdout[start : end + 1])
            except ValueError:
                return None
        return None


def _try_matugen(
    binary: str | None, color_source: Path, scheme: str
) -> dict[str, dict[str, str]] | None:
    if not binary:
        return None
    command = [
        binary,
        "image",
        str(color_source),
        "--dry-run",
        "-j",
        "hex",
        "-t",
        scheme,
        "-m",
        "dark",
        # En fondos animados el fotograma suele tener bandas/zonas negras
        # (letterbox, fondo de anime, fundido inicial). El índice 0 de matugen
        # elige el color dominante y acaba en negro -> paleta por defecto
        # rosada. Preferir la saturación toma el acento real de la imagen.
        "--prefer",
        "saturation",
    ]
    result = _run_binary(command, timeout=MATUGEN_TIMEOUT, text=True)
    if result is None or result.returncode != 0:
        return None
    parsed = _parse_matugen_output(result.stdout or "")
    if parsed is None:
        return None
    try:
        return build_palettes_from_matugen(parsed)
    except (ValueError, KeyError, TypeError):
        return None


def _extract_frame(ffmpeg: str, source: Path, frame: Path) -> None:
    command = [
        ffmpeg,
        "-y",
        "-i",
        str(source),
        "-frames:v",
        "1",
        "-vf",
        "scale=256:-1",
        str(frame),
    ]
    result = _run_binary(command, timeout=FFMPEG_TIMEOUT)
    if result is None:
        raise WallpaperError(
            "No se pudo ejecutar ffmpeg para extraer un fotograma del wallpaper"
        )
    try:
        exists = frame.is_file()
    except OSError:
        exists = False
    if result.returncode != 0 or not exists:
        raise WallpaperError(
            "No se pudo extraer un fotograma del wallpaper con ffmpeg"
        )


def _fallback_from_ffmpeg(
    ffmpeg: str | None, color_source: Path
) -> dict[str, dict[str, str]]:
    if not ffmpeg:
        raise WallpaperError(
            "No se pudo extraer la paleta: matugen no está disponible o falló "
            "y ffmpeg no está instalado"
        )
    command = [
        ffmpeg,
        "-y",
        "-i",
        str(color_source),
        "-frames:v",
        "1",
        "-vf",
        "scale=32:32",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
        "-",
    ]
    result = _run_binary(command, timeout=FFMPEG_TIMEOUT)
    if result is None:
        raise WallpaperError(
            "No se pudo ejecutar ffmpeg para extraer los colores del wallpaper"
        )
    if result.returncode != 0:
        raise WallpaperError(
            "No se pudo extraer la paleta del wallpaper con ffmpeg"
        )
    rgb = result.stdout if isinstance(result.stdout, (bytes, bytearray)) else b""
    if len(rgb) < 3:
        raise WallpaperError(
            "ffmpeg no devolvió píxeles RGB para calcular la paleta"
        )
    try:
        return build_fallback_palettes(bytes(rgb))
    except ValueError as exc:
        raise WallpaperError(f"Píxeles RGB inválidos: {exc}") from exc


def _write_palette_files(
    cache: Path, palettes: dict[str, dict[str, str]]
) -> list[str]:
    files: list[str] = []
    try:
        cache.mkdir(parents=True, exist_ok=True)
    except OSError as exc:
        raise WallpaperError(f"No se pudo preparar la caché: {exc}") from exc
    for style in STYLES:
        target = cache / f"colors-wallpaper-{style}.json"
        try:
            _atomic_write_json(target, palettes[style])
        except OSError as exc:
            raise WallpaperError(
                f"No se pudo escribir la paleta {target.name}: {exc}"
            ) from exc
        files.append(str(target))
    return files


def extract_wallpaper(
    source_arg: str,
    *,
    cache: Path,
    scheme: str,
    matugen_arg: str | None,
    ffmpeg_arg: str | None,
) -> dict[str, Any]:
    """Extrae la paleta de un wallpaper y escribe las cinco variantes."""
    source = Path(os.path.abspath(os.path.expanduser(source_arg)))
    try:
        if not source.exists():
            raise WallpaperError(f"El archivo no existe: {source}")
        if not source.is_file():
            raise WallpaperError(f"La ruta no es un archivo: {source}")
        info = source.stat()
    except WallpaperError:
        raise
    except OSError as exc:
        raise WallpaperError(f"No se pudo leer el archivo: {exc}") from exc

    kind = EXTENSION_KINDS.get(source.suffix.lower())
    if kind is None:
        raise WallpaperError(
            f"Formato no soportado para extraer color: {source.suffix or '(sin extensión)'}"
        )
    if info.st_size > MAX_SOURCE_BYTES:
        raise WallpaperError(
            f"El archivo es demasiado grande ({info.st_size} bytes)"
        )
    if not _SCHEME_RE.match(scheme):
        raise WallpaperError(f"Esquema de matugen inválido: {scheme}")

    if cache.exists() and not cache.is_dir():
        raise WallpaperError(f"La caché no es un directorio: {cache}")

    ffmpeg = _resolve_tool(ffmpeg_arg, "ffmpeg")
    matugen = _resolve_tool(matugen_arg, "matugen")

    frame_path: Path | None = None
    try:
        if kind in ("animated", "video"):
            if not ffmpeg:
                raise WallpaperError(
                    "Se necesita ffmpeg para extraer un fotograma de "
                    f"{source.name}"
                )
            try:
                cache.mkdir(parents=True, exist_ok=True)
            except OSError as exc:
                raise WallpaperError(f"No se pudo crear la caché: {exc}") from exc
            fd, tmp_name = tempfile.mkstemp(
                prefix=".wallpaper-frame-", suffix=".png", dir=str(cache)
            )
            os.close(fd)
            frame_path = Path(tmp_name)
            try:
                frame_path.unlink()
            except OSError:
                pass
            _extract_frame(ffmpeg, source, frame_path)
            color_source = frame_path
        else:
            color_source = source

        palettes = _try_matugen(matugen, color_source, scheme)
        if palettes is None:
            palettes = _fallback_from_ffmpeg(ffmpeg, color_source)

        files = _write_palette_files(cache, palettes)
    finally:
        if frame_path is not None:
            try:
                frame_path.unlink()
            except OSError:
                pass

    return {
        "ok": True,
        "source": str(source),
        "scheme": scheme,
        "palette": palettes["material"],
        "files": files,
    }


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def build_parser() -> JsonArgumentParser:
    parser = JsonArgumentParser(
        prog="wallpaper.py",
        description="Backend de wallpapers y paletas de Kabuto Shell",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    scan = subparsers.add_parser(
        "scan",
        help="Escanea carpetas de wallpapers y genera miniaturas",
    )
    scan.add_argument("--dir", action="append", default=None, dest="dirs")
    scan.add_argument("--cache", default=None)

    extract = subparsers.add_parser(
        "extract",
        help="Extrae la paleta de un wallpaper",
    )
    extract.add_argument("source")
    extract.add_argument("--cache", default=None)
    extract.add_argument("--scheme", default="scheme-tonal-spot")
    extract.add_argument("--matugen", default=None)
    extract.add_argument("--ffmpeg", default=None)

    frame = subparsers.add_parser(
        "frame",
        help="Extrae o reutiliza una imagen fija con el primer fotograma",
    )
    frame.add_argument("source")
    frame.add_argument("--cache", default=None)
    frame.add_argument("--ffmpeg", default=None)

    return parser


def run_cli(argv: list[str] | None = None) -> int:
    parser = build_parser()
    try:
        args = parser.parse_args(argv)
    except WallpaperError as exc:
        _emit_error(exc.message)
        return exc.code

    try:
        if args.command == "scan":
            cache = cache_dir_for(args.cache)
            payload = scan_wallpapers(args.dirs, cache)
            _emit_stdout(payload)
            return 0
        if args.command == "extract":
            cache = cache_dir_for(args.cache)
            payload = extract_wallpaper(
                args.source,
                cache=cache,
                scheme=args.scheme,
                matugen_arg=args.matugen,
                ffmpeg_arg=args.ffmpeg,
            )
            _emit_stdout(payload)
            return 0
        if args.command == "frame":
            cache = cache_dir_for(args.cache)
            payload = extract_first_frame(
                args.source,
                cache=cache,
                ffmpeg_arg=args.ffmpeg,
            )
            _emit_stdout(payload)
            return 0
        raise WallpaperError(f"Subcomando desconocido: {args.command}", 2)
    except WallpaperError as exc:
        _emit_error(exc.message)
        return exc.code
    except Exception as exc:  # noqa: BLE001 - nunca traceback al usuario
        _emit_error(f"Error inesperado: {exc}")
        return 1


def main(argv: list[str] | None = None) -> int:
    return run_cli(argv)


if __name__ == "__main__":
    raise SystemExit(main())
