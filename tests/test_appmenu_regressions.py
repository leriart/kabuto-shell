"""Regresiones de la auditoría del lanzador: pegado, Escape, foco y modo."""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
CLIPBOARD_SERVICE = (
    REPOSITORY_ROOT / "modules" / "appmenu" / "ClipboardHistoryService.qml"
)


def _menu() -> str:
    return APP_MENU.read_text(encoding="utf-8")


def _function(contents: str, name: str) -> str:
    start = contents.index(f"function {name}(")
    open_brace = contents.index("{", start)
    depth = 0
    for index in range(open_brace, len(contents)):
        char = contents[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return contents[start : index + 1]
    raise AssertionError(f"función sin cerrar: {name}")


def test_emoji_paste_survives_the_menu_unmounting() -> None:
    """El Timer de QML moría con el menú (190 ms) antes de pegar (280 ms)."""
    menu = _menu()
    insert = _function(menu, "insertEmoji")

    assert "pasteTimer" not in menu
    assert "Quickshell.clipboardText = emoji;" in insert
    assert "root.close();" in insert
    assert "Quickshell.execDetached([" in insert
    assert "wtype -M ctrl -k v -m ctrl" in insert
    assert "ydotool key 29:1 47:1 47:0 29:0" in insert
    assert insert.index("Quickshell.clipboardText = emoji;") < insert.index(
        "root.close();"
    )
    sleep = re.search(r"sleep ([0-9.]+);", insert)
    assert sleep is not None
    assert float(sleep.group(1)) >= 0.2


def test_escape_closes_the_tile_menu_and_returns_from_lists_first() -> None:
    menu = _menu()
    dismiss = _function(menu, "dismiss")

    assert "if (root.tileMenuShown)" in dismiss
    assert "root.closeTileMenu();" in dismiss
    assert "emojiGrid.activeFocus || clipboardList.activeFocus" in dismiss
    assert "VirtualKeyboard.focusSilently(searchInput);" in dismiss
    assert "root.close();" in dismiss
    assert dismiss.index("root.closeTileMenu();") < dismiss.index("root.close();")

    shortcut = menu[menu.index('sequence: "Escape"'):]
    shortcut = shortcut[: shortcut.index("}")]
    assert "onActivated: root.dismiss()" in shortcut
    assert "Keys.onEscapePressed: root.dismiss()" in menu


def test_clipboard_and_emoji_lists_start_with_a_valid_selection() -> None:
    menu = _menu()
    text_changed = menu[menu.index("onTextChanged: {"):]
    text_changed = text_changed[: text_changed.index("onTextEdited")]

    assert "emojiGrid.currentIndex = 0;" in text_changed
    assert "clipboardList.currentIndex = 0;" in text_changed
    assert "emojiGrid.positionViewAtBeginning();" in text_changed
    assert "clipboardList.positionViewAtBeginning();" in text_changed
    assert "spotlightList.positionViewAtBeginning();" in text_changed

    keys = menu[menu.index("Keys.onDownPressed: {"):]
    keys = keys[: keys.index("Keys.onUpPressed:")]
    assert "emojiGrid.currentIndex < 0" in keys
    assert "clipboardList.currentIndex < 0" in keys
    assert "emojiGrid.currentIndex = 0;" in keys
    assert "clipboardList.currentIndex = 0;" in keys


def test_mode_change_from_the_bar_clears_search_and_resets_panes() -> None:
    menu = _menu()
    handler = menu[menu.index("onModeChanged: {"):]
    handler = handler[: handler.index("onCategoryChanged:")]

    assert "root.cancelFileSearch();" in handler
    assert "searchInput.text = \"\";" in handler
    assert "root.spotlightScope = \"all\";" in handler
    assert "root.resetSelection();" in handler
    assert "emojiGrid.currentIndex = 0;" in handler
    assert "clipboardList.currentIndex = 0;" in handler
    assert "spotlightList.positionViewAtBeginning();" in handler
    # La limpieza no puede vivir sólo dentro de la rama de Fondos: volver de
    # Fondos a Apps desde la barra dejaba la consulta de fondos activa.
    clear_at = handler.index("searchInput.text = \"\";")
    wallpaper_branch = handler.index('if (root.mode === "wallpapers")')
    assert clear_at < wallpaper_branch
    assert "root.refreshWallpapers();" in handler[wallpaper_branch:]


def test_floating_tile_menu_and_detail_panel_reset_their_scroll() -> None:
    menu = _menu()
    open_tile = _function(menu, "openTileMenu")
    assert "tileMenuFlick.contentY = 0;" in open_tile

    detail = menu[menu.index("id: appDetail"):]
    detail = detail[: detail.index("id: detailFlick")]
    assert "onEntryChanged: {" in detail
    assert "detailFlick.contentY = 0;" in detail

    flick = menu[menu.index("id: detailFlick"):]
    flick = flick[: flick.index("contentHeight:")]
    assert "contentWidth: width" in flick


def test_scope_chips_and_search_hints_wrap_instead_of_clipping() -> None:
    menu = _menu()
    scope = menu[menu.index("id: scopeBar"):]
    scope = scope[: scope.index("id: body")]
    assert "height: root.spotlightActive ? scopeRow.height : 0" in scope
    assert "Flow {\n                    id: scopeRow\n                    width: parent.width\n                    height: childrenRect.height" in scope

    hints = menu[menu.index("Flow {", menu.index("id: searchHintRow") - 200):]
    hints = hints[: hints.index("Repeater {")]
    assert "id: searchHintRow" in hints
    assert "right: parent.right" in hints
    assert "height: childrenRect.height" in hints


def test_clipboard_watcher_backoff_does_not_reset_when_spawn_fails() -> None:
    service = CLIPBOARD_SERVICE.read_text(encoding="utf-8")
    assert "property real watcherStartedAt: Date.now()" in service
    enabled = service[service.index("onEnabledChanged: {"):]
    enabled = enabled[: enabled.index("// Crea el archivo")]
    assert "root.watcherStartedAt = Date.now();" in enabled
    timer = service[service.index("id: restartTimer"):]
    timer = timer[: timer.index("// Las mutaciones")]
    assert "root.watcherStartedAt = Date.now();" in timer
