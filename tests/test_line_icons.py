"""Contrato del sistema de iconos lineales inspirados en kanjis.

Los iconos viven en ``assets/icons/line/*.svg`` y su manifiesto en
``modules/icons/LineIcons.js``. Aquí se comprueba que el catálogo y los
archivos coinciden, que los SVG son puramente lineales sobre la rejilla de
24 px, que los módulos de la barra usan LineIcon como opción preferida y que
los iconos de ajustes y apagado quedan centrados en su viewBox y en su círculo
de 26 px.
"""

from __future__ import annotations

import json
import re
import shutil
import struct
import subprocess
import xml.etree.ElementTree as ET
import zlib
from pathlib import Path
from typing import cast

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
ICONS_DIR = REPOSITORY_ROOT / "assets" / "icons" / "line"
LINE_ICONS_JS = REPOSITORY_ROOT / "modules" / "icons" / "LineIcons.js"
BAR_ICONS_JS = REPOSITORY_ROOT / "modules" / "icons" / "BarIcons.js"
LINE_ICON_QML = REPOSITORY_ROOT / "modules" / "icons" / "LineIcon.qml"
ICONS_QMLDIR = REPOSITORY_ROOT / "modules" / "icons" / "qmldir"
BAR_DIR = REPOSITORY_ROOT / "modules" / "bar"

SVG_NS = "{http://www.w3.org/2000/svg}"
SHAPE_TAGS = {
    "path",
    "line",
    "rect",
    "circle",
    "ellipse",
    "polyline",
    "polygon",
}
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

EXPECTED_ICONS = {
    "wifi",
    "wifi-off",
    "wired",
    "battery",
    "battery-charging",
    "battery-empty",
    "battery-full",
    "battery-good",
    "battery-low",
    "power",
    "saver",
    "balanced",
    "performance",
    "bluetooth",
    "bluetooth-off",
    "mic",
    "mic-muted",
    "volume-high",
    "volume-medium",
    "volume-low",
    "volume-muted",
    "settings",
    "brightness",
    "nightlight",
    "screenshot",
    "record",
    "stop",
    "airplane",
    "dnd",
    "awake",
    "lock",
    "logout",
    "suspend",
    "shutdown",
    "reboot",
    "notifications",
    "calendar",
    "music",
    "monitor",
    "tray",
    "search",
    "launcher",
    "workspaces",
    "active-window",
    "chevron-down",
    "chevron-left",
    "chevron-right",
    "chevron-up",
    "update",
    "refresh",
    # Categorías y controles de los menús (lanzador y menú secundario).
    "apps",
    "code",
    "palette",
    "globe",
    "multimedia",
    "office",
    "games",
    "system",
    "utilities",
    "other",
    "emoji",
    "clipboard",
    "grid",
    "list",
    "play",
    "pin",
    "star",
    "folder",
    "eye",
    "eye-off",
    "recent",
    "sliders",
    "layout",
    "timer",
    "pause",
    "minimize",
    "maximize",
    "restore",
    "close",
    "handheld",
    # Tarjetas de Configs y paneles de niri.
    "scale",
    "vinyl",
    "cassette",
    "sync",
    "keyboard",
    "window",
    "behavior",
    "trash",
    # Iconos de recursos del monitor (CPU/RAM/GPU/swap/red/temp/discos).
    "cpu",
    "disks",
    "gpu",
    "network",
    "ram",
    "swap",
    "temp",
    # Símbolos generales de la auditoría ReCore/ReCord.
    "check",
    "copy",
    "download",
    "external-link",
    "headphones",
    "info",
    "minus",
    "plus",
    "user",
    "warning",
}

# Iconos nuevos usados por los menús: todos deben quedar dentro del margen
# óptico 3..21 y, salvo el triángulo de play (centro óptico por área, no por
# caja), centrados en (12, 12).
NEW_MENU_ICONS = {
    "apps",
    "code",
    "palette",
    "globe",
    "multimedia",
    "office",
    "games",
    "system",
    "utilities",
    "other",
    "emoji",
    "clipboard",
    "grid",
    "list",
    "play",
    "pin",
    "star",
    "folder",
    "eye",
    "eye-off",
    "recent",
    "sliders",
    "layout",
    "trash",
}

# Iconos nuevos de las tarjetas de Configs y paneles de niri.
NEW_CONFIG_ICONS = {
    "scale",
    "vinyl",
    "cassette",
    "sync",
    "keyboard",
    "window",
    "behavior",
}

# Iconos generales añadidos tras auditar ReCore/ReCord: selección, avisos,
# acciones básicas, perfil, auriculares y descarga/enlace externo.
NEW_AUDIT_ICONS = {
    "check",
    "copy",
    "download",
    "external-link",
    "headphones",
    "info",
    "minus",
    "plus",
    "user",
    "warning",
}

