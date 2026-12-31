import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"
import "../icons/BarIcons.js" as BarIcons

// Historial de notificaciones del menú secundario, de la más nueva a la más
// vieja. El modelo lo mantiene la shell (ListModel notificationHistory).
Item {
    id: root

    readonly property bool touchUi: HandheldMode.enabled
    readonly property int rowHeight: root.touchUi ? 72 : 60

    property var model: null
    // Estado global de la shell para el botón "No molestar".
    property var quickState: null

    // El panel de la categoría Calendario pone su propio título (el
    // conmutador Notificaciones/Eventos), así que aquí puede ocultarse.
    property bool showTitle: true

    // Volumen de avisos: oculto tras un botón de altavoz en el título; al
    // pulsarlo se despliega un deslizador compacto. La shell de la barra no
    // lo activa, solo la categoría Calendario.
    property bool showVolumeControl: false
    property real volume: 100
    property bool volumeOpen: false

    signal notificationActivated(string entry)
    signal volumeCommitted(real value)

    readonly property int count: model ? model.count : 0
    readonly property int maxCollapsed: 2
    readonly property bool hasMore: root.count > root.maxCollapsed
    readonly property int hiddenCount: Math.max(0, root.count - root.maxCollapsed)
    readonly property bool doNotDisturb: root.quickState
        ? root.quickState.doNotDisturb : false

    // Acciones de notificaciones vivas en NotificationServer: puede haber
    // varias activas a la vez y cualquiera se invoca por su entryId. Las
    // acciones guardadas de avisos ya cerrados se conservan en el modelo y
    // en notifications.json, pero NotificationAction.invoke() necesita el
    // objeto vivo; por eso los botones salen sólo para las que siguen vivas.
    // liveEntryId/liveActions (la última viva) se mantienen como contrato
    // heredado para la fila de acciones inferior.
    readonly property string liveEntryId: root.quickState
        ? String(root.quickState.liveEntryId || "") : ""
    readonly property var liveActions: root.quickState
        && root.quickState.liveActions ? root.quickState.liveActions : []
    readonly property int liveRevision: root.quickState
        ? Number(root.quickState.liveRevision || 0) : 0
    readonly property real inlineActionHeight: root.touchUi ? 36 : 26
    readonly property bool liveEntryVisible: {
        if (root.liveEntryId.length === 0 || !root.model)
            return false;
        for (let i = 0; i < root.model.count; ++i) {
            const entry = root.model.get(i);
            if (entry && String(entry.entryId || "") === root.liveEntryId)
                return true;
        }
        return false;
    }
    readonly property bool hasLiveActions: root.liveEntryVisible
        && root.liveActions.length > 0
    // Hueco extra de la lista plegada si alguna de las dos primeras
    // entradas vivas muestra sus propias acciones en línea.
    readonly property real collapsedInlineExtra: {
        const revision = root.liveRevision;
        if (revision < 0 || !root.model)
            return 0;
        let extra = 0;
        const limit = Math.min(root.model.count, root.maxCollapsed);
        for (let i = 0; i < limit; ++i) {
            const entry = root.model.get(i);
            const id = entry ? String(entry.entryId || "") : "";
            if (id.length > 0 && id !== root.liveEntryId
                    && root.liveActionsFor(id).length > 0)
                extra += root.inlineActionHeight;
        }
        return extra;
    }

    property bool expanded: false
    property bool confirmClear: false
    property int nowTick: 0
    readonly property string historyPath: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/kabuto/notifications.json";
    }

    Timer {
        interval: 3000
        running: root.confirmClear
        repeat: false
        onTriggered: root.confirmClear = false
    }

    Timer {
        // Mantiene vivas las marcas relativas («ahora», «5 min») mientras
        // el panel está abierto.
        interval: 60000
        repeat: true
        running: root.visible
        onTriggered: root.nowTick += 1
    }

    function liveActionsFor(entryId) {
        const revision = root.liveRevision;
        if (revision < 0)
            return [];
        const id = String(entryId || "");
        if (id.length === 0)
            return [];
        if (root.quickState
                && typeof root.quickState.liveActionsFor === "function") {
            const actions = root.quickState.liveActionsFor(id);
            return actions ? actions : [];
        }
        return id === root.liveEntryId ? root.liveActions : [];
    }

    function invokeLiveAction(entryId, identifier) {
        if (!root.quickState)
            return;
        let targetId = String(entryId || "");
        let actionId = identifier;
        // Compatibilidad: con un solo argumento se actúa sobre la viva
        // principal (liveEntryId), como antes.
        if (actionId === undefined) {
            actionId = entryId;
            targetId = root.liveEntryId;
        }
        if (typeof root.quickState.invokeNotificationAction === "function") {
            root.quickState.invokeNotificationAction(targetId, actionId);
            return;
        }
        if (typeof root.quickState.invokeLiveAction === "function")
            root.quickState.invokeLiveAction(actionId);
    }

    function clearHistoryFile() {
        // La shell vacía la cola de escrituras pendientes y espera al writer
        // antes de borrar, para que no reaparezca un aviso viejo.
        if (root.quickState
                && typeof root.quickState.clearHistory === "function") {
            root.quickState.clearHistory();
            return;
        }
        clearHistoryProc.command = [
            "kabuto-state", "clear-history",
            "--path", root.historyPath
        ];
        clearHistoryProc.running = true;
    }

    function relativeStamp(stamp) {
        // Referencia reactiva para que el binding se recalcule con nowTick.
        const tick = root.nowTick;
        if (tick < 0)
            return "";
        const diff = Math.max(0, Date.now() - Number(stamp || 0));
        const mins = Math.floor(diff / 60000);
        if (mins < 1)
            return "ahora";
        if (mins < 60)
            return mins + " min";
        const hours = Math.floor(mins / 60);
        if (hours < 24)
            return hours + " h";
        return Math.floor(hours / 24) + " d";
    }

    function toggleDoNotDisturb() {
        if (!root.quickState)
            return;
        root.quickState.doNotDisturb = !root.quickState.doNotDisturb;
    }

    Process {
        id: clearHistoryProc
    }

    StyledSurface {
        anchors.fill: parent
        radius: 16
        variant: "card"
        showBorder: false
    }

    Item {
        id: content
        anchors.fill: parent
        anchors.margins: 14

        Item {
            id: titleRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: root.touchUi ? 44 : 32

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                visible: root.showTitle
                text: "Notificaciones"
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 15 : 13
                font.weight: Font.DemiBold
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                StyledSurface {
                    id: volumeButton
                    visible: root.showVolumeControl
                    width: root.touchUi ? 44 : 32
                    height: root.touchUi ? 44 : 32
                    radius: root.touchUi ? 22 : 16
                    variant: root.volumeOpen ? "primary" : "focus"
                    showBorder: false
                    // Objetivo táctil de 32 px (44 en modo touch) y visible
                    // en reposo para que el volumen se descubra sin hover.
                    opacity: root.volumeOpen || volumeHover.hovered
                        || root.touchUi ? 1 : 0.65

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durFast
                            easing.type: Easing.OutQuart
                        }
                    }

                    LineIcon {
                        id: volumeLineIcon
                        anchors.centerIn: parent
                        name: BarIcons.volumeLineName(root.volume <= 0,
                            root.volume / 100, false)
                        size: root.touchUi ? 18 : 15
                        color: root.volumeOpen
                            ? Theme.surfaceItemColor("primary")
                            : Theme.iconTintMuted
                    }

                    IconImage {
                        anchors.centerIn: parent
                        visible: !volumeLineIcon.available
                        implicitSize: root.touchUi ? 18 : 15
                        source: IconResolver.firstOf(
                            root.volume <= 0 ? ["audio-volume-muted"]
                            : root.volume < 40 ? ["audio-volume-low"]
                            : root.volume < 75 ? ["audio-volume-medium"]
                            : ["audio-volume-high"])
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: root.volumeOpen
                                ? Theme.surfaceItemColor("primary")
                                : Theme.iconTintMuted
                        }
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: volumeHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: "Volumen de notificaciones"
                        description: root.volumeOpen
                            ? "Ocultar el volumen" : "Mostrar el volumen"
                        checkable: true
                        checked: root.volumeOpen
                        focusRadius: parent.radius
                        onClicked: root.volumeOpen = !root.volumeOpen
                    }
                }

                StyledSurface {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.count > 0
                    width: root.touchUi ? 28 : 22
                    height: root.touchUi ? 28 : 22
                    radius: width / 2
                    variant: "chip"
                    showBorder: false

                    Text {
                        anchors.centerIn: parent
                        text: root.count
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 11 : 10
                        font.weight: Font.DemiBold
                    }
                }
            }
        }

        Item {
            id: volumeRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: titleRow.bottom
            enabled: root.volumeOpen
            visible: root.volumeOpen || opacity > 0
            height: root.volumeOpen ? (root.touchUi ? 40 : 28) : 0
            opacity: root.volumeOpen ? 1 : 0
            clip: true

            Behavior on height {
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.OutQuart
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: 140
                    easing.type: Easing.OutQuart
                }
            }

            SettingSlider {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: root.touchUi ? 5 : 4
                compact: true
                label: "Volumen"
                from: 0
                to: 100
                step: 5
                suffix: " %"
                value: root.volume
                onCommitted: (value) => root.volumeCommitted(Math.round(value))
            }
        }

        Item {
            id: actionRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.touchUi ? 44 : 34

            Row {
                anchors.fill: parent
                spacing: 8

                StyledSurface {
                    id: dndButton
                    width: (parent.width - parent.spacing) / 2
                    height: parent.height
                    radius: root.touchUi ? 14 : 12
                    variant: root.doNotDisturb
                        ? "primary"
                        : (dndHover.hovered ? "focus" : "chip")
                    showBorder: false

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        LineIcon {
                            id: dndLineIcon
                            anchors.verticalCenter: parent.verticalCenter
                            name: "dnd"
                            size: root.touchUi ? 18 : 14
                            color: root.doNotDisturb
                                ? Theme.surfaceItemColor("primary")
                                : Theme.iconTint
                        }

                        IconImage {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !dndLineIcon.available
                            implicitSize: root.touchUi ? 18 : 14
                            source: IconResolver.firstOf([
                                "notification-disabled", "do-not-disturb"
                            ])
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: root.doNotDisturb
                                    ? Theme.surfaceItemColor("primary")
                                    : Theme.iconTint
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "No molestar"
                            color: root.doNotDisturb
                                ? Theme.surfaceItemColor("primary")
                                : Theme.text
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchUi ? 12 : 10
                            font.weight: Font.DemiBold
                        }
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: dndHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: "No molestar"
                        description: "Silencia las notificaciones nuevas"
                        checkable: true
                        checked: root.doNotDisturb
                        focusRadius: parent.radius
                        onClicked: root.toggleDoNotDisturb()
                    }
                }

                StyledSurface {
                    id: clearButton
                    width: (parent.width - parent.spacing) / 2
                    height: parent.height
                    radius: root.touchUi ? 14 : 12
                    variant: clearHover.hovered ? "focus" : "chip"
                    showBorder: false
                    enabled: root.count > 0
                    opacity: root.count > 0 ? 1 : 0.45

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durFast
                            easing.type: Easing.OutQuart
                        }
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        LineIcon {
                            id: clearLineIcon
                            anchors.verticalCenter: parent.verticalCenter
                            name: "trash"
                            size: root.touchUi ? 18 : 14
                            color: root.confirmClear
                                ? Theme.m3Error
                                : (clearHover.hovered
                                    ? Theme.iconTintHover : Theme.iconTint)
                        }

                        IconImage {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !clearLineIcon.available
                            implicitSize: root.touchUi ? 18 : 14
                            source: IconResolver.firstOf([
                                "edit-clear", "user-trash", "edit-delete"
                            ])
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: root.confirmClear
                                    ? Theme.m3Error
                                    : (clearHover.hovered
                                        ? Theme.iconTintHover : Theme.iconTint)
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.confirmClear ? "¿Limpiar?" : "Limpiar"
                            color: root.confirmClear ? Theme.m3Error : Theme.text
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchUi ? 12 : 10
                            font.weight: Font.DemiBold
                        }
                    }

                    HoverHandler {
                        id: clearHover
                        enabled: (root.count > 0) && !HandheldMode.enabled
                        cursorShape: Qt.PointingHandCursor
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: root.confirmClear
                            ? "Confirmar limpiar historial"
                            : "Limpiar historial"
                        description: "Borra las notificaciones del historial"
                        enabled: root.count > 0
                        focusRadius: parent.radius
                        onClicked: {
                            if (!root.confirmClear) {
                                root.confirmClear = true;
                                return;
                            }
                            root.confirmClear = false;
                            if (root.model)
                                root.model.clear();
                            root.expanded = false;
                            root.clearHistoryFile();
                        }
                    }
                }
            }
        }

        Item {
            id: liveActionRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: actionRow.top
            anchors.bottomMargin: 8
            visible: root.hasLiveActions
            height: root.hasLiveActions ? (root.touchUi ? 44 : 28) : 0

            Row {
                anchors.fill: parent
                spacing: 6

                Repeater {
                    model: root.liveActions

                    delegate: StyledSurface {
                        id: liveActionButton
                        required property var modelData
                        readonly property string actionId: String(
                            modelData.identifier || modelData.text || "")
                        readonly property string actionLabel: String(
                            modelData.text || modelData.identifier || "Acción")
                        width: (liveActionRow.width
                                - (root.liveActions.length - 1) * 6)
                            / Math.max(1, root.liveActions.length)
                        height: root.touchUi ? 44 : 28
                        radius: root.touchUi ? 14 : 12
                        variant: liveActionHover.hovered ? "focus" : "chip"
                        showBorder: false

                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 12
                            horizontalAlignment: Text.AlignHCenter
                            text: liveActionButton.actionLabel
                            color: Theme.text
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchUi ? 12 : 10
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            id: liveActionHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        ActionButton {
                            anchors.fill: parent
                            label: liveActionButton.actionLabel
                            description: "Acción de la notificación"
                            focusRadius: parent.radius
                            onClicked: root.invokeLiveAction(
                                root.liveEntryId,
                                liveActionButton.actionId)
                        }
                    }
                }
            }
        }

        StyledSurface {
            id: expandRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: liveActionRow.visible
                ? liveActionRow.top : actionRow.top
            anchors.bottomMargin: 8
            visible: root.hasMore
            height: root.hasMore ? (root.touchUi ? 44 : 28) : 0
            radius: root.touchUi ? 14 : 12
            variant: expandHover.hovered ? "focus" : "chip"
            showBorder: false

            Text {
                anchors.centerIn: parent
                text: root.expanded
                    ? "Ver menos"
                    : "Ver " + root.hiddenCount + " más"
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 12 : 10
                font.weight: Font.DemiBold
            }

            HoverHandler {
                enabled: !HandheldMode.enabled
                id: expandHover
                cursorShape: Qt.PointingHandCursor
            }

            ActionButton {
                anchors.fill: parent
                label: root.expanded
                    ? "Ver menos" : "Ver " + root.hiddenCount + " más"
                description: "Mostrar u ocultar el resto de notificaciones"
                checkable: true
                checked: root.expanded
                focusRadius: parent.radius
                onClicked: root.expanded = !root.expanded
            }
        }

        Item {
            id: listArea
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: volumeRow.bottom
            anchors.topMargin: 8
            anchors.bottom: root.hasMore
                ? expandRow.top
                : (liveActionRow.visible ? liveActionRow.top : actionRow.top)
            anchors.bottomMargin: 8

            ListView {
                id: list
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: root.expanded || !root.hasMore
                    ? listArea.height
                    : Math.min(listArea.height,
                        root.maxCollapsed * root.rowHeight
                            + (root.maxCollapsed - 1) * 8
                            + root.collapsedInlineExtra)
                model: root.model
                clip: true
                spacing: 8
                boundsBehavior: Flickable.StopAtBounds
                interactive: root.expanded || !root.hasMore

                delegate: Item {
                    id: entryItem

                    readonly property string entryIdText:
                        (typeof entryId === "undefined" || !entryId)
                            ? "" : String(entryId)
                    readonly property var entryLiveActions:
                        root.liveActionsFor(entryItem.entryIdText)
                    readonly property bool hasInlineActions:
                        entryItem.entryLiveActions.length > 0
                        && entryItem.entryIdText !== root.liveEntryId
                    readonly property real inlineHeight:
                        entryItem.hasInlineActions
                            ? root.inlineActionHeight : 0
                    readonly property string desktopEntryId:
                        (typeof desktopEntry === "undefined" || !desktopEntry)
                            ? "" : String(desktopEntry)
                    readonly property string imageName:
                        (typeof image === "undefined" || !image)
                            ? "" : String(image)
                    readonly property bool critical:
                        typeof urgency !== "undefined"
                        && String(urgency) === "critical"
                    readonly property string iconSource: {
                        const fromApp = IconResolver.resolved(appIcon);
                        if (fromApp.length > 0)
                            return fromApp;
                        return IconResolver.resolved(imageName);
                    }

                    width: list.width
                    height: root.rowHeight + entryItem.inlineHeight

                    StyledSurface {
                        anchors.fill: parent
                        radius: 12
                        variant: entryHover.hovered
                                && entryItem.desktopEntryId.length > 0
                            ? "focus" : "chip"
                        showBorder: false
                    }

                    Rectangle {
                        id: appIconTile
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -entryItem.inlineHeight / 2
                        width: 38
                        height: 38
                        radius: 10
                        color: Qt.alpha(Theme.m3Primary, 0.24)

                        Image {
                            id: appIconImage
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            source: entryItem.iconSource
                            sourceSize.width: Math.ceil(
                                20 * ShellLayout.shellScale)
                            sourceSize.height: Math.ceil(
                                20 * ShellLayout.shellScale)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            visible: source !== "" && status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !appIconImage.visible
                            text: (appName.length > 0 ? appName
                                : (summary.length > 0 ? summary : "?"))
                                .charAt(0).toUpperCase()
                            color: Theme.m3Primary
                            font.family: Theme.fontUI
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                        }
                    }

                    Column {
                        anchors.left: appIconTile.right
                        anchors.leftMargin: 9
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -entryItem.inlineHeight / 2
                        spacing: root.touchUi ? 2 : 1

                        Item {
                            width: parent.width
                            height: root.touchUi ? 15 : 13

                            Text {
                                anchors.left: parent.left
                                anchors.right: stampText.left
                                anchors.rightMargin: 6
                                text: appName.length > 0 ? appName : "Sistema"
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchUi ? 11 : 10
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }

                            Text {
                                id: stampText
                                anchors.right: parent.right
                                text: root.relativeStamp(stamp)
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchUi ? 11 : 10
                            }
                        }

                        Text {
                            width: parent.width
                            text: summary.length > 0
                                ? summary
                                : (body.length > 0 ? body : "Notificación")
                            color: entryItem.critical ? Theme.m3Error : Theme.text
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchUi ? 13 : 11
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Text {
                            width: parent.width
                            visible: summary.length > 0 && body.length > 0
                            text: body
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchUi ? 11 : 10
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: entryHover
                        cursorShape: entryItem.desktopEntryId.length > 0
                            ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: "Abrir notificación de "
                            + (appName.length > 0 ? appName : "Sistema")
                        description: summary.length > 0
                            ? summary : (body.length > 0 ? body : "Notificación")
                        enabled: entryItem.desktopEntryId.length > 0
                        focusRadius: 12
                        onClicked: root.notificationActivated(entryItem.desktopEntryId)
                    }

                    // Acciones de esta notificación viva concreta: cada
                    // entrada usa su propio entryId. La última viva conserva
                    // además la fila inferior de acciones (liveActionRow).
                    Row {
                        id: entryActionRow
                        visible: entryItem.hasInlineActions
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.bottomMargin: root.touchUi ? 4 : 3
                        height: root.touchUi ? 32 : 23
                        spacing: 6

                        Repeater {
                            model: entryItem.entryLiveActions

                            delegate: StyledSurface {
                                id: entryActionButton
                                required property var modelData
                                readonly property string actionId: String(
                                    modelData.identifier
                                        || modelData.text || "")
                                readonly property string actionLabel: String(
                                    modelData.text || modelData.identifier
                                        || "Acción")
                                width: (entryActionRow.width
                                        - (entryItem.entryLiveActions.length
                                            - 1) * 6)
                                    / Math.max(1,
                                        entryItem.entryLiveActions.length)
                                height: entryActionRow.height
                                radius: root.touchUi ? 12 : 10
                                variant: entryActionHover.hovered
                                    ? "focus" : "chip"
                                showBorder: false

                                Text {
                                    anchors.centerIn: parent
                                    width: parent.width - 12
                                    horizontalAlignment: Text.AlignHCenter
                                    text: entryActionButton.actionLabel
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: root.touchUi ? 12 : 10
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                HoverHandler {
                                    enabled: !HandheldMode.enabled
                                    id: entryActionHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                ActionButton {
                                    anchors.fill: parent
                                    label: entryActionButton.actionLabel
                                    description: "Acción de la notificación"
                                    focusRadius: parent.radius
                                    onClicked: root.invokeLiveAction(
                                        entryItem.entryIdText,
                                        entryActionButton.actionId)
                                }
                            }
                        }
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                visible: root.count === 0
                spacing: 6

                LineIcon {
                    id: emptyLineIcon
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "notifications"
                    size: 24
                    color: Theme.iconTintMuted
                }

                IconImage {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !emptyLineIcon.available
                    implicitSize: 24
                    source: IconResolver.firstOf([
                        "notifications", "preferences-desktop-notification"
                    ])
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.iconTintMuted
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Sin notificaciones"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 13 : 11
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Todo al día"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 11 : 10
                }
            }
        }
    }
}
