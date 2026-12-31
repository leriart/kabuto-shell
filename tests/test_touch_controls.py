"""Contrato de controles táctiles para la ROG Ally.

Comprueba que las interacciones que antes dependían sólo del hover, del clic
derecho o de la rueda tengan un camino táctil: revelar barra/dock tocando el
filo, pulsación larga para menús contextuales y deslizadores que no pierden
el arrastre frente al Flickable del panel.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
DOCK_APP = REPOSITORY_ROOT / "modules" / "dock" / "DockApp.qml"
APP_TILE = REPOSITORY_ROOT / "modules" / "appmenu" / "AppTile.qml"
VOLUME_CHIP = REPOSITORY_ROOT / "modules" / "bar" / "VolumeChip.qml"
TRAY = REPOSITORY_ROOT / "modules" / "bar" / "Tray.qml"
QUICK_SLIDER = REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSlider.qml"
MUSIC = REPOSITORY_ROOT / "modules" / "secondmenu" / "MusicPanel.qml"
INTEGRATED = REPOSITORY_ROOT / "modules" / "dock" / "IntegratedDock.qml"
MUSIC_WIDGET = REPOSITORY_ROOT / "modules" / "dock" / "MusicWidget.qml"
WORKSPACES_SERVICE = REPOSITORY_ROOT / "modules" / "bar" / "WorkspacesService.qml"
TOUCH_JS = REPOSITORY_ROOT / "theme" / "TouchGestures.js"
SHELL = REPOSITORY_ROOT / "shell.qml"
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"


def test_bar_and_dock_can_be_revealed_by_touch() -> None:
    theme = THEME.read_text(encoding="utf-8")
    assert "property int dockHotEdge: 16" in theme
    assert "property int barHotEdge: 16" in theme
    assert "property int touchRevealHold: 12000" in theme

    for path in (BAR, DOCK):
        contents = path.read_text(encoding="utf-8")
        assert "id: revealArea" in contents
        assert "onPressed:" in contents
        assert ".touchHide.restart()" in contents
        assert "acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton" in contents


def test_touch_handle_and_outside_catchers_listen_to_touchscreen() -> None:
    """El dedo real llega como TouchScreen y puede no sintetizar ratón.

    El asa del notch y los capturadores exteriores de barra/dock escuchan
    además con PointHandler pasivo (mismo patrón que la reveal táctil de
    barra/dock); el MouseArea sigue mandando para el ratón.
    """
    notch = (REPOSITORY_ROOT / "modules" / "touch" / "WindowNotch.qml").read_text(
        encoding="utf-8")
    assert "PointerDevice.TouchScreen | PointerDevice.Pen" in notch
    # El asa sólo existe recogido: tocarla siempre despliega con reveal()
    # (idempotente). toggle() alternaba abrir/cerrar y, si el mismo toque
    # llegaba sintetizado como ratón y como TouchScreen, se cancelaba.
    assert "root.reveal()" in notch.split("id: handleMouse")[1]
    assert "root.toggle()" not in notch
    # Como en la barra y el dock, el MouseArea de revelación es hijo directo
    # del hitArea (anchors.fill: parent): ni hermano fuera ni tras una capa
    # Item intermedia con visible condicional.
    hit_area = notch.split("id: hitArea")[1].split("id: edgeHandle")[0]
    assert "id: handleMouse" in hit_area
    assert "anchors.fill: parent" in hit_area
    assert "id: handleHit" not in hit_area
    # Overlay + máscara Region: queda por encima de ventanas a pantalla
    # completa y la máscara limita la interacción al asa o al notch, sin
    # bloquear el resto de la pantalla. No se usa Top sin máscara.
    assert "WlrLayershell.layer: WlrLayer.Overlay" in notch
    assert "WlrLayershell.layer: WlrLayer.Top" not in notch
    assert "mask: Region { item: hitArea }" in notch
    for path in (BAR, DOCK):
        contents = path.read_text(encoding="utf-8")
        catcher = contents.split("id: outsideTapCatcher")[1] \
            if "outsideTapCatcher" in contents else \
            contents.split("id: menuClickCatcher")[1]
        assert "PointerDevice.TouchScreen | PointerDevice.Pen" in catcher
        assert "dismissTouchReveal()" in catcher


def test_touch_gestures_map_directions_to_actions() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = f"""
const G = require({json.dumps(str(TOUCH_JS))});
const out = {{
  short: G.direction(0, 0, 10, 5, 36),
  right: G.direction(0, 0, 80, 10, 36),
  sideWithDrift: G.direction(0, 0, 45, 55, 36),
  left: G.direction(0, 0, -60, 0, 36),
  down: G.direction(0, 0, 10, 80, 36),
  up: G.direction(0, 0, 0, -60, 36),
  apps: G.actionForSwipe("up"),
  quick: G.actionForSwipe("down"),
  next: G.actionForSwipe("left"),
  prev: G.actionForSwipe("right"),
  empty: G.actionForSwipe("nope"),
  stepNext: G.workspaceStep("left"),
  stepPrev: G.workspaceStep("right"),
  dismissDown: G.isDismissSwipe("down"),
  dismissUp: G.isDismissSwipe("up")
}};
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=30, check=False
    )
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout) == {
        "short": "",
        "right": "right",
        "sideWithDrift": "right",
        "left": "left",
        "down": "down",
        "up": "up",
        "apps": "apps",
        "quick": "quick",
        "next": "workspace-next",
        "prev": "workspace-prev",
        "empty": "",
        "stepNext": 1,
        "stepPrev": -1,
        "dismissDown": True,
        "dismissUp": False,
    }


