"""Contrato de los iconos pixel 16×16 de ReCord y Kabuto.

Los SVG viven en ``assets/icons/pixel/*.svg``: el subconjunto original de
leriart/ReCord (Apache-2.0, 78 archivos intactos) más iconos pixel originales
de Kabuto (GPL-3.0) que cubren huecos del cromo y versiones ``kabuto-*``
redibujadas para sustituir arte ReCord poco legible. Su manifiesto es
``modules/icons/PixelIcons.js``. Se comprueba que el catálogo y los archivos
están sincronizados, que todos los SVG cumplen el formato pixel estricto de
16 px, que la licencia y la atribución de ambos orígenes están presentes, que
todos los nombres reales del cromo resuelven a un pixel icon, que los alias
semánticos de Kabuto resuelven igual que en ``LineIcons.js`` y que
``LineIcon.qml`` cambia de estilo con ``Theme.iconStyle`` sin perder el
respaldo lineal ni usar ``QtQuick.Controls``.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import cast

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
PIXEL_DIR = REPOSITORY_ROOT / "assets" / "icons" / "pixel"
LINE_DIR = REPOSITORY_ROOT / "assets" / "icons" / "line"
PIXEL_ICONS_JS = REPOSITORY_ROOT / "modules" / "icons" / "PixelIcons.js"
LINE_ICONS_JS = REPOSITORY_ROOT / "modules" / "icons" / "LineIcons.js"
BAR_ICONS_JS = REPOSITORY_ROOT / "modules" / "icons" / "BarIcons.js"
LINE_ICON_QML = REPOSITORY_ROOT / "modules" / "icons" / "LineIcon.qml"
LICENSE_FILE = PIXEL_DIR / "LICENSE-ReCord-Apache-2.0.txt"
ROOT_LICENSE = REPOSITORY_ROOT / "LICENSE"
README_FILE = PIXEL_DIR / "README.md"

# Iconos pixel 16×16 originales de Kabuto (GPL-3.0): el lote base que cubre
# huecos del cromo lineal y las versiones kabuto-* que sustituyen arte ReCord
# poco legible sin tocar los archivos originales de ReCord.
ORIGINAL_KABUTO_ICONS = {
    "active-window",
    "airplane",
    "arrow-up",
    "balanced",
    "battery",
    "battery-charging",
    "battery-empty",
    "battery-full",
    "battery-good",
    "battery-low",
    "bluetooth",
    "bluetooth-off",
    "brightness",
    "cassette",
    "clipboard",
    "cpu",
    "disk",
    "handheld",
    "kabuto-apps",
    "kabuto-arrow-down",
    "kabuto-arrow-left",
    "kabuto-arrow-right",
    "kabuto-attach",
    "kabuto-bell",
    "kabuto-bell-off",
    "kabuto-camera",
    "kabuto-camera-off",
    "kabuto-clock",
    "kabuto-edit",
    "kabuto-emoji",
    "kabuto-eye",
    "kabuto-eye-off",
    "kabuto-headphones",
    "kabuto-headphones-off",
    "kabuto-mic",
    "kabuto-mic-off",
    "kabuto-screen",
    "kabuto-screen-off",
    "kabuto-screen-share",
    "kabuto-search",
    "kabuto-settings",
    "kabuto-volume",
    "kabuto-volume-mute",
    "kabuto-warning",
    "kabuto-waveform",
    "kabuto-waveform-off",
    "keyboard",
    "layout",
    "list",
    "maximize",
    "memory",
    "minimize",
    "nightlight",
    "performance",
    "power",
    "reboot",
    "record",
    "restore",
    "saver",
    "scale",
    "shutdown",
    "suspend",
    "temperature",
    "tray",
    "vinyl",
    "weather-cloud",
    "weather-fog",
    "weather-partly",
    "weather-rain",
    "weather-snow",
    "weather-storm",
    "weather-sun",
    "wifi",
    "wifi-off",
    "window",
    "wired",
    "workspaces",
}

# Archivos originales de ReCord (Apache-2.0) preservados con su nombre.
RECORD_ICONS = {
    "apps",
    "arrow-down",
    "arrow-left",
    "arrow-right",
    "attach",
    "bell",
    "bell-off",
    "book",
    "bookmark",
    "brush",
    "calendar",
    "camera",
    "camera-off",
    "check",
    "chevron-down",
    "chevron-left",
    "chevron-right",
    "chevron-up",
    "clock",
    "close",
    "cloud",
    "code",
    "copy",
    "download",
    "edit",
    "emoji",
    "external",
    "eye",
    "eye-off",
    "file",
    "flag",
    "folder",
    "friends",
    "gamepad",
    "globe",
    "headphones",
    "headphones-off",
    "heart",
    "help",
    "home",
    "image",
    "info",
    "link",
    "lock",
    "logout",
    "members",
    "mic",
    "mic-off",
    "minus",
    "more",
    "more-vertical",
    "music",
    "pause",
    "pin",
    "play",
    "plus",
    "save",
    "screen",
    "screen-off",
    "screen-share",
    "search",
    "server",
    "settings",
    "shield",
    "star",
    "stop",
    "sync",
    "tag",
    "trash",
    "upload",
    "user",
    "user-plus",
    "volume",
    "volume-mute",
    "warning",
    "waveform",
    "waveform-off",
    "wrench",
}

# Iconos de tema/aplicación que no forman parte del cromo propio de LineIcon.
THEME_ONLY_ICONS = {"accessories-calculator"}

SVG_NS = "{http://www.w3.org/2000/svg}"
FORBIDDEN_TAGS = {
    "linearGradient",
    "radialGradient",
    "filter",
    "text",
    "tspan",
    "image",
    "pattern",
    "mask",
    "style",
}
DARK_HEX = re.compile(r"#(?:000000|000|111|111111|222|222222|333|333333)\b")
SVG_NAME = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*\.svg$")
STRICT_PREFIX = (
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" '
    'shape-rendering="crispEdges"><g fill="#fff">'
)
LINE_ICON_BLOCK = re.compile(r"LineIcon\s*\{((?:[^{}]|\{[^{}]*\})*)\}", re.S)


def svg_files() -> list[Path]:
    return sorted(PIXEL_DIR.glob("*.svg"))


def collect_shell_chrome_names() -> list[str]:
    """Nombres de icono que el cromo QML y los catálogos JS pueden pedir."""
    names: set[str] = set()

    for path in sorted(REPOSITORY_ROOT.rglob("*.qml")):
        contents = path.read_text(encoding="utf-8")

        for match in LINE_ICON_BLOCK.finditer(contents):
            block = match.group(1)
            for name_match in re.finditer(r"\bname:\s*([^\n]+)", block):
                expression = re.sub(
                    r'(?:===|!==)\s*"[^"]+"', "", name_match.group(1)
                )
                names.update(re.findall(r'"([a-z][a-z0-9-]*)"', expression))

        lines = contents.splitlines()
        for index, line in enumerate(lines):
            if "lineIconName:" not in line:
                continue
            chunk = line
            cursor = index + 1
            while cursor < len(lines) and len(chunk.splitlines()) < 8:
                following = lines[cursor]
                if re.search(r"^\s*[A-Za-z_][\w.]*\s*:", following):
                    break
                chunk += "\n" + following
                cursor += 1
            names.update(re.findall(r'"([a-z][a-z0-9-]*)"', chunk))

        names.update(re.findall(r'\biconKind:\s*"([a-z][a-z0-9-]*)"', contents))

    source_files = (
        "modules/secondmenu/SecondMenu.qml",
        "modules/appmenu/AppMenu.qml",
        "modules/touch/WindowNotch.qml",
        "modules/appmenu/LauncherActions.js",
        "modules/secondmenu/ShortcutsData.js",
        "modules/secondmenu/PomodoroCard.qml",
    )
    for relative in source_files:
        path = REPOSITORY_ROOT / relative
        if not path.is_file():
            continue
        contents = path.read_text(encoding="utf-8")
        names.update(re.findall(r'\bicon:\s*"([a-z][a-z0-9-]*)"', contents))
        names.update(
            re.findall(r'\bicon:\s*[^,\n]*\|\|\s*"([a-z][a-z0-9-]*)"', contents)
        )

    return sorted(names - THEME_ONLY_ICONS)


@pytest.fixture(scope="module")
def catalogue() -> dict[str, object]:
    """Ejecuta LineIcons.js/BarIcons.js (vm) y PixelIcons.js (require) con node."""
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")

    chrome_names = collect_shell_chrome_names()

    script = f"""