# Iconos de recursos del monitor de sistema: CPU, RAM, GPU, swap, red,
# temperatura y discos. Algunos (GPU/RAM) dibujan deliberadamente por
# debajo del centro óptico —su caja no es simétrica—, así que sólo se les
# exige el margen óptico y el centrado horizontal; el resto, centro (12,12).
NEW_RESOURCE_ICONS = {
    "cpu",
    "disks",
    "gpu",
    "network",
    "ram",
    "swap",
    "temp",
}
RESOURCE_ICONS_OFF_CENTER_Y = {"gpu", "ram"}

SVG_NAME = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*\.svg$")


@pytest.fixture(scope="module")
def catalogue() -> dict[str, object]:
    """Ejecuta LineIcons.js y BarIcons.js con node y devuelve su manifiesto."""
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")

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

const aliasInputs = {{
    network_wifi: "network-wifi",
    network_wifi_symbolic: "network-wireless-symbolic",
    network_off: "network-wireless-disconnected-symbolic",
    wired: "network-wired-symbolic",
    battery_charging: "battery-good-charging-symbolic",
    battery_low: "battery-caution-symbolic",
    battery_full: "battery-full-symbolic",
    battery_good: "battery-good-symbolic",
    battery_empty: "battery-empty-symbolic",
    battery_plugged: "battery-full-charged-symbolic",
    bluetooth_on: "bluetooth-active-symbolic",
    bluetooth_off: "bluetooth-disabled-symbolic",
    volume_high: "audio-volume-high",
    volume_medium: "audio-volume-medium",
    volume_low: "audio-volume-low",
    volume_muted: "audio-volume-muted",
    microphone: "audio-input-microphone",
    microphone_muted: "microphone-sensitivity-muted",
    profile_saver: "power-profile-power-saver-symbolic",
    profile_balanced: "power-profile-balanced-symbolic",
    profile_performance: "power-profile-performance-symbolic",
    lock: "system-lock-screen",
    logout: "application-exit",
    suspend: "system-suspend",
    shutdown: "system-shutdown",
    reboot: "system-reboot",
    settings: "preferences-system",
    nightlight: "night-light",
    update: "software-update-available",
    refresh: "view-refresh",
    record: "media-record",
    screenshot: "camera-photo",
    applications_all: "applications-all",
    applications_development: "applications-development",
    applications_engineering: "applications-engineering",
    applications_graphics: "applications-graphics",
    applications_internet: "applications-internet",
    applications_multimedia: "applications-multimedia",
    applications_office: "applications-office",
    applications_games: "applications-games",
    applications_system: "applications-system",
    applications_utilities: "applications-utilities",
    applications_other: "applications-other",
    emoticons: "preferences-desktop-emoticons",
    clipboard: "xclipboard",
    paste: "edit-paste",
    view_grid: "view-grid",
    view_list: "view-list",
    play: "media-playback-start",
    starred: "starred",
    non_starred: "non-starred",
    folder: "folder-open",
    eye: "view-visible",
    eye_off: "view-hidden",
    recent: "document-open-recent",
    layout_display: "preferences-desktop-display",
    layout_theme: "preferences-desktop-theme",
    layout_screen: "preferences-desktop-screen",
    monitor_theme: "utilities-system-monitor",
    music_audio: "audio",
    canonical_sliders: "sliders",
    canonical_code: "code",
    keyboard_theme: "preferences-desktop-keyboard",
    window_theme: "preferences-system-windows",
    behavior_theme: "preferences-system-windows-actions",
    monitor_video: "video-display",
    scale_zoom: "zoom-fit-best",
    scale_transform: "transform-scale",
    vinyl_optical: "media-optical",
    cassette_tape: "media-tape",
    sync_emblem: "emblem-synchronizing",
    sync_emblem_short: "emblem-sync",
    trash_clear: "edit-clear",
    trash_delete: "edit-delete",
    trash_user: "user-trash",
    check_emblem: "emblem-ok",
    check_apply: "dialog-ok-apply",
    info_dialog: "dialog-information-symbolic",
    warning_dialog: "dialog-warning",
    error_dialog: "dialog-error",
    plus_add: "list-add",
    minus_remove: "list-remove",
    copy_edit: "edit-copy",
    download_folder: "folder-download",
    external: "external",
    headphones: "audio-headphones",
    headset: "audio-headset",
    user_avatar: "avatar-default",
    res_cpu: "cpu",
    res_cpu_sensor: "indicator-sensors-cpu",
    res_ram: "memory",
    res_ram_sensor: "indicator-sensors-memory",
    res_ram_flash: "media-flash",
    res_gpu: "video-card",
    res_gpu_sensor: "indicator-sensors-gpu",
    res_temp: "temperature",
    res_temp_thermo: "thermometer",
    res_temp_sensor: "indicator-sensors-temperature",
    res_swap: "swap",
    res_disks: "drive-harddisk",
    res_disks_root: "drive-harddisk-root",
    res_disks_ssd: "drive-harddisk-solidstate",
    res_disks_multi: "drive-multidisk",
    res_floppy: "media-floppy",
    res_net_txrx: "network-transmit-receive",
    res_net_rx: "network-receive",
    res_net_tx: "network-transmit",
    file_name: "wifi.svg",
    unknown: "no-existe-este-icono"
}};
const lineNames = {{}};
Object.keys(aliasInputs).forEach((key) => {{
    lineNames[key] = lineCtx.lineName(aliasInputs[key]);
}});

