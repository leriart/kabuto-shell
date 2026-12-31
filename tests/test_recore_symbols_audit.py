"""Contrato de la auditoría de símbolos de ReCore/ReCord.

ReCore y ReCord usan iconos de terceros (Solar, Lucide y su set pixel), con
logotipos de marcas (Discord, GitHub) y símbolos de chat que no pertenecen al
cromo de Kabuto Shell. Esta auditoría fija qué símbolos generales sí se
integraron como SVG lineales-kanji originales, que las marcas de terceros no
entran en el catálogo y que MonitorsPanel/BarDockPanel ya no dibujan glifos
Unicode crudos (★, ↑, ↓) como iconos.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path
from typing import cast

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
ICONS_DIR = REPOSITORY_ROOT / "assets" / "icons" / "line"
LINE_ICONS_JS = REPOSITORY_ROOT / "modules" / "icons" / "LineIcons.js"
MONITORS_PANEL = (
    REPOSITORY_ROOT / "modules" / "secondmenu" / "MonitorsPanel.qml"
)
BAR_DOCK_PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "BarDockPanel.qml"

INTEGRATED_SYMBOLS = {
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

# Símbolos de Discord/chat o marcas de terceros que no tienen sitio en el
# cromo de la shell y no deben acabar copiados en el catálogo.
DISCARDED_SYMBOLS = {
    "discord",
    "github",
    "logo",
    "send",
    "thread",
    "message-circle",
    "forum",
    "sticker",
    "gif",
}

HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")
LINE_ICON_BLOCK = re.compile(r"LineIcon\s*\{((?:[^{}]|\{[^{}]*\})*)\}")
ALLOWED_ICON_TINTS = (
    "Theme.iconTint",
    "Theme.iconTintMuted",
    "Theme.iconTintHover",
    "Theme.m3Primary",
    "Theme.m3OnPrimary",
    "Theme.m3Error",
    'Theme.surfaceItemColor("primary")',
)


def run_catalogue() -> dict[str, object]:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = f"""
"use strict";
const fs = require("node:fs");
const vm = require("node:vm");
const ctx = vm.createContext({{}});
vm.runInContext(
    fs.readFileSync({json.dumps(str(LINE_ICONS_JS))}, "utf8"),
    ctx,
    {{ filename: "LineIcons.js" }}
);
const aliases = {{
    emblem_ok: ctx.lineName("emblem-ok"),
    checkmark: ctx.lineName("checkmark"),
    dialog_information: ctx.lineName("dialog-information-symbolic"),
    dialog_warning: ctx.lineName("dialog-warning"),
    dialog_error: ctx.lineName("dialog-error"),
    list_add: ctx.lineName("list-add"),
    list_remove: ctx.lineName("list-remove"),
    edit_copy: ctx.lineName("edit-copy"),
    folder_download: ctx.lineName("folder-download"),
    external_link: ctx.lineName("external"),
    audio_headphones: ctx.lineName("audio-headphones"),
    audio_headset: ctx.lineName("audio-headset"),
    avatar_default: ctx.lineName("avatar-default")
}};
console.log(JSON.stringify({{ names: ctx.names(), aliases }}));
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


def line_icon_blocks(contents: str) -> list[str]:
    return [match.group(1) for match in LINE_ICON_BLOCK.finditer(contents)]


def test_integrated_symbols_have_original_line_svgs_and_manifest_entries() -> None:
    catalogue = run_catalogue()
    names = cast("list[str]", catalogue["names"])

    for name in sorted(INTEGRATED_SYMBOLS):
        assert name in names, f"{name} no está en LineIcons.js"
        path = ICONS_DIR / f"{name}.svg"
        assert path.is_file(), f"falta {path.name}"
        raw = path.read_text(encoding="utf-8")
        assert "<path" in raw or "<circle" in raw or "<rect" in raw
        assert "currentColor" not in raw
        assert "#000" not in raw


def test_theme_and_chat_aliases_resolve_to_the_integrated_line_icons() -> None:
    catalogue = run_catalogue()
    aliases = cast("dict[str, str]", catalogue["aliases"])

    assert aliases == {
        "emblem_ok": "check",
        "checkmark": "check",
        "dialog_information": "info",
        "dialog_warning": "warning",
        "dialog_error": "warning",
        "list_add": "plus",
        "list_remove": "minus",
        "edit_copy": "copy",
        "folder_download": "download",
        "external_link": "external-link",
        "audio_headphones": "headphones",
        "audio_headset": "headphones",
        "avatar_default": "user",
    }


def test_third_party_brands_and_chat_glyphs_are_not_copied_into_kabuto() -> None:
    catalogue = run_catalogue()
    names = set(cast("list[str]", catalogue["names"]))

    for name in sorted(DISCARDED_SYMBOLS):
        assert name not in names, f"{name} no debe estar en el catálogo"
        assert not (ICONS_DIR / f"{name}.svg").exists(), name


def test_monitors_panel_uses_the_line_star_for_the_primary_marker() -> None:
    contents = MONITORS_PANEL.read_text(encoding="utf-8")

    assert 'import "../icons"' in contents
    assert "★" not in contents
    assert "QtQuick.Controls" not in contents
    assert not HEX_COLOR.search(contents)
    blocks = line_icon_blocks(contents)
    assert len(blocks) >= 2
    star_blocks = [block for block in blocks if 'name: "star"' in block]
    assert len(star_blocks) == 2
    for block in star_blocks:
        assert "Theme.iconTint" in block
        assert 'Theme.surfaceItemColor("primary")' in block
        assert "Theme.textDim" not in block
        assert "Theme.text" not in block


def test_bar_dock_panel_uses_line_chevrons_to_reorder_pinned_apps() -> None:
    contents = BAR_DOCK_PANEL.read_text(encoding="utf-8")

    assert 'import "../icons"' in contents
    for glyph in ("★", "↑", "↓"):
        assert glyph not in contents, glyph
    assert "QtQuick.Controls" not in contents
    assert not HEX_COLOR.search(contents)
    blocks = line_icon_blocks(contents)
    up_blocks = [block for block in blocks if 'name: "chevron-up"' in block]
    down_blocks = [block for block in blocks if 'name: "chevron-down"' in block]
    assert len(up_blocks) >= 1
    assert len(down_blocks) >= 1
    for block in up_blocks + down_blocks:
        assert "anchors.centerIn: parent" in block
        assert 'Theme.surfaceItemColor("primary")' in block
        assert "Theme.iconTint" in block
        assert "Theme.textDim" not in block
        assert "Theme.text" not in block


@pytest.mark.parametrize(
    "panel", [MONITORS_PANEL, BAR_DOCK_PANEL], ids=lambda path: path.name
)
def test_menu_panels_tint_every_line_icon_with_theme_tokens(panel: Path) -> None:
    contents = panel.read_text(encoding="utf-8")

    blocks = line_icon_blocks(contents)
    assert blocks, panel.name
    for block in blocks:
        assert any(token in block for token in ALLOWED_ICON_TINTS), block
        assert "Theme.textDim" not in block, block
        assert not re.search(r"\bTheme\.text\b", block), block
        assert not re.search(r"color:\s*['\"]", block), block
