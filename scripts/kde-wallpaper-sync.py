#!/usr/bin/env python3
"""Sincroniza el fondo elegido en Kabuto Shell con KDE Plasma 6.

Lee ``$XDG_CONFIG_HOME/caparazon/wallpaper.json`` (o los valores explícitos
que le pasa la shell) y aplica el mismo fondo a todos los escritorios de
Plasma mediante ``org.kde.plasmashell.evaluateScript`` usando ``qdbus6``,
``gdbus`` o ``dbus-send``. Si el plugin propio
``org.kabuto.shell.wallpaper`` está instalado en ``$XDG_DATA_HOME`` se usa
ese como único motor (imagen, GIF y vídeo con transiciones de Ax-Less); si
falta, cae a ``org.kde.image`` con la imagen o el primer fotograma fijo
cacheado de GIF/vídeo (así nunca hay dos GIFs a la vez).

Sólo usa la biblioteca estándar. Nunca ejecuta ``sudo`` ni ``systemctl`` y no
escribe archivos. Si no hay sesión Plasma, si ``KABUTO_NO_KDE_WALLPAPER`` está
activo o si falta el archivo, termina sin llamar a D-Bus.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any
from urllib.parse import unquote, urlparse

PLUGIN_ID = "org.kabuto.shell.wallpaper"
IMAGE_PLUGIN_ID = "org.kde.image"

TRANSITIONS = ("fade", "zoom", "slide")
DEFAULT_TRANSITION = "fade"
DEFAULT_DURATION = 300
MIN_DURATION = 200
MAX_DURATION = 1500
DEFAULT_FILL_MODE = 2

IMAGE_EXTENSIONS = {
    ".jpg", ".jpeg", ".png", ".webp", ".bmp", ".tif", ".tiff", ".svg",
    ".avif",
}
ANIMATED_EXTENSIONS = {".gif"}
VIDEO_EXTENSIONS = {".mp4", ".webm", ".mov", ".avi", ".mkv", ".m4v"}

DBUS_TOOLS = ("qdbus6", "gdbus", "dbus-send")


def _truthy(value: Any) -> bool:
    if isinstance(value, bool):
        return value
    if isinstance(value, (int, float)):
        return value != 0
    return str(value or "").strip().lower() in {
        "1", "true", "yes", "on", "si", "sí",
    }


def _env_home(env: dict[str, str]) -> Path:
    return Path(env.get("HOME") or str(Path.home())).expanduser()


def _env_config_home(env: dict[str, str]) -> Path:
    value = (env.get("XDG_CONFIG_HOME") or "").strip()
    if value:
        return Path(value).expanduser()
    return _env_home(env) / ".config"


def _env_data_home(env: dict[str, str]) -> Path:
    value = (env.get("XDG_DATA_HOME") or "").strip()
    if value:
        return Path(value).expanduser()
    return _env_home(env) / ".local" / "share"


def _data_dirs(env: dict[str, str]) -> list[Path]:
    dirs: list[Path] = []
    for candidate in (_env_data_home(env),):
        if candidate not in dirs:
            dirs.append(candidate)
    raw = env.get("XDG_DATA_DIRS")
    if raw is None:
        raw = "/usr/local/share:/usr/share"
    for item in raw.split(":"):
        item = item.strip()
        if not item:
            continue
        path = Path(item).expanduser()
        if path not in dirs:
            dirs.append(path)
    return dirs


def disabled(env: dict[str, str]) -> bool:
    return _truthy(env.get("KABUTO_NO_KDE_WALLPAPER"))


def is_plasma_session(env: dict[str, str]) -> bool:
    """Detecta una sesión Plasma/KDE sin consultar procesos ni D-Bus."""
    desktops = " ".join((
        env.get("XDG_CURRENT_DESKTOP") or "",
        env.get("XDG_SESSION_DESKTOP") or "",
    )).upper()
    if "NIRI" in desktops:
        return False
    if "KDE" in desktops or "PLASMA" in desktops:
        return True
    if _truthy(env.get("KDE_FULL_SESSION")):
        return True
    return False


def normalize_transition(value: Any) -> str:
    raw = str(value or "").strip().lower()
    return raw if raw in TRANSITIONS else DEFAULT_TRANSITION


def clamp_duration(value: Any, fallback: int = DEFAULT_DURATION) -> int:
    base = fallback if isinstance(fallback, int) and not isinstance(
        fallback, bool
    ) else DEFAULT_DURATION
    base = max(MIN_DURATION, min(MAX_DURATION, base))
    if value is None or value == "" or isinstance(value, bool):
        number = base
    else:
        try:
            number = int(round(float(value)))
        except (TypeError, ValueError):
            number = base
    return max(MIN_DURATION, min(MAX_DURATION, number))


def normalize_bool(value: Any, fallback: bool = False) -> bool:
    if value is None or value == "":
        return fallback
    return _truthy(value)


def normalize_path(raw: Any) -> str:
    value = str(raw or "").strip()
    if not value:
        return ""
    if value.startswith("file://"):
        parsed = urlparse(value)
        value = unquote(parsed.path)
    value = os.path.expanduser(value)
    return value


def kind_for(path: str) -> str:
    suffix = Path(str(path or "").strip()).suffix.lower()
    if suffix in VIDEO_EXTENSIONS:
        return "video"
    if suffix in ANIMATED_EXTENSIONS:
        return "animated"
    return "image"


def plugin_source_dirs(env: dict[str, str]) -> list[Path]:
    return [
        directory / "plasma" / "wallpapers" / PLUGIN_ID / "contents" / "ui"
        for directory in _data_dirs(env)
    ]


def plugin_installed(env: dict[str, str]) -> bool:
    for ui_dir in plugin_source_dirs(env):
        # El paquete KPackage necesita metadata.json junto a contents/.
        package_dir = ui_dir.parent.parent
        if (package_dir / "metadata.json").is_file() and (
            ui_dir / "main.qml"
        ).is_file():
            return True
    return False


def cache_root(env: dict[str, str]) -> Path:
    value = (env.get("XDG_CACHE_HOME") or "").strip()
    if value:
        return Path(value).expanduser() / "caparazon"
    return _env_home(env) / ".cache" / "caparazon"


def extract_static_frame(
    path: str,
    env: dict[str, str],
    *,
    cache_dir: Path | None = None,
) -> tuple[str, str | None]:
    """Para GIF/vídeo devuelve una imagen fija con su primer fotograma.

    KDE nunca recibe el GIF o vídeo original: así el escritorio no reproduce
    un segundo GIF ni compite con la capa animada de la shell. Las imágenes
    fijas se devuelven sin cambios.
    """
    if kind_for(path) == "image":
        return path, None
    script = Path(__file__).resolve().with_name("wallpaper.py")
    if not script.is_file():
        return "", "no se encontró scripts/wallpaper.py para extraer el fotograma"
    cache = cache_dir if cache_dir is not None else cache_root(env)
    command = [
        sys.executable,
        str(script),
        "frame",
        path,
        "--cache",
        str(cache),
    ]
    try:
        result = subprocess.run(  # noqa: S603
            command,
            env=env,
            capture_output=True,
            text=True,
            timeout=35,
            check=False,
        )
    except (OSError, subprocess.SubprocessError) as exc:
        return "", f"no se pudo extraer el primer fotograma: {exc}"
    if result.returncode != 0:
        detail = ""
        try:
            payload = json.loads((result.stderr or "").strip())
            if isinstance(payload, dict) and isinstance(payload.get("error"), str):
                detail = payload["error"]
        except ValueError:
            detail = (result.stderr or result.stdout or "").strip()
        return "", detail or "no se pudo extraer el primer fotograma"
    try:
        payload = json.loads((result.stdout or "").strip())
    except ValueError:
        return "", "wallpaper.py frame devolvió una respuesta no válida"
    frame = (
        str(payload.get("path") or "").strip()
        if isinstance(payload, dict) else ""
    )
    if not frame or not Path(frame).is_file():
        return "", "el primer fotograma extraído no existe"
    return frame, None


def read_config(path: Path) -> dict[str, Any] | None:
    try:
        raw = path.read_text(encoding="utf-8")
    except OSError:
        return None
    try:
        data = json.loads(raw)
    except (ValueError, TypeError):
        return None
    if not isinstance(data, dict):
        return None
    return data


def _js_object(values: dict[str, Any], indent: str = "    ") -> str:
    lines: list[str] = []
    for key, value in values.items():
        rendered = json.dumps(value, ensure_ascii=False)
        lines.append(f"{indent}{json.dumps(key, ensure_ascii=False)}: {rendered}")
    return "{\n" + ",\n".join(lines) + "\n}"


def build_evaluate_script(plugin_id: str, values: dict[str, Any]) -> str:
    """Construye el script ES5 que Plasma ejecuta con evaluateScript."""
    values_js = _js_object(values)
    plugin_js = json.dumps(plugin_id, ensure_ascii=False)
    return f"""// Kabuto Shell: aplica el fondo a todos los escritorios y actividades.
