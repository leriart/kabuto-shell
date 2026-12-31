"""Categorías y recientes de emojis en el lanzador."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
EMOJI = REPOSITORY_ROOT / "modules" / "appmenu" / "EmojiData.js"
MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def test_emoji_groups_search_and_recents_are_pure() -> None:
    script = f"""
const E = require({json.dumps(str(EMOJI))});
process.stdout.write(JSON.stringify({{
  groups: E.groupNames(),
  total: E.all().length,
  filtered: E.search("", "Caritas").length,
  filteredByName: E.search("corazon", "Corazones").map((item) => item.name),
  accentGroup: E.search("", "Símbolos").length,
  searchAll: E.search("gato").map((item) => item.char),
  recent: E.recent(["🐱", "😀", "🐱", "no-existe"], "").map((item) => item.char),
  recentQuery: E.recent(["🐱", "😀", "🔥"], "fuego").map((item) => item.char),
  recentEmpty: E.recent([], "")
}}));
"""
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["groups"] == [
        "Caritas", "Gestos", "Corazones", "Animales", "Comida",
        "Actividades", "Viajes", "Objetos", "Símbolos"
    ]
    assert data["total"] == 180
    assert data["filtered"] == 20
    assert "corazón rojo" in data["filteredByName"]
    assert data["accentGroup"] == 20
    assert data["searchAll"] == ["🐱"]
    assert data["recent"] == ["🐱", "😀"]
    assert data["recentQuery"] == ["🔥"]
    assert data["recentEmpty"] == []


def test_app_menu_wires_emoji_categories_and_recent_persistence() -> None:
    menu = MENU.read_text(encoding="utf-8")

    assert "property string emojiGroup: \"all\"" in menu
    assert "EmojiData.groupNames()" in menu
    assert "EmojiData.recent(root.recentEmojis, searchInput.text)" in menu
    assert "EmojiData.search(searchInput.text," in menu
    assert "property var recentEmojis: []" in menu
    assert "function recordEmoji(char)" in menu
    assert "usageAdapter.recentEmojis = list;" in menu
    assert "usageFile.writeAdapter();" in menu
    assert "function selectEmojiGroup(key)" in menu
    assert "id: emojiCategoryBar" in menu
    assert "id: emojiCategoryChip" in menu
    assert "root.recordEmoji(emoji);" in menu
    assert 'id: emojiPane' in menu
    assert "Aún no has usado emojis" in menu
    assert "No hay emojis en esta categoría" in menu
    assert "QtQuick.Controls" not in menu
