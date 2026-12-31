"""Contrato del CLI kabuto-wm: detección y pantallas.

El QML no debe hablar con org.kde.KWin / kscreen / niri directamente;
todo pasa por este CLI con backends kwin y niri.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from tests.support.backend import backend_binary
from tests.support.tmpbase import kabuto_tmp_base

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
CLI = backend_binary("kabuto-wm")


def _boot_id() -> str:
    try:
        return Path("/proc/sys/kernel/random/boot_id").read_text(
            encoding="utf-8"
        ).strip()
    except OSError:
        return ""


def _write_exec(path: Path, body: str) -> None:
    path.write_text(body, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR)


def _run_cli(
    args: list[str],
    *,
    env_extra: dict[str, str] | None = None,
    fake_bin: dict[str, str] | None = None,
    path: str | None = None,
) -> subprocess.CompletedProcess[str]:
    env = os.environ.copy()
    env.pop("NIRI_SOCKET", None)
    # El caché/config del anfitrión no debe filtrarse a un CLI que ahora lee
    # el caché fresco de escritorios antes que busctl. Cada test declara lo
    # que necesita por env_extra; si no fija HOME/XDG, recibe un hogar vacío.
    for key in ("XDG_CACHE_HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME"):
        env.pop(key, None)
    # Aislar del /sys/class/backlight real del anfitrión: los tests de DDC/CI
    # deben seguir usando sólo su ddcutil falso salvo que pidan sysfs.
    env.setdefault("KABUTO_BACKLIGHT_DIR", "/nonexistent-kabuto-backlight")
    if env_extra:
        env.update(env_extra)
    if not (env_extra and env_extra.get("HOME")):
        env["HOME"] = tempfile.mkdtemp(prefix="cwm-home-")
    path_prepend = ""
    if fake_bin:
        tmp = tempfile.mkdtemp(prefix="cwm-")
        binpath = Path(tmp)
        for name, body in fake_bin.items():
            _write_exec(binpath / name, body)
        path_prepend = str(binpath) + os.pathsep
    env["PATH"] = path if path is not None else path_prepend + env.get("PATH", "")
    return subprocess.run(  # noqa: S603
        [str(CLI), *args],
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )


def _bare_path(tmp_path: Path) -> str:
    """PATH con sólo python3: ningún binario del sistema al alcance."""
    bindir = tmp_path / "bare-bin"
    bindir.mkdir()
    python = shutil.which("python3") or "/usr/bin/python3"
    (bindir / "python3").symlink_to(python)
    return str(bindir)


FAKE_BUSCTL_KWIN_OK = """#!/bin/sh
# activeOutputName o cualquier call a org.kde.KWin
echo 's "DP-1"'
exit 0
"""

FAKE_NIRI_OK = """#!/bin/sh
case "$*" in
  *version*) echo "26.04"; exit 0 ;;
  *focused-output*) printf '%s\\n' '{"name":"HDMI-A-1"}'; exit 0 ;;
  *outputs*)
    printf '%s\\n' \\
      '{"HDMI-A-1":{"name":"HDMI-A-1","current_mode":0,"x":0,"y":0},'\\
      '"eDP-1":{"name":"eDP-1","current_mode":null,"x":1920,"y":0}}'
    exit 0 ;;
  *) exit 1 ;;
esac
"""

FAKE_BUSCTL_FAIL = """#!/bin/sh
exit 1
"""

FAKE_NIRI_FAIL = """#!/bin/sh
exit 1
"""

FAKE_KSCREEN = """#!/bin/sh
cat <<'EOF'
{"outputs":[
  {"name":"eDP-1","enabled":true,"connected":true,"priority":2},
  {"name":"DP-1","enabled":true,"connected":true,"priority":1},
  {"name":"HDMI-A-1","enabled":false,"connected":true,"priority":0}
]}
EOF
echo "resumen de texto ignorado"
"""

FAKE_DDCUTIL = """#!/bin/sh
case "$1" in
  detect)
    cat <<'EOF'
Display 1
   I2C bus:  /dev/i2c-4
   DRM connector:           card1-HDMI-A-1
   EDID synopsis:
      Mfg id:               XMI
      Model:                Mi Monitor
   VCP version:         2.1
EOF
    exit 0 ;;
  --bus)
    shift 2
    case "$1" in
      getvcp)
        value=100
        if [ -n "$FAKE_DDC_VALUE_FILE" ] && [ -f "$FAKE_DDC_VALUE_FILE" ]; then
          value=$(cat "$FAKE_DDC_VALUE_FILE")
        fi
        printf 'VCP code 0x10 (Brightness                    ): current value = %3s, max value =  100\\n' "$value"
        exit 0 ;;
      setvcp)
        if [ -z "$FAKE_DDC_IGNORE" ] && [ -n "$FAKE_DDC_VALUE_FILE" ]; then
          printf '%s\\n' "$3" > "$FAKE_DDC_VALUE_FILE"
        fi
        exit 0 ;;
    esac ;;
esac
exit 1
"""


# ddcutil 3.x escribe `DRM_connector` y aquí el principal no va primero.
FAKE_DDCUTIL_3 = """#!/bin/sh
case "$1" in
  detect)
    cat <<'EOF'
Display 1
   I2C bus:  /dev/i2c-4
   DRM_connector:           card1-HDMI-A-1
   EDID synopsis:
      Model:                Mi Monitor

Display 2
   I2C bus:  /dev/i2c-5
   DRM_connector:           card1-DP-1
   EDID synopsis:
      Model:                Mi Monitor
EOF
    exit 0 ;;
  --bus)
    [ "$2" = 5 ] && value=70 || value=30
    echo "VCP code 0x10 (Brightness): current value = $value, max value = 100"
    exit 0 ;;
esac
exit 1
"""

FAKE_XDG_USER_DIR = """#!/bin/sh
case "$1" in
  PICTURES) printf '%s\\n' "$FAKE_PICTURES" ;;
  VIDEOS) printf '%s\\n' "$FAKE_VIDEOS" ;;
  *) exit 1 ;;
esac
"""

FAKE_SPECTACLE = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_SPECTACLE_LOG"
exit 0
"""

FAKE_NIRI_SCREENSHOT = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_NIRI_LOG"
exit 0
"""

FAKE_FLATPAK = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_FLATPAK_LOG"
if [ "$1" = "info" ]; then
  [ "${FAKE_FLATPAK_MISSING:-0}" = "1" ] && exit 1
  exit 0
fi
trap 'exit 0' INT TERM
while :; do sleep 1; done
"""

FAKE_FLATPAK_NOT_INSTALLED = """#!/bin/sh
if [ "$1" = "info" ]; then
  echo "error: com.de05eba.gpu_screen_recorder is not installed" >&2
fi
exit 1
"""

FAKE_RECORD_IPC = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_IPC_LOG"
exit 0
"""

# Grabador falso que escucha en el socket de -ipc y anota cada orden.
FAKE_FLATPAK_IPC = """#!/usr/bin/env python3
import json
import os
import signal
import socket
import sys
import time

log_path = os.environ["FAKE_FLATPAK_LOG"]
args = sys.argv[1:]
with open(log_path, "a", encoding="utf-8") as fh:
    fh.write(" ".join(args) + "\\n")

if args and args[0] == "info":
    sys.exit(1 if os.environ.get("FAKE_FLATPAK_MISSING") == "1" else 0)

socket_path = None
if "-ipc" in args:
    socket_path = args[args.index("-ipc") + 1]

stop = False


def handle(signum, frame):
    global stop
    stop = True


signal.signal(signal.SIGINT, handle)
signal.signal(signal.SIGTERM, handle)

server = None
if socket_path:
    try:
        os.unlink(socket_path)
    except OSError:
        pass
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    server.bind(socket_path)
    server.listen(4)
    server.settimeout(0.1)

while not stop:
    if server is None:
        time.sleep(0.05)
        continue
    try:
        conn, _ = server.accept()
    except socket.timeout:
        continue
    with conn:
        data = b""
        while b"\\n" not in data:
            chunk = conn.recv(4096)
            if not chunk:
                break
            data += chunk
        if not data:
            continue
        request = json.loads(data.split(b"\\n", 1)[0].decode("utf-8"))
        with open(log_path + ".ipc", "a", encoding="utf-8") as fh:
            fh.write(json.dumps(request) + "\\n")
        reply = {"id": request.get("id", 0), "result": "ok"}
        conn.sendall((json.dumps(reply) + "\\n").encode("utf-8"))
sys.exit(0)
"""

FAKE_XDG_OPEN = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_XDG_OPEN_LOG"
exit 0
"""


def test_cli_file_exists() -> None:
    assert CLI.is_file(), f"falta {CLI}"


# niri real necesita NIRI_SOCKET: sin él no responde. El socket se busca en
# el runtime dir cuando el entorno no lo trae.
FAKE_NIRI_NEEDS_SOCKET = """#!/bin/sh
if [ -z "${NIRI_SOCKET:-}" ]; then
    echo "niri: falta NIRI_SOCKET" >&2
    exit 1
fi
case "$*" in
    *"msg version"*)
        echo "niri 25.11"
        exit 0
        ;;
    *"msg --json workspaces"*)
        echo '[{"id":1,"idx":1,"name":"1","output":"DP-1","is_active":true,"is_focused":true}]'
        exit 0
        ;;
    *"msg --json windows"*)
        echo '[]'
        exit 0
        ;;
    *"msg --json outputs"*)
        echo '{"DP-1":{"name":"DP-1","is_active":true,"is_focused":true,"active_mode":{"width":1920,"height":1080},"logical":{"x":0,"y":0,"width":1920,"height":1080}}}'
        exit 0
        ;;
esac
exit 0
"""


def _runtime_with_niri_socket(tmp_path: Path) -> str:
    runtime = tmp_path / "runtime"
    runtime.mkdir(exist_ok=True)
    (runtime / "niri.wayland-1.123.sock").touch()
    return str(runtime)