"use strict";
const fs = require("node:fs");
const vm = require("node:vm");

const lineCtx = vm.createContext({{}});
vm.runInContext(
    fs.readFileSync({json.dumps(str(LINE_ICONS_JS))}, "utf8"),
    lineCtx,
    {{ filename: "LineIcons.js" }}
);
const barCtx = vm.createContext({{}});
vm.runInContext(
    fs.readFileSync({json.dumps(str(BAR_ICONS_JS))}, "utf8"),
    barCtx,
    {{ filename: "BarIcons.js" }}
);

const pixel = require({json.dumps(str(PIXEL_ICONS_JS))});

const barLineNames = new Set();
["lock", "logout", "suspend", "shutdown", "reboot", "hibernate"]
    .forEach((key) => barLineNames.add(barCtx.sessionLineName(key)));
barLineNames.add(barCtx.powerButtonLineName());
barLineNames.add(barCtx.quickSettingsLineName());
barLineNames.add(barCtx.updateLineName());
barLineNames.add(barCtx.nightLightLineName());
["power-saver", "low-power", "balanced", "performance", "turbo", ""]
    .forEach((key) => barLineNames.add(barCtx.powerProfileLineName(key)));
[-5, 0, 5, 10, 20, 21, 35, 50, 51, 55, 65, 80, 81, 100, 150]
    .forEach((percentage) => {{
        [true, false].forEach((charging) => {{
            [true, false].forEach((pluggedIn) => {{
                barLineNames.add(
                    barCtx.batteryLineName(percentage, charging, pluggedIn));
            }});
        }});
    }});