def test_bar_and_dock_react_to_touch_swipes() -> None:
    theme = THEME.read_text(encoding="utf-8")
    assert "property int touchSwipeThreshold: 36" in theme

    for path in (BAR, DOCK):
        contents = path.read_text(encoding="utf-8")
        assert 'import "../../theme/TouchGestures.js" as TouchGestures' in contents
        assert "TouchGestures.direction(" in contents
        assert "Theme.touchSwipeThreshold" in contents
        assert "function performSwipe(direction)" in contents
        assert "property bool wasRevealed: false" in contents
        assert "wasRevealed = " in contents
        assert "wasRevealed)" in contents

    dock = DOCK.read_text(encoding="utf-8")
    assert "function openAppsMenu()" in dock
    assert "function openQuickMenu()" in dock
    assert "stepWorkspace(" in dock
    assert "property var appMenuState: null" in dock
    assert "property var workspacesService: null" in dock

    bar = BAR.read_text(encoding="utf-8")
    assert "function touchAction(action)" in bar
    assert "bar.performSwipe(direction)" in bar
    assert "bar.workspacesService.stepWorkspace(" in bar


def test_bar_and_dock_stay_longer_and_dismiss_on_outside_touch() -> None:
    bar = BAR.read_text(encoding="utf-8")
    dock = DOCK.read_text(encoding="utf-8")

    for contents in (bar, dock):
        assert "property bool touchRevealActive: false" in contents
        assert "function noteTouchActivity()" in contents
        assert "function dismissTouchReveal()" in contents
        assert "touchRevealActive = true;" in contents
        assert "touchRevealActive = false;" in contents
        # Sin ventana cerca el modo inteligente no se oculta tras un toque:
        # no debe existir una bandera de descarte que fuerce "hidden".
        assert "touchDismissed" not in contents

    assert (
        "BarSmartHide.smartStateFor(bar.anchored, bar.pointerOnBar, "
        "bar.windowNear)" in bar
    )
    assert (
        "DockSmartHide.smartStateFor(dock.dockPinned, dock.pointerOnDock, "
        "dock.windowNear)" in dock
    )

    # El hover sintético del dedo no acorta la espera táctil ni dispara la
    # gracia de ratón; la nota de actividad rearranca touchRevealHold.
    assert "else if (bar.touchRevealActive)" in bar
    assert "else if (dock.touchRevealActive)" in dock
    assert "bar.noteTouchActivity();" in bar
    assert "dock.noteTouchActivity();" in dock

    # La barra dinámica tiene su capa de toque exterior a pantalla completa
    # en Overlay con máscara Region: excluye la barra y la franja del notch
    # para no bloquear sus botones y recibe el toque sobre ventanas a
    # pantalla completa. No se usa Top ni margen desanclado sin máscara.
    assert "id: outsideTapCatcher" in bar
    assert 'WlrLayershell.namespace: "utility"' in bar
    assert "visible: bar.shown && !bar.anchored && bar.touchRevealActive" in bar
    assert "&& bar.pointerOnBar && !bar.menuOpen" in bar
    bar_catcher = bar.split("id: outsideTapCatcher")[1]
    assert "anchors {\n            top: true\n            left: true\n            right: true\n            bottom: true\n        }" in bar_catcher
    assert "margins {" not in bar_catcher
    assert "mask: Region {" in bar_catcher
    assert "intersection: Intersection.Subtract" in bar_catcher
    assert "bar.dismissTouchReveal()" in bar_catcher
    assert "WlrLayershell.layer: WlrLayer.Overlay" in bar_catcher
    assert "WlrLayershell.layer: WlrLayer.Top" not in bar_catcher
    assert "bar.notchOverlayWidth" in bar_catcher
    assert "menuClickCatcher" not in bar

    # El capturador modal del dock también sirve para el toque fuera cuando
    # no hay menú abierto y comparte la exclusión de la franja del notch.
    assert "MenuClickCatcher" not in dock
    assert "id: menuClickCatcher" in dock
    assert "dock.dismissTouchReveal()" in dock
    assert "dock.visible && !dock.dockPinned && dock.touchRevealActive" in dock
    assert "&& dock.pointerOnDock && !dock.menuOpen" in dock
    dock_catcher = dock.split("id: menuClickCatcher")[1]
    assert "anchors {\n            top: true\n            left: true\n            right: true\n            bottom: true\n        }" in dock_catcher
    assert "margins {" not in dock_catcher
    assert "mask: Region {" in dock_catcher
    assert "intersection: Intersection.Subtract" in dock_catcher
    assert "WlrLayershell.layer: WlrLayer.Overlay" in dock_catcher
    assert "WlrLayershell.layer: WlrLayer.Top" not in dock_catcher
    assert "dock.notchOverlayWidth" in dock_catcher
    # El capturador de toque no se mapea con el menú de apps abierto: su
    # superficie taparía el PopupWindow y bloquearía sus opciones.
    catcher = dock.split("id: menuClickCatcher")[1]
    assert "appMenu.opened || appMenu.closing" not in catcher
    assert "appMenu.close()" not in catcher