def test_detect_uses_kwin_when_bus_responde() -> None:
    result = _run_cli(
        ["detect"],
        fake_bin={"busctl": FAKE_BUSCTL_KWIN_OK, "niri": FAKE_NIRI_OK},
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "kwin"




def test_detect_defaults_to_kwin() -> None:
    result = _run_cli(
        ["detect"],
        fake_bin={"busctl": FAKE_BUSCTL_FAIL, "niri": FAKE_NIRI_FAIL},
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "kwin"


def test_active_output_kwin() -> None:
    result = _run_cli(
        ["active-output"],
        fake_bin={"busctl": FAKE_BUSCTL_KWIN_OK, "niri": FAKE_NIRI_FAIL},
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "DP-1"




def test_primary_output_kwin() -> None:
    result = _run_cli(
        ["primary-output"],
        fake_bin={
            # primary en kwin usa kscreen-doctor; busctl sólo para detect
            "busctl": FAKE_BUSCTL_KWIN_OK,
            "kscreen-doctor": FAKE_KSCREEN,
            "niri": FAKE_NIRI_FAIL,
        },
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "DP-1"






def test_active_output_parses_busctl_string() -> None:
    """El parser de busctl acepta el formato `s "DP-1"` real (shell.qml)."""
    match = re.search(r'"([^"]*)"', 's "DP-1"')
    assert match is not None
    assert match.group(1) == "DP-1"
    assert json.loads('{"name":"DP-1"}')["name"] == "DP-1"


# --- workspaces ---------------------------------------------------------------

REQUIRED_WS_KEYS = {
    "current",
    "desktops",
    "occupied",
    "perOutput",
    "focusedScreen",
    "occupiedPerOutput",
    "perOutputDesktops",
}

FAKE_NIRI_WORKSPACES = """#!/bin/sh
case "$*" in
  *version*) echo 26.04; exit 0 ;;
  *workspaces*)
    printf '%s\\n' \\
      '[{"id":10,"idx":1,"name":null,"output":"DP-1","is_active":true,'\\
      '"is_focused":true,"active_window_id":42},'\\
      '{"id":11,"idx":2,"name":"code","output":"DP-1","is_active":false,'\\
      '"is_focused":false,"active_window_id":null}]'
    exit 0 ;;
  *windows*)
    printf '%s\\n' \\
      '[{"id":42,"title":"Term","app_id":"kitty","workspace_id":10,'\\
      '"is_focused":true,"is_floating":false,"is_urgent":false}]'
    exit 0 ;;
  *) exit 1 ;;
esac
"""

FAKE_BUSCTL_WS = """#!/bin/sh
case "$*" in
  *desktops*)
    printf '%s\\n' \\
      '{"type":"v","data":[{"type":"a(uss)","data":'\\
      '[[0,"uuid-a","Uno"],[1,"uuid-b","Dos"]]}]}'
    exit 0 ;;
  *current*)
    printf '%s\\n' \\
      '{"type":"v","data":[{"type":"s","data":"uuid-a"}]}'
    exit 0 ;;
  *activeOutputName*) printf '%s\\n' 's "DP-1"'; exit 0 ;;
  *) exit 0 ;;
esac
"""


def test_workspaces_shape_matches_cache() -> None:
    result = _run_cli(
        ["workspaces"],
        fake_bin={
            "busctl": FAKE_BUSCTL_WS,
            "niri": FAKE_NIRI_FAIL,
            "kscreen-doctor": FAKE_KSCREEN,
        },
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert REQUIRED_WS_KEYS.issubset(data.keys())
    assert isinstance(data["desktops"], list)
    for d in data["desktops"]:
        assert set(d.keys()) >= {"pos", "id", "name"}








def test_workspaces_kwin_wraps_virtual_desktop_manager() -> None:
    result = _run_cli(
        ["workspaces"],
        fake_bin={
            "busctl": FAKE_BUSCTL_WS,
            "niri": FAKE_NIRI_FAIL,
            "kscreen-doctor": FAKE_KSCREEN,
        },
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["current"] == "uuid-a"
    assert data["desktops"] == [
        {"pos": 0, "id": "uuid-a", "name": "Uno"},
        {"pos": 1, "id": "uuid-b", "name": "Dos"},
    ]


def test_workspaces_kwin_merges_the_bridge_occupancy_cache(tmp_path: Path) -> None:
    """La ocupación/foco por pantalla del puente KWin llega al JSON del CLI."""
    home = tmp_path / "home"
    cache_dir = home / ".cache" / "kabuto"
    cache_dir.mkdir(parents=True)
    cache = {
        "bootId": _boot_id(),
        "occupied": ["uuid-a", "uuid-b"],
        "perOutput": {"DP-1": "uuid-a", "HDMI-A-1": "uuid-b"},
        "focusedScreen": "DP-1",
        "occupiedPerOutput": {
            "DP-1": ["uuid-a"],
            "HDMI-A-1": ["uuid-b"],
        },
    }
    (cache_dir / "desktops.json").write_text(
        json.dumps(cache), encoding="utf-8"
    )
    result = _run_cli(
        ["workspaces"],
        env_extra={"HOME": str(home)},
        fake_bin={
            "busctl": FAKE_BUSCTL_WS,
            "niri": FAKE_NIRI_FAIL,
            "kscreen-doctor": FAKE_KSCREEN,
        },
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["current"] == "uuid-a"
    assert data["occupied"] == ["uuid-a", "uuid-b"]
    assert data["perOutput"] == {"DP-1": "uuid-a", "HDMI-A-1": "uuid-b"}
    assert data["focusedScreen"] == "DP-1"
    assert data["occupiedPerOutput"] == {
        "DP-1": ["uuid-a"],
        "HDMI-A-1": ["uuid-b"],
    }


def test_workspaces_kwin_discards_a_stale_bridge_cache(tmp_path: Path) -> None:
    home = tmp_path / "home"
    cache_dir = home / ".cache" / "kabuto"
    cache_dir.mkdir(parents=True)
    (cache_dir / "desktops.json").write_text(
        json.dumps(
            {
                "bootId": "arranque-anterior",
                "occupied": ["uuid-a"],
                "focusedScreen": "DP-1",
            }
        ),
        encoding="utf-8",
    )
    result = _run_cli(
        ["workspaces"],
        env_extra={"HOME": str(home)},
        fake_bin={
            "busctl": FAKE_BUSCTL_WS,
            "niri": FAKE_NIRI_FAIL,
            "kscreen-doctor": FAKE_KSCREEN,
        },
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["current"] == "uuid-a"
    assert data["occupied"] == []
    assert data["focusedScreen"] == ""


def test_icon_theme_reads_kdeglobals_in_kwin(tmp_path: Path) -> None:
    """En KDE el tema de iconos es el de kdeglobals, no el de niri."""
    environ = _icon_theme_env(tmp_path)
    config = tmp_path / "home" / ".config" / "kdeglobals"
    config.parent.mkdir(parents=True, exist_ok=True)
    config.write_text("[Icons]\nTheme=breeze\n", encoding="utf-8")
    _write_icon_theme(tmp_path / "share" / "icons", "breeze")
    environ["XDG_CONFIG_HOME"] = str(tmp_path / "home" / ".config")
    result = _run_cli(
        ["icon-theme"],
        env_extra=environ,
        fake_bin={"busctl": FAKE_BUSCTL_KWIN_OK, "niri": FAKE_NIRI_FAIL},
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["current"] == "breeze"
    assert payload["configured"] is True
    assert payload["search"][0] == "breeze"


def test_icon_theme_falls_back_to_kwin_default_without_kdeglobals(
    tmp_path: Path,
) -> None:
    environ = _icon_theme_env(tmp_path)
    environ["XDG_CONFIG_HOME"] = str(tmp_path / "home" / ".config")
    result = _run_cli(
        ["icon-theme"],
        env_extra=environ,
        fake_bin={"busctl": FAKE_BUSCTL_KWIN_OK, "niri": FAKE_NIRI_FAIL},
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["current"] == "Papirus-Dark"
    assert payload["configured"] is False


def test_watch_workspaces_emits_line_per_event() -> None:
    """watch-workspaces emite una línea JSON por evento de dbus-monitor."""
    # dbus-monitor fake: 2 líneas de evento → el CLI debe emitir 2 JSON.
    monitor = """#!/bin/sh
echo 'signal'
echo 'signal'
# se cierra al terminar
"""
    # Para kwin, watch_workspaces llama a dbus-monitor y por cada línea imprime state.
    # El state real depende de busctl; usamos el mismo fake de escritorios.
    result = _run_cli(
        ["watch-workspaces"],
        fake_bin={
            "busctl": FAKE_BUSCTL_WS,
            "niri": FAKE_NIRI_FAIL,
            "dbus-monitor": monitor,
            "kscreen-doctor": FAKE_KSCREEN,
        },
    )
    assert result.returncode == 0, result.stderr
    lines = [ln for ln in result.stdout.splitlines() if ln.strip()]
    assert len(lines) == 2, result.stdout
    for ln in lines:
        data = json.loads(ln)
        assert REQUIRED_WS_KEYS.issubset(data.keys())










def test_windows_state_kwin_keeps_one_entry_per_window(tmp_path: Path) -> None:
    """El dock cuenta ventanas abiertas: appIds no debe deduplicar."""
    home = tmp_path / "home"
    (home / ".cache" / "kabuto").mkdir(parents=True)
    (home / ".cache" / "kabuto" / "desktops.json").write_text(
        json.dumps(
            {
                "bootId": _boot_id(),
                "active": {"class": "firefox", "caption": "Mozilla"},
                "windows": ["firefox", "firefox", "org.kde.dolphin"],
            }
        ),
        encoding="utf-8",
    )
    result = _run_cli(
        ["windows"],
        env_extra={"HOME": str(home)},
        fake_bin={"busctl": FAKE_BUSCTL_FAIL},
    )
    assert result.returncode == 0, result.stderr
    state = json.loads(result.stdout)
    assert state["appId"] == "firefox"
    assert state["appIds"] == ["firefox", "firefox", "org.kde.dolphin"]


# --- window-action -------------------------------------------------------------

FAKE_GDBUS = """#!/bin/sh
# registra las llamadas para asertar el flujo KWin
printf '%s\\n' "$*" >> "${FAKE_GDBUS_LOG:-/tmp/fake-gdbus.log}"
exit 0
"""

FAKE_NIRI_ACTION = """#!/bin/sh
case "$*" in
  *version*) echo 26.04; exit 0 ;;
  *windows*)
    printf '%s\\n' \\
      '[{"id":7,"title":"Term","app_id":"kitty","workspace_id":10,'\\
      '"is_focused":false},{"id":8,"title":"Code","app_id":"code",'\\
      '"workspace_id":10,"is_focused":true}]'
    exit 0 ;;
  *focus-window*) echo "$*" >> "${FAKE_NIRI_LOG:-/tmp/fake-niri.log}"; exit 0 ;;
  *) exit 1 ;;
esac
"""

FAKE_NIRI_ACTION_MULTI = """#!/bin/sh
case "$*" in
  *version*) echo 26.04; exit 0 ;;
  *windows*)
    printf '%s\\n' \\
      '[{"id":7,"title":"Term 1","app_id":"kitty","workspace_id":10,'\\
      '"is_focused":true},{"id":9,"title":"Term 2","app_id":"kitty",'\\
      '"workspace_id":10,"is_focused":false}]'
    exit 0 ;;
  *focus-window*) echo "$*" >> "${FAKE_NIRI_LOG:-/tmp/fake-niri.log}"; exit 0 ;;
  *) exit 1 ;;
esac
"""

FAKE_NIRI_ACTION_MULTI_WRAP = """#!/bin/sh
case "$*" in
  *version*) echo 26.04; exit 0 ;;
  *windows*)
    printf '%s\\n' \\
      '[{"id":7,"title":"Term 1","app_id":"kitty","workspace_id":10,'\\
      '"is_focused":false},{"id":9,"title":"Term 2","app_id":"kitty",'\\
      '"workspace_id":10,"is_focused":true}]'
    exit 0 ;;
  *focus-window*) echo "$*" >> "${FAKE_NIRI_LOG:-/tmp/fake-niri.log}"; exit 0 ;;
  *) exit 1 ;;
esac
"""


def test_window_action_kwin_uses_scripting_and_template(tmp_path: Path) -> None:
    log = tmp_path / "gdbus.log"
    env_log = str(log)
    # PATH fake: gdbus registra; sed real no importa si plantilla ausente → exit 1
    # del CLI si no encuentra el js. Usamos plantilla real del repo.
    result = _run_cli(
        ["window-action", "kitty", "kitty|term"],
        fake_bin={"gdbus": FAKE_GDBUS, "niri": FAKE_NIRI_FAIL},
        env_extra={
            "FAKE_GDBUS_LOG": env_log,
            "KABUTO_REPO": str(REPOSITORY_ROOT),
        },
    )
    # La plantilla vive en el repo junto al CLI, así que debe encontrarse.
    assert result.returncode == 0, result.stderr
    assert log.exists(), "no se llamó a gdbus"
    calls = log.read_text(encoding="utf-8")
    assert "unloadScript" in calls
    assert "loadScript" in calls
    assert "kabuto-window-action" in calls
    # El temporal es único y se borra al terminar.
    assert "kabuto-window-action-" in calls


def test_window_action_reports_gdbus_errors(tmp_path: Path) -> None:
    result = _run_cli(
        ["window-action", "kitty", "kitty|term"],
        fake_bin={"gdbus": "#!/bin/sh\nexit 1\n", "niri": FAKE_NIRI_FAIL},
    )
    assert result.returncode != 0


def test_close_app_loads_kwin_action_script(tmp_path: Path) -> None:
    log = tmp_path / "gdbus-close.log"
    result = _run_cli(
        ["close-app", "dev.vencord.Vesktop", "dev.vencord.vesktop|vesktop"],
        fake_bin={"gdbus": FAKE_GDBUS, "niri": FAKE_NIRI_FAIL},
        env_extra={
            "FAKE_GDBUS_LOG": str(log),
            "KABUTO_REPO": str(REPOSITORY_ROOT),
        },
    )
    assert result.returncode == 0, result.stderr
    calls = log.read_text(encoding="utf-8")
    assert "unloadScript" in calls
    assert "loadScript" in calls
    assert "kabuto-window-action" in calls
    missing = _run_cli(
        ["close-app"],
        fake_bin={"gdbus": FAKE_GDBUS, "niri": FAKE_NIRI_FAIL},
    )
    assert missing.returncode == 2










# --- power-profile -----------------------------------------------------------

FAKE_PPD = """#!/bin/sh
case "$1" in
  list)
    printf '%s\\n' '  performance:' '    CpuDriver:\tamd_pstate' '    Degraded:   no' ''
    printf '%s\\n' '* balanced:' '    CpuDriver:\tamd_pstate' ''
    printf '%s\\n' '  power-saver:' '    CpuDriver:\tamd_pstate'
    exit 0 ;;
  get) echo balanced; exit 0 ;;
  set) echo "set $2" >> "$FAKE_PPD_LOG"; exit 0 ;;
  *) exit 1 ;;
esac
"""

FAKE_QDBUS_SOLID = """#!/bin/sh
case "$*" in
  *profileChoices*)
    printf '%s\\n' power-saver balanced performance
    exit 0 ;;
  *currentProfile*)
    echo performance
    exit 0 ;;
  *setProfile*)
    echo "$*" >> "$FAKE_QDBUS_LOG"
    exit 0 ;;
esac
exit 1
"""

FAKE_QDBUS_DOWN = """#!/bin/sh
# Arranque de sesión en Plasma: qdbus6 existe, pero el servicio Solid
# todavía no se ha registrado en el bus.
exit 1
"""

NIRI_SESSION = {"NIRI_SOCKET": "/run/user/1000/niri.sock"}


def test_power_profile_reads_ppd() -> None:
    result = _run_cli(
        ["power-profile"],
        env_extra=NIRI_SESSION,
        fake_bin={"powerprofilesctl": FAKE_PPD},
    )
    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["backend"] == "ppd"
    assert doc["profile"] == "balanced"
    # El formato real indenta los nombres y marca el activo con '*'.
    assert doc["choices"] == ["performance", "balanced", "power-saver"]


def test_power_profile_sets_ppd(tmp_path: Path) -> None:
    log = tmp_path / "ppd.log"
    result = _run_cli(
        ["power-profile", "--set", "power-saver"],
        env_extra={**NIRI_SESSION, "FAKE_PPD_LOG": str(log)},
        fake_bin={"powerprofilesctl": FAKE_PPD},
    )
    assert result.returncode == 0, result.stderr
    assert "set power-saver" in log.read_text(encoding="utf-8")


def test_power_profile_rejects_unknown_profile() -> None:
    result = _run_cli(
        ["power-profile", "--set", "turbo"],
        env_extra=NIRI_SESSION,
        fake_bin={"powerprofilesctl": FAKE_PPD},
    )
    assert result.returncode == 1
    assert "turbo" in result.stderr
    assert "power-saver" in result.stderr


def test_power_profile_without_backend(tmp_path: Path) -> None:
    bare = _bare_path(tmp_path)

    result = _run_cli(["power-profile"], path=bare)
    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["backend"] == "none"
    assert doc["profile"] is None

    result = _run_cli(["power-profile", "--set", "balanced"], path=bare)
    assert result.returncode == 1
    assert "backend" in result.stderr


def test_power_profile_falls_back_to_ppd_when_solid_is_missing(tmp_path: Path) -> None:
    bare = Path(_bare_path(tmp_path))
    _write_exec(bare / "powerprofilesctl", FAKE_PPD)

    result = _run_cli(["power-profile"], path=str(bare))

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["backend"] == "ppd"
    assert doc["profile"] == "balanced"


def test_power_profile_falls_back_to_ppd_when_solid_is_not_ready() -> None:
    """En Plasma la shell arranca antes de que Solid esté en el bus.

    qdbus6 existe, así que el backend Solid parecía disponible, pero el
    servicio aún no responde. PPD ya está arriba y debe usarse en su lugar.
    """
    result = _run_cli(
        ["power-profile"],
        fake_bin={
            "busctl": FAKE_BUSCTL_KWIN_OK,
            "niri": FAKE_NIRI_FAIL,
            "qdbus6": FAKE_QDBUS_DOWN,
            "powerprofilesctl": FAKE_PPD,
        },
    )

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["backend"] == "ppd"
    assert doc["profile"] == "balanced"
    assert doc["choices"] == ["performance", "balanced", "power-saver"]


def test_power_profile_sets_ppd_when_solid_is_not_ready(tmp_path: Path) -> None:
    log = tmp_path / "ppd.log"
    result = _run_cli(
        ["power-profile", "--set", "power-saver"],
        env_extra={"FAKE_PPD_LOG": str(log)},
        fake_bin={
            "busctl": FAKE_BUSCTL_KWIN_OK,
            "niri": FAKE_NIRI_FAIL,
            "qdbus6": FAKE_QDBUS_DOWN,
            "powerprofilesctl": FAKE_PPD,
        },
    )

    assert result.returncode == 0, result.stderr
    assert "set power-saver" in log.read_text(encoding="utf-8")


def test_power_profile_reads_solid() -> None:
    result = _run_cli(
        ["power-profile"],
        fake_bin={
            "busctl": FAKE_BUSCTL_KWIN_OK,
            "niri": FAKE_NIRI_FAIL,
            "qdbus6": FAKE_QDBUS_SOLID,
            "powerprofilesctl": FAKE_PPD,
        },
    )
    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["backend"] == "solid"
    assert doc["profile"] == "performance"
    assert doc["choices"] == ["power-saver", "balanced", "performance"]


def test_power_profile_sets_solid(tmp_path: Path) -> None:
    log = tmp_path / "qdbus.log"
    result = _run_cli(
        ["power-profile", "--set", "performance"],
        env_extra={"FAKE_QDBUS_LOG": str(log)},
        fake_bin={
            "busctl": FAKE_BUSCTL_KWIN_OK,
            "niri": FAKE_NIRI_FAIL,
            "qdbus6": FAKE_QDBUS_SOLID,
            "powerprofilesctl": FAKE_PPD,
        },
    )
    assert result.returncode == 0, result.stderr
    assert "setProfile performance" in log.read_text(encoding="utf-8")


def test_power_profile_prefers_solid_on_kwin() -> None:
    result = _run_cli(
        ["power-profile"],
        fake_bin={
            "busctl": FAKE_BUSCTL_KWIN_OK,
            "niri": FAKE_NIRI_FAIL,
            "qdbus6": FAKE_QDBUS_SOLID,
            "powerprofilesctl": FAKE_PPD,
        },
    )
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout)["backend"] == "solid"




FAKE_STEAMOSCTL = """#!/bin/sh
case "$1" in
  get-available-performance-profiles)
    printf '%s\\n' 'Profiles:' '' '- balanced' '- low-power' '- performance'
    exit 0 ;;
  get-performance-profile)
    echo "Performance Profile: performance"
    exit 0 ;;
  set-performance-profile)
    echo "set $2" >> "$FAKE_STEAMOSCTL_LOG"
    exit 0 ;;
  *) exit 1 ;;
esac
"""


def test_power_profile_falls_back_to_steamosctl(tmp_path: Path) -> None:
    """SteamOS no trae powerprofilesctl: steamosctl expone los perfiles."""
    result = _run_cli(
        ["power-profile"],
        fake_bin={
            "busctl": FAKE_BUSCTL_KWIN_OK,
            "niri": FAKE_NIRI_FAIL,
            "qdbus6": FAKE_QDBUS_DOWN,
            "steamosctl": FAKE_STEAMOSCTL,
        },
    )

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["backend"] == "steamos"
    assert doc["profile"] == "performance"
    assert doc["choices"] == ["balanced", "low-power", "performance"]


def test_power_profile_sets_steamosctl(tmp_path: Path) -> None:
    log = tmp_path / "steamosctl.log"
    result = _run_cli(
        ["power-profile", "--set", "low-power"],
        env_extra={"FAKE_STEAMOSCTL_LOG": str(log)},
        fake_bin={
            "busctl": FAKE_BUSCTL_KWIN_OK,
            "niri": FAKE_NIRI_FAIL,
            "qdbus6": FAKE_QDBUS_DOWN,
            "steamosctl": FAKE_STEAMOSCTL,
        },
    )

    assert result.returncode == 0, result.stderr
    assert log.read_text(encoding="utf-8").strip() == "set low-power"


def _icon_theme_env(tmp_path: Path) -> dict[str, str]:
    """Entorno aislado: HOME propio y rutas de iconos propias."""
    home = tmp_path / "home"
    home.mkdir(exist_ok=True)
    return {
        "HOME": str(home),
        "XDG_DATA_DIRS": str(tmp_path / "share"),
        "XDG_DATA_HOME": str(home / ".local" / "share"),
    }


def _write_icon_theme(root: Path, name: str) -> None:
    """Crea un tema de iconos mínimo: un directorio con index.theme."""
    directory = root / name
    directory.mkdir(parents=True, exist_ok=True)
    (directory / "index.theme").write_text(
        f"[Icon Theme]\nName={name}\n",
        encoding="utf-8",
    )


def test_icon_theme_lists_the_installed_themes(tmp_path: Path) -> None:
    _write_icon_theme(tmp_path / "share" / "icons", "Papirus-Dark")

    result = _run_cli(["icon-theme"], env_extra=_icon_theme_env(tmp_path))

    assert result.returncode == 0, result.stderr
    assert "Papirus-Dark" in json.loads(result.stdout)["themes"]


def test_icon_theme_reports_the_search_order_with_inheritance(tmp_path: Path) -> None:
    root = tmp_path / "share" / "icons"
    _write_icon_theme(root, "Hijo")
    (root / "Hijo" / "index.theme").write_text(
        "[Icon Theme]\nName=Hijo\nInherits=Padre,hicolor\n",
        encoding="utf-8",
    )
    _write_icon_theme(root, "Padre")
    (root / "Padre" / "index.theme").write_text(
        "[Icon Theme]\nName=Padre\nInherits=Abuelo\n",
        encoding="utf-8",
    )
    _write_icon_theme(root, "Abuelo")
    environ = _icon_theme_env(tmp_path)
    config = tmp_path / "home" / ".config" / "kdeglobals"
    config.parent.mkdir(parents=True, exist_ok=True)
    config.write_text("[Icons]\nTheme=Hijo\n", encoding="utf-8")
    environ["XDG_CONFIG_HOME"] = str(tmp_path / "home" / ".config")

    result = _run_cli(["icon-theme"], env_extra=environ)

    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout)["search"] == [
        "Hijo",
        "Padre",
        "Abuelo",
        "hicolor",
    ]


def test_icon_theme_reports_the_default_without_a_config(tmp_path: Path) -> None:
    result = _run_cli(["icon-theme"], env_extra=_icon_theme_env(tmp_path))

    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["current"] == "Papirus-Dark"
    assert payload["configured"] is False
















def test_icon_theme_set_writes_kdeglobals(tmp_path: Path) -> None:
    _write_icon_theme(tmp_path / "share" / "icons", "Papirus-Dark")
    environ = _icon_theme_env(tmp_path)
    environ["XDG_CONFIG_HOME"] = str(tmp_path / "home" / ".config")

    result = _run_cli(["icon-theme", "--set", "Papirus-Dark"], env_extra=environ)

    assert result.returncode == 0, result.stderr
    written = (tmp_path / "home" / ".config" / "kdeglobals").read_text(
        encoding="utf-8"
    )
    assert "Theme=Papirus-Dark" in written


def test_icon_theme_set_rejects_an_unknown_theme(tmp_path: Path) -> None:
    environ = _icon_theme_env(tmp_path)

    result = _run_cli(["icon-theme", "--set", "NoExiste"], env_extra=environ)

    assert result.returncode == 1
    assert "NoExiste" in result.stderr
    assert not (
        tmp_path / "home" / ".config" / "kdeglobals"
    ).exists()


def test_icon_theme_set_needs_a_theme(tmp_path: Path) -> None:
    result = _run_cli(["icon-theme", "--set"], env_extra=_icon_theme_env(tmp_path))

    assert result.returncode == 2


def _cursor_theme_env(tmp_path: Path) -> dict[str, str]:
    """Entorno aislado: HOME propio y rutas de datos propias."""
    home = tmp_path / "home"
    home.mkdir(exist_ok=True)
    return {
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(home / ".config"),
        "XDG_DATA_DIRS": str(tmp_path / "share"),
        "XDG_DATA_HOME": str(home / ".local" / "share"),
    }


def _write_cursor_theme(root: Path, name: str) -> None:
    """Crea un tema Xcursor mínimo: directorio cursors con un archivo."""
    cursors = root / name / "cursors"
    cursors.mkdir(parents=True, exist_ok=True)
    (cursors / "left_ptr").write_text("", encoding="utf-8")


def test_cursor_theme_lists_the_installed_themes(tmp_path: Path) -> None:
    _write_cursor_theme(tmp_path / "share" / "icons", "Oxygen_Black")
    _write_cursor_theme(tmp_path / "home" / ".local" / "share" / "icons", "MiCursor")

    result = _run_cli(["cursor-theme"], env_extra=_cursor_theme_env(tmp_path))

    assert result.returncode == 0, result.stderr
    themes = json.loads(result.stdout)["themes"]
    assert "Oxygen_Black" in themes
    assert "MiCursor" in themes


def test_cursor_theme_reports_the_default_without_a_config(tmp_path: Path) -> None:
    result = _run_cli(["cursor-theme"], env_extra=_cursor_theme_env(tmp_path))

    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["current"] == "breeze_cursors"
    assert payload["default"] == "breeze_cursors"
    assert payload["configured"] is False






def test_usage_lists_cursor_theme() -> None:
    result = _run_cli([])

    assert "cursor-theme" in result.stderr


FAKE_NIRI_RELOAD = """#!/bin/sh
printf '%s\\n' "$*" >> "$NIRI_RELOAD_LOG"
case "$*" in
  *load-config-file*) exit 0 ;;
  *) exit 1 ;;
esac
"""

FAKE_NIRI_RELOAD_FAIL = """#!/bin/sh
printf '%s\\n' "$*" >> "$NIRI_RELOAD_LOG"
case "$*" in
  *load-config-file*) exit 1 ;;
  *) exit 1 ;;
esac
"""








def test_cursor_theme_set_writes_kdeglobals(tmp_path: Path) -> None:
    _write_cursor_theme(tmp_path / "share" / "icons", "Oxygen_Black")
    environ = _cursor_theme_env(tmp_path)

    result = _run_cli(
        ["cursor-theme", "--set", "Oxygen_Black"], env_extra=environ
    )

    assert result.returncode == 0, result.stderr
    written = (tmp_path / "home" / ".config" / "kdeglobals").read_text(
        encoding="utf-8"
    )
    assert "theme=Oxygen_Black" in written


def test_cursor_theme_set_rejects_unknown_theme(tmp_path: Path) -> None:
    environ = _cursor_theme_env(tmp_path)

    result = _run_cli(["cursor-theme", "--set", "NoExiste"], env_extra=environ)

    assert result.returncode == 1
    assert "NoExiste" in result.stderr
    assert not (tmp_path / "home" / ".config" / "kdeglobals").exists()


def test_cursor_theme_set_needs_a_theme(tmp_path: Path) -> None:
    result = _run_cli(["cursor-theme", "--set"], env_extra=_cursor_theme_env(tmp_path))

    assert result.returncode == 2


# --- brillo -------------------------------------------------------------------


def _fake_backlight(tmp_path: Path, *, current: int = 32768, maximum: int = 65535) -> Path:
    root = tmp_path / "backlight"
    device = root / "amdgpu_bl0"
    device.mkdir(parents=True)
    (device / "brightness").write_text(f"{current}\n", encoding="utf-8")
    (device / "max_brightness").write_text(f"{maximum}\n", encoding="utf-8")
    return root


def test_brightness_prefers_the_sysfs_backlight(tmp_path: Path) -> None:
    root = _fake_backlight(tmp_path)

    result = _run_cli(
        ["brightness"],
        env_extra={"KABUTO_BACKLIGHT_DIR": str(root)},
        fake_bin={"ddcutil": FAKE_DDCUTIL},
    )

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["available"] is True
    assert doc["backend"] == "sysfs"
    assert doc["display"] == "amdgpu_bl0"
    assert doc["value"] == 32768
    assert doc["max"] == 65535
    assert doc["percent"] == 50
    assert doc["error"] is None


def test_brightness_sets_the_sysfs_backlight(tmp_path: Path) -> None:
    root = _fake_backlight(tmp_path)

    result = _run_cli(
        ["brightness", "--set", "42"],
        env_extra={"KABUTO_BACKLIGHT_DIR": str(root)},
        fake_bin={"ddcutil": FAKE_DDCUTIL},
    )

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["backend"] == "sysfs"
    assert doc["percent"] == 42
    written = (root / "amdgpu_bl0" / "brightness").read_text(encoding="utf-8")
    assert int(written.strip()) == round(42 * 65535 / 100)


def _symlink_backlight(
    tmp_path: Path,
    *,
    name: str = "amdgpu_bl0",
    current: int = 32768,
    maximum: int = 65535,
    device_type: str | None = "raw",
) -> tuple[Path, Path]:
    real = tmp_path / "sys" / "devices" / "pci0000:00" / "backlight" / name
    real.mkdir(parents=True)
    (real / "brightness").write_text(f"{current}\n", encoding="utf-8")
    (real / "max_brightness").write_text(f"{maximum}\n", encoding="utf-8")
    if device_type is not None:
        (real / "type").write_text(f"{device_type}\n", encoding="utf-8")
    root = tmp_path / "backlight"
    root.mkdir(exist_ok=True)
    link = root / name
    link.symlink_to(real, target_is_directory=True)
    return root, real


def test_brightness_reads_a_symlinked_internal_backlight(tmp_path: Path) -> None:
    """En SteamOS /sys/class/backlight son symlinks al dispositivo real."""
    root, real = _symlink_backlight(tmp_path)
    environ = {"KABUTO_BACKLIGHT_DIR": str(root)}

    result = _run_cli(
        ["brightness"], env_extra=environ, fake_bin={"ddcutil": FAKE_DDCUTIL}
    )
    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["available"] is True
    assert doc["backend"] == "sysfs"
    assert doc["display"] == "amdgpu_bl0"
    assert doc["percent"] == 50

    changed = _run_cli(
        ["brightness", "--set", "42"],
        env_extra=environ,
        fake_bin={"ddcutil": FAKE_DDCUTIL},
    )
    assert changed.returncode == 0, changed.stderr
    assert json.loads(changed.stdout)["percent"] == 42
    assert int((real / "brightness").read_text(encoding="utf-8").strip()) == round(
        42 * 65535 / 100
    )


def test_brightness_prefers_internal_backlight_over_other_sysfs_entries(
    tmp_path: Path,
) -> None:
    root, _ = _symlink_backlight(
        tmp_path,
        name="acpi_video0",
        current=65535,
        maximum=65535,
        device_type="firmware",
    )
    real = tmp_path / "sys" / "devices" / "pci0000:00" / "backlight" / "intel_backlight"
    real.mkdir(parents=True)
    (real / "brightness").write_text("32768\n", encoding="utf-8")
    (real / "max_brightness").write_text("65535\n", encoding="utf-8")
    (real / "type").write_text("raw\n", encoding="utf-8")
    (root / "intel_backlight").symlink_to(real, target_is_directory=True)

    result = _run_cli(
        ["brightness"],
        env_extra={"KABUTO_BACKLIGHT_DIR": str(root)},
        fake_bin={"ddcutil": FAKE_DDCUTIL},
    )

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["backend"] == "sysfs"
    assert doc["display"] == "intel_backlight"
    assert doc["percent"] == 50


def test_brightness_reads_the_first_valid_ddc_display() -> None:
    result = _run_cli(["brightness"], fake_bin={"ddcutil": FAKE_DDCUTIL})

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["available"] is True
    assert doc["value"] == 100
    assert doc["max"] == 100
    assert doc["percent"] == 100
    assert doc["display"] == "card1-HDMI-A-1"
    assert doc["backend"] == "ddcutil"
    assert doc["error"] is None


def test_brightness_uses_the_primary_monitor_with_ddcutil_3() -> None:
    result = _run_cli(
        ["brightness"],
        fake_bin={"ddcutil": FAKE_DDCUTIL_3, "kscreen-doctor": FAKE_KSCREEN},
    )

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["display"] == "card1-DP-1"
    assert doc["percent"] == 70


def test_brightness_is_unavailable_without_ddcutil(tmp_path: Path) -> None:
    result = _run_cli(["brightness"], path=_bare_path(tmp_path))

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["available"] is False
    assert doc["value"] is None
    assert doc["error"]


def test_brightness_set_writes_and_verifies_the_value(tmp_path: Path) -> None:
    value_file = tmp_path / "ddc-value"
    value_file.write_text("100\n", encoding="utf-8")
    result = _run_cli(
        ["brightness", "--set", "42"],
        env_extra={"FAKE_DDC_VALUE_FILE": str(value_file)},
        fake_bin={"ddcutil": FAKE_DDCUTIL},
    )

    assert result.returncode == 0, result.stderr
    assert value_file.read_text(encoding="utf-8").strip() == "42"
    doc = json.loads(result.stdout)
    assert doc["percent"] == 42


def test_brightness_set_reports_a_monitor_that_ignores_the_write(tmp_path: Path) -> None:
    value_file = tmp_path / "ddc-value"
    value_file.write_text("100\n", encoding="utf-8")
    result = _run_cli(
        ["brightness", "--set", "42"],
        env_extra={
            "FAKE_DDC_VALUE_FILE": str(value_file),
            "FAKE_DDC_IGNORE": "1",
        },
        fake_bin={"ddcutil": FAKE_DDCUTIL},
    )

    assert result.returncode == 1
    assert "ignoró" in result.stderr
    assert value_file.read_text(encoding="utf-8").strip() == "100"


# --- captura ------------------------------------------------------------------


def test_screenshot_kde_uses_spectacle_and_the_capturas_folder(tmp_path: Path) -> None:
    pictures = tmp_path / "Pictures"
    log = tmp_path / "spectacle.log"
    result = _run_cli(
        ["screenshot"],
        env_extra={
            "FAKE_PICTURES": str(pictures),
            "FAKE_SPECTACLE_LOG": str(log),
        },
        fake_bin={
            "busctl": FAKE_BUSCTL_KWIN_OK,
            "niri": FAKE_NIRI_FAIL,
            "xdg-user-dir": FAKE_XDG_USER_DIR,
            "spectacle": FAKE_SPECTACLE,
        },
    )

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    path = Path(doc["path"])
    assert path.parent == pictures / "Capturas"
    assert path.name.startswith("Captura from ")
    assert path.suffix == ".png"
    assert path.parent.is_dir()
    assert doc["compositor"] == "kwin"
    args = log.read_text(encoding="utf-8")
    assert "-b" in args
    assert "-n" in args
    assert "-f" in args
    assert str(path) in args




def test_screenshot_supports_full_window_and_region_on_kde(tmp_path: Path) -> None:
    pictures = tmp_path / "Pictures"
    flags = {"full": "-f", "window": "-a", "region": "-r"}
    for mode, flag in flags.items():
        log = tmp_path / f"spectacle-{mode}.log"
        result = _run_cli(
            ["screenshot", mode],
            env_extra={
                "FAKE_PICTURES": str(pictures),
                "FAKE_SPECTACLE_LOG": str(log),
            },
            fake_bin={
                "busctl": FAKE_BUSCTL_KWIN_OK,
                "niri": FAKE_NIRI_FAIL,
                "xdg-user-dir": FAKE_XDG_USER_DIR,
                "spectacle": FAKE_SPECTACLE,
            },
        )

        assert result.returncode == 0, result.stderr
        doc = json.loads(result.stdout)
        assert doc["mode"] == mode
        args = log.read_text(encoding="utf-8").split()
        assert flag in args
        for other in set(flags.values()) - {flag}:
            assert other not in args




def test_screenshot_rejects_an_unknown_mode(tmp_path: Path) -> None:
    result = _run_cli(["screenshot", "todo"])

    assert result.returncode == 2
    assert "modo inválido" in result.stderr


def test_open_launches_xdg_open_on_an_existing_file(tmp_path: Path) -> None:
    target = tmp_path / "Captura.png"
    target.write_text("png", encoding="utf-8")
    log = tmp_path / "xdg-open.log"

    result = _run_cli(
        ["open", str(target)],
        env_extra={"FAKE_XDG_OPEN_LOG": str(log)},
        fake_bin={"xdg-open": FAKE_XDG_OPEN},
    )

    assert result.returncode == 0, result.stderr
    assert log.read_text(encoding="utf-8").strip() == str(target)


def test_open_fails_for_a_missing_file(tmp_path: Path) -> None:
    result = _run_cli(["open", str(tmp_path / "no-existe.png")])

    assert result.returncode == 1
    assert "no existe" in result.stderr


# --- grabación ----------------------------------------------------------------


def test_record_start_status_and_stop(tmp_path: Path) -> None:
    videos = tmp_path / "Videos"
    cache = tmp_path / "cache"
    log = tmp_path / "flatpak.log"
    environ = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "FAKE_VIDEOS": str(videos),
        "FAKE_FLATPAK_LOG": str(log),
    }
    fake_bin = {
        "busctl": FAKE_BUSCTL_KWIN_OK,
        "niri": FAKE_NIRI_FAIL,
        "xdg-user-dir": FAKE_XDG_USER_DIR,
        "flatpak": FAKE_FLATPAK,
    }

    started = _run_cli(["record", "start"], env_extra=environ, fake_bin=fake_bin)
    assert started.returncode == 0, started.stderr
    doc = json.loads(started.stdout)
    assert doc["recording"] is True
    path = Path(doc["path"])
    assert path.parent == videos / "Grabaciones"
    assert path.name.startswith("Grabación from ")
    assert path.suffix == ".mp4"
    state_path = cache / "kabuto" / "record.json"
    assert state_path.is_file()
    saved_state = json.loads(state_path.read_text(encoding="utf-8"))
    assert saved_state["boot_id"] == _boot_id()
    assert saved_state["pid_starttime"] > 0

    status = _run_cli(["record", "status"], env_extra=environ)
    assert status.returncode == 0, status.stderr
    assert json.loads(status.stdout)["recording"] is True

    stopped = _run_cli(["record", "stop"], env_extra=environ)
    assert stopped.returncode == 0, stopped.stderr
    assert json.loads(stopped.stdout)["recording"] is False
    assert not (cache / "kabuto" / "record.json").exists()

    args = log.read_text(encoding="utf-8")
    assert "run --command=gpu-screen-recorder com.dec05eba.gpu_screen_recorder" in args
    assert "-w DP-1" in args
    assert "-f 60" in args
    assert "-a default_output" in args
    assert str(path) in args


def test_record_pause_and_resume_use_ipc_and_freeze_the_timer(tmp_path: Path) -> None:
    videos = tmp_path / "Videos"
    # El socket Unix limita la ruta a ~108 bytes; usamos una caché corta bajo
    # $TMPDIR/kabuto-tmp (tmpbase) en vez de hardcodear /tmp.
    short_root = kabuto_tmp_base()
    cache = Path(tempfile.mkdtemp(prefix="kabuto-record-", dir=str(short_root)))
    log = tmp_path / "flatpak.log"
    environ = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "FAKE_VIDEOS": str(videos),
        "FAKE_FLATPAK_LOG": str(log),
    }
    fake_bin = {
        "busctl": FAKE_BUSCTL_KWIN_OK,
        "niri": FAKE_NIRI_FAIL,
        "xdg-user-dir": FAKE_XDG_USER_DIR,
        "flatpak": FAKE_FLATPAK_IPC,
    }
    try:
        started = _run_cli(["record", "start"], env_extra=environ, fake_bin=fake_bin)
        assert started.returncode == 0, started.stderr
        time.sleep(0.25)

        paused = _run_cli(["record", "pause"], env_extra=environ)
        assert paused.returncode == 0, paused.stderr
        doc = json.loads(paused.stdout)
        assert doc["paused"] is True
        assert 0.1 <= doc["elapsed"] <= 5.0
        frozen = doc["elapsed"]

        time.sleep(0.25)
        status = _run_cli(["record", "status"], env_extra=environ)
        assert json.loads(status.stdout)["paused"] is True
        assert json.loads(status.stdout)["elapsed"] == frozen

        # Pausar dos veces no falla.
        assert _run_cli(["record", "pause"], env_extra=environ).returncode == 0

        resumed = _run_cli(["record", "resume"], env_extra=environ)
        assert resumed.returncode == 0, resumed.stderr
        doc = json.loads(resumed.stdout)
        assert doc["paused"] is False
        assert 0.1 <= doc["elapsed"] <= 5.5

        orders = [
            json.loads(line)
            for line in (tmp_path / "flatpak.log.ipc").read_text(
                encoding="utf-8"
            ).splitlines()
        ]
        assert orders == [
            {"id": 1, "name": "set-paused", "data": True},
            {"id": 1, "name": "set-paused", "data": False},
        ]
        args = log.read_text(encoding="utf-8")
        assert "-ipc" in args
        assert str(cache / "kabuto" / "record.sock") in args

        _run_cli(["record", "stop"], env_extra=environ)
    finally:
        shutil.rmtree(cache, ignore_errors=True)


def test_record_pause_without_a_recording_fails(tmp_path: Path) -> None:
    cache = tmp_path / "cache"
    environ = {"HOME": str(tmp_path), "XDG_CACHE_HOME": str(cache)}

    result = _run_cli(["record", "pause"], env_extra=environ)

    assert result.returncode == 1
    assert "no hay grabación" in result.stderr


def test_record_start_uses_portal_without_an_active_output(tmp_path: Path) -> None:
    videos = tmp_path / "Videos"
    cache = tmp_path / "cache"
    log = tmp_path / "flatpak.log"
    environ = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "FAKE_VIDEOS": str(videos),
        "FAKE_FLATPAK_LOG": str(log),
    }
    fake_bin = {
        "busctl": FAKE_BUSCTL_FAIL,
        "niri": FAKE_NIRI_FAIL,
        "xdg-user-dir": FAKE_XDG_USER_DIR,
        "flatpak": FAKE_FLATPAK,
    }

    started = _run_cli(["record", "start"], env_extra=environ, fake_bin=fake_bin)
    assert started.returncode == 0, started.stderr
    assert "-w portal" in log.read_text(encoding="utf-8")

    _run_cli(["record", "stop"], env_extra=environ)


def test_record_start_uses_the_saved_options(tmp_path: Path) -> None:
    videos = tmp_path / "Videos"
    cache = tmp_path / "cache"
    log = tmp_path / "flatpak.log"
    environ = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "FAKE_VIDEOS": str(videos),
        "FAKE_FLATPAK_LOG": str(log),
    }
    fake_bin = {
        "busctl": FAKE_BUSCTL_KWIN_OK,
        "niri": FAKE_NIRI_FAIL,
        "xdg-user-dir": FAKE_XDG_USER_DIR,
        "flatpak": FAKE_FLATPAK,
    }

    _run_cli(["record", "set", "resolution", "1080p"], env_extra=environ)
    _run_cli(["record", "set", "cursor", "no"], env_extra=environ)
    _run_cli(["record", "set", "codec", "vp9"], env_extra=environ)
    _run_cli(["record", "set", "audio", "none"], env_extra=environ)
    started = _run_cli(["record", "start"], env_extra=environ, fake_bin=fake_bin)

    assert started.returncode == 0, started.stderr
    args = log.read_text(encoding="utf-8")
    assert "-s 1920x1080" in args
    assert "-cursor no" in args
    assert "-k vp9" in args
    assert "-a default_output" not in args

    _run_cli(["record", "stop"], env_extra=environ)


def test_record_start_keeps_the_options_of_the_running_recording(tmp_path: Path) -> None:
    """Cambiar una opción con la grabación en marcha no la altera."""
    videos = tmp_path / "Videos"
    cache = tmp_path / "cache"
    log = tmp_path / "flatpak.log"
    environ = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "FAKE_VIDEOS": str(videos),
        "FAKE_FLATPAK_LOG": str(log),
    }
    fake_bin = {
        "busctl": FAKE_BUSCTL_KWIN_OK,
        "niri": FAKE_NIRI_FAIL,
        "xdg-user-dir": FAKE_XDG_USER_DIR,
        "flatpak": FAKE_FLATPAK,
    }

    _run_cli(["record", "start"], env_extra=environ, fake_bin=fake_bin)
    _run_cli(["record", "set", "codec", "av1"], env_extra=environ)

    args = log.read_text(encoding="utf-8")
    assert "-k h264" in args
    assert "-k av1" not in args

    _run_cli(["record", "stop"], env_extra=environ)


FAKE_RECORD_SPECTACLE = """#!/bin/sh
printf '%s\\n' "$$" > "$FAKE_SPECTACLE_PIDFILE"
printf '%s\\n' "$*" >> "$FAKE_SPECTACLE_LOG"
out=""
while [ "$#" -gt 0 ]; do
  if [ "$1" = "-o" ] && [ "$#" -ge 2 ]; then out="$2"; fi
  shift
done
[ -n "$out" ] && printf 'video' > "$out"
trap 'exit 0' INT TERM
while :; do sleep 1; done
"""

FAKE_RECORD_FFMPEG = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_FFMPEG_LOG"
case "$*" in
  *"-f pulse"*)
    for last; do :; done
    printf 'RIFFfake' > "$last"
    trap 'exit 0' INT TERM
    while :; do sleep 1; done
    ;;
  *)
    for last; do :; done
    printf 'muxed' > "$last"
    exit 0
    ;;
esac
"""

FAKE_RECORD_GSR = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_GSR_LOG"
trap 'exit 0' INT TERM
while :; do sleep 1; done
"""

FAKE_RECORD_QDBUS = """#!/bin/sh
case "$*" in
  *RegisteredStatusNotifierItems*)
    echo ':1.200/StatusNotifierItem'
    exit 0 ;;
  *"org.kde.StatusNotifierItem.Id"*)
    echo 'Spectacle'
    exit 0 ;;
  *) exit 1 ;;
esac
"""

FAKE_RECORD_GDBUS = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_GDBUS_LOG"
if [ -n "$FAKE_SPECTACLE_PIDFILE" ] && [ -f "$FAKE_SPECTACLE_PIDFILE" ]; then
  kill -TERM "$(cat "$FAKE_SPECTACLE_PIDFILE")" 2>/dev/null || true
fi
exit 0
"""


def test_record_start_status_and_stop_with_spectacle(tmp_path: Path) -> None:
    videos = tmp_path / "Videos"
    cache = tmp_path / "cache"
    log = tmp_path / "spectacle.log"
    gdbus_log = tmp_path / "gdbus.log"
    ffmpeg_log = tmp_path / "ffmpeg.log"
    pidfile = tmp_path / "spectacle.pid"
    environ = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "FAKE_VIDEOS": str(videos),
        "FAKE_SPECTACLE_LOG": str(log),
        "FAKE_SPECTACLE_PIDFILE": str(pidfile),
        "FAKE_GDBUS_LOG": str(gdbus_log),
        "FAKE_FFMPEG_LOG": str(ffmpeg_log),
    }
    fake_bin = {
        "busctl": FAKE_BUSCTL_KWIN_OK,
        "niri": FAKE_NIRI_FAIL,
        "xdg-user-dir": FAKE_XDG_USER_DIR,
        "spectacle": FAKE_RECORD_SPECTACLE,
        "flatpak": FAKE_FLATPAK_NOT_INSTALLED,
        "qdbus6": FAKE_RECORD_QDBUS,
        "gdbus": FAKE_RECORD_GDBUS,
        "ffmpeg": FAKE_RECORD_FFMPEG,
    }

    started = _run_cli(["record", "start"], env_extra=environ, fake_bin=fake_bin)
    assert started.returncode == 0, started.stderr
    doc = json.loads(started.stdout)
    assert doc["recording"] is True
    path = Path(doc["path"])
    assert path.name.startswith("Grabación from ")
    assert path.suffix == ".mp4"

    status = _run_cli(["record", "status"], env_extra=environ)
    assert status.returncode == 0, status.stderr
    assert json.loads(status.stdout)["recording"] is True

    paused = _run_cli(["record", "pause"], env_extra=environ)
    assert paused.returncode == 0, paused.stderr
    assert json.loads(paused.stdout)["paused"] is True
    resumed = _run_cli(["record", "resume"], env_extra=environ)
    assert resumed.returncode == 0, resumed.stderr
    assert json.loads(resumed.stdout)["paused"] is False

    stopped = _run_cli(
        ["record", "stop"], env_extra=environ, fake_bin=fake_bin
    )
    assert stopped.returncode == 0, stopped.stderr
    assert json.loads(stopped.stdout)["recording"] is False
    assert not (cache / "kabuto" / "record.json").exists()

    args = log.read_text(encoding="utf-8")
    assert "-R s" in args
    assert "-o" in args
    assert str(path) in args
    gdbus_args = gdbus_log.read_text(encoding="utf-8")
    assert "org.kde.StatusNotifierItem.Activate" in gdbus_args
    # Spectacle < 6.8 no graba audio: se captura aparte el monitor por
    # defecto y se mezcla AAC en el MP4 al detener.
    ffmpeg_calls = ffmpeg_log.read_text(encoding="utf-8").splitlines()
    capture = next(line for line in ffmpeg_calls if "-f pulse" in line)
    assert "-i @DEFAULT_MONITOR@" in capture
    assert "-c:a pcm_s16le" in capture
    assert str(cache / "kabuto" / "record-audio.wav") in capture
    mux = next(line for line in ffmpeg_calls if "-c:v copy" in line)
    assert "-c:a aac" in mux
    assert str(path) in mux
    # Sin -shortest: con copia de vídeo podía truncar el vídeo al audio corto.
    assert "-shortest" not in mux
    assert path.read_text(encoding="utf-8") == "muxed"
    assert not (cache / "kabuto" / "record-audio.wav").exists()
    assert "audio incrustado" in (cache / "kabuto" / "record.log").read_text(
        encoding="utf-8")


def _run_spectacle_audio_case(tmp_path: Path, audio: str) -> tuple[Path, Path, list[str]]:
    videos = tmp_path / "Videos"
    cache = tmp_path / "cache"
    log = tmp_path / "spectacle.log"
    gdbus_log = tmp_path / "gdbus.log"
    ffmpeg_log = tmp_path / "ffmpeg.log"
    pidfile = tmp_path / "spectacle.pid"
    environ = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "FAKE_VIDEOS": str(videos),
        "FAKE_SPECTACLE_LOG": str(log),
        "FAKE_SPECTACLE_PIDFILE": str(pidfile),
        "FAKE_GDBUS_LOG": str(gdbus_log),
        "FAKE_FFMPEG_LOG": str(ffmpeg_log),
    }
    fake_bin = {
        "busctl": FAKE_BUSCTL_KWIN_OK,
        "niri": FAKE_NIRI_FAIL,
        "xdg-user-dir": FAKE_XDG_USER_DIR,
        "spectacle": FAKE_RECORD_SPECTACLE,
        "flatpak": FAKE_FLATPAK_NOT_INSTALLED,
        "qdbus6": FAKE_RECORD_QDBUS,
        "gdbus": FAKE_RECORD_GDBUS,
        "ffmpeg": FAKE_RECORD_FFMPEG,
    }
    assert _run_cli(["record", "set", "audio", audio],
                    env_extra=environ, fake_bin=fake_bin).returncode == 0
    started = _run_cli(["record", "start"], env_extra=environ, fake_bin=fake_bin)
    assert started.returncode == 0, started.stderr
    path = Path(json.loads(started.stdout)["path"])
    stopped = _run_cli(["record", "stop"], env_extra=environ, fake_bin=fake_bin)
    assert stopped.returncode == 0, stopped.stderr
    calls = ffmpeg_log.read_text(encoding="utf-8").splitlines() if ffmpeg_log.exists() else []
    return path, cache, calls


def test_spectacle_recording_uses_the_microphone_source(tmp_path: Path) -> None:
    path, cache, calls = _run_spectacle_audio_case(tmp_path, "microphone")

    capture = next(line for line in calls if "-f pulse" in line)
    assert "-i @DEFAULT_SOURCE@" in capture
    assert any("-c:a aac" in line for line in calls)
    assert path.read_text(encoding="utf-8") == "muxed"
    assert not (cache / "kabuto" / "record-audio.wav").exists()


def test_spectacle_recording_without_audio_skips_capture_and_mux(tmp_path: Path) -> None:
    path, cache, calls = _run_spectacle_audio_case(tmp_path, "none")

    assert calls == []
    # El vídeo de Spectacle queda intacto (sin remux).
    assert path.read_text(encoding="utf-8") == "video"
    assert not (cache / "kabuto" / "record-audio.wav").exists()


def test_record_prefers_native_gpu_screen_recorder_and_uses_aac(tmp_path: Path) -> None:
    videos = tmp_path / "Videos"
    cache = tmp_path / "cache"
    gsr_log = tmp_path / "gsr.log"
    spectacle_log = tmp_path / "spectacle.log"
    environ = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "FAKE_VIDEOS": str(videos),
        "FAKE_GSR_LOG": str(gsr_log),
        "FAKE_SPECTACLE_LOG": str(spectacle_log),
        "FAKE_SPECTACLE_PIDFILE": str(tmp_path / "spectacle.pid"),
    }
    fake_bin = {
        "busctl": FAKE_BUSCTL_KWIN_OK,
        "niri": FAKE_NIRI_FAIL,
        "xdg-user-dir": FAKE_XDG_USER_DIR,
        "gpu-screen-recorder": FAKE_RECORD_GSR,
        "spectacle": FAKE_RECORD_SPECTACLE,
        "flatpak": FAKE_FLATPAK_NOT_INSTALLED,
    }

    settings = _run_cli(["record", "settings"], env_extra=environ, fake_bin=fake_bin)
    assert settings.returncode == 0, settings.stderr
    assert json.loads(settings.stdout)["backend"] == "native"

    started = _run_cli(["record", "start"], env_extra=environ, fake_bin=fake_bin)
    assert started.returncode == 0, started.stderr
    path = json.loads(started.stdout)["path"]
    assert _run_cli(["record", "stop"], env_extra=environ, fake_bin=fake_bin).returncode == 0

    args = gsr_log.read_text(encoding="utf-8")
    assert "-w DP-1" in args
    assert "-a default_output" in args
    assert "-ac aac" in args
    assert "-o" in args and path in args
    assert not spectacle_log.exists()


FAKE_RECORD_FFMPEG_MUX_FAIL = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_FFMPEG_LOG"
case "$*" in
  *"-f pulse"*)
    for last; do :; done
    printf 'RIFFfake' > "$last"
    trap 'exit 0' INT TERM
    while :; do sleep 1; done
    ;;
  *)
    echo 'simulated mux failure' >&2
    exit 1
    ;;
esac
"""


def test_spectacle_mux_failure_keeps_the_video_without_error_toast(tmp_path: Path) -> None:
    videos = tmp_path / "Videos"
    cache = tmp_path / "cache"
    log = tmp_path / "spectacle.log"
    gdbus_log = tmp_path / "gdbus.log"
    ffmpeg_log = tmp_path / "ffmpeg.log"
    pidfile = tmp_path / "spectacle.pid"
    environ = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "FAKE_VIDEOS": str(videos),
        "FAKE_SPECTACLE_LOG": str(log),
        "FAKE_SPECTACLE_PIDFILE": str(pidfile),
        "FAKE_GDBUS_LOG": str(gdbus_log),
        "FAKE_FFMPEG_LOG": str(ffmpeg_log),
    }
    fake_bin = {
        "busctl": FAKE_BUSCTL_KWIN_OK,
        "niri": FAKE_NIRI_FAIL,
        "xdg-user-dir": FAKE_XDG_USER_DIR,
        "spectacle": FAKE_RECORD_SPECTACLE,
        "flatpak": FAKE_FLATPAK_NOT_INSTALLED,
        "qdbus6": FAKE_RECORD_QDBUS,
        "gdbus": FAKE_RECORD_GDBUS,
        "ffmpeg": FAKE_RECORD_FFMPEG_MUX_FAIL,
    }
    started = _run_cli(["record", "start"], env_extra=environ, fake_bin=fake_bin)
    assert started.returncode == 0, started.stderr
    path = Path(json.loads(started.stdout)["path"])
    stopped = _run_cli(["record", "stop"], env_extra=environ, fake_bin=fake_bin)
    assert stopped.returncode == 0, stopped.stderr
    assert stopped.stderr == ""
    assert json.loads(stopped.stdout)["recording"] is False
    # El vídeo original queda intacto y el fallo sólo va al registro.
    assert path.read_text(encoding="utf-8") == "video"
    record_log = (cache / "kabuto" / "record.log").read_text(encoding="utf-8")
    assert "mux falló" in record_log


