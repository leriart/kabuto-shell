import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"
import "../music"

/*
  Configs de Kabuto Shell — tablero de apariencia, disposición y escala.

  La tarjeta principal «Apariencia» (AppearancePanel.qml) reúne tres ejes
  independientes:
  - Forma: barra, dock y esquinas (overrides en style.json).
  - Estilo visual: los 12 perfiles de StyleProfiles.js.
  - Paleta: las cinco paletas y el modo automático por hora.

  Debajo queda el tablero operativo: Barra y dock, Batería, Escala, Música
  y Shell. Barra y dock abre el panel único BarDockPanel; Batería comparte
  BatterySettings; Escala escribe scale.env y reinicia el servicio; Música
  usa musicSettings; Shell revisa/aplica actualizaciones y los sonidos de
  eventos. Todo el panel vive dentro del Flickable del submenú y usa los
  tokens de Theme.
*/
Flickable {
    id: root

    clip: true
    contentWidth: width
    contentHeight: body.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    // Preferencia compartida con MusicPanel y el visualizador de fondo (la
    // instancia vive en shell.qml).
    property var musicSettings: null
    // La tarjeta Barra y dock es una entrada al panel único "Barra y dock".
    signal openBarDockRequested()

    readonly property string currentVisualizer: musicSettings
        ? musicSettings.visualizer
        : "vinyl"

    readonly property string currentDesktopVisualizerMode: musicSettings
        ? musicSettings.desktopVisualizerMode
        : "off"

    readonly property var visualizerRows: [
        {
            key: "vinyl",
            label: "Vinilo",
            note: "Disco girando con la carátula, como hasta ahora."
        },
        {
            key: "retro",
            label: "Cassette",
            note: "Cassette con carretes y cinta; se muestra en modo compacto."
        }
    ]

    readonly property var desktopVisualizerRows: [
        {
            key: "off",
            label: "Silencio",
            note: "Apaga el visualizador."
        },
        {
            key: "bars",
            label: "Escamas",
            note: "Escamas que crecen desde el borde inferior."
        },
        {
            key: "waves",
            label: "Mareas",
            note: "Marea suave que rellena el borde inferior."
        },
        {
            key: "solid",
            label: "Núcleo",
            note: "Barras redondeadas y opacas, como el modo compacto."
        }
    ]

    readonly property var scaleRows: [
        {
            key: "0.5",
            label: "50 %",
            note: "Todo a la mitad: cabe mucho más en pantallas pequeñas."
        },
        {
            key: "0.75",
            label: "75 %",
            note: "Algo más compacto que el tamaño de diseño."
        },
        {
            key: "0.8",
            label: "80 %",
            note: "Más compacta sin perder demasiada legibilidad."
        },
        {
            key: "0.9",
            label: "90 %",
            note: "Ligeramente más pequeña que el tamaño de diseño."
        },
        {
            key: "1",
            label: "100 %",
            note: "Tamaño de diseño de la shell."
        },
        {
            key: "1.25",
            label: "125 %",
            note: "Algo más grande, para pantallas de mucha resolución."
        },
        {
            key: "1.5",
            label: "150 %",
            note: "Todo a 1.5x: más cómodo en pantallas muy densas."
        }
    ]

    readonly property string scaleValue: {
        const held = scaleFile.text().trim().replace(/^QT_SCALE_FACTOR=/, "");
        for (let i = 0; i < root.scaleRows.length; i++) {
            if (root.scaleRows[i].key === held)
                return held;
        }
        return "1";
    }

    // Chips táctiles de los umbrales de batería. BatterySettings valida
    // igualmente los rangos al recibir el clic; los chips imposibles
    // (crítica >= baja o baja <= crítica) se pintan apagados.
    readonly property var batteryWarningChoices: [15, 20, 25, 30]
    readonly property var batteryCriticalChoices: [5, 10, 15]

    // La escala es una variable de entorno del servicio, no un ajuste de QML:
    // el drop-in de systemd lee este fichero al arrancar. Se escribe atómico
    // para no dejar texto a medias si la shell se reinicia en ese momento.
    // El drop-in se reescribe aquí también porque quien actualice con un
    // simple git pull no habrá pasado por install.sh.
    readonly property string scalePatch: [
        "import os, sys",
        "path = sys.argv[1]",
        "wanted = sys.argv[2]",
        "dropin = sys.argv[3]",
        "os.makedirs(os.path.dirname(path), exist_ok=True)",
        "tmp = path + '.tmp'",
        "with open(tmp, 'w', encoding='utf-8') as handle:",
        "    handle.write('QT_SCALE_FACTOR=' + wanted + '\\n')",
        "os.replace(tmp, path)",
        "os.makedirs(os.path.dirname(dropin), exist_ok=True)",
        "with open(dropin, 'w', encoding='utf-8') as handle:",
        "    handle.write('[Service]\\nEnvironmentFile=-%h/.config/caparazon/scale.env\\n')"
    ].join("\n")

    function noteFor(rows, key) {
        for (let i = 0; i < rows.length; i++) {
            if (rows[i].key === key)
                return rows[i].note;
        }
        return "";
    }

    function labelFor(rows, key) {
        for (let i = 0; i < rows.length; i++) {
            if (rows[i].key === key)
                return rows[i].label;
        }
        return "";
    }

    function setScale(key) {
        if (root.scaleValue === key)
            return;
        scaleWriter.command = [
            "python3", "-c", root.scalePatch,
            ThemeStyle.configDir + "/scale.env",
            key,
            ThemeStyle.configDir + "/../systemd/user/"
                + "caparazon-shell.service.d/scale.conf"
        ];
        scaleWriter.running = true;
    }

    // El interruptor de sonidos vive en sound.json: se parchea con python3
    // igual que dock.json, por si el archivo gana claves más adelante.
    readonly property string soundPrefsPatch: [
        "import json, os, sys",
        "path = sys.argv[1]",
        "wanted = sys.argv[2] == '1'",
        "os.makedirs(os.path.dirname(path), exist_ok=True)",
        "data = {}",
        "try:",
        "    with open(path, encoding='utf-8') as handle:",
        "        loaded = json.load(handle)",
        "    if isinstance(loaded, dict):",
        "        data = loaded",
        "except (OSError, ValueError):",
        "    data = {}",
        "data['enabled'] = wanted",
        "tmp = path + '.tmp'",
        "with open(tmp, 'w', encoding='utf-8') as handle:",
        "    json.dump(data, handle)",
        "os.replace(tmp, path)"
    ].join("\n")

    readonly property bool soundsEnabled: soundPrefsPanel.enabled

    // El tema de sonido lo aplica Plasma en kdeglobals ([Sounds] Theme);
    // la nota del interruptor lo enseña y watchChanges lo mantiene al día.
    readonly property string soundTheme: root.parseSoundTheme(kdeGlobalsFile.text())

    function setSoundsEnabled(enabled) {
        if (root.soundsEnabled === enabled)
            return;
        soundPrefsWriter.command = [
            "python3", "-c", root.soundPrefsPatch,
            ThemeStyle.configDir + "/sound.json",
            enabled ? "1" : "0"
        ];
        soundPrefsWriter.running = true;
    }

    function parseSoundTheme(text) {
        const lines = String(text).split("\n");
        let inSounds = false;
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line === "[Sounds]") {
                inSounds = true;
                continue;
            }
            if (line.startsWith("["))
                inSounds = false;
            if (inSounds && line.startsWith("Theme="))
                return line.slice(6).trim() || "ocean";
        }
        return "ocean";
    }

    function updateStatusText() {
        if (!UpdateStatus.loaded || UpdateStatus.repo === "")
            return "Actualizaciones no disponibles.";
        if (UpdateStatus.state === "checking")
            return "Buscando actualizaciones…";
        if (UpdateStatus.state === "updating")
            return "Actualizando y reiniciando la shell…";
        if (UpdateStatus.dirty)
            return "Tienes cambios locales: actualiza a mano.";
        if (UpdateStatus.state === "available")
            return UpdateStatus.pendingText;
        if (UpdateStatus.state === "offline")
            return "Sin conexión; se reintentará sola.";
        if (UpdateStatus.state === "error")
            return "No se pudo actualizar; mira update.log.";
        if (UpdateStatus.state === "uptodate")
            return "Estás al día.";
        return "Se revisa sola cada hora.";
    }

    readonly property real columnGap: 12
    readonly property real dashboardGap: 8
    readonly property real rightColumnWidth: Math.max(210,
        Math.min(270, (root.width - root.columnGap) * 0.38))
    readonly property real leftColumnWidth: Math.max(260,
        root.width - root.columnGap - root.rightColumnWidth)
    readonly property real rightColumnX: root.leftColumnWidth + root.columnGap

    // Alturas de las tarjetas del tablero. La tarjeta Apariencia es la
    // primera y mide su contenido según la pestaña activa; el Flickable del
    // panel desplaza el resto sin recortar nada.
    readonly property real layoutHeight: 190
    readonly property real scaleHeight: Math.max(138, root.height * 0.33)
    // Música cede un poco de alto y Shell pide más: acoge ahora el
    // interruptor de sonidos de eventos.
    readonly property real musicHeight: Math.max(134, root.height * 0.32)
    readonly property real shellHeight: Math.max(148,
        root.height - root.scaleHeight - root.musicHeight - 2 * root.dashboardGap)
    readonly property real batteryCardHeight: 148

    // Interruptor de avisos de batería en el encabezado de su tarjeta.
    Component {
        id: batteryToggle

        CompactToggle {
            height: 44
            label: "Avisos"
            value: BatterySettings.enabled
            onToggled: BatterySettings.setEnabled(!BatterySettings.enabled)
        }
    }

    Column {
        id: body

        width: root.width
        height: implicitHeight
        spacing: 0

        // Apariencia unificada: estilo visual, paleta y perfiles (escenas)
        // comparten una sola tarjeta con tres pestañas claras.
        Item {
            id: appearanceSection

            width: root.width
            height: appearanceCard.height + root.dashboardGap
            implicitHeight: height

            AppearancePanel {
                id: appearanceCard

                x: 0
                y: 0
                width: root.width
                height: implicitHeight
            }
        }

        // Tablero: primera columna con Barra y dock + Batería; segunda con
        // Escala, Música y Shell. Las alturas son dinámicas y el Flickable
        // del panel hace el resto.
        Item {
            id: dashboard

            width: root.width
            height: Math.max(leftColumn.implicitHeight,
                rightColumn.implicitHeight)
            implicitHeight: height

            Column {
                id: leftColumn

                width: root.leftColumnWidth
                spacing: root.dashboardGap

                ConfigCard {
                                id: layoutCard
                                width: parent.width
                                height: root.layoutHeight
                                title: "Barra y dock"
                                subtitle: "Módulos, posición, ancho y apps del dock"
                                iconKind: "layout"

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 10

                                    Text {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        text: "Todas las opciones de la barra y del dock están reunidas en un único panel: modo, posición, monitores, ancho, módulos, tamaño del dock y apps ancladas."
                                        color: Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: 11
                                        wrapMode: Text.WordWrap
                                        elide: Text.ElideRight
                                        verticalAlignment: Text.AlignVCenter
                                    }

                                    StyledSurface {
                                        id: openBarDockButton
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 38
                                        radius: 12
                                        variant: openBarDockHover.hovered
                                            ? "primaryFocus" : "primary"
                                        showBorder: false

                                        Text {
                                            anchors.centerIn: parent
                                            text: "Abrir Barra y dock"
                                            color: Theme.surfaceItemColor("primary")
                                            font.family: Theme.fontUI
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }

                                        HoverHandler {
                                            id: openBarDockHover
                                            cursorShape: Qt.PointingHandCursor
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.openBarDockRequested()
                                        }
                                    }
                                }
                            }

                ConfigCard {
                                id: batteryCard
                                width: parent.width
                                height: root.batteryCardHeight
                                title: "Batería"
                                subtitle: BatterySettings.enabled
                                    ? "Baja " + BatterySettings.warningThreshold
                                        + " % · Crítica "
                                        + BatterySettings.criticalThreshold + " %"
                                    : "Avisos desactivados"
                                glyph: "電"
                                headerAction: batteryToggle

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 12

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        spacing: 4

                                        Text {
                                            Layout.fillWidth: true
                                            text: "Batería baja · "
                                                + BatterySettings.warningThreshold + " %"
                                            color: Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                            wrapMode: Text.NoWrap
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Repeater {
                                                model: root.batteryWarningChoices

                                                delegate: StyledSurface {
                                                    id: warningChip

                                                    required property int modelData

                                                    readonly property bool current:
                                                        BatterySettings.warningThreshold
                                                            === warningChip.modelData
                                                    readonly property bool available:
                                                        warningChip.modelData
                                                            > BatterySettings.criticalThreshold

                                                    Layout.fillWidth: true
                                                    Layout.minimumHeight: 36
                                                    Layout.preferredHeight: 36
                                                    height: 36
                                                    radius: 12
                                                    variant: warningChip.current
                                                        ? "primary" : "chip"
                                                    showBorder: false
                                                    opacity: warningChip.available ? 1 : 0.45

                                                    Text {
                                                        anchors.centerIn: parent
                                                        width: parent.width - 4
                                                        horizontalAlignment: Text.AlignHCenter
                                                        text: warningChip.modelData + " %"
                                                        color: warningChip.current
                                                            ? Theme.surfaceItemColor("primary")
                                                            : Theme.text
                                                        font.family: Theme.fontUI
                                                        font.pixelSize: 11
                                                        font.weight: Font.DemiBold
                                                        elide: Text.ElideRight
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        enabled: warningChip.available
                                                        cursorShape: warningChip.available
                                                            ? Qt.PointingHandCursor
                                                            : Qt.ArrowCursor
                                                        onClicked: {
                                                            BatterySettings.setWarningThreshold(
                                                                warningChip.modelData);
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        spacing: 4

                                        Text {
                                            Layout.fillWidth: true
                                            text: "Batería crítica · "
                                                + BatterySettings.criticalThreshold + " %"
                                            color: Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                            wrapMode: Text.NoWrap
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Repeater {
                                                model: root.batteryCriticalChoices

                                                delegate: StyledSurface {
                                                    id: criticalChip

                                                    required property int modelData

                                                    readonly property bool current:
                                                        BatterySettings.criticalThreshold
                                                            === criticalChip.modelData
                                                    readonly property bool available:
                                                        criticalChip.modelData
                                                            < BatterySettings.warningThreshold

                                                    Layout.fillWidth: true
                                                    Layout.minimumHeight: 36
                                                    Layout.preferredHeight: 36
                                                    height: 36
                                                    radius: 12
                                                    variant: criticalChip.current
                                                        ? "primary" : "chip"
                                                    showBorder: false
                                                    opacity: criticalChip.available ? 1 : 0.45

                                                    Text {
                                                        anchors.centerIn: parent
                                                        width: parent.width - 4
                                                        horizontalAlignment: Text.AlignHCenter
                                                        text: criticalChip.modelData + " %"
                                                        color: criticalChip.current
                                                            ? Theme.surfaceItemColor("primary")
                                                            : Theme.text
                                                        font.family: Theme.fontUI
                                                        font.pixelSize: 11
                                                        font.weight: Font.DemiBold
                                                        elide: Text.ElideRight
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        enabled: criticalChip.available
                                                        cursorShape: criticalChip.available
                                                            ? Qt.PointingHandCursor
                                                            : Qt.ArrowCursor
                                                        onClicked: {
                                                            BatterySettings.setCriticalThreshold(
                                                                criticalChip.modelData);
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
            }

            Column {
                id: rightColumn

                x: root.rightColumnX
                width: root.rightColumnWidth
                spacing: root.dashboardGap

                ConfigCard {
                                id: scaleCard
                                width: parent.width
                                height: root.scaleHeight
                                title: "Escala"
                                subtitle: root.labelFor(root.scaleRows, root.scaleValue)
                                iconKind: "scale"

                                // Botones discretos en lugar de deslizador: la shell sólo
                                // admite pasos conocidos. La cuadrícula reparte el ancho de
                                // la tarjeta, así los chips nunca se salen de ella.
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 4
                                    columnSpacing: 6
                                    rowSpacing: 6

                                    Repeater {
                                        model: root.scaleRows

                                        delegate: StyledSurface {
                                            id: scaleChip

                                            required property var modelData

                                            readonly property bool current:
                                                root.scaleValue === scaleChip.modelData.key

                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 28
                                            radius: 12
                                            variant: scaleChip.current
                                                ? "primary" : "chip"
                                            showBorder: false

                                            Text {
                                                anchors.centerIn: parent
                                                text: scaleChip.modelData.label
                                                color: scaleChip.current
                                                    ? Theme.surfaceItemColor("primary")
                                                    : Theme.text
                                                font.family: Theme.fontUI
                                                font.pixelSize: 11
                                                font.weight: scaleChip.current
                                                    ? Font.DemiBold
                                                    : Font.Normal
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.setScale(scaleChip.modelData.key)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: "Se aplica al reiniciar la shell."
                                    color: Theme.textDim
                                    font.family: Theme.fontUI
                                    font.pixelSize: 10
                                    wrapMode: Text.WordWrap
                                    elide: Text.ElideRight
                                }
                            }

                ConfigCard {
                                id: musicCard
                                width: parent.width
                                height: root.musicHeight
                                title: "Música"
                                iconKind: "music"

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 6

                                    // Vinilo / Cassette: una sola línea compacta (icono
                                    // inline + texto), con la misma etiqueta a la izquierda
                                    // que la fila de visualizadores para que todo alinee.
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.minimumHeight: 26
                                        spacing: 6

                                        Text {
                                            Layout.preferredWidth: 72
                                            Layout.fillHeight: true
                                            verticalAlignment: Text.AlignVCenter
                                            text: "Compacto"
                                            color: Theme.textDim
                                            font.family: Theme.fontUI
                                            font.pixelSize: 9
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        Repeater {
                                            model: root.visualizerRows

                                            delegate: StyledSurface {
                                                id: musicOption

                                                required property var modelData

                                                readonly property bool current:
                                                    root.currentVisualizer === musicOption.modelData.key

                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                radius: 13
                                                variant: musicOption.current
                                                    ? "primary" : "chip"
                                                showBorder: false

                                                Row {
                                                    anchors.centerIn: parent
                                                    spacing: 5

                                                    ConfigIcon {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 13
                                                        height: 13
                                                        kind: musicOption.modelData.key === "retro"
                                                            ? "cassette"
                                                            : "vinyl"
                                                        color: musicOption.current
                                                            ? Theme.surfaceItemColor("primary")
                                                            : Theme.iconTint
                                                    }

                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: musicOption.modelData.label
                                                        color: musicOption.current
                                                            ? Theme.surfaceItemColor("primary")
                                                            : Theme.text
                                                        font.family: Theme.fontUI
                                                        font.pixelSize: 10
                                                        font.weight: musicOption.current
                                                            ? Font.DemiBold
                                                            : Font.Normal
                                                    }
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (root.musicSettings)
                                                            root.musicSettings.setVisualizer(musicOption.modelData.key);
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Visualizadores a pantalla completa: silencio o un
                                    // estilo de visualizador.
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.minimumHeight: 26
                                        spacing: 6

                                        Text {
                                            Layout.preferredWidth: 72
                                            Layout.fillHeight: true
                                            verticalAlignment: Text.AlignVCenter
                                            text: "Visualizadores"
                                            color: Theme.textDim
                                            font.family: Theme.fontUI
                                            font.pixelSize: 9
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        SegmentedChoice {
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            compact: true
                                            options: root.desktopVisualizerRows
                                            value: root.currentDesktopVisualizerMode
                                            onPicked: (key) => {
                                                if (root.musicSettings)
                                                    root.musicSettings.setDesktopVisualizerMode(key);
                                            }
                                        }
                                    }
                                }
                            }

                ConfigCard {
                                id: shellCard
                                width: parent.width
                                height: root.shellHeight
                                title: "Shell"
                                subtitle: "Actualización de la shell"
                                glyph: "猫"

                                readonly property bool upToDate:
                                    UpdateStatus.loaded && UpdateStatus.repo !== ""
                                    && UpdateStatus.state === "uptodate"
                                readonly property bool hasProblem:
                                    UpdateStatus.dirty || UpdateStatus.state === "error"
                                readonly property bool canCheck: UpdateStatus.loaded
                                    && UpdateStatus.repo !== ""
                                    && !UpdateStatus.dirty
                                    && UpdateStatus.state !== "updating"

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 10

                                    // Indicador de estado: al día, problema o revisando.
                                    Rectangle {
                                        width: 26
                                        height: 26
                                        radius: 13
                                        color: shellCard.upToDate
                                            ? Theme.m3Primary
                                            : shellCard.hasProblem
                                                ? Theme.m3ErrorContainer
                                                : Theme.chipHover

                                        Behavior on color {
                                            ColorAnimation { duration: Theme.durFast }
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: shellCard.upToDate
                                                ? "✓"
                                                : shellCard.hasProblem
                                                    ? "!"
                                                    : "…"
                                            color: shellCard.upToDate
                                                ? Theme.m3OnPrimary
                                                : shellCard.hasProblem
                                                    ? Theme.m3OnErrorContainer
                                                    : Theme.textDim
                                            font.family: Theme.fontUI
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.updateStatusText()
                                        color: UpdateStatus.state === "error"
                                            ? Theme.m3Error
                                            : Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: 11
                                        wrapMode: Text.WordWrap
                                        elide: Text.ElideRight
                                        verticalAlignment: Text.AlignVCenter
                                    }

                                    StyledSurface {
                                        id: updateButton

                                        Layout.preferredWidth: updateLabel.implicitWidth + 24
                                        height: 32
                                        radius: 11
                                        variant: UpdateStatus.pending && !UpdateStatus.dirty
                                            ? "primary" : "chip"
                                        showBorder: false
                                        opacity: shellCard.canCheck ? 1 : 0.6

                                        Text {
                                            id: updateLabel

                                            anchors.centerIn: parent
                                            text: UpdateStatus.pending && !UpdateStatus.dirty
                                                ? "Actualizar ahora"
                                                : UpdateStatus.state === "updating"
                                                    ? "Actualizando…"
                                                    : UpdateStatus.state === "checking"
                                                        ? "Buscando…"
                                                        : "Buscar"
                                            color: UpdateStatus.pending && !UpdateStatus.dirty
                                                ? Theme.surfaceItemColor("primary")
                                                : Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            enabled: shellCard.canCheck
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (UpdateStatus.pending && !UpdateStatus.dirty)
                                                    UpdateStatus.startUpdate();
                                                else
                                                    UpdateStatus.refresh();
                                            }
                                        }
                                    }
                                }

                                // Sonidos de la shell: el interruptor vive junto a la
                                // tarjeta de actualización; la nota enseña el tema activo.
                                SettingSwitch {
                                    Layout.fillWidth: true
                                    compact: true
                                    label: "Sonidos de eventos"
                                    note: "Tema: " + root.soundTheme
                                    value: root.soundsEnabled
                                    onToggled: root.setSoundsEnabled(!root.soundsEnabled)
                                }
                            }
            }
        }
    }

    FileView {
        id: scaleFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: ThemeStyle.configDir + "/scale.env"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    Process {
        id: scaleWriter
        onExited: shellRestart.running = true
    }

    FileView {
        id: soundPrefsFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: ThemeStyle.configDir + "/sound.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: soundPrefsPanel
            property bool enabled: true
        }
    }

    Process {
        id: soundPrefsWriter
        onExited: soundPrefsFile.reload()
    }

    FileView {
        id: kdeGlobalsFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: Quickshell.env("HOME") + "/.config/kdeglobals"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    // El reinicio va desacoplado en su propia sesión: si muriera con la shell
    // no llegaría a relanzarla.
    Process {
        id: shellRestart
        command: [
            "setsid", "sh", "-c",
            "sleep 0.5; systemctl --user daemon-reload; systemctl --user restart caparazon-shell.service"
        ]
    }
}
