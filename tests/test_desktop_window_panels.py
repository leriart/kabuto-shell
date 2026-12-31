import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu"
BEHAVIOR = SECOND_MENU / "WindowBehaviorPanel.qml"


def test_window_behavior_panel_reads_and_applies_through_the_cli() -> None:
    contents = BEHAVIOR.read_text(encoding="utf-8")
    assert '"kabuto-wm"' in contents
    assert '"window-behavior"' in contents
    assert '"--set"' in contents
    assert "root.pendingAssignment" in contents
    assert "No se pudo leer el comportamiento" in contents
    assert "onExited: (exitCode) =>" in contents


def test_window_behavior_panel_does_not_talk_to_the_system() -> None:
    contents = BEHAVIOR.read_text(encoding="utf-8")
    assert ".config/niri" not in contents
    assert "niri msg" not in contents
    assert "FileView" not in contents
    assert "QtQuick.Controls" not in contents


def test_window_behavior_panel_has_the_two_instant_switches() -> None:
    contents = BEHAVIOR.read_text(encoding="utf-8")
    assert "ConfigCard {" in contents
    assert 'title: "Comportamiento"' in contents
    assert 'iconKind: "behavior"' in contents
    assert "subtitle:" not in contents
    assert "function subtitleText()" not in contents
    assert '"Enfoque auto: sí"' not in contents
    assert '"Centrar: sí"' not in contents
    assert 'label: "Enfoque automático"' in contents
    assert 'label: "Centrar ventanas"' in contents
    assert "note:" not in contents
    assert "root.toggleFocusFollowsMouse()" in contents
    assert "root.toggleCenterWindows()" in contents
    assert 'text: "Aplicar"' not in contents
    assert "focusFollowsMouse=" in contents
    assert "centerWindows=" in contents


def test_shared_components_are_reusable_and_token_driven() -> None:
    for name in (
        "DropdownChoice.qml",
        "SettingSwitch.qml",
        "SettingSlider.qml",
        "StepperInput.qml",
    ):
        path = SECOND_MENU / name
        assert path.is_file()
        # DropdownChoice suma el contrato táctil (arrastre con inercia, capa
        # modal de cierre exterior, objetivos de 40-44 px, navegación por
        # teclado y elevación temporal de ancestros/clip al abrir); el resto
        # de controles compartidos mantiene el límite compacto original.
        size_limit = 30_000 if name == "DropdownChoice.qml" else 12_000
        assert path.stat().st_size < size_limit
        contents = path.read_text(encoding="utf-8")
        assert "Theme.m3Primary" in contents or "Theme.text" in contents
        assert "QtQuick.Controls" not in contents
        assert "Flickable" not in contents

    dropdown = (SECOND_MENU / "DropdownChoice.qml").read_text(encoding="utf-8")
    assert "property int visibleRows: 6" in dropdown
    assert "function scrollRows(delta)" in dropdown
    assert "onWheel:" in dropdown
    assert "root.forceActiveFocus();" in dropdown
    assert "root.toggleOpen()" in dropdown

    slider = (SECOND_MENU / "SettingSlider.qml").read_text(encoding="utf-8")
    assert "signal moved(real value)" in slider
    assert "signal committed(real value)" in slider
    assert "onReleased:" in slider

    stepper = (SECOND_MENU / "StepperInput.qml").read_text(encoding="utf-8")
    assert "signal valueEdited(int value)" in stepper
    assert "onEditingFinished: root.commitText()" in stepper
    assert "root.stepBy(1)" in stepper
    assert "root.stepBy(-1)" in stepper


def test_shared_card_lets_the_content_size_the_card() -> None:
    card = (SECOND_MENU / "ConfigCard.qml").read_text(encoding="utf-8")
    assert "property int headerActionWidth: 200" in card
    assert "implicitHeight: 14 + header.height + 8" in card
    assert "contentLayout.implicitHeight" in card


def test_window_behavior_panel_keeps_two_fixed_rows_with_air_below() -> None:
    contents = BEHAVIOR.read_text(encoding="utf-8")
    assert "contentSpacing: 6" in contents
    assert "Layout.fillHeight: true" not in contents
    assert "compact: true" not in contents
    assert "elide: Text.ElideRight" in contents


