"""Contrato del borrado por entrada del portapapeles en AppMenu."""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
SERVICE = (
    REPOSITORY_ROOT / "modules" / "appmenu" / "ClipboardHistoryService.qml"
)


def _clipboard_delegate() -> str:
    contents = APP_MENU.read_text(encoding="utf-8")
    start = contents.index("id: clipboardList")
    end = contents.index("Keys.onEscapePressed", start)
    return contents[start:end]


def test_the_filtered_index_is_mapped_to_the_original_history() -> None:
    contents = APP_MENU.read_text(encoding="utf-8")

    assert "function filterClipboard(items, query)" in contents
    assert "if (!q)\n            return list;" in contents
    assert "result.push(item);" in contents
    assert "function clipboardOriginalIndex(filteredIndex)" in contents
    assert 'if (String(searchInput.text || "").trim().length === 0)' in contents
    assert "const source = root.clipboardItems;" in contents
    assert "candidate.text === item.text" in contents
    assert "candidate.ts === item.ts" in contents
    assert "function removeClipboard(filteredIndex)" in contents
    assert "const original = root.clipboardOriginalIndex(filteredIndex);" in contents
    assert "root.clipboardHistory.removeAt(original);" in contents


def test_each_entry_has_an_always_visible_36px_remove_button() -> None:
    delegate = _clipboard_delegate()
    remove_block = delegate[delegate.index("id: clipRemove"):]

    assert "width: 36" in remove_block
    assert "height: 36" in remove_block
    assert "StyledSurface {" in remove_block
    assert 'text: "×"' in remove_block
    assert "Theme.m3Error" in remove_block
    assert "Theme.iconTintMuted" in remove_block
    assert "onClicked: root.removeClipboard(index)" in remove_block
    assert "visible: clipRemoveHover" not in remove_block
    assert "opacity: clipRemoveHover" not in remove_block


def test_text_rows_are_compact_and_image_previews_still_fit() -> None:
    delegate = _clipboard_delegate()

    assert "height: clipDelegate.imagePreview ? 80 : 58" in delegate
    assert "height: 140" not in delegate
    assert "right: clipRemove.left" in delegate
    assert "width: 64" in delegate
    assert "sourceSize.width: 64" in delegate
    assert "sourceSize.height: 64" in delegate


def test_the_service_exposes_remove_at_via_the_go_cli() -> None:
    service = SERVICE.read_text(encoding="utf-8")

    assert "function removeAt(index)" in service
    assert '"kabuto-clipboard", "remove", "--index", String(value)' in service
    assert "root.clipboardHistory.clear()" in APP_MENU.read_text(encoding="utf-8")
    assert "function clear()" in service
    assert '"kabuto-clipboard", "clear"' in service
