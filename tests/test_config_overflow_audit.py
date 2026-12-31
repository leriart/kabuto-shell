"""Auditoría de desbordes y alturas en Configs, Audio y Calendario.

Cubre los fallos reales detectados:
- Loaders con ``height: item ? item.height : 0`` que fuerzan a 0 la raíz
  cargada (tarjetas de Configs y secciones plegadas) y dejan el panel sin
  altura o recortado.
- Tarjetas y raíces cargadas que no declaran su propio alto de contenido.
- Textos que se truncaban con ``maximumLineCount`` ocultando datos.
- Rejillas y grupos que se salían en columnas estrechas (batería, módulos,
  formulario de eventos).
- AudioPanel sin scroll cuando hay muchos dispositivos o aplicaciones, con
  tarjetas de altura fija que recortaban el nombre o los controles.
- CalendarPanel: la lista de eventos no reservaba el botón «Nuevo evento» y
  el formulario local podía quedar fuera de la tarjeta.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu"
SHELL = SECOND_MENU / "ShellConfigPanel.qml"
STYLE = SECOND_MENU / "StyleProfilesPanel.qml"
APPEARANCE = SECOND_MENU / "AppearancePanel.qml"
FORMA = SECOND_MENU / "FormaPanel.qml"
EDITOR = SECOND_MENU / "ThemeEditorPanel.qml"
EFFECTS = SECOND_MENU / "EffectsPanel.qml"
BARDOCK = SECOND_MENU / "BarDockPanel.qml"
AUDIO = SECOND_MENU / "AudioPanel.qml"
CALENDAR = SECOND_MENU / "CalendarPanel.qml"
DAY_EVENTS = SECOND_MENU / "DayEvents.qml"

SCOPED = [SHELL, STYLE, APPEARANCE, FORMA, EDITOR, EFFECTS, BARDOCK, AUDIO,
          CALENDAR, DAY_EVENTS]


def text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def code_only(source: str) -> str:
    """Quita comentarios de línea para inspeccionar propiedades reales."""
    return "\n".join(line.split("//", 1)[0] for line in source.splitlines())


def brace_block(source: str, start: int) -> str:
    brace = source.index("{", start)
    depth = 0
    in_string = False
    quote = ""
    index = brace
    while index < len(source):
        char = source[index]
        if in_string:
            if char == "\\":
                index += 2
                continue
            if char == quote:
                in_string = False
        elif char in "\"'":
            in_string = True
            quote = char
        elif char == "/" and index + 1 < len(source) and source[index + 1] == "/":
            newline = source.find("\n", index)
            index = len(source) if newline == -1 else newline
            continue
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
        index += 1
    raise AssertionError("bloque sin cerrar")


def loaders(source: str) -> list[str]:
    code = code_only(source)
    found = []
    for match in re.finditer(r"\bLoader\s*\{", code):
        found.append(brace_block(code, match.start()))
    return found


def test_no_loader_forces_the_loaded_root_height_to_zero() -> None:
    for path in SCOPED:
        source = text(path)
        for block in loaders(source):
            # Sólo las propiedades del propio Loader (antes del Component);
            # las alturas internas de la raíz cargada son legítimas.
            header = block.split("sourceComponent:", 1)[0]
            assert not re.search(
                r"(?m)^\s*height\s*:\s*item\s*\?\s*item\.(?:height|implicitHeight)",
                header,
            ), f"{path.name}: el Loader fuerza/lee la altura del ítem"
            # Un height directo en el Loader le da el control de la altura de
            # la raíz cargada y la deja en 0 antes de evaluar sus bindings.
            assert not re.search(r"(?m)^\s*height\s*:", header), (
                f"{path.name}: Loader con height explícito"
            )
            assert "Layout.preferredHeight: item" not in header, path.name


def test_loaded_roots_declare_their_content_height() -> None:
    shell = text(SHELL)
    # Las ocho tarjetas cargadas miden su contenido (ConfigCard usa
    # height: implicitHeight) y los Loaders no las recortan.
    assert shell.count("sourceComponent: Component {") == 8
    for card_id in (
        "handheldCard", "layoutCard", "musicCard", "batteryCard",
        "scaleCard", "shellCard", "clipboardCard", "visualizerCard",
    ):
        marker = shell.index(f"id: {card_id}")
        block = brace_block(shell, shell.rfind("ConfigCard {", 0, marker))
        assert "height: implicitHeight" in block, card_id

    # Raíces de Apariencia cargadas por Loader: todas miden su contenido.
    for path, root_id in (
        (FORMA, "shapePanel"),
        (STYLE, "styleProfilesPanel"),
        (EDITOR, "themeEditorPanel"),
        (EFFECTS, "effectsPanel"),
    ):
        source = text(path)
        marker = source.index(f"id: {root_id}")
        block = brace_block(source, source.rfind("ColumnLayout {", 0, marker))
        assert re.search(r"(?m)^\s*height:\s*implicitHeight", block), path.name

    appearance = text(APPEARANCE)
    palette = appearance[appearance.index("id: paletteTabLoader"):]
    assert "height: implicitHeight" in palette
    # sin Layout.preferredHeight basado en item en los Loaders de pestañas.
    for tab in ("forma", "estilo", "editor", "efectos", "paleta"):
        assert f'active: appearancePanel.tab === "{tab}"' in appearance

    # Bloques plegables de Barra y dock y Forma: ColumnLayout con alto propio.
    for path in (BARDOCK, FORMA):
        source = text(path)
        assert source.count("height: implicitHeight") >= 2, path.name

    # El cuerpo del Flickable de Barra y dock mide su contenido.
    bar = text(BARDOCK)
    assert "contentHeight: body.implicitHeight" in bar
    assert re.search(
        r"Column \{\s*id: body\s*width: root\.width\s*height: implicitHeight",
        bar,
    )


def test_interfaz_controles_no_se_salen_en_columnas_estrechas() -> None:
    shell = text(SHELL)
    assert "readonly property real halfColumnWidth" in shell
    assert "columns: batteryCard.width >= 340 ? 2 : 1" in shell
    # El selector de lado del notch depende del ancho de la tarjeta.
    assert "Math.max(140, handheldCard.width - 120)" in shell
    assert "root.width * 0.45" not in shell
    # La tarjeta de escala usa el deslizador continuo y se adapta al ancho
    # de la tarjeta sin rejilla de chips de porcentaje.
    assert "ScalePicker {" in shell
    assert "scaleChip" not in shell
    assert "columns: scaleCard.width >= 900 ? 7" not in shell
    # El botón de abrir Barra y dock no depende de una altura recortada.
    assert "id: openBarDockButton" in shell


def test_textos_de_configs_no_se_truncan_con_maximumLineCount() -> None:
    for path in (SHELL, STYLE, APPEARANCE, FORMA, EDITOR, CALENDAR):
        source = text(path)
        assert "maximumLineCount" not in source, path.name


def test_barra_y_dock_apilan_modulos_en_paneles_estrechos() -> None:
    bar = text(BARDOCK)
    assert "GridLayout {" in bar
    assert "columns: root.width >= 620 ? 2 : 1" in bar
    # Los módulos ocultos siguen presentes en su propia columna.
    assert 'lane: "hidden"' in bar
    assert 'text: "Editar módulos y orden"' in bar
    assert "id: resetBarButton" in bar


def test_audio_panel_scrollea_y_las_tarjetas_crecen_con_su_texto() -> None:
    audio = text(AUDIO)

    assert audio.count("Flickable {") == 1
    # El scroll mide el alto pintado, no solo el implícito: con el implícito
    # solo, la última fila quedaba fuera del alcance del Flickable.
    assert "contentHeight: Math.max(content.height, content.implicitHeight," in audio
    assert "id: content" in audio
    assert "width: root.width" in audio
    assert "height: Math.max(implicitHeight, childrenRect.height)" in audio

    # VolumeCard ya no tiene alto fijo que recorte la etiqueta: declara su
    # alto implícito real y se recorta a la tarjeta como red de seguridad.
    assert "height: 158" not in audio
    assert "height: mainCards.height" not in audio
    assert "implicitHeight: Math.max(root.touchUi ? 158 : 150," in audio
    assert "cardContent.implicitHeight + 20" in audio
    assert "id: cardContent" in audio
    assert "clip: true" in audio
    # «speech_dispatcher» no tiene espacios: el corte debe partir la palabra.
    assert "wrapMode: Text.WrapAnywhere" in audio
    assert "wrapMode: Text.WordWrap" not in audio.split("component VolumeCard")[1].split("MouseArea {")[0]
    assert "preventStealing: true" in audio
    assert "wheel.accepted = true" in audio

    # Las tarjetas de aplicaciones se envuelven en un Flow determinista
    # dentro de un Column: la sección mide su alto real y las tarjetas no
    # se salen del recuadro ("Aplicaciones").
    assert "Column {" in audio
    assert "id: appsColumn" in audio
    assert "id: appsFlow" in audio
    assert "height: childrenRect.height" in audio
    assert "Layout.preferredHeight: Math.max(childrenRect.height," not in audio
    assert "implicitHeight: appsColumn.implicitHeight + 24" in audio
    assert "implicitHeight: mainColumn.implicitHeight + 24" in audio
    apps_section = audio[audio.index("id: appsSection"):]
    assert "Layout.preferredHeight: implicitHeight" in apps_section
    assert "height: implicitHeight\n" not in apps_section.split(
        "StyledSurface", 1)[0]
    assert "anchors.margins: 12" not in apps_section
    # El relleno de nivel queda siempre dentro de la tarjeta (margen 3 px y
    # tope en 150 %, el máximo de PipeWire).
    assert "fillLevel:" in audio
    assert "Math.max(0, (parent.height - 6) * card.fillLevel)" in audio
    assert "Number(card.value) / 1.5" in audio
    # Orden estable de aplicaciones.
    assert "localeCompare(root.appName(b))" in audio
    assert "Math.max(72" not in audio
    assert "appsFlow.height" not in audio
    # Secciones sin Layout.fillHeight que las obligue a caber a la fuerza.
    assert "verticalStretchFactor" not in audio
    assert "Layout.minimumHeight: 0" not in audio.split("Flickable {", 1)[1][:200]
    # Los dispositivos conservan su altura completa y el scroll los alcanza.
    assert audio.count("Layout.preferredHeight: sinkList.implicitHeight + 16") == 1
    assert audio.count("Layout.preferredHeight: sourceList.implicitHeight + 16") == 1


def test_calendario_eventos_y_formulario_sin_recortes() -> None:
    calendar = text(CALENDAR)
    day_events = text(DAY_EVENTS)

    # La tarjeta de eventos usa ColumnLayout: la lista ocupa el alto libre y
    # el botón «Nuevo evento» tiene su propio hueco.
    assert "import QtQuick.Layouts" in calendar
    events = calendar[calendar.index("id: eventsCard"):
                      calendar.index("// Selector flotante de hora")]
    assert "ColumnLayout {" in events
    assert "Layout.fillHeight: true" in events
    assert "height: Math.max(60" not in calendar
    # El formulario sustituye a la lista y tiene desplazamiento propio.
    assert "id: eventFormScroll" in calendar
    assert "contentHeight: addForm.implicitHeight" in calendar
    assert "interactive: contentHeight > height" in calendar
    assert "clip: true" in events
    # Los Flow de chips y acciones miden su altura real.
    assert events.count("height: childrenRect.height") >= 2
    # El aviso de error ya no se trunca a dos líneas.
    assert "maximumLineCount" not in calendar
    # El conmutador Notificaciones/Eventos pinta siempre su fondo activo.
    switch = calendar[calendar.index("id: switchRow"):calendar.index("id: rightContent")]
    assert "active: root.view === \"events\"" not in switch
    assert "variant: viewButton.active" in switch

    # DayEvents: título con salto de línea y fila que crece; sin recorte a
    # una sola línea.
    assert "maximumLineCount" not in day_events
    assert "wrapMode: Text.WordWrap" in day_events
    assert "titleText.implicitHeight" in day_events
    assert "id: timeText" in day_events
    assert "anchors.left: timeText.right" in day_events


def test_estilo_visual_columnas_responsivas_y_sin_texto_truncado() -> None:
    style = text(STYLE)
    assert "width >= 600 ? 4 : 3" in style
    assert "maximumLineCount" not in style
    # La descripción del perfil y la nota de textura se ven completas.
    assert "styleProfilesPanel.descriptionFor(" in style
    assert "TextureMedia.sourceSummary(" in style


def test_apariencia_y_editor_no_recortan_ayudas_ni_pliegan_flujos() -> None:
    editor = text(EDITOR)
    assert "height: implicitHeight" in editor
    assert editor.count("Layout.preferredHeight: childrenRect.height") >= 2
    assert "maximumLineCount" not in editor

    appearance = text(APPEARANCE)
    assert "maximumLineCount" not in appearance
    assert appearance.count("Loader {") == 5


def test_colores_y_controles_prohibidos_en_los_paneles_auditados() -> None:
    hex_color = re.compile(r"#[0-9a-fA-F]{3,8}\b")
    for path in SCOPED:
        source = text(path)
        assert "QtQuick.Controls" not in source, path.name
        assert hex_color.search(source) is None, path.name
