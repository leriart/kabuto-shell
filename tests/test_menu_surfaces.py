"""Superficies de perfil en los menús y tarjetas principales.

Los menús de apps y secundario pintan la tarjeta con la variante ``popup`` y
el raíl lateral con ``rail`` de ``StyledSurface``; ``ConfigCard`` pinta la
variante ``card``. Así los perfiles visuales (sólidos, degradados, halftone,
translúcidos y rectos) llegan a las superficies grandes sin duplicar colores
ni romper la sombra MultiEffect existente.
"""

from __future__ import annotations

import re
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "SecondMenu.qml"
CONFIG_CARD = REPOSITORY_ROOT / "modules" / "secondmenu" / "ConfigCard.qml"
MENUS = (APP_MENU, SECOND_MENU)
WIDGETS = (APP_MENU, SECOND_MENU, CONFIG_CARD)

CARD_RADIUS = re.compile(
    r"readonly property int cardRadius:\s*"
    r"Theme\.roundness === 0 \? 0 : Theme\.roundness \+ 8"
)


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def brace_block(text: str, start: int) -> str:
    """Bloque completo desde la llave abierta de la declaración en ``start``."""
    open_at = text.index("{", start)
    depth = 0
    index = open_at
    in_string = False
    while index < len(text):
        char = text[index]
        if in_string:
            if char == "\\":
                index += 2
                continue
            if char == '"':
                in_string = False
            index += 1
            continue
        if char == '"':
            in_string = True
        elif char == "/" and index + 1 < len(text) and text[index + 1] == "/":
            newline = text.find("\n", index)
            index = len(text) if newline == -1 else newline
            continue
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return text[start : index + 1]
        index += 1
    raise AssertionError("bloque sin cerrar")


def root_declaration(block: str) -> str:
    """Propiedades del elemento raíz del bloque, sin hijos anidados.

    Un `StyledSurface` visible puede contener hijos invisibles legítimos
    (p. ej. un `Text` medidor `visible: false`); sólo importa que la propia
    superficie no esté oculta como fuente de MultiEffect.
    """
    open_at = block.index("{")
    depth = 0
    index = open_at
    in_string = False
    chars: list[str] = []
    while index < len(block):
        char = block[index]
        if in_string:
            if depth == 1:
                chars.append(char)
            if char == "\\":
                if depth == 1 and index + 1 < len(block):
                    chars.append(block[index + 1])
                index += 2
                continue
            if char == '"':
                in_string = False
            index += 1
            continue
        if char == '"':
            in_string = True
            if depth == 1:
                chars.append(char)
            index += 1
            continue
        if char == "/" and index + 1 < len(block) and block[index + 1] == "/":
            newline = block.find("\n", index)
            index = len(block) if newline == -1 else newline
            if depth == 1:
                chars.append("\n")
            continue
        if char == "{":
            depth += 1
            if depth == 1:
                chars.append(char)
            elif chars and chars[-1] not in " \n":
                chars.append(" ")
            index += 1
            continue
        if char == "}":
            depth -= 1
            if depth == 1:
                chars.append(char)
            if depth == 0:
                break
            index += 1
            continue
        if depth == 1:
            chars.append(char)
        index += 1
    return "".join(chars)


def surface_block(text: str, element_id: str) -> str:
    """Devuelve el bloque ``StyledSurface { ... }`` con ``id: element_id``."""
    pattern = re.compile(r"StyledSurface\s*\{")
    for match in pattern.finditer(text):
        block = brace_block(text, match.start())
        if re.search(rf"^\s*id:\s*{re.escape(element_id)}\b", block, re.M):
            return block
    raise AssertionError(f"no se encontró StyledSurface con id: {element_id}")


@pytest.mark.parametrize("menu", MENUS, ids=lambda path: path.name)
def test_menu_imports_and_uses_styled_surface(menu: Path) -> None:
    text = contents(menu)

    assert 'import "../../components"' in text
    assert "StyledSurface {" in text


@pytest.mark.parametrize("menu", MENUS, ids=lambda path: path.name)
def test_menu_card_uses_popup_surface_and_keeps_shadow_source(menu: Path) -> None:
    text = contents(menu)
    block = surface_block(text, "cardSurface")

    assert "anchors.fill: parent" in block
    assert 'variant: "popup"' in block
    # La tarjeta se dibuja visible y la sombra va en su propia capa; ya no
    # depende de un StyledSurface oculto como fuente de un MultiEffect.
    assert "visible: false" not in block
    assert "layer.enabled: true" in block
    assert "layer.effect: MultiEffect" in block
    assert "source: cardSurface" not in text
    assert "anchors.fill: cardSurface" not in text