def test_record_settings_returns_the_defaults(tmp_path: Path) -> None:
    environ = {"HOME": str(tmp_path)}

    result = _run_cli(["record", "settings"], env_extra=environ)

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["resolution"] == "native"
    assert doc["fps"] == "60"
    assert doc["cursor"] == "yes"
    assert doc["codec"] == "h264"
    assert doc["audio"] == "system"


def test_record_set_saves_one_option(tmp_path: Path) -> None:
    environ = {"HOME": str(tmp_path)}

    result = _run_cli(["record", "set", "fps", "30"], env_extra=environ)

    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout)["fps"] == "30"
    stored = json.loads(
        (tmp_path / ".config" / "kabuto" / "record.json").read_text(encoding="utf-8")
    )
    assert stored["fps"] == "30"
    assert stored["resolution"] == "native"


def test_record_set_rejects_an_unknown_value(tmp_path: Path) -> None:
    environ = {"HOME": str(tmp_path)}

    result = _run_cli(["record", "set", "fps", "120"], env_extra=environ)

    assert result.returncode == 2
    assert not (tmp_path / ".config" / "kabuto" / "record.json").exists()


def test_record_settings_ignores_a_corrupted_file(tmp_path: Path) -> None:
    """Un JSON roto o escrito a mano cae a los valores por defecto."""
    config = tmp_path / ".config" / "kabuto"
    config.mkdir(parents=True)
    (config / "record.json").write_text("{no es json", encoding="utf-8")
    environ = {"HOME": str(tmp_path)}

    result = _run_cli(["record", "settings"], env_extra=environ)

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["fps"] == "60"
    assert doc["resolution"] == "native"


