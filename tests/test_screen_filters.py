"""Contrato de los filtros de pantalla ICC y del CRT opcional de Kabuto Shell.

Cubre:
- backend Go `kabuto-wm screen-filter`: estado JSON, presets, clamps, perfil
  ICC generado (cabecera, tags, B2A1 mft2 con CLUT 3D), aplicación y
  restauración por salida con kscreen-doctor, errores claros y guards de
  entorno;
- instalador: ya no copia el antiguo efecto KWin con script y el
  desinstalador retira restos del efecto y del perfil ICC;
- QML: singleton ScreenFilterSettings con auto-activación al mover un
  control y reconciliación al arrancar; EffectsPanel sin QtQuick.Controls,
  sin colores fijos y con tokens del tema;
- CRT opcional: tokens Theme.crt*, Loader por pantalla, sin hex y con
  animaciones condicionadas.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import stat
import struct
import subprocess
from pathlib import Path

import pytest

from tests.support.backend import backend_binary

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SCREEN_FILTER_QML = REPOSITORY_ROOT / "theme" / "ScreenFilterSettings.qml"
EFFECTS_PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "EffectsPanel.qml"
CRT_QML = REPOSITORY_ROOT / "components" / "ReCoreCrt.qml"
SHELL_QML = REPOSITORY_ROOT / "shell.qml"
INSTALLER = REPOSITORY_ROOT / "install.sh"
LEGACY_EFFECT = REPOSITORY_ROOT / "integration" / "kwin" / "kabutofilter"

HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")
HEX_CONCAT = re.compile(r'"#"\s*\+\s*"[0-9a-fA-F]{3,8}"')
QT_RGBA_CONSTANT = re.compile(r"Qt\.rgba\(\s*(?:0\.|1(?:\.0*)?\s*,)")

EXPECTED_PRESETS = [
    "none", "nightlight", "eyecare", "cool", "grayscale", "invert",
    "sepia", "contrast", "hdr", "chroma", "vivid", "noir", "amber",
    "matrix", "custom",
]

CRT_TOKENS = (
    "crtEnabled", "crtScanlines", "crtGrain", "crtVignette", "crtFrame",
    "crtBeam", "crtBeamOpacity", "crtBeamDuration", "crtFlicker",
    "crtScanlineStep", "crtCornerArm", "crtGlow",
)


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def strip_comments(source: str) -> str:
    source = re.sub(r"/\*.*?\*/", " ", source, flags=re.DOTALL)
    return re.sub(r"//[^\n]*", " ", source)


def _extract_qml_function(source: str, name: str) -> str:
    marker = f"function {name}("
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    quote = None
    escaped = False
    for index in range(opening, len(source)):
        char = source[index]
        if quote is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in {'"', "'"}:
            quote = char
            continue
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise AssertionError(f"función sin cerrar en ScreenFilterSettings.qml: {name}")


FAKE_KSCREEN_DOCTOR = """#!/bin/sh
if [ "$1" = "-o" ]; then
  printf 'Output: 1 DP-2 uuid-dp\\n\\tenabled\\n\\tconnected\\n\\tICC profile: none\\n\\tColor profile source: sRGB\\n\\tColor power preference: prefer efficiency and performance\\n'
  printf 'Output: 2 eDP-1 uuid-edp\\n\\tenabled\\n\\tconnected\\n\\tICC profile: /old/user.icc\\n\\tColor profile source: ICC\\n\\tColor power preference: prefer accuracy\\n'
  exit 0