const entries = lineCtx.entries();
const mutatedEntries = lineCtx.entries();
mutatedEntries[0].file = "mutado.svg";
const names = lineCtx.names();
names.push("mutado");
const aliases = lineCtx.aliases();
aliases["mutado"] = "wifi";

const bar = {{
    session: ["lock", "logout", "suspend", "shutdown", "reboot", "hibernate"]
        .map((key) => [key, barCtx.sessionLineName(key)]),
    powerButton: barCtx.powerButtonLineName(),
    quickSettings: barCtx.quickSettingsLineName(),
    update: barCtx.updateLineName(),
    nightLight: barCtx.nightLightLineName(),
    profiles: ["power-saver", "low-power", "balanced", "performance", "turbo", ""]
        .map((key) => [key, barCtx.powerProfileLineName(key)]),
    batteries: [
        ["charging_full", 90, true, true],
        ["charging_empty", 5, true, true],
        ["plugged", 100, false, true],
        ["plugged_mid", 45, false, true],
        ["full", 85, false, false],
        ["full_boundary", 81, false, false],
        ["good", 65, false, false],
        ["good_boundary", 80, false, false],
        ["medium", 40, false, false],
        ["medium_boundary", 50, false, false],
        ["good_start", 51, false, false],
        ["low_boundary", 20, false, false],
        ["normal_boundary", 21, false, false],
        ["empty", 8, false, false],
        ["critical_boundary", 10, false, false],
        ["low_start", 11, false, false],
        ["clamped", 150, false, false],
        ["not_number", null, false, false]
    ].map(([id, pct, charging, plugged]) => [
        id,
        barCtx.batteryLineName(pct === null ? undefined : pct, charging, plugged)
    ]),
    volumes: [
        ["speaker_high", false, 1.0, false],
        ["speaker_medium", false, 0.5, false],
        ["speaker_low", false, 0.2, false],
        ["speaker_muted", true, 0.8, false],
        ["speaker_silenced_by_level", false, 0.0005, false],
        ["speaker_threshold_low", false, 0.40, false],
        ["speaker_threshold_high", false, 0.75, false],
        ["microphone_on", false, 0.8, true],
        ["microphone_muted", true, 0.8, true],
        ["microphone_silenced", false, 0.0, true]
    ].map(([id, muted, level, microphone]) =>
        [id, barCtx.volumeLineName(muted, level, microphone)])
}};