[true, false].forEach((muted) => {{
    [-1, 0, 0.001, 0.2, 0.4, 0.5, 0.75, 1.0].forEach((level) => {{
        [true, false].forEach((microphone) => {{
            barLineNames.add(
                barCtx.volumeLineName(muted, level, microphone));
        }});
    }});
}});

const inputs = {{
    settings: "settings",
    calendar: "calendar",
    notifications: "notifications",
    notification: "notification",
    dnd: "dnd",
    notifications_disabled: "notifications-disabled-symbolic",
    bell: "bell",
    bell_off: "bell-off",
    attach: "attach",
    camera: "camera",
    camera_off: "camera-off",
    clock: "clock",
    copy: "copy",
    pin: "pin",
    play: "play",
    pause: "pause",
    stop: "stop",
    trash: "trash",
    check: "check",
    chevron_up: "chevron-up",
    chevron_down: "chevron-down",
    chevron_left: "chevron-left",
    chevron_right: "chevron-right",
    search: "search",
    lock: "system-lock-screen",
    logout: "application-exit",
    folder: "folder-open",
    image: "image",
    wallpaper: "preferences-desktop-wallpaper",
    music: "audio",
    mic: "audio-input-microphone",
    mic_off: "microphone-sensitivity-muted",
    volume: "volume",
    volume_high: "audio-volume-high",
    volume_medium: "audio-volume-medium",
    volume_low: "audio-volume-low",
    volume_muted: "audio-volume-muted",
    volume_muted_symbolic: "audio-volume-muted-symbolic",
    volume_mute: "volume-mute",
    eye: "eye",
    eye_off: "view-hidden",
    user: "user",
    avatar: "avatar-default",
    users: "users",
    friends: "friends",
    apps: "applications-all",
    grid: "view-grid",
    launcher: "start-here",
    home: "home",
    screenshot: "camera-photo",
    screen: "screen",
    screen_off: "screen-off",
    screen_share: "screen-share",
    monitor: "video-display",
    code: "applications-development",
    palette: "applications-graphics",
    gamepad: "gamepad",
    games: "applications-games",
    download: "download",
    update: "software-update-available",
    upload: "upload",
    edit: "edit",
    emoji: "emoji",
    plus: "list-add",
    minus: "list-remove",
    close: "close",
    x: "x",
    refresh: "view-refresh",
    sync: "emblem-sync",
    info: "dialog-information",
    help: "help",
    warning: "dialog-warning",
    star: "starred",
    heart: "heart",
    external: "external",
    headphones: "audio-headphones",
    headphones_off: "headphones-off",
    keyboard: "preferences-desktop-keyboard",
    nightlight: "night-light",
    wifi: "network-wifi",
    wifi_off: "network-wireless-disconnected-symbolic",
    wired: "network-wired-symbolic",
    bluetooth: "bluetooth-active-symbolic",
    bluetooth_off: "bluetooth-disabled-symbolic",
    brightness: "display-brightness",
    battery: "battery-good-charging-symbolic",
    battery_empty: "battery-empty-symbolic",
    battery_low: "battery-caution-symbolic",
    battery_full: "battery-full-symbolic",
    battery_good: "battery-good-symbolic",
    charge: "battery-full-charged-symbolic",
    saver: "power-profile-power-saver-symbolic",
    balanced: "power-profile-balanced-symbolic",
    performance: "power-profile-performance-symbolic",
    airplane: "airplane-mode-symbolic",
    power: "preferences-system-power",
    suspend: "system-suspend",
    reboot: "system-reboot",
    restart: "restart",
    shutdown: "system-shutdown",
    record: "media-record",
    window: "preferences-system-windows",
    window_new: "window-new",
    active_window: "active-window",
    layout: "preferences-desktop-display",
    workspaces: "workspaces",
    list: "view-list",
    scale: "zoom-fit-best",
    clipboard: "xclipboard",
    cassette: "media-tape",
    vinyl: "media-optical",
    tray: "tray",
    handheld: "handheld",
    maximize: "maximize",
    minimize: "minimize",
    restore: "restore",
    arrow_up: "arrow-up",
    cpu: "cpu",
    chip: "chip",
    cpu_sensor: "indicator-sensors-cpu",
    gpu: "gpu",
    video_card: "video-card",
    memory: "memory",
    ram: "ram",
    disk: "disk",
    drive: "drive-harddisk",
    temperature: "temperature",
    thermometer: "thermometer",
    text_x_generic: "text-x-generic",
    web_browser: "web-browser",
    application_x: "application-x-executable",
    waveform: "waveform",
    waveform_off: "waveform-off",
    unknown: "no-existe-este-icono",
    svg_extension: "settings.svg",
    uppercase: "NOTIFICATIONS"
}};

