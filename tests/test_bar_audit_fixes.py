"""Regresiones de la auditoría de barra, reloj, bandeja y dock.

Fijan los arreglos de popups locales huérfanos, colocación de notificaciones
sin reloj, gracia de ocultado frente a toques, gestos táctiles sin ratón,
hover del lanzador, globo de ayuda, cronómetro vertical, perfil energético
deshabilitado y alineación del chevron de la bandeja.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
CLOCK = REPOSITORY_ROOT / "modules" / "bar" / "Clock.qml"
VOLUME_CHIP = REPOSITORY_ROOT / "modules" / "bar" / "VolumeChip.qml"
LAUNCHER = REPOSITORY_ROOT / "modules" / "bar" / "LauncherButton.qml"
POWER_PROFILE = REPOSITORY_ROOT / "modules" / "bar" / "PowerProfile.qml"
TRAY = REPOSITORY_ROOT / "modules" / "bar" / "Tray.qml"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
DOCK_APP = REPOSITORY_ROOT / "modules" / "dock" / "DockApp.qml"
MUSIC_WIDGET = REPOSITORY_ROOT / "modules" / "dock" / "MusicWidget.qml"


def text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_local_popups_are_cleared_when_their_module_is_destroyed() -> None:
    bar = text(BAR)
    clock = text(CLOCK)
    volume = text(VOLUME_CHIP)

    assert "property var localPopupHost: null" in clock
    assert "Component.onDestruction:" in clock
    assert 'root.localPopupHost.noteLocalPopup("clock", false)' in clock

    assert "property var localPopupHost: null" in volume
    assert "Component.onDestruction:" in volume
    assert 'root.localPopupHost.noteLocalPopup("mic", false)' in volume
    assert 'root.localPopupHost.noteLocalPopup("volume", false)' in volume
    # Todas las instancias de reloj, volumen y micrófono reciben la barra
    # dueña para poder limpiar el popup local al recargar el Loader.
    assert bar.count("localPopupHost: bar") == 6


def test_notification_chip_has_a_fallback_without_clock() -> None:
    bar = text(BAR)
    start = bar.index("function updateNotificationPlacementWithoutClock()")
    end = bar.index("function updateNotificationPlacement()", start)
    fallback = bar[start:end]

    assert "notificationMaxWidth = 0" not in bar
    assert "visibleSlotRect(slot)" in fallback
    assert "const center = width / 2;" in fallback
    assert "notificationMaxWidth = Math.min(260" in fallback
    assert "notificationOnRight = rightSpace >= leftSpace;" in fallback
    assert "notificationEdgeX = center;" in fallback
    assert "chosen.start > center" in fallback


def test_dock_menu_close_uses_short_grace_for_mouse() -> None:
    dock = text(DOCK)
    start = dock.index("onMenuOpenChanged: {")
    end = dock.index("readonly property string pointerSmartState:", start)
    block = dock[start:end]

    assert "if (dock.touchRevealActive)" in block
    assert "touchHide.restart();" in block
    assert "hideGrace.restart();" in block
    # El restart de touchHide no puede quedar fuera del caso táctil.
    touch_restart = block.index("touchHide.restart();")
    assert block.index("if (dock.touchRevealActive)") < touch_restart
    assert block.index("if (!dockHover.hovered && dock.pointerOnDock)") < (
        block.index("hideGrace.restart();")
    )


def test_pending_hide_grace_does_not_hide_during_touch_or_hover() -> None:
    bar = text(BAR)
    dock = text(DOCK)

    for contents in (bar, dock):
        assert "hideGrace.stop();" in contents
        assert "&& !revealArea.pressed)" in contents

    bar_grace = bar[bar.index("id: hideGrace"):bar.index("id: touchHideTimer")]
    assert "&& !barHover.hovered && !bar.touchRevealActive" in bar_grace
    assert "&& !bar.touchDown" in bar_grace

    dock_grace = dock[dock.index("id: hideGrace"):dock.index("id: touchHideTimer")]
    assert "&& !dockHover.hovered" in dock_grace
    assert "&& !dock.touchRevealActive && !dock.touchDown" in dock_grace

    bar_interaction = bar[
        bar.index("function noteTouchInteraction()"):bar.index("function noteLocalPopup")
    ]
    assert "hideGrace.stop();" in bar_interaction
    assert "bar.pointerLeft = false;" in bar_interaction

    dock_interaction = dock[
        dock.index("function noteTouchInteraction()"):dock.index("DockMenu {")
    ]
    assert "hideGrace.stop();" in dock_interaction
    assert "dock.pointerOnDock = true;" in dock_interaction


def test_mouse_drag_cannot_trigger_touch_swipes() -> None:
    bar = text(BAR)
    dock = text(DOCK)
    dock_app = text(DOCK_APP)
    music = text(MUSIC_WIDGET)

    for contents in (bar, dock):
        swipe = contents[
            contents.index("function performSwipe(direction)"):
            contents.index("function ", contents.index("function performSwipe(direction)") + 10)
        ]
        assert "if (!HandheldMode.enabled)" in swipe
        released = contents[
            contents.index("onReleased: function(mouse)"):
            contents.index("onCanceled:", contents.index("onReleased: function(mouse)"))
        ]
        assert "if (HandheldMode.enabled)" in released
        assert "TouchGestures.direction(" in released
        assert "performSwipe(dir);" in released

    app_released = dock_app[
        dock_app.index("onReleased: function(mouse)"):
        dock_app.index("if (root.dragging)", dock_app.index("onReleased: function(mouse)"))
    ]
    assert "HandheldMode.enabled" in app_released
    assert "root.swipeRequested(dir);" in app_released

    music_released = music[
        music.index("onReleased: function(mouse)"):
        music.index("onClicked: function(mouse)")
    ]
    assert "!HandheldMode.enabled" in music_released
    assert "root.swipeRequested(dir);" in music_released


def test_launcher_hover_animates_opacity_not_color_to_transparent() -> None:
    launcher = text(LAUNCHER)

    assert "ColorAnimation" not in launcher
    assert 'color: "transparent"' in launcher
    assert "color: Theme.chipHover" in launcher
    assert "opacity: hover.hovered ? 1 : 0" in launcher
    assert "Behavior on opacity" in launcher
    assert "duration: Theme.durFast" in launcher


def test_clock_tooltip_call_later_is_cancelled_when_hover_leaves() -> None:
    clock = text(CLOCK)

    assert "property int tipToken: 0" in clock
    assert "property Item pendingTipTarget: null" in clock
    assert "property bool tipHovered: false" in clock

    show = clock[clock.index("function showTip(target, text)"):clock.index("function hideTip(target)")]
    assert "const token = root.tipToken + 1;" in show
    assert "root.tipHovered = true;" in show
    assert "if (token !== root.tipToken || !root.tipHovered" in show
    assert "|| !root.captureMode" in show
    assert "|| root.pendingTipTarget !== target" in show

    hide = clock[clock.index("function hideTip(target)"):clock.index("TextMetrics {")]
    assert "if (root.pendingTipTarget === target)" in hide
    assert "root.tipToken += 1;" in hide

    trigger = clock[clock.index("id: tipDelay"):clock.index("id: tipCloseTimer")]
    assert "!root.captureMode || !root.tipHovered" in trigger
    assert "root.tipTarget === null" in trigger
    assert "root.tipTarget.visible === false" in trigger


def test_vertical_recording_timer_stays_compact_inside_the_capsule() -> None:
    clock = text(CLOCK)
    block = clock[
        clock.index("id: recordTimer"):
        clock.index("// ── Aviso efímero con acción", clock.index("id: recordTimer"))
    ]

    assert "? (root.vertical" in block
    assert "? root.formatElapsed(root.elapsedSeconds)" in block
    assert '"PAUSA " + root.formatElapsed(root.elapsedSeconds)' in block
    assert "font.pixelSize: root.vertical ? 9 : 11" in block
    assert "width: root.vertical ? 28 : implicitWidth" in block
    assert "elide: Text.ElideRight" in block
    assert "maximumLineCount: 1" in block
    # El estado de pausa conserva el icono play/pause.
    assert 'name: root.recordingPaused ? "play" : "pause"' in clock


def test_disabled_power_profile_has_no_active_hover_or_tooltip() -> None:
    profile = text(POWER_PROFILE)

    assert "enabled: !HandheldMode.enabled && root.supported" in profile
    assert 'text: !root.supported\n            ? "Sin perfil energético disponible"' in profile
    assert "hovered: hover.hovered && root.supported" in profile
    assert "hover.hovered && root.supported ? \"focus\" : \"chip\"" in profile


def test_tray_chevron_centers_on_the_real_toggle_area() -> None:
    tray = text(TRAY)

    assert "implicitWidth: root.vertical ? 26 : (root.collapsed ? 26 : 22)" in tray
    assert "anchors.rightMargin:" in tray
    assert "root.capsulePad * root.open" in tray
    assert "+ (toggle.width - chevron.width) / 2" in tray
    assert "anchors.bottomMargin:" in tray
    assert "+ (toggle.height - chevron.height) / 2" in tray
