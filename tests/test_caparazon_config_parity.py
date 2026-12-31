"""Paridad de configuración con Caparazón Shell.

Cubre las piezas portadas de Caparazón Shell que faltaban en la shell:
categoría Audio con mezclador de aplicaciones, eventos locales del calendario
con recordatorios, Modo Gaming automático/manual, red WiFi manual y acciones
explícitas de Bluetooth, filo de énfasis de la shell, perfiles de estilo
Vidrio/Tinta Mamba y Cristal/Mamba Anime, y los siete visualizadores GPU
nuevos (cristal, lluvia digital, osciloscopio, lava y retrowave).
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu"
THEME = REPOSITORY_ROOT / "theme"
COMPONENTS = REPOSITORY_ROOT / "components"
ENGINE = REPOSITORY_ROOT / "modules" / "music" / "visualizer"
STYLE_PROFILES = THEME / "StyleProfiles.js"
STYLE_LOADER = REPOSITORY_ROOT / "tests" / "support" / "style_profiles_loader.js"
HEX_LITERAL = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def test_audio_panel_category_and_backend_are_wired() -> None:
    panel = SECOND_MENU / "AudioPanel.qml"
    menu = contents(SECOND_MENU / "SecondMenu.qml")
    bar = contents(REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml")
    cli = contents(REPOSITORY_ROOT / "backend" / "cmd" / "kabuto" / "system.go")

    assert panel.is_file()
    audio = contents(panel)
    assert 'import Quickshell.Services.Pipewire' in audio
    assert 'text: "Audio"' in audio
    assert 'label: "Volumen"' in audio
    assert 'label: "Micrófono"' in audio
    assert 'text: "Aplicaciones"' in audio
    assert "component VolumeCard" in audio
    assert "appStreams" in audio
    assert "AudioDeviceMenu {" in audio
    assert "BarIcons.volumeLineName(" in audio
    assert "QtQuick.Controls" not in audio
    assert not HEX_LITERAL.search(audio)

    assert 'key: "audio"' in menu
    assert 'icon: "volume-high"' in menu
    assert 'label: "Audio"' in menu
    assert 'if (root.category === "audio")' in menu
    assert "AudioPanel {" in menu
    assert 'onSettingsRequested: bar.openSecondMenu("audio")' in bar
    assert '"audio"' in cli


def test_local_events_singleton_and_calendar_form() -> None:
    events = contents(THEME / "LocalEvents.qml")
    qmldir = contents(THEME / "qmldir")
    shell = contents(REPOSITORY_ROOT / "shell.qml")
    calendar = contents(SECOND_MENU / "CalendarPanel.qml")
    day_events = contents(SECOND_MENU / "DayEvents.qml")

    assert "singleton LocalEvents 1.0 LocalEvents.qml" in qmldir
    assert 'pragma Singleton' in events
    assert 'return base + "/kabuto";' in events
    assert '"/local-events.json"' in events
    for token in (
        "function addEvent(", "function removeEvent(", "function eventsForDay(",
        "function hasEvents(", "function occurrence(", "function reminderDue(",
        "function checkReminders(", "org.freedesktop.Notifications.Notify",
        "local-events.json", '"Kabuto Shell"',
    ):
        assert token in events, token
    assert "readonly property var localEvents: LocalEvents" in shell

    assert "readonly property var localDayEvents: LocalEvents" in calendar
    for token in (
        "LocalEvents.hasEvents(", "LocalEvents.removeEvent(id)",
        "LocalEvents.addEvent(", 'text: "Nuevo evento"',
        'text: "Cada año"', 'text: "Agregar"', "id: timePicker",
        "onDeleteRequested: (id) =>", "root.addFormOpen = true",
    ):
        assert token in calendar, token
    assert "signal deleteRequested(string id)" in day_events
    assert "root.deleteRequested(entry.model.local_id)" in day_events
    assert "LocalEvents.addEvent(" in calendar
    assert "root.localDayEvents.concat(" in calendar


def test_game_mode_tile_and_shell_effects_are_wired() -> None:
    game = contents(THEME / "GameMode.qml")
    qmldir = contents(THEME / "qmldir")
    active = contents(REPOSITORY_ROOT / "modules" / "bar" / "ActiveWindowService.qml")
    theme = contents(THEME / "Theme.qml")
    feed = contents(THEME / "SpectrumFeed.qml")
    shell = contents(REPOSITORY_ROOT / "shell.qml")
    quick = contents(SECOND_MENU / "QuickSettingsPanel.qml")
    surface = contents(COMPONENTS / "StyledSurface.qml")
    windows = contents(REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm" / "windows.go")

    assert "singleton GameMode 1.0 GameMode.qml" in qmldir
    assert "property bool manual: false" in game
    assert "property bool fullscreen: false" in game
    assert "readonly property bool active: root.manual || root.fullscreen" in game
    assert "function toggleManual()" in game

    assert "GameMode.fullscreen = root.fullscreenWindow" in active
    assert "row.fullScreen !== true" in active
    assert 'row["fullScreen"]' in windows
    assert "GameMode.active ? 0 : 130" in theme
    assert "GameMode.active ? 0 : 220" in theme
    assert "target: GameMode" in feed
    assert "!GameMode.active" in feed
    assert 'command: ["kabuto-wm", "power-profile"]' in shell
    assert 'shellRoot.quickState.doNotDisturb = true' in shell
    assert 'command: ["kabuto-wm", "power-profile", "--set"' in shell or \
        '"kabuto-wm", "power-profile",' in shell
    assert "!GameMode.active" in shell
    assert 'title: "Modo Gaming"' in quick
    assert "GameMode.toggleManual()" in quick
    assert "shaderRenderActive: root.shaderSurface" in surface
    assert "&& !GameMode.active" in surface


def test_wifi_manual_and_bluetooth_actions() -> None:
    wifi = contents(SECOND_MENU / "WifiNetworkMenu.qml")
    bt = contents(SECOND_MENU / "BluetoothDeviceMenu.qml")
    panel = contents(SECOND_MENU / "QuickSettingsPanel.qml")

    for token in (
        "property bool manualOpen: false",
        "signal manualRequested(string ssid, string password)",
        "id: manualSsidInput", "id: manualPasswordInput",
        "Agregar red manualmente", "root.manualRequested(ssid, password)",
        'text: "Desconectar"',
        "VirtualKeyboard.fieldFocused(manualSsidInput)",
        "VirtualKeyboard.fieldFocused(manualPasswordInput)",
    ):
        assert token in wifi, token
    assert "function connectWifiManual(ssid, password)" in panel
    assert 'Quickshell.execDetached(cmd);' in panel
    assert '"nmcli", "device", "wifi", "connect"' in panel
    assert "onManualRequested: (ssid, password) => root.connectWifiManual(ssid, password)" in panel

    for token in (
        ": (row.isConnected ? \"Desconectar\" : \"Conectar\")",
        '? "Desconectando…" : "Conectando…"',
        "root.activated(row.modelData)",
        "connectButton",
    ):
        assert token in bt, token
    assert "QtQuick.Controls" not in wifi and "QtQuick.Controls" not in bt


def test_shell_outline_option_is_persisted_and_painted() -> None:
    style = contents(THEME / "ThemeStyle.qml")
    theme = contents(THEME / "Theme.qml")
    surface = contents(COMPONENTS / "StyledSurface.qml")
    panel = contents(SECOND_MENU / "FormaPanel.qml")

    for token in (
        "property bool shellOutline: false",
        "property real shellOutlineWidth: 1.5",
        'property string shellOutlineColor: ""',
        "function normalizeShellOutlineWidth(value)",
        "function normalizeShellOutlineColor(value)",
        "function setShellOutline(value)",
        "function setShellOutlineWidth(value)",
        "function setShellOutlineColor(value)",
        '\\"shellOutline\\":',
        '\\"shellOutlineWidth\\":',
        '\\"shellOutlineColor\\":',
        "onShellOutlineChanged: if (!root.syncing) root.save()",
        "onShellOutlineWidthChanged: if (!root.syncing) root.save()",
        "onShellOutlineColorChanged: if (!root.syncing) root.save()",
    ):
        assert token in style, token
    for token in (
        "readonly property bool shellOutlinePreference:",
        "readonly property bool shellOutlineActive:",
        "theme.shellOutlinePreference && !theme.profileUsesShader",
        "readonly property real shellOutlineWidth:",
        "readonly property color shellOutlineColor:",
        "ThemeStyle.shellOutlineColor",
    ):
        assert token in theme, token
    for token in (
        "readonly property bool shellOutlineSurface:",
        "root.variant === \"bar\"", "root.variant === \"dock\"",
        "root.variant === \"popup\"", "root.variant === \"bg\"",
        "readonly property bool effectiveShowBorder:",
        "root.showBorder || root.shellOutlineSurface",
        "if (root.shellOutlineSurface)\n            return Theme.shellOutlineColor;",
        "if (root.effectiveShowBorder && borderWidth > 0)",
    ):
        assert token in surface, token
    for token in (
        'label: "Filo de énfasis"',
        "ThemeStyle.setShellOutline(!Theme.shellOutlinePreference)",
        "ThemeStyle.setShellOutlineWidth(parseFloat(key))",
        "ThemeStyle.setShellOutlineColor(hex)",
        "ThemeStyle.setShellOutlineColor(\"\")",
        "available: !Theme.profileUsesShader",
    ):
        assert token in panel, token


def test_new_caparazon_profiles_and_visualizer_styles_with_node() -> None:
    script = (
        "const S = require(" + json.dumps(str(STYLE_LOADER)) + ")("
        + json.dumps(str(STYLE_PROFILES)) + ");"
        "const Viz = require(" + json.dumps(str(ENGINE / "lib" / "viz.js")) + ");"
        "process.stdout.write(JSON.stringify({"
        "count: S.profiles().length,"
        "ids: S.ids(),"
        "shaders: Object.fromEntries(['vidrio-mamba','tinta-mamba',"
        " 'cristal-anime','mamba-anime'].map((id) => [id, S.shaderOf(id)])),"
        "high: Object.fromEntries(['vidrio-mamba','tinta-mamba',"
        " 'cristal-anime','mamba-anime'].map((id) => [id, S.isHighConsumption(id)])),"
        "palettes: Object.fromEntries(['vidrio-mamba','tinta-mamba',"
        " 'cristal-anime','mamba-anime'].map((id) => [id, S.profile(id).palette])),"
        "viz: Viz.knownStyles,"
        "vizCount: Viz.knownStyles.length,"
        "gpu: Viz.knownStyles.filter((key) => Viz.isGpu(key)),"
        "density: [Viz.densityApplies('rain'), Viz.densityApplies('lava'),"
        "          Viz.densityApplies('bars')],"
        "speed: [Viz.speedApplies('rain'), Viz.speedApplies('lava'),"
        "        Viz.speedApplies('retrowave'), Viz.speedApplies('bars')],"
        "clamps: [Viz.clampDensity(0), Viz.clampDensity(9),"
        "         Viz.clampSpeed(0), Viz.clampSpeed(9)]"
        "}));"
    )
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)

    assert data["count"] == 44
    for pid in ("vidrio-mamba", "tinta-mamba", "cristal-anime", "mamba-anime"):
        assert pid in data["ids"]
    assert data["shaders"] == {
        "vidrio-mamba": "",
        "tinta-mamba": "comic",
        "cristal-anime": "anime-glass",
        "mamba-anime": "anime-glass",
    }
    assert data["high"] == {
        "vidrio-mamba": False,
        "tinta-mamba": True,
        "cristal-anime": True,
        "mamba-anime": True,
    }
    assert data["palettes"] == {
        "vidrio-mamba": "mamba-negra",
        "tinta-mamba": "mamba-negra",
        "cristal-anime": "oled",
        "mamba-anime": "mamba-negra",
    }
    assert data["vizCount"] == 29
    assert data["gpu"] == [
        "glassSwell", "glassSolid", "glassSegments", "rain", "scope",
        "lava", "retrowave",
    ]
    assert data["density"] == [True, True, False]
    assert data["speed"] == [True, True, True, False]
    assert data["clamps"] == [0.15, 1, 0.25, 2]


def test_new_visualizer_components_and_settings_are_complete() -> None:
    settings = contents(REPOSITORY_ROOT / "modules" / "music" / "MusicSettings.qml")
    item = contents(ENGINE / "VizItem.qml")
    view = contents(ENGINE / "VisualizerView.qml")
    panel = contents(SECOND_MENU / "ShellConfigPanel.qml")

    for token in (
        "property real vizDensity: 0.6",
        "property real vizSpeed: 1.0",
        '"density": root.vizDensity',
        '"speed": root.vizSpeed',
        'case "density":',
        'case "speed":',
        "root.vizDensity = Viz.clampDensity(value);",
        "root.vizSpeed = Viz.clampSpeed(value);",
        "adapter.vizDensity = root.vizDensity;",
        "adapter.vizSpeed = root.vizSpeed;",
    ):
        assert token in settings, token
    assert 'item.val("density", 0.6)' in item
    assert 'item.val("speed", 1.0)' in item
    assert "readonly property bool isGpu" in item
    assert "readonly property bool gpuStyle" in view
    assert "GlassSwellVisualizer {" in view
    assert "GlassSolidVisualizer {" in view
    assert "GlassSegmentsVisualizer {" in view
    assert "RainVisualizer {" in view
    assert "ScopeVisualizer {" in view
    assert "LavaVisualizer {" in view
    assert "RetrowaveVisualizer {" in view
    assert "setVizSetting(\"density\"" in panel
    assert "setVizSetting(\"speed\"" in panel
    assert 'label: "Densidad"' in panel or '? "Escala" : "Densidad"' in panel
    assert 'label: "Velocidad"' in panel
    assert "29 estilos" in panel
