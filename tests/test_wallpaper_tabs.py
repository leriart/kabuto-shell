"""Pestañas superiores del panel de Fondos (Galería / Ajustes / Online).

Contrato: el panel mantiene un único Flickable y separa sus tres bloques en
un SegmentedChoice con visibilidad exclusiva, abriendo en Galería.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
PANEL = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperPanel.qml"
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_wallpaper_panel_has_three_section_tabs_defaulting_to_gallery() -> None:
    panel = contents(PANEL)

    assert 'property string section: "galeria"' in panel
    assert "readonly property var sectionRows: [" in panel
    for key, label in (
        ("galeria", "Galería"),
        ("ajustes", "Ajustes"),
        ("online", "Online"),
    ):
        assert f'{{ key: "{key}", label: "{label}" }}' in panel, key
    # El selector vive en el cuerpo, justo debajo de la cabecera con los
    # botones (Usar fondo de KDE / Recargar) y antes de las tarjetas.
    header_end = panel.index("onClicked: WallpaperSettings.refresh()")
    tabs = panel.index("id: sectionTabs")
    settings_card = panel.index("id: settingsCard")
    assert header_end < tabs < settings_card
    segmented = panel[tabs - 120 : tabs + 500]
    assert "SegmentedChoice {" in segmented
    assert "width: body.width" in segmented
    assert "options: root.sectionRows" in segmented
    assert "value: root.section" in segmented
    assert "onPicked: (key) => root.section = key" in segmented
    # Al cambiar de pestaña el scroll vuelve arriba.
    assert "onSectionChanged: root.contentY = 0" in panel


def test_wallpaper_panel_sections_are_mutually_exclusive() -> None:
    panel = contents(PANEL)

    assert 'visible: root.section === "ajustes"' in panel
    assert 'visible: root.section === "online"' in panel
    assert 'visible: root.section === "galeria"' in panel

    settings_card = panel.split("id: settingsCard", 1)[1].split(
        "id: onlineCard", 1
    )[0]
    online_card = panel.split("id: onlineCard", 1)[1].split(
        "id: galleryCard", 1
    )[0]
    gallery_card = panel.split("id: galleryCard", 1)[1]
    assert 'visible: root.section === "ajustes"' in settings_card
    assert 'visible: root.section === "online"' in online_card
    assert 'visible: root.section === "galeria"' in gallery_card


def test_wallpaper_panel_keeps_single_flickable_and_style_tokens() -> None:
    panel = contents(PANEL)

    assert panel.count("Flickable {") == 1
    assert "contentHeight: body.implicitHeight" in panel
    assert "flickableDirection: Flickable.VerticalFlick" in panel
    assert "QtQuick.Controls" not in panel
    assert HEX_COLOR.search(panel) is None


def test_wallpaper_panel_scrolls_with_mouse_wheel_directly() -> None:
    panel = contents(PANEL)

    assert "WheelHandler {" in panel
    assert "blocking: true" in panel
    assert "acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad" in panel
    assert "onWheel: function(event)" in panel
    assert "const pixel = event.pixelDelta ? event.pixelDelta.y : 0;" in panel
    assert "const angle = event.angleDelta ? event.angleDelta.y : 0;" in panel
    assert "const delta = angle !== 0 ? (angle / 120) * 88 : pixel;" in panel
    assert "flick.cancelFlick()" in panel
    assert "root.contentY = Math.max(0, Math.min(maxY, root.contentY - delta));" in panel
    assert "event.accepted = true;" in panel
    # El handler raíz bloquea la rueda al DropdownChoice hijo: cuando el
    # desplegable está abierto hay que reenviarle la rueda a su lista.
    assert "if (schemeDropdown.open) {" in panel
    assert "schemeDropdown.scrollByWheel(angle !== 0 ? angle : pixel);" in panel


def test_wallpaper_gallery_scrolls_from_any_area_with_wheel() -> None:
    gallery = (
        REPOSITORY_ROOT / "modules" / "appmenu" / "WallpaperGallery.qml"
    ).read_text(encoding="utf-8")

    assert "function scrollGalleryByWheel(event)" in gallery
    assert "scrollAnim.stop();" in gallery
    # Un único WheelHandler en la raíz, ancestro del Flickable, que bloquea el
    # evento antes de que Flickable lo procese y pueda revertir el gesto.
    assert gallery.count("WheelHandler {") == 1
    assert gallery.count("root.scrollGalleryByWheel(event);") == 1
    assert "blocking: true" in gallery
    assert "galleryFlick.cancelFlick()" in gallery
    assert "const delta = angle !== 0 ? (angle / 120) * 88 : pixel;" in gallery


def test_wallpaper_gallery_clamping_does_not_anchor_scroll_to_selection() -> None:
    gallery = (
        REPOSITORY_ROOT / "modules" / "appmenu" / "WallpaperGallery.qml"
    ).read_text(encoding="utf-8")

    clamp = gallery.split("function clampSelection()", 1)[1].split(
        "onFilteredWallpapersChanged:", 1
    )[0]
    # Cambiar la lista o el recorte de selección no debe devolver la vista a
    # la tarjeta seleccionada; el scroll sólo cambia por acción explícita.
    assert "scrollToSelection" not in clamp
    assert "Qt.callLater" not in clamp


def test_wallpaper_thumbnails_do_not_fill_the_pixmap_cache() -> None:
    panel = contents(PANEL)
    gallery = (
        REPOSITORY_ROOT / "modules" / "appmenu" / "WallpaperGallery.qml"
    ).read_text(encoding="utf-8")

    # Las miniaturas se acotan con sourceSize y no se retienen en la caché
    # global de imágenes al cerrar la galería.
    assert panel.count("cache: false") >= 2
    assert gallery.count("cache: false") >= 2


def test_wallpaper_panel_only_builds_the_active_section_delegates() -> None:
    panel = contents(PANEL)

    assert "property int galleryLimit: 24" in panel
    assert "onFilterChanged: root.galleryLimit = 24" in panel
    assert "onClicked: root.galleryLimit += 24" in panel
    assert 'model: root.section === "galeria"' in panel
    assert "? root.shownWallpapers : []" in panel
    assert 'model: root.section === "online"' in panel
    assert "? (WallpaperSettings.onlineResults || []) : []" in panel
