import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"
import "../icons"

/*
  Panel de efectos de Kabuto Shell para la pestaña «Efectos» de Apariencia.

  Dos bloques independientes que se eligen con un selector superior para no
  mostrar un muro de controles:
  - Efecto CRT: capa opcional (scanlines, grano, viñeta, marco, brillo,
    haz/barrido y parpadeo) desactivada por defecto en todos los perfiles.
    Los valores viven en ThemeStyle (tokens crt* de Theme) y se pueden guardar
    por perfil/rice; un perfil integrado se edita con override del mismo id y
    «Duplicar como rice» crea una copia aparte.
  - Filtros de pantalla: presets y parámetros aplicados con un perfil ICC
    de salida de KWin/KScreen a través del singleton ScreenFilterSettings
    (que habla con `kabuto-wm screen-filter`). Nunca se habla directamente
    con KWin.

  En cada bloque lo común queda a la vista y los ajustes avanzados viven en
  un ExpandableBlock. Es contenido sin ConfigCard propio, con el mismo
  lenguaje que FormaPanel: SettingSwitch, SettingSlider, DropdownChoice y
  StyledSurface con tokens Theme.*, sin controles de Qt ni colores fijos.
*/
ColumnLayout {
    id: effectsPanel

    height: implicitHeight
    spacing: 10

    readonly property bool touchLayout: HandheldMode.enabled
    readonly property string presetNote: ScreenFilterSettings.noteFor(ScreenFilterSettings.preset)
    readonly property string temperatureMode:
        ScreenFilterSettings.temperature > 0.01 ? " (cálido)"
        : (ScreenFilterSettings.temperature < -0.01 ? " (frío)" : "")

    property string section: "crt"
    property bool crtAdvancedOpen: false
    property bool filterAdvancedOpen: false
    // Último tintColor volcado en el campo de texto: permite reflejar cambios
    // externos (preset, quitar filtro) aunque el campo conserve el foco si el
    // usuario no está editando.
    property string syncedTint: ""

    readonly property var sectionRows: [
        { key: "crt", label: "Efecto CRT" },
        { key: "filtros", label: "Filtros de pantalla" }
    ]

    function syncTint(force) {
        if (!tintInput)
            return;
        const editing = tintInput.activeFocus
            && tintInput.text !== effectsPanel.syncedTint;
        if (force === true || !editing) {
            tintInput.text = ScreenFilterSettings.tintColor;
            effectsPanel.syncedTint = ScreenFilterSettings.tintColor;
        }
    }

    function commitTint(text) {
        ScreenFilterSettings.setTintColor(text);
        effectsPanel.syncTint(true);
    }

    Component.onCompleted: effectsPanel.syncTint(true)

    // Cabecera plegable: chip con chevrón y texto, sin animaciones propias
    // (el pliegue lo anima ExpandableBlock).
    component FoldHeader: StyledSurface {
        id: foldHeader

        property bool open: false

        readonly property bool touchUi: HandheldMode.enabled

        default property alias headerItems: headerRow.data

        signal toggled()

        Layout.fillWidth: true
        implicitHeight: foldHeader.touchUi ? 42 : 32
        radius: foldHeader.touchUi ? 12 : 9
        variant: foldHover.hovered ? "focus" : "chip"
        showBorder: false

        RowLayout {
            id: headerRow

            anchors {
                fill: parent
                leftMargin: 10
                rightMargin: 30
            }
            spacing: 6
        }

        LineIcon {
            anchors {
                right: parent.right
                rightMargin: 10
                verticalCenter: parent.verticalCenter
            }
            name: foldHeader.open ? "chevron-up" : "chevron-down"
            size: 15
            color: Theme.iconTint
        }

        HoverHandler {
            id: foldHover
            enabled: !HandheldMode.enabled
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: foldHeader.toggled()
        }
    }

    SegmentedChoice {
        Layout.fillWidth: true
        options: effectsPanel.sectionRows
        value: effectsPanel.section
        onPicked: (key) => effectsPanel.section = key
    }

    // ── Efecto CRT (opcional por perfil/rice) ────────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        visible: effectsPanel.section === "crt"

        Text {
            Layout.fillWidth: true
            text: "Efecto CRT"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: effectsPanel.touchLayout ? 13 : 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            Layout.fillWidth: true
            text: "Desactivado por defecto; opcional por tema/rice."
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: effectsPanel.touchLayout ? 11 : 10
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
        }
    }

    SettingSwitch {
        Layout.fillWidth: true
        visible: effectsPanel.section === "crt"
        label: "Efecto CRT (scanlines, grano, viñeta, marco)"
        note: "Actívalo sólo si quieres el aspecto CRT; todos los perfiles lo traen apagado."
        value: Theme.crtEnabled
        onToggled: ThemeStyle.setCrtOption("enabled", !Theme.crtEnabled)
    }

    // Básicos del CRT: siempre a la vista cuando el bloque está activo.
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        visible: effectsPanel.section === "crt"

        SettingSlider {
            Layout.fillWidth: true
            label: "Scanlines"
            labelWidth: 140
            from: 0
            to: 100
            step: 1
            suffix: " %"
            available: Theme.crtEnabled
            value: Math.round(Theme.crtScanlines * 100)
            onCommitted: (value) => ThemeStyle.setCrtOption("scanlines", value / 100)
        }

        SettingSlider {
            Layout.fillWidth: true
            label: "Grano"
            labelWidth: 140
            from: 0
            to: 100
            step: 1
            suffix: " %"
            available: Theme.crtEnabled
            value: Math.round(Theme.crtGrain * 100)
            onCommitted: (value) => ThemeStyle.setCrtOption("grain", value / 100)
        }

        SettingSlider {
            Layout.fillWidth: true
            label: "Viñeta"
            labelWidth: 140
            from: 0
            to: 100
            step: 1
            suffix: " %"
            available: Theme.crtEnabled
            value: Math.round(Theme.crtVignette * 100)
            onCommitted: (value) => ThemeStyle.setCrtOption("vignette", value / 100)
        }
    }

    FoldHeader {
        Layout.fillWidth: true
        visible: effectsPanel.section === "crt"
        open: effectsPanel.crtAdvancedOpen
        onToggled: effectsPanel.crtAdvancedOpen = !effectsPanel.crtAdvancedOpen

        Text {
            Layout.fillWidth: true
            text: "Ajustes avanzados de CRT"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: effectsPanel.touchLayout ? 12 : 11
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }

    ExpandableBlock {
        Layout.fillWidth: true
        visible: effectsPanel.section === "crt"
        expanded: effectsPanel.crtAdvancedOpen

        ColumnLayout {
            width: parent.width
            spacing: 6

            SettingSlider {
                Layout.fillWidth: true
                label: "Marco"
                labelWidth: 140
                available: Theme.crtEnabled
                from: 0
                to: 100
                step: 1
                suffix: " %"
                value: Math.round(Theme.crtFrame * 100)
                onCommitted: (value) => ThemeStyle.setCrtOption("frame", value / 100)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Brillo"
                labelWidth: 140
                available: Theme.crtEnabled
                from: 0
                to: 100
                step: 1
                suffix: " %"
                value: Math.round(Theme.crtGlow * 100)
                onCommitted: (value) => ThemeStyle.setCrtOption("glow", value / 100)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Paso de scanline"
                labelWidth: 140
                available: Theme.crtEnabled
        from: 2
        to: 8
                step: 1
                suffix: " px"
                value: Math.round(Theme.crtScanlineStep)
                onCommitted: (value) => ThemeStyle.setCrtOption("scanlineStep", Math.round(value))
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Esquina"
                labelWidth: 140
                available: Theme.crtEnabled
        from: 6
        to: 24
                step: 1
                suffix: " px"
                value: Math.round(Theme.crtCornerArm)
                onCommitted: (value) => ThemeStyle.setCrtOption("cornerArm", Math.round(value))
            }

            SettingSwitch {
                Layout.fillWidth: true
                compact: true
                label: "Haz / barrido"
                available: Theme.crtEnabled
                value: Theme.crtBeam
                onToggled: ThemeStyle.setCrtOption("beam", !Theme.crtBeam)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Velocidad del haz"
                labelWidth: 140
                available: Theme.crtEnabled
        from: 3
        to: 20
                step: 1
                suffix: " s"
                value: Math.round(Theme.crtBeamDuration)
                onCommitted: (value) => ThemeStyle.setCrtOption("beamDuration", Math.round(value))
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Opacidad del haz"
                labelWidth: 140
                available: Theme.crtEnabled
                from: 0
                to: 100
                step: 1
                suffix: " %"
                value: Math.round(Theme.crtBeamOpacity * 100)
                onCommitted: (value) => ThemeStyle.setCrtOption("beamOpacity", value / 100)
            }

            SettingSwitch {
                Layout.fillWidth: true
                compact: true
                label: "Parpadeo"
                available: Theme.crtEnabled
                value: Theme.crtFlicker
                onToggled: ThemeStyle.setCrtOption("flicker", !Theme.crtFlicker)
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: effectsPanel.section === "crt"
        text: "En perfiles integrados, los cambios de CRT se guardan como override del perfil (Restablecer CRT recupera los valores de fábrica)."
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: effectsPanel.touchLayout ? 11 : 10
        wrapMode: Text.WordWrap
        elide: Text.ElideRight
    }

    StyledSurface {
        id: resetCrtButton

        Layout.fillWidth: true
        Layout.preferredHeight: effectsPanel.touchLayout ? 44 : 36
        visible: effectsPanel.section === "crt"
        radius: Theme.roundness === 0 || Theme.cutCorners ? 0 : 12
        showBorder: false
        variant: resetCrtHover.hovered ? "focus" : "chip"

        Text {
            anchors.centerIn: parent
            text: "Restablecer CRT"
            color: Theme.surfaceItemColor("chip")
            font.family: Theme.fontUI
            font.pixelSize: effectsPanel.touchLayout ? 12 : 11
            font.weight: Font.DemiBold
        }

        HoverHandler {
            enabled: !HandheldMode.enabled
            id: resetCrtHover
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: ThemeStyle.resetCrt()
        }
    }

    // ── Filtros de pantalla (perfil ICC de KWin/KScreen) ────────────────
    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 4
        visible: effectsPanel.section === "filtros"

        Text {
            Layout.fillWidth: true
            text: "Filtros de pantalla"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: effectsPanel.touchLayout ? 13 : 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            Layout.fillWidth: true
            text: "Se aplican a todo el escritorio con la gestión de color ICC de KWin/KScreen; desactivados por defecto. Mover un control activa el filtro."
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: effectsPanel.touchLayout ? 11 : 10
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
        }
    }

    SettingSwitch {
        Layout.fillWidth: true
        visible: effectsPanel.section === "filtros"
        label: "Filtro de pantalla activo"
        note: "Aplica el preset y los ajustes al escritorio; se puede pausar sin perderlos."
        value: ScreenFilterSettings.enabled
        onToggled: ScreenFilterSettings.setEnabled(!ScreenFilterSettings.enabled)
    }

    DropdownChoice {
        Layout.fillWidth: true
        visible: effectsPanel.section === "filtros"
        options: ScreenFilterSettings.presets
        value: ScreenFilterSettings.preset
        placeholder: "Ninguno"
        onPicked: (key) => ScreenFilterSettings.setPreset(key)
    }

    Text {
        Layout.fillWidth: true
        visible: effectsPanel.section === "filtros"
            && effectsPanel.presetNote.length > 0
        text: effectsPanel.presetNote
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: effectsPanel.touchLayout ? 11 : 10
        wrapMode: Text.WordWrap
        elide: Text.ElideRight
    }

    // Parámetros comunes: intensidad y temperatura.
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        visible: effectsPanel.section === "filtros"

        SettingSlider {
            Layout.fillWidth: true
            label: "Intensidad"
            labelWidth: 140
        from: 0
        to: 200
            step: 1
            suffix: " %"
            value: Math.round(ScreenFilterSettings.intensity * 100)
            onCommitted: (value) => ScreenFilterSettings.setIntensity(value / 100)
        }

        SettingSlider {
            Layout.fillWidth: true
            label: "Temperatura"
            labelWidth: 140
        from: -100
        to: 100
            step: 1
            suffix: effectsPanel.temperatureMode
            value: Math.round(ScreenFilterSettings.temperature * 100)
            onCommitted: (value) => ScreenFilterSettings.setTemperature(value / 100)
        }

        Text {
            Layout.fillWidth: true
            text: "Temperatura: negativo = frío, positivo = cálido."
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: effectsPanel.touchLayout ? 11 : 10
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
        }
    }

    FoldHeader {
        Layout.fillWidth: true
        visible: effectsPanel.section === "filtros"
        open: effectsPanel.filterAdvancedOpen
        onToggled: effectsPanel.filterAdvancedOpen = !effectsPanel.filterAdvancedOpen

        Text {
            Layout.fillWidth: true
            text: "Ajustes avanzados de imagen"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: effectsPanel.touchLayout ? 12 : 11
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }

    ExpandableBlock {
        Layout.fillWidth: true
        visible: effectsPanel.section === "filtros"
        expanded: effectsPanel.filterAdvancedOpen

        ColumnLayout {
            width: parent.width
            spacing: 6


            SettingSlider {
                Layout.fillWidth: true
                label: "Brillo"
                labelWidth: 140
                available: ScreenFilterSettings.preset !== "none"
        from: -50
        to: 50
                step: 1
                suffix: " %"
                value: Math.round(ScreenFilterSettings.brightness * 100)
                onCommitted: (value) => ScreenFilterSettings.setBrightness(value / 100)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Contraste"
                labelWidth: 140
                available: ScreenFilterSettings.preset !== "none"
        from: 20
        to: 200
                step: 1
                suffix: " %"
                value: Math.round(ScreenFilterSettings.contrast * 100)
                onCommitted: (value) => ScreenFilterSettings.setContrast(value / 100)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Saturación"
                labelWidth: 140
                available: ScreenFilterSettings.preset !== "none"
        from: 0
        to: 200
                step: 1
                suffix: " %"
                value: Math.round(ScreenFilterSettings.saturation * 100)
                onCommitted: (value) => ScreenFilterSettings.setSaturation(value / 100)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Gamma"
                labelWidth: 140
                available: ScreenFilterSettings.preset !== "none"
        from: 40
        to: 220
                step: 1
                suffix: " %"
                value: Math.round(ScreenFilterSettings.gamma * 100)
                onCommitted: (value) => ScreenFilterSettings.setGamma(value / 100)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Escala de grises"
                labelWidth: 140
                available: ScreenFilterSettings.preset !== "none"
                from: 0
                to: 100
                step: 1
                suffix: " %"
                value: Math.round(ScreenFilterSettings.grayscale * 100)
                onCommitted: (value) => ScreenFilterSettings.setGrayscale(value / 100)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Invertir"
                labelWidth: 140
                available: ScreenFilterSettings.preset !== "none"
                from: 0
                to: 100
                step: 1
                suffix: " %"
                value: Math.round(ScreenFilterSettings.invert * 100)
                onCommitted: (value) => ScreenFilterSettings.setInvert(value / 100)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Sepia"
                labelWidth: 140
                available: ScreenFilterSettings.preset !== "none"
                from: 0
                to: 100
                step: 1
                suffix: " %"
                value: Math.round(ScreenFilterSettings.sepia * 100)
                onCommitted: (value) => ScreenFilterSettings.setSepia(value / 100)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Cromático"
                labelWidth: 140
                available: ScreenFilterSettings.preset !== "none"
                from: 0
                to: 100
                step: 1
                suffix: " %"
                // 0..100 en la UI equivale a 0..0.02 de desplazamiento en el shader.
                value: Math.round(ScreenFilterSettings.chroma / 0.02 * 100)
                onCommitted: (value) => ScreenFilterSettings.setChroma(value * 0.02 / 100)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "HDR"
                labelWidth: 140
                available: ScreenFilterSettings.preset !== "none"
                from: 0
                to: 100
                step: 1
                suffix: " %"
                value: Math.round(ScreenFilterSettings.hdr * 100)
                onCommitted: (value) => ScreenFilterSettings.setHdr(value / 100)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Tinte"
                labelWidth: 140
                available: ScreenFilterSettings.preset !== "none"
                from: 0
                to: 100
                step: 1
                suffix: " %"
                value: Math.round(ScreenFilterSettings.tintStrength * 100)
                onCommitted: (value) => ScreenFilterSettings.setTintStrength(value / 100)
            }

            StyledSurface {
                Layout.fillWidth: true
                Layout.preferredHeight: effectsPanel.touchLayout ? 46 : 38
                enabled: ScreenFilterSettings.preset !== "none"
                radius: 10
                variant: "internalbg"
                showBorder: false

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        Layout.preferredWidth: 132
                        text: "Color de tinte"
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: effectsPanel.touchLayout ? 13 : 12
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        Layout.preferredWidth: effectsPanel.touchLayout ? 26 : 22
                        Layout.preferredHeight: effectsPanel.touchLayout ? 26 : 22
                        radius: 6
                        color: ScreenFilterSettings.tintColor
                        border.width: 1
                        border.color: Theme.m3OutlineVariant
                    }

                    TextInput {
                        id: tintInput
                        Layout.fillWidth: true
                        text: ScreenFilterSettings.tintColor
                        color: Theme.text
                        selectionColor: Theme.m3Primary
                        selectedTextColor: Theme.m3OnPrimary
                        font.family: Theme.fontMono
                        font.pixelSize: effectsPanel.touchLayout ? 13 : 12
                        selectByMouse: true
                        activeFocusOnPress: true
                        inputMethodHints: Qt.ImhNoPredictiveText
                        clip: true
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Color de tinte"
                        Accessible.description: "Color hexadecimal del tinte del filtro de pantalla"
                        Accessible.focusable: true
                        onActiveFocusChanged: {
                            if (activeFocus)
                                VirtualKeyboard.fieldFocused(tintInput);
                            else
                                VirtualKeyboard.fieldBlurred(tintInput);
                        }
                        onEditingFinished: effectsPanel.commitTint(text)
                        Keys.onReturnPressed: effectsPanel.commitTint(tintInput.text)
                        Keys.onEnterPressed: effectsPanel.commitTint(tintInput.text)
                    }
                }

                Connections {
                    target: ScreenFilterSettings
                    function onTintColorChanged() {
                        effectsPanel.syncTint(false);
                    }
                }
            }
        }
    }

    StyledSurface {
        id: clearFilterButton

        Layout.fillWidth: true
        Layout.preferredHeight: effectsPanel.touchLayout ? 44 : 36
        visible: effectsPanel.section === "filtros"
        radius: Theme.roundness === 0 || Theme.cutCorners ? 0 : 12
        showBorder: false
        variant: clearFilterHover.hovered ? "focus" : "chip"

        Text {
            anchors.centerIn: parent
            text: "Quitar filtro"
            color: Theme.surfaceItemColor("chip")
            font.family: Theme.fontUI
            font.pixelSize: effectsPanel.touchLayout ? 12 : 11
            font.weight: Font.DemiBold
        }

        HoverHandler {
            enabled: !HandheldMode.enabled
            id: clearFilterHover
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (tintInput.activeFocus)
                    tintInput.focus = false;
                ScreenFilterSettings.clearFilter();
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: effectsPanel.section === "filtros"
            && ScreenFilterSettings.lastError.length > 0
        text: ScreenFilterSettings.lastError
        color: Theme.m3Error
        font.family: Theme.fontUI
        font.pixelSize: effectsPanel.touchLayout ? 11 : 10
        wrapMode: Text.WordWrap
        elide: Text.ElideRight
    }

    Text {
        Layout.fillWidth: true
        visible: effectsPanel.section === "filtros"
        text: "El filtro se aplica con un perfil ICC por salida de KWin/KScreen (preferencia de precisión); al desactivarlo se restaura el perfil de color original. Los ajustes se guardan en screen-filter.json."
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: effectsPanel.touchLayout ? 11 : 10
        wrapMode: Text.WordWrap
        elide: Text.ElideRight
    }
}