const resolution = {{}};
Object.keys(inputs).forEach((key) => {{
    const value = inputs[key];
    resolution[key] = {{
        pixel: pixel.pixelName(value),
        file: pixel.pixelFileName(value),
        known: pixel.known(value)
    }};
}});

const mappings = pixel.mappings();
const mappingResolution = {{}};
Object.keys(mappings).forEach((name) => {{
    mappingResolution[name] = {{
        pixel: pixel.pixelName(name),
        file: pixel.pixelFileName(name),
        expectedPixel: mappings[name]
    }};
}});

const lineAliases = lineCtx.aliases();
const aliasMismatches = [];
Object.keys(lineAliases).forEach((alias) => {{
    const expected = pixel.pixelFileName(lineCtx.lineName(alias));
    const actual = pixel.pixelFileName(alias);
    if (actual !== expected)
        aliasMismatches.push({{ alias, expected, actual }});
}});

const lineNames = lineCtx.names();
const fallbackLineNames = lineNames.filter((name) =>
    pixel.pixelFileName(name) === "");
const lineWithPixel = lineNames.filter((name) =>
    pixel.pixelFileName(name) !== "");

const barLineNamesList = [...barLineNames].filter((name) => name.length > 0);
const barUnresolved = barLineNamesList.filter((name) =>
    pixel.pixelFileName(name) === "");

const chromeNames = {json.dumps(chrome_names)};
const chromeUnresolved = chromeNames.filter((name) =>
    pixel.pixelFileName(name) === "");

const names = pixel.names();
const files = pixel.fileNames();
const entries = pixel.entries();
const mutatedEntries = pixel.entries();
mutatedEntries[0].file = "mutado.svg";
const mutatedNames = pixel.names();
mutatedNames.push("mutado");
const mutatedMappings = pixel.mappings();
mutatedMappings["mutado"] = "wifi";
const mutatedAliases = pixel.aliases();
mutatedAliases["mutado"] = "wifi";

console.log(JSON.stringify({{
    names,
    files,
    entries,
    resolution,
    mappings,
    mappingResolution,
    aliasMismatches,
    lineNames,
    fallbackLineNames,
    lineWithPixel,
    barLineNamesList,
    barUnresolved,
    chromeNames,
    chromeUnresolved,
    entriesAreCopies: pixel.entries()[0].file === entries[0].file,
    namesAreCopies: pixel.names().indexOf("mutado") === -1,
    mappingsAreCopies: pixel.mappings()["mutado"] === undefined,
    aliasesAreCopies: pixel.aliases()["mutado"] === undefined
}}));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return cast("dict[str, object]", json.loads(result.stdout))


def test_the_pixel_catalogue_matches_disk_and_schema(
    catalogue: dict[str, object]
) -> None:
    names = cast("list[str]", catalogue["names"])
    files = cast("list[str]", catalogue["files"])
    entries = cast("list[dict[str, str]]", catalogue["entries"])
    on_disk = sorted(path.name for path in svg_files())

    assert len(ORIGINAL_KABUTO_ICONS) == 77
    assert len(RECORD_ICONS) == 78
    assert len(entries) == len(ORIGINAL_KABUTO_ICONS) + len(RECORD_ICONS)
    assert len(files) == len(set(files)) == len(entries)
    assert sorted(files) == on_disk
    assert set(names) == ORIGINAL_KABUTO_ICONS | RECORD_ICONS
    assert ORIGINAL_KABUTO_ICONS.isdisjoint(RECORD_ICONS)
    for entry in entries:
        assert SVG_NAME.match(entry["file"]), entry["file"]
        assert entry["file"] == f"{entry['name']}.svg"
        assert entry["file"] in files
    assert names == [entry["name"] for entry in entries]


def test_the_pixel_catalogue_returns_copies(catalogue: dict[str, object]) -> None:
    assert catalogue["entriesAreCopies"] is True
    assert catalogue["namesAreCopies"] is True
    assert catalogue["mappingsAreCopies"] is True
    assert catalogue["aliasesAreCopies"] is True


def test_every_pixel_mapping_resolves_to_an_existing_file(
    catalogue: dict[str, object]
) -> None:
    mapping_resolution = cast("dict[str, dict[str, str]]", catalogue["mappingResolution"])
    assert mapping_resolution

    for name, resolved in mapping_resolution.items():
        assert resolved["pixel"] == resolved["expectedPixel"], name
        assert resolved["file"] == f"{resolved['expectedPixel']}.svg", name
        assert (PIXEL_DIR / resolved["file"]).is_file(), resolved["file"]