def test_dropdown_follows_the_quick_settings_floating_menu_style() -> None:
    dropdown = (SECOND_MENU / "DropdownChoice.qml").read_text(encoding="utf-8")
    assert "property bool compact: false" in dropdown
    assert "visible: opacity > 0" in dropdown
    assert "opacity: root.open ? 1 : 0" in dropdown
    assert "Behavior on opacity" in dropdown
    # Fundido puro, sin escala ni deslizamiento desde el disparador.
    assert "scale: root.open ? 1.0 : 0.96" not in dropdown
    assert "Behavior on scale" not in dropdown
    assert "transform: Translate" not in dropdown
    assert "Behavior on y" not in dropdown
    assert "radius: Theme.radius + 4" in dropdown
    assert "StyledSurface {" in dropdown
    assert 'variant: "internalbg"' in dropdown
    assert 'variant: root.open ? "focus" : "internalbg"' not in dropdown
    assert "showBorder: true" in dropdown
    # Navegación por teclado y flechas lineales (sin glifos Unicode).
    assert "activeFocusOnTab: root.available" in dropdown
    assert "property bool keyboardFocus: false" in dropdown
    assert "root.activeFocus && root.keyboardFocus" in dropdown
    assert "Keys.onPressed:" in dropdown
    assert 'name: root.open ? "chevron-up" : "chevron-down"' in dropdown
    assert 'name: "chevron-up"' in dropdown
    assert 'name: "chevron-down"' in dropdown
    assert "▴" not in dropdown and "▾" not in dropdown
    assert 'variant: "popup"' in dropdown
    assert "showBorder: true" in dropdown
    assert 'variant: optionRow.current ? "primary" : "focus"' in dropdown
    assert 'Theme.surfaceItemColor("primary")' in dropdown
    assert "radius: root.compact ? 8 : 10" in dropdown
    assert "borderColor: root.open ? Theme.m3Primary : Theme.m3OutlineVariant" in dropdown
    assert "borderColor: Theme.m3Outline" in dropdown


def test_shared_card_exposes_compact_content_spacing() -> None:
    card = (SECOND_MENU / "ConfigCard.qml").read_text(encoding="utf-8")
    assert "property int contentSpacing: 8" in card
    assert "spacing: root.contentSpacing" in card


def test_shared_components_expose_compact_variants() -> None:
    for name in (
        "SettingSwitch.qml",
        "SettingSlider.qml",
        "StepperInput.qml",
        "SegmentedChoice.qml",
    ):
        contents = (SECOND_MENU / name).read_text(encoding="utf-8")
        assert "property bool compact: false" in contents


def test_open_dropdowns_lift_their_card_above_the_neighbours() -> None:
    monitors = (SECOND_MENU / "MonitorsPanel.qml").read_text(encoding="utf-8")
    keyboard = (SECOND_MENU / "KeyboardLayoutPanel.qml").read_text(encoding="utf-8")
    assert "id: resolutionDropdown" in monitors
    assert "z: resolutionDropdown.open ? 30 : 0" in monitors
    assert "id: variantDropdown" in keyboard
    assert "z: variantDropdown.open ? 30 : 0" in keyboard

    # Los desplegables del Visualizador de audio (Esquinas, Crecimiento y las
    # filas de Campo/aura) también elevan su contenedor para no quedar bajo
    # los deslizadores siguientes.
    config = (SECOND_MENU / "ShellConfigPanel.qml").read_text(encoding="utf-8")
    assert config.count("z: 10") >= 3
    assert "id: vizEnumDropdown" in config
    assert "z: vizEnumDropdown.open ? 30 : 0" in config


def test_desktop_cards_and_controls_avoid_pure_black_surfaces() -> None:
    for name in (
        "DropdownChoice.qml",
        "SettingSwitch.qml",
        "SettingSlider.qml",
        "StepperInput.qml",
        "MonitorsPanel.qml",
        "KeyboardLayoutPanel.qml",
        "WindowBehaviorPanel.qml",
        "DesktopConfigsPanel.qml",
    ):
        contents = (SECOND_MENU / name).read_text(encoding="utf-8")
        assert not re.search(
            r"Theme\.(?:m3Surface|m3SurfaceContainer|surface)\b", contents
        ), name


def test_dropdown_supports_swatch_options_and_upward_opening() -> None:
    dropdown = (SECOND_MENU / "DropdownChoice.qml").read_text(encoding="utf-8")
    assert "property bool opensUpward: false" in dropdown
    assert "function swatchFor(key)" in dropdown
    assert "id: currentSwatch" in dropdown
    assert "id: optionSwatch" in dropdown
    assert "top: root.opensUpward ? undefined : button.bottom" in dropdown
    assert "bottom: root.opensUpward ? button.top : undefined" in dropdown