var kabutoPlugin = {plugin_js};
var kabutoValues = {values_js};
var kabutoGroup = ["Wallpaper", kabutoPlugin, "General"];
var kabutoSeen = [];

function kabutoApplyDesktop(desktop) {{
    if (!desktop)
        return;
    for (var seenIndex = 0; seenIndex < kabutoSeen.length; ++seenIndex) {{
        if (kabutoSeen[seenIndex] === desktop)
            return;
    }}
    kabutoSeen.push(desktop);
    desktop.wallpaperPlugin = kabutoPlugin;
    desktop.currentConfigGroup = kabutoGroup;
    for (var key in kabutoValues) {{
        if (Object.prototype.hasOwnProperty.call(kabutoValues, key))
            desktop.writeConfig(key, kabutoValues[key]);
    }}
    if (typeof desktop.reloadConfig === "function")
        desktop.reloadConfig();
}}

try {{
    if (typeof activities === "function") {{
        var kabutoActivities = activities();
        if (typeof desktopsForActivity === "function") {{
            for (var ai = 0; ai < kabutoActivities.length; ++ai) {{
                var activityDesktops = desktopsForActivity(kabutoActivities[ai]);
                for (var aj = 0; aj < activityDesktops.length; ++aj)
                    kabutoApplyDesktop(activityDesktops[aj]);
            }}
        }}
    }}
}} catch (error) {{}}

