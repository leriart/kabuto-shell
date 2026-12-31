"""Contrato de accesibilidad y navegación por teclado de acciones propias.

``components/ActionButton.qml`` es la capa de interacción reutilizable para
las acciones que ya visten su fondo con ``StyledSurface`` y tokens ``Theme``:
aporta foco visible (``activeFocusOnTab`` + anillo 1 px ``Theme.m3Primary``),
semántica ``Accessible.*`` y activación con Intro/Espacio sin introducir
``QtQuick.Controls`` ni colores fijos. Los paneles de Configs, Calendario y
Fondos migran sus acciones principales a este componente conservando su
apariencia, sus superficies y su lógica.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
ACTION = REPOSITORY_ROOT / "components" / "ActionButton.qml"
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu"
WALLPAPER = REPOSITORY_ROOT / "modules" / "wallpaper"

MIGRATED = {
    SECOND_MENU / "AppearancePanel.qml": {
        "labels": [
            'label: "Paleta " + paletteCard.modelData.label',
            "description: (paletteCard.current",
        ],
        "calls": ["ThemeStyle.setStyle(paletteCard.modelData.key)"],
        "mouse_areas": 0,
    },
    SECOND_MENU / "CalendarPanel.qml": {
        "labels": [
            'label: "Calendarios de Google"',
            'label: "Hoy"',
            'label: "Mes anterior"',
            'label: "Mes siguiente"',
            'label: "Nuevo evento"',
            'label: "Cancelar evento"',
            'label: "Agregar evento"',
            'label: "Elegir hora"',
            'label: "Cada año"',
        ],
        "calls": [
            "root.openLinkDialog()",
            "root.resetToToday()",
            "root.shiftMonth(-1)",
            "root.shiftMonth(1)",
            "root.selectDay(",
            "root.addFormOpen = true",
            "LocalEvents.addEvent(",
        ],
        "mouse_areas": 1,  # velo de cierre del selector de hora
    },
    SECOND_MENU / "WifiNetworkMenu.qml": {
        "labels": [
            'label: "Desconectar"',
            'label: "Cancelar"',
            'label: "Conectar"',
            'label: "Conectar red manual"',
            '? "Ocultar contraseña" : "Mostrar contraseña"',
            'label: entry.confirmForget',
        ],
        "calls": [
            "root.clearPassword()",
            "root.activated(entry.modelData)",
            "root.handleActivated(entry.modelData)",
            "root.forgetRequested(entry.modelData)",
            "root.showPassword = !root.showPassword",
            "root.submitPassword()",
            "root.showManualPassword = !root.showManualPassword",
            "root.manualRequested(ssid, password)",
        ],
        "mouse_areas": 0,
    },
    SECOND_MENU / "CalendarLinkDialog.qml": {
        "labels": [
            'label: "Cerrar"',
            'label: "Pegar"',
            'label: "Guardar"',
            'label: "Abrir ajustes de Google"',
            'label: "Color de calendario "',
        ],
        "calls": [
            "paste.running = true",
            "root.saveNew()",
            "openSettings.running = true",
            "root.toggleEnabled(modelData)",
            "root.removeCalendar(modelData)",
            "root.pickColor(paletteSwatch.modelData)",
        ],
        "mouse_areas": 2,  # velo modal y absorción de clics de la tarjeta
    },
    SECOND_MENU / "NotificationHistory.qml": {
        "labels": [
            'label: "Volumen de notificaciones"',
            'label: "No molestar"',
            'label: root.confirmClear',
            'label: root.expanded',
            'label: entryActionButton.actionLabel',
        ],
        "calls": [
            "root.toggleDoNotDisturb()",
            "root.volumeOpen = !root.volumeOpen",
            "root.clearHistoryFile()",
            "root.invokeLiveAction(",
            "root.notificationActivated(entryItem.desktopEntryId)",
        ],
        "mouse_areas": 0,
    },
    SECOND_MENU / "AudioPanel.qml": {
        "labels": [
            'label: card.expanded',
            'description: "Cambiar el dispositivo de " + card.label',
        ],
        "calls": [
            "card.toggled()",
            "preventStealing: true",  # el arrastre del slider sigue en MouseArea
        ],
        "mouse_areas": 1,  # gesto de arrastre/rueda del volumen
    },
    SECOND_MENU / "MonitorsPanel.qml": {
        "labels": [
            'label: "Seleccionar monitor "',
            'label: root.applying',
            'description: "Guarda la disposición de monitores elegida"',
        ],
        "calls": [
            "root.selectOutput(thumbnail.modelData.name)",
            "root.selectOutput(modelData.name)",
            "root.prepareApply()",
        ],
        "mouse_areas": 0,
    },
    WALLPAPER / "WallpaperPanel.qml": {
        "labels": [
            'label: "Usar fondo de KDE"',
            'label: WallpaperSettings.scanning',
            'label: "Elegir carpeta…"',
            'label: "Quitar carpeta"',
            'label: "Página anterior"',
            'label: "Página siguiente"',
            'description: "Mostrar sólo estos fondos"',
            'label: "Aplicar fondo " + wallpaperCard.itemName',
            'label: cardFavoriteButton.favorite',
            'label: "Mostrar más fondos ("',
        ],
        "calls": [
            "WallpaperSettings.clearToKde()",
            "WallpaperSettings.refresh()",
            "WallpaperSettings.extractColors(true)",
            "WallpaperSettings.chooseFolder()",
            "WallpaperSettings.removeFolder(",
            "WallpaperSettings.searchOnline(",
            "WallpaperSettings.downloadOnline(",
            "WallpaperSettings.setCurrent(",
            "WallpaperSettings.toggleFavorite(",
            "root.galleryLimit += 24",
        ],
        "mouse_areas": 0,
    },
}


def _contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _braced_block(text: str, start: int) -> str:
    """Devuelve el bloque QML desde la llave de apertura en ``start``."""
    depth = 0
    index = start
    in_string = False
    char = ""
    while index < len(text):
        current = text[index]
        if in_string:
            if current == "\\":
                index += 2
                continue
            if current == char:
                in_string = False
        elif current in "\"'":
            in_string = True
            char = current
        elif current == "/" and index + 1 < len(text) and text[index + 1] == "/":
            newline = text.find("\n", index)
            index = len(text) if newline == -1 else newline
            continue
        elif current == "{":
            depth += 1
        elif current == "}":
            depth -= 1
            if depth == 0:
                return text[start : index + 1]
        index += 1
    raise AssertionError("bloque sin cerrar")


def _action_blocks(text: str) -> list[str]:
    blocks = []
    for match in re.finditer(r"\bActionButton\s*\{", text):
        blocks.append(_braced_block(text, text.index("{", match.start())))
    return blocks


def test_action_button_is_focusable_accessible_and_uses_theme_tokens() -> None:
    source = _contents(ACTION)

    assert "import QtQuick" in source
    assert "QtQuick.Controls" not in source
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", source)
    assert "hoverEnabled: true" not in source
    for snippet in (
        "Item {",
        "property string label:",
        "property string description:",
        "property bool checkable:",
        "property bool checked:",
        "readonly property bool containsMouse:",
        "signal clicked()",
        "signal triggered()",
        "signal pressAndHold()",
        "activeFocusOnTab: root.enabled && root.visible",
        "Accessible.role: Accessible.Button",
        "Accessible.name: root.label",
        "Accessible.description: root.description",
        "Accessible.focusable: true",
        "Accessible.checkable: root.checkable",
        "Accessible.checked: root.checked",
        "Accessible.onPressAction: root.activate()",
        "Accessible.onToggleAction:",
        "Keys.onReturnPressed: root.activate()",
        "Keys.onSpacePressed: root.activate()",
        "Keys.onEnterPressed: root.activate()",
        "HoverHandler {",
        "HandheldMode.enabled",
        "MouseArea {",
        "border.color: Theme.m3Primary",
        "visible: root.activeFocus",
    ):
        assert snippet in source, f"ActionButton.qml: falta {snippet!r}"


def test_every_action_button_declares_accessible_name_and_description() -> None:
    for path in MIGRATED:
        text = _contents(path)
        assert "import QtQuick.Controls" not in text, path.name
        blocks = _action_blocks(text)
        assert blocks, f"{path.name}: no usa ActionButton"
        for block in blocks:
            assert "anchors.fill: parent" in block, (
                f"{path.name}: ActionButton sin área de impacto"
            )
            assert re.search(r"\blabel\s*:", block), (
                f"{path.name}: ActionButton sin label accesible"
            )
            assert re.search(r"\bdescription\s*:", block), (
                f"{path.name}: ActionButton sin description accesible"
            )
            assert "MouseArea {" not in block, (
                f"{path.name}: ActionButton no debe envolver otro MouseArea"
            )


def test_migrated_panels_keep_their_surfaces_calls_and_labels() -> None:
    for path, contract in MIGRATED.items():
        text = _contents(path)
        assert "StyledSurface {" in text, path.name
        for label in contract["labels"]:
            assert label in text, f"{path.name}: falta {label!r}"
        for call in contract["calls"]:
            assert call in text, f"{path.name}: falta la lógica {call!r}"
        assert text.count("MouseArea {") == contract["mouse_areas"], (
            f"{path.name}: quedan MouseArea de acción sin migrar"
        )


def test_panels_keep_their_styled_surface_variants_after_migration() -> None:
    appearance = _contents(SECOND_MENU / "AppearancePanel.qml")
    assert "variant: paletteCard.current" in appearance
    assert '? "primary"' in appearance

    wifi = _contents(SECOND_MENU / "WifiNetworkMenu.qml")
    assert 'variant: entry.confirmForget' in wifi
    assert 'variant: cancelHover.hovered ? "focus" : "chip"' in wifi
    assert "z: 2" in wifi

    dialog = _contents(SECOND_MENU / "CalendarLinkDialog.qml")
    assert 'variant: saveHover.hovered ? "primaryFocus" : "primary"' in dialog
    assert 'variant: pasteHover.hovered ? "focus" : "chip"' in dialog

    history = _contents(SECOND_MENU / "NotificationHistory.qml")
    assert 'variant: root.volumeOpen ? "primary" : "focus"' in history
    assert 'variant: root.doNotDisturb' in history

    monitors = _contents(SECOND_MENU / "MonitorsPanel.qml")
    assert 'variant: thumbnail.selected ? "primary" : "chip"' in monitors
    assert 'variant: applyButton.canApply ? "primary" : "chip"' in monitors

    wallpaper = _contents(WALLPAPER / "WallpaperPanel.qml")
    assert 'variant: kdeMouse.containsMouse ? "focus" : "chip"' in wallpaper
    assert 'variant: refreshMouse.containsMouse ? "focus" : "chip"' in wallpaper
    assert 'variant: filterChip.active ? "primary" : "chip"' in wallpaper


def test_non_action_mouse_areas_are_kept_for_drag_dismiss_and_modal_blocking() -> None:
    audio = _contents(SECOND_MENU / "AudioPanel.qml")
    assert "preventStealing: true" in audio
    assert "mouse.accepted = true" not in audio
    assert "wheel.accepted = true" in audio

    calendar = _contents(SECOND_MENU / "CalendarPanel.qml")
    assert "timePicker.visible = false" in calendar
    assert calendar.count("ActionButton {") >= 15

    dialog = _contents(SECOND_MENU / "CalendarLinkDialog.qml")
    assert "onPressed: VirtualKeyboard.hide()" in dialog
    assert dialog.count("ActionButton {") >= 8