def test_dropdown_touch_metrics_use_touch_targets_and_visible_pagers() -> None:
    dropdown = (SECOND_MENU / "DropdownChoice.qml").read_text(encoding="utf-8")
    assert "readonly property bool touchUi: HandheldMode.enabled" in dropdown
    assert "readonly property int rowHeight: root.touchUi" in dropdown
    assert "? 44" in dropdown
    assert "font.pixelSize: root.touchUi" in dropdown
    assert "? 13" in dropdown
    # Flechas de página de 40 px en táctil sobre StyledSurface chip siempre
    # visible (no dependen de hover).
    assert dropdown.count("width: root.touchUi ? 40 : 22") == 2
    assert dropdown.count("height: root.touchUi ? 40 : 18") == 2
    assert "onClicked: root.scrollPage(-1)" in dropdown
    assert "onClicked: root.scrollPage(1)" in dropdown
    assert 'variant: "chip"' in dropdown


def test_dropdown_closes_on_outside_tap_without_panel_window() -> None:
    dropdown = (SECOND_MENU / "DropdownChoice.qml").read_text(encoding="utf-8")
    assert "PanelWindow" not in dropdown
    assert "QtQuick.Controls" not in dropdown
    start = dropdown.index("id: outsideCatcher")
    end = dropdown.index("id: button", start)
    catcher = dropdown[start:end]
    assert "visible: root.open" in catcher
    assert "enabled: root.open" in catcher
    assert "acceptedButtons: Qt.AllButtons" in catcher
    assert "preventStealing: true" in catcher
    assert "mouse.accepted = true" in catcher
    assert "root.open = false" in catcher
    assert "z: 0" in catcher
    button = dropdown[end:dropdown.index("id: list", end)]
    assert "z: 1" in button
    assert "z: 80" in dropdown
    destruction = dropdown.split("Component.onDestruction:", 1)[1].split(
        "onOpenChanged:", 1
    )[0]
    assert "root.open = false;" in destruction
    assert "root.restoreAncestors();" in destruction
    assert "onVisibleChanged:" in dropdown


def test_dropdown_scrolls_by_drag_with_simple_inertia() -> None:
    dropdown = (SECOND_MENU / "DropdownChoice.qml").read_text(encoding="utf-8")
    assert "Flickable" not in dropdown
    assert "function beginDrag(sceneY)" in dropdown
    assert "function dragTo(sceneY)" in dropdown
    assert "function endDrag()" in dropdown
    assert "function stepInertia()" in dropdown
    assert "id: inertiaTimer" in dropdown
    assert "preventStealing: true" in dropdown
    assert "onPositionChanged:" in dropdown
    assert "root.dragOffset" in dropdown
    assert "y: 8 - root.startIndex * root.rowHeight - root.dragOffset" in dropdown


def test_dropdown_caps_height_to_scroll_host_and_respects_upward() -> None:
    dropdown = (SECOND_MENU / "DropdownChoice.qml").read_text(encoding="utf-8")
    assert "property real availableSpace: 0" in dropdown
    assert "function findScrollHost()" in dropdown
    assert "function updateAvailableSpace()" in dropdown
    assert "height: root.listHeight" in dropdown
    assert "Math.min(root.shownRows * root.rowHeight + 16, root.availableSpace)" in dropdown
    assert "root.opensUpward" in dropdown


def test_setting_switch_keeps_the_off_track_visible_without_neutral_border() -> None:
    switch = (SECOND_MENU / "SettingSwitch.qml").read_text(encoding="utf-8")
    assert "StyledSurface {" in switch
    assert 'variant: "internalbg"' in switch
    assert 'variant: root.value ? "primary" : "chip"' in switch
    assert 'Theme.surfaceItemColor("primary")' in switch
    assert "showBorder: false" in switch
    assert "Theme.m3OutlineVariant" not in switch
    assert "right: track.left" in switch

    slider = (SECOND_MENU / "SettingSlider.qml").read_text(encoding="utf-8")
    assert "implicitHeight: root.compact" in slider
    assert "(root.touchUi ? 36 : 23)" in slider
    assert "(root.touchUi ? 46 : 34)" in slider
    assert "verticalCenter: parent.verticalCenter" in slider
    assert "StyledSurface {" in slider
    assert 'variant: "internalbg"' in slider
    assert 'variant: "primary"' in slider
    assert "Theme.m3OutlineVariant" in slider
    assert "Theme.m3Outline" in slider
    assert "border.color: Theme.m3Outline" not in slider


def test_stepper_and_apply_controls_have_no_neutral_border() -> None:
    stepper = (SECOND_MENU / "StepperInput.qml").read_text(encoding="utf-8")
    assert "Theme.m3OutlineVariant" not in stepper
    assert "border.width" not in stepper

    for name in ("KeyboardLayoutPanel.qml", "MonitorsPanel.qml"):
        contents = (SECOND_MENU / name).read_text(encoding="utf-8")
        assert "Theme.m3OutlineVariant" not in contents