try {{
    var kabutoDesktops = desktops();
    for (var di = 0; di < kabutoDesktops.length; ++di)
        kabutoApplyDesktop(kabutoDesktops[di]);
}} catch (error) {{}}
"""


def build_plan(
    path: str,
    *,
    transition: str = DEFAULT_TRANSITION,
    duration_ms: int = DEFAULT_DURATION,
    ken_burns: bool = False,
    plugin_available: bool = True,
    fill_mode: int = DEFAULT_FILL_MODE,
) -> dict[str, Any] | None:
    """Devuelve el plugin, sus claves y el script, o None si no aplica."""
    kind = kind_for(path)
    if plugin_available:
        values = {
            "Path": path,
            "Transition": normalize_transition(transition),
            "DurationMs": clamp_duration(duration_ms),
            "KenBurns": bool(ken_burns),
            "FillMode": int(fill_mode),
            # El motor QML de la shell (WallpaperLayer) pinta el fondo en
            # todas las sesiones; el plugin de Plasma sólo deja el fondo
            # transparente para no duplicar GIF/vídeo ni tapar la capa QML.
            "Transparent": True,
        }
        return {
            "plugin": PLUGIN_ID,
            "kind": kind,
            "values": values,
            "script": build_evaluate_script(PLUGIN_ID, values),
        }
    if kind == "video":
        return None
    values = {
        "Image": path,
        "FillMode": int(fill_mode),
        "PreviewImage": "null",
        "ForceImageAnimation": kind == "animated",
    }
    return {
        "plugin": IMAGE_PLUGIN_ID,
        "kind": kind,
        "values": values,
        "script": build_evaluate_script(IMAGE_PLUGIN_ID, values),
    }


def _gvariant_string(script: str) -> str:
    return json.dumps(script, ensure_ascii=False)


def build_dbus_command(tool: str, executable: str, script: str) -> list[str]:
    if tool == "qdbus6":
        return [
            executable,
            "org.kde.plasmashell",
            "/PlasmaShell",
            "org.kde.PlasmaShell.evaluateScript",
            script,
        ]
    if tool == "gdbus":
        return [
            executable,
            "call",
            "--session",
            "--dest",
            "org.kde.plasmashell",
            "--object-path",
            "/PlasmaShell",
            "--method",
            "org.kde.PlasmaShell.evaluateScript",
            _gvariant_string(script),
        ]
    if tool == "dbus-send":
        return [
            executable,
            "--session",
            "--dest=org.kde.plasmashell",
            "--type=method_call",
            "--print-reply",
            "/PlasmaShell",
            "org.kde.PlasmaShell.evaluateScript",
            "string:" + script,
        ]
    raise ValueError(f"herramienta D-Bus desconocida: {tool}")


def candidate_dbus_tools(
    env: dict[str, str],
) -> list[tuple[str, str]]:
    search_path = env.get("PATH") or os.defpath
    found: list[tuple[str, str]] = []
    for tool in DBUS_TOOLS:
        executable = shutil.which(tool, path=search_path)
        if executable:
            found.append((tool, executable))
    return found


def evaluate_script(
    script: str,
    env: dict[str, str],
    *,
    timeout: float = 10.0,
) -> dict[str, Any]:
    """Llama a plasmashell.evaluateScript probando las herramientas en orden."""
    tools = candidate_dbus_tools(env)
    if not tools:
        return {
            "ok": False,
            "tool": "",
            "error": "no hay qdbus6, gdbus ni dbus-send en PATH",
        }
    errors: list[str] = []
    for tool, executable in tools:
        command = build_dbus_command(tool, executable, script)
        try:
            result = subprocess.run(  # noqa: S603
                command,
                env=env,
                capture_output=True,
                text=True,
                timeout=timeout,
                check=False,
            )
        except (OSError, subprocess.TimeoutExpired) as error:
            errors.append(f"{tool}: {error}")
            continue
        if result.returncode == 0:
            return {
                "ok": True,
                "tool": tool,
                "stdout": result.stdout,
                "stderr": result.stderr,
            }
        detail = (result.stderr or result.stdout or "").strip()
        errors.append(
            f"{tool}: código {result.returncode}"
            + (f" ({detail})" if detail else "")
        )
    return {"ok": False, "tool": "", "error": "; ".join(errors)}


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="kde-wallpaper-sync.py",
        description=(
            "Aplica el fondo de Kabuto Shell a KDE Plasma mediante "
            "org.kde.plasmashell.evaluateScript (sin sudo ni systemctl)."
        ),
    )
    parser.add_argument(
        "--config",
        default=None,
        help="ruta de wallpaper.json (por defecto XDG_CONFIG_HOME/caparazon)",
    )
    parser.add_argument(
        "--path",
        default=None,
        help="ruta real del fondo; si se indica no exige enabled=true",
    )
    parser.add_argument(
        "--transition",
        default=None,
        help="fade, zoom o slide",
    )
    parser.add_argument(
        "--duration-ms",
        default=None,
        help=f"duración base en ms ({MIN_DURATION}-{MAX_DURATION})",
    )
    parser.add_argument(
        "--ken-burns",
        default=None,
        help="1/0 o on/off para el zoom lento en imágenes fijas",
    )
    parser.add_argument(
        "--fill-mode",
        default=str(DEFAULT_FILL_MODE),
        help="modo de encaje numérico de Plasma (por defecto 2, recorte)",
    )
    parser.add_argument(
        "--print-script",
        action="store_true",
        help="imprime el script de evaluateScript sin llamar a D-Bus",
    )
    parser.add_argument(
        "--cache",
        default=None,
        help="caché de Kabuto para los fotogramas fijados (por defecto XDG)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="calcula el destino sin llamar a D-Bus ni escribir nada",
    )
    return parser


def resolve_request(
    args: argparse.Namespace,
    env: dict[str, str],
) -> tuple[dict[str, Any] | None, int]:
    """Devuelve (datos de la petición, código de salida si es no-op)."""
    if disabled(env):
        return None, 0
    if not is_plasma_session(env):
        return None, 0

    config_path = (
        Path(args.config).expanduser()
        if args.config else _env_config_home(env) / "caparazon" / "wallpaper.json"
    )
    config = read_config(config_path)

    explicit_path = args.path is not None
    if explicit_path:
        path = normalize_path(args.path)
    else:
        if not config or config.get("enabled") is not True:
            return None, 0
        path = normalize_path(config.get("current"))
    if not path:
        return None, 0

    if not Path(path).is_file():
        print(
            f"kde-wallpaper-sync: el fondo no existe o no es un archivo: {path}",
            file=sys.stderr,
        )
        return None, 1

    if explicit_path:
        transition = normalize_transition(
            args.transition if args.transition is not None
            else (config or {}).get("transition")
        )
        raw_duration = (
            args.duration_ms if args.duration_ms is not None
            else (config or {}).get("transitionMs")
        )
        duration = clamp_duration(raw_duration, DEFAULT_DURATION)
        ken_burns = normalize_bool(
            args.ken_burns,
            _truthy((config or {}).get("kenBurns")),
        )
    else:
        assert config is not None
        transition = normalize_transition(
            args.transition if args.transition is not None
            else config.get("transition")
        )
        duration = clamp_duration(
            args.duration_ms if args.duration_ms is not None
            else config.get("transitionMs"),
            DEFAULT_DURATION,
        )
        ken_burns = normalize_bool(
            args.ken_burns,
            config.get("kenBurns") is True,
        )

    try:
        fill_mode = int(args.fill_mode)
    except (TypeError, ValueError):
        fill_mode = DEFAULT_FILL_MODE

    original_path = path
    available = plugin_installed(env)
    cache = (
        Path(args.cache).expanduser()
        if getattr(args, "cache", None) else cache_root(env)
    )
    # Con el plugin propio, Plasma es el único motor (decodifica GIF/vídeo y
    # hace la transición en su QML), así que recibe la ruta original. Sin el
    # plugin, org.kde.image no reproduce vídeo y no queremos un segundo GIF
    # animado: se le pasa el primer fotograma fijo cacheado.
    if available:
        static_path, frame_error = path, None
    else:
        static_path, frame_error = extract_static_frame(
            path, env, cache_dir=cache)
    if frame_error:
        print(
            f"kde-wallpaper-sync: no se pudo preparar el fondo fijo de "
            f"{Path(original_path).name}: {frame_error}",
            file=sys.stderr,
        )
        return None, 1
    return {
        "path": static_path,
        "source_path": original_path,
        "static_frame": static_path != original_path,
        "transition": transition,
        "duration_ms": duration,
        "ken_burns": ken_burns,
        "fill_mode": fill_mode,
        "plugin_available": available,
    }, 0


def main(
    argv: list[str] | None = None,
    env: dict[str, str] | None = None,
) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    source_env = dict(os.environ if env is None else env)

    request, noop_code = resolve_request(args, source_env)
    if request is None:
        if args.print_script:
            print("", end="")
        return noop_code

    plan = build_plan(
        request["path"],
        transition=request["transition"],
        duration_ms=request["duration_ms"],
        ken_burns=request["ken_burns"],
        plugin_available=request["plugin_available"],
        fill_mode=request["fill_mode"],
    )
    if plan is None:
        print(
            "kde-wallpaper-sync: el plugin de Kabuto no está instalado y "
            "org.kde.image no reproduce vídeo; no se toca el fondo de KDE",
            file=sys.stderr,
        )
        return 0

    if args.print_script:
        sys.stdout.write(str(plan["script"]))
        return 0
    if args.dry_run:
        print(
            f"kde-wallpaper-sync: {plan['plugin']} -> {request['path']} "
            f"({plan['kind']}, {request['transition']}, "
            f"{request['duration_ms']} ms)"
        )
        return 0

    result = evaluate_script(str(plan["script"]), source_env)
    if not result.get("ok"):
        print(
            "kde-wallpaper-sync: no se pudo aplicar el fondo a Plasma: "
            + str(result.get("error") or "error desconocido"),
            file=sys.stderr,
        )
        return 1
    print(
        f"kde-wallpaper-sync: {plan['plugin']} -> {request['path']} "
        f"({plan['kind']}, {request['transition']}, "
        f"{request['duration_ms']} ms)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