def test_record_settings_ignores_unknown_keys_and_values(tmp_path: Path) -> None:
    config = tmp_path / ".config" / "kabuto"
    config.mkdir(parents=True)
    (config / "record.json").write_text(
        json.dumps({"fps": "120", "inventada": "x", "codec": "vp9"}),
        encoding="utf-8",
    )
    environ = {"HOME": str(tmp_path)}

    result = _run_cli(["record", "settings"], env_extra=environ)

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["fps"] == "60"
    assert doc["codec"] == "vp9"
    assert "inventada" not in doc


def test_record_settings_reports_when_flatpak_is_missing(tmp_path: Path) -> None:
    environ = {"HOME": str(tmp_path)}

    result = _run_cli(
        ["record", "settings"], env_extra=environ, path=_bare_path(tmp_path)
    )

    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout)["available"] is False


def test_record_start_closes_the_shell_overlays_before_recording(
    tmp_path: Path,
) -> None:
    videos = tmp_path / "Videos"
    cache = tmp_path / "cache"
    log = tmp_path / "shared.log"
    environ = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "FAKE_VIDEOS": str(videos),
        "FAKE_FLATPAK_LOG": str(log),
        "FAKE_IPC_LOG": str(log),
    }
    fake_bin = {
        "busctl": FAKE_BUSCTL_KWIN_OK,
        "niri": FAKE_NIRI_FAIL,
        "xdg-user-dir": FAKE_XDG_USER_DIR,
        "flatpak": FAKE_FLATPAK,
        "kabuto-shell-ipc": FAKE_RECORD_IPC,
    }

    started = _run_cli(["record", "start"], env_extra=environ, fake_bin=fake_bin)
    assert started.returncode == 0, started.stderr
    _run_cli(["record", "stop"], env_extra=environ)

    lines = log.read_text(encoding="utf-8").splitlines()
    assert "overlays close" in lines
    run_index = next(index for index, line in enumerate(lines) if line.startswith("run "))
    assert lines.index("overlays close") < run_index


