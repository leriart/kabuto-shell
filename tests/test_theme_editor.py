"""Contrato del editor de temas y rices de Kabuto Shell.

El editor vive como pestaña «Editor» de Apariencia, usa los controles propios
del submenú (sin QtQuick.Controls) y edita el perfil activo mediante la API de
ThemeStyle/StyleProfiles: cualquier perfil integrado se edita directamente con
un override persistente del MISMO id (saveProfileOverride/resetProfileOverride)
y sólo «Duplicar como rice» crea una copia. Los cambios se organizan en
secciones internas (Perfil, Colores, Superficies, Estilo e Interfaz) con
sub-pestañas para no mostrar un muro de controles. Los campos de color
reutilizables validan hex/roles y no pintan colores fijos.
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
APPEARANCE_PANEL = SECOND_MENU / "AppearancePanel.qml"
STYLE_PANEL = SECOND_MENU / "StyleProfilesPanel.qml"
EDITOR_PANEL = SECOND_MENU / "ThemeEditorPanel.qml"
COLOR_FIELD = REPOSITORY_ROOT / "components" / "ThemeColorField.qml"
STYLE_PROFILES = REPOSITORY_ROOT / "theme" / "StyleProfiles.js"
STYLE_LOADER = (
    REPOSITORY_ROOT / "tests" / "support" / "style_profiles_loader.js"
)
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"
THEME_STYLE_FILE = REPOSITORY_ROOT / "theme" / "ThemeStyle.qml"

HEX_LITERAL = re.compile(r"#[0-9a-fA-F]{3,8}\b")
QT_RGBA_CONSTANT = re.compile(r"Qt\.rgba\(\s*[\d.]")
NAMED_UI_COLOR = re.compile(
    r'(?<![A-Za-z])(?:color|shadowColor)\s*:\s*"'
    r'(?:white|black|red|green|blue|gray|grey|yellow|orange|purple|pink|'
    r'brown|cyan|magenta|lime|navy|teal|silver|maroon|olive|aqua|fuchsia)"',
    re.IGNORECASE,
)


def text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_editor_panel_exists_as_an_appearance_tab() -> None:
    assert EDITOR_PANEL.is_file()
    editor = text(EDITOR_PANEL)
    appearance = text(APPEARANCE_PANEL)

    assert 'import "../../theme"' in editor
    assert 'import "../../components"' in editor
    assert 'import "../icons"' in editor
    assert 'import "../../theme/StyleProfiles.js" as StyleProfiles' in editor
    assert "ColumnLayout {" in editor
    assert "QtQuick.Controls" not in editor
    assert "ConfigCard {" not in editor
    # Todo vive dentro del Flickable del submenú: sin scrolls anidados.
    assert "Flickable {" not in editor
    assert "ScrollView" not in editor
    assert "ListView {" not in editor
    assert not HEX_LITERAL.search(editor), "hex literal en ThemeEditorPanel"
    assert not NAMED_UI_COLOR.search(editor)
    assert not QT_RGBA_CONSTANT.search(editor)

    assert 'key: "editor", label: "Editor"' in appearance
    assert 'key: "efectos", label: "Efectos"' in appearance
    assert 'active: appearancePanel.tab === "editor"' in appearance
    assert 'active: appearancePanel.tab === "efectos"' in appearance
    assert "ThemeEditorPanel {" in appearance
    assert "EffectsPanel {" in appearance
    assert "editor: " in appearance
    assert "efectos: " in appearance


def test_editor_uses_own_controls_and_theme_tokens() -> None:
    editor = text(EDITOR_PANEL)

    for control in (
        "StyledSurface {",
        "SettingSlider {",
        "SettingSwitch {",
        "SegmentedChoice {",
        "DropdownChoice {",
        "PillButton {",
        "ExpandableBlock {",
        "ThemeColorField {",
    ):
        assert control in editor, control

    for token in (
        "Theme.text",
        "Theme.textDim",
        "Theme.fontUI",
        "Theme.m3Primary",
        "Theme.m3OutlineVariant",
        "Theme.iconTintMuted",
        'Theme.surfaceItemColor("primary")',
        "Theme.basePalette",
        "Theme.m3Colors",
        "Theme.profileKanji",
        "Theme.profileName",
        "Theme.iconStyle",
    ):
        assert token in editor, token

    # Los cambios de sliders confirman al soltar (sin proceso por píxel).
    assert "SettingSlider {" in editor
    assert "onMoved:" in editor
    assert "onCommitted:" in editor


def test_editor_manages_builtin_profiles_and_rice_copies() -> None:
    editor = text(EDITOR_PANEL)

    assert "ThemeStyle.profileRevision" in editor
    assert "ThemeStyle.customProfiles" in editor
    assert "StyleProfiles.profiles()" in editor
    assert "StyleProfiles.profile(" in editor
    assert "StyleProfiles.factoryProfile(" in editor
    assert "ThemeStyle.setProfile(key)" in editor
    assert "ThemeStyle.isCustomProfile(" in editor
    assert "ThemeStyle.createRice(" in editor
    assert "ThemeStyle.saveRice(" in editor
    assert "ThemeStyle.saveProfileOverride(" in editor
    assert "ThemeStyle.hasProfileOverride(" in editor
    assert "ThemeStyle.resetProfileOverride(" in editor
    assert "ThemeStyle.deleteRice(" in editor
    assert "ThemeStyle.resetRice(" in editor
    assert "function ensureEditable()" in editor
    assert "function syncFromTheme()" in editor
    assert "draftRevision" in editor
    assert "Rice personalizado basado en " in editor
    assert '" Rice"' in editor

    for label in (
        "Duplicar como rice",
        "Guardar copia",
        "Eliminar rice",
        "Restablecer",
        "Restablecer perfil",
        "Perfil integrado · modificado (guardado automático)",
        "Perfil integrado · de fábrica",
        "Rice personalizado · guardado automático",
        "Integrado · modificado",
        "Nombre",
        "Kanji",
        "Descripción",
        "1 o 2 caracteres",
        "deleteArmed",
        "hasDraftOverride",
        "profileKindLabel",
    ):
        assert label in editor, label
    assert "los cambios se guardan como rice" not in editor

    # Editar un integrado ya no lo convierte en rice automáticamente.
    ensure_body = editor[
        editor.index("function ensureEditable()"):editor.index("function persistDraft()")
    ]
    assert "createRice" not in ensure_body
    assert "saveRice" not in ensure_body
    assert "return themeEditorPanel.draft;" in ensure_body
    persist_body = editor[
        editor.index("function persistDraft()"):editor.index("function previewField(")
    ]
    assert "ThemeStyle.isCustomProfile(themeEditorPanel.draft.id)" in persist_body
    assert "ThemeStyle.saveRice(themeEditorPanel.draft)" in persist_body
    assert "ThemeStyle.saveProfileOverride(themeEditorPanel.draft)" in persist_body

    # Permite restablecer campos concretos y el tema completo.
    assert "function resetField(path)" in editor
    assert "function resetPaths(paths)" in editor
    assert "function isFieldModified(path)" in editor
    assert "ThemeStyle.resetProfileOverride(" in editor
    assert "function resetCurrent()" in editor
    for path in (
        '"name"', '"kanji"', '"description"', '"roundness"', '"corners"',
        '"shadows.opacity"', '"fonts.family"', '"icons"', '"bar.shape"',
        '"dock.margin"', '"media.imageOpacity"',
    ):
        assert path in editor, path
    assert "isFieldModified(" in editor
    assert "isAnyPathModified(" in editor
    assert "resetPaths(" in editor
    assert "component ResetButton" in editor

    # Nombre/kanji/descripción se confirman y el kanji vacío no se guarda.
    assert "commitIdentity(\"name\"" in editor
    assert "commitIdentity(\"kanji\"" in editor
    assert "commitIdentity(\"description\"" in editor
    assert "rejectEmpty: true" in editor
    assert "maxLength: 2" in editor


def test_editor_switches_the_profile_palette_mode() -> None:
    editor = text(EDITOR_PANEL)

    assert "paletteModeOptions" in editor
    for option in (
        '{ key: "profile", label: "Propia" }',
        '{ key: "active", label: "Activa" }',
        '{ key: "wallpaper", label: "Fondo" }',
    ):
        assert option in editor, option

    assert "readonly property string draftPaletteMode" in editor
    assert "StyleProfiles.paletteModeOf(themeEditorPanel.draft)" in editor
    assert "draftPaletteMode === \"profile\"" in editor
    assert "draftUsesOwnColors" in editor
    assert "function setPaletteMode(mode)" in editor
    assert "StyleProfiles.PALETTE_MODES" in editor
    assert 'editField("paletteMode"' in editor

    # Fila «Fuente de paleta» al inicio de Colores, con reset por campo.
    assert '"Fuente de paleta"' in editor
    assert "options: themeEditorPanel.paletteModeOptions" in editor
    assert "value: themeEditorPanel.draftPaletteMode" in editor
    assert "themeEditorPanel.setPaletteMode(key)" in editor
    assert 'isFieldModified("paletteMode")' in editor
    assert 'resetField("paletteMode")' in editor
    assert "Paleta: \" + themeEditorPanel.paletteModeLabel(" in editor

    # Notas dinámicas según el modo y disponibilidad de la paleta del fondo.
    for note in (
        "Usa los colores propios del perfil; si no define ninguno, sigue la paleta activa.",
        "Sigue la paleta elegida en Apariencia → Paleta (con la fuente global de acento o fondo).",
        "Usa la paleta extraída del fondo de pantalla.",
        "Aún no hay paleta del fondo extraída; se usará la paleta activa.",
        "Con la paleta activa o del fondo se usan esos colores. Cambia a Propia para editar los colores del perfil.",
    ):
        assert note in editor, note
    assert "Theme.wallpaperPaletteAvailable" in editor

    # Con una paleta no propia los controles de color quedan latentes.
    assert "enabled: themeEditorPanel.draftUsesOwnColors" in editor
    assert "opacity: themeEditorPanel.draftUsesOwnColors ? 1 : 0.5" in editor
    assert editor.count("enabled: themeEditorPanel.draftUsesOwnColors") >= 4
    assert editor.count(
        "opacity: themeEditorPanel.draftUsesOwnColors ? 1 : 0.5") >= 4

    # setColorRole y applyAccent rechazan cambios latentes con un aviso.
    notice = "Cambia la fuente de paleta a Propia para editar colores."
    for signature, next_signature in (
        ("function setColorRole(role, hex)", "function resetColorRole(role)"),
        ("function applyAccent(hex)", "function resetAccent()"),
    ):
        body = editor[
            editor.index(signature):editor.index(next_signature)
        ]
        assert 'themeEditorPanel.draftPaletteMode !== "profile"' in body
        assert notice in body

    # Las paletas resueltas usan la base real del modo (perfil/fondo/activa).
    assert "Theme.basePaletteFor(draftProfile)" in editor
    assert "Theme.basePaletteFor(base)" in editor


def test_editor_exposes_every_color_control() -> None:
    editor = text(EDITOR_PANEL)

    assert "StyleProfiles.M3_TOKENS" in editor or "m3TokenList" in editor
    assert "StyleProfiles.RECORE_ACCENTS" in editor
    assert "StyleProfiles.withAccent(" in editor
    assert "StyleProfiles.resolvePalette(" in editor
    assert "Theme.basePalette" in editor
    assert "Object.assign({}, editable.colors || {}" in editor
    assert "setColorRole(" in editor
    assert "resetColorRole(" in editor
    assert "resetAllColors(" in editor
    assert "Restablecer colores" in editor
    assert '"Más colores"' in editor
    assert "extraColorsExpanded" in editor
    assert "recoreAccents" in editor
    assert "isRecoreProfile" in editor
    assert "applyAccent(" in editor
    # El acento ReCore tiene campo de color propio además de los presets y se
    # valida como hex antes de aplicar withAccent().
    assert "Acento ReCore" in editor
    assert 'currentColorFor("accent")' in editor
    assert "resetAccent(" in editor
    assert "StyleProfiles.isHexColor(requested)" in editor
    assert "StyleProfiles.isColorRole(token" in editor
    # primary y accent de ReCore comparten el mismo eje withAccent.
    assert '(token === "primary" || token === "accent")' in editor
    assert "themeEditorPanel.applyAccent(requested)" in editor
    assert "themeEditorPanel.resetAccent()" in editor
    assert "StyleProfiles.isColorRole(token, ThemeStyle.profile)" in COLOR_FIELD.read_text(
        encoding="utf-8")
    # Editar color sobre un integrado guarda override, no impide el reset.
    assert "themeEditorPanel.persistDraft()" in editor
    assert "function resetAllColors()" in editor
    assert "Los colores ya son los originales." in editor
    for label in ("Colores Material 3", "Colores", "Tinta", "Color de borde"):
        assert label in editor, label


def test_editor_exposes_complete_surface_editor() -> None:
    editor = text(EDITOR_PANEL)

    assert "StyleProfiles.SURFACE_VARIANTS" in editor or "surfaceVariants" in editor
    for variant in (
        "bg", "popup", "bar", "dock", "rail", "card", "chip", "pane",
        "common", "focus", "primary", "primaryFocus", "internalbg",
    ):
        assert f'"{variant}"' in editor, variant

    assert "StyledSurface {" in editor
    assert "variant: themeEditorPanel.selectedVariant" in editor
    assert "id: surfacePreview" in editor
    assert "id: profilePreview" in editor
    # La vista previa sigue al tema activo (override incluido) y no necesita
    # congelar profileId en el borrador.
    assert "color: surfacePreview.itemColor" in editor
    assert '"Más colores"' in editor
    assert "selectedVariant" in editor
    assert "surfaceKindOptions" in editor
    for kind in ("solid", "linear", "radial", "halftone"):
        assert f'key: "{kind}"' in editor, kind
    for field in (
        "opacity", "angle", "centerX", "centerY",
        "stops", "border", "itemColor",
        "dotMin", "dotMax", "start", "end",
        "dotColor", "backgroundColor",
    ):
        assert field in editor, field
    for button in (
        "Añadir parada",
        "Parada ",
        "Restablecer superficie",
        "resetSurface(",
        "addStop(",
        "removeStop(",
        "setStopColor(",
        "setStopPosition(",
        "setHalftoneField(",
        "previewSurfaceField(",
        "previewHalftoneField(",
    ):
        assert button in editor, button
    # Paradas en formato [color, posición].
    assert "surface.stops[index] = [String(color), position]" in editor
    assert "[[\"surfaceContainer\", 0]]" in editor


def test_editor_exposes_shape_shadows_typography_bar_and_dock() -> None:
    editor = text(EDITOR_PANEL)

    for field in (
        '"roundness"', '"corners"', '"chamfer"', '"screenCorners"',
        '"shadows.opacity"', '"shadows.blur"', '"shadows.offsetX"',
        '"shadows.offsetY"', '"shadows.color"',
        '"fonts.family"', '"fonts.serif"', '"fonts.jp"', '"fonts.mono"',
        '"fonts.size"',
        '"bar.shape"', '"bar.frame"', '"bar.frameThickness"',
        '"bar.showBorder"', '"bar.showShadow"',
        '"dock.variant"', '"dock.margin"',
        '"media.imageOpacity"', '"media.tintOpacity"',
    ):
        assert field in editor, field

    # Controles sin consumidor en el render retirados del editor: los campos
    # siguen en el modelo/sanitize de StyleProfiles por compatibilidad, pero
    # su ajuste vivo está en Apariencia → Forma y en Barra y dock.
    for dead in (
        '"fonts.kind"', '"bar.contain"', '"bar.squished"',
        '"bar.position"', '"bar.transparent"', '"dock.position"',
        '"dock.spacing"',
    ):
        assert dead not in editor, dead
    for dead_ui in (
        "fontKindOptionsFor", "setBarSquished", "setBarPillStyle",
        "barPillOptions", "barPositionOptions", "dockPositionOptions",
    ):
        assert dead_ui not in editor, dead_ui
    assert "Apariencia → Forma" in editor
    assert "Barra y dock" in editor

    for value in (
        "Noto Sans Display", "Noto Serif", "Noto Sans CJK JP",
        "Noto Sans Mono", "Pixel Operator", "Pixel Operator Mono",
        "Inter", "monospace",
        'key: "round"', 'key: "cut"',
        'key: "lip"', 'key: "contained"', 'key: "pill"',
        'key: "island"', 'key: "bezel"',
        'key: "default"', 'key: "floating"', 'key: "integrated"',
    ):
        assert value in editor, value


def test_editor_offers_line_and_pixel_icon_style() -> None:
    editor = text(EDITOR_PANEL)
    style_panel = text(STYLE_PANEL)
    theme = text(THEME)

    assert 'import "../icons"' in editor
    assert "iconOptions" in editor
    assert '{ key: "line", label: "Lineales" }' in editor
    assert '{ key: "pixel", label: "Pixel ReCord" }' in editor
    assert "draft.icons || \"line\"" in editor
    assert 'editField("icons", key)' in editor
    assert "SegmentedChoice {" in editor
    assert "Theme.iconStyle" in editor
    # La nota del estilo de iconos activo vive en el editor y en el selector.
    assert 'Iconos activos: ' in editor
    assert "Theme.iconStyle" in style_panel
    assert "Iconos activos: " in style_panel

    # Selector global claro: Automático / Lineales / Pixel persistido en
    # ThemeStyle.iconStyle y resuelto en Theme sobre el estilo del perfil.
    assert "globalIconOptions" in editor
    assert '{ key: "auto", label: "Automático" }' in editor
    assert '{ key: "line", label: "Lineales" }' in editor
    assert '{ key: "pixel", label: "Pixel" }' in editor
    assert "ThemeStyle.setIconStyle(" in editor
    assert "ThemeStyle.setIconStyle(key)" in editor
    assert "ThemeStyle.setIconStyle(\"auto\")" in editor
    assert "Iconos: Automático / Lineales / Pixel" in editor
    assert "Iconos del perfil" in editor
    assert "globalIconStyleLabel" in editor
    assert "Theme.profileIconStyle" in editor
    assert 'property string iconStyle: "auto"' in text(THEME_STYLE_FILE)
    assert "function setIconStyle(value)" in text(THEME_STYLE_FILE)
    assert "ThemeStyle.iconStyle" in theme
    assert "readonly property string iconStylePreference:" in theme
    assert "readonly property string profileIconStyle:" in theme
    assert 'theme.styleProfile.icons === "pixel" ? "pixel" : "line"' in theme
    assert "return theme.profileIconStyle;" in theme
    assert 'if (preference === "line" || preference === "pixel")' in theme


def test_editor_has_clean_internal_navigation_without_nested_scrolls() -> None:
    editor = text(EDITOR_PANEL)

    # Cabecera compacta con selector de perfil/estado y acciones.
    header = editor[:editor.index("// ── Sección: Perfil")]
    assert 'label: "Perfil o rice"' in header
    assert "themeEditorPanel.profileStateLabel" in header
    assert '"Duplicar como rice"' in header
    assert '"Restablecer perfil"' in header

    # Secciones internas: una visible cada vez con SegmentedChoice.
    for key, label in (
        ("perfil", "Perfil"),
        ("colores", "Colores"),
        ("superficies", "Superficies"),
        ("estilo", "Estilo"),
        ("interfaz", "Interfaz"),
    ):
        assert f'{{ key: "{key}", label: "{label}" }}' in editor
        assert f'visible: themeEditorPanel.editorSection === "{key}"' in editor
    assert "editorSectionOptions" in editor
    assert "value: themeEditorPanel.editorSection" in editor
    assert "themeEditorPanel.editorSection = key" in editor

    # Sub-pestañas de Estilo e Interfaz para no amontonar controles.
    for key, label in (
        ("forma", "Forma"),
        ("sombras", "Sombras"),
        ("tipografia", "Tipografía"),
        ("iconos", "Iconos"),
    ):
        assert f'{{ key: "{key}", label: "{label}" }}' in editor
        assert f'visible: themeEditorPanel.styleSection === "{key}"' in editor
    for key, label in (
        ("barra", "Barra"),
        ("dock", "Dock"),
        ("medios", "Medios"),
    ):
        assert f'{{ key: "{key}", label: "{label}" }}' in editor
        assert f'visible: themeEditorPanel.interfaceSection === "{key}"' in editor
    assert "styleSectionOptions" in editor
    assert "interfaceSectionOptions" in editor
    assert "value: themeEditorPanel.styleSection" in editor
    assert "value: themeEditorPanel.interfaceSection" in editor

    # Sin scrolls anidados ni muros de tarjetas: sólo el Flickable del submenú.
    assert "Flickable {" not in editor
    assert "ScrollView" not in editor
    assert "ListView {" not in editor
    assert "GridView {" not in editor
    assert "QtQuick.Controls" not in editor
    assert "ConfigCard {" not in editor
    # El estilo Kabuto se mantiene: superficies y tokens, no colores fijos.
    assert not HEX_LITERAL.search(editor)
    assert not NAMED_UI_COLOR.search(editor)
    assert not QT_RGBA_CONSTANT.search(editor)


def test_color_field_is_reusable_and_validates_hex() -> None:
    assert COLOR_FIELD.is_file()
    color = text(COLOR_FIELD)

    assert 'import "../theme"' in color
    assert 'import "../modules/icons"' in color
    assert "QtQuick.Controls" not in color
    assert not HEX_LITERAL.search(color), "hex literal en ThemeColorField"
    assert not NAMED_UI_COLOR.search(color)
    assert not QT_RGBA_CONSTANT.search(color)
    assert "ConfigCard {" not in color

    for token in (
        'property string label: ""',
        'property string value: ""',
        'property string fallback: ""',
        'property bool compact: false',
        "signal edited(string hex)",
        "signal resetRequested()",
        "function normalizeHex(",
        "function isValid(",
        "function commitText(",
        "TextInput {",
        "StyledSurface {",
        '"RRGGBB"',
        "root.edited(next)",
        "root.resetRequested()",
        "input.text = root.value",
        "Theme.m3Primary",
        "Theme.m3OutlineVariant",
        "Theme.text",
        "Theme.textDim",
        "Theme.fontUI",
        "Theme.iconTintMuted",
        # 3, 4, 6 u 8 cifras hex, sin guardar el patrón como literal de color.
        "0-9a-fA-F",
    ):
        if token == "0-9a-fA-F":
            assert "0-9a-fA-F" in color
            continue
        assert token in color, token

    # Usa el espacio de teclado virtual del resto de paneles táctiles.
    assert "VirtualKeyboard.fieldFocused" in color
    assert "VirtualKeyboard.fieldBlurred" in color


def test_styleprofiles_calls_are_known_top_level_functions() -> None:
    js = text(STYLE_PROFILES)
    declared = set(re.findall(r"^function\s+([A-Za-z_]\w*)\s*\(", js, re.M))
    # API de rices que ThemeStyle/StyleProfiles están incorporando en paralelo.
    pending = {
        "withAccent", "sanitizeCustomProfile", "normalizeCrt",
        "isCustomId", "isBuiltinId",
    }
    called: set[str] = set()
    for path in (EDITOR_PANEL, APPEARANCE_PANEL, STYLE_PANEL, COLOR_FIELD):
        source = re.sub(r"/\*.*?\*/", " ", text(path), flags=re.S)
        source = re.sub(r"//[^\n]*", " ", source)
        called.update(re.findall(r"StyleProfiles\.([A-Za-z_]\w*)\s*\(", source))
    missing = sorted(called - declared - pending)
    assert not missing, f"funciones StyleProfiles inexistentes: {missing}"
    assert {"profiles", "profile", "resolvePalette"}.issubset(called)


def test_style_profiles_rice_api_harness() -> None:
    js = text(STYLE_PROFILES)
    has_api = (
        "function withAccent(" in js
        and re.search(r"\bRECORE_ACCENTS\b", js) is not None
    )
    if not has_api:
        pytest.skip("API de rices de StyleProfiles pendiente en Theme/StyleProfiles")
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")

    script = r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
const accentsJson = JSON.stringify(S.RECORE_ACCENTS || []);
const accentHexes = accentsJson.match(/#[0-9a-fA-F]{6}/g) || [];
const firstHex = accentHexes.length > 0 ? accentHexes[0] : "#00aaff";
const before = JSON.stringify(S.profile("recore"));
const accentResult = S.withAccent("recore", firstHex);
const after = JSON.stringify(S.profile("recore"));
const resultJson = JSON.stringify(accentResult || null);
const result = {
  count: S.profiles().length,
  hasBuiltin: S.isBuiltinId ? S.isBuiltinId("kabuto") : null,
  kabutoCustom: S.isCustomId ? S.isCustomId("kabuto") : null,
  accentCount: accentHexes.length,
  accentHex: firstHex,
  accentHasHex: resultJson.toLowerCase().indexOf(firstHex.toLowerCase()) !== -1,
  accentId: accentResult ? accentResult.id : null,
  immutable: before === after,
  normalized: S.normalizeId("kabuto"),
  tokens: S.M3_TOKENS.length,
  variants: S.SURFACE_VARIANTS.length
};
process.stdout.write(JSON.stringify(result));
""".replace("__MODULE__", json.dumps(str(STYLE_PROFILES))).replace(
    "__LOADER__", json.dumps(str(STYLE_LOADER))
)
    result = subprocess.run(  # noqa: S603
        [node, "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["count"] >= 20
    assert data["normalized"] == "kabuto"
    assert data["tokens"] >= 17
    assert data["variants"] >= 13
    if data["hasBuiltin"] is not None:
        assert data["hasBuiltin"] is True
        assert data["kabutoCustom"] is False
    assert data["immutable"] is True
    assert data["accentCount"] >= 2
    assert data["accentId"] == "recore"
    assert data["accentHasHex"] is True


def test_editor_screen_corners_use_global_theme_style_setting() -> None:
    editor = text(EDITOR_PANEL)

    assert "function setScreenCorners(value)" in editor
    assert "function resetScreenCorners()" in editor
    assert "function isScreenCornersModified()" in editor
    assert "value: ThemeStyle.screenCorners" in editor
    assert "onToggled: themeEditorPanel.setScreenCorners(" in editor
    assert "!ThemeStyle.screenCorners" in editor
    assert "ThemeStyle.setScreenCorners(wanted)" in editor
    assert "ThemeStyle.setScreenCorners(base)" in editor
    assert 'themeEditorPanel.editField("screenCorners", wanted)' in editor
    assert "visible: themeEditorPanel.isScreenCornersModified()" in editor
    assert "onActivated: themeEditorPanel.resetScreenCorners()" in editor
    assert 'onToggled: themeEditorPanel.editField("screenCorners"' not in editor

    set_body = editor[
        editor.index("function setScreenCorners(value)"):
        editor.index("function resetScreenCorners()")
    ]
    assert "ThemeStyle.setScreenCorners" in set_body
    assert 'editField("screenCorners"' in set_body
    assert 'draftBool("screenCorners"' in set_body
    reset_body = editor[
        editor.index("function resetScreenCorners()"):
        editor.index("function isScreenCornersModified()")
    ]
    assert "ThemeStyle.setScreenCorners" in reset_body
    assert 'resetField("screenCorners")' in reset_body


def test_editor_uses_font_mono_in_value_fields_without_dead_kind() -> None:
    editor = text(EDITOR_PANEL)

    # fonts.kind no tiene consumidor en el render: se retira del editor y los
    # campos de valores usan Theme.fontMono (fonts.mono sí llega al tema).
    assert "fontKindOptionsFor" not in editor
    assert '"fonts.kind"' not in editor
    for path in (
        COLOR_FIELD,
        REPOSITORY_ROOT / "modules" / "music" / "visualizer" / "VizHexField.qml",
        SECOND_MENU / "EffectsPanel.qml",
        SECOND_MENU / "StepperInput.qml",
    ):
        assert "Theme.fontMono" in text(path), path.name


def test_color_fields_sync_external_values_and_blur_on_reset() -> None:
    color = text(COLOR_FIELD)
    viz = text(
        REPOSITORY_ROOT / "modules" / "music" / "visualizer" / "VizHexField.qml"
    )
    effects = text(SECOND_MENU / "EffectsPanel.qml")
    shell = text(SECOND_MENU / "ShellConfigPanel.qml")

    # ThemeColorField: sincroniza valores externos si no se está editando y
    # suelta el foco antes de restablecer.
    assert 'property string syncedText: ""' in color
    assert "function syncText(force)" in color
    assert "const editing = input.activeFocus && input.text !== root.syncedText;" in color
    assert "onValueChanged: root.syncText()" in color
    assert "Component.onCompleted: root.syncText(true)" in color
    reset_block = color[color.index("id: resetButton"):]
    assert "input.focus = false;" in reset_block
    assert reset_block.index("input.focus = false;") < reset_block.index(
        "root.resetRequested();")
    assert "root.syncText(true);" in reset_block

    # VizHexField conserva la confirmación al perder foco y añade el blur
    # explícito para los botones externos.
    assert 'property string syncedText: ""' in viz
    assert "function syncText(force)" in viz
    assert "const editing = input.activeFocus && input.text !== root.syncedText;" in viz
    assert "function blurInput()" in viz
    assert "input.focus = false;" in viz
    assert "onActiveFocusChanged: if (!activeFocus) root.commitText()" in viz
    assert "Component.onCompleted: root.syncText(true)" in viz

    # EffectsPanel sincroniza tintColor externo aunque tenga foco si no se
    # edita, y «Quitar filtro» suelta el foco antes de limpiar.
    assert 'property string syncedTint: ""' in effects
    assert "function syncTint(force)" in effects
    assert "const editing = tintInput.activeFocus" in effects
    assert "effectsPanel.syncTint(false);" in effects
    assert "Component.onCompleted: effectsPanel.syncTint(true)" in effects
    clear_tail = effects[effects.index("id: clearFilterButton"):]
    assert "tintInput.focus = false;" in clear_tail
    assert clear_tail.index("tintInput.focus = false;") < clear_tail.index(
        "ScreenFilterSettings.clearFilter();")

    # El campo de tinte comparte la integración táctil/accesible de
    # ThemeColorField: teclado virtual, hint y rol accesible.
    tint_block = effects[effects.index("id: tintInput"):]
    tint_block = tint_block[:tint_block.index("onEditingFinished:")]
    assert "activeFocusOnPress: true" in tint_block
    assert "inputMethodHints: Qt.ImhNoPredictiveText" in tint_block
    assert "VirtualKeyboard.fieldFocused(tintInput);" in tint_block
    assert "VirtualKeyboard.fieldBlurred(tintInput);" in tint_block
    assert "Accessible.role: Accessible.EditableText" in tint_block
    assert 'Accessible.name: "Color de tinte"' in tint_block
    assert "Accessible.focusable: true" in tint_block

    # ShellConfigPanel suelta los campos hex al volver a la paleta del tema.
    assert "function blurVizColorFields()" in shell
    assert "root.blurVizColorFields();" in shell
    assert shell.index("root.blurVizColorFields();") < shell.index(
        "root.musicSettings.clearVizColor();")

    # ThemeEditorPanel: EditorTextField sincroniza externos igual y el botón
    # de restablecer suelta el foco antes de emitir.
    editor = text(EDITOR_PANEL)
    assert "property string syncedText: \"\"" in editor
    assert "function syncText(force)" in editor
    assert "const editing = input.activeFocus && input.text !== textField.syncedText;" in editor
    assert "Component.onCompleted: textField.syncText(true)" in editor
    reset_block = editor[
        editor.index("component ResetButton"):
        editor.index("// ── Utilidades del borrador")
    ]
    assert "resetButton.forceActiveFocus();" in reset_block
    assert reset_block.index("resetButton.forceActiveFocus();") < reset_block.index(
        "resetButton.activated();")


def test_editor_keeps_the_global_screen_corners_in_sync_with_its_draft() -> None:
    """Restablecer el bloque de esquinas o elegir chaflán también apaga el
    ajuste global de ThemeStyle, no sólo el campo del borrador."""
    editor = text(EDITOR_PANEL)

    reset = editor[editor.index("function resetPaths(paths)"):
                    editor.index("function resetField(path)")]
    assert 'list.indexOf("screenCorners") !== -1' in reset
    assert "ThemeStyle.setScreenCorners(" in reset

    corners = editor[editor.index("function setCorners(key)"):
                     editor.index("Timer {\n        id: deleteTimer")]
    assert 'if (editable.corners === "cut")' in corners
    assert "ThemeStyle.setScreenCorners(false);" in corners


def test_editor_resets_scroll_on_section_change() -> None:
    editor = text(EDITOR_PANEL)
    appearance = text(APPEARANCE_PANEL)

    assert "function scrollToTop()" in editor
    assert "host.contentY = 0;" in editor
    assert "let host = themeEditorPanel.parent;" in editor
    assert "onEditorSectionChanged: themeEditorPanel.scrollToTop()" in editor
    assert "onStyleSectionChanged: themeEditorPanel.scrollToTop()" in editor
    assert "onInterfaceSectionChanged: themeEditorPanel.scrollToTop()" in editor

    assert "function scrollToTop()" in appearance
    assert "host.contentY = 0;" in appearance
    assert "let host = appearancePanel.parent;" in appearance
    assert "onTabChanged: appearancePanel.scrollToTop()" in appearance


def test_editor_preview_sliders_restore_draft_when_drag_is_canceled() -> None:
    editor = text(EDITOR_PANEL)
    slider = text(SECOND_MENU / "SettingSlider.qml")

    assert "signal canceled(real value)" in slider
    assert "root.canceled(root.pressValue);" in slider
    assert "onCanceled:" in slider

    # Cada deslizador con vista previa restaura el último valor confirmado
    # (pressValue) por la misma ruta de preview, sin persistir el borrador.
    assert editor.count(
        "onCanceled: (value) => themeEditorPanel.previewField(") >= 8
    assert "onCanceled: (value) => themeEditorPanel.previewSurfaceField(" in editor
    assert "onCanceled: (value) => themeEditorPanel.previewSurfaceBorder(" in editor
    assert "onCanceled: (value) => themeEditorPanel.previewHalftoneField(" in editor
    for signature in (
        "function previewField(path, value)",
        "function previewSurfaceField(field, value)",
        "function previewSurfaceBorder(field, value)",
        "function previewHalftoneField(field, value)",
    ):
        start = editor.index(signature)
        next_fn = editor.find("\n    function ", start + len(signature))
        body = editor[start:next_fn if next_fn != -1 else len(editor)]
        assert "persistDraft" not in body, signature


def test_appearance_and_effects_document_the_override_contract() -> None:
    appearance = text(APPEARANCE_PANEL)
    effects = text(SECOND_MENU / "EffectsPanel.qml")
    editor = text(EDITOR_PANEL)

    assert "override del mismo id" in appearance
    assert "«Duplicar como rice» crea una copia" in appearance
    assert "se guardan como rice copia" not in appearance
    assert "override del mismo id" in effects
    assert "«Duplicar como rice» crea una copia" in effects
    assert "se crea un rice propio" not in effects
    assert "los cambios se guardan como rice" not in editor
