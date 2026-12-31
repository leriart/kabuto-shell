"""Contrato visual del rediseño de Configs de Kabuto Shell.

La propuesta original era una FloatingWindow independiente. En Kabuto la
categoría vive dentro del menú secundario, así que el tablero debe seguir
usando el rail global, el scroll del panel y los tokens del tema.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu"
PANEL = SECOND_MENU / "ShellConfigPanel.qml"
CARD = SECOND_MENU / "ConfigCard.qml"
ICON = SECOND_MENU / "ConfigIcon.qml"
TOGGLE = SECOND_MENU / "CompactToggle.qml"
POSITION = SECOND_MENU / "PositionPicker.qml"
SCALE = SECOND_MENU / "ScalePicker.qml"


def test_the_proposal_is_adapted_inside_the_existing_category() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert "FloatingWindow" not in contents
    assert "ShellRoot" not in contents
    assert "ConfigCard {" in contents
    assert "Flickable {" in contents
    assert "contentHeight: body.implicitHeight" in contents
    assert 'text: "Configs de Kabuto Shell"' not in contents
    assert "AppearancePanel {" in contents
    # Tablero adaptable: dos columnas en normal y una pila a ancho completo
    # en touch, con la tarjeta de modo touch/handheld como primera entrada.
    assert "readonly property bool touchLayout: HandheldMode.enabled" in contents
    assert "Math.max(leftColumn.implicitHeight" in contents
    assert "leftColumn.implicitHeight + root.dashboardGap" in contents
    assert "rightColumn.implicitHeight + root.dashboardGap" in contents
    assert contents.index("id: handheldCard") < contents.index("id: layoutCard")


def test_the_dashboard_keeps_the_existing_functional_blocks() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    appearance = (SECOND_MENU / "AppearancePanel.qml").read_text(encoding="utf-8")
    for block in (
        'title: "Barra y dock"',
        'title: "Escala"',
        'title: "Música"',
        'title: "Shell"',
        'title: "Batería"',
    ):
        assert block in contents
    assert 'title: "Apariencia"' in appearance
    assert 'title: "Estilo visual"' in appearance or 'label: "Estilo visual"' in appearance
    assert 'label: "Paleta"' in appearance
    assert 'label: "Forma"' in appearance
    assert 'label: "Editor"' in appearance
    assert 'label: "Efectos"' in appearance
    assert 'label: "Perfiles"' not in appearance

    assert "openBarDockRequested" in contents
    bar_dock = (SECOND_MENU / "BarDockPanel.qml").read_text(encoding="utf-8")
    assert "ShellLayout.setBarOnPrimary" in bar_dock
    assert "ShellLayout.setBarOnSecondary" in bar_dock
    assert "ShellLayout.setDockOnPrimary" in bar_dock
    assert "ShellLayout.setDockOnSecondary" in bar_dock
    assert "ThemeStyle.setStyle(paletteCard.modelData.key)" in appearance
    assert "onCommitted: (value) => root.setScale(value)" in contents
    assert "ScalePicker {" in contents
    assert "root.musicSettings.setVisualizer" in contents


def test_the_dashboard_uses_theme_tokens_instead_of_the_proposal_palette() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert "Theme.m3Primary" in contents
    bar_dock = (SECOND_MENU / "BarDockPanel.qml").read_text(encoding="utf-8")
    assert "Theme.m3SurfaceContainer" in bar_dock
    assert "Theme.textDim" in contents
    card = CARD.read_text(encoding="utf-8")
    assert "StyledSurface {" in card
    assert 'variant: "card"' in card
    assert "radius: Theme.radiusCard" in card
    assert "color: Theme.chip" not in card
    for hard_coded_color in ("#9333ea", "#a855f7", "#121214", "#1b1b1f"):
        assert hard_coded_color not in contents


def test_the_clipboard_card_uses_state_cli_and_privacy_note() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert 'title: "Portapapeles"' in contents
    assert 'label: "Historial del portapapeles"' in contents
    assert 'text: "Borrar historial"' in contents
    assert 'ThemeStyle.configDir + "/clipboard.json"' in contents
    assert '"kabuto-state", "set"' in contents
    assert '"enabled", enabled ? "true" : "false"' in contents
    assert '["kabuto-clipboard", "clear"]' in contents
    assert "wl-clipboard" in contents
    assert "sensible" in contents
    assert "clipboardPrefsFile" in contents
    assert "JsonAdapter {" in contents
    assert "watchChanges: true" in contents
    assert "clipboardStatus" in contents
    assert "Historial borrado." in contents
    assert "QtQuick.Controls" not in contents
    assert "python3" not in contents


def test_the_dense_categories_group_controls_in_clean_sections() -> None:
    effects = (SECOND_MENU / "EffectsPanel.qml").read_text(encoding="utf-8")
    bar_dock = (SECOND_MENU / "BarDockPanel.qml").read_text(encoding="utf-8")
    forma = (SECOND_MENU / "FormaPanel.qml").read_text(encoding="utf-8")
    shell = PANEL.read_text(encoding="utf-8")

    # Efectos: pestañas CRT / Filtros y ajustes avanzados plegados.
    assert "ConfigCard {" not in effects
    assert "Flickable {" not in effects
    assert "SegmentedChoice {" in effects
    assert 'property string section: "crt"' in effects
    assert effects.count("ExpandableBlock {") >= 2
    assert "crtAdvancedOpen" in effects
    assert "filterAdvancedOpen" in effects
    assert "Ajustes avanzados de CRT" in effects
    assert "Ajustes avanzados de imagen" in effects
    assert 'label: "Scanlines"' in effects
    assert 'label: "Intensidad"' in effects

    # Barra y dock: bloques plegables para opciones, módulos y apps ancladas.
    assert bar_dock.count("ExpandableBlock {") >= 3
    assert "component FoldHeader: StyledSurface {" in bar_dock
    assert "extraExpanded" in bar_dock
    assert "modulesExpanded" in bar_dock
    assert "pinnedExpanded" in bar_dock
    assert 'title: "Disposición"' in bar_dock
    assert 'title: "Módulos de la barra"' in bar_dock
    assert 'title: "Dock"' in bar_dock

    # Forma compacta: dock y notch se pliegan, la barra sigue a la vista.
    assert forma.count("ExpandableBlock {") >= 2
    assert "component FoldHeader: StyledSurface {" in forma
    assert "dockExpanded" in forma
    assert "notchExpanded" in forma
    assert 'text: "Notch táctil"' in forma
    assert "ThemeStyle.setShapeBar(key)" in forma
    assert "ThemeStyle.setShapeDock(key)" in forma
    assert "ThemeStyle.setShapeNotch(key)" in forma

    # Configs de la shell: bloques semánticos y visualizador por secciones.
    assert "component FoldHeader: StyledSurface {" in shell
    assert shell.count("ExpandableBlock {") >= 5
    for prop in (
        "vizPlacementExpanded",
        "vizColorExpanded",
        "vizPlaybackExpanded",
        "vizShapeExpanded",
        "vizAuraExpanded",
    ):
        assert prop in shell, prop
    for label in ("Escritorio y entrada", "Multimedia y energía",
                  "Sistema", "Datos y privacidad"):
        assert f'text: "{label}"' in shell, label
    assert shell.count("Flickable {") == 1
    for contents in (effects, bar_dock, forma, shell):
        assert "QtQuick.Controls" not in contents
        assert not re.search(r"#[0-9a-fA-F]{3,8}\b", contents)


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


def test_fold_headers_stay_outside_collapsed_blocks() -> None:
    """La cabecera de un pliegue no puede vivir dentro de su ExpandableBlock.

    Si queda dentro, al arrancar plegado el bloque oculta también la cabecera
    y desaparece la forma de abrir las opciones (el visualizador de audio se
    quedaba sin controles visibles).
    """
    panels = {
        "ShellConfigPanel.qml": PANEL,
        "EffectsPanel.qml": SECOND_MENU / "EffectsPanel.qml",
        "BarDockPanel.qml": SECOND_MENU / "BarDockPanel.qml",
        "FormaPanel.qml": SECOND_MENU / "FormaPanel.qml",
        "ThemeEditorPanel.qml": SECOND_MENU / "ThemeEditorPanel.qml",
    }
    for name, path in panels.items():
        contents = path.read_text(encoding="utf-8")
        for match in re.finditer(r"ExpandableBlock\s*\{", contents):
            block = _braced_block(contents, match.start())
            assert "FoldHeader {" not in block, (
                f"{name}: FoldHeader dentro de ExpandableBlock; "
                "la cabecera quedaría oculta al plegar"
            )

    # El visualizador arranca con sus secciones plegadas para descomprimir la
    # tarjeta y cada cabecera queda visible fuera del bloque correspondiente.
    shell = PANEL.read_text(encoding="utf-8")
    for prop in (
        "vizPlacementExpanded",
        "vizColorExpanded",
        "vizPlaybackExpanded",
        "vizShapeExpanded",
        "vizAuraExpanded",
    ):
        assert f"property bool {prop}: false" in shell, prop
        header = shell.index(f"open: root.{prop}")
        expanded = shell.index(f"expanded: root.{prop}")
        assert header < expanded, prop
        header_open = shell.rfind("FoldHeader {", 0, header)
        assert header_open >= 0, prop
        assert header_open > shell.rfind("ExpandableBlock {", 0, header), prop
        between = shell[header:expanded]
        assert "ExpandableBlock {" in between, prop
        assert "FoldHeader {" not in between, prop


def test_the_new_components_are_small_and_reusable() -> None:
    for component in (CARD, ICON, TOGGLE, POSITION, SCALE):
        assert component.is_file()
        assert component.stat().st_size < 12_000

    icon = ICON.read_text(encoding="utf-8")
    assert "Canvas" not in icon
    assert "QtQuick.Controls" not in icon
    assert 'import "../icons"' in icon
    assert 'import "../icons/LineIcons.js" as LineIcons' in icon
    assert "LineIcon {" in icon
    assert "LineIcons.lineName(root.kind)" in icon
    assert "property string kind" in icon
    assert "property color color" in icon
    assert "implicitWidth: 18" in icon
    assert "implicitHeight: 18" in icon
    assert 'return resolved.length > 0 ? resolved : "layout";' in icon

    scale = SCALE.read_text(encoding="utf-8")
    assert "property real value" in scale
    assert "property real from" in scale
    assert "property real to" in scale
    assert "property real step" in scale
    assert "signal moved(real value)" in scale
    assert "signal picked(real value)" in scale
    assert "signal committed(real value)" in scale
    assert "Accessible.role: Accessible.Slider" in scale
    assert "Keys.onPressed" in scale
    assert "HandheldMode.enabled" in scale
    assert "QtQuick.Controls" not in scale


def test_shell_config_reads_kdeglobals_from_xdg_config_home() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert "readonly property string kdeGlobalsPath" in contents
    assert 'Quickshell.env("XDG_CONFIG_HOME")' in contents
    assert 'Quickshell.env("HOME") + "/.config"' in contents
    assert 'return base + "/kdeglobals";' in contents
    assert "path: root.kdeGlobalsPath" in contents
    assert 'Quickshell.env("HOME") + "/.config/kdeglobals"' not in contents


def test_switches_wrap_long_notes_and_grow_with_content() -> None:
    switch = (SECOND_MENU / "SettingSwitch.qml").read_text(encoding="utf-8")
    compact = (SECOND_MENU / "CompactToggle.qml").read_text(encoding="utf-8")
    toggle = (SECOND_MENU / "ToggleRow.qml").read_text(encoding="utf-8")

    for name, source in (
        ("SettingSwitch.qml", switch),
        ("CompactToggle.qml", compact),
        ("ToggleRow.qml", toggle),
    ):
        assert "wrapMode: Text.WordWrap" in source, name
        assert "id: textColumn" in source, name
        assert "textColumn.implicitHeight" in source, name
        assert "implicitHeight: Math.max(" in source, name

    # El modo normal conserva sus altos mínimos de siempre.
    assert "root.touchUi ? 58 : 46" in switch
    assert "28 + (root.touchUi ? 10 : 0)" in compact
    assert "root.touchUi ? 64 : 54" in toggle


def test_shared_controls_have_keyboard_focus_and_accessibility() -> None:
    controls = {
        "SettingSwitch.qml": (
            "activeFocusOnTab: root.available",
            "Accessible.role: Accessible.CheckBox",
            "Accessible.name: root.label",
            "Accessible.description: root.note",
            "Accessible.checked: root.value",
            "Keys.onPressed: function(event)",
            "event.key === Qt.Key_Space",
            "border.color: Theme.m3Primary",
            "visible: root.activeFocus",
        ),
        "CompactToggle.qml": (
            "activeFocusOnTab: root.available",
            "Accessible.role: Accessible.CheckBox",
            "Accessible.name: root.label",
            "Accessible.description: root.description",
            "Accessible.checked: root.value",
            "Keys.onPressed: function(event)",
            "event.key === Qt.Key_Space",
            "border.color: Theme.m3Primary",
            "visible: root.activeFocus",
        ),
        "ToggleRow.qml": (
            "activeFocusOnTab: root.available",
            "Accessible.role: Accessible.CheckBox",
            "Accessible.name: root.label",
            "Accessible.description: root.note",
            "Accessible.checked: root.value",
            "Keys.onPressed: function(event)",
            "event.key === Qt.Key_Space",
            "border.color: Theme.m3Primary",
            "visible: root.activeFocus",
        ),
        "QuickTile.qml": (
            "activeFocusOnTab: root.available",
            "Accessible.role: Accessible.Button",
            "Accessible.name: root.title",
            "Accessible.description:",
            "Accessible.checked: root.active",
            "Keys.onPressed: function(event)",
            "event.key === Qt.Key_Space",
            "border.color: Theme.m3Primary",
            "visible: root.activeFocus",
        ),
        "QuickSlider.qml": (
            "activeFocusOnTab: root.available",
            "Accessible.role: Accessible.Slider",
            "Accessible.name: root.label",
            "Accessible.description: root.available",
            "Keys.onPressed: function(event)",
            "Qt.Key_Left",
            "Qt.Key_Right",
            "border.color: Theme.m3Primary",
            "visible: root.activeFocus",
        ),
        "SettingSlider.qml": (
            "activeFocusOnTab: root.available",
            "Accessible.role: Accessible.Slider",
            "Accessible.name: root.label",
            "Accessible.description:",
            "Keys.onPressed: function(event)",
            "Qt.Key_Left",
            "Qt.Key_Right",
            "border.color: Theme.m3Primary",
            "visible: root.activeFocus",
        ),
        "StepperInput.qml": (
            "activeFocusOnTab: root.available",
            "Accessible.role: Accessible.SpinBox",
            "Accessible.name: root.label",
            "Accessible.description: String(root.value)",
            "Keys.onPressed: function(event)",
            "Qt.Key_Up",
            "Qt.Key_Down",
            "showBorder: root.activeFocus || field.activeFocus",
            "borderColor: Theme.m3Primary",
        ),
        "SegmentedChoice.qml": (
            "activeFocusOnTab: control.enabled",
            # Este build de Qt no expone PageTabList: role fuera, nombre sí.
            "Accessible.name:",
            "Accessible.description:",
            "Accessible.role: Accessible.RadioButton",
            "Accessible.checked: segment.current",
            "Keys.onLeftPressed",
            "Keys.onRightPressed",
            "Keys.onUpPressed",
            "Keys.onDownPressed",
            "Keys.onSpacePressed",
            "border.color: Theme.m3Primary",
            "visible: control.activeFocus",
        ),
    }
    for filename, snippets in controls.items():
        source = (SECOND_MENU / filename).read_text(encoding="utf-8")
        for snippet in snippets:
            assert snippet in source, f"{filename}: falta {snippet!r}"