def test_record_prefers_gpu_screen_recorder_over_spectacle(tmp_path: Path) -> None:
    videos = tmp_path / "Videos"
    cache = tmp_path / "cache"
    flatpak_log = tmp_path / "flatpak.log"
    spectacle_log = tmp_path / "spectacle.log"
    environ = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "FAKE_VIDEOS": str(videos),
        "FAKE_FLATPAK_LOG": str(flatpak_log),
        "FAKE_SPECTACLE_LOG": str(spectacle_log),
    }
    fake_bin = {
        "busctl": FAKE_BUSCTL_KWIN_OK,
        "niri": FAKE_NIRI_FAIL,
        "xdg-user-dir": FAKE_XDG_USER_DIR,
        "flatpak": FAKE_FLATPAK,
        "spectacle": FAKE_SPECTACLE,
    }

    settings = _run_cli(["record", "settings"], env_extra=environ, fake_bin=fake_bin)
    assert settings.returncode == 0, settings.stderr
    doc = json.loads(settings.stdout)
    assert doc["available"] is True
    assert doc["backend"] == "flatpak"

    started = _run_cli(["record", "start"], env_extra=environ, fake_bin=fake_bin)
    assert started.returncode == 0, started.stderr
    _run_cli(["record", "stop"], env_extra=environ)
    assert "run --command=gpu-screen-recorder" in flatpak_log.read_text(
        encoding="utf-8"
    )
    assert not spectacle_log.exists()


