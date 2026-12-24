#!/usr/bin/env python3
"""kabuto — CLI unificado de gestión de Kabuto Shell.

Sólo usa la biblioteca estándar de Python 3.11+. Las rutas respetan
XDG_CONFIG_HOME, XDG_CACHE_HOME y XDG_DATA_HOME para que las pruebas puedan
aislarse con un HOME temporal.

Variable de entorno útil para pruebas y entornos sin systemd:
    KABUTO_NO_SYSTEMCTL=1   No ejecuta systemctl --user (las operaciones que
                            lo usan avisan o se omiten de forma controlada).
"""

from __future__ import annotations

import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import unicodedata
from pathlib import Path
from typing import Any, Sequence

SERVICE_NAME = "caparazon-shell.service"
DEFAULT_VERSION = "0.1.0"

STYLES = ("material", "oled", "perla", "ghost", "mamba-negra")
PALETTE_SOURCES = ("accent", "wallpaper")
STYLE_DEFAULTS: dict[str, Any] = {
    "style": "material",
    "auto": False,
    "profile": "kabuto",
    "paletteSource": "accent",
}
FALLBACK_PROFILE_IDS = (
    "kabuto",
    "dotsquared",
    "frutiger-aero",
    "frutiger-aqua",
    "gnome",
    "liquid-glass",
    "manga",
    "retro",
    "lithic",
    "material",
    "adwaita",
    "fluent",
)

VALID_SCHEMES = (
    "scheme-tonal-spot",
    "scheme-vibrant",
    "scheme-expressive",
    "scheme-content",
    "scheme-fidelity",
    "scheme-neutral",
    "scheme-monochrome",
    "scheme-rainbow",
    "scheme-fruit-salad",
)
VALID_TRANSITIONS = ("fade", "zoom", "slide")
DEFAULT_SCHEME = "scheme-tonal-spot"
DEFAULT_TRANSITION = "fade"
DEFAULT_TRANSITION_MS = 700
MIN_TRANSITION_MS = 200
MAX_TRANSITION_MS = 1500
# Sin carpetas fijas: se eligen en el panel Fondos.
DEFAULT_WALLPAPER_FOLDERS: list[str] = []
WALLPAPER_EXTENSIONS = {
    ".jpg",
    ".jpeg",
    ".png",
    ".webp",
    ".bmp",
    ".tif",
    ".tiff",
    ".svg",
    ".avif",
    ".gif",
    ".mp4",
    ".webm",
    ".mov",
    ".avi",
    ".mkv",
    ".m4v",
}
PANEL_CATEGORIES = (
    "rapidas",
    "barra-dock",
    "calendario",
    "musica",
    "fondos",
    "sistema",
    "configs",
    "niri-configs",
)
DEFAULT_PANEL_CATEGORY = "calendario"

HELP_TEXT = """Kabuto Shell — CLI de gestión

Uso: kabuto [comando] [argumentos]

Información y diagnóstico
  help, --help, -h           Muestra esta ayuda agrupada
  version, -v, --version     Muestra la versión de Kabuto Shell
  path [shell|config|cache|repo]
                             Muestra las rutas detectadas
  status [--json]            Estado del servicio, shell, tema y fondos
  doctor [--json]            Comprueba binarios, archivos y servicio
  check-update               Comprueba si hay una actualización disponible

Instalación y sistema
  install [args...]          Ejecuta install.sh del repositorio con tus args
  uninstall [--yes|-y]       Desinstala Kabuto Shell (alias: goodbye)
  goodbye [--yes|-y]         Alias de uninstall; no borra tu configuración
  update                     Actualiza el repo y reinstala la shell
  restart | reload           Reinicia caparazon-shell.service
  start | stop | quit        Arranca o detiene el servicio (quit = stop)
  logs [--lines N] [--follow]
                             Muestra el registro del servicio
  repair                     Ejecuta scripts/caparazon-repair

Menús, IPC y compositor
  menu [toggle|open|close]   Controla el menú central (por defecto toggle)
  panel [categoría|toggle|close]
                             Abre el menú secundario en una categoría
                             (rapidas, barra-dock, calendario, musica,
                             fondos, sistema, configs, niri-configs)
  power [toggle|open|close]  Controla el menú de sesión
  ipc <args...>              Pasa argumentos a caparazon-shell-ipc
  wm <args...>               Pasa argumentos a caparazon-wm

Apariencia y contenido
  style [show|list]          Muestra el estilo actual o estilos/perfiles
  style palette <id>         Cambia el estilo de color (alias: style set)
  style profile <id>         Cambia el perfil visual
  style source accent|wallpaper
  style auto on|off          Activa o desactiva el estilo automático
  wallpaper [status]         Muestra la configuración de fondos
  wallpaper list [--json]    Lista los fondos disponibles
  wallpaper set <archivo> [--scheme <esquema>]
      [--transition fade|zoom|slide] [--transition-ms N]
      [--ken-burns on|off] [--no-colors] [--no-enable] [--no-restart]
  wallpaper extract <archivo>

Variables de entorno
  KABUTO_REPO, CAPARAZON_REPO   Ruta al repositorio de Kabuto Shell
  XDG_CONFIG_HOME, XDG_CACHE_HOME, XDG_DATA_HOME
  KABUTO_NO_SYSTEMCTL=1         Evita ejecutar systemctl --user (pruebas)

Ejemplos
  kabuto status --json
  kabuto style palette oled --no-restart
  kabuto wallpaper set ~/Pictures/fondo.png --transition fade --no-restart
"""


class CliError(Exception):
    """Error controlado con mensaje en español y código de salida."""

    def __init__(self, message: str, code: int = 1) -> None:
        super().__init__(message)
        self.message = message
        self.code = code


# ---------------------------------------------------------------------------
# Rutas y utilidades generales
# ---------------------------------------------------------------------------


def home_dir() -> Path:
    return Path(os.path.expanduser("~"))


def config_home() -> Path:
    value = os.environ.get("XDG_CONFIG_HOME", "").strip()
    base = Path(os.path.expanduser(value)) if value else home_dir() / ".config"
    return base


def cache_home() -> Path:
    value = os.environ.get("XDG_CACHE_HOME", "").strip()
    base = Path(os.path.expanduser(value)) if value else home_dir() / ".cache"
    return base


def data_home() -> Path:
    value = os.environ.get("XDG_DATA_HOME", "").strip()
    base = Path(os.path.expanduser(value)) if value else home_dir() / ".local" / "share"
    return base


def config_dir() -> Path:
    return config_home() / "caparazon"


def cache_dir() -> Path:
    return cache_home() / "caparazon"


def update_conf_path() -> Path:
    return config_dir() / "update.conf"


def style_path() -> Path:
    return config_dir() / "style.json"


def wallpaper_path() -> Path:
    return config_dir() / "wallpaper.json"


def local_bin_dirs() -> list[Path]:
    candidates: list[Path] = []
    xdg_bin = os.environ.get("XDG_BIN_HOME", "").strip()
    if xdg_bin:
        candidates.append(Path(os.path.expanduser(xdg_bin)))
    candidates.append(home_dir() / ".local" / "bin")
    return candidates


def find_binary(name: str) -> Path | None:
    """Busca un ejecutable en PATH y en los directorios de binarios de usuario."""
    found = shutil.which(name)
    if found:
        return Path(found)
    for folder in local_bin_dirs():
        candidate = folder / name
        try:
            if candidate.is_file() and os.access(candidate, os.X_OK):
                return candidate
        except OSError:
            continue
    return None


def find_any_binary(names: Sequence[str]) -> Path | None:
    for name in names:
        found = find_binary(name)
        if found is not None:
            return found
    return None


def bash_bin() -> str:
    return shutil.which("bash") or "/bin/bash"


def read_json_object(path: Path, label: str) -> dict[str, Any]:
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        raise CliError(f"No se pudo leer {label} ({path}): {exc.strerror or exc}") from exc
    try:
        data = json.loads(text)
    except ValueError as exc:
        raise CliError(f"{label} no contiene JSON válido ({path}): {exc}") from exc
    if not isinstance(data, dict):
        raise CliError(f"{label} debe ser un objeto JSON ({path}).")
    return data


def atomic_write_json(path: Path, payload: Any) -> None:
    """Escribe JSON con temporal en el mismo directorio y reemplazo atómico."""
    target = Path(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{target.name}.", suffix=".tmp", dir=str(target.parent)
    )
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        try:
            os.chmod(tmp_path, 0o644)
        except OSError:
            pass
        os.replace(tmp_path, target)
    except OSError as exc:
        raise CliError(f"No se pudo escribir {target}: {exc.strerror or exc}") from exc
    finally:
        try:
            tmp_path.unlink()
        except FileNotFoundError:
            pass
        except OSError:
            pass


def remove_flag(args: list[str], flag: str) -> tuple[list[str], bool]:
    found = False
    remaining: list[str] = []
    for arg in args:
        if arg == flag:
            found = True
        else:
            remaining.append(arg)
    return remaining, found


def parse_bool_flag(value: str, option: str) -> bool:
    text = value.strip().lower()
    if text in ("on", "true", "1", "si", "sí", "yes", "activar", "activado"):
        return True
    if text in ("off", "false", "0", "no", "desactivar", "desactivado"):
        return False
    raise CliError(f"Valor inválido para {option}: {value!r} (usa on u off).", 2)


# ---------------------------------------------------------------------------
# update.conf y detección de repositorio / shell
# ---------------------------------------------------------------------------


def read_update_conf(*, silent: bool = False) -> dict[str, Any] | None:
    path = update_conf_path()
    if not path.is_file():
        return None
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as exc:
        if silent:
            return None
        raise CliError(f"No se pudo leer update.conf ({path}): {exc.strerror or exc}") from exc
    stripped = text.strip()
    if not stripped:
        return {}
    if stripped.startswith("{"):
        try:
            data = json.loads(stripped)
        except ValueError as exc:
            if silent:
                return None
            raise CliError(f"update.conf no es JSON válido ({path}): {exc}") from exc
        if not isinstance(data, dict):
            if silent:
                return None
            raise CliError(f"update.conf debe contener un objeto JSON ({path}).")
        return data
    # Compatibilidad con un update.conf de estilo clave=valor.
    data: dict[str, Any] = {}
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or line.startswith(";"):
            continue
        if line.startswith("export "):
            line = line[len("export ") :].strip()
        if "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        if key:
            data[key] = value
    return data