def test_integrated_dock_and_music_widget_forward_swipes() -> None:
    integrated = INTEGRATED.read_text(encoding="utf-8")
    assert "signal swipeRequested(string direction)" in integrated
    assert integrated.count("swipeEnabled: true") >= 4
    assert integrated.count("onSwipeRequested: function(direction)") >= 4

    dock_app = DOCK_APP.read_text(encoding="utf-8")
    assert "signal swipeRequested(string direction)" in dock_app
    assert "property bool swipeEnabled: false" in dock_app
    assert "TouchGestures.direction(" in dock_app
    assert "root.swipeRequested(dir);" in dock_app

    music = MUSIC_WIDGET.read_text(encoding="utf-8")
    assert "signal swipeRequested(string direction)" in music
    assert "property bool swipeEnabled: false" in music
    assert "TouchGestures.direction(" in music
    assert "root.swipeRequested(dir);" in music


def test_workspaces_service_and_shell_wire_touch_actions() -> None:
    workspaces = WORKSPACES_SERVICE.read_text(encoding="utf-8")
    assert "function stepWorkspace(screenName, step)" in workspaces
    assert '"kabuto-wm", "workspace-switch"' in workspaces
    assert "function workspaceCommand(screenName, targetIndex)" in workspaces
    assert "Quickshell.execDetached(" in workspaces
    assert "function noteOptimisticTarget(screenName, targetIndex)" in workspaces

    shell = SHELL.read_text(encoding="utf-8")
    assert "appMenuState: shellRoot.appMenuState" in shell
    assert "workspacesService: workspacesSvc" in shell


def test_touch_reveal_is_kept_while_using_bar_or_dock() -> None:
    bar = BAR.read_text(encoding="utf-8")
    dock = DOCK.read_text(encoding="utf-8")

    assert "bar.touchHide.stop()" in bar
    assert "bar.pointerOnBar = true;" in bar
    assert "dock.touchHide.stop()" in dock
    assert "dock.pointerOnDock = true;" in dock
    assert "function noteTouchActivity()" in dock


def test_long_press_opens_context_menus_on_touch() -> None:
    for path in (DOCK_APP, APP_TILE, VOLUME_CHIP, TRAY):
        contents = path.read_text(encoding="utf-8")
        assert "onPressAndHold:" in contents, path.name

    dock_app = DOCK_APP.read_text(encoding="utf-8")
    assert "signal menuRequested(var anchorItem)" in dock_app
    assert "root.longPressHandled" in dock_app
    assert "root.touchPressed" in dock_app

    volume = VOLUME_CHIP.read_text(encoding="utf-8")
    assert "signal settingsRequested()" in volume
    assert "root.settingsRequested();" in volume