fi
printf 'kscreen-doctor %s\\n' "$*" >> "$SCREEN_FILTER_LOG"
exit 0
"""


def _write_exec(path: Path, body: str) -> None:
    path.write_text(body, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR)


def _run_screen_filter(
    args: list[str],
    tmp_path: Path,
    *,
    tools: dict[str, str] | None = None,
    env_extra: dict[str, str] | None = None,
) -> tuple[subprocess.CompletedProcess[str], str, dict[str, Path]]:
    home = tmp_path / "home"
    config = tmp_path / "config"
    data = tmp_path / "data"
    cache = tmp_path / "cache"
    fake_bin = tmp_path / "fakebin"
    for directory in (home, config, data, cache, fake_bin):
        directory.mkdir(parents=True, exist_ok=True)
    log = tmp_path / "calls.log"
    if tools is None:
        tools = {"kscreen-doctor": FAKE_KSCREEN_DOCTOR}
    for name, body in tools.items():
        _write_exec(fake_bin / name, body)
    env = os.environ.copy()
    env.update({
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(config),
        "XDG_DATA_HOME": str(data),
        "XDG_CACHE_HOME": str(cache),
        "XDG_BIN_HOME": str(tmp_path / "xdg-bin"),
        "KABUTO_REPO": str(REPOSITORY_ROOT),
        "SCREEN_FILTER_LOG": str(log),
        "PATH": str(fake_bin),
    })
    env.pop("KABUTO_NO_SYSTEMCTL", None)
    env.pop("KABUTO_NO_KWIN_FILTER", None)
    if env_extra:
        env.update(env_extra)
    result = subprocess.run(
        [str(backend_binary("kabuto-wm")), "screen-filter", *args],
        capture_output=True,
        text=True,
        env=env,
        timeout=60,
        check=False,
    )
    calls = log.read_text(encoding="utf-8") if log.exists() else ""
    paths = {
        "config": config,
        "data": data,
        "log": log,
        "state": config / "kabuto" / "screen-filter.json",
        "origins": config / "kabuto" / "screen-filter-origins.json",
        "profile_dir": data / "kabuto" / "screen-filter",
    }
    return result, calls, paths


def _icc_tags(raw: bytes) -> dict[str, bytes]:
    assert len(raw) >= 132
    assert struct.unpack(">I", raw[:4])[0] == len(raw)
    assert raw[36:40] == b"acsp"
    assert raw[12:16] == b"mntr"
    assert raw[16:20] == b"RGB "
    assert raw[20:24] == b"XYZ "
    count = struct.unpack(">I", raw[128:132])[0]
    tags: dict[str, bytes] = {}
    for i in range(count):
        entry = 132 + i * 12
        sig = raw[entry:entry + 4].decode("ascii")
        offset, size = struct.unpack(">II", raw[entry + 4:entry + 12])
        tags[sig] = raw[offset:offset + size]
    return tags


def _profile_files(paths: dict[str, Path]) -> list[Path]:
    directory = paths["profile_dir"]
    if not directory.is_dir():
        return []
    return sorted(directory.glob("profile-*.icc"))


def _profile_file(paths: dict[str, Path]) -> Path:
    files = _profile_files(paths)
    assert len(files) == 1, files
    return files[0]


def test_screen_filter_presets_cli_and_icc_profile(tmp_path: Path) -> None:
    result, _, _ = _run_screen_filter([], tmp_path / "defaults")
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout) == {
        "enabled": False, "preset": "none", "intensity": 1.0,
        "temperature": 0.0, "brightness": 0.0, "contrast": 1.0,
        "saturation": 1.0, "gamma": 1.0, "grayscale": 0.0,
        "invert": 0.0, "sepia": 0.0, "chroma": 0.0, "hdr": 0.0,
        "tintStrength": 0.0, "tintColor": "#ffffff",
    }

    result, _, _ = _run_screen_filter(["--list"], tmp_path / "list")
    assert result.returncode == 0, result.stderr
    presets = json.loads(result.stdout)
    assert [row["key"] for row in presets] == EXPECTED_PRESETS
    assert all(row["label"] and row["note"] for row in presets)
    assert presets[1]["settings"]["temperature"] > 0

    result, calls, paths = _run_screen_filter(
        ["--set", "preset=nightlight"], tmp_path / "night"
    )
    assert result.returncode == 0, result.stderr
    state = json.loads(result.stdout)
    assert state["enabled"] is True
    assert state["preset"] == "nightlight"
    assert state["temperature"] == pytest.approx(0.55)
    assert state["intensity"] == 1.0
    assert json.loads(read(paths["state"])) == state

    profile = _profile_file(paths)
    assert profile.is_file()
    raw = profile.read_bytes()
    tags = _icc_tags(raw)
    for sig in ("B2A1", "bXYZ", "chad", "cprt", "desc", "gXYZ", "rXYZ", "wtpt"):
        assert sig in tags, sig
    # Sin tags TRC a propósito: KWin aplica B2A1 y lcms no debe deducir un
    # punto negro distinto de cero de la LUT no lineal.
    for sig in ("rTRC", "gTRC", "bTRC"):
        assert sig not in tags, sig
    lut = tags["B2A1"]
    assert lut[:4] == b"mft2"
    assert lut[8:11] == bytes([3, 3, 33])
    input_entries, output_entries = struct.unpack(">HH", lut[48:52])
    assert input_entries == 4096
    assert output_entries == 2
    # La matriz no es diagonal: KWin no la simplifica a ColorMultiplier y su
    # shader ICC puede aplicar el perfil B2A1.
    matrix = struct.unpack(">9i", lut[12:48])
    assert any(matrix[i] != 0 for i in (1, 2, 3, 5, 6, 7))
    # Tabla de entrada con codificación gamma 2.2 cerca de x=0.5.
    table0 = struct.unpack(">4096H", lut[52:52 + 4096 * 2])
    assert table0[2048] == pytest.approx(round(0.5 ** (1 / 2.2) * 65535), abs=40)
    # Tablas de salida identidad.
    assert struct.unpack(">6H", lut[-12:]) == (0, 65535, 0, 65535, 0, 65535)

    profile_arg = "output.DP-2.iccprofile." + str(profile)
    for expected in (
        profile_arg,
        "output.DP-2.colorProfileSource.ICC",
        "output.DP-2.colorPowerTradeoff.preferAccuracy",
        "output.eDP-1.colorProfileSource.ICC",
        "output.eDP-1.colorPowerTradeoff.preferAccuracy",
    ):
        assert expected in calls, expected
    assert "kwriteconfig" not in calls
    assert "qdbus" not in calls

    origins = json.loads(read(paths["origins"]))
    assert origins["outputs"]["DP-2"] == {
        "iccProfilePath": "",
        "colorProfileSource": "sRGB",
        "colorPowerTradeoff": "preferEfficiency",
    }
    assert origins["outputs"]["eDP-1"] == {
        "iccProfilePath": "/old/user.icc",
        "colorProfileSource": "ICC",
        "colorPowerTradeoff": "preferAccuracy",
    }

    # custom conserva los parámetros; los clamps se aplican.
    result, _, _ = _run_screen_filter(
        ["--set", "preset=custom", "brightness=0.2"], tmp_path / "night"
    )
    assert result.returncode == 0, result.stderr
    state = json.loads(result.stdout)
    assert state["preset"] == "custom"
    assert state["enabled"] is True
    assert state["temperature"] == pytest.approx(0.55)
    assert state["brightness"] == pytest.approx(0.2)

    result, _, _ = _run_screen_filter(
        ["--set", "temperature=9", "contrast=0.01", "chroma=0.5", "tintColor=#AABBCC"],
        tmp_path / "night",
    )
    assert result.returncode == 0, result.stderr
    state = json.loads(result.stdout)
    assert state["temperature"] == 1.0
    assert state["contrast"] == pytest.approx(0.2)
    assert state["chroma"] == pytest.approx(0.02)
    assert state["tintColor"] == "#aabbcc"

    # Un parámetro suelto sobre un preset concreto pasa a personalizado.
    result, _, _ = _run_screen_filter(["--set", "preset=sepia"], tmp_path / "night")
    assert result.returncode == 0
    result, _, _ = _run_screen_filter(["--set", "intensity=0.5"], tmp_path / "night")
    state = json.loads(result.stdout)
    assert state["preset"] == "custom"
    assert state["sepia"] == pytest.approx(0.85)
    assert state["intensity"] == pytest.approx(0.5)

    # --off restaura cada salida a su estado original y retira ICC/orígenes.
    paths["log"].unlink(missing_ok=True)
    result, calls, paths = _run_screen_filter(["--off"], tmp_path / "night")
    assert result.returncode == 0, result.stderr
    state = json.loads(result.stdout)
    assert state["enabled"] is False and state["preset"] == "none"
    assert "output.DP-2.iccprofile. output.DP-2.colorProfileSource.sRGB" in calls
    assert "output.DP-2.colorPowerTradeoff.preferEfficiency" in calls
    assert "output.eDP-1.iccprofile./old/user.icc" in calls
    assert "output.eDP-1.colorProfileSource.ICC" in calls
    assert "output.eDP-1.colorPowerTradeoff.preferAccuracy" in calls
    assert not _profile_files(paths)
    assert not paths["origins"].exists()

    # --apply reaplica el estado guardado y regenera el perfil.
    result, _, _ = _run_screen_filter(["--set", "preset=amber"], tmp_path / "night")
    assert result.returncode == 0
    paths["log"].unlink(missing_ok=True)
    result, calls, paths = _run_screen_filter(["--apply"], tmp_path / "night")
    assert result.returncode == 0, result.stderr
    assert "output.DP-2.colorProfileSource.ICC" in calls
    assert _profile_file(paths).is_file()
    # Cambiar a otro preset con el filtro activo usa una ruta ICC distinta
    # para que KScreen no ignore la recarga.
    before_path = _profile_file(paths)
    paths["log"].unlink(missing_ok=True)
    result, calls, paths = _run_screen_filter(
        ["--set", "preset=nightlight"], tmp_path / "night"
    )
    assert result.returncode == 0, result.stderr
    after_path = _profile_file(paths)
    assert after_path != before_path
    assert "output.DP-2.iccprofile." + str(after_path) in calls
    assert not before_path.exists()


def test_screen_filter_icc_lut_invert_and_deterministic(tmp_path: Path) -> None:
    result, _, paths = _run_screen_filter(
        ["--set", "preset=invert"], tmp_path / "invert"
    )
    assert result.returncode == 0, result.stderr
    first_path = _profile_file(paths)
    first = first_path.read_bytes()
    result, _, _ = _run_screen_filter(["--apply"], tmp_path / "invert")
    assert result.returncode == 0
    assert _profile_file(paths) == first_path
    assert first_path.read_bytes() == first

    lut = _icc_tags(first)["B2A1"]
    grid = 33
    entry_size = 6
    clut_offset = 52 + 3 * 4096 * 2
    r, g, b = 16, 8, 24
    index = r * grid * grid + g * grid + b
    offset = clut_offset + index * entry_size
    rgb = struct.unpack(">3H", lut[offset:offset + 6])
    rgb = [value / 65535.0 for value in rgb]
    assert rgb[0] == pytest.approx(0.5, abs=0.02)
    assert rgb[1] == pytest.approx(0.75, abs=0.02)
    assert rgb[2] == pytest.approx(0.25, abs=0.02)


def test_icc_profile_is_accepted_by_lcms_with_zero_black_point(tmp_path: Path) -> None:
    ctypes = pytest.importorskip("ctypes")
    import ctypes.util

    lib = ctypes.util.find_library("lcms2")
    if not lib:
        pytest.skip("liblcms2 no disponible")
    lcms = ctypes.CDLL(lib)
    lcms.cmsOpenProfileFromFile.restype = ctypes.c_void_p
    lcms.cmsOpenProfileFromFile.argtypes = [ctypes.c_char_p, ctypes.c_char_p]
    lcms.cmsReadTag.restype = ctypes.c_void_p
    lcms.cmsReadTag.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
    lcms.cmsPipelineGetPtrToFirstStage.restype = ctypes.c_void_p
    lcms.cmsPipelineGetPtrToFirstStage.argtypes = [ctypes.c_void_p]
    lcms.cmsStageNext.restype = ctypes.c_void_p
    lcms.cmsStageNext.argtypes = [ctypes.c_void_p]
    lcms.cmsStageType.restype = ctypes.c_uint32
    lcms.cmsStageType.argtypes = [ctypes.c_void_p]

    class XYZ(ctypes.Structure):
        _fields_ = [("X", ctypes.c_double), ("Y", ctypes.c_double), ("Z", ctypes.c_double)]

    lcms.cmsDetectDestinationBlackPoint.restype = ctypes.c_int
    lcms.cmsDetectDestinationBlackPoint.argtypes = [
        ctypes.POINTER(XYZ), ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32
    ]
    for preset in ("matrix", "vivid", "noir", "nightlight", "invert"):
        sub = tmp_path / preset
        result, _, paths = _run_screen_filter(["--set", f"preset={preset}"], sub)
        assert result.returncode == 0, result.stderr
        handle = lcms.cmsOpenProfileFromFile(str(_profile_file(paths)).encode(), b"r")
        assert handle, preset
        tag = lcms.cmsReadTag(handle, struct.unpack(">I", b"B2A1")[0])
        assert tag, preset
        stages = []
        stage = lcms.cmsPipelineGetPtrToFirstStage(tag)
        while stage:
            stages.append(struct.pack(">I", lcms.cmsStageType(stage)))
            stage = lcms.cmsStageNext(stage)
        assert stages == [b"matf", b"cvst", b"clut", b"cvst"], preset
        black = XYZ()
        ok = lcms.cmsDetectDestinationBlackPoint(
            ctypes.byref(black), handle, 1, 0
        )
        assert ok == 0 or black.Y == pytest.approx(0.0, abs=1e-9), preset


def test_screen_filter_errors_corrupt_state_and_env_guards(tmp_path: Path) -> None:
    for bad_args in (
        ["--set"],
        ["--set", "inventada=1"],
        ["--set", "preset=inventado"],
        ["--set", "enabled=quizas"],
        ["--set", "intensity=abc"],
        ["--set", "tintColor=rojo"],
        ["inventada"],
    ):
        result, calls, paths = _run_screen_filter(bad_args, tmp_path / "bad")
        assert result.returncode == 2, bad_args
        assert calls == ""
        assert not paths["state"].exists()

    # Estado corrupto tolerado y valores fuera de rango normalizados.
    result, _, paths = _run_screen_filter([], tmp_path / "corrupt")
    assert result.returncode == 0
    paths["state"].parent.mkdir(parents=True, exist_ok=True)
    paths["state"].write_text("{roto", encoding="utf-8")
    result, _, _ = _run_screen_filter([], tmp_path / "corrupt")
    assert json.loads(result.stdout)["preset"] == "none"
    corrupt = (
        '{"enabled":true,"preset":"nightlight","intensity":99,'
        '"temperature":-9,"brightness":5,"contrast":0.01,"saturation":9,'
        '"gamma":9,"grayscale":2,"invert":-1,"sepia":2,"chroma":1,'
        '"hdr":2,"tintStrength":2,"tintColor":"nope"}'
    )
    paths["state"].write_text(corrupt, encoding="utf-8")
    result, _, _ = _run_screen_filter([], tmp_path / "corrupt")
    state = json.loads(result.stdout)
    assert state["intensity"] == 2.0
    assert state["temperature"] == -1.0
    assert state["contrast"] == pytest.approx(0.2)
    assert state["tintColor"] == "#ffffff"

    # Sin kscreen-doctor: error claro y estado guardado para reintentar.
    result, calls, paths = _run_screen_filter(
        ["--set", "preset=amber"], tmp_path / "missing", tools={}
    )
    assert result.returncode == 1
    assert "kscreen-doctor" in result.stderr
    assert calls == ""
    assert json.loads(read(paths["state"]))["preset"] == "amber"

    # KScreen devuelve "applying config failed" con código 0: se detecta.
    failing = """#!/bin/sh