def test_semantic_aliases_resolve_like_line_icons(catalogue: dict[str, object]) -> None:
    assert catalogue["aliasMismatches"] == []


def test_shell_chrome_and_bar_names_all_resolve_to_pixel_icons(
    catalogue: dict[str, object]
) -> None:
    chrome_names = cast("list[str]", catalogue["chromeNames"])
    bar_names = cast("list[str]", catalogue["barLineNamesList"])

    assert len(chrome_names) >= 40
    assert {"settings", "wifi", "bluetooth", "window-new", "window"} <= set(
        chrome_names
    )
    assert catalogue["chromeUnresolved"] == []
    assert bar_names
    assert {"power", "settings", "battery-charging", "mic", "mic-muted"} <= set(
        bar_names
    )
    assert catalogue["barUnresolved"] == []


def test_pixel_aliases_and_redraws_map_to_the_expected_files(
    catalogue: dict[str, object]
) -> None:
    resolution = cast("dict[str, dict[str, object]]", catalogue["resolution"])

    expected = {
        "settings": "kabuto-settings.svg",
        "calendar": "calendar.svg",
        "notifications": "kabuto-bell.svg",
        "notification": "kabuto-bell.svg",
        "dnd": "kabuto-bell-off.svg",
        "notifications_disabled": "kabuto-bell-off.svg",
        "bell": "kabuto-bell.svg",
        "bell_off": "kabuto-bell-off.svg",
        "attach": "kabuto-attach.svg",
        "camera": "kabuto-camera.svg",
        "camera_off": "kabuto-camera-off.svg",
        "clock": "kabuto-clock.svg",
        "copy": "copy.svg",
        "pin": "pin.svg",
        "play": "play.svg",
        "pause": "pause.svg",
        "stop": "stop.svg",
        "trash": "trash.svg",
        "check": "check.svg",
        "chevron_up": "chevron-up.svg",
        "chevron_down": "chevron-down.svg",
        "chevron_left": "chevron-left.svg",
        "chevron_right": "chevron-right.svg",
        "search": "kabuto-search.svg",
        "lock": "lock.svg",
        "logout": "logout.svg",
        "folder": "folder.svg",
        "image": "image.svg",
        "wallpaper": "image.svg",
        "music": "music.svg",
        "mic": "kabuto-mic.svg",
        "mic_off": "kabuto-mic-off.svg",
        "volume": "kabuto-volume.svg",
        "volume_high": "kabuto-volume.svg",
        "volume_medium": "kabuto-volume.svg",
        "volume_low": "kabuto-volume.svg",
        "volume_muted": "kabuto-volume-mute.svg",
        "volume_muted_symbolic": "kabuto-volume-mute.svg",
        "volume_mute": "kabuto-volume-mute.svg",
        "eye": "kabuto-eye.svg",
        "eye_off": "kabuto-eye-off.svg",
        "user": "user.svg",
        "avatar": "user.svg",
        "users": "friends.svg",
        "friends": "friends.svg",
        "apps": "kabuto-apps.svg",
        "grid": "kabuto-apps.svg",
        "launcher": "kabuto-apps.svg",
        "home": "home.svg",
        "screenshot": "kabuto-camera.svg",
        "screen": "kabuto-screen.svg",
        "screen_off": "kabuto-screen-off.svg",
        "screen_share": "kabuto-screen-share.svg",
        "monitor": "kabuto-screen.svg",
        "code": "code.svg",
        "palette": "brush.svg",
        "gamepad": "gamepad.svg",
        "games": "gamepad.svg",
        "download": "download.svg",
        "update": "download.svg",
        "upload": "upload.svg",
        "edit": "kabuto-edit.svg",
        "emoji": "kabuto-emoji.svg",
        "plus": "plus.svg",
        "minus": "minus.svg",
        "close": "close.svg",
        "x": "close.svg",
        "refresh": "sync.svg",
        "sync": "sync.svg",
        "info": "info.svg",
        "help": "help.svg",
        "warning": "kabuto-warning.svg",
        "star": "star.svg",
        "heart": "heart.svg",
        "external": "external.svg",
        "headphones": "kabuto-headphones.svg",
        "headphones_off": "kabuto-headphones-off.svg",
        "keyboard": "keyboard.svg",
        "nightlight": "nightlight.svg",
        "wifi": "wifi.svg",
        "wifi_off": "wifi-off.svg",
        "wired": "wired.svg",
        "bluetooth": "bluetooth.svg",
        "bluetooth_off": "bluetooth-off.svg",
        "brightness": "brightness.svg",
        "battery": "battery-charging.svg",
        "battery_empty": "battery-empty.svg",
        "battery_low": "battery-low.svg",
        "battery_full": "battery-full.svg",
        "battery_good": "battery-good.svg",
        "charge": "battery-charging.svg",
        "saver": "saver.svg",
        "balanced": "balanced.svg",
        "performance": "performance.svg",
        "airplane": "airplane.svg",
        "power": "power.svg",
        "suspend": "suspend.svg",
        "reboot": "reboot.svg",
        "restart": "reboot.svg",
        "shutdown": "shutdown.svg",
        "record": "record.svg",
        "window": "window.svg",
        "window_new": "window.svg",
        "active_window": "active-window.svg",
        "layout": "layout.svg",
        "workspaces": "workspaces.svg",
        "list": "list.svg",
        "scale": "scale.svg",
        "clipboard": "clipboard.svg",
        "cassette": "cassette.svg",
        "vinyl": "vinyl.svg",
        "tray": "tray.svg",
        "handheld": "handheld.svg",
        "maximize": "maximize.svg",
        "minimize": "minimize.svg",
        "restore": "restore.svg",
        "arrow_up": "arrow-up.svg",
        "cpu": "cpu.svg",
        "chip": "cpu.svg",
        "cpu_sensor": "cpu.svg",
        "gpu": "cpu.svg",
        "video_card": "cpu.svg",
        "memory": "memory.svg",
        "ram": "memory.svg",
        "disk": "disk.svg",
        "drive": "disk.svg",
        "temperature": "temperature.svg",
        "thermometer": "temperature.svg",
        "text_x_generic": "file.svg",
        "web_browser": "globe.svg",
        "application_x": "kabuto-apps.svg",
        "waveform": "kabuto-waveform.svg",
        "waveform_off": "kabuto-waveform-off.svg",
        "svg_extension": "kabuto-settings.svg",
        "uppercase": "kabuto-bell.svg",
    }
    for key, filename in expected.items():
        entry = resolution[key]
        assert entry["file"] == filename, key
        assert entry["pixel"] == filename.removesuffix(".svg"), key
        assert entry["known"] is True, key

    unknown = resolution["unknown"]
    assert unknown["pixel"] == ""
    assert unknown["file"] == ""
    assert unknown["known"] is False