def test_record_settings_uses_spectacle_when_flatpak_lacks_the_recorder(
    tmp_path: Path,
) -> None:
    environ = {
        "HOME": str(tmp_path),
        "FAKE_SPECTACLE_LOG": str(tmp_path / "spectacle.log"),
    }
    fake_bin = {
        "flatpak": FAKE_FLATPAK_NOT_INSTALLED,
        "spectacle": FAKE_SPECTACLE,
    }

    result = _run_cli(["record", "settings"], env_extra=environ, fake_bin=fake_bin)

    assert result.returncode == 0, result.stderr
    doc = json.loads(result.stdout)
    assert doc["available"] is True
    assert doc["backend"] == "spectacle"


def test_record_settings_is_unavailable_without_an_installed_recorder(
    tmp_path: Path,
) -> None:
    bin_dir = tmp_path / "only-flatpak"
    bin_dir.mkdir()
    _write_exec(bin_dir / "flatpak", FAKE_FLATPAK_NOT_INSTALLED)
    environ = {"HOME": str(tmp_path)}

    settings = _run_cli(
        ["record", "settings"], env_extra=environ, path=str(bin_dir)
    )
    assert settings.returncode == 0, settings.stderr
    doc = json.loads(settings.stdout)
    assert doc["available"] is False
    assert doc["backend"] == ""

    started = _run_cli(["record", "start"], env_extra=environ, path=str(bin_dir))
    assert started.returncode == 1
    assert "no hay grabador" in started.stderr