if [ "$1" = "-o" ]; then
  printf 'Output: 1 DP-2 uuid\\n\\tenabled\\n\\tICC profile: none\\n\\tColor profile source: sRGB\\n\\tColor power preference: prefer efficiency and performance\\n'
  exit 0
fi
printf 'kscreen-doctor %s\\n' "$*" >> "$SCREEN_FILTER_LOG"
printf 'applying config failed! KWin rechazó el perfil ICC\\n'
exit 0
"""
    result, _, _ = _run_screen_filter(
        ["--set", "preset=vivid"], tmp_path / "failing",
        tools={"kscreen-doctor": failing},
    )
    assert result.returncode == 1
    assert "KWin rechazó el perfil ICC" in result.stderr

    for variable in ("KABUTO_NO_SYSTEMCTL", "KABUTO_NO_KWIN_FILTER"):
        sub = tmp_path / variable
        result, calls, paths = _run_screen_filter(
            ["--set", "preset=eyecare"], sub, env_extra={variable: "1"}
        )
        assert result.returncode == 0, result.stderr
        assert json.loads(result.stdout)["preset"] == "eyecare"
        assert calls == ""
        assert not _profile_files(paths)


def test_legacy_kwin_effect_is_retired() -> None:
    assert not LEGACY_EFFECT.exists()
    installer = read(INSTALLER)
    assert "integration/kwin/kabutofilter" not in installer
    assert "kabutofilter.frag" not in installer
    assert '"$DATA_HOME/kabuto/screen-filter"' in installer
    assert '"$DATA_HOME/kwin/effects/kabutofilter"' in installer
    # La instalación retira el efecto antiguo y el desinstalador restaura el
    # filtro ICC antes de borrar el binario y limpia los orígenes.
    assert 'rm -rf "$DATA_HOME/kwin/effects/kabutofilter"' in installer
    assert 'kwriteconfig6 --file kwinrc --group Plugins --key kabutofilterEnabled false' in installer
    assert '"$BIN_DIR/kabuto-wm" screen-filter --off' in installer
    assert 'rm -f "$CONFIG_HOME/kabuto/screen-filter-origins.json"' in installer


# ── QML: ScreenFilterSettings y EffectsPanel ────────────────────────────────


def test_screen_filter_settings_singleton_is_registered_and_complete() -> None:
    assert SCREEN_FILTER_QML.is_file()
    qmldir = read(REPOSITORY_ROOT / "theme" / "qmldir")
    assert "singleton ScreenFilterSettings 1.0 ScreenFilterSettings.qml" in qmldir

    source = read(SCREEN_FILTER_QML)
    code = strip_comments(source)
    assert "pragma Singleton" in source
    assert "import Quickshell" in source
    assert "import Quickshell.Io" in source
    assert "QtQuick.Controls" not in source
    assert 'command: ["kabuto-wm", "screen-filter"]' in code
    assert 'args.push("--apply")' in code and "property bool pendingApply: false" in code
    assert '"--set"' in code and '"--off"' in code
    assert "Process {" in code
    assert "StdioCollector" in code
    assert "retryTimer" in code and "loaderRetryTimer" in code
    assert "property bool writing: false" in code
    # Mover cualquier control activa el filtro automáticamente si estaba
    # apagado (envía enabled=true junto al parámetro).
    assert "const wasEnabled = root.enabled;" in code
    assert 'assignments.enabled = "true";' in code
    assert "function reconcileOnStartup()" in code
    assert "root.pendingApply = true;" in code
    assert "startupSyncTimer" in code
    assert "kwriteconfig" not in code and "qdbus" not in code

    for field in (
        "enabled", "preset", "intensity", "temperature", "brightness",
        "contrast", "saturation", "gamma", "grayscale", "invert", "sepia",
        "chroma", "hdr", "tintStrength", "tintColor", "loaded", "lastError",
    ):
        assert re.search(rf"^\s*property\s+\w+\s+{field}\s*:", code, re.M), field

    for method in (
        "function setPreset", "function setEnabled", "function setOption",
        "function clearFilter", "function setIntensity", "function setTemperature",
        "function setBrightness", "function setContrast", "function setSaturation",
        "function setGamma", "function setGrayscale", "function setInvert",
        "function setSepia", "function setChroma", "function setHdr",
        "function setTintStrength", "function setTintColor",
    ):
        assert method in code, method

    for key, label in (
        ("none", "Ninguno"), ("nightlight", "Luz cálida"),
        ("eyecare", "Cuidado ocular"), ("cool", "Frío"),
        ("grayscale", "Escala de grises"), ("invert", "Invertir"),
        ("sepia", "Sepia"), ("contrast", "Alto contraste"), ("hdr", "HDR"),
        ("chroma", "Cromático"), ("vivid", "Vívido"), ("noir", "Noir"),
        ("amber", "Ámbar"), ("matrix", "Matriz"), ("custom", "Personalizado"),
    ):
        assert f'key: "{key}"' in source
        assert f'label: "{label}"' in source

    assert not HEX_COLOR.search(code)
    assert not HEX_CONCAT.search(source)
    assert not QT_RGBA_CONSTANT.search(code)
    assert not re.search(r"color\s*:\s*\"(?:white|black)\"", code)


def test_screen_filter_preload_changes_are_preserved_and_flushed(
    tmp_path: Path,
) -> None:
    source = read(SCREEN_FILTER_QML)
    code = strip_comments(source)

    # El color por defecto del tinte sale de un token del tema, sin hex ni
    # concatenaciones encubiertas.
    default_fn = _extract_qml_function(source, "defaultTintColor")
    assert "Theme." in default_fn
    assert not HEX_COLOR.search(default_fn)
    assert not HEX_CONCAT.search(source)
    # La carga superpone la intención pendiente y la envía en cuanto termina.
    loader = code[code.index("id: loader"):code.index("id: writer")]
    assert "root.hasPendingChanges()" in loader
    assert "root.overlayPendingValues(loadedState)" in loader
    assert "root.flushWrite();" in loader
    assert "root.startupSyncDone = true;" in loader
    reconcile = _extract_qml_function(source, "reconcileOnStartup")
    assert "root.flushWrite();" in reconcile
    assert "root.revision > 0 || root.hasPendingChanges()" in reconcile

    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    names = (
        "definitionFor", "defaultTintColor", "normalizeTintColor",
        "boolValue", "numberValue", "clampNumber", "formatNumber",
        "neutralState", "parsePayload", "applyState", "hasPendingChanges",
        "overlayPendingValues",
    )
    functions = "\n".join(_extract_qml_function(source, name) for name in names)
    assignments = "\n".join(f"root.{name} = {name};" for name in names)
    script = r"""