def test_no_styled_surface_is_hidden_as_a_multieffect_source() -> None:
    """Una superficie oculta usada como fuente de MultiEffect puede quedar
    transparente (Canvas sin rasterizar): barra, dock, notch, tarjetas y
    burbujas usan la superficie visible con `layer.effect: MultiEffect`."""
    root = REPOSITORY_ROOT
    offending: list[str] = []
    for folder in ("modules", "components"):
        for path in sorted((root / folder).rglob("*.qml")):
            text = contents(path)
            for match in re.finditer(r"StyledSurface\s*\{", text):
                block = brace_block(text, match.start())
                if re.search(r"^\s*visible:\s*false\s*$",
                        root_declaration(block), re.M):
                    line = text[: match.start()].count("\n") + 1
                    offending.append(f"{path.relative_to(root)}:{line}")
    assert offending == []


@pytest.mark.parametrize("menu", MENUS, ids=lambda path: path.name)
def test_menu_markers_keep_their_ids(menu: Path) -> None:
    text = contents(menu)

    for marker in ("card", "cardSurface", "cardBounds", "cardFx", "rail"):
        assert re.search(rf"^\s*id:\s*{marker}\s*$", text, re.M), (
            f"{menu.name}: falta id: {marker}"
        )

    if menu == APP_MENU:
        assert re.search(r"^\s*id:\s*searchBox\s*$", text, re.M)


@pytest.mark.parametrize("menu", MENUS, ids=lambda path: path.name)
def test_card_radius_follows_profile_roundness(menu: Path) -> None:
    text = contents(menu)
    block = surface_block(text, "cardSurface")

    assert CARD_RADIUS.search(text), (
        f"{menu.name}: el radio debe ser 0 en perfiles rectos y "
        "roundness + 8 en el resto"
    )
    assert "radius: root.cardRadius" in block


def test_card_radius_keeps_kabuto_and_liquid_glass_values() -> None:
    """La fórmula da 24 en kabuto, 22 en Liquid Glass y 0 en rectos."""
    for menu in MENUS:
        assert CARD_RADIUS.search(contents(menu))


def test_second_menu_ambient_and_border_follow_card_radius() -> None:
    text = contents(SECOND_MENU)
    ambient = text[text.index("id: musicAmbient"):text.index("id: rail")]
    border = text[text.index("// El borde de la tarjeta"):text.index("id: rail")]

    assert "radius: root.cardRadius" in ambient
    assert "radius: root.cardRadius" in border


@pytest.mark.parametrize("menu", MENUS, ids=lambda path: path.name)
def test_rail_uses_rail_surface_and_profile_radius(menu: Path) -> None:
    text = contents(menu)
    block = surface_block(text, "rail")
    head = block.split("Column", 1)[0]

    assert 'variant: "rail"' in head
    assert "Theme.roundness === 0 ? 0 : Theme.radius + 2" in head
    assert "color: Theme.chip" not in head
    assert "border.width" not in head
    assert "border.color" not in head


def test_app_menu_large_chips_use_chip_surface() -> None:
    text = contents(APP_MENU)

    for element_id in ("searchBox", "modeTabsBox"):
        block = surface_block(text, element_id)
        assert 'variant: "chip"' in block
        assert "Theme.roundness === 0 ? 0 : height / 2" in block


def test_config_card_uses_card_surface() -> None:
    text = contents(CONFIG_CARD)
    block = surface_block(text, "background")

    assert 'import "../../components"' in text
    assert "anchors.fill: parent" in block
    assert 'variant: "card"' in block
    assert "radius: Theme.radiusCard" in block
    # El root no pinta relleno propio: todo sale de StyledSurface. (Se
    # permite el token de tinta surfaceItemColor("primary") del badge.)
    assert "color: Theme.chip" not in text
    assert re.search(r"color:\s*Theme\.surface\b(?!ItemColor)", text) is None


@pytest.mark.parametrize("menu", MENUS, ids=lambda path: path.name)
def test_shadow_contract_is_preserved(menu: Path) -> None:
    text = contents(menu)

    assert "blurMax: 16" in text
    assert "shadowBlur: 0.5" in text
    assert "shadowOpacity: 0.38" in text
    assert "Behavior on shadowOpacity" not in text
    assert "BackgroundEffect" not in text
    assert "id: scrim" not in text


@pytest.mark.parametrize("widget", WIDGETS, ids=lambda path: path.name)
def test_widgets_stay_qml_pure_without_hardcoded_colors(widget: Path) -> None:
    text = contents(widget)

    assert "QtQuick.Controls" not in text
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", text), (
        f"{widget.name}: los colores salen de Theme/StyledSurface"
    )