def _expand_absolute(raw: str) -> Path:
    return Path(os.path.abspath(os.path.expanduser(raw.strip())))


def repo_from_env() -> Path | None:
    for variable in ("KABUTO_REPO", "CAPARAZON_REPO"):
        value = os.environ.get(variable, "").strip()
        if value:
            return _expand_absolute(value)
    return None


def repo_from_conf(conf: dict[str, Any] | None) -> Path | None:
    if not conf:
        return None
    value = conf.get("repo")
    if isinstance(value, str) and value.strip():
        return _expand_absolute(value)
    return None


def find_repo_in_cwd() -> Path | None:
    try:
        current = Path.cwd().resolve()
    except OSError:
        return None
    for candidate in (current, *current.parents):
        try:
            if (candidate / "install.sh").is_file() and (
                candidate / "shell.qml"
            ).is_file():
                return candidate
        except OSError:
            continue
    return None


def detect_repo() -> Path | None:
    """Detecta el repo: env, update.conf y, por último, cwd o sus padres."""
    from_env = repo_from_env()
    if from_env is not None:
        return from_env
    conf = read_update_conf(silent=True)
    from_conf = repo_from_conf(conf)
    if from_conf is not None:
        return from_conf
    return find_repo_in_cwd()


def repo_root_from_script() -> Path | None:
    """Repo desde el que se ejecuta integration/bin/kabuto-cli.py (si aplica)."""
    try:
        script = Path(__file__).resolve()
    except OSError:
        return None
    for parent in script.parents:
        try:
            if (parent / "shell.qml").is_file() and (
                parent / "integration" / "bin" / "kabuto-cli.py"
            ).is_file():
                return parent
        except OSError:
            continue
    return None


def shell_from_conf(conf: dict[str, Any] | None) -> Path | None:
    if not conf:
        return None
    value = conf.get("shell")
    if isinstance(value, str) and value.strip():
        candidate = _expand_absolute(value)
        try:
            if (candidate / "shell.qml").is_file():
                return candidate
        except OSError:
            return None
    return None


def resolve_repo_file(relative: str) -> Path | None:
    """Busca un archivo en el repo, la shell viva o el repo del propio CLI."""
    candidates: list[Path] = []
    repo = detect_repo()
    if repo is not None:
        candidates.append(repo / relative)
    shell = detect_shell()
    if shell is not None:
        candidates.append(shell / relative)
    conf_shell = shell_from_conf(read_update_conf(silent=True))
    if conf_shell is not None:
        candidates.append(conf_shell / relative)
    script_repo = repo_root_from_script()
    if script_repo is not None:
        candidates.append(script_repo / relative)
    seen: set[str] = set()
    for candidate in candidates:
        key = str(candidate)
        if key in seen:
            continue
        seen.add(key)
        try:
            if candidate.is_file():
                return candidate
        except OSError:
            continue
    return None


def resolve_script(name: str) -> Path | None:
    return resolve_repo_file(f"scripts/{name}")


def _shell_root_from_launcher(launcher: str) -> Path | None:
    if not launcher:
        return None
    path = Path(os.path.expanduser(launcher))
    if path.name != "caparazon-shell" and path.parent.name != "scripts":
        return None
    root = path.parent.parent
    try:
        if (root / "shell.qml").is_file():
            return root
    except OSError:
        return None
    return None


def _shell_from_exec_value(value: str) -> Path | None:
    raw = value.strip()
    if not raw:
        return None
    if raw.startswith("-"):
        raw = raw[1:].strip()
    try:
        tokens = shlex.split(raw)
    except ValueError:
        tokens = raw.split()
    for token in tokens:
        if token.endswith("/scripts/caparazon-shell"):
            root = _shell_root_from_launcher(token)
            if root is not None:
                return root
    for index, token in enumerate(tokens):
        if token == "-p" and index + 1 < len(tokens):
            candidate = Path(os.path.expanduser(tokens[index + 1]))
            try:
                if (candidate / "shell.qml").is_file():
                    return candidate
            except OSError:
                continue
    return None


def shell_from_unit_file() -> Path | None:
    unit = config_home() / "systemd" / "user" / SERVICE_NAME
    try:
        if not unit.is_file():
            return None
        text = unit.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("ExecStart="):
            found = _shell_from_exec_value(stripped[len("ExecStart=") :])
            if found is not None:
                return found
    return None


def shell_from_autostart() -> Path | None:
    autostart = config_home() / "autostart" / "caparazon.desktop"
    try:
        if not autostart.is_file():
            return None
        text = autostart.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("Exec="):
            found = _shell_from_exec_value(stripped[len("Exec=") :])
            if found is not None:
                return found
    return None


def shell_from_default_dir() -> Path | None:
    fallback = config_home() / "quickshell" / "caparazon"
    try:
        if (fallback / "shell.qml").is_file():
            return fallback
    except OSError:
        pass
    return None


