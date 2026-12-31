"""Esquinas redondeadas de pantalla (estilo Ambxst) en Kabuto Shell.

Comprueba la capa Overlay sin entrada (por encima de ventanas a pantalla
completa), el dibujo con QtQuick.Shapes, el color por token, el tamaño
derivado del radio del perfil, su visibilidad permanente (también en pantalla
completa) y su interruptor persistente en Apariencia → Forma.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SCREEN = REPOSITORY_ROOT / "modules" / "corners" / "ScreenCorners.qml"
CORNER = REPOSITORY_ROOT / "modules" / "corners" / "ScreenCorner.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"
THEME_STYLE = REPOSITORY_ROOT / "theme" / "ThemeStyle.qml"
FORMA = REPOSITORY_ROOT / "modules" / "secondmenu" / "FormaPanel.qml"
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_screen_corners_are_overlay_layer_windows_without_input() -> None:
    contents_text = contents(SCREEN)

    assert "PanelWindow {" in contents_text
    assert "WlrLayershell.layer: WlrLayer.Overlay" in contents_text
    assert "WlrLayershell.keyboardFocus: WlrKeyboardFocus.None" in contents_text
    assert "exclusiveZone: -2" in contents_text
    assert "exclusionMode: ExclusionMode.Ignore" not in contents_text
    assert "focusable: false" in contents_text
    assert "mask: Region {" in contents_text
    assert "width: 0" in contents_text
    assert "height: 0" in contents_text
    assert "required property var modelData" in contents_text


def test_screen_corners_follow_roundness_toggle_and_fullscreen() -> None:
    contents_text = contents(SCREEN)
    corner = contents(CORNER)

    assert "property int cornerSize: Theme.roundness > 0 && !Theme.cutCorners" in contents_text
    assert "Theme.roundness + 4" in contents_text
    assert "ThemeStyle.screenCorners" in contents_text
    assert "ThemeStyle.loaded" in contents_text
    # Siempre presentes: no se ocultan con ventanas a pantalla completa.
    assert "fullscreenWindow" not in contents_text
    assert "hasFullscreenWindow" not in contents_text
    shown = contents_text.split("readonly property bool shown:", 1)[1].split(
        "component CornerSurface", 1
    )[0]
    assert "ThemeStyle.screenCorners" in shown
    assert "ThemeStyle.loaded" in shown
    assert "root.cornerSize > 0" in shown

    # Dos bandas finas por monitor (superior e inferior): evitan una
    # superficie transparente a pantalla completa y reducen a la mitad los
    # contextos OpenGL de las antiguas cuatro PanelWindow por monitor.
    assert "component CornerStrip: PanelWindow {" in contents_text
    assert contents_text.count("CornerStrip {") == 2
    assert contents_text.count("ScreenCorner {") == 2
    assert "implicitWidth: strip.cornerScreen" in contents_text
    assert "implicitHeight: strip.stripSize" in contents_text
    assert 'edge: "top"' in contents_text
    assert 'edge: "bottom"' in contents_text
    assert "anchors.fill: parent\n        }\n    }" not in contents_text
    # Cada banda se ancla a los dos bordes horizontales y coloca sus dos
    # cuñas a izquierda/derecha según el borde físico correspondiente.
    assert "top: strip.edge === \"top\"" in contents_text
    assert "bottom: strip.edge === \"bottom\"" in contents_text
    assert "left: true" in contents_text
    assert "right: true" in contents_text
    # Los ScreenCorner son Items: sus anclas usan líneas reales (no booleanos,
    # que en un Item fallan con QQuickAnchorLine).
    assert "left: parent.left" in contents_text
    assert "right: parent.right" in contents_text
    assert "verticalCenter: parent.verticalCenter" in contents_text
    assert 'corner: strip.edge === "top" ? "topLeft" : "bottomLeft"' in contents_text
    assert 'corner: strip.edge === "top" ? "topRight" : "bottomRight"' in contents_text
    assert "topSide" not in contents_text
    assert "bottomSide" not in contents_text
    assert "leftSide" not in contents_text
    assert "rightSide" not in contents_text

    # Cuatro cuñas inversas, una por esquina.
    for side in ("topLeft", "topRight", "bottomLeft", "bottomRight"):
        assert f'"{side}"' in contents_text
    assert "property color color: Theme.screenCornerColor" in corner
    assert "import QtQuick.Shapes" in corner
    assert "Shape {" in corner
    assert "ShapePath {" in corner
    assert "PathSvg {" in corner
    assert "fillColor: root.color" in corner
    assert "Canvas {" not in corner
    assert "buildWedgePath(" in corner
    assert "PathArc" not in corner
    assert not HEX_COLOR.search(corner)
    assert not HEX_COLOR.search(contents_text)


def test_screen_corner_color_comes_from_theme() -> None:
    theme = contents(THEME)

    # Bisel casi negro derivado de un token del tema: no debe heredar la
    # sombra del perfil (Neón/Aurora la tiñen de color) ni fijar un hex.
    assert "readonly property color screenCornerColor:" in theme
    line = theme.split("readonly property color screenCornerColor:", 1)[1].split(
        "\n", 1)[0]
    assert "Qt.darker(theme.m3Surface, 100)" in line
    assert "shadowColor" not in line
    assert not HEX_COLOR.search(line)
    assert not HEX_COLOR.search(theme)
    # El respaldo de la sombra también sale del token M3, no de un literal.
    assert '|| theme.m3Shadow' in theme
    assert '|| "#000000"' not in theme


def test_screen_corners_are_persisted_and_editable_in_forma() -> None:
    style = contents(THEME_STYLE)
    forma = contents(FORMA)

    assert "property bool screenCorners: true" in style
    assert "function setScreenCorners(value)" in style
    assert "onScreenCornersChanged: if (!root.syncing) root.save()" in style
    assert 'property bool screenCorners: true' in style
    assert '\\"screenCorners\\":' in style
    assert "root.screenCorners = adapter.screenCorners !== false" in style
    assert "root.screenCorners = wanted" in style

    assert 'label: "Esquinas de pantalla"' in forma
    assert "value: ThemeStyle.screenCorners" in forma
    assert "ThemeStyle.setScreenCorners(!ThemeStyle.screenCorners)" in forma
    assert "available: Theme.roundness > 0 && !Theme.cutCorners" in forma


def test_shell_mounts_one_screen_corner_layer_per_monitor() -> None:
    shell = contents(SHELL)

    assert 'import "modules/corners"' in shell
    assert "delegate: ScreenCorners {" in shell
    assert "screen: modelData" in shell
    assert "windows: activeWindowService.windows" in shell