def test_every_line_icon_has_a_pixel_equivalent_and_unknowns_fall_back(
    catalogue: dict[str, object]
) -> None:
    resolution = cast("dict[str, dict[str, object]]", catalogue["resolution"])
    line_names = cast("list[str]", catalogue["lineNames"])
    fallback_line_names = cast("list[str]", catalogue["fallbackLineNames"])
    line_with_pixel = cast("list[str]", catalogue["lineWithPixel"])

    # Los huecos que antes caían al catálogo lineal tienen ya pixel propio.
    assert fallback_line_names == []
    assert sorted(line_with_pixel) == sorted(line_names)
    for line_name in (
        "keyboard",
        "nightlight",
        "wifi",
        "wifi-off",
        "wired",
        "bluetooth",
        "bluetooth-off",
        "battery",
        "battery-charging",
        "brightness",
        "power",
        "suspend",
        "reboot",
        "shutdown",
        "record",
        "maximize",
        "minimize",
        "restore",
        "window",
        "layout",
        "list",
        "scale",
        "clipboard",
        "cassette",
        "vinyl",
        "handheld",
        "airplane",
        "saver",
        "balanced",
        "performance",
        "settings",
        "notifications",
    ):
        assert line_name in line_with_pixel, line_name
        assert (LINE_DIR / f"{line_name}.svg").is_file(), line_name

    # Un nombre desconocido sigue devolviendo "" para que LineIcon use su
    # respaldo lineal o temático.
    unknown = resolution["unknown"]
    assert unknown["pixel"] == ""
    assert unknown["file"] == ""
    assert unknown["known"] is False


def test_the_license_and_readme_attribute_recore_apache() -> None:
    license_text = LICENSE_FILE.read_text(encoding="utf-8")
    assert "Apache License" in license_text
    assert "Version 2.0, January 2004" in license_text
    assert "TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION" in license_text

    readme = README_FILE.read_text(encoding="utf-8")
    assert "leriart/ReCord" in readme
    assert "Apache" in readme
    assert "2.0" in readme
    assert "16×16" in readme
    assert "assets/icons/line/" in readme
    for name in RECORD_ICONS:
        assert f"`{name}`" in readme, name