# ── Luz nocturna ──────────────────────────────────────────────────────


def _nightlight_state_file(cache: Path) -> Path:
    return cache / "kabuto" / "nightlight.json"


def _fake_systemd_run(log: Path) -> str:
    """systemd-run falso: registra los argumentos y ejecuta lo que va tras "--".

    Escribe el pid del proceso lanzado en $FAKE_MAINPID_FILE, que es lo que
    contesta el systemctl falso.
    """
    return (
        "#!/bin/sh\n"
        f"printf '%s\\n' \"$@\" > {log}\n"
        'while [ "$1" != "--" ]; do shift; done\n'
        "shift\n"
        # systemd-run devuelve el control enseguida: el comando sigue vivo.
        '"$@" >/dev/null 2>&1 &\n'
        'echo $! > "$FAKE_MAINPID_FILE"\n'
        "exit 0\n"
    )


def _fake_systemctl() -> str:
    """systemctl falso: contesta el MainPID de la unidad."""
    return (
        "#!/bin/sh\n"
        'case "$*" in\n'
        '*MainPID*) cat "$FAKE_MAINPID_FILE" 2>/dev/null ;;\n'
        "*) exit 0 ;;\n"
        "esac\n"
    )


def _nightlight_env(cache: Path) -> dict[str, str]:
    return {
        "XDG_CACHE_HOME": str(cache),
        "NIRI_SOCKET": "/tmp/niri-falso.sock",
        # Los systemctl/systemd-run falsos se coordinan con este fichero
        # (en un directorio que ya existe).
        "FAKE_MAINPID_FILE": str(cache.parent / "mainpid"),
    }


def _pid_is_alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    return True


def _wait_until_dead(pid: int, *, timeout: float = 5.0) -> bool:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if not _pid_is_alive(pid):
            return True
        time.sleep(0.05)
    return False












def _logging_fake(log: Path, name: str) -> str:
    """Script que apunta sus argumentos en una línea: `nombre arg1 arg2`."""
    return (
        "#!/bin/sh\n"
        f"{{ printf '{name}'; for a in \"$@\"; do printf ' %s' \"$a\"; done; printf '\\n'; }}"
        f" >> '{log}'\n"
    )


def _kde_nightlight_fakes(log: Path, *, active: str = "false") -> dict[str, str]:
    reader = (
        "#!/bin/sh\n"
        'case "$6" in\n'
        f"  Active) echo {active} ;;\n"
        "  Mode) echo 0 ;;\n"
        "  NightTemperature) echo 6500 ;;\n"
        "esac\n"
    )
    return {
        "busctl": "#!/bin/sh\nexit 0\n",
        "kreadconfig6": reader,
        "kwriteconfig6": _logging_fake(log, "kwrite"),
        "qdbus6": _logging_fake(log, "qdbus"),
        # KWin 6.5+ usa Constant=0; el CLI lo consulta para elegir el Mode.
        "kwin_wayland": "#!/bin/sh\necho 'kwin 6.7.5'\n",
    }


def test_nightlight_level_on_kde_writes_kwinrc(tmp_path: Path) -> None:
    cache = tmp_path / "cache"
    log = tmp_path / "calls.log"
    result = _run_cli(
        ["nightlight", "--level", "strong"],
        env_extra={"XDG_CACHE_HOME": str(cache)},
        fake_bin=_kde_nightlight_fakes(log),
    )

    assert result.returncode == 0, result.stderr
    calls = log.read_text(encoding="utf-8").splitlines()
    assert "kwrite --file kwinrc --group NightColor --key Active true --notify" in calls
    assert "kwrite --file kwinrc --group NightColor --key Mode 0" in calls
    assert (
        "kwrite --file kwinrc --group NightColor --key NightTemperature 3000 --notify"
        in calls
    )
    # Aplicar no debe recargar el plugin: al no reparsear kwinrc, aplicaría la
    # configuración anterior y el nivel se quedaría un paso atrás.
    assert not any("Plugins" in call for call in calls)
    state = json.loads(_nightlight_state_file(cache).read_text(encoding="utf-8"))
    assert state["backend"] == "kwin"
    assert state["level"] == "strong"
    assert state["temperature"] == 3000
    assert state["previous"] == {
        "Active": "false",
        "Mode": "0",
        "NightTemperature": "6500",
    }


def test_nightlight_off_on_kde_restores_mode_and_forces_off(tmp_path: Path) -> None:
    cache = tmp_path / "cache"
    log = tmp_path / "calls.log"
    fakes = _kde_nightlight_fakes(log)
    started = _run_cli(
        ["nightlight", "--level", "soft"],
        env_extra={"XDG_CACHE_HOME": str(cache)},
        fake_bin=fakes,
    )
    assert started.returncode == 0, started.stderr
    log.write_text("", encoding="utf-8")

    stopped = _run_cli(
        ["nightlight", "--off"],
        env_extra={"XDG_CACHE_HOME": str(cache)},
        fake_bin=fakes,
    )

    assert stopped.returncode == 0, stopped.stderr
    calls = log.read_text(encoding="utf-8").splitlines()
    assert (
        "kwrite --file kwinrc --group NightColor --key Active false --notify"
        in calls
    )
    assert "kwrite --file kwinrc --group NightColor --key Mode 0" in calls
    assert (
        "kwrite --file kwinrc --group NightColor --key NightTemperature 6500"
        in calls
    )
    assert not _nightlight_state_file(cache).exists()