def test_bar_right_click_actions_have_long_press_in_touch_mode() -> None:
    bar_dir = REPOSITORY_ROOT / "modules" / "bar"
    launcher = (bar_dir / "LauncherButton.qml").read_text(encoding="utf-8")
    profile = (bar_dir / "PowerProfile.qml").read_text(encoding="utf-8")
    clock = (bar_dir / "Clock.qml").read_text(encoding="utf-8")

    for contents in (launcher, profile, clock):
        assert "onPressAndHold:" in contents
        assert "HandheldMode.enabled" in contents

    assert "root.wallpaperRequested();" in launcher
    assert "root.cycle(-1);" in profile
    assert "root.toggleCaptureMode();" in clock
    assert "acceptedButtons: Qt.LeftButton | Qt.RightButton" in clock
    assert "mouse.button === Qt.RightButton" in clock
    # Las herramientas del reloj también se abren con la rueda (escritorio).
    assert "onWheel:" in clock


def test_volume_and_microphone_have_touch_popup_with_slider_and_mute() -> None:
    volume = VOLUME_CHIP.read_text(encoding="utf-8")
    bar = BAR.read_text(encoding="utf-8")
    popup = (REPOSITORY_ROOT / "modules" / "bar" / "BarPopup.qml").read_text(
        encoding="utf-8"
    )

    assert "property bool popupOpen: false" in volume
    assert "BarPopup {" in volume
    assert "modal: true" in volume
    assert "function setVolume(value)" in volume
    assert "function adjustVolume(delta)" in volume
    assert "function toggleMuted()" in volume
    assert "root.openVolumePopup();" in volume
    assert "root.toggleVolumePopup();" in volume
    assert "sliderInput.valueAt(mouse.x)" in volume
    assert "preventStealing: true" in volume
    assert "root.adjustVolume(-0.05)" in volume
    assert "root.adjustVolume(0.05)" in volume
    assert "root.muteActionLabel" in volume
    assert "Micrófono" in volume
    assert "Volumen" in volume
    assert 'variant: "popup"' in volume
    assert "QtQuick.Controls" not in volume
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", volume)

    # El desplegable se ancla a la barra en horizontal y vertical.
    wrappers = list(re.finditer(r"\b(?:Mic)?Volume \{", bar))
    assert len(wrappers) >= 4
    for match in wrappers:
        block = bar[match.start():match.start() + 260]
        assert "barScreen: bar.screen" in block
        assert "tipAbove: bar.atBottom" in block
        assert "barAtLeft: bar.atLeft" in block
        assert "vertical: bar.vertical" in block
    assert "anchorItem: root" in volume
    assert "onDismissed: root.closeVolumePopup()" in volume
    assert "opacity: root.revealed ? 1 : 0" in popup


def test_sliders_keep_touch_drags_inside_flickables() -> None:
    quick = QUICK_SLIDER.read_text(encoding="utf-8")
    music = MUSIC.read_text(encoding="utf-8")

    # El deslizador rápido sólo impide el robo del Flickable mientras se
    # arrastra la pista; pulsar el título/porcentaje no bloquea el scroll.
    assert "preventStealing: root.dragging" in quick
    assert quick.count("preventStealing:") == 1
    assert music.count("preventStealing: true") >= 2


def test_every_text_input_in_modules_uses_the_virtual_keyboard() -> None:
    """Todo TextInput de modules/ debe integrarse con VirtualKeyboard.

    Evita campos que en modo handheld enfocan pero no despliegan el teclado
    virtual o que se quedan con el foco al cerrarse.
    """
    modules = REPOSITORY_ROOT / "modules"
    found = []
    for path in sorted(modules.rglob("*.qml")):
        contents = path.read_text(encoding="utf-8")
        count = contents.count("TextInput {")
        if count == 0:
            continue
        found.append(path)
        assert "VirtualKeyboard.fieldFocused" in contents, path.relative_to(REPOSITORY_ROOT)
        assert "VirtualKeyboard.fieldBlurred" in contents, path.relative_to(REPOSITORY_ROOT)
        assert contents.count("VirtualKeyboard.fieldFocused") >= count, (
            path.relative_to(REPOSITORY_ROOT)
        )
        assert contents.count("VirtualKeyboard.fieldBlurred") >= count, (
            path.relative_to(REPOSITORY_ROOT)
        )
    names = {path.name for path in found}
    assert {"EffectsPanel.qml", "ThemeEditorPanel.qml", "VizHexField.qml"} <= names
