"""Opacidad del fondo de barra/dock/notch, repintado al cambiar de estilo y
chip de volumen circular."""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
THEME_STYLE = REPOSITORY_ROOT / "theme" / "ThemeStyle.qml"
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"
STYLED = REPOSITORY_ROOT / "components" / "StyledSurface.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
NOTCH = REPOSITORY_ROOT / "modules" / "touch" / "WindowNotch.qml"
FORMA = REPOSITORY_ROOT / "modules" / "secondmenu" / "FormaPanel.qml"
VOLUME = REPOSITORY_ROOT / "modules" / "bar" / "VolumeChip.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_shell_opacity_is_persisted_and_bounded() -> None:
    style = contents(THEME_STYLE)

    assert "property real shellOpacity: 1.0" in style
    assert "function normalizeShellOpacity(value)" in style
    assert "function setShellOpacity(value)" in style
    assert "Math.max(0.4, Math.min(1.0, number))" in style
    assert '\\"shellOpacity\\":' in style
    assert "property real shellOpacity: 1.0" in style.split("JsonAdapter {", 1)[1]
    assert "root.shellOpacity = root.normalizeShellOpacity(adapter.shellOpacity);" in style
    assert "onShellOpacityChanged: if (!root.syncing) root.save()" in style
    theme = contents(THEME)
    assert "readonly property real shellOpacity:" in theme
    assert "ThemeStyle.shellOpacity" in theme


def test_bar_dock_and_notch_use_the_configured_opacity() -> None:
    bar = contents(BAR)
    dock = contents(DOCK)
    notch = contents(NOTCH)

    assert "backgroundOpacity: Theme.shellOpacity" in bar
    assert "fillColor: Qt.alpha(bar.barBaseColor, Theme.shellOpacity)" in bar
    assert "bar.barSurfaceOpacity >= 0.999" in bar
    assert "backgroundOpacity: Theme.shellOpacity" in dock
    assert "fillColor: Qt.alpha(dock.dockBaseColor, Theme.shellOpacity)" in dock
    assert "dock.dockSurfaceOpacity >= 0.999" in dock
    # El cuerpo del notch y su asa comparten la misma opacidad de fondo.
    assert notch.count("backgroundOpacity: Theme.shellOpacity") >= 2


def test_styled_surface_supports_background_opacity_and_repaints_when_visible() -> None:
    surface = contents(STYLED)

    assert "property real backgroundOpacity: 1" in surface
    assert "root.backgroundOpacity >= 0.999" in surface
    assert "const profileOpacity =" in surface
    assert "const backgroundOpacity =" in surface
    assert "const opacity = profileOpacity * backgroundOpacity;" in surface
    # Con la apariencia Textura el relleno del perfil actúa como velo tonal y
    # reduce su alfa según la fuerza elegida para dejar ver el medio.
    assert "const textureStrength = root.textureOverlayActive" in surface
    assert "const paintedOpacity = root.textureOverlayActive" in surface
    assert "root.textureOverlayActive\n            ? opacity * Math.max(0.28, 1 - 0.58 * textureStrength)" in surface
    # La base del cristal también se escala con la opacidad del usuario para
    # no pegar un salto en perfiles con opacidad propia (Liquid Glass etc.).
    assert "ctx.globalAlpha = (fusedOpaque ? 1 : 0.55) * backgroundOpacity;" in surface
    assert "ctx.globalAlpha = root.customColor ? backgroundOpacity : paintedOpacity;" in surface
    assert "profileOpacity < 0.99 && backgroundOpacity >= 0.999" not in surface
    # Bug de fondo transparente al pasar de un estilo sólido a uno con
    # degradado/halftone: el Canvas debe pintar al volverse visible.
    canvas = surface.split("Canvas {", 1)[1]
    assert "onVisibleChanged: if (visible) requestPaint()" in canvas
    assert "onSurfaceChanged: {" in surface
    assert "if (!root.fastSolid)" in surface
    assert "canvas.requestPaint();" in surface


def test_forma_panel_exposes_the_opacity_option() -> None:
    forma = contents(FORMA)

    assert 'label: "Opacidad del fondo"' in forma
    assert "ThemeStyle.setShellOpacity(value / 100)" in forma
    assert "Math.round(Theme.shellOpacity * 100)" in forma
    assert 'from: 40' in forma
    assert 'to: 100' in forma
    assert "barra, el dock y el notch" in forma
    assert "se respeta la opacidad propia del perfil" in forma
    assert "QtQuick.Controls" not in forma


def test_volume_chip_background_is_a_centered_circle() -> None:
    volume = contents(VOLUME)

    # El fondo debe ser 26×26 centrado (como el anillo) y no 28×26 con radio
    # 13, que dejaba ver los bordes laterales. Aislar el bloque del chip para
    # no confundirlo con el anillo u otros 26×26 del popup.
    chip = volume.split("PwObjectTracker {", 1)[1]
    chip = chip.split("StyledSurface {", 1)[1].split("}", 1)[0]
    assert "anchors.centerIn: parent" in chip
    assert "width: 26" in chip
    assert "height: 26" in chip
    assert "radius: width / 2" in chip
    assert "radius: 13" not in volume
    assert "radius: root.radius" not in volume
    # Los botones −/+ del desplegable usan LineIcon, no glifos de texto.
    assert 'text: "−"' not in volume
    assert 'text: "+"' not in volume
    assert 'name: "minus"' in volume
    assert 'name: "plus"' in volume
    assert "Theme.iconTint" in volume