def test_original_kabuto_pixel_icons_are_attributed_as_gpl() -> None:
    readme = README_FILE.read_text(encoding="utf-8")
    assert "Originales de Kabuto (GPL-3.0)" in readme
    assert "GPL-3.0" in readme
    assert "Kabuto Shell" in readme
    assert "No proceden de" in readme
    assert "ReCord, Nerd Font, Lucide, Solar" in readme
    root_license = ROOT_LICENSE.read_text(encoding="utf-8")
    assert "GNU GENERAL PUBLIC LICENSE" in root_license
    assert "Version 3" in root_license

    for name in ORIGINAL_KABUTO_ICONS:
        assert f"`{name}`" in readme, name
        path = PIXEL_DIR / f"{name}.svg"
        assert path.is_file(), path.name
        raw = path.read_text(encoding="utf-8")
        assert "ReCord" not in raw
        assert "Apache" not in raw


def test_redrawn_recore_names_keep_apache_originals_and_new_kabuto_files() -> None:
    readme = README_FILE.read_text(encoding="utf-8")
    replaced = {
        name.removeprefix("kabuto-")
        for name in ORIGINAL_KABUTO_ICONS
        if name.startswith("kabuto-")
    }
    assert replaced
    for name in replaced:
        recore_file = PIXEL_DIR / f"{name}.svg"
        kabuto_file = PIXEL_DIR / f"kabuto-{name}.svg"
        assert recore_file.is_file(), recore_file.name
        assert kabuto_file.is_file(), kabuto_file.name
        assert name in RECORD_ICONS
        assert f"`kabuto-{name}`" in readme
    assert "Apache-2.0" in readme
    assert "prefijo `kabuto-`" in readme


@pytest.mark.parametrize("name", sorted(ORIGINAL_KABUTO_ICONS))
def test_original_kabuto_pixel_icons_use_strict_pixel_format(name: str) -> None:
    path = PIXEL_DIR / f"{name}.svg"
    raw = path.read_text(encoding="utf-8")
    assert raw.startswith(STRICT_PREFIX)
    assert raw.endswith("</g></svg>\n")
    assert "stroke" not in raw
    assert "stop-color" not in raw

    root = ET.fromstring(raw)  # noqa: S314 - archivo propio del repositorio
    tags = [element.tag.split("}", 1)[-1] for element in root.iter()]
    assert set(tags) == {"svg", "g", "rect"}
    rects = list(root.iter(f"{SVG_NS}rect"))
    assert rects
    coordinates: set[tuple[int, int]] = set()
    for rect in rects:
        assert set(rect.attrib) == {"x", "y", "width", "height"}
        assert rect.get("width") == "1"
        assert rect.get("height") == "1"
        x = int(rect.get("x") or "")
        y = int(rect.get("y") or "")
        assert 0 <= x < 16
        assert 0 <= y < 16
        coordinates.add((x, y))
    assert len(coordinates) == len(rects)


@pytest.mark.parametrize("path", svg_files(), ids=lambda path: path.stem)
def test_every_pixel_svg_uses_strict_pixel_format(path: Path) -> None:
    raw = path.read_text(encoding="utf-8")
    assert raw.startswith(STRICT_PREFIX), path.name
    assert raw.endswith("</g></svg>\n"), path.name
    assert "stroke" not in raw, path.name
    assert "stop-color" not in raw, path.name

    root = ET.fromstring(raw)  # noqa: S314 - archivo propio del repositorio
    assert root.tag == f"{SVG_NS}svg"
    assert root.get("viewBox") == "0 0 16 16"
    assert root.get("shape-rendering") == "crispEdges"
    tags = [element.tag.split("}", 1)[-1] for element in root.iter()]
    assert set(tags) == {"svg", "g", "rect"}, path.name
    group = root.find(f"{SVG_NS}g")
    assert group is not None
    assert group.get("fill") == "#fff"

    rects = list(root.iter(f"{SVG_NS}rect"))
    assert rects
    coordinates: set[tuple[int, int]] = set()
    for rect in rects:
        assert set(rect.attrib) == {"x", "y", "width", "height"}
        assert rect.get("width") == "1"
        assert rect.get("height") == "1"
        x = int(rect.get("x") or "")
        y = int(rect.get("y") or "")
        assert 0 <= x < 16 and 0 <= y < 16
        coordinates.add((x, y))
    assert len(coordinates) == len(rects)


def test_original_kabuto_pixel_icons_are_centered_with_margin() -> None:
    for name in sorted(ORIGINAL_KABUTO_ICONS):
        root = ET.fromstring(  # noqa: S314 - archivo propio del repositorio
            (PIXEL_DIR / f"{name}.svg").read_text(encoding="utf-8")
        )
        points = [
            (int(rect.get("x") or ""), int(rect.get("y") or ""))
            for rect in root.iter(f"{SVG_NS}rect")
        ]
        xs = [point[0] for point in points]
        ys = [point[1] for point in points]
        min_x, max_x = min(xs), max(xs)
        min_y, max_y = min(ys), max(ys)
        assert min_x >= 1 and min_y >= 1, name
        assert max_x <= 14 and max_y <= 14, name
        center_x = (min_x + max_x + 1) / 2
        center_y = (min_y + max_y + 1) / 2
        assert abs(center_x - 8.0) <= 1.0, (name, center_x)
        assert abs(center_y - 8.0) <= 1.0, (name, center_y)