"use strict";
const Theme = {
    m3Colors: { white: "#ffffff" },
    m3OnSurface: { r: 0.9, g: 0.8, b: 0.7 }
};
const root = {
    presets: [
        { key: "none", label: "Ninguno", note: "" },
        { key: "nightlight", label: "Luz cálida", note: "" },
        { key: "custom", label: "Personalizado", note: "" }
    ],
    enabled: false, preset: "none", intensity: 1.0, temperature: 0.0,
    brightness: 0.0, contrast: 1.0, saturation: 1.0, gamma: 1.0,
    grayscale: 0.0, invert: 0.0, sepia: 0.0, chroma: 0.0, hdr: 0.0,
    tintStrength: 0.0, tintColor: "",
    pendingValues: {}, pendingOff: false, pendingApply: false
};
__FUNCTIONS__
__ASSIGNMENTS__
const out = {};
out.white = root.defaultTintColor();
Theme.m3Colors.white = "";
Theme.m3OnSurface = { r: 0.5, g: 0.25, b: 1.0 };
out.fallback = root.defaultTintColor();
const disk = JSON.stringify({
    enabled: true, preset: "nightlight", intensity: 1.0,
    temperature: 0.55, brightness: 0.0, contrast: 1.0,
    saturation: 1.0, gamma: 1.0, grayscale: 0.0, invert: 0.0,
    sepia: 0.0, chroma: 0.0, hdr: 0.0, tintStrength: 0.0,
    tintColor: "#ffffff"
});
root.pendingValues = { intensity: "1.5", tintColor: "#AABBCC" };
out.pendingBeforeLoad = root.hasPendingChanges();
const loadedState = root.parsePayload(disk);
out.overlay = root.overlayPendingValues(loadedState);
root.pendingValues = { preset: "nightlight" };
out.presetOverlay = root.overlayPendingValues(root.parsePayload(disk));
root.pendingValues = { preset: "none" };
out.noneOverlay = root.overlayPendingValues(root.parsePayload(disk));
root.pendingValues = { intensity: "2" };
root.pendingOff = true;
out.offOverlay = root.overlayPendingValues(loadedState);
root.pendingOff = false;
root.pendingValues = {};
out.noPending = root.hasPendingChanges();
process.stdout.write(JSON.stringify(out));
""".replace("__FUNCTIONS__", functions).replace("__ASSIGNMENTS__", assignments)
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["white"] == "#ffffff"
    assert data["fallback"] == "#8040ff"
    assert data["pendingBeforeLoad"] is True
    assert data["overlay"]["intensity"] == 1.5
    assert data["overlay"]["temperature"] == pytest.approx(0.55)
    assert data["overlay"]["preset"] == "custom"
    assert data["overlay"]["enabled"] is True
    assert data["overlay"]["tintColor"] == "#aabbcc"
    assert data["presetOverlay"]["preset"] == "nightlight"
    assert data["presetOverlay"]["enabled"] is True
    assert data["noneOverlay"]["preset"] == "none"
    assert data["noneOverlay"]["enabled"] is False
    assert data["noneOverlay"]["temperature"] == 0.0
    assert data["offOverlay"]["preset"] == "none"
    assert data["offOverlay"]["enabled"] is False
    assert data["offOverlay"]["intensity"] == 1.0
    assert data["noPending"] is False


def test_screen_filter_preset_discards_stale_queued_options() -> None:
    """Elegir un preset debe descartar opciones pendientes de un debounce previo.

    Si se movía un slider y justo después se elegía «Ninguno», el
    enabled=true rezagado viajaba junto a preset=none y el backend lo
    convertía en un filtro personalizado activo.
    """
    source = read(SCREEN_FILTER_QML)
    names = (
        "definitionFor", "defaultTintColor", "normalizeTintColor",
        "neutralState", "applyState", "queueAssignments", "flushWrite",
        "setPreset", "clearFilter",
    )
    functions = "\n".join(
        _extract_qml_function(source, name) for name in names
    )
    assignments = "\n".join(f"root.{name} = {name};" for name in names)
    script = r"""
