"""Contrato de la tarjeta unificada «Apariencia» en Configs.

Comprueba que AppearancePanel reúne en cinco pestañas la forma (FormaPanel),
el estilo visual (StyleProfilesPanel), el editor de temas y rices
(ThemeEditorPanel), la paleta y los efectos (EffectsPanel), que ShellConfigPanel
la integra una sola vez sin romper el Flickable y que elegir una paleta ya no
revierte el estilo visual elegido.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu"
STYLE_PANEL = SECOND_MENU / "StyleProfilesPanel.qml"
SHELL_PANEL = SECOND_MENU / "ShellConfigPanel.qml"
APPEARANCE_PANEL = SECOND_MENU / "AppearancePanel.qml"
STYLE_PROFILES = REPOSITORY_ROOT / "theme" / "StyleProfiles.js"
STYLE_LOADER = (
    REPOSITORY_ROOT / "tests" / "support" / "style_profiles_loader.js"
)

NEW_PROFILE_NAMES = [
    "Neón", "Aurora", "Nord", "Tokyo Night", "Gruvbox", "Brutalista",
    "ReCore", "ReCore Paper", "Nothing", "Waybar", "Tablero", "Breeze",
]


def test_appearance_panel_has_shape_style_and_palette_tabs() -> None:
    assert APPEARANCE_PANEL.is_file()
    contents = APPEARANCE_PANEL.read_text(encoding="utf-8")

    assert "ConfigCard {" in contents
    assert 'title: "Apariencia"' in contents
    assert 'glyph: "兜"' in contents
    assert "Theme.profileKanji" in contents
    assert "Theme.profileName" in contents
    assert 'property string tab: "forma"' in contents
    assert 'label: "Forma"' in contents
    assert 'label: "Estilo visual"' in contents
    assert 'label: "Editor"' in contents
    assert 'label: "Paleta"' in contents
    assert 'label: "Efectos"' in contents
    assert 'label: "Perfiles"' not in contents
    assert "SegmentedChoice {" in contents
    assert "FormaPanel {" in contents
    assert "StyleProfilesPanel {" in contents
    assert "ThemeEditorPanel {" in contents
    assert "EffectsPanel {" in contents
    assert "tab === \"forma\"" in contents
    assert "tab === \"estilo\"" in contents
    assert "tab === \"editor\"" in contents
    assert "tab === \"paleta\"" in contents
    assert "tab === \"efectos\"" in contents
    assert 'tab === "perfiles"' not in contents
    assert "QtQuick.Controls" not in contents
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", contents)


def test_appearance_panel_builds_only_the_active_tab() -> None:
    contents = APPEARANCE_PANEL.read_text(encoding="utf-8")

    # Las cinco pestañas viven en Loaders activos sólo con su pestaña: las
    # tarjetas de estilo, el editor y los efectos no se construyen ocultos.
    for tab in ("forma", "estilo", "editor", "paleta", "efectos"):
        assert f'active: appearancePanel.tab === "{tab}"' in contents, tab
    assert contents.count("Loader {") == 5
    assert contents.count("sourceComponent: Component {") == 5
    assert "FormaPanel {" in contents
    assert "StyleProfilesPanel {" in contents
    assert "ThemeEditorPanel {" in contents
    assert "EffectsPanel {" in contents
    # Los paneles ya no quedan instanciados permanentemente con `visible`.
    assert 'visible: appearancePanel.tab ===' not in contents
    assert "visible: active" in contents
    # El eje de paletas conserva su selector y su escritura independiente.
    assert "ThemeStyle.setAutoStyle(false);" in contents
    assert "ThemeStyle.setStyle(paletteCard.modelData.key);" in contents
    # El editor arranca desde la tarjeta de estilos con su señal.
    assert "onEditRequested: (id) => {" in contents
    assert "appearancePanel.tab = \"editor\";" in contents


def test_style_profiles_panel_opens_the_theme_editor_and_shows_icon_style() -> None:
    contents = STYLE_PANEL.read_text(encoding="utf-8")

    assert "signal editRequested(string id)" in contents
    assert "PillButton {" in contents
    assert 'label: "Editar tema / rice"' in contents
    assert "styleProfilesPanel.editRequested(ThemeStyle.profile)" in contents
    assert "Theme.iconStyle" in contents
    assert "Theme.profileIconStyle" in contents
    assert "StyleProfiles.profiles()" in contents
    assert "onProfileRevisionChanged()" in contents
    assert "ThemeStyle.profileRevision" in contents

    # Selector global de iconos: Lineales / Pixel / Automático.
    assert "SegmentedChoice {" in contents
    assert "options: styleProfilesPanel.iconOptions" in contents
    assert "value: ThemeStyle.iconStyle" in contents
    assert "ThemeStyle.setIconStyle(key)" in contents
    for option in (
        '{ key: "auto", label: "Automático" }',
        '{ key: "line", label: "Lineales" }',
        '{ key: "pixel", label: "Pixel" }',
    ):
        assert option in contents, option


def test_style_profiles_panel_and_appearance_expose_palette_mode() -> None:
    style_panel = STYLE_PANEL.read_text(encoding="utf-8")
    appearance = APPEARANCE_PANEL.read_text(encoding="utf-8")

    for contents, owner in (
        (style_panel, "styleProfilesPanel"),
        (appearance, "appearancePanel"),
    ):
        assert "paletteModeOptions" in contents, owner
        for option in (
            '{ key: "profile", label: "Propia" }',
            '{ key: "active", label: "Activa" }',
            '{ key: "wallpaper", label: "Fondo" }',
        ):
            assert option in contents, option
        assert f"options: {owner}.paletteModeOptions" in contents
        assert "value: Theme.profilePaletteMode" in contents
        assert "ThemeStyle.setProfilePaletteMode(key)" in contents
        assert "Theme.wallpaperPaletteAvailable" in contents

    # Tarjeta «Paleta del estilo» junto a los iconos del shell.
    assert 'text: "Paleta del estilo"' in style_panel
    for note in (
        "Usa los colores propios del perfil; si no define ninguno, sigue la paleta activa.",
        "Sigue la paleta elegida en Apariencia → Paleta (con la fuente global de acento o fondo).",
        "Usa la paleta extraída del fondo de pantalla.",
        "Aún no hay paleta del fondo extraída; se usará la paleta activa.",
    ):
        assert note in style_panel, note

    # El clic de una tarjeta de perfil sigue aplicando sólo el estilo visual.
    click_start = style_panel.index("ThemeStyle.setProfile(profileCard.modelData.id);")
    click_block = style_panel[click_start - 200:click_start + 120]
    assert "setProfilePaletteMode" not in click_block
    assert "setAutoStyle" not in click_block

    # Apariencia añade la fila «Paleta del estilo» y actualiza la nota final.
    assert 'text: "Paleta del estilo"' in appearance
    for phrase in (
        "Kabuto, Dotsquared, Material y Liquid Glass siguen la paleta activa.",
        "su paleta (Propia), la activa o la del fondo",
        "desde Estilo visual o Editor.",
    ):
        assert phrase in appearance, phrase
    # Sin pestañas ni Loaders nuevos: siguen las cinco pestañas internas.
    assert appearance.count("Loader {") == 5
    assert appearance.count("sourceComponent: Component {") == 5


def test_style_profiles_panel_is_searchable_and_marks_status() -> None:
    contents = STYLE_PANEL.read_text(encoding="utf-8")

    # Buscador y filtro por familia del catálogo, sin scrolls anidados.
    assert "property string filterText" in contents
    assert "property string filterGroup" in contents
    assert "TextInput {" in contents
    # La familia se elige con chips envueltos, no con un desplegable flotante
    # que se recortaba al filtrar el catálogo.
    assert "DropdownChoice {" not in contents
    assert "Flow {" in contents
    assert "model: styleProfilesPanel.filterGroups" in contents
    assert "function setFilterGroup(key)" in contents
    assert "styleProfilesPanel.setFilterGroup(" in contents
    assert '{ key: "shells", label: "Shells" }' in contents
    assert 'key === "nothing"' in contents
    assert 'key === "dashboard"' in contents
    assert "model: styleProfilesPanel.filteredProfiles" in contents
    assert "readonly property var filteredProfiles" in contents
    assert "function typeOf(id)" in contents
    assert "VirtualKeyboard.fieldFocused(filterInput)" in contents
    assert "Limpiar filtro" in contents
    assert "Ningún estilo coincide con el filtro" in contents

    # Badges de estado: actual y modificado si ThemeStyle lo expone.
    assert "ThemeStyle.hasProfileOverride" in contents
    assert "function hasProfileOverride(id)" in contents
    assert 'text: "Actual"' in contents
    assert 'text: "Modificado"' in contents
    assert "profileCard.modified" in contents


def test_style_profiles_panel_lists_the_profiles_and_supports_touch() -> None:
    contents = STYLE_PANEL.read_text(encoding="utf-8")
    appearance = APPEARANCE_PANEL.read_text(encoding="utf-8")

    # La UI no mantiene una lista propia: el Repeater consume el catálogo
    # filtrado y pinta nombre, kanji y vista previa de cada perfil.
    assert "profileList: StyleProfiles.profiles()" in contents
    assert "model: styleProfilesPanel.filteredProfiles" in contents
    assert "profileCard.modelData.name" in contents
    assert "profileCard.modelData.kanji" in contents
    assert "info.description" in contents
    assert "readonly property int columns: HandheldMode.enabled ? 3" in contents
    assert ": (width >= 600 ? 4 : 3)" in contents
    assert "Layout.fillWidth: true" in contents
    # El texto de la pestaña Paleta enumera los estilos de paleta fija,
    # incluidos los seis nuevos.
    for name in NEW_PROFILE_NAMES:
        assert name in appearance, name

    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = (
        "const S = require(" + json.dumps(str(STYLE_LOADER)) + ")("
        + json.dumps(str(STYLE_PROFILES)) + ");"
        "const p = S.profiles();"
        "process.stdout.write(JSON.stringify({"
        "count: p.length,"
        "ids: S.ids(),"
        "names: p.map((x) => x.name),"
        "kanjis: p.map((x) => x.kanji)"
        "}));"
    )
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["count"] == 44
    assert data["count"] == len(set(data["ids"]))
    for name in NEW_PROFILE_NAMES + [
        "Pixel 8 Bits", "Pixel Mamba", "Tinta Acuarela",
        "Acuarela Mamba", "Terminal CRT", "Textura", "Vidrio Mamba", "Tinta Mamba", "Cristal Anime", "Mamba Anime",
    ]:
        assert name in data["names"]
    assert len(data["kanjis"]) == 44
    assert all(str(kanji).strip() for kanji in data["kanjis"])


def test_style_profiles_panel_is_content_without_its_own_card() -> None:
    assert STYLE_PANEL.is_file()
    contents = STYLE_PANEL.read_text(encoding="utf-8")

    assert "ConfigCard {" not in contents
    assert "ColumnLayout {" in contents
    assert 'title: "Estilos visuales"' not in contents
    assert "StyleProfiles.profiles()" in contents


def test_style_profiles_panel_lists_all_profiles_via_styleprofiles() -> None:
    contents = STYLE_PANEL.read_text(encoding="utf-8")

    assert 'import "../../theme/StyleProfiles.js" as StyleProfiles' in contents
    assert "StyleProfiles.profiles()" in contents
    assert "Repeater {" in contents
    assert "model: styleProfilesPanel.filteredProfiles" in contents
    assert "id: profileGrid" in contents
    assert "Flow {" in contents
    assert "width: profileGrid.cellWidth" in contents
    assert "height: profileGrid.cellHeight" in contents
    assert "ThemeStyle.profile === profileCard.modelData.id" in contents


def test_style_profiles_use_styled_surface_previews() -> None:
    contents = STYLE_PANEL.read_text(encoding="utf-8")

    assert 'import "../../components"' in contents
    assert "StyledSurface {" in contents
    assert "profileId: profileCard.modelData.id" in contents
    for variant in ("popup", "bar", "dock", "chip"):
        assert f'variant: "{variant}"' in contents
    assert "radius: -1" in contents


def test_style_profiles_panel_applies_profile_without_touching_palette() -> None:
    contents = STYLE_PANEL.read_text(encoding="utf-8")

    # El estilo visual es un eje independiente: no apaga el modo automático
    # de la paleta ni aplica el perfil completo.
    assert "ThemeStyle.setAutoStyle(false);" not in contents
    assert "ThemeStyle.setProfile(profileCard.modelData.id);" in contents
    assert "ThemeStyle.applyProfile(" not in contents


def test_style_profiles_panel_uses_theme_tokens_without_controls() -> None:
    contents = STYLE_PANEL.read_text(encoding="utf-8")

    assert "QtQuick.Controls" not in contents
    assert "MouseArea" in contents
    assert "HoverHandler" in contents
    for token in (
        "Theme.m3Primary",
        "Theme.m3Outline",
        "Theme.m3OutlineVariant",
        "Theme.text",
        "Theme.textDim",
        'Theme.surfaceItemColor("primary")',
        'variant: profileCard.current\n                        ? "primary"',
        'cardHover.hovered ? "focus" : "chip"',
    ):
        assert token in contents, token
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", contents)


def test_shell_panel_integrates_the_single_appearance_card() -> None:
    shell = SHELL_PANEL.read_text(encoding="utf-8")
    appearance = APPEARANCE_PANEL.read_text(encoding="utf-8")

    assert "AppearancePanel {" in shell
    assert "id: appearanceSection" in shell
    assert "id: dashboard" in shell
    assert "id: batteryCard" in shell
    assert shell.index("id: appearanceSection") < shell.index("id: dashboard")
    # Hay una sola tarjeta de Apariencia, integrada en la shell.
    assert "id: styleProfilesSection" not in shell
    assert 'title: "Apariencia"' not in shell
    assert "StyleProfilesPanel {" not in shell
    assert "AppearancePanel {" in shell
    assert "StyleProfilesPanel {" in appearance
    assert "FormaPanel {" in appearance
    assert "contentHeight: body.implicitHeight" in shell
    assert "QtQuick.Controls" not in shell
    assert "QtQuick.Controls" not in appearance


def test_choosing_a_palette_keeps_the_visual_profile() -> None:
    contents = APPEARANCE_PANEL.read_text(encoding="utf-8")
    start = contents.index("id: paletteCard")
    click = contents.index("onClicked:", start)
    style_call = contents.index("ThemeStyle.setStyle(paletteCard.modelData.key)", click)
    handle = contents[click:style_call + 60]

    assert "ThemeStyle.setAutoStyle(false)" in handle
    assert "ThemeStyle.setStyle(paletteCard.modelData.key)" in handle
    # La paleta y el estilo visual son dimensiones independientes: elegir
    # colores no devuelve silenciosamente el perfil a Kabuto.
    assert "ThemeStyle.setProfile(" not in handle
    assert "ThemeStyle.setProfile(\"kabuto\")" not in contents
    assert handle.index("ThemeStyle.setAutoStyle(false)") < handle.index(
        "ThemeStyle.setStyle(paletteCard.modelData.key)"
    )


def test_style_catalog_comes_before_global_settings_and_keeps_cells_fixed() -> None:
    contents = STYLE_PANEL.read_text(encoding="utf-8")

    assert contents.index("id: filterFlow") < contents.index("id: profileGrid")
    assert contents.index("id: profileGrid") < contents.index(
        'text: "Ajustes generales del estilo"')
    assert contents.index("id: filterInput") < contents.index(
        'text: "Iconos del shell"')
    # Las tarjetas conservan el mismo ancho al filtrar aunque queden pocas.
    assert "readonly property real cellWidth:" in contents
    assert "readonly property real cellHeight:" in contents
    assert "Layout.preferredHeight: childrenRect.height" in contents
    assert "GridLayout {\n        id: globalSettingsGrid" in contents
