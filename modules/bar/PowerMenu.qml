import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../icons"
import "../icons/BarIcons.js" as BarIcons
import "../../theme"
import "../../components"

// Pantalla de sesión de Kabuto: tarjetas grandes escaneables sobre un velo
// desenfocado. Sello reducido a cabecera, cinco acciones en fila (rejilla
// 3+2 en pantallas estrechas) con atajo 1-5 visible. Bloquear/Suspender
// ejecutan al instante; Cerrar sesión/Reiniciar/Apagar exigen un segundo
// toque (armado destructivo en m3ErrorContainer durante 2,5 s) para que
// ningún apagado accidental ocurra con un solo clic. El teclado recorre la
// fila de verdad (←/→, Tab envuelto), 1-5 ejecuta/arma directo, Intro
// confirma y Esc desarma y luego cierra. La acción se lanza tras desmapear,
// como siempre, para no dejar foco exclusivo durante el apagado de KDE.
PanelWindow {
    id: root

    required property var menuState
    required property var menuScreen

    readonly property bool opened: menuState ? menuState.opened : false
    property bool armed: false
    readonly property bool active: armed && opened
        && menuState
        && menuState.activeScreen === root.menuScreen
    property bool closing: false
    readonly property int animDuration: 260
    readonly property int animOpen: 260
    readonly property int animClose: 170
    // Velo legible incluso sin blur del compositor (ext-background-effect
    // no es garantizable): 0,52 en reposo.
    readonly property real scrimOpacity: 0.52
    readonly property int farewellHold: 900
    property bool farewell: false
    property bool farewellVisible: false
    property string farewellMessage: ""
    property string pendingAction: ""
    property string pendingLaunch: ""
    property int typedChars: 0
    readonly property color scrimColor: Theme.lightSurface
        ? Theme.m3OnSurface
        : Theme.m3SurfaceContainerLowest
    readonly property color farewellInk: Theme.lightSurface
        ? Theme.m3SurfaceContainerLowest
        : Theme.m3OnSurface
    readonly property color secondaryInk: Theme.lightSurface
        ? Theme.m3SurfaceContainerHigh
        : Theme.m3OnSurfaceVariant
    readonly property string farewellFontFamily: "Noto Serif CJK JP"
    readonly property var farewellMessages: ({
        "lock": "あまり遅くならないで",
        "logout": "またね",
        "suspend": "おやすみ",
        "shutdown": "またあとでね",
        "reboot": "またすぐ会おう"
    })
    // Orden nuevo: reversibles a la izquierda, destructivas a la derecha.
    // El foco inicial (índice 0) siempre es Bloquear, la acción segura.
    readonly property var sessionActions: [
        { key: "lock", label: "Bloquear", destructive: false,
          hint: "Vuelve al instante con tu sesión intacta" },
        { key: "suspend", label: "Suspender", destructive: false,
          hint: "Duerme el equipo y despierta al momento" },
        { key: "logout", label: "Cerrar sesión", destructive: true,
          hint: "Se cerrarán tus aplicaciones abiertas" },
        { key: "reboot", label: "Reiniciar", destructive: true,
          hint: "Se cerrarán tus aplicaciones y se reiniciará" },
        { key: "shutdown", label: "Apagar", destructive: true,
          hint: "Se cerrarán tus aplicaciones y se apagará" }
    ]
    readonly property int armDurationMs: 2500
    property int actionIndex: 0
    // Acción destructiva armada esperando el segundo toque (clave o "").
    property string armedKey: ""
    readonly property bool compactLayout: root.width < 880 || root.height < 620
    readonly property int cardColumns: root.compactLayout ? 3 : 5
    readonly property real cardSize: HandheldMode.enabled ? 124
        : (root.compactLayout ? 124 : 148)
    readonly property real cardIconSize: HandheldMode.enabled ? 46
        : (root.compactLayout ? 46 : 56)
    // Mon grande y limpio (sin barras cardinales ni halo): el disco llena
    // todo el tamano nominal y preside la cabecera sin competir con las
    // tarjetas; en compacto se reduce para no comerse alto. Solo aplica a
    // esta pantalla: el sello de la barra conserva su tamano y aspecto.
    readonly property real sealSize: root.compactLayout ? 96 : 144
    property bool keyboardFocusShown: true

    readonly property var currentEntry: {
        const entry = root.sessionActions[root.actionIndex];
        return entry || null;
    }
    readonly property string currentActionLabel:
        currentEntry ? String(currentEntry.label || "") : ""
    readonly property bool currentDestructive:
        currentEntry ? currentEntry.destructive === true : false
    readonly property bool currentArmed:
        currentEntry ? (root.armedKey === String(currentEntry.key || "")) : false
    readonly property string headerDescription: {
        if (root.currentArmed && root.currentDestructive)
            return "Pulsa de nuevo para " + root.currentActionLabel.toLowerCase();
        if (root.currentEntry && root.currentEntry.hint)
            return String(root.currentEntry.hint);
        return "Elige una acción para continuar";
    }

    function isDestructive(key) {
        for (let i = 0; i < root.sessionActions.length; ++i) {
            const entry = root.sessionActions[i];
            if (entry && entry.key === key)
                return entry.destructive === true;
        }
        return false;
    }

    function disarm() {
        root.armedKey = "";
        armTimer.stop();
    }

    function moveAction(delta) {
        if (!root.active || root.farewell || root.sessionActions.length === 0)
            return;
        const count = root.sessionActions.length;
        root.actionIndex = (root.actionIndex + delta + count) % count;
        root.keyboardFocusShown = true;
        root.disarm();
    }

    function activateKey(key) {
        if (!root.active || root.farewell || !key)
            return;
        if (root.isDestructive(key) && root.armedKey !== key) {
            // Primer toque: arma (tarjeta a error, cuenta atrás visible).
            root.armedKey = key;
            armTimer.interval = root.armDurationMs;
            armTimer.restart();
            return;
        }
        root.disarm();
        root.beginAction(key);
    }

    function activateCurrentAction() {
        if (!root.active || root.farewell)
            return;
        const entry = root.sessionActions[root.actionIndex];
        if (entry)
            root.activateKey(String(entry.key || ""));
    }

    function activateByNumber(n) {
        if (!root.active || root.farewell || n < 1
                || n > root.sessionActions.length)
            return;
        const entry = root.sessionActions[n - 1];
        if (!entry)
            return;
        root.actionIndex = n - 1;
        root.keyboardFocusShown = true;
        root.activateKey(String(entry.key || ""));
    }

    function beginAction(key) {
        if (!active || farewell)
            return;
        const message = farewellMessages[key];
        if (!message)
            return;
        pendingAction = key;
        farewellMessage = message;
        farewell = true;
        farewellVisible = false;
        typedChars = 0;
        typingTimer.stop();
        farewellActionTimer.stop();
        farewellTextTimer.restart();
    }

    function cancelFarewell() {
        farewellTextTimer.stop();
        typingTimer.stop();
        farewellActionTimer.stop();
        farewell = false;
        farewellVisible = false;
        farewellMessage = "";
        pendingAction = "";
        typedChars = 0;
    }

    function executePending() {
        const key = pendingAction;
        pendingAction = "";
        if (key)
            runAction(key);
    }

    Timer {
        id: farewellTextTimer
        interval: root.animDuration
        onTriggered: {
            if (!root.farewell)
                return;
            root.farewellVisible = true;
            root.typedChars = 0;
            typingTimer.restart();
        }
    }

    Timer {
        id: typingTimer
        interval: 70
        repeat: true
        onTriggered: {
            if (root.typedChars < root.farewellMessage.length) {
                root.typedChars += 1;
                if (root.typedChars >= root.farewellMessage.length) {
                    stop();
                    farewellActionTimer.start();
                }
            } else {
                stop();
                farewellActionTimer.start();
            }
        }
    }

    Timer {
        id: farewellActionTimer
        interval: root.farewellHold
        onTriggered: root.executePending()
    }

    Timer {
        id: armTimer
        repeat: false
        onTriggered: root.disarm()
    }

    function enterOpened() {
        closing = false;
        closeTimer.stop();
        farewellTextTimer.stop();
        typingTimer.stop();
        farewellActionTimer.stop();
        farewell = false;
        farewellVisible = false;
        farewellMessage = "";
        pendingAction = "";
        pendingLaunch = "";
        typedChars = 0;
        actionIndex = 0;
        keyboardFocusShown = true;
        disarm();
        scrim.opacity = 0;
        Qt.callLater(function() {
            if (root.opened) {
                scrim.opacity = root.scrimOpacity;
                if (root.active && !root.farewell)
                    content.forceActiveFocus();
            }
        });
    }

    Component.onCompleted: {
        if (root.opened)
            root.enterOpened();
        else if (root.menuState && root.menuState.closing) {
            root.closing = true;
            closeTimer.restart();
        }
        Qt.callLater(function() { root.armed = true; });
    }

    onOpenedChanged: {
        if (opened) {
            enterOpened();
        } else {
            cancelFarewell();
            disarm();
            scrim.opacity = 0;
            closing = true;
            closeTimer.restart();
        }
    }

    onActiveChanged: {
        if (root.active && !root.farewell) {
            root.actionIndex = 0;
            root.keyboardFocusShown = true;
            root.disarm();
            Qt.callLater(function() {
                if (root.active && !root.farewell)
                    content.forceActiveFocus();
            });
        }
    }

    Timer {
        id: closeTimer
        interval: root.animClose + 20
        onTriggered: {
            const key = root.pendingLaunch;
            root.pendingLaunch = "";
            root.closing = false;
            if (root.menuState && typeof root.menuState.finishClose === "function")
                root.menuState.finishClose();
            if (key) {
                Qt.callLater(function() {
                    Quickshell.execDetached(["kabuto-wm", "session", key]);
                });
            }
        }
    }

    function runAction(key) {
        if (!farewellMessages[key])
            return;
        root.pendingLaunch = key;
        menuState.close();
    }

    visible: (opened || closing || (menuState && menuState.closing))
        && root.menuState
        && root.menuState.activeScreen === root.menuScreen
    anchors { top: true; left: true; right: true; bottom: true }
    exclusiveZone: -2
    aboveWindows: true
    focusable: active
    color: "transparent"
    BackgroundEffect.blurRegion: Region {
        x: 0
        y: 0
        width: root.width
        height: root.height
    }
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "utility"
    WlrLayershell.keyboardFocus: root.active
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    Shortcut {
        sequence: "Escape"
        enabled: root.active
        onActivated: {
            if (root.armedKey !== "") {
                root.disarm();
            } else {
                root.menuState.close();
            }
        }
    }

    Rectangle {
        id: scrim
        z: 0
        anchors.fill: parent
        color: root.scrimColor
        opacity: 0
        Behavior on opacity {
            NumberAnimation {
                duration: root.farewell
                    ? root.animDuration
                    : (root.opened ? root.animOpen : root.animClose)
                easing.type: Easing.OutQuart
            }
        }
    }

    MouseArea {
        z: 1
        anchors.fill: parent
        enabled: root.opened
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: root.menuState.close()
    }

    Item {
        id: content
        z: 2
        anchors.fill: parent
        visible: root.opened || root.closing
            || (root.menuState && root.menuState.closing)
        enabled: root.active && !root.farewell
        focus: true
        activeFocusOnTab: true
        opacity: root.farewell ? 0 : (root.active ? 1 : 0)

        Keys.onLeftPressed: function(event) {
            if (!root.active || root.farewell)
                return;
            root.moveAction(-1);
            event.accepted = true;
        }

        Keys.onRightPressed: function(event) {
            if (!root.active || root.farewell)
                return;
            root.moveAction(1);
            event.accepted = true;
        }

        Keys.onUpPressed: function(event) {
            if (!root.active || root.farewell)
                return;
            root.moveAction(-root.cardColumns);
            event.accepted = true;
        }

        Keys.onDownPressed: function(event) {
            if (!root.active || root.farewell)
                return;
            root.moveAction(root.cardColumns);
            event.accepted = true;
        }

        Keys.onTabPressed: function(event) {
            if (!root.active || root.farewell)
                return;
            root.moveAction((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
            event.accepted = true;
        }

        Keys.onBacktabPressed: function(event) {
            if (!root.active || root.farewell)
                return;
            root.moveAction(-1);
            event.accepted = true;
        }

        Keys.onPressed: function(event) {
            if (!root.active || root.farewell)
                return;
            const key = event.key;
            if (key >= Qt.Key_1 && key <= Qt.Key_5) {
                root.activateByNumber(key - Qt.Key_0);
                event.accepted = true;
            }
        }

        Keys.onReturnPressed: root.activateCurrentAction()
        Keys.onEnterPressed: root.activateCurrentAction()
        Keys.onSpacePressed: root.activateCurrentAction()
        Keys.onEscapePressed: function(event) {
            if (!root.active)
                return;
            if (root.armedKey !== "") {
                root.disarm();
            } else {
                root.menuState.close();
            }
            event.accepted = true;
        }

        Behavior on opacity {
            NumberAnimation {
                duration: root.farewell
                    ? root.animDuration
                    : (root.active ? root.animOpen : root.animClose)
                easing.type: Easing.OutQuart
            }
        }

        Column {
            id: sessionHeader
            anchors {
                top: parent.top
                horizontalCenter: parent.horizontalCenter
                topMargin: Math.round(root.height * 0.055)
            }
            width: Math.min(560, parent.width - 32)
            spacing: 6

            KabutoSeal {
                anchors.horizontalCenter: parent.horizontalCenter
                sealSize: root.sealSize
                discInsetRatio: 0
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: "Sesión"
                color: root.farewellInk
                font.family: Theme.fontUI
                font.pixelSize: HandheldMode.enabled ? 21 : 26
                font.weight: Font.DemiBold
                wrapMode: Text.NoWrap
                maximumLineCount: 1
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.headerDescription
                color: root.currentArmed && root.currentDestructive
                    ? Theme.m3Error : root.secondaryInk
                font.family: Theme.fontUI
                font.pixelSize: 14
                font.weight: Font.Medium
                wrapMode: Text.NoWrap
                maximumLineCount: 1

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.durFast
                        easing.type: Easing.OutQuart
                    }
                }
            }
        }

        Grid {
            id: actionsGrid
            anchors.centerIn: parent
            columns: root.cardColumns
            spacing: 16

            Repeater {
                model: root.sessionActions

                delegate: Item {
                    id: action

                    required property var modelData
                    required property int index

                    readonly property bool keyboardFocused: root.active
                        && !root.farewell && root.actionIndex === action.index
                    readonly property bool destructive:
                        action.modelData ? action.modelData.destructive === true : false
                    readonly property bool armedNow:
                        action.destructive && root.armedKey === String(action.modelData ? action.modelData.key : "")
                    readonly property bool emphasized: actionHover.hovered
                        || actionMouse.pressed || action.keyboardFocused
                    readonly property color cardFill:
                        action.armedNow ? Theme.m3ErrorContainer
                        : Theme.m3SurfaceContainerLow
                    readonly property color cardInk:
                        action.armedNow ? Theme.m3OnErrorContainer
                        : Theme.m3OnSurface
                    property color iconColor:
                        action.armedNow ? Theme.m3OnErrorContainer
                        : (action.emphasized ? Theme.m3Primary : Theme.iconTint)

                    Accessible.role: Accessible.Button
                    Accessible.name: action.modelData
                        ? String(action.modelData.label || action.modelData.key || "")
                        : ""
                    Accessible.focusable: true

                    width: root.cardSize
                    height: root.cardSize
                    opacity: root.active ? 1 : 0
                    transform: Translate {
                        y: root.active ? 0 : 6
                    }
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.dur
                            easing.type: Easing.OutQuart
                        }
                    }
                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.durFast
                            easing.type: Easing.OutQuart
                        }
                    }

                    // Tarjeta: superficie baja con borde; el hover/foco la
                    // tiñe con state layer primary (8/10 %), el armado la
                    // vuelve contenedor de error.
                    Rectangle {
                        anchors.fill: parent
                        radius: 24
                        color: action.cardFill
                        opacity: 0.92
                        border.width: 1
                        border.color: action.armedNow ? Theme.m3Error
                            : Theme.m3OutlineVariant

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.durFast
                                easing.type: Easing.OutQuart
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 24
                        color: Theme.m3Primary
                        opacity: action.armedNow ? 0
                            : actionMouse.pressed ? 0.10
                            : action.keyboardFocused ? 0.10
                            : actionHover.hovered ? 0.08 : 0
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.durFast
                                easing.type: Easing.OutQuart
                            }
                        }
                    }

                    // Anillo de foco de teclado: 2 px m3Primary, 4 px fuera.
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width + 8
                        height: parent.height + 8
                        z: 6
                        radius: 28
                        color: "transparent"
                        visible: action.keyboardFocused
                            && root.keyboardFocusShown
                        border.width: 2
                        border.color: Theme.m3Primary
                    }

                    // Chapa de atajo directo (1-5) en la esquina superior.
                    Rectangle {
                        anchors {
                            top: parent.top
                            right: parent.right
                            margins: 10
                        }
                        width: 18
                        height: 18
                        radius: 9
                        color: Theme.m3SurfaceContainerHighest
                        Text {
                            anchors.centerIn: parent
                            text: action.index + 1
                            color: Theme.m3OnSurface
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 16
                        spacing: 8

                        Item {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: root.cardIconSize
                            height: root.cardIconSize

                            LineIcon {
                                id: actionLineIcon
                                anchors.centerIn: parent
                                name: BarIcons.sessionLineName(modelData.key)
                                size: root.cardIconSize
                                color: action.iconColor
                            }

                            IconImage {
                                anchors.centerIn: parent
                                implicitSize: 64
                                source: actionLineIcon.available ? ""
                                    : IconResolver.firstOf(
                                        BarIcons.sessionNames(modelData.key))
                                visible: !actionLineIcon.available
                                layer.enabled: visible
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: action.iconColor
                                }
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            // Sin elide ni recorte: la etiqueta se lee entera
                            // siempre (densidad de tarjeta manda sobre elipsis).
                            text: action.modelData
                                ? String(action.modelData.label || "") : ""
                            color: action.cardInk
                            font.family: Theme.fontUI
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            wrapMode: Text.NoWrap
                            maximumLineCount: 1
                        }
                    }

                    // Cuenta atrás del armado: barra inferior que se vacía
                    // en 2,5 s; al expirar, desarma sola (armTimer).
                    Rectangle {
                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                            margins: 12
                        }
                        height: 3
                        radius: 2
                        color: Theme.m3Error
                        visible: action.armedNow
                        transformOrigin: Item.Left
                        scale: action.armedNow ? 1 : 0
                        Behavior on scale {
                            NumberAnimation {
                                duration: root.armDurationMs
                                easing.type: Easing.Linear
                            }
                        }
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: actionHover
                        cursorShape: Qt.PointingHandCursor
                        onHoveredChanged: {
                            if (hovered && root.active && !root.farewell) {
                                root.actionIndex = action.index;
                                root.keyboardFocusShown = false;
                            }
                        }
                    }

                    MouseArea {
                        id: actionMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.actionIndex = action.index;
                            root.keyboardFocusShown = false;
                            root.activateKey(String(action.modelData.key));
                        }
                    }
                }
            }
        }

        Column {
            id: sessionHint
            anchors {
                bottom: parent.bottom
                horizontalCenter: parent.horizontalCenter
                bottomMargin: Math.round(root.height * 0.055)
            }
            width: Math.min(560, parent.width - 32)
            spacing: 4
            visible: !HandheldMode.enabled

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.currentArmed && root.currentDestructive
                    ? "Pulsa de nuevo para confirmar · Esc para cancelar"
                    : "← → para elegir · 1–5 directo · Intro para confirmar · Esc para salir"
                color: root.secondaryInk
                font.family: Theme.fontUI
                font.pixelSize: 11
                font.weight: Font.Medium
                wrapMode: Text.NoWrap
                maximumLineCount: 1
            }
        }
    }

    // Fase de despedida: breve y no bloqueante para acciones seguras; el
    // fundido de salida precede a la ejecución real tras desmapear.
    Item {
        id: farewellLayer
        z: 3
        anchors.fill: parent
        visible: root.active && root.farewellVisible
        enabled: root.farewell
        opacity: root.farewellVisible ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: root.animDuration; easing.type: Easing.OutQuart }
        }

        TextMetrics {
            id: farewellMetrics
            font.family: root.farewellFontFamily
            font.pixelSize: 44
            text: root.farewellMessage
        }

        Column {
            id: farewellCore
            anchors.centerIn: parent
            width: Math.max(120, farewellMetrics.width)
            spacing: Math.round(root.height * 0.035)

            KabutoSeal {
                anchors.horizontalCenter: parent.horizontalCenter
                sealSize: 96
                caption: false
                discInsetRatio: 0
            }

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                height: Math.max(1, farewellMetrics.height)

                Text {
                    id: farewellText
                    anchors.fill: parent
                    text: root.farewellMessage.substring(0, root.typedChars)
                    color: root.farewellInk
                    font.family: root.farewellFontFamily
                    font.pixelSize: 44
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.NoWrap
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: Qt.alpha(root.farewellInk, 0.8)
                        shadowOpacity: 0.85
                        shadowBlur: 0.9
                        shadowHorizontalOffset: 0
                        shadowVerticalOffset: 0
                    }
                }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(260, Math.max(64,
                    Math.round(farewellMetrics.width * 0.5)))
                height: 1
                color: Theme.m3Primary
            }
        }
    }
}
