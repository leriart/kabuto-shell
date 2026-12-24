import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../bar/BarConfig.js" as BarConfig
import "../icons"

// Panel «Barra y dock»: editor visual de los módulos de la barra (mostrar,
// ocultar y reordenar dentro de cada carril), tamaño del dock y orden de las
// apps ancladas. Todo persiste en ~/.config/caparazon/bar.json y dock.json y
// se aplica en caliente en todas las pantallas.
Flickable {
    id: root

    clip: true
    contentWidth: width
    contentHeight: body.implicitHeight
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    readonly property string dockPath: ThemeStyle.configDir + "/dock.json"
    property var pinnedApps: []
    property real dockScale: 1.0
    property bool dockLoaded: false

    readonly property var hiddenModules: {
        const layout = {
            left: BarLayout.leftModules,
            center: BarLayout.centerModules,
            right: BarLayout.rightModules,
            status: BarLayout.statusModules
        };
        return BarConfig.hidden(layout);
    }

    readonly property var dockSizeRows: [
        { value: 0.85, label: "Compacto" },
        { value: 1.0, label: "Normal" },
        { value: 1.15, label: "Grande" }
    ]

    readonly property var barWidthRows: [
        { value: 0.75, label: "75 %" },
        { value: 0.88, label: "88 %" },
        { value: 1.0, label: "100 %" }
    ]

    readonly property string dockPatchScript: [
        "import json, os, sys",
        "path, op, index, extra = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]",
        "os.makedirs(os.path.dirname(path), exist_ok=True)",
        "data = {}",
        "try:",
        "    with open(path, encoding='utf-8') as handle:",
        "        loaded = json.load(handle)",
        "    if isinstance(loaded, dict):",
        "        data = loaded",
        "except (OSError, ValueError):",
        "    data = {}",
        "if op == 'scale':",
        "    data['dockScale'] = float(extra)",
        "else:",
        "    pinned = data.get('pinned') if isinstance(data.get('pinned'), list) else []",
        "    at = int(index)",
        "    if 0 <= at < len(pinned):",
        "        if op == 'up' and at > 0:",
        "            pinned[at - 1], pinned[at] = pinned[at], pinned[at - 1]",
        "        elif op == 'down' and at < len(pinned) - 1:",
        "            pinned[at], pinned[at + 1] = pinned[at + 1], pinned[at]",
        "        elif op == 'remove':",
        "            pinned.pop(at)",
        "    data['pinned'] = pinned",
        "tmp = path + '.tmp'",
        "with open(tmp, 'w', encoding='utf-8') as handle:",
        "    json.dump(data, handle)",
        "os.replace(tmp, path)"
    ].join("\n")

    function listFrom(value) {
        if (Array.isArray(value))
            return value.slice();
        if (!value || typeof value !== "object"
                || typeof value.length !== "number")
            return [];
        const out = [];
        for (let i = 0; i < value.length; ++i)
            out.push(value[i]);
        return out;
    }

    function normalizeDockScale(value) {
        const scale = Number(value);
        return isFinite(scale) && scale >= 0.75 && scale <= 1.25 ? scale : 1.0;
    }

    function setDockScale(value) {
        const wanted = root.normalizeDockScale(value);
        if (Math.abs(wanted - root.dockScale) < 0.001)
            return;
        root.dockScale = wanted;
        dockWriter.command = [
            "python3", "-c", root.dockPatchScript,
            root.dockPath, "scale", "0", String(wanted)
        ];
        dockWriter.running = true;
    }

    function movePinned(index, delta) {
        const list = root.pinnedApps || [];
        const destination = index + delta;
        if (index < 0 || destination < 0 || destination >= list.length)
            return;
        dockWriter.command = [
            "python3", "-c", root.dockPatchScript,
            root.dockPath, delta < 0 ? "up" : "down", String(index), ""
        ];
        dockWriter.running = true;
    }

    function removePinned(index) {
        if (index < 0 || index >= (root.pinnedApps || []).length)
            return;
        dockWriter.command = [
            "python3", "-c", root.dockPatchScript,
            root.dockPath, "remove", String(index), ""
        ];
        dockWriter.running = true;
    }

    function pinLabel(app) {
        if (!app)
            return "Aplicación";
        return String(app.name || app.key || app.entryId || "Aplicación");
    }

    onDockPathChanged: dockFile.reload()

    Column {
        id: body
        width: root.width
        spacing: 10

        Text {
            width: parent.width
            text: "Barra y dock"
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: 11
            elide: Text.ElideRight
        }

        ConfigCard {
            width: root.width
            height: implicitHeight
            title: "Módulos de la barra"
            subtitle: "Muestra, oculta y reordena cada módulo"
            iconKind: "layout"

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 10

                    BarModuleList {
                        lane: "left"
                        title: BarConfig.laneLabel("left")
                        moduleIds: BarLayout.leftModules
                        reorderable: true
                        onMoveRequested: (id, delta) =>
                            BarLayout.moveModule("left", id, delta)
                        onHideRequested: (id) => BarLayout.hideModule("left", id)
                    }

                    BarModuleList {
                        lane: "center"
                        title: BarConfig.laneLabel("center")
                        moduleIds: BarLayout.centerModules
                        onHideRequested: (id) => BarLayout.hideModule("center", id)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 10

                    BarModuleList {
                        lane: "status"
                        title: BarConfig.laneLabel("status")
                        moduleIds: BarLayout.statusModules
                        reorderable: true
                        onMoveRequested: (id, delta) =>
                            BarLayout.moveModule("status", id, delta)
                        onHideRequested: (id) => BarLayout.hideModule("status", id)
                    }

                    BarModuleList {
                        lane: "right"
                        title: BarConfig.laneLabel("right")
                        moduleIds: BarLayout.rightModules
                        onHideRequested: (id) => BarLayout.hideModule("right", id)
                    }

                    BarModuleList {
                        lane: "hidden"
                        title: "Ocultos"
                        moduleIds: root.hiddenModules
                        hiddenLane: true
                        onShowRequested: (id) => BarLayout.showModule(id)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Ancho de la barra"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }

                Repeater {
                    model: root.barWidthRows

                    delegate: Rectangle {
                        id: widthButton

                        required property var modelData

                        readonly property bool current:
                            Math.abs(ShellLayout.barWidth - widthButton.modelData.value) < 0.005

                        Layout.preferredWidth: widthLabel.implicitWidth + 16
                        Layout.preferredHeight: 30
                        radius: 9
                        color: widthButton.current
                            ? Theme.m3Primary
                            : (widthHover.hovered ? Theme.chipHover : Theme.chip)

                        Text {
                            id: widthLabel
                            anchors.centerIn: parent
                            text: widthButton.modelData.label
                            color: widthButton.current ? Theme.m3OnPrimary : Theme.text
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            font.weight: widthButton.current ? Font.DemiBold : Font.Normal
                        }

                        HoverHandler {
                            id: widthHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ShellLayout.barWidth = widthButton.modelData.value
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Los cambios se aplican al instante y se guardan en bar.json."
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                    elide: Text.ElideRight
                }

                Rectangle {
                    id: resetBarButton
                    Layout.preferredWidth: resetBarLabel.implicitWidth + 20
                    Layout.preferredHeight: 32
                    radius: 10
                    color: resetBarHover.hovered ? Theme.chipHover : Theme.chip

                    Text {
                        id: resetBarLabel
                        anchors.centerIn: parent
                        text: "Restablecer"
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }

                    HoverHandler {
                        id: resetBarHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: BarLayout.reset()
                    }
                }
            }
        }

        ConfigCard {
            width: root.width
            height: implicitHeight
            title: "Dock"
            subtitle: "Tamaño y orden de apps ancladas"
            iconKind: "layout"

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Tamaño"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: root.dockSizeRows

                        delegate: Rectangle {
                            id: sizeButton

                            required property var modelData

                            readonly property bool current:
                                Math.abs(root.dockScale - sizeButton.modelData.value) < 0.01

                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 10
                            color: sizeButton.current
                                ? Theme.m3Primary
                                : (sizeHover.hovered ? Theme.chipHover : Theme.chip)

                            Text {
                                anchors.centerIn: parent
                                text: sizeButton.modelData.label
                                color: sizeButton.current
                                    ? Theme.m3OnPrimary : Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: 10
                                font.weight: sizeButton.current
                                    ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }

                            HoverHandler {
                                id: sizeHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.setDockScale(sizeButton.modelData.value)
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "El dock reduce su escala automáticamente si hay muchas apps para no salirse del monitor."
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Theme.hairline
                }

                Text {
                    text: "Apps ancladas"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                }

                Repeater {
                    model: root.pinnedApps || []

                    delegate: Rectangle {
                        id: pinnedRow

                        required property var modelData
                        required property int index

                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: 12
                        color: Theme.chipHover

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 5
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                text: root.pinLabel(pinnedRow.modelData)
                                color: Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 30
                                radius: 9
                                color: pinUpHover.hovered && pinnedRow.index > 0
                                    ? Theme.m3Primary : Theme.chip
                                opacity: pinnedRow.index > 0 ? 1 : 0.35

                                Text {
                                    anchors.centerIn: parent
                                    text: "↑"
                                    color: pinUpHover.hovered && pinnedRow.index > 0
                                        ? Theme.m3OnPrimary : Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }

                                HoverHandler {
                                    id: pinUpHover
                                    enabled: pinnedRow.index > 0
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: pinnedRow.index > 0
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.movePinned(pinnedRow.index, -1)
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 30
                                radius: 9
                                color: pinDownHover.hovered
                                    && pinnedRow.index < root.pinnedApps.length - 1
                                    ? Theme.m3Primary : Theme.chip
                                opacity: pinnedRow.index < root.pinnedApps.length - 1
                                    ? 1 : 0.35

                                Text {
                                    anchors.centerIn: parent
                                    text: "↓"
                                    color: pinDownHover.hovered
                                        && pinnedRow.index < root.pinnedApps.length - 1
                                        ? Theme.m3OnPrimary : Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }

                                HoverHandler {
                                    id: pinDownHover
                                    enabled: pinnedRow.index < root.pinnedApps.length - 1
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: pinnedRow.index < root.pinnedApps.length - 1
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.movePinned(pinnedRow.index, 1)
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 58
                                Layout.preferredHeight: 30
                                radius: 9
                                color: pinRemoveHover.hovered
                                    ? Theme.m3ErrorContainer : Theme.chip

                                Text {
                                    anchors.centerIn: parent
                                    text: "Quitar"
                                    color: Theme.m3OnErrorContainer
                                    font.family: Theme.fontUI
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }

                                HoverHandler {
                                    id: pinRemoveHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.removePinned(pinnedRow.index)
                                }
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    visible: !root.pinnedApps || root.pinnedApps.length === 0
                    text: root.dockLoaded
                        ? "No hay apps ancladas en dock.json. Ancla apps con clic derecho o pulsación larga en el dock."
                        : "Cargando apps ancladas…"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }
            }
        }

        Item {
            width: parent.width
            height: 8
        }
    }

    FileView {
        id: dockFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.dockPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: dockAdapter
            property var pinned: []
            property real dockScale: 1.0
        }
    }

    Connections {
        target: dockFile

        function onLoaded() {
            root.pinnedApps = root.listFrom(dockAdapter.pinned);
            root.dockScale = root.normalizeDockScale(dockAdapter.dockScale);
            root.dockLoaded = true;
        }
    }

    Process {
        id: dockWriter
        onExited: dockFile.reload()
    }
}
