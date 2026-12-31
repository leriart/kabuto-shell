"""Cableado de la escala global: selector, fichero y arranque.

El valor lo elige Configs, lo guarda el panel y lo aplica el lanzador del
arranque automático; los tres tienen que hablar del mismo fichero.
"""

from __future__ import annotations

import os
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "ShellConfigPanel.qml"
DESKTOP = REPOSITORY_ROOT / "integration" / "autostart" / "kabuto.desktop.in"
INSTALLER = REPOSITORY_ROOT / "install.sh"
GUARDIAN = REPOSITORY_ROOT / "integration" / "bin" / "kabuto-guardian.sh"


def test_the_panel_offers_the_scale_selector() -> None:
    contents = PANEL.read_text(encoding="utf-8")
    picker = (
        REPOSITORY_ROOT / "modules" / "secondmenu" / "ScalePicker.qml"
    ).read_text(encoding="utf-8")

    assert 'title: "Escala"' in contents
    # La tarjeta usa un deslizador continuo 50–200 % con paso 5 %, sin la
    # antigua rejilla de chips de porcentaje.
    assert "ScalePicker {" in contents
    assert "from: 0.5" in contents
    assert "to: 2.0" in contents
    assert "step: 0.05" in contents
    assert "value: root.scaleShown" in contents
    assert "onCommitted: (value) => root.setScale(value)" in contents
    assert "scaleChip" not in contents
    assert "model: root.scaleRows" not in contents
    assert "columns: scaleCard.width >= 900 ? 7" not in contents

    assert "property real value" in picker
    assert "property real from" in picker
    assert "property real to" in picker
    assert "property real step" in picker
    assert "signal moved(real value)" in picker
    assert "signal picked(real value)" in picker
    assert "signal committed(real value)" in picker
    assert "Accessible.role: Accessible.Slider" in picker
    assert "Accessible.onIncreaseAction" in picker
    assert "Accessible.onDecreaseAction" in picker
    assert "Keys.onPressed" in picker
    assert "Qt.Key_Left" in picker
    assert "Qt.Key_Right" in picker
    assert "Qt.Key_Home" in picker
    assert "Qt.Key_End" in picker
    assert "HandheldMode.enabled" in picker
    assert "StyledSurface {" in picker
    assert "QtQuick.Controls" not in picker


def test_the_panel_writes_the_scale_file_and_restarts() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert 'ThemeStyle.configDir + "/scale.env"' in contents
    assert '"kabuto-state", "scale"' in contents
    assert "function setScale(key)" in contents
    assert "root.scalePreview = value" in contents
    assert "root.setScale(value)" in contents
    assert "python3" not in contents
    # QML nunca habla con systemd: el reinicio lo hace el binario Go
    # `kabuto restart` (respeta KABUTO_NO_SYSTEMCTL), desacoplado con setsid.
    assert '"setsid", "kabuto", "restart"' in contents
    assert "systemctl" not in contents
    state_source = (
        REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-state" / "config.go"
    ).read_text(encoding="utf-8")
    assert "QT_SCALE_FACTOR=" in state_source
    assert "EnvironmentFile=-%h/.config/kabuto/scale.env" in state_source
    assert "factor de escala inválido" in state_source


def test_the_unified_appearance_sits_above_the_dashboard() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert contents.index("id: appearanceSection") < contents.index("id: dashboard")
    assert contents.index("id: dashboard") < contents.index("id: scaleCard")
    assert "AppearancePanel {" in contents


def test_bar_and_dock_wait_for_the_saved_layout_before_mapping() -> None:
    """Un arranque con escala no debe reservar la franja de la barra anclada.

    display.json carga después de crearse las ventanas; si nacen con el
    default (anclada) KWin se queda con el hueco superior aunque el usuario
    tenga la barra dinámica, y las ventanas no llenan la pantalla.
    """
    bar = (REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml").read_text(
        encoding="utf-8"
    )
    dock = (REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml").read_text(
        encoding="utf-8"
    )

    assert "visible: bar.shown && ShellLayout.loaded" in bar
    assert "visible: ShellLayout.loaded" in dock


def test_the_autostart_uses_the_launcher() -> None:
    """El lanzador aplica escala y elige el tema por sesión; install.sh le da
    permiso de ejecución para que systemd no falle con 203/EXEC."""
    contents = DESKTOP.read_text(encoding="utf-8")

    assert "Exec=@SHELL_PATH@/scripts/kabuto-shell" in contents
    assert "QS_ICON_THEME" not in contents
    assert "KABUTO_ICON_THEME" not in contents


def test_the_installer_adds_the_scale_dropin() -> None:
    contents = INSTALLER.read_text(encoding="utf-8")

    assert "EnvironmentFile=-%h/.config/kabuto/scale.env" in contents
    assert "kabuto-shell.service.d" in contents
    assert "install_scale" in contents


def test_the_installer_and_guardian_still_find_the_shell() -> None:
    """Los dos descubren la shell por el servicio, no por el .desktop."""
    marker = "kabuto-shell-path.sh"

    assert marker in INSTALLER.read_text(encoding="utf-8")
    assert marker in GUARDIAN.read_text(encoding="utf-8")


def test_the_installer_keeps_the_launcher_executable() -> None:
    """Sin permiso de ejecución el arranque muere con 203/EXEC."""
    contents = INSTALLER.read_text(encoding="utf-8")

    assert 'chmod 755 "$SHELL_DIR/scripts/kabuto-shell"' in contents


def test_the_repair_script_fixes_the_launch() -> None:
    """Un solo comando para quien no quiere tocar systemd a mano."""
    script = REPOSITORY_ROOT / "scripts" / "kabuto-repair"
    contents = script.read_text(encoding="utf-8")

    assert os.access(script, os.X_OK)
    assert "chmod 755" in contents
    assert "rewrite_service" in contents
    assert "daemon-reload" in contents
    assert "quickshell -p" in contents
    # Unidad atómica, con plantilla instalada o respaldo embebido, y escaping
    # de rutas con &/| para sed; además asegura el enable de sesión.
    assert "fallback_unit" in contents
    assert "mktemp" in contents
    assert 'systemctl --user enable "$SERVICE"' in contents
    assert "escape_sed" in contents


def test_the_guardian_relaunches_a_missing_shell() -> None:
    """Si la shell no arranca, el vigilante la recupera solo."""
    contents = GUARDIAN.read_text(encoding="utf-8")

    assert "missing_polls=$((missing_polls + 1))" in contents
    assert 'setsid sh "$SHELL_PATH/scripts/kabuto-shell"' in contents