"use strict";
const Theme = {
    m3Colors: { white: "#ffffff" },
    m3OnSurface: { r: 1, g: 1, b: 1 }
};
const root = {
    presets: [
        { key: "none", label: "Ninguno", note: "" },
        { key: "nightlight", label: "Luz cálida", note: "" },
        { key: "custom", label: "Personalizado", note: "" }
    ],
    enabled: false, preset: "none", intensity: 1.0, temperature: 0.0,
    brightness: 0.0, contrast: 1.0, saturation: 1.0, gamma: 1.0,
    grayscale: 0.0, invert: 0.0, sepia: 0.0, chroma: 0.0, hdr: 0.0,
    tintStrength: 0.0, tintColor: "#ffffff",
    loaded: true, writing: false, writeQueued: false, lastError: "",
    writerStdout: "", attemptError: "", loaderStdout: "", loadError: "",
    retryAttempts: 0, loaderRetryAttempts: 0, revision: 0,
    inflightRevision: -1, pendingValues: {}, pendingOff: false,
    pendingApply: false, lastSentOff: false, lastSentApply: false,
    lastSentAssignments: {}
};
const retryTimer = { stopped: 0, stop() { this.stopped += 1; } };
const debounceTimer = {
    stopped: 0, restarted: 0,
    stop() { this.stopped += 1; },
    restart() { this.restarted += 1; }
};
const writer = { running: false, command: [] };
__FUNCTIONS__
__ASSIGNMENTS__
const out = {};
root.pendingValues = { temperature: "0.8", enabled: "true" };
root.retryAttempts = 2;
out.noneOk = root.setPreset("none");
out.none = {
    preset: root.preset,
    enabled: root.enabled,
    temperature: root.temperature,
    pending: root.pendingValues,
    retryAttempts: root.retryAttempts,
    retryStopped: retryTimer.stopped,
    command: writer.command.slice(),
    running: writer.running
};
writer.running = false;
root.writing = false;
root.pendingValues = { temperature: "0.9" };
out.nightOk = root.setPreset("nightlight");
out.night = {
    preset: root.preset,
    enabled: root.enabled,
    pending: root.pendingValues,
    command: writer.command.slice(),
    running: writer.running
};
writer.running = false;
root.writing = false;
root.pendingValues = { intensity: "1.5" };
root.retryAttempts = 2;
out.clearOk = root.clearFilter();
out.clear = {
    pending: root.pendingValues,
    pendingOff: root.pendingOff,
    retryAttempts: root.retryAttempts,
    command: writer.command.slice(),
    running: writer.running
};
process.stdout.write(JSON.stringify(out));
""".replace("__FUNCTIONS__", functions).replace("__ASSIGNMENTS__", assignments)
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["noneOk"] is True
    assert data["none"] == {
        "preset": "none", "enabled": False, "temperature": 0.0,
        "pending": {}, "retryAttempts": 0, "retryStopped": 1,
        "command": ["kabuto-wm", "screen-filter", "--set", "preset=none"],
        "running": True,
    }
    assert data["nightOk"] is True
    assert data["night"] == {
        "preset": "nightlight", "enabled": True, "pending": {},
        "command": ["kabuto-wm", "screen-filter", "--set", "preset=nightlight"],
        "running": True,
    }
    assert data["clearOk"] is True
    assert data["clear"] == {
        "pending": {}, "pendingOff": False, "retryAttempts": 0,
        "command": ["kabuto-wm", "screen-filter", "--off"],
        "running": True,
    }


def test_effects_panel_has_crt_and_screen_filter_controls_with_tokens() -> None:
    assert EFFECTS_PANEL.is_file()
    source = read(EFFECTS_PANEL)
    code = strip_comments(source)

    assert "ConfigCard {" not in source
    assert re.search(r"ColumnLayout\s*\{", code)
    assert "import QtQuick" in source
    assert "import QtQuick.Layouts" in source
    assert 'import "../../theme"' in source
    assert 'import "../../components"' in source
    assert "QtQuick.Controls" not in source
    assert "Flickable" not in code
    assert not HEX_COLOR.search(code)
    assert not QT_RGBA_CONSTANT.search(code)
    assert not re.search(r"color\s*:\s*\"(?:white|black)\"", code)
    assert not re.search(r"^\s*opacity\s*:", code, re.M)

    # Sección CRT opcional y su API de ThemeStyle.
    for text in (
        "Efecto CRT",
        "Desactivado por defecto; opcional por tema/rice.",
        "Efecto CRT (scanlines, grano, viñeta, marco)",
        "Restablecer CRT",
        "override",
    ):
        assert text in source, text
    for token in CRT_TOKENS:
        assert f"Theme.{token}" in code, token
    for key in (
        "enabled", "scanlines", "grain", "vignette", "frame", "glow",
        "scanlineStep", "cornerArm", "beam", "beamDuration", "beamOpacity",
        "flicker",
    ):
        assert f'setCrtOption("{key}"' in code, key
    assert "ThemeStyle.resetCrt()" in code
    assert "SettingSwitch {" in code and "SettingSlider {" in code

    # Sección Filtros de pantalla con todos los parámetros y presets.
    for text in (
        "Filtros de pantalla",
        "Filtro de pantalla activo",
        "Quitar filtro",
        "Color de tinte",
        "Temperatura",
        "Brillo",
        "Contraste",
        "Saturación",
        "Gamma",
        "Escala de grises",
        "Invertir",
        "Sepia",
        "Cromático",
        "Tinte",
        "HDR",
        "Intensidad",
        "perfil ICC",
        "KWin/KScreen",
    ):
        assert text in source, text
    assert "kabutofilter" not in source
    assert "kabutofilter" not in read(SCREEN_FILTER_QML)
    assert "DropdownChoice {" in source
    assert "options: ScreenFilterSettings.presets" in code
    assert "value: ScreenFilterSettings.preset" in code
    assert "ScreenFilterSettings.setPreset" in code
    assert "ScreenFilterSettings.setEnabled" in code
    assert "ScreenFilterSettings.clearFilter()" in code
    for setter in (
        "setIntensity", "setTemperature", "setBrightness", "setContrast",
        "setSaturation", "setGamma", "setGrayscale", "setInvert", "setSepia",
        "setChroma", "setHdr", "setTintStrength", "setTintColor",
    ):
        assert f"ScreenFilterSettings.{setter}" in code, setter
    assert "TextInput {" in source
    assert "HoverHandler {" in source
    assert "StyledSurface {" in source

    # Rangos de los sliders pedidos.
    for snippet in (
        "from: 0\n        to: 200",
        "from: -100\n        to: 100",
        "from: -50\n        to: 50",
        "from: 20\n        to: 200",
        "from: 40\n        to: 220",
        "from: 2\n        to: 8",
        "from: 6\n        to: 24",
        "from: 3\n        to: 20",
    ):
        assert snippet in source, snippet


def test_crt_layer_is_optional_loaded_per_screen_and_uses_theme_tokens() -> None:
    source = read(CRT_QML)
    code = strip_comments(source)
    assert "visible: Theme.crtEnabled && ThemeStyle.loaded" in re.sub(
        r"\s+", " ", code
    )
    assert "QtQuick.Controls" not in source
    assert "WlrLayershell.layer: WlrLayer.Top" in source
    assert 'WlrLayershell.namespace: "utility"' in source
    assert "mask: Region {" in source
    assert "Math.random" not in code
    assert not HEX_COLOR.search(code)
    for token in CRT_TOKENS:
        assert f"Theme.{token}" in code, token
    # Loader activo por pantalla: la ventana nace ya visible al activarse.
    shell = read(SHELL_QML)
    assert re.search(
        r"Variants\s*\{\s*model:\s*Quickshell\.screens\s*"
        r"delegate:\s*Loader\s*\{.*?"
        r"active:\s*Theme\.crtEnabled && ThemeStyle\.loaded.*?"
        r"sourceComponent:\s*ReCoreCrt\s*\{.*?screen:\s*crtLoader\.modelData",
        shell,
        re.S,
    )
    # Scanlines visibles también sobre fondos oscuros y repintado al mapear.
    assert "scanlineHighlightAlpha" in code
    assert "Qt.callLater" in code
    # Sin CRT activo no hay animaciones en marcha.
    assert "running: root.visible && root.flicker" in code
    assert "running: root.visible && root.beam && root.beamAlpha > 0" in code
