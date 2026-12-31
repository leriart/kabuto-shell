"""Módulo Clima de la barra y sus iconos lineales.

El clima reutiliza `WeatherService` (Open-Meteo cacheado 15 min) y se activa
como módulo opcional de la barra desde Configs. Los iconos propios siguen la
rejilla lineal de 24 px y BarIcons traduce los códigos WMO a icono lineal y
a la cadena de respaldo del tema.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
CHIP = REPOSITORY_ROOT / "modules" / "bar" / "WeatherChip.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
CONFIG = REPOSITORY_ROOT / "modules" / "bar" / "BarConfig.js"
BAR_ICONS = REPOSITORY_ROOT / "modules" / "icons" / "BarIcons.js"
LINE_ICONS = REPOSITORY_ROOT / "modules" / "icons" / "LineIcons.js"
ICONS_DIR = REPOSITORY_ROOT / "assets" / "icons" / "line"

HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")
WEATHER_ICONS = (
    "weather-cloud",
    "weather-fog",
    "weather-partly",
    "weather-rain",
    "weather-snow",
    "weather-storm",
    "weather-sun",
)


def _text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_weather_icons_exist_and_are_registered() -> None:
    manifest = _text(LINE_ICONS)
    for name in WEATHER_ICONS:
        path = ICONS_DIR / f"{name}.svg"
        assert path.is_file(), path
        assert f'"{name}": "{name}.svg"' in manifest
        raw = _text(path)
        assert 'viewBox="0 0 24 24"' in raw
        assert 'stroke-width="1.8"' in raw
        assert 'stroke-linecap="round"' in raw
        assert 'stroke-linejoin="round"' in raw
        assert "linearGradient" not in raw
        assert HEX_COLOR.search(raw) is not None  # sólo stroke #ffffff


def test_bar_icons_map_wmo_codes_to_line_and_theme_names() -> None:
    node = shutil.which("node")
    if node is None:
        return
    script = f"""
const fs = require('node:fs');
const vm = require('node:vm');
const ctx = vm.createContext({{}});
vm.runInContext(fs.readFileSync({json.dumps(str(BAR_ICONS))}, "utf8"), ctx);
const codes = [0, 1, 2, 3, 45, 48, 51, 61, 71, 80, 86, 95, 99, -1, NaN];
process.stdout.write(JSON.stringify(codes.map((code) => ({{
    code: String(code),
    kind: ctx.weatherKind(code),
    line: ctx.weatherLineName(code),
    names: ctx.weatherNames(code),
}}))));
"""
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, check=True
    )
    rows = json.loads(result.stdout)
    line_by_kind = {
        "clear": "weather-sun",
        "partly": "weather-partly",
        "cloudy": "weather-cloud",
        "fog": "weather-fog",
        "rain": "weather-rain",
        "snow": "weather-snow",
        "storm": "weather-storm",
    }
    for row in rows:
        assert row["line"] == line_by_kind[row["kind"]], row
        assert row["names"], row
    by_code = {row["code"]: row["line"] for row in rows}
    assert by_code["0"] == "weather-sun"
    assert by_code["2"] == "weather-partly"
    assert by_code["45"] == "weather-fog"
    assert by_code["61"] == "weather-rain"
    assert by_code["71"] == "weather-snow"
    assert by_code["95"] == "weather-storm"


def test_weather_chip_uses_weather_service_line_icon_and_tokens() -> None:
    chip = _text(CHIP)
    # Usa el singleton compartido (un solo proceso para todas las barras).
    assert "readonly property var weather: WeatherService" in chip
    assert "WeatherService {" not in chip
    assert "BarIcons.weatherLineName(weather.code)" in chip
    assert "IconResolver.firstOf(BarIcons.weatherNames(weather.code))" in chip
    assert "IconTooltip {" in chip
    assert "signal activated()" in chip
    assert "root.vertical" in chip
    assert 'name: "weather' not in chip  # los nombres salen de BarIcons
    assert "QtQuick.Controls" not in chip
    assert HEX_COLOR.search(chip) is None


def test_weather_is_an_optional_bar_module_wired_in_both_orientations() -> None:
    config = _text(CONFIG)
    assert '{ id: "weather", home: "right", label: "Clima" }' in config

    bar = _text(BAR)
    assert 'case "weather": return hWeather;' in bar
    assert "id: hWeather" in bar
    assert bar.count("WeatherChip {") >= 2
    assert 'BarLayout.isVisible("weather")' in bar
    assert 'bar.openSecondMenu("calendario")' in bar

    # Al ser opcional no se impone en una barra ya configurada: aparece en
    # módulos ocultos para activarlo desde Configs → Barra y dock.
    node = shutil.which("node")
    if node is None:
        return
    script = f"""
const C = require({json.dumps(str(CONFIG))});
const layout = C.normalize({{schemaVersion: 2, left: ["launcher"],
    center: ["clock"], right: ["network"]}});
process.stdout.write(JSON.stringify({{
    known: C.moduleIds().includes("weather"),
    label: C.moduleLabel("weather"),
    hidden: C.hidden(layout).includes("weather"),
}}));
"""
    payload = json.loads(
        subprocess.run(
            [node, "-e", script], capture_output=True, text=True, check=True
        ).stdout
    )
    assert payload == {"known": True, "label": "Clima", "hidden": True}
