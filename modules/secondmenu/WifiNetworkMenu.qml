import Quickshell.Networking
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"
import "./WifiNetworks.js" as WifiNetworks

// Menú con las redes WiFi que ve el dispositivo.
//
// Cada red es un Network/WifiNetwork de Quickshell.Networking: trae el
// nombre, la señal, la seguridad y si está conectada o guardada. Al tocar
// una red abierta o ya conocida se conecta; si está conectada, se
// desconecta. Las redes seguras nuevas despliegan un campo de contraseña
// táctil y las redes guardadas permiten olvidarlas.
Column {
    id: root

    // Las redes del dispositivo WiFi.
    property var networks: []
    // Icono de la red conectada.
    property string checkSource: ""
    // Red segura que está pidiendo contraseña y texto introducido.
    property var pendingNetwork: null
    property string pendingNetworkKey: ""
    property string passwordText: ""
    property bool showPassword: false
    // Red manual (SSID oculto o fuera de alcance) con nmcli.
    property bool manualOpen: false
    property string manualSsid: ""
    property string manualPassword: ""
    property bool showManualPassword: false

    signal activated(var network)
    signal pskSubmitted(var network, string password)
    signal forgetRequested(var network)
    signal manualRequested(string ssid, string password)

    spacing: 4
    // Alto explícito del contenido para que el menú flotante que lo carga no
    // lo recorte a 0 ni deje de crecer al abrir la contraseña o la red manual.
    height: implicitHeight

    // WifiSecurityType.Open y Owe no piden contraseña; el resto (WPA/WPA2/
    // WPA3/WEP/EAP) se considera protegida. Las redes ya guardadas usan el
    // perfil de NetworkManager y conectan directamente.
    function isSecure(network) {
        if (!network || network.security === undefined)
            return false;
        return network.security !== WifiSecurityType.Open
            && network.security !== WifiSecurityType.Owe;
    }

    function needsPassword(network) {
        return root.isSecure(network) && network.known !== true;
    }

    function networkKey(network) {
        if (!network)
            return "";
        const device = network.device ? String(network.device.name || "") : "";
        return device + "|" + String(network.name || "");
    }

    function clearPassword() {
        root.pendingNetwork = null;
        root.pendingNetworkKey = "";
        root.passwordText = "";
        root.showPassword = false;
    }

    function handleActivated(network) {
        if (!network)
            return;
        if (network.connected) {
            root.clearPassword();
            root.activated(network);
            return;
        }
        if (root.needsPassword(network)) {
            if (root.pendingNetwork === network) {
                root.clearPassword();
                return;
            }
            root.pendingNetwork = network;
            root.pendingNetworkKey = root.networkKey(network);
            root.passwordText = "";
            root.showPassword = false;
            return;
        }
        root.clearPassword();
        root.activated(network);
    }

    function submitPassword() {
        if (!root.pendingNetwork || root.passwordText.length === 0)
            return;
        const network = root.pendingNetwork;
        const password = root.passwordText;
        root.clearPassword();
        root.pskSubmitted(network, password);
    }

    readonly property bool touchUi: HandheldMode.enabled

    Text {
        width: parent.width
        text: "Redes"
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: root.touchUi ? 12 : 11
    }

    Text {
        width: parent.width
        visible: root.networks.length === 0
        text: "No hay redes"
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: root.touchUi ? 13 : 12
    }

    Repeater {
        model: root.networks

        delegate: Column {
            id: entry
            required property var modelData

            property bool confirmForget: false

            readonly property bool isConnected: entry.modelData.connected === true
            readonly property bool isKnown: entry.modelData.known === true
            readonly property string networkKey: root.networkKey(entry.modelData)
            readonly property bool passwordOpen: root.pendingNetworkKey.length > 0
                && (root.pendingNetwork === entry.modelData
                    || entry.networkKey === root.pendingNetworkKey)

            width: parent.width
            spacing: 4

            StyledSurface {
                id: row
                width: parent.width
                height: 44 + (root.touchUi ? 14 : 0)
                radius: Theme.radius
                variant: rowHover.hovered ? "focus" : "chip"
                showBorder: false

                HoverHandler {
                    enabled: !HandheldMode.enabled
                    id: rowHover
                    cursorShape: Qt.PointingHandCursor
                }

                IconImage {
                    id: signalIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: root.touchUi ? 20 : 16
                    source: IconResolver.firstOf(
                        WifiNetworks.signalIcon(entry.modelData.signalStrength))
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: entry.modelData.connected
                            ? Theme.m3Primary : Theme.iconTint
                    }
                }

                Text {
                    anchors.left: signalIcon.right
                    anchors.leftMargin: 10
                    anchors.right: disconnectButton.visible
                        ? disconnectButton.left
                        : (rowCheck.visible
                            ? rowCheck.left
                            : (forgetButton.visible
                                ? forgetButton.left : parent.right))
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: WifiNetworks.label(entry.modelData)
                    color: entry.modelData.connected ? Theme.m3Primary : Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 13 : 12
                    font.weight: entry.modelData.connected ? Font.DemiBold : Font.Normal
                    elide: Text.ElideRight
                }

                IconImage {
                    id: rowCheck
                    visible: entry.modelData.connected === true
                        && !disconnectButton.visible
                    anchors.right: forgetButton.visible
                        ? forgetButton.left : parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: root.touchUi ? 18 : 16
                    source: root.checkSource
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.m3Primary
                    }
                }

                // Acción explícita para cortar la red conectada sin tocar
                // el resto de la fila.
                StyledSurface {
                    id: disconnectButton
                    visible: entry.isConnected
                    anchors.right: forgetButton.visible
                        ? forgetButton.left : parent.right
                    anchors.rightMargin: forgetButton.visible ? 4 : 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(64 + (root.touchUi ? 14 : 0),
                        disconnectLabel.implicitWidth + 16
                            + (root.touchUi ? 8 : 0))
                    height: 36 + (root.touchUi ? 8 : 0)
                    radius: 10
                    variant: "primary"
                    showBorder: false
                    z: 2

                    Text {
                        id: disconnectLabel
                        anchors.centerIn: parent
                        text: "Desconectar"
                        color: Theme.surfaceItemColor("primary")
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 12 : 10
                        font.weight: Font.DemiBold
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: disconnectHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: "Desconectar"
                        description: "Desconectar de " + WifiNetworks.label(entry.modelData)
                        focusRadius: 10
                        onClicked: {
                            root.clearPassword();
                            root.activated(entry.modelData);
                        }
                    }
                }

                ActionButton {
                    anchors.fill: parent
                    label: WifiNetworks.label(entry.modelData)
                    description: entry.isConnected
                        ? "Red conectada. Pulsa para desconectar"
                        : (entry.isKnown
                            ? "Red guardada. Pulsa para conectar"
                            : (root.needsPassword(entry.modelData)
                                ? "Red protegida. Pulsa para introducir la contraseña"
                                : "Pulsa para conectar"))
                    checkable: true
                    checked: entry.isConnected
                    focusRadius: Theme.radius
                    onClicked: root.handleActivated(entry.modelData)
                }

                // Acción de olvidar: dos toques para confirmar y no perder
                // una red guardada por accidente en la pantalla táctil.
                StyledSurface {
                    id: forgetButton
                    visible: entry.isKnown && !entry.isConnected
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(58 + (root.touchUi ? 16 : 0),
                        forgetLabel.implicitWidth + 16 + (root.touchUi ? 8 : 0))
                    height: 36 + (root.touchUi ? 8 : 0)
                    radius: 10
                    variant: entry.confirmForget
                        ? "primary"
                        : (forgetHover.hovered ? "focus" : "chip")
                    showBorder: false
                    z: 2

                    Text {
                        id: forgetLabel
                        anchors.centerIn: parent
                        text: entry.confirmForget ? "¿Olvidar?" : "Olvidar"
                        color: entry.confirmForget
                            ? Theme.surfaceItemColor("primary")
                            : Theme.m3Error
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 12 : 10
                        font.weight: Font.DemiBold
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: forgetHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: entry.confirmForget
                            ? "Confirmar olvidar " + WifiNetworks.label(entry.modelData)
                            : "Olvidar " + WifiNetworks.label(entry.modelData)
                        description: entry.confirmForget
                            ? "Pulsa de nuevo para olvidar la red"
                            : "Elimina la red guardada"
                        focusRadius: 10
                        onClicked: {
                            if (!entry.confirmForget) {
                                entry.confirmForget = true;
                                confirmReset.restart();
                                return;
                            }
                            entry.confirmForget = false;
                            confirmReset.stop();
                            root.forgetRequested(entry.modelData);
                        }
                    }
                }
            }

            Timer {
                id: confirmReset
                interval: 3000
                onTriggered: entry.confirmForget = false
            }

            // Formulario táctil de contraseña para redes seguras nuevas.
            StyledSurface {
                id: passwordForm
                visible: entry.passwordOpen
                width: parent.width
                height: visible ? passwordColumn.implicitHeight + 16 : 0
                radius: Theme.radius
                variant: "internalbg"
                showBorder: true
                clip: true

                onVisibleChanged: {
                    if (visible) {
                        passwordInput.text = root.passwordText;
                        passwordInput.forceActiveFocus();
                    } else {
                        VirtualKeyboard.fieldBlurred(passwordInput);
                        passwordInput.text = "";
                        root.showPassword = false;
                    }
                }

                Column {
                    id: passwordColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 8

                    StyledSurface {
                        width: parent.width
                        height: 40 + (root.touchUi ? 10 : 0)
                        radius: 10
                        variant: passwordInput.activeFocus ? "focus" : "chip"
                        showBorder: true

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            visible: passwordInput.text.length === 0
                            text: "Contraseña"
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: 12
                        }

                        TextInput {
                            id: passwordInput
                            anchors.left: parent.left
                            anchors.right: passwordToggle.left
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            height: 36 + (root.touchUi ? 8 : 0)
                            clip: true
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.text
                            font.family: Theme.fontUI
                            font.pixelSize: 13 + (root.touchUi ? 2 : 0)
                            echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                            passwordCharacter: "•"
                            inputMethodHints: Qt.ImhSensitiveData
                                | Qt.ImhNoPredictiveText
                            activeFocusOnPress: true
                            selectByMouse: true
                            onActiveFocusChanged: {
                                if (activeFocus)
                                    VirtualKeyboard.fieldFocused(passwordInput);
                                else
                                    VirtualKeyboard.fieldBlurred(passwordInput);
                            }
                            onTextEdited: root.passwordText = text
                            onAccepted: root.submitPassword()
                        }

                        Item {
                            id: passwordToggle
                            anchors.right: parent.right
                            anchors.rightMargin: 2
                            anchors.verticalCenter: parent.verticalCenter
                            width: 36
                            height: 36

                            LineIcon {
                                anchors.centerIn: parent
                                name: root.showPassword ? "eye-off" : "eye"
                                size: 18 + (root.touchUi ? 3 : 0)
                                color: passwordToggleHover.hovered
                                    ? Theme.iconTintHover
                                    : Theme.iconTint
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: passwordToggleHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            ActionButton {
                                anchors.fill: parent
                                anchors.margins: root.touchUi ? -4 : 0
                                label: root.showPassword
                                    ? "Ocultar contraseña" : "Mostrar contraseña"
                                description: "Alterna la visibilidad de la contraseña"
                                checkable: true
                                checked: root.showPassword
                                focusRadius: 18
                                onClicked: root.showPassword = !root.showPassword
                            }
                        }
                    }

                    Row {
                        spacing: 8

                        StyledSurface {
                            width: cancelLabel.implicitWidth + 24
                                + (root.touchUi ? 8 : 0)
                            height: 38 + (root.touchUi ? 8 : 0)
                            radius: 10
                            variant: cancelHover.hovered ? "focus" : "chip"
                            showBorder: false

                            Text {
                                id: cancelLabel
                                anchors.centerIn: parent
                                text: "Cancelar"
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchUi ? 13 : 12
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: cancelHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            ActionButton {
                                anchors.fill: parent
                                label: "Cancelar"
                                description: "Cerrar el formulario de contraseña"
                                focusRadius: 10
                                onClicked: root.clearPassword()
                            }
                        }

                        StyledSurface {
                            width: connectLabel.implicitWidth + 28
                                + (root.touchUi ? 8 : 0)
                            height: 38 + (root.touchUi ? 8 : 0)
                            radius: 10
                            variant: root.passwordText.length > 0
                                ? "primary" : "chip"
                            showBorder: false
                            opacity: root.passwordText.length > 0 ? 1 : 0.55

                            Text {
                                id: connectLabel
                                anchors.centerIn: parent
                                text: "Conectar"
                                color: root.passwordText.length > 0
                                    ? Theme.surfaceItemColor("primary")
                                    : Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchUi ? 13 : 12
                                font.weight: Font.DemiBold
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                cursorShape: root.passwordText.length > 0
                                    ? Qt.PointingHandCursor : Qt.ArrowCursor
                            }

                            ActionButton {
                                anchors.fill: parent
                                label: "Conectar"
                                description: "Conectar a la red con la contraseña introducida"
                                enabled: root.passwordText.length > 0
                                focusRadius: 10
                                onClicked: root.submitPassword()
                            }
                        }
                    }
                }
            }
        }
    }

    // Agregar una red manualmente (SSID oculto o fuera de alcance).
    Item {
        width: parent.width
        height: 36 + (root.touchUi ? 8 : 0)

        StyledSurface {
            anchors.fill: parent
            radius: Theme.radius
            variant: manualHover.hovered ? "focus" : "chip"
            showBorder: false
        }

        Text {
            anchors.centerIn: parent
            width: Math.max(0, parent.width - 16)
            horizontalAlignment: Text.AlignHCenter
            text: root.manualOpen ? "Cancelar" : "Agregar red manualmente"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: root.touchUi ? 13 : 11
            elide: Text.ElideRight
            maximumLineCount: 1
        }

        HoverHandler {
            enabled: !HandheldMode.enabled
            id: manualHover
            cursorShape: Qt.PointingHandCursor
        }

        ActionButton {
            anchors.fill: parent
            label: root.manualOpen
                ? "Cancelar red manual" : "Agregar red manualmente"
            description: "Conectar a una red oculta o fuera de alcance"
            checkable: true
            checked: root.manualOpen
            focusRadius: Theme.radius
            onClicked: {
                root.manualOpen = !root.manualOpen;
                if (!root.manualOpen) {
                    VirtualKeyboard.fieldBlurred(manualSsidInput);
                    VirtualKeyboard.fieldBlurred(manualPasswordInput);
                }
            }
        }
    }

    Column {
        width: parent.width
        visible: root.manualOpen
        spacing: 6

        StyledSurface {
            width: parent.width
            height: 40 + (root.touchUi ? 8 : 0)
            radius: 10
            variant: manualSsidInput.activeFocus ? "focus" : "chip"
            showBorder: true
            borderWidth: manualSsidInput.activeFocus ? 1 : -1
            borderColor: manualSsidInput.activeFocus
                ? Theme.m3Primary : Theme.m3OutlineVariant

            Text {
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: 10
                    rightMargin: 10
                }
                visible: manualSsidInput.text.length === 0
                text: "Nombre de la red (SSID)"
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 13 : 12
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            TextInput {
                id: manualSsidInput
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: 10
                    rightMargin: 10
                }
                height: parent.height
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text
                selectionColor: Theme.m3Primary
                selectedTextColor: Theme.m3OnPrimary
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 13 : 12
                clip: true
                activeFocusOnPress: true
                selectByMouse: true
                inputMethodHints: Qt.ImhNoPredictiveText
                onTextEdited: root.manualSsid = text
                onActiveFocusChanged: {
                    if (activeFocus)
                        VirtualKeyboard.fieldFocused(manualSsidInput);
                    else
                        VirtualKeyboard.fieldBlurred(manualSsidInput);
                }
            }
        }

        StyledSurface {
            width: parent.width
            height: 40 + (root.touchUi ? 8 : 0)
            radius: 10
            variant: manualPasswordInput.activeFocus ? "focus" : "chip"
            showBorder: true
            borderWidth: manualPasswordInput.activeFocus ? 1 : -1
            borderColor: manualPasswordInput.activeFocus
                ? Theme.m3Primary : Theme.m3OutlineVariant

            Text {
                anchors {
                    left: parent.left
                    right: manualPasswordToggle.left
                    verticalCenter: parent.verticalCenter
                    leftMargin: 10
                    rightMargin: 8
                }
                visible: manualPasswordInput.text.length === 0
                text: "Contraseña (vacía si es abierta)"
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 13 : 12
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            TextInput {
                id: manualPasswordInput
                anchors {
                    left: parent.left
                    right: manualPasswordToggle.left
                    verticalCenter: parent.verticalCenter
                    leftMargin: 10
                    rightMargin: 8
                }
                height: parent.height
                verticalAlignment: TextInput.AlignVCenter
                echoMode: root.showManualPassword
                    ? TextInput.Normal : TextInput.Password
                color: Theme.text
                selectionColor: Theme.m3Primary
                selectedTextColor: Theme.m3OnPrimary
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 13 : 12
                clip: true
                activeFocusOnPress: true
                selectByMouse: true
                inputMethodHints: Qt.ImhSensitiveData
                    | Qt.ImhNoPredictiveText
                onTextEdited: root.manualPassword = text
                onActiveFocusChanged: {
                    if (activeFocus)
                        VirtualKeyboard.fieldFocused(manualPasswordInput);
                    else
                        VirtualKeyboard.fieldBlurred(manualPasswordInput);
                }
            }

            Item {
                id: manualPasswordToggle
                anchors.right: parent.right
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                height: 36

                LineIcon {
                    anchors.centerIn: parent
                    name: root.showManualPassword ? "eye-off" : "eye"
                    size: 18
                    color: manualEyeHover.hovered
                        ? Theme.iconTintHover : Theme.iconTint
                }

                HoverHandler {
                    enabled: !HandheldMode.enabled
                    id: manualEyeHover
                    cursorShape: Qt.PointingHandCursor
                }

                ActionButton {
                    anchors.fill: parent
                    label: root.showManualPassword
                        ? "Ocultar contraseña" : "Mostrar contraseña"
                    description: "Alterna la visibilidad de la contraseña manual"
                    checkable: true
                    checked: root.showManualPassword
                    focusRadius: 18
                    onClicked: root.showManualPassword = !root.showManualPassword
                }
            }
        }

        StyledSurface {
            width: parent.width
            height: 38 + (root.touchUi ? 8 : 0)
            radius: 10
            variant: manualSsidInput.text.trim().length > 0
                ? "primary" : "chip"
            showBorder: false
            opacity: manualSsidInput.text.trim().length > 0 ? 1 : 0.55

            Text {
                anchors.centerIn: parent
                text: "Conectar"
                color: manualSsidInput.text.trim().length > 0
                    ? Theme.surfaceItemColor("primary")
                    : Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 13 : 12
                font.weight: Font.DemiBold
            }

            ActionButton {
                anchors.fill: parent
                label: "Conectar red manual"
                description: "Conectar a la red escrita arriba"
                enabled: manualSsidInput.text.trim().length > 0
                focusRadius: 10
                onClicked: {
                    const ssid = manualSsidInput.text.trim();
                    const password = manualPasswordInput.text;
                    root.manualRequested(ssid, password);
                    manualSsidInput.text = "";
                    manualPasswordInput.text = "";
                    root.manualSsid = "";
                    root.manualPassword = "";
                    root.showManualPassword = false;
                    root.manualOpen = false;
                    VirtualKeyboard.fieldBlurred(manualSsidInput);
                    VirtualKeyboard.fieldBlurred(manualPasswordInput);
                }
            }
        }
    }
}