def shell_from_wrapper() -> Path | None:
    wrapper = find_any_binary(("caparazon-shell-path", "kabuto-shell-path"))
    if wrapper is None:
        return None
    if not systemctl_enabled():
        # Con KABUTO_NO_SYSTEMCTL=1 no ejecutamos un wrapper real que pueda
        # consultar systemctl; sí aceptamos wrappers falsos/simples de pruebas.
        try:
            content = wrapper.read_text(encoding="utf-8", errors="replace")
        except OSError:
            return None
        if "systemctl" in content:
            return None
    try:
        result = subprocess.run(  # noqa: S603
            [str(wrapper)],
            capture_output=True,
            text=True,
            timeout=4,
            check=False,
            env=os.environ.copy(),
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    if result.returncode != 0:
        return None
    for line in reversed(result.stdout.splitlines()):
        text = line.strip()
        if not text:
            continue
        candidate = Path(os.path.expanduser(text))
        try:
            if (candidate / "shell.qml").is_file():
                return candidate
        except OSError:
            continue
    return None


def detect_shell() -> Path | None:
    """Ruta de la shell viva: unit, autostart, ruta XDG, wrapper y update.conf."""
    for detector in (
        shell_from_unit_file,
        shell_from_autostart,
        shell_from_default_dir,
        shell_from_wrapper,
    ):
        found = detector()
        if found is not None:
            return found
    return shell_from_conf(read_update_conf(silent=True))


def detect_version() -> str:
    candidates: list[Path] = []
    repo = detect_repo()
    if repo is not None:
        candidates.extend((repo / "version", repo / "VERSION"))
    shell = detect_shell()
    if shell is not None:
        candidates.extend((shell / "version", shell / "VERSION"))
    script_repo = repo_root_from_script()
    if script_repo is not None:
        candidates.extend((script_repo / "version", script_repo / "VERSION"))
    for candidate in candidates:
        try:
            if candidate.is_file():
                text = candidate.read_text(encoding="utf-8", errors="replace").strip()
                if text:
                    return text.splitlines()[0].strip()
        except OSError:
            continue
    return DEFAULT_VERSION


# ---------------------------------------------------------------------------
# systemd
# ---------------------------------------------------------------------------


def systemctl_enabled() -> bool:
    value = os.environ.get("KABUTO_NO_SYSTEMCTL", "").strip().lower()
    return value not in ("1", "true", "yes", "on", "si", "sí")


def systemctl_bin() -> Path | None:
    if not systemctl_enabled():
        return None
    return find_binary("systemctl")


def service_state() -> str:
    systemctl = systemctl_bin()
    if systemctl is None:
        return "unknown"
    try:
        result = subprocess.run(  # noqa: S603
            [str(systemctl), "--user", "is-active", SERVICE_NAME],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
            env=os.environ.copy(),
        )
    except (OSError, subprocess.TimeoutExpired):
        return "unknown"
    output = result.stdout.strip()
    if result.returncode == 0:
        return output or "active"
    return output or "inactive"


def service_is_active() -> bool:
    systemctl = systemctl_bin()
    if systemctl is None:
        return False
    try:
        result = subprocess.run(  # noqa: S603
            [str(systemctl), "--user", "is-active", "--quiet", SERVICE_NAME],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
            env=os.environ.copy(),
        )
    except (OSError, subprocess.TimeoutExpired):
        return False
    return result.returncode == 0


def run_systemctl_action(action: str) -> tuple[bool, str, int]:
    systemctl = systemctl_bin()
    if systemctl is None:
        return (
            False,
            "systemctl no está disponible o KABUTO_NO_SYSTEMCTL=1 está activo.",
            1,
        )
    try:
        result = subprocess.run(  # noqa: S603
            [str(systemctl), "--user", action, SERVICE_NAME],
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
            env=os.environ.copy(),
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return False, f"No se pudo ejecutar systemctl: {exc}", 1
    combined = "\n".join(
        part.strip() for part in (result.stdout, result.stderr) if part.strip()
    )
    if result.returncode == 0:
        return True, combined, 0
    return (
        False,
        combined or f"systemctl terminó con código {result.returncode}",
        result.returncode if result.returncode > 0 else 1,
    )


def note_shell_restart(no_restart: bool, *, hot_reload: bool = False) -> None:
    if no_restart:
        if hot_reload:
            print(
                "Aviso: no se reinició la shell (--no-restart); "
                "wallpaper.json se recarga en caliente si está activa."
            )
        else:
            print(
                "Aviso: no se reinició la shell (--no-restart); "
                "reiníciala para aplicar el cambio."
            )
        return
    if not service_is_active():
        if hot_reload:
            print(
                "La shell no está activa; wallpaper.json se recarga "
                "automáticamente cuando arranque."
            )
        else:
            print("La shell no está activa; el cambio se aplicará cuando arranque.")
        return
    ok, message, _code = run_systemctl_action("restart")
    if ok:
        if hot_reload:
            print(
                "La shell se reinició para aplicar el cambio; además "
                "wallpaper.json se recarga en caliente."
            )
        else:
            print(
                "Aviso: la shell se reinició para aplicar el cambio "
                "(ThemeStyle no recarga style.json en caliente)."
            )
        if message:
            print(message)
        return
    print(
        f"Aviso: no se pudo reiniciar {SERVICE_NAME}: {message}",
        file=sys.stderr,
    )


# ---------------------------------------------------------------------------
# Subcomandos informativos
# ---------------------------------------------------------------------------


def cmd_help(_args: list[str]) -> int:
    print(HELP_TEXT, end="")
    return 0


def cmd_version(_args: list[str]) -> int:
    print(f"Kabuto Shell {detect_version()}")
    return 0


def cmd_path(args: list[str]) -> int:
    if len(args) > 1:
        raise CliError("Uso: kabuto path [shell|config|cache|repo]", 2)
    target = args[0].strip().lower() if args else ""
    if target:
        if target == "shell":
            shell = detect_shell()
            if shell is None:
                raise CliError("No se detecta una shell de Kabuto instalada.", 1)
            print(shell)
            return 0
        if target == "config":
            print(config_dir())
            return 0
        if target == "cache":
            print(cache_dir())
            return 0
        if target == "repo":
            repo = detect_repo()
            if repo is None:
                raise CliError(
                    "No se detecta el repositorio (usa KABUTO_REPO o ejecuta "
                    "desde el repo o configura update.conf).",
                    1,
                )
            print(repo)
            return 0
        raise CliError(
            f"Ruta desconocida: {target}. Usa shell, config, cache o repo.", 2
        )

    shell = detect_shell()
    repo = detect_repo()
    print(f"shell   {shell if shell is not None else '(no detectado)'}")
    print(f"config  {config_dir()}")
    print(f"cache   {cache_dir()}")
    print(f"repo    {repo if repo is not None else '(no detectado)'}")
    return 0


def summarize_style() -> dict[str, Any] | None:
    path = style_path()
    try:
        if not path.is_file():
            return None
    except OSError:
        return None
    try:
        data = read_json_object(path, "style.json")
    except CliError as exc:
        return {"path": str(path), "error": exc.message}
    return {
        "path": str(path),
        "style": data.get("style", STYLE_DEFAULTS["style"]),
        "auto": bool(data.get("auto", STYLE_DEFAULTS["auto"])),
        "profile": data.get("profile", STYLE_DEFAULTS["profile"]),
        "paletteSource": data.get(
            "paletteSource", STYLE_DEFAULTS["paletteSource"]
        ),
    }


def summarize_dock() -> dict[str, Any] | None:
    path = config_dir() / "dock.json"
    try:
        if not path.is_file():
            return None
    except OSError:
        return None
    try:
        data = read_json_object(path, "dock.json")
    except CliError as exc:
        return {"path": str(path), "error": exc.message}
    pinned = data.get("pinned")
    return {
        "path": str(path),
        "dockPinned": data.get("dockPinned") is True,
        "dockScale": data.get("dockScale", 1.0),
        "dockRecolor": data.get("dockRecolor"),
        "pinned": len(pinned) if isinstance(pinned, list) else 0,
    }


def summarize_wallpaper() -> dict[str, Any] | None:
    path = wallpaper_path()
    try:
        if not path.is_file():
            return None
    except OSError:
        return None
    try:
        data = read_json_object(path, "wallpaper.json")
    except CliError as exc:
        return {"path": str(path), "error": exc.message}
    return {
        "path": str(path),
        "enabled": data.get("enabled") is True,
        "current": data.get("current", ""),
        "folders": data.get("folders", []),
        "scheme": data.get("scheme", DEFAULT_SCHEME),
        "colorsFromWallpaper": data.get("colorsFromWallpaper") is True,
        "transition": data.get("transition", DEFAULT_TRANSITION),
        "transitionMs": data.get("transitionMs", DEFAULT_TRANSITION_MS),
        "kenBurns": data.get("kenBurns") is True,
    }


def find_wm_command() -> list[str] | None:
    wm = find_any_binary(("caparazon-wm", "kabuto-wm"))
    if wm is not None:
        return [str(wm)]
    repo = detect_repo()
    if repo is not None:
        script = repo / "integration" / "bin" / "caparazon-wm.py"
        try:
            if script.is_file():
                return [sys.executable, str(script)]
        except OSError:
            pass
    return None


def detect_compositor() -> str:
    command = find_wm_command()
    if command is None:
        return "desconocido"
    try:
        result = subprocess.run(  # noqa: S603
            [*command, "detect"],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
            env=os.environ.copy(),
        )
    except (OSError, subprocess.TimeoutExpired):
        return "desconocido"
    if result.returncode != 0:
        return "desconocido"
    lines = [line.strip() for line in result.stdout.splitlines() if line.strip()]
    return lines[-1] if lines else "desconocido"


def build_status() -> dict[str, Any]:
    shell = detect_shell()
    repo = detect_repo()
    state = service_state()
    style = summarize_style()
    dock = summarize_dock()
    wallpaper = summarize_wallpaper()
    return {
        "service": {
            "name": SERVICE_NAME,
            "state": state,
            "active": state == "active",
        },
        "service_active": state == "active",
        "service_state": state,
        "shell": str(shell) if shell is not None else None,
        "version": detect_version(),
        "compositor": detect_compositor(),
        "config_dir": str(config_dir()),
        "repo": str(repo) if repo is not None else None,
        "style": style,
        "dock": dock,
        "wallpaper": wallpaper,
    }


def cmd_status(args: list[str]) -> int:
    json_output = False
    for arg in args:
        if arg == "--json":
            json_output = True
        elif arg in ("-h", "--help"):
            print("Uso: kabuto status [--json]")
            return 0
        else:
            raise CliError(f"Opción desconocida para status: {arg}", 2)
    data = build_status()
    if json_output:
        print(json.dumps(data, ensure_ascii=False, indent=2))
        return 0
    service = data["service"]
    state = service["state"] if isinstance(service, dict) else str(service)
    print(f"Servicio:   {state} ({SERVICE_NAME})")
    print(f"Shell:      {data['shell'] or '(no detectada)'}")
    print(f"Versión:    {data['version']}")
    print(f"Compositor: {data['compositor']}")
    style = data["style"]
    if isinstance(style, dict) and "error" not in style:
        print(
            "Estilo:     "
            f"style={style['style']} auto={str(style['auto']).lower()} "
            f"profile={style['profile']} paletteSource={style['paletteSource']}"
        )
    elif isinstance(style, dict):
        print(f"Estilo:     error ({style['error']})")
    else:
        print("Estilo:     sin style.json")
    dock = data["dock"]
    if isinstance(dock, dict) and "error" not in dock:
        print(
            "Dock:       "
            f"anclado={str(dock['dockPinned']).lower()} "
            f"escala={dock['dockScale']} apps_ancladas={dock['pinned']}"
        )
    elif isinstance(dock, dict):
        print(f"Dock:       error ({dock['error']})")
    else:
        print("Dock:       sin dock.json")
    wallpaper = data["wallpaper"]
    if isinstance(wallpaper, dict) and "error" not in wallpaper:
        print(
            "Fondo:      "
            f"enabled={str(wallpaper['enabled']).lower()} "
            f"current={wallpaper['current'] or '(ninguno)'} "
            f"scheme={wallpaper['scheme']} "
            f"transition={wallpaper['transition']} "
            f"({wallpaper['transitionMs']} ms)"
        )
    elif isinstance(wallpaper, dict):
        print(f"Fondo:      error ({wallpaper['error']})")
    else:
        print("Fondo:      sin wallpaper.json")
    return 0


def _doctor_check(
    checks: list[dict[str, str]], name: str, status: str, message: str
) -> None:
    checks.append({"name": name, "status": status, "message": message})


def cmd_doctor(args: list[str]) -> int:
    json_output = False
    for arg in args:
        if arg == "--json":
            json_output = True
        elif arg in ("-h", "--help"):
            print("Uso: kabuto doctor [--json]")
            return 0
        else:
            raise CliError(f"Opción desconocida para doctor: {arg}", 2)

    checks: list[dict[str, str]] = []
    binary_checks = (
        ("python3", "error", "Necesario para ejecutar la shell y sus scripts."),
        ("quickshell", "error", "Necesario para arrancar Kabuto Shell."),
        ("matugen", "warning", "Opcional: paletas dinámicas en Plasma."),
        ("ffmpeg", "warning", "Opcional: miniaturas y paletas de fondos."),
        ("playerctl", "warning", "Opcional: teclas multimedia en niri."),
        ("caparazon-wm", "error", "Necesario para el control del escritorio."),
        (
            "caparazon-shell-ipc",
            "warning",
            "Recomendado para abrir menús desde otros programas.",
        ),
    )
    for name, level, hint in binary_checks:
        found = find_binary(name)
        if found is None and name == "python3" and Path(sys.executable).is_file():
            found = Path(sys.executable)
        if found is None:
            _doctor_check(
                checks,
                f"binario:{name}",
                level,
                f"No se encontró {name} en el PATH ni en ~/.local/bin. {hint}",
            )
        else:
            _doctor_check(checks, f"binario:{name}", "ok", f"{name}: {found}")

    shell = detect_shell()
    if shell is None:
        _doctor_check(
            checks,
            "shell:instalada",
            "error",
            "No se encontró la shell instalada (ni unit, ni autostart ni "
            f"{config_home() / 'quickshell' / 'caparazon'}).",
        )
    else:
        _doctor_check(checks, "shell:instalada", "ok", f"Shell instalada: {shell}")
        required_paths = (
            ("shell.qml", shell / "shell.qml", "file"),
            ("modules/", shell / "modules", "dir"),
            ("theme/", shell / "theme", "dir"),
            ("components/", shell / "components", "dir"),
            ("assets/", shell / "assets", "dir"),
            ("scripts/caparazon-shell", shell / "scripts" / "caparazon-shell", "exec"),
        )
        for label, path, kind in required_paths:
            try:
                if kind == "dir":
                    ok = path.is_dir()
                elif kind == "exec":
                    ok = path.is_file() and os.access(path, os.X_OK)
                else:
                    ok = path.is_file()
            except OSError:
                ok = False
            if ok:
                _doctor_check(
                    checks, f"archivo:{label}", "ok", f"Presente: {path}"
                )
            else:
                suffix = " (falta o no es ejecutable)" if kind == "exec" else " (falta)"
                _doctor_check(
                    checks,
                    f"archivo:{label}",
                    "error",
                    f"Archivo instalado {label}{suffix}: {path}",
                )
        for optional_script in ("wallpaper.py",):
            path = shell / "scripts" / optional_script
            try:
                ok = path.is_file()
            except OSError:
                ok = False
            if not ok:
                _doctor_check(
                    checks,
                    f"archivo:scripts/{optional_script}",
                    "warning",
                    f"Falta {path}; reinstala con ./install.sh si lo necesitas.",
                )

    unit = config_home() / "systemd" / "user" / SERVICE_NAME
    try:
        has_unit = unit.is_file()
    except OSError:
        has_unit = False
    if not systemctl_enabled() or systemctl_bin() is None:
        _doctor_check(
            checks,
            "servicio:systemd",
            "warning",
            "systemd no disponible o desactivado; no se pudo comprobar el servicio.",
        )
    elif not has_unit:
        _doctor_check(
            checks,
            "servicio:systemd",
            "warning",
            f"No existe la unidad {unit}; la shell aún no está instalada como servicio.",
        )
    else:
        state = service_state()
        if state == "active":
            _doctor_check(
                checks,
                "servicio:systemd",
                "ok",
                f"{SERVICE_NAME} está activo.",
            )
        else:
            _doctor_check(
                checks,
                "servicio:systemd",
                "warning",
                f"{SERVICE_NAME} no está activo (estado: {state}).",
            )

    wm = find_binary("caparazon-wm") or find_binary("kabuto-wm")
    if wm is None:
        _doctor_check(
            checks,
            "tema:iconos",
            "warning",
            "No se pudo comprobar el tema de iconos: falta caparazon-wm.",
        )
    else:
        try:
            result = subprocess.run(  # noqa: S603
                [str(wm), "icon-theme"],
                capture_output=True,
                text=True,
                timeout=5,
                check=False,
                env=os.environ.copy(),
            )
        except (OSError, subprocess.TimeoutExpired) as exc:
            _doctor_check(
                checks,
                "tema:iconos",
                "warning",
                f"No se pudo comprobar el tema de iconos: {exc}",
            )
        else:
            if result.returncode == 0:
                detail = "Tema de iconos consultado"
                try:
                    payload = json.loads(result.stdout)
                    if isinstance(payload, dict) and payload.get("current"):
                        detail = f"Tema de iconos actual: {payload['current']}"
                except ValueError:
                    raw = result.stdout.strip()
                    if raw:
                        detail = f"Tema de iconos: {raw.splitlines()[0]}"
                _doctor_check(checks, "tema:iconos", "ok", detail)
            else:
                detail = result.stderr.strip() or f"código {result.returncode}"
                _doctor_check(
                    checks,
                    "tema:iconos",
                    "warning",
                    f"No se pudo consultar el tema de iconos: {detail}",
                )

    errors = [c["message"] for c in checks if c["status"] == "error"]
    warnings = [c["message"] for c in checks if c["status"] == "warning"]
    payload = {
        "ok": not errors,
        "errors": errors,
        "warnings": warnings,
        "checks": checks,
    }
    if json_output:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
    else:
        print("Doctor de Kabuto Shell")
        labels = {"ok": "OK", "warning": "AVISO", "error": "ERROR"}
        for check in checks:
            label = labels.get(check["status"], check["status"].upper())
            print(f"[{label}] {check['message']}")
        ok_count = sum(1 for c in checks if c["status"] == "ok")
        print(
            f"Resumen: {ok_count} correctos, {len(warnings)} avisos, "
            f"{len(errors)} errores."
        )
    return 1 if errors else 0


# ---------------------------------------------------------------------------
# Instalación, desinstalación y actualización
# ---------------------------------------------------------------------------


def require_install_script(repo: Path | None) -> Path:
    if repo is None:
        raise CliError(
            "No se encontró el repositorio de Kabuto Shell. Define KABUTO_REPO, "
            "configura update.conf o ejecuta desde el repositorio.",
            1,
        )
    try:
        if not repo.is_dir():
            raise CliError(f"El repositorio no existe: {repo}", 1)
        script = repo / "install.sh"
        if not script.is_file():
            raise CliError(f"No existe {script}; el repositorio no es válido.", 1)
    except OSError as exc:
        raise CliError(
            f"No se pudo comprobar el repositorio {repo}: {exc.strerror or exc}", 1
        ) from exc
    return script


def cmd_install(args: list[str]) -> int:
    repo = detect_repo()
    script = require_install_script(repo)
    try:
        result = subprocess.run(  # noqa: S603
            [bash_bin(), str(script), *args],
            check=False,
            env=os.environ.copy(),
        )
    except OSError as exc:
        raise CliError(f"No se pudo ejecutar install.sh: {exc}", 1) from exc
    return result.returncode


def cmd_uninstall(args: list[str]) -> int:
    assume_yes = False
    for arg in args:
        if arg in ("-y", "--yes"):
            assume_yes = True
        elif arg in ("-h", "--help"):
            print("Uso: kabuto uninstall [--yes|-y]")
            return 0
        else:
            raise CliError(f"Opción desconocida para uninstall: {arg}", 2)
    if not assume_yes:
        print("Esto desinstalará Kabuto Shell. Tu configuración de usuario no se borra.")
        try:
            reply = input("¿Continuar? [s/N] ")
        except EOFError:
            reply = ""
        if reply.strip().lower() not in ("s", "si", "sí", "y", "yes"):
            print("Desinstalación cancelada.")
            return 0
    repo = detect_repo()
    script = require_install_script(repo)
    try:
        result = subprocess.run(  # noqa: S603
            [bash_bin(), str(script), "desinstalar"],
            check=False,
            env=os.environ.copy(),
        )
    except OSError as exc:
        raise CliError(f"No se pudo ejecutar install.sh: {exc}", 1) from exc
    return result.returncode


def cmd_update(args: list[str]) -> int:
    for arg in args:
        if arg in ("-h", "--help"):
            print("Uso: kabuto update")
            return 0
        raise CliError(f"Opción desconocida para update: {arg}", 2)
    conf_path = update_conf_path()
    if not conf_path.is_file():
        raise CliError(
            f"No existe {conf_path}. Instala Kabuto Shell con ./install.sh "
            "o crea update.conf con las claves repo, branch y shell.",
            1,
        )
    conf = read_update_conf()
    repo = repo_from_conf(conf)
    if repo is None:
        raise CliError(
            f"update.conf no define «repo» ({conf_path}).", 2
        )
    try:
        if not repo.is_dir() or not (repo / ".git").exists():
            raise CliError(
                f"El repositorio configurado no existe o no es un repo git: {repo}",
                2,
            )
    except OSError as exc:
        raise CliError(
            f"No se pudo comprobar el repositorio {repo}: {exc.strerror or exc}", 2
        ) from exc
    branch_value = conf.get("branch", "main") if conf else "main"
    branch = str(branch_value).strip() if branch_value else "main"
    if not branch:
        branch = "main"

    git = find_binary("git")
    if git is None:
        raise CliError("No se encontró git en el PATH.", 1)
    try:
        status = subprocess.run(  # noqa: S603
            [
                str(git),
                "-C",
                str(repo),
                "status",
                "--porcelain",
                "--untracked-files=no",
            ],
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
            env=os.environ.copy(),
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise CliError(f"No se pudo consultar git status: {exc}", 1) from exc
    if status.returncode != 0:
        detail = status.stderr.strip() or f"código {status.returncode}"
        raise CliError(f"No se pudo consultar el estado del repo: {detail}", 1)
    if status.stdout.strip():
        raise CliError(
            "El repositorio tiene cambios locales sin commit; no se actualiza. "
            "Guárdalos o descártalos antes de ejecutar «kabuto update».",
            2,
        )

    print(f"Actualizando {repo} (rama {branch})...")
    try:
        pull = subprocess.run(  # noqa: S603
            [str(git), "-C", str(repo), "pull", "--ff-only", "origin", branch],
            check=False,
            env=os.environ.copy(),
        )
    except OSError as exc:
        raise CliError(f"No se pudo ejecutar git pull: {exc}", 1) from exc
    if pull.returncode != 0:
        raise CliError("git pull --ff-only falló; no se modificó la instalación.", 4)

    script = require_install_script(repo)
    print(f"Ejecutando {script}...")
    try:
        install_result = subprocess.run(  # noqa: S603
            [bash_bin(), str(script)],
            check=False,
            env=os.environ.copy(),
        )
    except OSError as exc:
        raise CliError(f"No se pudo ejecutar install.sh: {exc}", 1) from exc
    if install_result.returncode != 0:
        raise CliError(
            f"El instalador falló con código {install_result.returncode}.",
            install_result.returncode if install_result.returncode > 0 else 1,
        )

    if systemctl_bin() is None:
        print(
            "systemd no disponible; reinicia la shell manualmente si hace falta."
        )
    else:
        ok, message, _code = run_systemctl_action("restart")
        if ok:
            print(f"{SERVICE_NAME} reiniciado.")
            if message:
                print(message)
        else:
            print(
                f"Aviso: no se pudo reiniciar {SERVICE_NAME}: {message}",
                file=sys.stderr,
            )
    print("Actualización completada.")
    return 0


def cmd_service(action: str, args: list[str]) -> int:
    for arg in args:
        if arg in ("-h", "--help"):
            print(f"Uso: kabuto {action}")
            return 0
        raise CliError(f"Opción desconocida para {action}: {arg}", 2)
    mapped = {
        "restart": ("restart", "reiniciada"),
        "reload": ("restart", "recargada (reinicio)"),
        "start": ("start", "arrancada"),
        "stop": ("stop", "detenida"),
        "quit": ("stop", "detenida"),
    }[action]
    systemctl_action, label = mapped
    ok, message, code = run_systemctl_action(systemctl_action)
    if not ok:
        detail = f": {message}" if message else ""
        raise CliError(
            f"No se pudo ejecutar systemctl --user {systemctl_action} "
            f"{SERVICE_NAME}{detail}",
            code,
        )
    if message:
        print(message)
    print(f"Kabuto Shell {label}.")
    return 0


def _tail_log(log_file: Path, lines: int, follow: bool) -> int:
    if follow:
        tail = find_binary("tail")
        if tail is not None:
            try:
                return subprocess.run(  # noqa: S603
                    [str(tail), "-n", str(lines), "-f", str(log_file)],
                    check=False,
                    env=os.environ.copy(),
                ).returncode
            except OSError:
                pass
        print(
            "Aviso: seguimiento en vivo no disponible sin tail; "
            "mostrando el final del registro.",
            file=sys.stderr,
        )
    try:
        text = log_file.read_text(encoding="utf-8", errors="replace")
    except OSError as exc:
        raise CliError(
            f"No se pudo leer el registro {log_file}: {exc.strerror or exc}", 1
        ) from exc
    content = text.splitlines()
    selected = content[-lines:] if lines > 0 else content
    if selected:
        sys.stdout.write("\n".join(selected) + "\n")
    return 0


def cmd_logs(args: list[str]) -> int:
    lines = 100
    follow = False
    index = 0
    while index < len(args):
        arg = args[index]
        if arg in ("-h", "--help"):
            print("Uso: kabuto logs [--lines N] [--follow]")
            return 0
        if arg in ("--follow", "-f"):
            follow = True
            index += 1
            continue
        if arg.startswith("--lines="):
            raw = arg.split("=", 1)[1]
            index += 1
        elif arg in ("--lines", "-n"):
            if index + 1 >= len(args):
                raise CliError("Falta el número de líneas para --lines.", 2)
            raw = args[index + 1]
            index += 2
        else:
            raise CliError(f"Opción desconocida para logs: {arg}", 2)
        try:
            value = int(raw)
        except ValueError as exc:
            raise CliError(f"Número de líneas inválido: {raw!r}", 2) from exc
        if value <= 0:
            raise CliError("El número de líneas debe ser mayor que cero.", 2)
        lines = value

    journalctl = find_binary("journalctl")
    log_file = cache_dir() / "update.log"
    if journalctl is not None:
        command = [
            str(journalctl),
            "--user",
            "-u",
            SERVICE_NAME,
            "-n",
            str(lines),
            "--no-pager",
        ]
        if follow:
            command.append("-f")
        try:
            if follow:
                return subprocess.run(  # noqa: S603
                    command,
                    check=False,
                    env=os.environ.copy(),
                ).returncode
            result = subprocess.run(  # noqa: S603
                command,
                capture_output=True,
                text=True,
                timeout=15,
                check=False,
                env=os.environ.copy(),
            )
        except subprocess.TimeoutExpired:
            result = None
        except OSError:
            result = None
        if result is not None and result.returncode == 0:
            sys.stdout.write(result.stdout)
            if result.stderr:
                sys.stderr.write(result.stderr)
            return 0
        if log_file.is_file():
            detail = "journalctl falló" if result is not None else "journalctl no disponible"
            print(
                f"Aviso: {detail}; mostrando {log_file}.",
                file=sys.stderr,
            )
            return _tail_log(log_file, lines, follow)
        if result is not None:
            if result.stderr:
                sys.stderr.write(result.stderr)
            return result.returncode if result.returncode > 0 else 1
        raise CliError("No se pudo ejecutar journalctl ni leer el log de respaldo.", 1)

    if log_file.is_file():
        print(
            f"journalctl no disponible; mostrando {log_file}.",
            file=sys.stderr,
        )
        return _tail_log(log_file, lines, follow)
    raise CliError(
        "No se pudo leer el registro: journalctl no está disponible y "
        f"no existe {log_file}.",
        1,
    )


def cmd_repair(args: list[str]) -> int:
    candidates: list[Path] = []
    shell = detect_shell()
    if shell is not None:
        candidates.append(shell / "scripts" / "caparazon-repair")
    repo = detect_repo()
    if repo is not None:
        candidates.append(repo / "scripts" / "caparazon-repair")
    script = next((path for path in candidates if path.is_file()), None)
    if script is None:
        raise CliError(
            "No se encontró scripts/caparazon-repair ni en la shell instalada "
            "ni en el repositorio.",
            1,
        )
    try:
        result = subprocess.run(  # noqa: S603
            [bash_bin(), str(script), *args],
            check=False,
            env=os.environ.copy(),
        )
    except OSError as exc:
        raise CliError(f"No se pudo ejecutar caparazon-repair: {exc}", 1) from exc
    return result.returncode


# ---------------------------------------------------------------------------
# IPC, menús y compositor
# ---------------------------------------------------------------------------


def find_ipc_wrapper() -> Path | None:
    return find_any_binary(("caparazon-shell-ipc", "kabuto-shell-ipc"))


def run_command_inherit(command: Sequence[str], description: str) -> int:
    try:
        return subprocess.run(  # noqa: S603
            list(command),
            check=False,
            env=os.environ.copy(),
        ).returncode
    except FileNotFoundError as exc:
        raise CliError(f"No se encontró el ejecutable para {description}: {exc}", 1) from exc
    except OSError as exc:
        raise CliError(f"No se pudo ejecutar {description}: {exc}", 1) from exc


def run_ipc_command(ipc_args: Sequence[str]) -> int:
    wrapper = find_ipc_wrapper()
    if wrapper is not None:
        return run_command_inherit(
            [str(wrapper), *ipc_args], "caparazon-shell-ipc"
        )
    shell = detect_shell()
    if shell is None:
        raise CliError(
            "No se encontró caparazon-shell-ipc ni la shell de Kabuto. "
            "Instala Kabuto Shell o revisa tu configuración.",
            1,
        )
    quickshell = find_binary("quickshell")
    if quickshell is None:
        raise CliError(
            "No se encontró quickshell en el PATH y no hay caparazon-shell-ipc.",
            1,
        )
    command = [
        str(quickshell),
        "-p",
        str(shell),
        "ipc",
        "call",
        *ipc_args,
    ]
    return run_command_inherit(command, "quickshell ipc")


def _normalize_action(value: str | None, default: str) -> str:
    text = (value or default).strip().lower()
    aliases = {
        "alternar": "toggle",
        "abrir": "open",
        "cerrar": "close",
    }
    return aliases.get(text, text)


def cmd_menu(args: list[str]) -> int:
    if any(arg in ("-h", "--help") for arg in args):
        print("Uso: kabuto menu [toggle|open|close]")
        return 0
    if len(args) > 1:
        raise CliError("Uso: kabuto menu [toggle|open|close]", 2)
    action = _normalize_action(args[0] if args else None, "toggle")
    if action not in ("toggle", "open", "close"):
        raise CliError(
            f"Acción inválida para menu: {args[0]!r}. Usa toggle, open o close.",
            2,
        )
    return run_ipc_command(["menu", action])


def cmd_power(args: list[str]) -> int:
    if any(arg in ("-h", "--help") for arg in args):
        print("Uso: kabuto power [toggle|open|close]")
        return 0
    if len(args) > 1:
        raise CliError("Uso: kabuto power [toggle|open|close]", 2)
    action = _normalize_action(args[0] if args else None, "toggle")
    if action not in ("toggle", "open", "close"):
        raise CliError(
            f"Acción inválida para power: {args[0]!r}. Usa toggle, open o close.",
            2,
        )
    return run_ipc_command(["power", action])


def cmd_panel(args: list[str]) -> int:
    if any(arg in ("-h", "--help") for arg in args):
        print(
            "Uso: kabuto panel [categoría|open [categoría]|toggle|close]\n"
            f"Categorías: {', '.join(PANEL_CATEGORIES)}"
        )
        return 0
    if len(args) > 2:
        raise CliError("Uso: kabuto panel [categoría|open [categoría]|toggle|close]", 2)
    if not args:
        return run_ipc_command(["menu2", "open", DEFAULT_PANEL_CATEGORY])
    first = args[0].strip().lower()
    if first in ("toggle", "alternar"):
        if len(args) != 1:
            raise CliError("Uso: kabuto panel toggle", 2)
        return run_ipc_command(["menu2", "toggle"])
    if first in ("close", "cerrar"):
        if len(args) != 1:
            raise CliError("Uso: kabuto panel close", 2)
        return run_ipc_command(["menu2", "close"])
    if first in ("open", "abrir"):
        if len(args) == 2:
            category = args[1].strip().lower()
        else:
            category = DEFAULT_PANEL_CATEGORY
    else:
        if len(args) == 2:
            raise CliError("Uso: kabuto panel [categoría|open [categoría]|toggle|close]", 2)
        category = first
    if category not in PANEL_CATEGORIES:
        raise CliError(
            f"Categoría inválida para panel: {category!r}. "
            f"Válidas: {', '.join(PANEL_CATEGORIES)}",
            2,
        )
    return run_ipc_command(["menu2", "open", category])


def cmd_ipc(args: list[str]) -> int:
    if any(arg in ("-h", "--help") for arg in args):
        print("Uso: kabuto ipc <args...>   (se pasan a caparazon-shell-ipc)")
        return 0
    wrapper = find_ipc_wrapper()
    if wrapper is None:
        raise CliError(
            "No se encontró caparazon-shell-ipc en el PATH ni en ~/.local/bin.",
            1,
        )
    return run_command_inherit(
        [str(wrapper), *args], "caparazon-shell-ipc"
    )


def cmd_wm(args: list[str]) -> int:
    if any(arg in ("-h", "--help") for arg in args):
        print("Uso: kabuto wm <args...>   (se pasan a caparazon-wm)")
        return 0
    command = find_wm_command()
    if command is None:
        raise CliError(
            "No se encontró caparazon-wm en el PATH ni en ~/.local/bin.",
            1,
        )
    return run_command_inherit([*command, *args], "caparazon-wm")


# ---------------------------------------------------------------------------
# Estilo de la shell
# ---------------------------------------------------------------------------


def available_profiles() -> list[tuple[str, str, str]]:
    text: str | None = None
    candidate = resolve_repo_file("theme/StyleProfiles.js")
    if candidate is not None:
        try:
            text = candidate.read_text(encoding="utf-8", errors="replace")
        except OSError:
            text = None
    if text is None:
        return [(profile_id, profile_id, "") for profile_id in FALLBACK_PROFILE_IDS]

    ids: list[str] = []
    ids_match = re.search(r"PROFILE_IDS\s*=\s*\[(.*?)\]", text, re.DOTALL)
    if ids_match:
        ids = re.findall(r'"([^"]+)"', ids_match.group(1))

    info: dict[str, tuple[str, str]] = {}
    for match in re.finditer(
        r'\{\s*id:\s*"([^"]+)",\s*name:\s*"([^"]*)"', text
    ):
        profile_id = match.group(1)
        name = match.group(2).replace('\\"', '"')
        tail = text[match.end() : match.end() + 1800]
        description_match = re.search(
            r'description:\s*"((?:\\.|[^"\\])*)"', tail
        )
        description = ""
        if description_match:
            description = description_match.group(1).replace('\\"', '"')
        info[profile_id] = (name, description)

    if not ids:
        ids = list(info.keys()) if info else list(FALLBACK_PROFILE_IDS)
    result: list[tuple[str, str, str]] = []
    for profile_id in ids:
        name, description = info.get(profile_id, (profile_id, ""))
        result.append((profile_id, name, description))
    return result


def validate_profile_id(value: str) -> str:
    normalized = value.strip().lower()
    valid_ids = {profile_id for profile_id, _name, _desc in available_profiles()}
    if normalized not in valid_ids:
        raise CliError(
            f"Perfil visual inválido: {value!r}. "
            f"Disponibles: {', '.join(sorted(valid_ids))}",
            2,
        )
    return normalized


def cmd_style(args: list[str]) -> int:
    args, no_restart = remove_flag(args, "--no-restart")
    if not args or args[0] in ("show", "mostrar"):
        rest = args[1:]
        json_output = False
        for arg in rest:
            if arg == "--json":
                json_output = True
            elif arg in ("-h", "--help"):
                print("Uso: kabuto style show [--json]")
                return 0
            else:
                raise CliError(f"Opción desconocida para style show: {arg}", 2)
        path = style_path()
        exists = path.is_file()
        if exists:
            data = read_json_object(path, "style.json")
        else:
            data = dict(STYLE_DEFAULTS)
        summary = {
            "style": data.get("style", STYLE_DEFAULTS["style"]),
            "auto": bool(data.get("auto", STYLE_DEFAULTS["auto"])),
            "profile": data.get("profile", STYLE_DEFAULTS["profile"]),
            "paletteSource": data.get(
                "paletteSource", STYLE_DEFAULTS["paletteSource"]
            ),
        }
        if json_output:
            print(
                json.dumps(
                    {"path": str(path), "exists": exists, **summary},
                    ensure_ascii=False,
                    indent=2,
                )
            )
            return 0
        print(f"Estilo de Kabuto Shell ({path})")
        if not exists:
            print("  (no existe style.json; valores por defecto)")
        print(f"  style:         {summary['style']}")
        print(f"  auto:          {str(summary['auto']).lower()}")
        print(f"  profile:       {summary['profile']}")
        print(f"  paletteSource: {summary['paletteSource']}")
        return 0

    if args[0] == "list":
        rest = args[1:]
        json_output = False
        for arg in rest:
            if arg == "--json":
                json_output = True
            elif arg in ("-h", "--help"):
                print("Uso: kabuto style list [--json]")
                return 0
            else:
                raise CliError(f"Opción desconocida para style list: {arg}", 2)
        profiles = available_profiles()
        if json_output:
            print(
                json.dumps(
                    {
                        "styles": list(STYLES),
                        "profiles": [
                            {
                                "id": profile_id,
                                "name": name,
                                "description": description,
                            }
                            for profile_id, name, description in profiles
                        ],
                    },
                    ensure_ascii=False,
                    indent=2,
                )
            )
            return 0
        print("Estilos de color:")
        for style in STYLES:
            print(f"  - {style}")
        print("Perfiles visuales:")
        for profile_id, name, description in profiles:
            line = f"  - {profile_id}"
            if name and name != profile_id:
                line += f" ({name})"
            if description:
                line += f": {description}"
            print(line)
        return 0

    command = args[0].strip().lower()
    rest = args[1:]
    if command in ("palette", "set"):
        if len(rest) != 1:
            raise CliError("Uso: kabuto style palette <material|oled|perla|ghost|mamba-negra>", 2)
        value = rest[0].strip().lower()
        if value not in STYLES:
            raise CliError(
                f"Estilo de color inválido: {rest[0]!r}. "
                f"Disponibles: {', '.join(STYLES)}",
                2,
            )
        data, path = _style_for_update()
        data["style"] = value
        atomic_write_json(path, data)
        print(f"Estilo de color actualizado: {value} ({path})")
        note_shell_restart(no_restart)
        return 0

    if command == "profile":
        if len(rest) != 1:
            raise CliError("Uso: kabuto style profile <id>", 2)
        value = validate_profile_id(rest[0])
        data, path = _style_for_update()
        data["profile"] = value
        atomic_write_json(path, data)
        print(f"Perfil visual actualizado: {value} ({path})")
        note_shell_restart(no_restart)
        return 0

    if command == "source":
        if len(rest) != 1:
            raise CliError("Uso: kabuto style source accent|wallpaper", 2)
        value = rest[0].strip().lower()
        if value not in PALETTE_SOURCES:
            raise CliError(
                f"Fuente de paleta inválida: {rest[0]!r}. Usa accent o wallpaper.",
                2,
            )
        data, path = _style_for_update()
        data["paletteSource"] = value
        atomic_write_json(path, data)
        print(f"Fuente de paleta actualizada: {value} ({path})")
        note_shell_restart(no_restart)
        return 0

    if command == "auto":
        if len(rest) != 1:
            raise CliError("Uso: kabuto style auto on|off", 2)
        value = parse_bool_flag(rest[0], "style auto")
        data, path = _style_for_update()
        data["auto"] = value
        atomic_write_json(path, data)
        print(f"Estilo automático: {'on' if value else 'off'} ({path})")
        note_shell_restart(no_restart)
        return 0

    raise CliError(
        f"Subcomando desconocido para style: {args[0]!r}. "
        "Usa show, list, palette, profile, source o auto.",
        2,
    )


def _style_for_update() -> tuple[dict[str, Any], Path]:
    path = style_path()
    try:
        exists = path.exists()
    except OSError as exc:
        raise CliError(
            f"No se pudo comprobar {path}: {exc.strerror or exc}", 1
        ) from exc
    if exists:
        if not path.is_file():
            raise CliError(f"style.json no es un archivo: {path}", 1)
        data = read_json_object(path, "style.json")
    else:
        data = dict(STYLE_DEFAULTS)
    return data, path


# ---------------------------------------------------------------------------
# Utilidades para scripts auxiliares
# ---------------------------------------------------------------------------


def _translate_json_error(prefix: str, stdout: str, stderr: str, code: int) -> CliError:
    message = ""
    for stream in (stderr, stdout):
        text = stream.strip()
        if not text:
            continue
        try:
            payload = json.loads(text)
            if isinstance(payload, dict) and isinstance(payload.get("error"), str):
                message = payload["error"]
                break
        except ValueError:
            continue
        message = text
        break
    if not message:
        message = f"{prefix} falló con código {code}."
    return CliError(message, code if code > 0 else 1)


def _display_width(text: str) -> int:
    width = 0
    for char in text:
        if unicodedata.combining(char):
            continue
        width += 2 if unicodedata.east_asian_width(char) in ("W", "F") else 1
    return width


def _pad_display(text: str, width: int) -> str:
    return text + " " * max(0, width - _display_width(text))


# ---------------------------------------------------------------------------
# Fondos de pantalla
# ---------------------------------------------------------------------------


def run_wallpaper_script(args: Sequence[str], timeout: int = 40) -> tuple[int, str, str]:
    script = resolve_script("wallpaper.py")
    if script is None:
        raise CliError(
            "No se encontró scripts/wallpaper.py ni en el repositorio ni en la "
            "shell instalada.",
            1,
        )
    try:
        result = subprocess.run(  # noqa: S603
            [sys.executable, str(script), *args],
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
            env=os.environ.copy(),
        )
    except subprocess.TimeoutExpired as exc:
        raise CliError("wallpaper.py tardó demasiado en responder.", 1) from exc
    except OSError as exc:
        raise CliError(f"No se pudo ejecutar wallpaper.py: {exc}", 1) from exc
    return result.returncode, result.stdout, result.stderr


def execute_wallpaper_json(args: Sequence[str]) -> Any:
    code, stdout, stderr = run_wallpaper_script(args)
    if code != 0:
        raise _translate_json_error("wallpaper.py", stdout, stderr, code)
    try:
        return json.loads(stdout)
    except ValueError as exc:
        raise CliError(
            f"wallpaper.py devolvió una respuesta JSON no válida: {exc}", 1
        ) from exc


def _load_wallpaper_config_for_read() -> dict[str, Any] | None:
    path = wallpaper_path()
    try:
        if not path.is_file():
            return None
    except OSError:
        return None
    return read_json_object(path, "wallpaper.json")


def _wallpaper_status_text(data: dict[str, Any], path: Path) -> str:
    folders = data.get("folders")
    folders_text = (
        ", ".join(str(item) for item in folders)
        if isinstance(folders, list) and folders
        else "sin carpetas configuradas"
    )
    lines = [
        f"Configuración de fondos ({path})",
        f"  enabled:              {str(data.get('enabled') is True).lower()}",
        f"  current:              {data.get('current') or '(ninguno)'}",
        f"  folders:              {folders_text}",
        f"  scheme:               {data.get('scheme', DEFAULT_SCHEME)}",
        f"  colorsFromWallpaper:  {str(data.get('colorsFromWallpaper') is True).lower()}",
        f"  transition:           {data.get('transition', DEFAULT_TRANSITION)}",
        f"  transitionMs:         {data.get('transitionMs', DEFAULT_TRANSITION_MS)}",
        f"  kenBurns:             {str(data.get('kenBurns') is True).lower()}",
    ]
    return "\n".join(lines)


def _validate_wallpaper_file(raw_path: str) -> Path:
    path = _expand_absolute(raw_path)
    try:
        if not path.exists():
            raise CliError(f"El archivo de fondo no existe: {path}", 1)
        if not path.is_file():
            raise CliError(f"La ruta no es un archivo: {path}", 1)
    except OSError as exc:
        raise CliError(f"No se pudo leer el archivo {path}: {exc.strerror or exc}", 1) from exc
    suffix = path.suffix.lower()
    if suffix not in WALLPAPER_EXTENSIONS:
        supported = ", ".join(sorted(WALLPAPER_EXTENSIONS))
        raise CliError(
            f"Extensión no soportada para fondo: {suffix or '(sin extensión)'}. "
            f"Soportadas: {supported}",
            2,
        )
    return path


def _extract_wallpaper_palette(source: Path, scheme: str, *, quiet: bool = False) -> bool:
    script = resolve_script("wallpaper.py")
    if script is None:
        if not quiet:
            print(
                "Aviso: no se encontró scripts/wallpaper.py; "
                "no se precalentaron las paletas del fondo.",
                file=sys.stderr,
            )
        return False
    command = [
        sys.executable,
        str(script),
        "extract",
        str(source),
        "--cache",
        str(cache_dir()),
        "--scheme",
        scheme,
    ]
    try:
        result = subprocess.run(  # noqa: S603
            command,
            capture_output=True,
            text=True,
            timeout=20,
            check=False,
            env=os.environ.copy(),
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        if not quiet:
            print(
                f"Aviso: no se pudo precalentar la paleta del fondo: {exc}",
                file=sys.stderr,
            )
        return False
    if result.returncode != 0:
        if not quiet:
            message = result.stderr.strip() or f"código {result.returncode}"
            try:
                payload = json.loads(result.stderr)
                if isinstance(payload, dict) and isinstance(payload.get("error"), str):
                    message = payload["error"]
            except ValueError:
                pass
            print(
                f"Aviso: no se pudo precalentar la paleta del fondo: {message}",
                file=sys.stderr,
            )
        return False
    return True


def _cmd_wallpaper_list(args: list[str]) -> int:
    json_output = False
    for arg in args:
        if arg == "--json":
            json_output = True
        elif arg in ("-h", "--help"):
            print("Uso: kabuto wallpaper list [--json]")
            return 0
        else:
            raise CliError(f"Opción desconocida para wallpaper list: {arg}", 2)
    scan_args: list[str] = ["scan", "--cache", str(cache_dir())]
    existing = _load_wallpaper_config_for_read()
    folders: list[str] = []
    if existing is not None:
        raw_folders = existing.get("folders")
        if isinstance(raw_folders, list):
            for item in raw_folders:
                if isinstance(item, str) and item.strip():
                    folders.append(os.path.expanduser(item.strip()))
    if not folders:
        payload = {"ok": True, "wallpapers": [], "folders": []}
    else:
        for folder in folders:
            scan_args.extend(["--dir", folder])
        payload = execute_wallpaper_json(scan_args)
    if not isinstance(payload, dict):
        raise CliError("wallpaper.py scan devolvió una respuesta inesperada.", 1)
    wallpapers = payload.get("wallpapers", [])
    if not isinstance(wallpapers, list):
        wallpapers = []
    if json_output:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return 0
    if not wallpapers:
        scanned = payload.get("folders")
        if isinstance(scanned, list) and scanned:
            print("No se encontraron fondos en: " + ", ".join(str(f) for f in scanned))
        else:
            print("No se encontraron fondos en las carpetas configuradas.")
        return 0
    headers = ("NOMBRE", "RUTA")
    rows: list[tuple[str, str]] = []
    for item in wallpapers:
        if not isinstance(item, dict):
            continue
        rows.append((str(item.get("name", "")), str(item.get("path", ""))))
    widths = [
        max([_display_width(headers[0])] + [_display_width(row[0]) for row in rows]),
        max([_display_width(headers[1])] + [_display_width(row[1]) for row in rows]),
    ]
    print(_pad_display(headers[0], widths[0]) + "  " + headers[1])
    print("-" * widths[0] + "  " + "-" * widths[1])
    for name, path in rows:
        print(_pad_display(name, widths[0]) + "  " + path)
    return 0


def _cmd_wallpaper_set(args: list[str]) -> int:
    opts: dict[str, Any] = {
        "no_colors": False,
        "no_enable": False,
        "no_restart": False,
        "scheme": None,
        "transition": None,
        "transition_ms": None,
        "ken_burns": None,
    }
    positional: list[str] = []
    value_options = {
        "--scheme": "scheme",
        "--transition": "transition",
        "--transition-ms": "transition_ms",
        "--ken-burns": "ken_burns",
    }
    index = 0
    while index < len(args):
        arg = args[index]
        if arg in ("-h", "--help"):
            print(
                "Uso: kabuto wallpaper set <archivo> [--scheme <esquema>] "
                "[--transition fade|zoom|slide] [--transition-ms N] "
                "[--ken-burns on|off] [--no-colors] [--no-enable] [--no-restart]"
            )
            return 0
        if arg == "--no-colors":
            opts["no_colors"] = True
            index += 1
            continue
        if arg == "--no-enable":
            opts["no_enable"] = True
            index += 1
            continue
        if arg == "--no-restart":
            opts["no_restart"] = True
            index += 1
            continue
        if arg.startswith("--") and "=" in arg:
            key, value = arg.split("=", 1)
            if key not in value_options:
                raise CliError(f"Opción desconocida para wallpaper set: {key}", 2)
            opts[value_options[key]] = value
            index += 1
            continue
        if arg in value_options:
            if index + 1 >= len(args):
                raise CliError(f"Falta el valor para {arg}.", 2)
            opts[value_options[arg]] = args[index + 1]
            index += 2
            continue
        if arg.startswith("-"):
            raise CliError(f"Opción desconocida para wallpaper set: {arg}", 2)
        positional.append(arg)
        index += 1
    if len(positional) != 1:
        raise CliError(
            "Uso: kabuto wallpaper set <archivo> [opciones] (falta o sobra archivo).",
            2,
        )

    source = _validate_wallpaper_file(positional[0])
    scheme: str | None = None
    if opts["scheme"] is not None:
        scheme = str(opts["scheme"]).strip()
        if scheme not in VALID_SCHEMES:
            raise CliError(
                f"Esquema inválido: {opts['scheme']!r}. "
                f"Válidos: {', '.join(VALID_SCHEMES)}",
                2,
            )
    transition: str | None = None
    if opts["transition"] is not None:
        transition = str(opts["transition"]).strip().lower()
        if transition not in VALID_TRANSITIONS:
            raise CliError(
                f"Transición inválida: {opts['transition']!r}. "
                f"Usa {', '.join(VALID_TRANSITIONS)}.",
                2,
            )
    transition_ms: int | None = None
    if opts["transition_ms"] is not None:
        raw_ms = str(opts["transition_ms"]).strip()
        try:
            transition_ms = int(raw_ms)
        except ValueError as exc:
            raise CliError(
                f"Duración de transición inválida: {raw_ms!r} (usa un entero entre "
                f"{MIN_TRANSITION_MS} y {MAX_TRANSITION_MS}).",
                2,
            ) from exc
        if not (MIN_TRANSITION_MS <= transition_ms <= MAX_TRANSITION_MS):
            raise CliError(
                f"La duración de transición debe estar entre "
                f"{MIN_TRANSITION_MS} y {MAX_TRANSITION_MS} ms.",
                2,
            )
    ken_burns: bool | None = None
    if opts["ken_burns"] is not None:
        ken_burns = parse_bool_flag(str(opts["ken_burns"]), "--ken-burns")

    existing = _load_wallpaper_config_for_read()
    if existing is None:
        data: dict[str, Any] = {
            "enabled": False,
            "current": "",
            "folders": list(DEFAULT_WALLPAPER_FOLDERS),
            "scheme": DEFAULT_SCHEME,
            "colorsFromWallpaper": True,
            "transition": DEFAULT_TRANSITION,
            "transitionMs": DEFAULT_TRANSITION_MS,
            "kenBurns": False,
        }
    else:
        data = dict(existing)
        if not isinstance(data.get("folders"), list):
            data["folders"] = list(DEFAULT_WALLPAPER_FOLDERS)

    existing_scheme = data.get("scheme")
    if not isinstance(existing_scheme, str) or existing_scheme not in VALID_SCHEMES:
        existing_scheme = DEFAULT_SCHEME
    existing_transition = data.get("transition")
    if (
        not isinstance(existing_transition, str)
        or existing_transition not in VALID_TRANSITIONS
    ):
        existing_transition = DEFAULT_TRANSITION
    existing_ms = data.get("transitionMs")
    if not isinstance(existing_ms, int) or isinstance(existing_ms, bool):
        existing_ms = DEFAULT_TRANSITION_MS
    if not (MIN_TRANSITION_MS <= existing_ms <= MAX_TRANSITION_MS):
        existing_ms = DEFAULT_TRANSITION_MS

    data["enabled"] = False if opts["no_enable"] else True
    data["current"] = str(source)
    data["scheme"] = scheme if scheme is not None else existing_scheme
    data["colorsFromWallpaper"] = not opts["no_colors"]
    data["transition"] = transition if transition is not None else existing_transition
    data["transitionMs"] = transition_ms if transition_ms is not None else existing_ms
    if ken_burns is not None:
        data["kenBurns"] = ken_burns
    elif not isinstance(data.get("kenBurns"), bool):
        data["kenBurns"] = False

    path = wallpaper_path()
    atomic_write_json(path, data)
    print(f"Fondo actualizado: {source}")
    print(f"  scheme={data['scheme']} transition={data['transition']} "
          f"transitionMs={data['transitionMs']} "
          f"colorsFromWallpaper={str(data['colorsFromWallpaper']).lower()} "
          f"enabled={str(data['enabled']).lower()}")
    print(f"Guardado en {path}")

    if data["colorsFromWallpaper"]:
        if _extract_wallpaper_palette(source, str(data["scheme"])):
            print("Paletas del fondo extraídas en la caché.")
    print("La shell recarga wallpaper.json automáticamente.")
    note_shell_restart(bool(opts["no_restart"]), hot_reload=True)
    return 0


def _cmd_wallpaper_extract(args: list[str]) -> int:
    scheme = DEFAULT_SCHEME
    positional: list[str] = []
    index = 0
    while index < len(args):
        arg = args[index]
        if arg in ("-h", "--help"):
            print("Uso: kabuto wallpaper extract <archivo> [--scheme <esquema>]")
            return 0
        if arg == "--scheme":
            if index + 1 >= len(args):
                raise CliError("Falta el valor para --scheme.", 2)
            scheme = args[index + 1]
            index += 2
            continue
        if arg.startswith("--scheme="):
            scheme = arg.split("=", 1)[1]
            index += 1
            continue
        if arg.startswith("-"):
            raise CliError(f"Opción desconocida para wallpaper extract: {arg}", 2)
        positional.append(arg)
        index += 1
    if len(positional) != 1:
        raise CliError("Uso: kabuto wallpaper extract <archivo> [--scheme <esquema>]", 2)
    scheme = scheme.strip()
    if scheme not in VALID_SCHEMES:
        raise CliError(
            f"Esquema inválido: {scheme!r}. Válidos: {', '.join(VALID_SCHEMES)}", 2
        )
    source = _validate_wallpaper_file(positional[0])
    payload = execute_wallpaper_json(
        [
            "extract",
            str(source),
            "--cache",
            str(cache_dir()),
            "--scheme",
            scheme,
        ]
    )
    if isinstance(payload, dict):
        files = payload.get("files")
        count = len(files) if isinstance(files, list) else 0
        print(f"Paleta extraída para {source} (esquema {scheme}, {count} archivos).")
    else:
        print(f"Paleta extraída para {source} (esquema {scheme}).")
    return 0


def cmd_wallpaper(args: list[str]) -> int:
    if not args or args[0] in ("status", "estado"):
        rest = args[1:] if args else []
        json_output = False
        for arg in rest:
            if arg == "--json":
                json_output = True
            elif arg in ("-h", "--help"):
                print("Uso: kabuto wallpaper [status] [--json]")
                return 0
            else:
                raise CliError(f"Opción desconocida para wallpaper status: {arg}", 2)
        path = wallpaper_path()
        data = _load_wallpaper_config_for_read()
        if data is None:
            if json_output:
                print("null")
                return 0
            print(
                f"Aviso: no existe {path}. Todavía no se ha configurado un fondo."
            )
            return 0
        if json_output:
            print(json.dumps(data, ensure_ascii=False, indent=2))
            return 0
        print(_wallpaper_status_text(data, path))
        return 0

    if args[0] in ("-h", "--help"):
        print(
            "Uso: kabuto wallpaper [status|list|set|extract] ...\n"
            "  wallpaper list [--json]\n"
            "  wallpaper set <archivo> [opciones]\n"
            "  wallpaper extract <archivo> [--scheme <esquema>]"
        )
        return 0

    command = args[0].strip().lower()
    if command == "list":
        return _cmd_wallpaper_list(args[1:])
    if command == "set":
        return _cmd_wallpaper_set(args[1:])
    if command == "extract":
        return _cmd_wallpaper_extract(args[1:])
    raise CliError(
        f"Subcomando desconocido para wallpaper: {args[0]!r}. "
        "Usa status, list, set o extract.",
        2,
    )


# ---------------------------------------------------------------------------
# Comprobación de actualizaciones
# ---------------------------------------------------------------------------


def _readable_update_state(raw: str, repo: str, branch: str) -> str:
    line = raw.strip().splitlines()[-1].strip() if raw.strip() else ""
    if line == "uptodate":
        return "Kabuto Shell está al día. (uptodate)"
    if line == "offline":
        return (
            "No se pudo comprobar el remoto (sin red o sin acceso a origin). "
            "(offline)"
        )
    if line == "norepo":
        target = repo or "(sin configurar)"
        return f"No hay un repositorio git válido en {target}. (norepo)"
    available = re.match(r"^available\s+(\d+)\s+(clean|dirty)$", line)
    if available:
        count = available.group(1)
        state = available.group(2)
        if state == "clean":
            return (
                f"Hay {count} actualización(es) disponible(s) en la rama {branch}. "
                f"Ejecuta «kabuto update» para aplicarla(s). ({line})"
            )
        return (
            f"Hay {count} actualización(es) disponible(s), pero el repositorio "
            f"{repo or '(configurado)'} tiene cambios locales; no se aplicará "
            f"automáticamente. ({line})"
        )
    if line:
        return f"Estado de actualización: {line}"
    return "No se pudo determinar el estado de actualización."


def cmd_check_update(args: list[str]) -> int:
    for arg in args:
        if arg in ("-h", "--help"):
            print("Uso: kabuto check-update")
            return 0
        raise CliError(f"Opción desconocida para check-update: {arg}", 2)
    try:
        conf = read_update_conf()
    except CliError as exc:
        print(f"No se pudo leer update.conf: {exc.message}", file=sys.stderr)
        return 1
    repo = ""
    branch = "main"
    if conf:
        raw_repo = conf.get("repo")
        if isinstance(raw_repo, str):
            repo = raw_repo.strip()
        raw_branch = conf.get("branch")
        if isinstance(raw_branch, str) and raw_branch.strip():
            branch = raw_branch.strip()

    script = find_binary("caparazon-update-check.sh") or find_binary(
        "kabuto-update-check.sh"
    )
    if script is not None:
        try:
            result = subprocess.run(  # noqa: S603
                [str(script), repo, branch],
                capture_output=True,
                text=True,
                timeout=30,
                check=False,
                env=os.environ.copy(),
            )
        except subprocess.TimeoutExpired:
            print("No se pudo comprobar el remoto: el comprobador tardó demasiado.")
            return 0
        except OSError as exc:
            raise CliError(
                f"No se pudo ejecutar caparazon-update-check.sh: {exc}", 1
            ) from exc
        if result.returncode == 0:
            print(_readable_update_state(result.stdout, repo, branch))
            return 0
        detail = result.stderr.strip() or f"código {result.returncode}"
        print(f"No se pudo comprobar la actualización: {detail}", file=sys.stderr)
        return result.returncode if result.returncode > 0 else 1

    if conf is None:
        print(
            "No se encontró caparazon-update-check.sh ni update.conf; "
            "no se puede comprobar si hay actualizaciones. "
            "Instala Kabuto Shell con ./install.sh o ejecuta desde el repositorio."
        )
        return 0
    if not repo:
        print(
            "No hay repositorio configurado en update.conf y "
            "caparazon-update-check.sh no está instalado."
        )
        return 0
    repo_path = _expand_absolute(repo)
    try:
        exists = repo_path.is_dir()
    except OSError:
        exists = False
    if not exists:
        print(f"El repositorio configurado no existe: {repo_path}.")
        return 0
    print(
        "No se encontró caparazon-update-check.sh; no se pudo consultar el "
        f"remoto. Repositorio configurado: {repo_path} (rama {branch}). "
        "Puedes usar «kabuto update» o reinstalar con ./install.sh."
    )
    return 0


# ---------------------------------------------------------------------------
# Despacho principal
# ---------------------------------------------------------------------------


COMMANDS = {
    "help": cmd_help,
    "version": cmd_version,
    "path": cmd_path,
    "status": cmd_status,
    "doctor": cmd_doctor,
    "install": cmd_install,
    "uninstall": cmd_uninstall,
    "goodbye": cmd_uninstall,
    "update": cmd_update,
    "logs": cmd_logs,
    "repair": cmd_repair,
    "menu": cmd_menu,
    "panel": cmd_panel,
    "power": cmd_power,
    "ipc": cmd_ipc,
    "wm": cmd_wm,
    "style": cmd_style,
    "wallpaper": cmd_wallpaper,
    "check-update": cmd_check_update,
}


def dispatch(argv: Sequence[str]) -> int:
    args = list(argv)
    if not args:
        return cmd_help([])
    head = args[0]
    rest = args[1:]
    if head in ("-h", "--help"):
        return cmd_help([])
    if head in ("-v", "--version"):
        return cmd_version([])
    if head == "restart":
        return cmd_service("restart", rest)
    if head == "reload":
        return cmd_service("reload", rest)
    if head == "start":
        return cmd_service("start", rest)
    if head == "stop":
        return cmd_service("stop", rest)
    if head == "quit":
        return cmd_service("quit", rest)
    handler = COMMANDS.get(head)
    if handler is None:
        raise CliError(
            f"Comando desconocido: {head}. Ejecuta «kabuto help» para ver la ayuda.",
            2,
        )
    return handler(rest)


def main(argv: Sequence[str] | None = None) -> int:
    arguments = list(sys.argv[1:] if argv is None else argv)
    try:
        return dispatch(arguments)
    except CliError as exc:
        print(f"Error: {exc.message}", file=sys.stderr)
        return exc.code if exc.code else 1
    except KeyboardInterrupt:
        print("\nInterrumpido.", file=sys.stderr)
        return 130
    except BrokenPipeError:
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
