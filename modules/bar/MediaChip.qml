import Quickshell
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"

// Aviso efímero al cambiar de canción. Los reproductores MPRIS no mandan
// una notificación de escritorio por cada track, así que la barra escucha
// el metadata y muestra el cambio en el mismo grupo central.
Item {
    id: root

    // Vertical: sólo la carátula, con el ancho de la barra.
    property bool vertical: false
    // La barra limita el ancho para no tapar el reloj ni el resto de chips.
    property int maxWidth: 320
    // El editor de barra puede ocultar este módulo.
    property bool allowed: true

    readonly property var players: Mpris.players && Mpris.players.values
        ? Mpris.players.values
        : []

    readonly property var player: {
        for (let i = players.length - 1; i >= 0; --i) {
            const candidate = players[i];
            if (candidate && candidate.trackTitle !== "" && candidate.isPlaying)
                return candidate;
        }
        return players.length > 0 ? players[players.length - 1] : null;
    }

    property string lastTitle: ""
    property string lastTitlePlayer: ""
    property string shownTitle: ""
    property string shownArtist: ""
    property string shownArt: ""
    property string shownPlayer: ""
    property bool active: false
    // Último título anunciado por cada reproductor (clave: dbusName). Así un
    // cambio de reproductor no cuenta como pista nueva si ya se había avisado.
    property var announcedTitles: ({})

    width: root.allowed && active && (root.vertical || root.maxWidth >= 96)
        ? (root.vertical ? Theme.barHeight
            : Math.min(root.maxWidth, content.implicitWidth + 16))
        : 0
    height: Theme.barHeight
    property bool wantsVisible: root.active || root.width > 0.5
    visible: root.wantsVisible

    // Mismo gesto que el aviso: fundido en su posición, sin pop ni desliz.
    property real presence: active ? 1 : 0
    Behavior on presence {
        NumberAnimation {
            duration: root.active ? 280 : 150
            easing.type: Easing.OutQuart
        }
    }
    opacity: presence

    // Hueco animado en la columna vertical: la carátula entra y el resto se
    // desliza en vez de dar un salto.
    property real slot: root.vertical && root.active ? 26 : 0
    Behavior on slot {
        NumberAnimation { duration: 260; easing.type: Easing.OutQuart }
    }
    Layout.preferredWidth: root.vertical
        ? (root.active ? Theme.barHeight : 0)
        : Theme.barHeight
    Layout.preferredHeight: root.vertical ? root.slot : root.height

    Behavior on width {
        NumberAnimation { duration: Theme.dur; easing.type: Easing.OutQuart }
    }

    Timer {
        id: hideTimer
        interval: 5000
        repeat: false
        onTriggered: root.active = false
    }

    function playerKey(p) {
        if (!p)
            return "";
        return String(p.dbusName || p.identity || "");
    }

    function wasAnnounced(p, title) {
        const key = playerKey(p);
        return key !== "" && announcedTitles[key] === title;
    }

    function rememberAnnounced(p, title) {
        const key = playerKey(p);
        if (key === "")
            return;
        const next = {};
        for (const existing in announcedTitles)
            next[existing] = announcedTitles[existing];
        next[key] = title;
        announcedTitles = next;
    }

    function showTrack() {
        if (!player) {
            lastTitle = "";
            lastTitlePlayer = "";
            return;
        }

        const title = player.trackTitle || "";
        const key = playerKey(player);
        if (lastTitlePlayer !== key) {
            lastTitle = "";
            lastTitlePlayer = key;
        }
        if (title === "" || title === lastTitle)
            return;
        if (wasAnnounced(player, title))
            return;

        lastTitle = title;
        rememberAnnounced(player, title);
        shownPlayer = playerKey(player);
        shownTitle = title;
        shownArtist = player.trackArtist || player.identity || "";
        shownArt = player.trackArtUrl || "";
        active = true;
        hideTimer.restart();
    }

    onPlayerChanged: {
        // Un cambio de reproductor no debe borrar el aviso del anterior antes
        // de comprobar si el nuevo ya está sonando con una pista sin mostrar.
        if (!player) {
            lastTitle = "";
            lastTitlePlayer = "";
            announcedTitles = ({});
            active = false;
            hideTimer.stop();
            return;
        }
        const title = player.trackTitle || "";
        if (title !== "" && player.isPlaying && title !== lastTitle
                && !wasAnnounced(player, title)) {
            // Si el aviso ya estaba visible, showTrack lo actualiza en el
            // mismo sitio sin ocultarlo y volver a mostrarlo (sin parpadeo).
            showTrack();
            return;
        }
        // Cambio de reproductor sin pista nueva: retira el aviso del anterior
        // para no dejar en pantalla la pista de otro reproductor.
        if (active && shownPlayer !== playerKey(player)) {
            active = false;
            hideTimer.stop();
        }
        if (shownPlayer !== playerKey(player)) {
            lastTitle = "";
            lastTitlePlayer = playerKey(player);
        }
    }

    Connections {
        target: root.player
        function onTrackTitleChanged() { root.showTrack(); }
        function onMetadataChanged() { root.showTrack(); }
    }

    StyledSurface {
        id: pill
        anchors.verticalCenter: parent.verticalCenter
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.vertical ? 26 : root.width
        height: root.vertical ? 26 : 30
        radius: root.vertical ? width / 2 : 10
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
                width: 22
                height: 22
                visible: root.shownArt !== ""
                source: root.shownArt
                sourceSize.width: Math.ceil(22 * ShellLayout.shellScale)
                sourceSize.height: Math.ceil(22 * ShellLayout.shellScale)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.vertical
                width: Math.min(240, Math.max(title.implicitWidth, artist.implicitWidth))
                spacing: 0

                Text {
                    id: title
                    width: parent.width
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    text: root.shownTitle
                }

                Text {
                    id: artist
                    width: parent.width
                    visible: root.shownArtist !== ""
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    text: root.shownArtist
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: root.active = false
        }
    }
}