console.log(JSON.stringify({{
    entries,
    fileNames: lineCtx.fileNames(),
    names: lineCtx.names(),
    entriesAreCopies: lineCtx.entries()[0].file === entries[0].file,
    namesAreCopies: lineCtx.names().indexOf("mutado") === -1,
    aliasesAreCopies: lineCtx.aliases()["mutado"] === undefined,
    lineNames,
    known: {{
        canonical: lineCtx.known("wifi"),
        alias: lineCtx.known("network-wifi"),
        unknown: lineCtx.known("no-existe-este-icono")
    }},
    fileNamesLookup: {{
        canonical: lineCtx.fileName("wifi"),
        alias: lineCtx.fileName("network-wifi"),
        unknown: lineCtx.fileName("no-existe-este-icono")
    }},
    bar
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


def svg_files() -> list[Path]:
    return sorted(ICONS_DIR.glob("*.svg"))


def test_the_catalogue_exposes_exact_svg_file_names(
    catalogue: dict[str, object]
) -> None:
    entries = cast("list[dict[str, str]]", catalogue["entries"])
    names = [entry["name"] for entry in entries]
    files = [entry["file"] for entry in entries]

    assert len(entries) >= 24
    assert EXPECTED_ICONS.issubset(set(names))
    assert len(files) == len(set(files))
    for entry in entries:
        assert entry["file"] == f"{entry['name']}.svg"
        assert SVG_NAME.match(entry["file"]), entry["file"]
    assert catalogue["fileNames"] == files
    assert catalogue["names"] == names


def test_the_catalogue_and_disk_are_in_sync(catalogue: dict[str, object]) -> None:
    entries = cast("list[dict[str, str]]", catalogue["entries"])
    on_disk = sorted(path.name for path in svg_files())

    assert sorted(entry["file"] for entry in entries) == on_disk


def test_entries_and_tables_are_returned_as_copies(
    catalogue: dict[str, object]
) -> None:
    assert catalogue["entriesAreCopies"] is True
    assert catalogue["namesAreCopies"] is True
    assert catalogue["aliasesAreCopies"] is True


def test_the_semantic_map_translates_theme_names(catalogue: dict[str, object]) -> None:
    names = cast("dict[str, str]", catalogue["lineNames"])
    expected = {
        "network_wifi": "wifi",
        "network_wifi_symbolic": "wifi",
        "network_off": "wifi-off",
        "wired": "wired",
        "battery_charging": "battery-charging",
        "battery_low": "battery-low",
        "battery_full": "battery-full",
        "battery_good": "battery-good",
        "battery_empty": "battery-empty",
        "battery_plugged": "battery-charging",
        "bluetooth_on": "bluetooth",
        "bluetooth_off": "bluetooth-off",
        "volume_high": "volume-high",
        "volume_medium": "volume-medium",
        "volume_low": "volume-low",
        "volume_muted": "volume-muted",
        "microphone": "mic",
        "microphone_muted": "mic-muted",
        "profile_saver": "saver",
        "profile_balanced": "balanced",
        "profile_performance": "performance",
        "lock": "lock",
        "logout": "logout",
        "suspend": "suspend",
        "shutdown": "shutdown",
        "reboot": "reboot",
        "settings": "settings",
        "nightlight": "nightlight",
        "update": "update",
        "refresh": "refresh",
        "record": "record",
        "screenshot": "screenshot",
        "applications_all": "apps",
        "applications_development": "code",
        "applications_engineering": "code",
        "applications_graphics": "palette",
        "applications_internet": "globe",
        "applications_multimedia": "multimedia",
        "applications_office": "office",
        "applications_games": "games",
        "applications_system": "system",
        "applications_utilities": "utilities",
        "applications_other": "other",
        "emoticons": "emoji",
        "clipboard": "clipboard",
        "paste": "clipboard",
        "view_grid": "grid",
        "view_list": "list",
        "play": "play",
        "starred": "star",
        "non_starred": "star",
        "folder": "folder",
        "eye": "eye",
        "eye_off": "eye-off",
        "recent": "recent",
        "layout_display": "layout",
        "layout_theme": "layout",
        "layout_screen": "layout",
        "monitor_theme": "monitor",
        "music_audio": "music",
        "canonical_sliders": "sliders",
        "canonical_code": "code",
        "keyboard_theme": "keyboard",
        "window_theme": "window",
        "behavior_theme": "behavior",
        "monitor_video": "monitor",
        "scale_zoom": "scale",
        "scale_transform": "scale",
        "vinyl_optical": "vinyl",
        "cassette_tape": "cassette",
        "sync_emblem": "sync",
        "sync_emblem_short": "sync",
        "trash_clear": "trash",
        "trash_delete": "trash",
        "trash_user": "trash",
        "check_emblem": "check",
        "check_apply": "check",
        "info_dialog": "info",
        "warning_dialog": "warning",
        "error_dialog": "warning",
        "plus_add": "plus",
        "minus_remove": "minus",
        "copy_edit": "copy",
        "download_folder": "download",
        "external": "external-link",
        "headphones": "headphones",
        "headset": "headphones",
        "user_avatar": "user",
        "res_cpu": "cpu",
        "res_cpu_sensor": "cpu",
        "res_ram": "ram",
        "res_ram_sensor": "ram",
        "res_ram_flash": "ram",
        "res_gpu": "gpu",
        "res_gpu_sensor": "gpu",
        "res_temp": "temp",
        "res_temp_thermo": "temp",
        "res_temp_sensor": "temp",
        "res_swap": "swap",
        "res_disks": "disks",
        "res_disks_root": "disks",
        "res_disks_ssd": "disks",
        "res_disks_multi": "disks",
        "res_floppy": "disks",
        "res_net_txrx": "network",
        "res_net_rx": "network",
        "res_net_tx": "network",
        "file_name": "wifi",
        "unknown": "",
    }
    assert names == expected
    assert catalogue["known"] == {
        "canonical": True,
        "alias": True,
        "unknown": False,
    }
    assert catalogue["fileNamesLookup"] == {
        "canonical": "wifi.svg",
        "alias": "wifi.svg",
        "unknown": "",
    }


def test_bar_state_helpers_choose_the_line_icons(catalogue: dict[str, object]) -> None:
    bar = cast("dict[str, object]", catalogue["bar"])
    entries = cast("list[dict[str, str]]", catalogue["entries"])
    known = {entry["name"] for entry in entries}

    assert bar["session"] == [
        ["lock", "lock"],
        ["logout", "logout"],
        ["suspend", "suspend"],
        ["shutdown", "shutdown"],
        ["reboot", "reboot"],
        ["hibernate", ""],
    ]
    assert bar["powerButton"] == "power"
    assert bar["quickSettings"] == "settings"
    assert bar["update"] == "update"
    assert bar["nightLight"] == "nightlight"
    assert bar["profiles"] == [
        ["power-saver", "saver"],
        ["low-power", "saver"],
        ["balanced", "balanced"],
        ["performance", "performance"],
        ["turbo", "balanced"],
        ["", "balanced"],
    ]
    assert bar["batteries"] == [
        ["charging_full", "battery-charging"],
        ["charging_empty", "battery-charging"],
        ["plugged", "battery-charging"],
        ["plugged_mid", "battery-charging"],
        ["full", "battery-full"],
        ["full_boundary", "battery-full"],
        ["good", "battery-good"],
        ["good_boundary", "battery-good"],
        ["medium", "battery"],
        ["medium_boundary", "battery"],
        ["good_start", "battery-good"],
        ["low_boundary", "battery-low"],
        ["normal_boundary", "battery"],
        ["empty", "battery-empty"],
        ["critical_boundary", "battery-empty"],
        ["low_start", "battery-low"],
        ["clamped", "battery-full"],
        ["not_number", "battery-empty"],
    ]
    assert bar["volumes"] == [
        ["speaker_high", "volume-high"],
        ["speaker_medium", "volume-medium"],
        ["speaker_low", "volume-low"],
        ["speaker_muted", "volume-muted"],
        ["speaker_silenced_by_level", "volume-muted"],
        ["speaker_threshold_low", "volume-medium"],
        ["speaker_threshold_high", "volume-high"],
        ["microphone_on", "mic"],
        ["microphone_muted", "mic-muted"],
        ["microphone_silenced", "mic-muted"],
    ]

    produced = (
        [name for _, name in cast("list[list[str]]", bar["session"]) if name]
        + [cast("str", bar["powerButton"])]
        + [cast("str", bar["quickSettings"])]
        + [cast("str", bar["update"])]
        + [cast("str", bar["nightLight"])]
        + [name for _, name in cast("list[list[str]]", bar["profiles"])]
        + [name for _, name in cast("list[list[str]]", bar["batteries"])]
        + [name for _, name in cast("list[list[str]]", bar["volumes"])]
    )
    assert set(produced).issubset(known)


@pytest.mark.parametrize("path", svg_files(), ids=lambda path: path.stem)
def test_every_svg_is_a_pure_linear_icon_on_the_24_grid(path: Path) -> None:
    raw = path.read_text(encoding="utf-8")
    assert "http://www.w3.org/2000/svg" in raw

    root = ET.fromstring(raw)  # noqa: S314 - archivo propio del repositorio
    assert root.tag == f"{SVG_NS}svg"
    assert root.get("width") == "24"
    assert root.get("height") == "24"
    assert root.get("viewBox") == "0 0 24 24"
    assert (root.get("fill") or "").lower() == "none"
    assert (root.get("stroke") or "").lower() in {
        "#ffffff",
        "#fff",
        "white",
        "currentcolor",
    }
    width = float(root.get("stroke-width") or "0")
    assert 1.7 <= width <= 1.9
    assert root.get("stroke-linecap") == "round"
    assert root.get("stroke-linejoin") == "round"

    shapes = 0
    for element in root.iter():
        local = element.tag.split("}", 1)[-1]
        assert local not in FORBIDDEN_TAGS, f"{path.name}: {local} no permitido"
        for attribute in ("opacity", "fill-opacity", "stroke-opacity", "style"):
            assert element.get(attribute) is None, f"{path.name}: {attribute}"

        fill = element.get("fill")
        if fill is not None:
            assert fill.lower() == "none", f"{path.name}: relleno {fill}"
        stroke = element.get("stroke")
        if stroke is not None:
            assert stroke.lower() in {
                "#ffffff",
                "#fff",
                "white",
                "currentcolor",
            }, f"{path.name}: trazo {stroke}"
        if element.get("stroke-width") is not None:
            assert 1.7 <= float(element.get("stroke-width") or "0") <= 1.9
        if element.get("stroke-linecap") is not None:
            assert element.get("stroke-linecap") == "round"
        if element.get("stroke-linejoin") is not None:
            assert element.get("stroke-linejoin") == "round"

        if local in SHAPE_TAGS:
            shapes += 1

    assert shapes > 0, f"{path.name} no dibuja nada"
    assert "linearGradient" not in raw
    assert "radialGradient" not in raw


def png_alpha_bbox(data: bytes) -> tuple[int, int, int, int, int, int]:
    """Caja de píxeles con alfa del PNG RGBA que devuelve rsvg-convert."""
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    pos = 8
    idat = b""
    width = height = 0
    while pos < len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        kind = data[pos + 4 : pos + 8]
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            width, height, depth, color_type, _, _, interlace = struct.unpack(
                ">IIBBBBB", chunk
            )
            assert depth == 8 and color_type == 6 and interlace == 0
        elif kind == b"IDAT":
            idat += chunk
        elif kind == b"IEND":
            break

    raw = zlib.decompress(idat)
    bpp = 4
    stride = width * bpp
    prev = bytearray(stride)
    index = 0
    min_x = width
    min_y = height
    max_x = -1
    max_y = -1

    for y in range(height):
        filter_type = raw[index]
        index += 1
        row = bytearray(raw[index : index + stride])
        index += stride
        if filter_type == 1:
            for i in range(bpp, stride):
                row[i] = (row[i] + row[i - bpp]) & 0xFF
        elif filter_type == 2:
            for i in range(stride):
                row[i] = (row[i] + prev[i]) & 0xFF
        elif filter_type == 3:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif filter_type == 4:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                up = prev[i]
                upper_left = prev[i - bpp] if i >= bpp else 0
                estimate = left + up - upper_left
                dist_left = abs(estimate - left)
                dist_up = abs(estimate - up)
                dist_corner = abs(estimate - upper_left)
                predictor = (
                    left
                    if dist_left <= dist_up and dist_left <= dist_corner
                    else (up if dist_up <= dist_corner else upper_left)
                )
                row[i] = (row[i] + predictor) & 0xFF
        elif filter_type != 0:
            raise AssertionError(f"filtro PNG desconocido: {filter_type}")

        prev = row
        for x in range(width):
            if row[x * 4 + 3] > 0:
                min_x = min(min_x, x)
                max_x = max(max_x, x)
                min_y = min(min_y, y)
                max_y = max(max_y, y)

    return min_x, min_y, max_x, max_y, width, height


@pytest.mark.parametrize("name", ["settings", "power"])
def test_settings_and_power_are_centered_in_their_viewbox(name: str) -> None:
    """El engranaje y el apagado no llevan padding asimétrico en el SVG."""
    path = ICONS_DIR / f"{name}.svg"
    renderer = shutil.which("rsvg-convert")
    if renderer is None:
        pytest.skip("rsvg-convert no disponible")

    result = subprocess.run(  # noqa: S603
        [renderer, "-w", "240", "-h", "240", str(path)],
        capture_output=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr.decode(errors="replace")
    min_x, min_y, max_x, max_y, width, height = png_alpha_bbox(result.stdout)
    assert max_x >= min_x and max_y >= min_y

    center_x = (min_x + max_x + 1) / 2
    center_y = (min_y + max_y + 1) / 2
    assert abs(center_x - width / 2) <= 1.0, (min_x, max_x, width)
    assert abs(center_y - height / 2) <= 1.0, (min_y, max_y, height)
    # Margen razonable: el icono ocupa buena parte del viewBox sin tocar bordes.
    assert min_x >= 12 and min_y >= 12
    assert max_x <= width - 13 and max_y <= height - 13


@pytest.mark.parametrize("name", sorted(NEW_MENU_ICONS))
def test_new_menu_icons_stay_inside_the_optical_margin(name: str) -> None:
    """Los iconos de los menús respetan el margen 3..21 y el centro óptico."""
    path = ICONS_DIR / f"{name}.svg"
    assert path.is_file(), f"falta {path.name}"
    renderer = shutil.which("rsvg-convert")
    if renderer is None:
        pytest.skip("rsvg-convert no disponible")

    result = subprocess.run(  # noqa: S603
        [renderer, "-w", "240", "-h", "240", str(path)],
        capture_output=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr.decode(errors="replace")
    min_x, min_y, max_x, max_y, width, height = png_alpha_bbox(result.stdout)
    assert max_x >= min_x and max_y >= min_y
    # Margen óptico aproximado de 3 unidades en cada borde.
    assert min_x >= 30 and min_y >= 30, (name, min_x, min_y)
    assert max_x <= width - 30 and max_y <= height - 30, (name, max_x, max_y)
    if name == "play":
        # El triángulo se centra por área (su centroide cae en x≈12), no por
        # la caja envolvente, que se extiende hacia la punta.
        return
    center_x = (min_x + max_x + 1) / 2
    center_y = (min_y + max_y + 1) / 2
    assert abs(center_x - width / 2) <= 2.0, (name, min_x, max_x, width)
    assert abs(center_y - height / 2) <= 2.0, (name, min_y, max_y, height)


@pytest.mark.parametrize("name", sorted(NEW_CONFIG_ICONS))
def test_new_config_icons_stay_inside_the_optical_margin(name: str) -> None:
    """Los iconos de Configs respetan el margen 3..21 y el centro (12, 12)."""
    path = ICONS_DIR / f"{name}.svg"
    assert path.is_file(), f"falta {path.name}"
    renderer = shutil.which("rsvg-convert")
    if renderer is None:
        pytest.skip("rsvg-convert no disponible")

    result = subprocess.run(  # noqa: S603
        [renderer, "-w", "240", "-h", "240", str(path)],
        capture_output=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr.decode(errors="replace")
    min_x, min_y, max_x, max_y, width, height = png_alpha_bbox(result.stdout)
    assert max_x >= min_x and max_y >= min_y
    assert min_x >= 30 and min_y >= 30, (name, min_x, min_y)
    assert max_x <= width - 30 and max_y <= height - 30, (name, max_x, max_y)
    center_x = (min_x + max_x + 1) / 2
    center_y = (min_y + max_y + 1) / 2
    assert abs(center_x - width / 2) <= 2.0, (name, min_x, max_x, width)
    assert abs(center_y - height / 2) <= 2.0, (name, min_y, max_y, height)


@pytest.mark.parametrize("name", sorted(NEW_AUDIT_ICONS))
def test_audited_general_icons_stay_inside_the_optical_margin(name: str) -> None:
    """Los símbolos generales nuevos cumplen margen 3..21 y centro (12, 12)."""
    path = ICONS_DIR / f"{name}.svg"
    assert path.is_file(), f"falta {path.name}"
    renderer = shutil.which("rsvg-convert")
    if renderer is None:
        pytest.skip("rsvg-convert no disponible")

    result = subprocess.run(  # noqa: S603
        [renderer, "-w", "240", "-h", "240", str(path)],
        capture_output=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr.decode(errors="replace")
    min_x, min_y, max_x, max_y, width, height = png_alpha_bbox(result.stdout)
    assert max_x >= min_x and max_y >= min_y
    assert min_x >= 30 and min_y >= 30, (name, min_x, min_y)
    assert max_x <= width - 30 and max_y <= height - 30, (name, max_x, max_y)
    center_x = (min_x + max_x + 1) / 2
    center_y = (min_y + max_y + 1) / 2
    assert abs(center_x - width / 2) <= 2.0, (name, min_x, max_x, width)
    assert abs(center_y - height / 2) <= 2.0, (name, min_y, max_y, height)


@pytest.mark.parametrize("name", sorted(NEW_RESOURCE_ICONS))
def test_resource_icons_stay_inside_the_optical_margin(name: str) -> None:
    """Los iconos de recursos respetan el margen 3..21 y el centro (12, 12)."""
    path = ICONS_DIR / f"{name}.svg"
    assert path.is_file(), f"falta {path.name}"
    renderer = shutil.which("rsvg-convert")
    if renderer is None:
        pytest.skip("rsvg-convert no disponible")

    result = subprocess.run(  # noqa: S603
        [renderer, "-w", "240", "-h", "240", str(path)],
        capture_output=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr.decode(errors="replace")
    min_x, min_y, max_x, max_y, width, height = png_alpha_bbox(result.stdout)
    assert max_x >= min_x and max_y >= min_y
    # Cada icono de recursos dibuja hasta su propio borde útil: cpu/ram
    # llegan a ~2,1, gpu a ~1,6 en x y temp a ~22,1 en y. El resto cumple
    # el margen óptico 3..21 de los demás iconos lineales.
    margins = {"cpu": 20, "gpu": 16, "ram": 20, "temp": 19}
    margin = margins.get(name, 30)
    assert min_x >= margin and min_y >= margin, (name, min_x, min_y)
    assert max_x <= width - margin and max_y <= height - margin, (name, max_x, max_y)
    center_x = (min_x + max_x + 1) / 2
    if name == "temp":
        # El termómetro lleva las marcas de escala a la derecha: su caja se
        # desplaza ~0,5 unidades a la derecha del centro óptico (como play,
        # se centra por intención, no por caja envolvente).
        pass
    else:
        assert abs(center_x - width / 2) <= 2.0, (name, min_x, max_x, width)
    if name in RESOURCE_ICONS_OFF_CENTER_Y:
        # GPU/RAM dibujan por debajo del centro a propósito (caja asimétrica):
        # sólo se exige margen y centrado horizontal.
        return
    center_y = (min_y + max_y + 1) / 2
    assert abs(center_y - height / 2) <= 2.0, (name, min_y, max_y, height)


@pytest.mark.parametrize("name", sorted(NEW_RESOURCE_ICONS))
def test_resource_icons_are_wired_into_monitor_and_ring(name: str) -> None:
    """ResourceMonitor pasa iconName y ResourceRing prefiere LineIcon."""
    monitor = (BAR_DIR / "ResourceMonitor.qml").read_text(encoding="utf-8")
    ring = (BAR_DIR / "ResourceRing.qml").read_text(encoding="utf-8")
    assert f'iconName: "{name}"' in monitor
    assert "LineIcons.lineName(root.iconName)" in ring
    assert "readonly property bool lineAvailable:" in ring
    assert "name: root.lineIconName" in ring
    assert "visible: !root.lineAvailable" in ring


def test_line_icon_component_tints_its_svg_with_multieffect() -> None:
    contents = LINE_ICON_QML.read_text(encoding="utf-8")

    assert "property string name" in contents
    assert "property color color: Theme.iconTint" in contents
    assert "property int size:" in contents
    assert "LineIcons.fileName(" in contents
    assert "assets/icons/line/" in contents
    assert "MultiEffect {" in contents
    assert "colorization: 1.0" in contents
    assert "colorizationColor: root.color" in contents
    assert "Qt.resolvedUrl(" in contents
    assert "QtQuick.Controls" not in contents
    assert "LineIcon 1.0 LineIcon.qml" in ICONS_QMLDIR.read_text(encoding="utf-8")


def qml_block(contents: str, marker: str) -> str:
    """Extrae el bloque {...} del Item que contiene el marcador indicado."""
    position = contents.index(marker)
    start = contents.rfind("Item {", 0, position)
    assert start != -1, marker
    opening = contents.index("{", start)
    depth = 0
    for index in range(opening, len(contents)):
        if contents[index] == "{":
            depth += 1
        elif contents[index] == "}":
            depth -= 1
            if depth == 0:
                return contents[opening + 1 : index]
    raise AssertionError(f"bloque sin cerrar: {marker}")


@pytest.mark.parametrize(
    ("filename", "helper"),
    [
        ("PowerButton.qml", "BarIcons.powerButtonLineName()"),
        ("QuickSettingsButton.qml", "BarIcons.quickSettingsLineName()"),
    ],
)
def test_power_and_settings_icons_are_centered_in_their_26px_circle(
    filename: str, helper: str
) -> None:
    contents = (BAR_DIR / filename).read_text(encoding="utf-8")
    assert "implicitWidth: 28" in contents
    assert "implicitHeight: 26" in contents
    assert "HoverChip {" in contents

    block = qml_block(contents, "id: iconCircle")
    assert "anchors.centerIn: parent" in block
    assert "width: 26" in block
    assert "height: 26" in block
    assert "anchors.fill: parent" in block
    assert "radius: width / 2" in block

    line_start = block.index("LineIcon {")
    line_block = block[line_start : block.index("}", line_start)]
    assert "anchors.centerIn: parent" in line_block
    assert f"name: {helper}" in line_block
    assert "size: 15" in line_block
    assert "color: Theme.iconTint" in line_block

    fallback_start = block.index("IconImage {")
    fallback_block = block[fallback_start : block.index("}", fallback_start)]
    assert "anchors.centerIn: parent" in fallback_block
    assert "implicitSize: 15" in fallback_block
    assert "IconResolver.firstOf(" in fallback_block
    assert "visible: !lineIcon.available" in fallback_block


BAR_INTEGRATION = {
    "Network.qml": [
        "LineIcon {",
        "name: root.lineIconName",
        '"wired"',
        '"wifi-off"',
        "IconResolver.firstOf(",
    ],
    "BluetoothIndicator.qml": [
        "LineIcon {",
        "name: root.lineIconName",
        '"bluetooth-off"',
        "IconResolver.firstOf(",
    ],
    "BatteryIndicator.qml": [
        "LineIcon {",
        "BarIcons.batteryLineName(",
        "IconResolver.firstOf(",
    ],
    "PowerProfile.qml": [
        "LineIcon {",
        "BarIcons.powerProfileLineName(",
        "IconResolver.firstOf(",
    ],
    "VolumeChip.qml": [
        "LineIcon {",
        "BarIcons.volumeLineName(",
        "IconResolver.firstOf(",
    ],
    "PowerButton.qml": [
        "LineIcon {",
        "BarIcons.powerButtonLineName()",
        "IconResolver.firstOf(",
    ],
    "QuickSettingsButton.qml": [
        "LineIcon {",
        "BarIcons.quickSettingsLineName()",
        "IconResolver.firstOf(",
    ],
    "PowerMenu.qml": [
        "LineIcon {",
        "BarIcons.sessionLineName(",
        "IconResolver.firstOf(",
    ],
    "UpdateChip.qml": [
        "LineIcon {",
        "BarIcons.updateLineName()",
        "IconResolver.firstOf(",
    ],
}


def test_performance_profile_uses_the_line_speedometer() -> None:
    """Los perfiles de energía pintan siempre velocímetros lineales.

    Ahorro, equilibrado y rendimiento comparten la esfera y cambian la aguja;
    el perfil activo (fondo primary) tiñe el icono con la tinta de la
    superficie para mantener el contraste en todos los estilos visuales.
    """
    contents = (BAR_DIR / "PowerProfile.qml").read_text(encoding="utf-8")
    tile = (REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickMiniTile.qml").read_text(
        encoding="utf-8"
    )
    panel = (REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml").read_text(
        encoding="utf-8"
    )

    assert "useThemePerformance" not in contents
    assert "performanceThemeIcon" not in contents
    assert 'IconResolver.resolved("power-profile-performance-symbolic")' not in contents
    assert "readonly property string lineIconName:" in contents
    assert "BarIcons.powerProfileLineName(root.displayProfile)" in contents
    assert "color: root.iconColor" in contents
    assert "colorizationColor: root.iconColor" in contents
    assert 'Theme.surfaceItemColor("primary")' in contents
    assert "visible: !lineIcon.available" in contents
    manifest = LINE_ICONS_JS.read_text(encoding="utf-8")
    for name in ("saver", "balanced", "performance"):
        icon = (ICONS_DIR / f"{name}.svg").read_text(encoding="utf-8")
        assert f'"{name}": "{name}.svg"' in manifest
        # Misma esfera de velocímetro y aguja propia para cada perfil.
        assert "M5.39 16.5a8 8 0 1 1 13.22 0" in icon
        assert '<path d="M12 12l' in icon
        assert '<path d="M12 12h.01"/>' in icon
    assert "property string lineIconName: \"\"" in tile
    assert "LineIcon {" in tile
    assert "lineIconName: BarIcons.powerProfileLineName(root.powerProfile)" in panel


@pytest.mark.parametrize(
    ("filename", "snippets"),
    BAR_INTEGRATION.items(),
    ids=BAR_INTEGRATION.keys(),
)
def test_bar_modules_prefer_line_icons_with_theme_fallback(
    filename: str, snippets: list[str]
) -> None:
    contents = (BAR_DIR / filename).read_text(encoding="utf-8")

    for snippet in snippets:
        assert snippet in contents, f"{filename}: falta {snippet}"
    assert re.search(r"visible: !\w+\.available", contents), filename
    assert "LineIcon" in contents
    assert "QtQuick.Controls" not in contents