def test_pixel_icon_art_is_unique_across_the_catalogue() -> None:
    matrices: dict[frozenset[tuple[int, int]], str] = {}
    for path in svg_files():
        root = ET.fromstring(  # noqa: S314 - archivo propio del repositorio
            path.read_text(encoding="utf-8")
        )
        matrix = frozenset(
            (int(rect.get("x") or ""), int(rect.get("y") or ""))
            for rect in root.iter(f"{SVG_NS}rect")
        )
        assert matrix
        assert matrix not in matrices, f"{path.stem} duplica {matrices[matrix]}"
        matrices[matrix] = path.stem


@pytest.mark.parametrize("path", svg_files(), ids=lambda path: path.stem)
def test_every_pixel_svg_is_white_art_on_the_16_grid(path: Path) -> None:
    raw = path.read_text(encoding="utf-8")
    assert "http://www.w3.org/2000/svg" in raw
    assert 'shape-rendering="crispEdges"' in raw

    root = ET.fromstring(raw)  # noqa: S314 - archivo propio del repositorio
    assert root.tag == f"{SVG_NS}svg"
    assert root.get("viewBox") == "0 0 16 16"
    assert not DARK_HEX.search(raw), f"{path.name}: color oscuro fijo"

    rect_count = 0
    for element in root.iter():
        local = element.tag.split("}", 1)[-1]
        assert local not in FORBIDDEN_TAGS, f"{path.name}: {local} no permitido"
        for attribute in ("opacity", "fill-opacity", "stroke-opacity", "style"):
            assert element.get(attribute) is None, f"{path.name}: {attribute}"
        fill = element.get("fill")
        if fill is not None:
            assert fill.lower() in {"#fff", "#ffffff", "white", "none"}, (
                f"{path.name}: relleno {fill}"
            )
        if local == "rect":
            rect_count += 1
            assert element.get("fill") in (None, "#fff", "#ffffff", "white")

    assert rect_count > 0, f"{path.name} no dibuja nada"
    assert "linearGradient" not in raw
    assert "radialGradient" not in raw


def test_pixel_set_excludes_brands_and_chat_glyphs() -> None:
    stems = {path.stem for path in svg_files()}
    for discarded in (
        "discord",
        "github",
        "logo",
        "send",
        "thread",
        "forum",
        "sticker",
        "gif",
    ):
        assert discarded not in stems, discarded


def test_line_icon_picks_pixel_style_with_line_fallback() -> None:
    contents = LINE_ICON_QML.read_text(encoding="utf-8")

    assert 'import "LineIcons.js" as LineIcons' in contents
    assert 'import "PixelIcons.js" as PixelIcons' in contents
    assert "property string name" in contents
    assert "property color color: Theme.iconTint" in contents
    assert "property int size:" in contents
    assert "LineIcons.fileName(" in contents
    assert "PixelIcons.pixelFileName(root.name)" in contents
    assert "Theme.iconStyle" in contents
    assert '"pixel"' in contents
    assert "assets/icons/pixel/" in contents
    assert "assets/icons/line/" in contents
    assert "Qt.resolvedUrl(" in contents
    assert "MultiEffect {" in contents
    assert "colorization: 1.0" in contents
    assert "colorizationColor: root.color" in contents
    assert "Image.PreserveAspectFit" in contents
    assert "effectiveSource" in contents
    assert "available: root.lineAvailable || root.pixelAvailable" in contents
    assert "QtQuick.Controls" not in contents

    # Una única Image alterna entre pixel (rejilla nativa 16, smooth
    # desactivado) y lineal (tamaño físico con escala de sesión, smooth
    # activo); así cada LineIcon no instancia dos capas offscreen. Sin
    # mipmap en ambos: el sourceSize ya es el tamaño pintado y mipmap
    # excluiría la textura del atlas, rompiendo el batching en barra/dock.
    image = contents[contents.index("Image {"):]
    assert "source: root.color.a > 0 ? root.effectiveSource : \"\"" in image
    assert "sourceSize.width: root.usePixel ? 16 : root.linePixelSize" in image
    assert "sourceSize.height: root.usePixel ? 16 : root.linePixelSize" in image
    assert "smooth: !root.usePixel" in image
    assert "mipmap: false" in image
    assert "mipmap: !root.usePixel" not in contents
    assert "ShellLayout.shellScale" in contents
    assert "sourceSize.width: root.usePixel ? 16 : root.linePixelSize" in image
    assert contents.count("Image {") == 1
    assert contents.count("MultiEffect {") == 1
    assert "Loader {" not in contents
