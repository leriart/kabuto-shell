import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../icons"
import "../../theme"
import "../../components"
import "RecordCoordinator.js" as RecordCoordinator

// Reloj: hora grande + fecha. Sin fondo propio (lo pone el chip del padre).
// Rueda del ratón: alterna a modo captura (cámara para captura de pantalla y
// videocámara para grabación) con la misma cápsula de la bandeja. Se cierra
// solo a los 10 s sin actividad y muestra un globo al pasar el ratón.
Item {
    id: root

    property bool compact: false
    // Vertical: hora, minutos y AM/PM se apilan en tres líneas dentro del
    // ancho de la barra.
    property bool vertical: false
    // Posición de la barra para orientar el globo de ayuda.
    property bool tipAbove: false
    property bool barAtLeft: false
    property var barScreen: null
    // Barra dueña: si el módulo se destruye con el menú de captura abierto
    // (cambio de orientación/forma o recarga del Loader), se limpia su popup
    // local para que la barra no quede bloqueada revelada.
    property var localPopupHost: null
    // Modo captura: muestra los iconos de captura y grabación en lugar del reloj.
    property bool captureMode: false
    // Estado de la grabación en curso.
    property bool recording: false
    property bool recordingPaused: false
    property int elapsedSeconds: 0
    // Opciones de captura.
    property string screenshotMode: "full"
    property int screenshotDelay: 0
    property bool optionsOpen: false
    // Mantiene montada la tarjeta de opciones mientras se desvanece al cerrar.
    property bool optionsClosing: false
    property var recordCommand: ["kabuto-wm", "record", "start"]
    // Generación de comandos de grabación: una consulta de estado lanzada
    // antes de un start/stop/pause llega tarde y no debe aplicarse.
    property int recordStatusGeneration: 0
    property int recordStatusRequest: 0
    property bool recordStateFileLoaded: false
    // Ruta del estado de grabación que publica kabuto-wm; se vigila con
    // FileView para no lanzar un proceso cada dos segundos en reposo.
    readonly property string cacheHome: {
        const xdg = Quickshell.env("XDG_CACHE_HOME");
        return (xdg && xdg.length > 0) ? xdg : Quickshell.env("HOME") + "/.cache";
    }
    readonly property string recordStatePath: root.cacheHome + "/kabuto/record.json"

    // Aviso efímero (sustituye al reloj unos segundos).
    property string toastText: ""
    property string toastPath: ""
    property string toastIcon: ""
    property bool toastError: false
    // Cuenta atrás de captura con retardo.
    property int countdown: 0
    property string pendingScreenshotMode: "full"

    // Globo de ayuda
    property Item tipTarget: null
    property string tipText: ""
    property bool tipVisible: false
    // Mantiene montado el BarPopup mientras se desvanece al cerrar.
    property bool tipClosing: false
    // Token y objetivo pendientes para cancelar el Qt.callLater de showTip
    // cuando el puntero sale antes de tiempo o cambia el botón.
    property int tipToken: 0
    property Item pendingTipTarget: null
    property bool tipHovered: false

    signal activated()

    readonly property bool showingToast: root.toastText !== ""

    readonly property var screenshotModes: [
        { key: "full", label: "Pantalla" },
        { key: "window", label: "Ventana" },
        { key: "region", label: "Región" }
    ]

    readonly property var screenshotDelays: [
        { key: 0, label: "Nada" },
        { key: 3, label: "3 s" },
        { key: 5, label: "5 s" }
    ]

    readonly property string screenshotModeLabel:
        root.screenshotMode === "window" ? "ventana activa"
        : (root.screenshotMode === "region" ? "región" : "pantalla completa")

    implicitWidth: root.vertical ? Theme.barHeight
        : (root.showingToast ? toastPill.implicitWidth
            : (root.captureMode ? capturePill.implicitWidth : row.implicitWidth))
    implicitHeight: root.vertical
        ? (root.showingToast ? toastPill.implicitHeight
            : (root.captureMode ? capturePill.implicitHeight : column.implicitHeight))
        : Theme.barHeight

    readonly property var clockLocale: Qt.locale("es_MX")
    readonly property bool use24h: ShellLayout.clock24h

    // Qt sólo interpreta "h" como hora de 12 h cuando va junto a "AP"; a
    // solas devuelve 24 h. Calculamos la hora 12 h a mano.
    readonly property int hour12: {
        const h = clock.date.getHours() % 12;
        return h === 0 ? 12 : h;
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // ── Formato y avisos ─────────────────────────────────────────────────

    function formatElapsed(seconds) {
        const s = Math.max(0, Math.floor(seconds));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0");
    }

    function showToast(text, path, icon, isError, sticky) {
        root.toastText = text;
        root.toastPath = path || "";
        root.toastIcon = icon || "";
        root.toastError = isError === true;
        if (sticky === true)
            toastTimer.stop();
        else
            toastTimer.restart();
    }

    function dismissToast() {
        toastTimer.stop();
        root.toastText = "";
        root.toastPath = "";
        root.toastIcon = "";
        root.toastError = false;
    }

    // ── Captura de pantalla ─────────────────────────────────────────────

    function openOptions() {
        root.optionsClosing = false;
        optionsCloseTimer.stop();
        root.optionsOpen = true;
    }

    function closeOptions() {
        if (!root.optionsOpen)
            return;
        // Primero `optionsClosing`: el Loader mantiene la tarjeta mapeada
        // mientras dura el fundido de salida.
        root.optionsClosing = true;
        optionsCloseTimer.restart();
        root.optionsOpen = false;
    }

    function toggleCaptureMode() {
        root.captureMode = !root.captureMode;
        if (root.captureMode)
            autoExit.restart();
        else
            root.closeOptions();
    }

    function takeScreenshot() {
        const mode = root.screenshotMode;
        root.optionsOpen = false;
        root.captureMode = false;
        root.pendingScreenshotMode = mode;
        if (root.screenshotDelay > 0) {
            root.countdown = root.screenshotDelay;
            root.showToast("Captura en " + root.countdown + "…", "", "camera", false);
            countdownTimer.restart();
        } else {
            root.triggerScreenshot(mode);
        }
    }

    function triggerScreenshot(mode) {
        // Los menús viven en WlrLayer.Top: se cierran antes de abrir
        // Spectacle para que su interfaz de captura no quede detrás.
        Quickshell.execDetached(["kabuto-shell-ipc", "overlays", "close"]);
        screenshotProcess.command = ["kabuto-wm", "screenshot", mode];
        screenshotLaunchTimer.restart();
    }

    // ── Grabación ────────────────────────────────────────────────────────

    function refreshRecordStatus() {
        // Un solo Clock (el propietario del coordinador) consulta el CLI:
        // el resto recibe el estado por difusión sin lanzar procesos propios.
        // No lanzar una lectura que devolvería el estado anterior mientras
        // un start/stop/pause sigue en marcha.
        if (!recordStatus.running && !recordProcess.running
                && RecordCoordinator.canRequestStatus(root)) {
            const request = RecordCoordinator.beginStatus(root);
            if (request < 0)
                return;
            root.recordStatusRequest = request;
            root.recordStatusGeneration = request;
            recordStatus.running = true;
        }
    }

    function applyRecordPayload(payload) {
        if (!payload || typeof payload !== "object")
            return;
        if (payload.recording === false) {
            root.recording = false;
            root.recordingPaused = false;
            root.elapsedSeconds = 0;
            return;
        }
        if (payload.recording === true) {
            const wasRecording = root.recording;
            root.recording = true;
            root.recordingPaused = payload.paused === true;
            if (typeof payload.elapsed === "number") {
                root.elapsedSeconds = Math.max(0, Math.floor(payload.elapsed));
            } else if (!wasRecording && typeof payload.started === "number") {
                root.elapsedSeconds = Math.max(
                    0, Math.floor(Date.now() / 1000 - payload.started));
            }
            if (root.tipTarget === recordButton) {
                root.tipText = root.recording
                    ? "Detener grabación" : "Iniciar grabación";
            } else if (root.tipTarget === pauseButton) {
                root.tipText = root.recordingPaused
                    ? "Reanudar grabación" : "Pausar grabación";
            }
        }
    }

    // Interacción base. Va declarada antes que los iconos para quedar por
    // debajo de ellos: los clics de los iconos tienen prioridad.
    // Las herramientas de captura se abren con clic derecho en escritorio o
    // con pulsación larga en modo touch (además de la rueda del ratón).
    MouseArea {
        id: clockInput
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: !HandheldMode.enabled
        cursorShape: Qt.PointingHandCursor
        property bool longPressHandled: false

        onPressed: clockInput.longPressHandled = false
        onPositionChanged: {
            if (root.captureMode)
                autoExit.restart();
        }
        onPressAndHold: {
            if (!HandheldMode.enabled)
                return;
            clockInput.longPressHandled = true;
            root.toggleCaptureMode();
        }
        onWheel: (wheel) => {
            root.toggleCaptureMode();
            wheel.accepted = true;
        }
        onClicked: (mouse) => {
            if (clockInput.longPressHandled) {
                clockInput.longPressHandled = false;
                return;
            }
            if (mouse.button === Qt.RightButton) {
                root.toggleCaptureMode();
                return;
            }
            if (root.captureMode) {
                // Clic izquierdo en el fondo del modo captura: volver al reloj.
                root.captureMode = false;
            } else if (root.showingToast) {
                root.dismissToast();
            } else {
                root.activated();
            }
        }
    }

    // Salida automática tras 10 s sin actividad en el modo captura.
    Timer {
        id: autoExit
        interval: 10000
        repeat: false
        running: root.captureMode
        onTriggered: root.captureMode = false
    }

    // ── Aviso efímero ────────────────────────────────────────────────────

    Timer {
        id: toastTimer
        interval: 4000
        repeat: false
        onTriggered: root.dismissToast()
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            root.countdown -= 1;
            if (root.countdown > 0) {
                root.showToast(
                    "Captura en " + root.countdown + "…", "", "camera", false);
            } else {
                countdownTimer.stop();
                root.triggerScreenshot(root.pendingScreenshotMode);
            }
        }
    }

    // ── Modo reloj (captureMode: false) ──────────────────────────────────

    Row {
        id: row
        visible: !root.vertical && opacity > 0
        opacity: (root.captureMode || root.showingToast) ? 0 : 1
        anchors.centerIn: parent
        spacing: 9

        Behavior on opacity {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutQuart }
        }

        // Punto rojo discreto mientras se graba (aunque el menú esté cerrado).
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.recording
            width: 7
            height: 7
            radius: 3.5
            color: Theme.m3Error

            SequentialAnimation on opacity {
                running: root.recording && !root.vertical
                    && !root.captureMode && !root.showingToast
                loops: Animation.Infinite
                NumberAnimation {
                    to: 0.35; duration: 550; easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    to: 1.0; duration: 550; easing.type: Easing.InOutSine
                }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: 15
            font.weight: Font.DemiBold
            text: root.use24h
                ? root.clockLocale.toString(clock.date, "HH:mm")
                : root.clockLocale.toString(clock.date, "h:mm AP")
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.compact
            width: 1
            height: 14
            color: Theme.hairline
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.compact
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: 12
            text: root.clockLocale.toString(clock.date, "ddd d MMM")
        }
    }

    // Vertical: hora, minutos y AM/PM apilados en ese orden (sin AM/PM en 24 h).
    Column {
        id: column
        visible: root.vertical && opacity > 0
        opacity: (root.captureMode || root.showingToast) ? 0 : 1
        anchors.centerIn: parent
        spacing: 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutQuart }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.recording
            width: 6
            height: 6
            radius: 3
            color: Theme.m3Error

            SequentialAnimation on opacity {
                running: root.recording && root.vertical
                    && !root.captureMode && !root.showingToast
                loops: Animation.Infinite
                NumberAnimation {
                    to: 0.35; duration: 550; easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    to: 1.0; duration: 550; easing.type: Easing.InOutSine
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: 13
            font.weight: Font.DemiBold
            // Dos dígitos siempre: la columna no cambia de ancho al pasar
            // de las 9 a las 10 y la hora se lee alineada.
            text: root.use24h
                ? root.clockLocale.toString(clock.date, "HH")
                : String(root.hour12).padStart(2, "0")
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: 13
            font.weight: Font.DemiBold
            text: root.clockLocale.toString(clock.date, "mm")
        }

        Text {
            visible: !root.use24h
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: 10
            font.weight: Font.Medium
            text: root.clockLocale.toString(clock.date, "AP")
        }
    }

    // ── Modo captura (captureMode: true) ─────────────────────────────────
    // Cápsula igual a la de la bandeja: pastilla con el acento translúcido
    // de fondo, sin borde.

    StyledSurface {
        id: capturePill
        anchors.centerIn: parent
        opacity: root.captureMode ? 1 : 0
        visible: opacity > 0

        implicitWidth: root.vertical ? 34 : captureContent.width + 12
        implicitHeight: root.vertical ? captureContent.height + 12 : 32
        width: implicitWidth
        height: implicitHeight
        radius: Math.min(width, height) / 2
        variant: "focus"
        showBorder: false

        Behavior on opacity {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutQuart }
        }

        Item {
            id: captureContent

            anchors.centerIn: parent
            width: root.vertical
                ? Math.max(captureGrid.implicitWidth,
                    recordTimer.visible ? recordTimer.width : 0)
                : captureGrid.implicitWidth
                    + (recordTimer.visible ? 8 + recordTimer.width : 0)
            height: root.vertical
                ? captureGrid.implicitHeight
                    + (recordTimer.visible ? 4 + recordTimer.implicitHeight : 0)
                : Math.max(captureGrid.implicitHeight,
                    recordTimer.visible ? recordTimer.implicitHeight : 0)

            Grid {
                id: captureGrid
                x: root.vertical
                    ? Math.round((captureContent.width - implicitWidth) / 2) : 0
                y: root.vertical
                    ? 0
                    : Math.round((captureContent.height - implicitHeight) / 2)
                columns: root.vertical ? 1 : (root.recording ? 4 : 3)
                spacing: root.vertical ? 4 : 6

                // Icono de captura de pantalla (cámara)
                Rectangle {
                    id: captureButton
                    width: 28
                    height: 28
                    radius: 8
                    color: "transparent"

                    LineIcon {
                        id: captureLineIcon
                        anchors.centerIn: parent
                        name: "screenshot"
                        size: HandheldMode.enabled ? 24 : 16
                        color: captureMA.containsMouse
                            ? Theme.iconTint : Theme.iconTintMuted
                        scale: captureMA.containsMouse ? 1.08 : 1.0

                        Behavior on scale {
                            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
                        }
                    }

                    // Respaldo del tema si falta el SVG lineal.
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: HandheldMode.enabled ? 24 : 16
                        source: IconResolver.firstOf(["camera-photo", "camera"])
                        visible: !captureLineIcon.available
                        scale: captureMA.containsMouse ? 1.08 : 1.0
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: captureMA.containsMouse
                                ? Theme.iconTint : Theme.iconTintMuted
                        }

                        Behavior on scale {
                            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
                        }
                    }

                    MouseArea {
                        id: captureMA
                        anchors.fill: parent
                        enabled: root.captureMode
                        hoverEnabled: !HandheldMode.enabled
                        cursorShape: Qt.PointingHandCursor
                        onEntered: {
                            root.showTip(captureButton,
                                "Captura: " + root.screenshotModeLabel);
                            autoExit.restart();
                        }
                        onExited: root.hideTip(captureButton)
                        onPositionChanged: {
                            if (root.captureMode)
                                autoExit.restart();
                        }
                        onClicked: {
                            root.takeScreenshot();
                            autoExit.restart();
                        }
                    }
                }

                // Icono de grabación (videocámara)
                Rectangle {
                    id: recordButton
                    width: 28
                    height: 28
                    radius: 8
                    color: "transparent"

                    LineIcon {
                        id: recordLineIcon
                        anchors.centerIn: parent
                        name: root.recording ? "stop" : "record"
                        size: HandheldMode.enabled ? 24 : 16
                        color: root.recording
                            ? Theme.m3Error
                            : (recordMA.containsMouse
                                ? Theme.iconTint : Theme.iconTintMuted)
                        scale: recordMA.containsMouse ? 1.08 : 1.0

                        Behavior on scale {
                            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
                        }
                    }

                    // Respaldo del tema si falta el SVG lineal.
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: HandheldMode.enabled ? 24 : 16
                        source: root.recording
                            ? IconResolver.firstOf(["media-playback-stop", "media-record"])
                            : IconResolver.firstOf(["camera-video", "media-record", "record"])
                        visible: !recordLineIcon.available
                        scale: recordMA.containsMouse ? 1.08 : 1.0
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: root.recording
                                ? Theme.m3Error
                                : (recordMA.containsMouse
                                    ? Theme.iconTint : Theme.iconTintMuted)
                        }

                        Behavior on scale {
                            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
                        }
                    }

                    // Punto rojo parpadeante cuando está grabando. La cápsula
                    // de captura no pinta con opacity 0: sin este gate la
                    // animación infinita corre aunque el punto no se vea.
                    Rectangle {
                        visible: root.recording && !root.recordingPaused
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 3
                        anchors.topMargin: 3
                        width: 7
                        height: 7
                        radius: 3.5
                        color: Theme.m3Error

                        SequentialAnimation on opacity {
                            running: root.recording && !root.recordingPaused
                                && root.captureMode && root.visible
                            loops: Animation.Infinite
                            NumberAnimation {
                                to: 0.35; duration: 550; easing.type: Easing.InOutSine
                            }
                            NumberAnimation {
                                to: 1.0; duration: 550; easing.type: Easing.InOutSine
                            }
                        }
                    }

                    MouseArea {
                        id: recordMA
                        anchors.fill: parent
                        enabled: root.captureMode
                        hoverEnabled: !HandheldMode.enabled
                        cursorShape: Qt.PointingHandCursor
                        onEntered: {
                            root.showTip(recordButton, root.recording
                                ? "Detener grabación" : "Iniciar grabación");
                            autoExit.restart();
                        }
                        onExited: root.hideTip(recordButton)
                        onPositionChanged: {
                            if (root.captureMode)
                                autoExit.restart();
                        }
                        onClicked: {
                            root.closeOptions();
                            root.recordCommand = [
                                "kabuto-wm", "record",
                                root.recording ? "stop" : "start"
                            ];
                            root.recordStatusGeneration += 1;
                            RecordCoordinator.beginCommand(root);
                            recordProcess.running = true;
                            autoExit.restart();
                        }
                    }
                }

                // Icono de pausa / reanudar (solo mientras se graba)
                Rectangle {
                    id: pauseButton
                    visible: root.recording
                    width: 28
                    height: 28
                    radius: 8
                    color: "transparent"

                    LineIcon {
                        id: pauseLineIcon
                        anchors.centerIn: parent
                        name: root.recordingPaused ? "play" : "pause"
                        size: HandheldMode.enabled ? 24 : 16
                        color: pauseMA.containsMouse
                            ? Theme.iconTint : Theme.iconTintMuted
                        scale: pauseMA.containsMouse ? 1.08 : 1.0

                        Behavior on scale {
                            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
                        }
                    }

                    // Respaldo del tema si falta el SVG lineal.
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: HandheldMode.enabled ? 24 : 16
                        source: root.recordingPaused
                            ? IconResolver.firstOf(["media-playback-start"])
                            : IconResolver.firstOf(["media-playback-pause", "media-playback-paused"])
                        visible: !pauseLineIcon.available
                        scale: pauseMA.containsMouse ? 1.08 : 1.0
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: pauseMA.containsMouse
                                ? Theme.iconTint : Theme.iconTintMuted
                        }

                        Behavior on scale {
                            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
                        }
                    }

                    MouseArea {
                        id: pauseMA
                        anchors.fill: parent
                        enabled: root.captureMode && root.recording
                        hoverEnabled: !HandheldMode.enabled
                        cursorShape: Qt.PointingHandCursor
                        onEntered: {
                            root.showTip(pauseButton, root.recordingPaused
                                ? "Reanudar grabación" : "Pausar grabación");
                            autoExit.restart();
                        }
                        onExited: root.hideTip(pauseButton)
                        onPositionChanged: {
                            if (root.captureMode)
                                autoExit.restart();
                        }
                        onClicked: {
                            root.closeOptions();
                            root.recordCommand = [
                                "kabuto-wm", "record",
                                root.recordingPaused ? "resume" : "pause"
                            ];
                            root.recordStatusGeneration += 1;
                            RecordCoordinator.beginCommand(root);
                            recordProcess.running = true;
                            autoExit.restart();
                        }
                    }
                }

                // Icono de opciones de captura (modo y retardo)
                Rectangle {
                    id: optionsButton
                    width: 28
                    height: 28
                    radius: 8
                    color: "transparent"

                    LineIcon {
                        id: optionsLineIcon
                        anchors.centerIn: parent
                        name: "settings"
                        size: HandheldMode.enabled ? 24 : 16
                        color: root.optionsOpen
                            ? Theme.m3Primary
                            : (optionsMA.containsMouse
                                ? Theme.iconTint : Theme.iconTintMuted)
                        scale: optionsMA.containsMouse ? 1.08 : 1.0

                        Behavior on scale {
                            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
                        }
                    }

                    // Respaldo del tema si falta el SVG lineal.
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: HandheldMode.enabled ? 24 : 16
                        source: IconResolver.firstOf([
                            "preferences-system", "preferences-system-symbolic",
                            "emblem-system"])
                        visible: !optionsLineIcon.available
                        scale: optionsMA.containsMouse ? 1.08 : 1.0
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: root.optionsOpen
                                ? Theme.m3Primary
                                : (optionsMA.containsMouse
                                    ? Theme.iconTint : Theme.iconTintMuted)
                        }

                        Behavior on scale {
                            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
                        }
                    }

                    MouseArea {
                        id: optionsMA
                        anchors.fill: parent
                        enabled: root.captureMode
                        hoverEnabled: !HandheldMode.enabled
                        cursorShape: Qt.PointingHandCursor
                        onEntered: {
                            root.showTip(optionsButton, "Opciones de captura");
                            autoExit.restart();
                        }
                        onExited: root.hideTip(optionsButton)
                        onPositionChanged: {
                            if (root.captureMode)
                                autoExit.restart();
                        }
                        onClicked: {
                            if (root.optionsOpen)
                                root.closeOptions();
                            else
                                root.openOptions();
                            tipDelay.stop();
                            root.pendingTipTarget = null;
                            root.tipHovered = false;
                            root.tipToken += 1;
                            root.tipVisible = false;
                            autoExit.restart();
                        }
                    }
                }
            }

            // Cronómetro de grabación (mm:ss) o aviso de pausa. En vertical
            // la cápsula mide 34 px: se muestra sólo mm:ss en fuente
            // compacta y con elide para no invadir ni recortar; el estado de
            // pausa sigue visible en el icono play y el color atenuado.
            Text {
                id: recordTimer
                visible: root.recording
                x: root.vertical
                    ? Math.round((captureContent.width - width) / 2)
                    : captureGrid.x + captureGrid.implicitWidth + 8
                y: root.vertical
                    ? captureGrid.y + captureGrid.implicitHeight + 4
                    : Math.round((captureContent.height - implicitHeight) / 2)
                width: root.vertical ? 28 : implicitWidth
                text: root.recordingPaused
                    ? (root.vertical
                        ? root.formatElapsed(root.elapsedSeconds)
                        : "PAUSA " + root.formatElapsed(root.elapsedSeconds))
                    : root.formatElapsed(root.elapsedSeconds)
                color: root.recordingPaused ? Theme.textDim : Theme.text
                font.family: Theme.fontUI
                font.pixelSize: root.vertical ? 9 : 11
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
                maximumLineCount: 1
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    // ── Aviso efímero con acción ─────────────────────────────────────────

    StyledSurface {
        id: toastPill
        anchors.centerIn: parent
        opacity: root.showingToast ? 1 : 0
        visible: opacity > 0

        implicitWidth: root.vertical
            ? 26
            : Math.min(300, toastRow.implicitWidth + 16)
        implicitHeight: root.vertical ? 26 : 28
        width: implicitWidth
        height: implicitHeight
        radius: 9
        variant: "chip"
        showBorder: false

        Behavior on opacity {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutQuart }
        }

        Row {
            id: toastRow
            anchors.centerIn: parent
            spacing: 7

            IconImage {
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 15
                source: {
                    if (root.toastIcon === "camera")
                        return IconResolver.firstOf(["camera-photo", "camera"]);
                    if (root.toastIcon === "video")
                        return IconResolver.firstOf(["camera-video", "media-record", "record"]);
                    if (root.toastIcon === "error")
                        return IconResolver.firstOf(["dialog-error", "dialog-warning"]);
                    return "";
                }
                visible: source !== ""
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: root.toastError
                        ? Theme.m3Error : Theme.iconTint
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.vertical
                text: root.toastText
                color: root.toastError ? Theme.m3Error : Theme.text
                font.family: Theme.fontUI
                font.pixelSize: 11
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                maximumLineCount: 1
                width: Math.min(260, implicitWidth)
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.showingToast
            cursorShape: root.toastPath !== ""
                ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
                if (root.toastPath !== "") {
                    openProcess.command = ["kabuto-wm", "open", root.toastPath];
                    openProcess.running = true;
                }
                root.dismissToast();
            }
        }
    }

    // ── Menú de opciones de captura (modo y retardo) ─────────────────────

    Timer {
        id: optionsCloseTimer
        interval: Theme.dur + 20
        onTriggered: root.optionsClosing = false
    }

    Loader {
        active: (root.optionsOpen || root.optionsClosing) && root.captureMode
        sourceComponent: PanelWindow {
            id: optionsPopup
            visible: true
            screen: root.barScreen
            anchors {
                top: true
                left: true
                right: true
                bottom: true
            }
            exclusiveZone: -2
            focusable: false
            color: "transparent"
            // Top: sólo barra/dock/notch y el teclado quedan reservados a Overlay.
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            // "utility": fuera de Overview y sin el muelle de slidingnotifications.
            WlrLayershell.namespace: "utility"

            readonly property int bodyWidth: 236
            readonly property int edgeGap: 6
            readonly property int screenMargin: 12
            readonly property real screenW: screen ? screen.width : 1920
            readonly property real screenH: screen ? screen.height : 1080
            readonly property int barWindowThickness:
                Theme.barHeight + Theme.shadowPad
            property real anchorX: 0
            property real anchorY: 0
            property real anchorW: 1
            property real anchorH: 1
            // La tarjeta de opciones aparece y se despide con fundido en su
            // posición; `armed` retrasa un turno el primer fundido de entrada.
            property bool armed: false
            readonly property bool revealed: root.optionsOpen
                && optionsPopup.armed && root.captureMode

            function refreshAnchor() {
                if (!optionsButton)
                    return;
                const point = optionsButton.mapToItem(null, 0, 0);
                let originX = 0;
                let originY = 0;
                if (root.vertical) {
                    originX = root.barAtLeft
                        ? 0 : screenW - barWindowThickness;
                } else if (root.tipAbove) {
                    originY = screenH - barWindowThickness;
                }
                anchorX = point.x + originX;
                anchorY = point.y + originY;
                anchorW = optionsButton.width;
                anchorH = optionsButton.height;
            }

            Timer {
                interval: 120
                repeat: true
                running: root.optionsOpen || root.optionsClosing
                onTriggered: optionsPopup.refreshAnchor()
            }

            Component.onCompleted: {
                refreshAnchor();
                Qt.callLater(function() {
                    optionsPopup.armed = true;
                });
            }

            readonly property real itemCenterX: anchorX + anchorW / 2
            readonly property real itemCenterY: anchorY + anchorH / 2
            readonly property real barInnerX: root.vertical
                ? (root.barAtLeft
                    ? itemCenterX + Theme.barHeight / 2
                    : itemCenterX - Theme.barHeight / 2)
                : itemCenterX
            readonly property real barInnerY: root.vertical
                ? itemCenterY
                : (root.tipAbove
                    ? itemCenterY - Theme.barHeight / 2
                    : itemCenterY + Theme.barHeight / 2)
            readonly property real bodyHeight: optionsColumn.implicitHeight + 24
            readonly property real availableHeight: {
                if (root.vertical)
                    return Math.max(1, screenH - screenMargin * 2);
                if (root.tipAbove)
                    return Math.max(1, barInnerY - edgeGap - screenMargin);
                return Math.max(1,
                    screenH - barInnerY - edgeGap - screenMargin);
            }
            readonly property real usedHeight: Math.max(1,
                Math.min(bodyHeight, availableHeight))
            readonly property real cardX: {
                if (root.vertical) {
                    const x = root.barAtLeft
                        ? barInnerX + edgeGap
                        : barInnerX - edgeGap - bodyWidth;
                    return Math.max(screenMargin,
                        Math.min(x, screenW - bodyWidth - screenMargin));
                }
                const centered = itemCenterX - bodyWidth / 2;
                return Math.max(screenMargin,
                    Math.min(centered, screenW - bodyWidth - screenMargin));
            }
            readonly property real cardY: {
                if (root.vertical) {
                    const centered = itemCenterY - usedHeight / 2;
                    return Math.max(screenMargin,
                        Math.min(centered, screenH - usedHeight - screenMargin));
                }
                if (root.tipAbove)
                    return Math.max(screenMargin,
                        barInnerY - edgeGap - usedHeight);
                return barInnerY + edgeGap;
            }

            // Modal: captura clics fuera de la tarjeta para cerrar el menú,
            // sin tapar la franja de la barra.
            mask: Region {
                x: 0
                y: 0
                width: optionsPopup.screenW
                height: optionsPopup.screenH

                Region {
                    x: root.vertical && !root.barAtLeft
                        ? optionsPopup.screenW - Theme.barHeight : 0
                    y: !root.vertical && root.tipAbove
                        ? optionsPopup.screenH - Theme.barHeight : 0
                    width: root.vertical
                        ? Theme.barHeight : optionsPopup.screenW
                    height: root.vertical
                        ? optionsPopup.screenH : Theme.barHeight
                    intersection: Intersection.Subtract
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: root.optionsOpen
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onPressed: root.closeOptions()
            }

            Item {
                id: optionsBody
                x: optionsPopup.cardX
                y: optionsPopup.cardY
                width: optionsPopup.bodyWidth
                height: optionsPopup.usedHeight
                opacity: optionsPopup.revealed ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.dur
                        easing.type: Easing.OutQuart
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    onPressed: function(mouse) { mouse.accepted = true }
                }

                MultiEffect {
                    source: optionsBubble
                    anchors.fill: optionsBubble
                    blurMax: 24
                    shadowEnabled: true
                    shadowColor: Theme.shadowColor
                    shadowOpacity: 0.20
                    shadowBlur: 0.32
                    shadowHorizontalOffset: root.vertical
                        ? (root.barAtLeft ? 3 : -3)
                        : 0
                    shadowVerticalOffset: root.vertical
                        ? 0 : (root.tipAbove ? -3 : 3)
                }

                Rectangle {
                    id: optionsBubble
                    anchors.fill: parent
                    radius: 16
                    color: Theme.surface
                }

                Column {
                    id: optionsColumn
                    x: 12
                    y: 12
                    width: parent.width - 24
                    spacing: 8

                    Text {
                        text: "Modo de captura"
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 11
                    }

                    Row {
                        id: modeRow
                        width: parent.width
                        spacing: 4

                        Repeater {
                            model: root.screenshotModes

                            delegate: StyledSurface {
                                id: modeSegment
                                required property var modelData
                                readonly property bool current:
                                    modelData.key === root.screenshotMode

                                width: (modeRow.width - 8) / 3
                                height: HandheldMode.enabled ? 40 : 30
                                radius: 10
                                showBorder: false
                                variant: modeSegment.current
                                    ? (modeHover.hovered
                                        ? "primaryFocus" : "primary")
                                    : (modeHover.hovered ? "focus" : "chip")

                                Text {
                                    anchors.centerIn: parent
                                    text: modeSegment.modelData.label
                                    color: modeSegment.current
                                        ? Theme.surfaceItemColor("primary")
                                        : Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }

                                HoverHandler {
                                    enabled: !HandheldMode.enabled
                                    id: modeHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.screenshotMode =
                                            modeSegment.modelData.key;
                                        autoExit.restart();
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        text: "Retardo"
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 11
                    }

                    Row {
                        id: delayRow
                        width: parent.width
                        spacing: 4

                        Repeater {
                            model: root.screenshotDelays

                            delegate: StyledSurface {
                                id: delaySegment
                                required property var modelData
                                readonly property bool current:
                                    modelData.key === root.screenshotDelay

                                width: (delayRow.width - 8) / 3
                                height: HandheldMode.enabled ? 40 : 30
                                radius: 10
                                showBorder: false
                                variant: delaySegment.current
                                    ? (delayHover.hovered
                                        ? "primaryFocus" : "primary")
                                    : (delayHover.hovered ? "focus" : "chip")

                                Text {
                                    anchors.centerIn: parent
                                    text: delaySegment.modelData.label
                                    color: delaySegment.current
                                        ? Theme.surfaceItemColor("primary")
                                        : Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }

                                HoverHandler {
                                    enabled: !HandheldMode.enabled
                                    id: delayHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.screenshotDelay =
                                            Number(delaySegment.modelData.key);
                                        autoExit.restart();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Globo de ayuda ───────────────────────────────────────────────────

    // Retardo generoso: el globo es una ayudita para quien no conoce los
    // botones; a quien ya los conoce no debe molestarle al pasar el ratón.
    Timer {
        id: tipDelay
        interval: 1200
        repeat: false
        onTriggered: {
            if (!root.captureMode || !root.tipHovered
                    || root.tipTarget === null || root.tipText === ""
                    || root.tipTarget.visible === false)
                return;
            root.tipVisible = true;
        }
    }

    Timer {
        id: tipCloseTimer
        interval: Theme.dur + 20
        onTriggered: {
            root.tipClosing = false;
            if (!root.tipVisible)
                root.tipTarget = null;
        }
    }

    onTipVisibleChanged: {
        if (root.tipVisible) {
            tipCloseTimer.stop();
            root.tipClosing = false;
        } else if (root.tipTarget !== null && root.tipText !== "") {
            root.tipClosing = true;
            tipCloseTimer.restart();
        } else {
            tipCloseTimer.stop();
            root.tipClosing = false;
        }
    }

    function showTip(target, text) {
        tipDelay.stop();
        const token = root.tipToken + 1;
        root.tipToken = token;
        root.tipHovered = true;
        const switching = root.tipTarget !== null
            && root.tipTarget !== target;
        root.tipVisible = false;
        tipCloseTimer.stop();
        root.tipClosing = false;
        if (switching) {
            // Otro botón: retirar el globo anterior sin morphing y abrir el
            // nuevo tras el retardo normal.
            root.tipTarget = null;
            root.tipText = "";
            root.tipClosing = false;
            root.pendingTipTarget = target;
            tipCloseTimer.stop();
            Qt.callLater(function() {
                if (token !== root.tipToken || !root.tipHovered
                        || !root.captureMode
                        || root.pendingTipTarget !== target
                        || root.tipTarget !== null)
                    return;
                root.pendingTipTarget = null;
                root.tipTarget = target;
                root.tipText = text;
                tipDelay.restart();
            });
            return;
        }
        root.pendingTipTarget = null;
        root.tipTarget = target;
        root.tipText = text;
        tipDelay.restart();
    }

    function hideTip(target) {
        if (root.pendingTipTarget === target) {
            root.tipToken += 1;
            root.pendingTipTarget = null;
            root.tipHovered = false;
            tipDelay.stop();
        }
        if (root.tipTarget === target) {
            root.tipToken += 1;
            root.tipHovered = false;
            tipDelay.stop();
            if (root.tipVisible) {
                root.tipVisible = false;
            } else {
                tipCloseTimer.stop();
                root.tipClosing = false;
                root.tipTarget = null;
            }
        }
    }

    TextMetrics {
        id: tipMetrics
        font.family: Theme.fontUI
        font.pixelSize: 13
        font.weight: Font.Medium
        text: root.tipText
    }

    readonly property int tooltipWidth: Math.max(96,
        Math.ceil(tipMetrics.width) + 28)

    // El globo sólo se monta mientras está visible o se despide: antes la
    // ventana PanelWindow se creaba desde el arranque aunque estuviera oculta.
    Loader {
        active: (root.tipVisible || root.tipClosing)
            && root.tipText !== "" && root.tipTarget !== null
        sourceComponent: BarPopup {
            opened: root.tipVisible
            anchorItem: root.tipTarget
            barScreen: root.barScreen
            menusAbove: root.tipAbove
            vertical: root.vertical
            barAtLeft: root.barAtLeft
            cardWidth: root.tooltipWidth
            cardHeight: 36

            contentComponent: Component {
                Item {
                    id: body
                    anchors.fill: parent

                    MultiEffect {
                        source: bubble
                        anchors.fill: bubble
                        blurMax: 24
                        shadowEnabled: true
                        shadowColor: Theme.shadowColor
                        shadowOpacity: 0.20
                        shadowBlur: 0.32
                        shadowHorizontalOffset: root.vertical
                            ? (root.barAtLeft ? 3 : -3)
                            : 0
                        shadowVerticalOffset: root.vertical
                            ? 0 : (root.tipAbove ? -3 : 3)
                    }

                    Rectangle {
                        id: bubble
                        anchors.fill: parent
                        radius: 16
                        color: Theme.surface
                    }

                    Text {
                        id: tipText
                        anchors.centerIn: parent
                        text: root.tipText
                        color: Theme.m3OnSurface
                        font.family: Theme.fontUI
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        wrapMode: Text.NoWrap
                        elide: Text.ElideNone
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }

    // ── Procesos ─────────────────────────────────────────────────────────

    Timer {
        id: screenshotLaunchTimer
        interval: 250
        repeat: false
        onTriggered: screenshotProcess.running = true
    }

    Process {
        id: screenshotProcess
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "").trim();
                if (raw.length === 0)
                    return;
                try {
                    const payload = JSON.parse(raw);
                    const path = String(payload.path || "");
                    root.showToast("Captura guardada", path, "camera", false);
                } catch (e) {
                    root.showToast(
                        "No se pudo guardar la captura", "", "error", true);
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0)
                    root.showToast("No se pudo capturar", "", "error", true);
            }
        }
    }

    Process {
        id: openProcess
    }

    Process {
        id: recordProcess
        command: root.recordCommand
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "").trim();
                if (raw.length === 0)
                    return;
                try {
                    const payload = JSON.parse(raw);
                    root.applyRecordPayload(payload);
                    RecordCoordinator.completeCommand(root, payload);
                    if (payload.recording === false) {
                        const path = String(payload.path || "");
                        if (path.length > 0)
                            root.showToast("Grabación guardada", path, "video", false);
                        root.captureMode = false;
                    }
                } catch (e) {
                    // Respuesta inesperada: se ignora.
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0)
                    root.showToast(
                        "No se pudo cambiar la grabación", "", "error", true);
            }
        }
        onExited: RecordCoordinator.endCommand(root)
    }

    // Vigila record.json: cuando aparece, cambia o desaparece, se consulta el
    // estado real una vez. Sin grabación ni modo captura no hay sondeo.
    FileView {
        id: recordStateFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.recordStatePath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.recordStateFileLoaded = true;
            root.refreshRecordStatus();
        }
        // Si record.json no existe no hay grabación: se aplica el estado
        // vacío sin lanzar un proceso por cada barra en el arranque.
        onLoadFailed: root.applyRecordPayload({ recording: false })
    }

    // `kabuto-wm record status` ya devuelve {"recording": false} cuando no
    // hay record.json (recordStatusLocked en record.go): argv directo, sin
    // envolver en `sh -c` ni comprobar la existencia del archivo en QML.
    Process {
        id: recordStatus
        command: ["kabuto-wm", "record", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                // Si entretanto se lanzó start/stop/pause, mandará su
                // respuesta y no esta lectura antigua.
                if (recordProcess.running
                        || root.recordStatusRequest
                            !== root.recordStatusGeneration) {
                    RecordCoordinator.releaseStatus(
                        root, root.recordStatusRequest);
                    return;
                }
                const raw = String(text || "").trim();
                if (raw.length === 0) {
                    RecordCoordinator.releaseStatus(
                        root, root.recordStatusRequest);
                    return;
                }
                let payload;
                try {
                    payload = JSON.parse(raw);
                } catch (e) {
                    payload = { recording: false };
                }
                if (RecordCoordinator.completeStatus(
                        root, root.recordStatusRequest, payload))
                    root.applyRecordPayload(payload);
            }
        }
        onExited: RecordCoordinator.releaseStatus(
            root, root.recordStatusRequest)
    }

    // Respaldo acotado del FileView: el parte de grabación se refresca sólo
    // mientras hay grabación en curso o el menú de captura está abierto.
    Timer {
        id: recordPoll
        interval: 2000
        repeat: true
        running: root.captureMode || root.recording
        triggeredOnStart: true
        onTriggered: root.refreshRecordStatus()
    }

    // Cronómetro local: avanza cada segundo entre consultas al CLI.
    Timer {
        interval: 1000
        repeat: true
        running: root.recording && !root.recordingPaused
        onTriggered: root.elapsedSeconds += 1
    }

    onCaptureModeChanged: {
        if (captureMode) {
            root.refreshRecordStatus();
            autoExit.restart();
        } else {
            root.optionsOpen = false;
            root.optionsClosing = false;
            optionsCloseTimer.stop();
            tipDelay.stop();
            root.tipVisible = false;
            root.tipClosing = false;
            tipCloseTimer.stop();
            root.tipTarget = null;
            root.pendingTipTarget = null;
            root.tipHovered = false;
            root.tipToken += 1;
        }
    }

    Component.onCompleted: {
        RecordCoordinator.register(root);
        // FileView lee de forma bloqueante al montarse y puede haber emitido
        // onLoaded antes de que el Clock se registre en el coordinador.
        if (root.recordStateFileLoaded)
            root.refreshRecordStatus();
    }

    Component.onDestruction: {
        RecordCoordinator.unregister(root);
        if (root.optionsOpen && root.localPopupHost)
            root.localPopupHost.noteLocalPopup("clock", false);
    }
}
