import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"
import "../icons/BarIcons.js" as BarIcons

/*
  Categoría de audio del submenú, adaptada de AudioPanel.qml de Caparazón
  Shell (GPL-3.0, ver FORK.md/CONTRIBUTING.md): tarjetas con sliders verticales
  para salida, micrófono y cada aplicación que suena, con su icono. Cambio de
  dispositivos desde los desplegables de las tarjetas principales y silencio
  por aplicación desde su icono. Usa StyledSurface y los tokens de Kabuto.
*/
Flickable {
    id: root

    // Un único scroll para toda la categoría: con muchos dispositivos o
    // varias aplicaciones sonando, las tarjetas crecen y se alcanzan todas
    // en lugar de recortarse o solaparse.
    clip: true
    contentWidth: width
    // Holgura inferior: el último elemento no queda pegado al borde
    // redondeado de la tarjeta al desplazar hasta el final.
    // Se mide el alto real pintado (no solo el implícito) para que el
    // scroll alcance también la última fila cuando el implícito y la
    // geometría difieren.
    contentHeight: Math.max(content.height, content.implicitHeight,
        content.childrenRect.height) + 10
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property string checkIcon: IconResolver.firstOf([
        "emblem-ok", "checkmark", "dialog-ok-apply"
    ])
    readonly property bool touchUi: HandheldMode.enabled
    readonly property int cardWidth: root.touchUi ? 96 : 84
    readonly property int cardSpacing: 10

    property bool showSinks: false
    property bool showSources: false

    PwObjectTracker {
        objects: Pipewire.nodes ? Pipewire.nodes.values : []
    }

    function audioNodes(sinks) {
        const all = Pipewire.nodes ? Pipewire.nodes.values : [];
        const flag = sinks ? PwNodeType.Sink : PwNodeType.Source;
        return all.filter(function(node) {
            if (node.isStream)
                return false;
            if (String(node.name).endsWith(".monitor"))
                return false;
            if ((node.type & PwNodeType.Audio) === 0)
                return false;
            return (node.type & flag) !== 0;
        });
    }

    function sortedNodes(nodes, defaultNode) {
        const copy = nodes.slice();
        const defaultName = defaultNode ? defaultNode.name : "";
        copy.sort(function(a, b) {
            const aFirst = a.name === defaultName ? 0 : 1;
            const bFirst = b.name === defaultName ? 0 : 1;
            if (aFirst !== bFirst)
                return aFirst - bFirst;
            return String(a.description || a.name)
                .localeCompare(String(b.description || b.name));
        });
        return copy;
    }

    readonly property var appStreams: {
        const all = Pipewire.nodes ? Pipewire.nodes.values : [];
        const list = all.filter(function(node) {
            return node.isStream && node.audio
                && (node.type & PwNodeType.Audio) !== 0
                && (node.type & PwNodeType.Sink) !== 0;
        });
        // Orden estable: sin esto las tarjetas cambian de sitio cuando
        // PipeWire reordena sus nodos o actualiza propiedades.
        list.sort(function(a, b) {
            return root.appName(a).localeCompare(root.appName(b));
        });
        return list;
    }

    function appName(node) {
        const props = node.properties || {};
        return String(props["application.name"]
            || node.description || node.name || "Aplicación");
    }

    function appIcon(node) {
        const props = node.properties || {};
        const names = [];
        if (props["application.icon_name"])
            names.push(String(props["application.icon_name"]));
        if (props["application.process.binary"])
            names.push(String(props["application.process.binary"]));
        names.push(root.appName(node).toLowerCase().replace(/\s+/g, "-"));
        names.push("audio-volume-high", "audio-x-generic");
        return IconResolver.firstOf(names);
    }

    // Slider vertical dentro de tarjeta, estilo del submenú.
    component VolumeCard: Item {
        id: card

        property string label: ""
        property string appIconSource: ""
        property bool microphone: false
        property real value: 0
        property bool muted: false
        property bool expandable: false
        property bool expanded: false

        signal moved(real value)
        signal iconActivated()
        signal toggled()

        readonly property real fillLevel:
            Math.max(0, Math.min(1, Number(card.value) / 1.5))

        width: root.cardWidth
        clip: true
        // Alto explícito e implícito: sin ``implicitHeight`` la tarjeta
        // mide 0 y ningún contenedor (Row, Flow) reserva su alto real,
        // así que la fila y la sección de apps quedaban más cortas que
        // el contenido pintado y la etiqueta se salía por abajo.
        implicitWidth: root.cardWidth
        implicitHeight: Math.max(root.touchUi ? 158 : 150,
            cardContent.implicitHeight + 20)
        // Alto mínimo de la tarjeta; si el nombre de la app ocupa varias
        // líneas, la tarjeta crece para no recortar el dato.
        height: implicitHeight

        StyledSurface {
            anchors.fill: parent
            radius: Theme.radius + 4
            variant: "chip"
            showBorder: false
        }

        // Relleno de nivel: sube desde abajo sin salirse nunca de la
        // tarjeta (margen de 3 px y tope en 150 %, el máximo de PipeWire).
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 3
            height: Math.max(0, (parent.height - 6) * card.fillLevel)
            radius: Math.min(height > 0 ? (parent.height - 6) / 2 : 0,
                Theme.radius + 2)
            color: card.muted ? Theme.textDim : Theme.m3Primary
            opacity: 0.85
        }

        Column {
            id: cardContent
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 10
            }
            spacing: 6

            Item {
                width: parent.width
                height: 30

                IconImage {
                    anchors.centerIn: parent
                    visible: card.appIconSource !== ""
                    implicitSize: 22
                    source: card.appIconSource
                }

                LineIcon {
                    anchors.centerIn: parent
                    visible: card.appIconSource === ""
                    name: BarIcons.volumeLineName(
                        card.muted, card.value, card.microphone)
                    size: 22
                    color: card.muted
                        ? Theme.iconTintMuted : Theme.iconTint
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: Math.round(card.value * 100) + " %"
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Item {
                width: parent.width
                height: 46
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: card.label
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: 10
                // «speech_dispatcher» no tiene espacios: sin este corte la
                // etiqueta desborda la tarjeta en vez de partirse.
                wrapMode: Text.WrapAnywhere
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            // El arrastre vertical regula el volumen; no debe robarse al
            // Flickable del panel.
            preventStealing: true
            function applyAt(y) {
                const ratio = 1 - Math.max(0,
                    Math.min(1, y / card.height));
                card.moved(ratio * 1.5);
            }
            onPressed: (mouse) => applyAt(mouse.y)
            onPositionChanged: (mouse) => {
                if (pressed)
                    applyAt(mouse.y);
            }
            onClicked: (mouse) => {
                if (mouse.y < 44 && Math.abs(mouse.x - card.width / 2) < 22)
                    card.iconActivated();
            }
            onWheel: (wheel) => {
                const delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                card.moved(Math.max(0,
                    Math.min(1.5, card.value + delta)));
                wheel.accepted = true;
            }
        }

        // Chevron para cambiar de dispositivo.
        Item {
            visible: card.expandable
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 4
            width: 22
            height: 22

            LineIcon {
                anchors.centerIn: parent
                name: card.expanded ? "chevron-up" : "chevron-down"
                size: 12
                color: Theme.iconTintMuted
            }

            ActionButton {
                anchors.fill: parent
                label: card.expanded
                    ? "Cerrar lista de dispositivos" : "Elegir dispositivo"
                description: "Cambiar el dispositivo de " + card.label
                focusRadius: 6
                onClicked: card.toggled()
            }
        }
    }

    ColumnLayout {
        id: content

        width: root.width
        // ``height`` manda sobre la geometría pintada; el implícito solo
        // alimenta ``contentHeight``. Con ``implicitHeight`` declarado
        // arriba, explícito e implícito coinciden siempre.
        height: Math.max(implicitHeight, childrenRect.height)
        spacing: 12

        Item {
            id: mainSection
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            implicitHeight: mainColumn.implicitHeight + 24

            StyledSurface {
                anchors.fill: parent
                radius: Theme.radius + 4
                variant: "chip"
                showBorder: false
            }

            ColumnLayout {
                id: mainColumn
                x: 12
                y: 12
                width: parent.width - 24
                height: implicitHeight
                spacing: 10

                Text {
                    text: "Audio"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    Row {
                        id: mainCards
                        Layout.alignment: Qt.AlignTop
                        spacing: 10

                        VolumeCard {
                            label: "Volumen"
                            value: root.sink && root.sink.audio
                                ? root.sink.audio.volume : 0
                            muted: root.sink && root.sink.audio
                                ? root.sink.audio.muted : false
                            onToggled: {
                                root.showSinks = !root.showSinks;
                                root.showSources = false;
                            }
                            onMoved: (value) => {
                                if (root.sink && root.sink.audio)
                                    root.sink.audio.volume = value;
                            }
                            onIconActivated: {
                                if (root.sink && root.sink.audio)
                                    root.sink.audio.muted = !root.sink.audio.muted;
                            }
                        }

                        VolumeCard {
                            visible: !!root.source
                            label: "Micrófono"
                            microphone: true
                            value: root.source && root.source.audio
                                ? root.source.audio.volume : 0
                            muted: root.source && root.source.audio
                                ? root.source.audio.muted : false
                            onToggled: {
                                root.showSources = !root.showSources;
                                root.showSinks = false;
                            }
                            onMoved: (value) => {
                                if (root.source && root.source.audio)
                                    root.source.audio.volume = value;
                            }
                            onIconActivated: {
                                if (root.source && root.source.audio)
                                    root.source.audio.muted
                                        = !root.source.audio.muted;
                            }
                        }
                    }

                    // Dispositivos fijos al lado de los sliders; si hay
                    // muchos, la sección crece y el panel se desplaza.
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.alignment: Qt.AlignTop
                        spacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignTop
                            spacing: 6

                            Text {
                                text: "Salida"
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: sinkList.implicitHeight + 16
                                Layout.minimumHeight: sinkList.implicitHeight + 16

                                StyledSurface {
                                    anchors.fill: parent
                                    radius: Theme.radius + 4
                                    variant: "chip"
                                    showBorder: false
                                }

                                AudioDeviceMenu {
                                    id: sinkList
                                    x: 8
                                    y: 8
                                    width: parent.width - 16
                                    devices: root.sortedNodes(
                                        root.audioNodes(true),
                                        Pipewire.defaultAudioSink)
                                    defaultName: root.sink ? root.sink.name : ""
                                    checkSource: root.checkIcon
                                    onSelected: (node) =>
                                        Pipewire.preferredDefaultAudioSink = node
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignTop
                            spacing: 6

                            Text {
                                text: "Entrada"
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: sourceList.implicitHeight + 16
                                Layout.minimumHeight: sourceList.implicitHeight + 16

                                StyledSurface {
                                    anchors.fill: parent
                                    radius: Theme.radius + 4
                                    variant: "chip"
                                    showBorder: false
                                }

                                AudioDeviceMenu {
                                    id: sourceList
                                    x: 8
                                    y: 8
                                    width: parent.width - 16
                                    devices: root.sortedNodes(
                                        root.audioNodes(false),
                                        Pipewire.defaultAudioSource)
                                    defaultName: root.source ? root.source.name : ""
                                    checkSource: root.checkIcon
                                    onSelected: (node) =>
                                        Pipewire.preferredDefaultAudioSource = node
                                }
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: appsSection
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            implicitHeight: appsColumn.implicitHeight + 24

            StyledSurface {
                anchors.fill: parent
                radius: Theme.radius + 4
                variant: "chip"
                showBorder: false
            }

            // Column (no ColumnLayout): su alto implícito es la suma real de
            // cabecera + Flow, y el Flow mide childrenRect.height. Antes la
            // sección se calculaba con ColumnLayout + Layout.preferredHeight
            // del Flow y podía quedarse corta: las tarjetas de aplicaciones
            // (su relleno de volumen) se salían del recuadro.
            Column {
                id: appsColumn
                x: 12
                y: 12
                width: parent.width - 24
                height: implicitHeight
                spacing: 10

                Text {
                    width: parent.width
                    text: "Aplicaciones"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                Text {
                    width: parent.width
                    visible: root.appStreams.length === 0
                    text: "Ninguna aplicación está reproduciendo audio"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }

                Flow {
                    id: appsFlow
                    width: parent.width
                    height: childrenRect.height
                    spacing: root.cardSpacing
                    visible: root.appStreams.length > 0

                    Repeater {
                        model: root.appStreams

                        delegate: VolumeCard {
                            required property var modelData

                            label: root.appName(modelData)
                            appIconSource: root.appIcon(modelData)
                            value: modelData.audio ? modelData.audio.volume : 0
                            muted: modelData.audio ? modelData.audio.muted : false
                            onMoved: (value) => {
                                if (modelData.audio)
                                    modelData.audio.volume = value;
                            }
                            onIconActivated: {
                                if (modelData.audio)
                                    modelData.audio.muted = !modelData.audio.muted;
                            }
                        }
                    }
                }
            }
        }
    }
}