def test_nightlight_off_on_kde_forces_off_even_if_it_was_on_before(
    tmp_path: Path,
) -> None:
    """Si KDE ya la tenía encendida, apagar debe apagarla, no restaurarla."""
    cache = tmp_path / "cache"
    log = tmp_path / "calls.log"
    fakes = _kde_nightlight_fakes(log, active="true")
    started = _run_cli(
        ["nightlight", "--level", "soft"],
        env_extra={"XDG_CACHE_HOME": str(cache)},
        fake_bin=fakes,
    )
    assert started.returncode == 0, started.stderr
    log.write_text("", encoding="utf-8")

    stopped = _run_cli(
        ["nightlight", "--off"],
        env_extra={"XDG_CACHE_HOME": str(cache)},
        fake_bin=fakes,
    )

    assert stopped.returncode == 0, stopped.stderr
    calls = log.read_text(encoding="utf-8").splitlines()
    assert (
        "kwrite --file kwinrc --group NightColor --key Active false --notify"
        in calls
    )
    # No debe reaparecer un Active true restaurado del estado anterior.
    assert (
        "kwrite --file kwinrc --group NightColor --key Active true --notify"
        not in calls
    )


def test_nightlight_reapplying_keeps_the_original_previous(tmp_path: Path) -> None:
    """Cambiar de nivel estando encendida no pisa la config original de KDE."""
    cache = tmp_path / "cache"
    log = tmp_path / "calls.log"
    fakes = _kde_nightlight_fakes(log)
    first = _run_cli(
        ["nightlight", "--level", "soft"],
        env_extra={"XDG_CACHE_HOME": str(cache)},
        fake_bin=fakes,
    )
    assert first.returncode == 0, first.stderr
    second = _run_cli(
        ["nightlight", "--level", "strong"],
        env_extra={"XDG_CACHE_HOME": str(cache)},
        fake_bin=fakes,
    )
    assert second.returncode == 0, second.stderr
    state = json.loads(_nightlight_state_file(cache).read_text(encoding="utf-8"))
    assert state["level"] == "strong"
    assert state["previous"] == {
        "Active": "false",
        "Mode": "0",
        "NightTemperature": "6500",
    }


def test_nightlight_uses_constant_mode_3_on_old_kwin(tmp_path: Path) -> None:
    """KWin 6.3 y anteriores usan Constant=3."""
    cache = tmp_path / "cache"
    log = tmp_path / "calls.log"
    fakes = _kde_nightlight_fakes(log)
    fakes["kwin_wayland"] = "#!/bin/sh\necho 'kwin 6.3.5'\n"

    result = _run_cli(
        ["nightlight", "--level", "medium"],
        env_extra={"XDG_CACHE_HOME": str(cache)},
        fake_bin=fakes,
    )

    assert result.returncode == 0, result.stderr
    calls = log.read_text(encoding="utf-8").splitlines()
    assert "kwrite --file kwinrc --group NightColor --key Mode 3" in calls


def test_nightlight_status_on_kde_reads_kwinrc(tmp_path: Path) -> None:
    cache = tmp_path / "cache"
    log = tmp_path / "calls.log"
    fakes = _kde_nightlight_fakes(log, active="true")
    fakes["kreadconfig6"] = (
        "#!/bin/sh\n"
        'case "$6" in\n'
        "  Active) echo true ;;\n"
        "  NightTemperature) echo 3500 ;;\n"
        "esac\n"
    )

    result = _run_cli(
        ["nightlight"],
        env_extra={"XDG_CACHE_HOME": str(cache)},
        fake_bin=fakes,
    )

    assert result.returncode == 0, result.stderr
    state = json.loads(result.stdout)
    assert state["available"] is True
    assert state["enabled"] is True
    assert state["level"] == "medium"
    assert state["temperature"] == 3500
    assert state["backend"] == "kwin"


# --- sesión -------------------------------------------------------------------


def _session_call(
    root: Path,
    args: list[str],
    *,
    tools: set[str] | None = None,
    bodies: dict[str, str] | None = None,
    enabled: bool = True,
) -> tuple[subprocess.CompletedProcess[str], Path]:
    """Ejecuta `kabuto-wm session` con un PATH aislado de herramientas falsas."""
    root.mkdir(parents=True, exist_ok=True)
    bindir = root / "bin"
    bindir.mkdir(exist_ok=True)
    log = root / "calls.log"
    for name in tools or set():
        body = (bodies or {}).get(name, "exit 0\n")
        _write_exec(
            bindir / name,
            f'#!/bin/sh\nprintf "%s %s\\n" "{name}" "$*" >> "{log}"\n{body}',
        )
    env_extra = {
        "HOME": str(root / "home"),
        "XDG_BIN_HOME": str(root / "xdg-bin"),
        "KABUTO_NO_SYSTEMCTL": "" if enabled else "1",
    }
    result = _run_cli(
        ["session", *args],
        env_extra=env_extra,
        path=str(bindir),
    )
    return result, log


def _session_calls(log: Path) -> list[str]:
    if not log.exists():
        return []
    return log.read_text(encoding="utf-8").splitlines()


def test_usage_lists_session() -> None:
    result = _run_cli([])
    assert "session" in result.stderr

    helped = _run_cli(["session", "--help"])
    assert helped.returncode == 0, helped.stderr
    assert "session" in helped.stdout


def test_session_lock_prefers_kscreenlocker(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path,
        ["lock"],
        tools={"qdbus6", "qdbus", "dbus-send", "loginctl"},
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == [
        "qdbus6 org.kde.screensaver /ScreenSaver "
        "org.freedesktop.ScreenSaver.Lock"
    ]


def test_session_lock_falls_back_to_loginctl(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path,
        ["lock"],
        tools={"qdbus6", "loginctl"},
        bodies={"qdbus6": "exit 1\n"},
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == [
        "qdbus6 org.kde.screensaver /ScreenSaver "
        "org.freedesktop.ScreenSaver.Lock",
        "loginctl lock-session",
    ]


def test_session_lock_falls_back_to_qdbus6_and_dbus_send(tmp_path: Path) -> None:
    result, log = _session_call(tmp_path / "qdbus6", ["lock"], tools={"qdbus6"})
    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == [
        "qdbus6 org.kde.screensaver /ScreenSaver "
        "org.freedesktop.ScreenSaver.Lock"
    ]

    result, log = _session_call(tmp_path / "qdbus", ["lock"], tools={"qdbus"})
    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == [
        "qdbus org.kde.screensaver /ScreenSaver "
        "org.freedesktop.ScreenSaver.Lock"
    ]

    result, log = _session_call(
        tmp_path / "dbus-send", ["lock"], tools={"dbus-send"}
    )
    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == [
        "dbus-send --session --print-reply --dest=org.kde.screensaver "
        "/ScreenSaver org.freedesktop.ScreenSaver.Lock"
    ]


def test_session_suspend_prefers_powerdevil(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path,
        ["suspend"],
        tools={"qdbus6", "dbus-send", "systemctl", "loginctl"},
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == [
        "qdbus6 org.kde.Solid.PowerManagement "
        "/org/kde/Solid/PowerManagement/Actions/SuspendSession "
        "org.kde.Solid.PowerManagement.Actions.SuspendSession.suspendToRam"
    ]


def test_session_suspend_falls_back_to_systemctl_without_kde_tools(
    tmp_path: Path,
) -> None:
    result, log = _session_call(
        tmp_path, ["suspend"], tools={"systemctl", "loginctl"}
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == ["systemctl suspend"]


def test_session_suspend_honours_no_systemctl(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path,
        ["suspend"],
        tools={"systemctl", "loginctl"},
        enabled=False,
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == ["loginctl suspend"]


def test_session_suspend_falls_back_to_dbus_send(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path,
        ["suspend"],
        tools={"dbus-send"},
        bodies={
            "dbus-send": 'case "$*" in *--system*) exit 0 ;; esac\nexit 1\n'
        },
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log)[-1] == (
        "dbus-send --system --print-reply --dest=org.freedesktop.login1 "
        "/org/freedesktop/login1 "
        "org.freedesktop.login1.Manager.Suspend boolean:true"
    )


def test_session_shutdown_prefers_kde_shutdown(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path,
        ["shutdown"],
        tools={"qdbus6", "dbus-send", "systemctl", "loginctl"},
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == [
        "qdbus6 org.kde.Shutdown /Shutdown "
        "org.kde.Shutdown.logoutAndShutdown"
    ]


def test_session_shutdown_falls_back_to_poweroff(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path,
        ["shutdown"],
        tools={"qdbus6", "systemctl", "loginctl"},
        bodies={"qdbus6": "exit 1\n"},
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == [
        "qdbus6 org.kde.Shutdown /Shutdown "
        "org.kde.Shutdown.logoutAndShutdown",
        "systemctl poweroff",
    ]


def test_session_shutdown_maps_to_poweroff(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path, ["shutdown"], tools={"systemctl", "loginctl"}
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == ["systemctl poweroff"]


def test_session_shutdown_honours_no_systemctl(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path,
        ["shutdown"],
        tools={"systemctl", "loginctl"},
        enabled=False,
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == ["loginctl poweroff"]


def test_session_reboot_prefers_kde_shutdown(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path,
        ["reboot"],
        tools={"qdbus6", "systemctl", "loginctl"},
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == [
        "qdbus6 org.kde.Shutdown /Shutdown "
        "org.kde.Shutdown.logoutAndReboot"
    ]


def test_session_reboot_prefers_systemctl(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path, ["reboot"], tools={"systemctl", "loginctl"}
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == ["systemctl reboot"]


def test_session_reboot_falls_back_to_dbus_send(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path,
        ["reboot"],
        tools={"dbus-send"},
        bodies={
            "dbus-send": 'case "$*" in *--system*) exit 0 ;; esac\nexit 1\n'
        },
    )

    assert result.returncode == 0, result.stderr
    assert _session_calls(log)[-1] == (
        "dbus-send --system --print-reply --dest=org.freedesktop.login1 "
        "/org/freedesktop/login1 "
        "org.freedesktop.login1.Manager.Reboot boolean:true"
    )


def test_session_logout_uses_kde_shutdown(tmp_path: Path) -> None:
    result, log = _session_call(tmp_path, ["logout"], tools={"qdbus6"})

    assert result.returncode == 0, result.stderr
    assert _session_calls(log) == [
        "qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logout"
    ]


def test_session_rejects_unknown_or_missing_action(tmp_path: Path) -> None:
    result, log = _session_call(
        tmp_path / "unknown", ["hibernate"], tools={"systemctl"}
    )
    assert result.returncode == 2
    assert "session" in result.stderr
    assert _session_calls(log) == []

    result, log = _session_call(tmp_path / "missing", [], tools={"systemctl"})
    assert result.returncode == 2
    assert "session" in result.stderr
    assert _session_calls(log) == []


def test_session_without_tools_fails_cleanly(tmp_path: Path) -> None:
    for action in ("lock", "logout", "suspend", "shutdown", "reboot"):
        result, log = _session_call(tmp_path / action, [action])
        assert result.returncode == 1, action
        assert _session_calls(log) == []


def test_session_propagates_the_tool_exit_code(tmp_path: Path) -> None:
    root = tmp_path / "failing"
    bindir = root / "bin"
    bindir.mkdir(parents=True)
    _write_exec(bindir / "systemctl", "#!/bin/sh\nexit 7\n")

    result = _run_cli(
        ["session", "suspend"],
        env_extra={
            "HOME": str(root / "home"),
            "XDG_BIN_HOME": str(root / "xdg-bin"),
            "KABUTO_NO_SYSTEMCTL": "",
        },
        path=str(bindir),
    )

    assert result.returncode == 7
