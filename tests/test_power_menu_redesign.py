"""Contrato del rediseño de la pantalla de sesión (PowerMenu).

El diseño actual abandona el círculo orbital: mantiene la identidad Kabuto
(mon 兜 grande en la cabecera, cinco acciones en fila/rejilla con atajo 1-5,
velo con blur deliberado, despedida en fundido y ejecución segura tras
desmapear) y refina la jerarquía: título «Sesión» y descripción dinámica
abajo del sello, pista de teclado inferior, foco de teclado distinguido del
hover, etiquetas completas sin recortes y delegados sin rebote (Spring) ni
desenfoque de entrada. Las acciones destructivas (cerrar sesión, reiniciar,
apagar) exigen un segundo toque: el primer toque las arma (tarjeta a
m3ErrorContainer con cuenta atrás de 2,5 s) y el segundo ejecuta; Bloquear y
Suspender ejecutan al instante. Este archivo fija ese diseño sin tocar los
contratos previos de otros ámbitos.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
POWER = REPOSITORY_ROOT / "modules" / "bar" / "PowerMenu.qml"
SEAL = REPOSITORY_ROOT / "components" / "KabutoSeal.qml"


def power() -> str:
    return POWER.read_text(encoding="utf-8")


def seal() -> str:
    return SEAL.read_text(encoding="utf-8")


def test_header_and_hint_frame_the_seal_without_a_card() -> None:
    """Sello grande, título y descripción dinámica; pista de teclado abajo."""
    text = power()

    assert 'text: "Sesión"' in text
    assert "id: sessionHeader" in text
    assert "id: sessionHint" in text
    # Cabecera: sello grande sin barras ni halo (discInsetRatio 0 sólo aquí)
    # y título «Sesión» a continuación, sin tarjeta ni fila rígida.
    header = text[text.index("id: sessionHeader"):text.index("id: actionsGrid")]
    assert "KabutoSeal {" in header
    assert "sealSize: root.sealSize" in header
    assert "discInsetRatio: 0" in header
    assert 'text: "Sesión"' in header
    assert "color: root.farewellInk" in header
    # Descripción dinámica: hint de la acción enfocada, confirmación de
    # armado destructivo o consigna general; nunca recortada (ancho acotado
    # a la pantalla, NoWrap sin elipsis).
    assert "readonly property string headerDescription:" in text
    assert "Elige una acción para continuar" in text
    assert "text: root.headerDescription" in header
    assert "width: Math.min(560, parent.width - 32)" in header
    # La descripción se tiñe de error cuando la acción armada es destructiva.
    assert "root.currentArmed && root.currentDestructive" in text
    assert "Theme.m3Error" in text
    assert "readonly property color secondaryInk:" in text
    assert "root.currentActionLabel" in text
    # Pista de teclado inferior: completa, sin recorte, retirada en touch.
    hint = text[text.index("id: sessionHint"):text.index("id: farewellLayer")]
    assert "← → para elegir · 1–5 directo · Intro para confirmar · Esc para salir" in hint
    assert "Pulsa de nuevo para confirmar · Esc para cancelar" in hint
    assert "width: Math.min(560, parent.width - 32)" in hint
    assert "visible: !HandheldMode.enabled" in hint
    assert "Intro para confirmar" in text
    assert "Esc para salir" in text
    # Sigue sin tarjeta de menú ni fondo opaco alrededor del sello.
    assert "StyledSurface {" not in text
    assert "Sello radial de sesión" not in text
    assert "sesión de Kabuto: tarjetas grandes" in text


def test_keyboard_focus_is_distinct_from_hover() -> None:
    """El anillo de foco vive fuera de la tarjeta y cede ante el ratón."""
    text = power()

    assert "property bool keyboardFocusShown: true" in text
    assert "root.keyboardFocusShown = false;" in text
    assert "root.keyboardFocusShown = true;" in text
    # Anillo de teclado: inline en el delegado (m3Primary, 2 px, 4 px fuera).
    assert "width: parent.width + 8" in text
    assert "height: parent.height + 8" in text
    assert "border.width: 2" in text
    assert "border.color: Theme.m3Primary" in text
    assert "visible: action.keyboardFocused" in text
    assert "root.keyboardFocusShown" in text
    # El hover enciende la tarjeta; el foco no lo confunde con el anillo.
    assert "readonly property bool emphasized:" in text
    assert "action.emphasized" in text
    assert "action.keyboardFocused" in text


def test_grid_layout_is_bounded_so_cards_never_leave_small_screens() -> None:
    """Rejilla 5 (3+2 en compacto) acotada: nunca sale de pantallas pequeñas."""
    text = power()

    assert "readonly property bool compactLayout:" in text
    assert "root.width < 880 || root.height < 620" in text
    assert "readonly property int cardColumns:" in text
    assert "root.compactLayout ? 3 : 5" in text
    assert "readonly property real cardSize:" in text
    assert "readonly property real cardIconSize:" in text
    assert "HandheldMode.enabled ? 124" in text
    # El mon central nunca supera el hueco que deja la órbita de cabecera.
    assert "readonly property real sealSize:" in text
    assert "root.compactLayout ? 96 : 144" in text
    # Sin órbita: no hay radio, ángulos ni anillo orbital.
    assert "ringRadius" not in text
    assert "orbitRing" not in text
    assert "action.angle" not in text


def test_delegates_drop_the_spring_and_the_double_ring() -> None:
    """Sin rebote fuera de contrato y sin aro duplicado por tarjeta."""
    text = power()
    delegate = text[text.index("delegate: Item {"):text.index("id: farewellLayer")]

    assert "SpringAnimation" not in delegate
    # La entrada se anima con opacidad + Translate (sin scale del delegado);
    # el único `scale:` es la barra de cuenta atrás del armado.
    assert 'property: "scale"' not in delegate
    assert "Behavior on scale" not in delegate or "armDurationMs" in delegate
    assert "transform: Translate {" in delegate
    assert "y: root.active ? 0 : 6" in delegate
    assert "Behavior on opacity" in delegate
    assert "easing.type: Easing.OutQuart" in delegate
    # Un solo aro por tarjeta (el de foco, fuera); sin aro interior duplicado.
    assert "anchors.margins: 7" not in delegate
    assert "Behavior on border.color" not in delegate
    # Icono grande con respaldo temático y tinte por tokens del tema.
    assert "BarIcons.sessionLineName(modelData.key)" in delegate
    assert 'source: actionLineIcon.available ? ""' in delegate
    assert "layer.enabled: visible" in delegate
    assert "IconResolver.firstOf(" in delegate
    assert "Theme.iconTint" in delegate
    assert "implicitSize: 64" in delegate
    # Etiqueta legible completa: sin elide ni recorte.
    assert "Sin elide ni recorte" in delegate
    assert "maximumLineCount: 1" in delegate
    assert "wrapMode: Text.NoWrap" in delegate


def test_actions_have_no_entry_blur() -> None:
    """Sin desenfoque de entrada en tarjetas ni en el escrolo completo."""
    text = power()

    assert "entryBlur" not in text
    assert "Behavior on entryBlur" not in text
    assert "blurEnabled" not in text
    # La única capa de efecto con sombra es la despedida (abajo).
    assert "id: actionsLayer" not in text


def test_destructive_actions_require_a_second_tap() -> None:
    """Cerrar sesión/Reiniciar/Apagar arman primero; Bloquear/Suspender no."""
    text = power()

    assert "readonly property int armDurationMs: 2500" in text
    assert "function isDestructive(key)" in text
    assert "function activateKey(key)" in text
    assert "root.armedKey = key;" in text
    assert "armTimer.restart()" in text
    assert "root.disarm();" in text
    assert "root.beginAction(key);" in text
    # La tarjeta armada se tiñe de error y muestra la cuenta atrás.
    assert "action.armedNow ? Theme.m3ErrorContainer" in text
    assert "action.armedNow ? Theme.m3Error" in text
    assert "visible: action.armedNow" in text
    assert "duration: root.armDurationMs" in text


def test_farewell_uses_one_soft_shadow_layer() -> None:
    """La despedida conserva una sola capa: sin resplandor duplicado."""
    text = power()
    farewell = text[text.index("id: farewellLayer"):]

    assert "farewellGlow" not in farewell
    assert farewell.count("layer.effect: MultiEffect") == 1
    assert "shadowColor: Qt.alpha(root.farewellInk" in farewell
    assert "duration: root.animDuration" in farewell
    assert "easing.type: Easing.OutQuart" in farewell
    assert "scale:" not in farewell
    assert "transform: Translate" not in farewell
    # La línea de acento y la frase en serif CJK JP se conservan.
    assert "color: Theme.m3Primary" in farewell


def test_session_execution_still_unmaps_before_launching() -> None:
    """La acción segura se ejecuta tras desmapear, como pedía el contrato."""
    text = power()

    assert '["kabuto-wm", "session", key]' in text
    close_block = text[text.index("id: closeTimer"):text.index("function runAction")]
    assert close_block.index("finishClose") < close_block.index("execDetached")
    # runAction sólo agenda la clave y pide el cierre; la ejecución real
    # (execDetached) ocurre en closeTimer, ya desmapeada la ventana.
    run_block = text[text.index("function runAction"):text.index("visible: (opened || closing")]
    assert "root.pendingLaunch = key" in run_block
    assert "menuState.close()" in run_block
    assert "execDetached" not in run_block
    assert "pendingLaunch" in text
    for key in ("lock", "logout", "suspend", "shutdown", "reboot"):
        assert f'key: "{key}"' in text


def test_seal_scales_its_legend_and_is_a_single_clean_disc() -> None:
    """El mon escala la leyenda con el sello y es un solo disco limpio."""
    text = seal()

    assert 'property string glyph: "兜"' in text
    assert 'property string legend: "KABUTO"' in text
    assert "Theme.m3Primary" in text
    assert 'Theme.surfaceItemColor("primary")' in text
    # La leyenda ya no es un tamaño fijo de 9/10 px: escala con el sello.
    assert "root.sealSize * 0.058" in text
    assert "Math.max(7," in text
    assert "font.pixelSize: root.touchUi ? 10 : 9" not in text
    # Sin las 4 barras cardinales ni Canvas: un disco con tokens del tema.
    assert "Canvas" not in text
    assert "outerRing" in text  # propiedad conservada como no-op de API
    assert "discInsetRatio" in text
    assert not re.search(r"#[0-9a-fA-F]{6}\b", text)


def test_power_menu_keeps_layer_scope_and_no_controls() -> None:
    """Scope utility en Top, blur deliberado y sin QtQuick.Controls."""
    text = power()

    assert 'WlrLayershell.namespace: "utility"' in text
    assert "WlrLayershell.layer: WlrLayer.Top" in text
    assert "BackgroundEffect.blurRegion" in text
    assert "exclusiveZone: -2" in text
    assert "QtQuick.Controls" not in text
    # Velo más opaco y legible incluso sin blur del compositor (0,52).
    assert "readonly property real scrimOpacity: 0.52" in text
    assert "scrim.opacity = root.scrimOpacity" in text
    assert not re.search(r"#[0-9a-fA-F]{6}\b", text)
    assert "Accessible.role: Accessible.Button" in text
