import Quickshell
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"
import "../icons"

// Cola de notificaciones activas. Vive al lado del reloj dentro del grupo
// centrado: cuando aparece, el reloj se desplaza hacia escritorios y el chip
// ocupa el espacio de la derecha, manteniendo el conjunto al centro.
// Muestra la primera notificación de la cola (FIFO) y avanza al expirar,
// cerrarse o pulsarse, con un contador discreto si hay varias activas.
Item {
    id: root

    property var server: null
    // Vertical: sólo el icono, con el ancho de la barra.
    property bool vertical: false
    // "No molestar": el chip no se dibuja, pero el historial sigue guardando
    // las notificaciones en el servidor.
    property bool suppressed: false
    // La barra calcula el hueco libre entre el reloj y los anillos/bandeja:
    // el chip nunca crece más allá de ese límite, así el texto se elide y no
    // se desborda sobre los iconos de la derecha.
    property int maxWidth: 260
    readonly property bool hasQueue: root.queueCount > 1
    readonly property int maxTextWidth: Math.max(24,
        root.maxWidth - (root.hasQueue ? 70 : 39))
    // Turno razonable para avisos con expireTimeout 0 cuando hay más en
    // cola: no se cierran, pero dejan ver al resto sin bloquearlo.
    readonly property int queueFallbackInterval: 5000

    readonly property var values: server && server.trackedNotifications
        ? server.trackedNotifications.values
        : []
    readonly property int queueCount: values ? values.length : 0
    // Último tamaño visto de la cola: el temporizador sólo se reinicia al
    // aparecer el primer aviso (0 -> 1), no con cada llegada o salida ajena.
    property int previousQueueCount: 0
    // Notificación elegida en la cola; -1 deja que el orden FIFO elija la
    // primera viva. Al cerrarse la actual se pasa a la siguiente.
    property int currentNotificationId: -1
    readonly property var notification: {
        const list = root.values || [];
        if (list.length === 0)
            return null;
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].id === root.currentNotificationId)
                return list[i];
        }
        return list[0];
    }
    readonly property int queueIndex: {
        const list = root.values || [];
        for (let i = 0; i < list.length; ++i) {
            if (list[i] === root.notification)
                return i + 1;
        }
        return list.length > 0 ? 1 : 0;
    }
    readonly property bool active: notification !== null && !root.suppressed
    // Si no hay hueco real (por ejemplo, sin módulo reloj o barra muy
    // estrecha) el chip no se dibuja a ancho 0/recortado: se oculta.
    readonly property bool showable: root.active
        && (root.vertical || root.maxWidth >= 28)

    // Icono de la app que lanzó el aviso; si no trae uno, el genérico de
    // notificación (firstOf nunca devuelve "" porque cae al icono genérico).
    readonly property string iconSource: {
        if (!notification)
            return "";
        const appIcon = IconResolver.resolved(notification.appIcon);
        if (appIcon.length > 0)
            return appIcon;
        // notify-send (y muchas apps) manda el icono en image-path, que
        // Quickshell expone como notification.image en vez de appIcon.
        const image = IconResolver.resolved(notification.image);
        if (image.length > 0)
            return image;
        return IconResolver.firstOf([
            "notifications-symbolic",
            "dialog-information-symbolic",
            "preferences-desktop-notification"
        ]);
    }

    // Cuerpo limpio: quita el HTML que mandan algunos navegadores y colapsa
    // espacios para que el texto quepa en una línea sin desbordarse.
    function cleanText(value) {
        let text = String(value || "");
        if (/<[a-z][^>]*>/i.test(text)) {
            text = text.replace(/<style[\s\S]*?<\/style>/gi, " ")
                .replace(/<script[\s\S]*?<\/script>/gi, " ")
                .replace(/<[^>]*>/g, " ");
        }
        function decodeCodePoint(code, fallback) {
            if (!isFinite(code) || code <= 0 || code > 0x10ffff
                    || (code >= 0xd800 && code <= 0xdfff))
                return fallback;
            if (code <= 0xffff)
                return String.fromCharCode(code);
            const offset = code - 0x10000;
            return String.fromCharCode(
                0xd800 + (offset >> 10), 0xdc00 + (offset & 0x3ff));
        }
        return text
            .replace(/&#x([0-9a-f]+);/gi, (match, hex) =>
                decodeCodePoint(parseInt(hex, 16), match))
            .replace(/&#([0-9]+);/g, (match, dec) =>
                decodeCodePoint(parseInt(dec, 10), match))
            .replace(/&nbsp;|&ensp;|&emsp;|&thinsp;/gi, " ")
            .replace(/&shy;/gi, "")
            .replace(/&hellip;/gi, "…")
            .replace(/&mdash;/gi, "—")
            .replace(/&ndash;/gi, "–")
            .replace(/&lsquo;/gi, "‘")
            .replace(/&rsquo;/gi, "’")
            .replace(/&ldquo;/gi, "“")
            .replace(/&rdquo;/gi, "”")
            .replace(/&laquo;/gi, "«")
            .replace(/&raquo;/gi, "»")
            .replace(/&bull;/gi, "•")
            .replace(/&middot;/gi, "·")
            .replace(/&copy;/gi, "©")
            .replace(/&reg;/gi, "®")
            .replace(/&trade;/gi, "™")
            .replace(/&euro;/gi, "€")
            .replace(/&pound;/gi, "£")
            .replace(/&yen;/gi, "¥")
            .replace(/&cent;/gi, "¢")
            .replace(/&deg;/gi, "°")
            .replace(/&plusmn;/gi, "±")
            .replace(/&times;/gi, "×")
            .replace(/&divide;/gi, "÷")
            .replace(/&frac12;/gi, "½")
            .replace(/&frac14;/gi, "¼")
            .replace(/&frac34;/gi, "¾")
            .replace(/&aacute;/gi, "á")
            .replace(/&eacute;/gi, "é")
            .replace(/&iacute;/gi, "í")
            .replace(/&oacute;/gi, "ó")
            .replace(/&uacute;/gi, "ú")
            .replace(/&ntilde;/gi, "ñ")
            .replace(/&uuml;/gi, "ü")
            .replace(/&iexcl;/gi, "¡")
            .replace(/&iquest;/gi, "¿")
            .replace(/&apos;/gi, "'")
            .replace(/&quot;/gi, "\"")
            .replace(/&lt;/gi, "<")
            .replace(/&gt;/gi, ">")
            .replace(/&amp;/gi, "&")
            .replace(/\s+/g, " ").trim();
    }

    readonly property string summaryText: {
        if (!root.notification)
            return "";
        return root.cleanText(root.notification.summary
            || root.notification.body
            || root.notification.appName
            || "Notificación");
    }

    readonly property string bodyText: root.notification
        ? root.cleanText(root.notification.body)
        : ""

    width: showable
        ? (root.vertical ? Theme.barHeight : Math.min(root.maxWidth, content.implicitWidth + 16))
        : 0
    height: Theme.barHeight
    visible: showable || width > 0.5

    // Aparición y salida en fundido, en su posición: la tarjeta no sube ni
    // baja ni hace pop de escala; el hueco animado del layout acompaña aparte.
    property real presence: active ? 1 : 0
    Behavior on presence {
        NumberAnimation {
            duration: root.active ? 280 : 150
            easing.type: Easing.OutQuart
        }
    }
    opacity: presence

    // Hueco que ocupa en la columna vertical. Se anima para que al entrar o
    // salir el aviso el reloj y la carátula se deslicen, en vez de saltar.
    property real slot: root.vertical && root.active ? 26 : 0
    Behavior on slot {
        NumberAnimation { duration: 260; easing.type: Easing.OutQuart }
    }
    // El ColumnLayout manda el tamaño: sin preferidos usa implicitWidth (0) y
    // el chip se dibuja fuera de la barra; sin aviso no debe reservar hueco.
    Layout.preferredWidth: root.vertical
        ? (root.active ? Theme.barHeight : 0)
        : Theme.barHeight
    Layout.preferredHeight: root.vertical ? root.slot : root.height

    Behavior on width {
        NumberAnimation {
            duration: root.active ? 300 : 220
            easing.type: Easing.OutQuart
        }
    }

    // Quickshell no expira solo: trackedNotifications conserva la instancia.
    // El expire_timeout de D-Bus viene en milisegundos; si no viene, 5 s.
    Timer {
        id: expireTimer
        repeat: false
        onTriggered: {
            if (!root.notification)
                return;
            const timeout = Number(root.notification.expireTimeout);
            if (timeout === 0) {
                // 0 significa «nunca expirar»: no se cierra, pero si hay más
                // avisos en cola se rota para que todos se vean.
                if (root.queueCount > 1)
                    root.showNextNotification();
                return;
            }
            root.advanceAfterExpire();
        }
    }

    function notificationIndex(target) {
        const list = root.values || [];
        for (let i = 0; i < list.length; ++i) {
            if (list[i] === target)
                return i;
        }
        return -1;
    }

    function selectNextBeforeRemoval() {
        const list = root.values || [];
        const index = root.notificationIndex(root.notification);
        if (list.length > 1 && index >= 0) {
            const next = list[(index + 1) % list.length];
            if (next && next !== root.notification) {
                root.currentNotificationId = next.id;
                return;
            }
        }
        root.currentNotificationId = -1;
    }

    function advanceAfterExpire() {
        // Capturar el aviso actual antes de cambiar el id: si no, el binding
        // de root.notification apuntaría al siguiente y se expiraría el
        // equivocado.
        const target = root.notification;
        if (!target)
            return;
        root.selectNextBeforeRemoval();
        target.expire();
    }

    function dismissCurrentNotification() {
        const target = root.notification;
        if (!target)
            return;
        root.selectNextBeforeRemoval();
        target.dismiss();
    }

    function showNextNotification() {
        const list = root.values || [];
        if (list.length <= 1)
            return;
        const index = root.notificationIndex(root.notification);
        const next = list[((index >= 0 ? index : 0) + 1) % list.length];
        if (!next || next === root.notification)
            return;
        root.currentNotificationId = next.id;
        root.restartExpireTimer();
    }

    function restartExpireTimer() {
        if (!root.notification || chipHover.hovered) {
            expireTimer.stop();
            return;
        }
        const timeout = Number(root.notification.expireTimeout);
        if (!isFinite(timeout) || timeout < 0) {
            expireTimer.interval = root.queueFallbackInterval;
        } else if (timeout === 0) {
            if (root.queueCount <= 1) {
                // 0 en freedesktop significa «nunca expirar».
                expireTimer.stop();
                return;
            }
            expireTimer.interval = root.queueFallbackInterval;
        } else {
            expireTimer.interval = Math.round(timeout);
        }
        expireTimer.restart();
    }

    // Reiniciar sólo al cambiar el aviso visible (o al aparecer el primero);
    // las llegadas/salidas de otros avisos no deben alargar la espera actual.
    onNotificationChanged: root.restartExpireTimer()
    onQueueCountChanged: {
        const wasEmpty = root.previousQueueCount === 0;
        const previous = root.previousQueueCount;
        root.previousQueueCount = root.queueCount;
        if (wasEmpty && root.queueCount === 1) {
            root.restartExpireTimer();
            return;
        }
        // Un aviso con expireTimeout 0 solo no tiene temporizador; si llega
        // otro aviso hay que arrancar la rotación de 5 s sin esperar a que
        // cambie el aviso actual.
        if (previous <= 1 && root.queueCount > 1
                && root.notification
                && Number(root.notification.expireTimeout) === 0
                && !expireTimer.running)
            root.restartExpireTimer();
    }

    HoverHandler {
        enabled: !HandheldMode.enabled
        id: chipHover
        cursorShape: Qt.PointingHandCursor

        onHoveredChanged: {
            if (hovered)
                expireTimer.stop();
            else if (root.notification)
                root.restartExpireTimer();
        }
    }

    // Si la app actualiza la notificación con replaces_id, Quickshell no
    // vuelve a emitir la señal notification: renovamos el temporizador para
    // que el aviso actualizado no herede el tiempo restante del anterior.
    Connections {
        target: root.notification

        function onSummaryChanged() {
            root.restartExpireTimer();
        }

        function onBodyChanged() {
            root.restartExpireTimer();
        }

        function onExpireTimeoutChanged() {
            root.restartExpireTimer();
        }
    }

    StyledSurface {
        id: pill
        anchors.verticalCenter: parent.verticalCenter
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.vertical ? 26 : root.width
        height: root.vertical ? 26 : 28
        // Chip horizontal con radio 9 (filosofía del Kabuto original);
        // en vertical es un círculo centrado.
        radius: root.vertical ? width / 2 : 9
        variant: "chip"
        showBorder: false
        clip: true

        Row {
            id: content
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: root.vertical ? undefined : parent.left
            anchors.leftMargin: 8
            anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
            spacing: 7

            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                visible: root.iconSource !== ""
                source: root.iconSource
                sourceSize.width: Math.ceil(16 * ShellLayout.shellScale)
                sourceSize.height: Math.ceil(16 * ShellLayout.shellScale)
                fillMode: Image.PreserveAspectFit
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.vertical
                width: Math.min(root.maxTextWidth,
                    Math.max(summary.implicitWidth, body.implicitWidth))
                spacing: 0

                Text {
                    id: summary
                    width: parent.width
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: root.summaryText
                }

                Text {
                    id: body
                    width: parent.width
                    visible: root.notification
                        && root.notification.summary !== ""
                        && root.bodyText !== ""
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: root.bodyText
                }
            }

            // Contador discreto de la cola (posición/total) si hay varias.
            Text {
                id: queueIndicator
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.vertical && root.queueCount > 1
                text: root.queueIndex + "/" + root.queueCount
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 9
                font.weight: Font.DemiBold
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.dismissCurrentNotification();
            }
        }
    }

    // En vertical el chip es sólo icono: un badge discreto indica cuántas
    // notificaciones quedan en la cola mientras van rotando.
    Rectangle {
        id: queueBadge
        visible: root.vertical && root.queueCount > 1 && root.active
        width: 14
        height: 14
        radius: width / 2
        color: Theme.m3Primary
        anchors.right: pill.right
        anchors.top: pill.top
        anchors.rightMargin: -3
        anchors.topMargin: -3

        Text {
            anchors.centerIn: parent
            text: root.queueCount > 9 ? "9+" : String(root.queueCount)
            color: Theme.m3OnPrimary
            font.family: Theme.fontUI
            font.pixelSize: 8
            font.weight: Font.Bold
        }
    }
}
