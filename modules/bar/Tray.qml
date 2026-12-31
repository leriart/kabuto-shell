import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick
import QtQuick.Shapes
import "../../components"
import "../../theme"
import "../icons"
import "TrayEnsure.js" as TrayEnsure

// Bandeja del sistema (StatusNotifier). Consume los items que ya
// publica el watcher de la sesión (kded6 en Plasma 6).
Item {
    id: root

    property var trayMenuState: null
    // Pantalla de la barra: los menús overlay se dibujan en este monitor.
    property var barScreen: null

    // Plegada o desplegada. El estado se recuerda en
    // ~/.config/kabuto/tray.json, así que sobrevive al reinicio.
    property bool collapsed: false
    property bool savePending: false
    // Barra abajo: los menús de bandeja tienen que abrir hacia arriba.
    property bool menusAbove: false
    // Barra vertical: la cápsula se apila en columna y crece hacia arriba.
    property bool vertical: false
    // Barra pegada al borde izquierdo: los menús salen hacia la derecha.
    property bool barAtLeft: false
    property bool syncing: false
    property bool ensureOwner: false
    property bool ensureRegistered: false

    readonly property string configDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        return (xdg && xdg.length > 0) ? xdg + "/kabuto"
            : Quickshell.env("HOME") + "/.config/kabuto";
    }
    readonly property string configPath: root.configDir + "/tray.json"

    function setCollapsed(value) {
        if (root.collapsed === value)
            return;
        root.collapsed = value;
    }

    function save() {
        root.flushSave();
    }

    function flushSave() {
        if (writer.running) {
            root.savePending = true;
            return;
        }
        root.savePending = false;
        writer.command = [
            "kabuto-state", "merge", root.configPath,
            "{\"collapsed\":" + (root.collapsed ? "true" : "false") + "}"
        ];
        writer.running = true;
    }

    onCollapsedChanged: if (!root.syncing) root.save()

    function reloadConfig() {
        if (root.shown)
            file.reload();
    }

    function ensureNow() {
        if (!root.ensureOwner)
            root.ensureOwner = true;
    }

    function registerEnsure() {
        if (root.ensureRegistered || !root.shown)
            return;
        root.ensureRegistered = true;
        root.ensureOwner = TrayEnsure.register(root);
    }

    Component.onCompleted: root.registerEnsure()
    Component.onDestruction: TrayEnsure.unregister(root)
    onShownChanged: {
        if (!root.shown)
            return;
        root.registerEnsure();
        file.reload();
    }

    Process {
        id: ensureFile
        running: root.shown && root.ensureOwner
        command: [
            "kabuto-state", "ensure", root.configPath, '{"collapsed":false}'
        ]
        onExited: (exitCode) => {
            if (exitCode === 0)
                TrayEnsure.markDone();
            TrayEnsure.reloadAll();
        }
    }

    Process {
        id: writer
        onExited: {
            if (root.savePending) {
                root.flushSave();
                return;
            }
            // Recargar también si falló: la UI vuelve al estado real del
            // archivo en vez de quedarse con un cambio no persistido.
            file.reload();
        }
    }

    FileView {
        id: file
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: if (root.shown) data()
        path: root.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: if (root.shown) reload()

        JsonAdapter {
            id: adapter
            property bool collapsed: false
        }
    }

    Connections {
        target: file
        function onLoaded() {
            // Mientras hay una escritura propia en vuelo o en cola, una
            // recarga puede traer el valor anterior y revertir el clic.
            if (writer.running || root.savePending)
                return;
            // Si cambia desde otra barra, se aplica sin reescribir.
            root.syncing = true;
            root.collapsed = adapter.collapsed === true;
            root.syncing = false;
        }
    }

    // Cápsula común para toda la bandeja. Usa el mismo acento que los
    // medidores de audio, con baja opacidad para no competir con los iconos.
    readonly property int capsulePad: 6
    readonly property int capsuleHeight: 32
    readonly property color capsuleColor: Qt.alpha(Theme.m3Primary, 0.16)

    // Plegado: la cápsula se encoge, recorta a los iconos y éstos se funden
    // escalonados empezando por el borde de la flecha. `open` va de 1
    // (desplegada) a 0 (plegada) con la misma curva que el ancho.
    readonly property int foldDuration: 260
    property real open: root.collapsed ? 0 : 1

    Behavior on open {
        NumberAnimation {
            duration: root.foldDuration
            easing.type: Easing.OutQuart
        }
    }

    // Algunos AppIndicator de Flatpak publican el IconName como una ruta
    // absoluta (/usr/share/icons/...). Esa ruta no existe fuera del sandbox;
    // se usa el nombre del icono para que lo resuelva el tema del host.
    function normalizeIcon(source) {
        const prefix = "image://icon/";
        if (!source || source.indexOf(prefix) !== 0)
            return source;
        let rest = source.substring(prefix.length);
        let query = "";
        const q = rest.indexOf("?");
        if (q >= 0) {
            query = rest.substring(q);
            rest = rest.substring(0, q);
        }
        let decoded = rest;
        try {
            decoded = decodeURIComponent(rest);
        } catch (e) {
            return source;
        }
        if (decoded.charAt(0) !== "/")
            return source;
        let name = decoded.split("/").pop();
        name = name.replace(/\.(png|svg|webp)$/i, "");
        name = name.replace(/\.tray-(idle|recording|paused)$/i, "");
        return prefix + name + query;
    }

    // Plegada ocupa lo mismo que un círculo de estado; desplegada, la
    // cápsula de siempre. El ancho se anima para que el resto de la barra
    // acompañe en vez de saltar.
    implicitWidth: root.width
    implicitHeight: 26
    // En vertical el ancho no cambia al desplegarse: la celda crece en alto
    // y hacia arriba desde el borde inferior, donde viven los botones de
    // sistema. Así el borde de abajo nunca se mueve. Si el ancho variase,
    // el grupo de la barra se re-anchuraba y la bandeja y los botones de
    // sistema se iban de lado.
    width: root.vertical
        ? 26
        : (root.collapsed ? 26
            : Math.min(root.maxWidth, trayRow.implicitWidth + capsulePad * 2))
    // En vertical el alto es explícito y animado: la bandeja se abre hacia
    // arriba y los anillos que se apoyan en ella la acompañan en el mismo
    // plazo, sin saltos.
    height: root.vertical
        ? (root.collapsed ? 26 : trayRow.implicitHeight + capsulePad * 2)
        : 26
    // `shown` lo usa la barra para montar la bandeja solo en la vertical;
    // el conteo de items manda igualmente.
    property bool shown: true
    // Desplegada no puede crecer sin límite sobre el reloj o los anillos:
    // si hay muchos iconos se recorta dentro de la cápsula.
    property int maxWidth: 220
    property bool wantsVisible: root.shown && rep.count > 0
    visible: root.wantsVisible

    Behavior on width {
        NumberAnimation {
            duration: root.foldDuration
            easing.type: Easing.OutQuart
        }
    }

    Behavior on height {
        enabled: root.vertical
        NumberAnimation {
            duration: root.foldDuration
            easing.type: Easing.OutQuart
        }
    }

    // El contenido vive dentro de la cápsula para que el recorte acompañe
    // al encogimiento: los iconos se meten detrás del borde redondeado.
    // La cápsula es una superficie del perfil activo, igual que el resto de
    // botones de la barra: así el plegado/desplegado hereda el estilo
    // seleccionado (Material, cristal, Cómic, Acuarela, CRT…).
    StyledSurface {
        id: capsule
        anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
        anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
        anchors.right: root.vertical ? undefined : parent.right
        anchors.bottom: parent.bottom
        width: root.vertical ? 26 : root.width
        // En vertical la cápsula llena la celda y se ancla al borde
        // inferior: al plegarse se encoge hacia arriba y su base no se
        // mueve. Ahí el alto ya lo anima el contenedor.
        height: root.vertical
            ? root.height
            : (root.collapsed ? 26 : root.capsuleHeight)
        radius: Math.min(width, height) / 2
        clip: true
        variant: toggleHover.hovered ? "focus" : "chip"
        showBorder: false

        Behavior on height {
            enabled: !root.vertical
            NumberAnimation {
                duration: Theme.durFast
                easing.type: Easing.OutQuart
            }
        }

        // Los iconos viven dentro de la cápsula para que su recorte contenga
        // los que sobran cuando la bandeja llega a maxWidth.
        Grid {
            id: trayRow
        // Una fila en horizontal; una columna en vertical.
        columns: root.vertical ? 1 : Math.max(1, rep.count + 1)
        flow: Grid.LeftToRight
        anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
        anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
        anchors.right: root.vertical ? undefined : parent.right
        anchors.rightMargin: root.capsulePad * root.open
        anchors.bottom: root.vertical ? parent.bottom : undefined
        anchors.bottomMargin: root.vertical ? root.capsulePad * root.open : 0
        columnSpacing: 2
        rowSpacing: 2

        Repeater {
            id: rep
            // La bandeja vertical oculta no instancia iconos ni decodifica
            // sus imágenes hasta que se muestra.
            model: root.shown ? SystemTray.items : []

        delegate: HoverChip {
            id: trayItem
            required property var modelData
            required property int index

            // Los menús se montan sólo al abrirse: antes cada icono tenía dos
            // TrayMenu (PanelWindow + QsMenuOpener) vivos desde el arranque.
            property bool menuWanted: false
            property bool submenuWanted: false
            property var pendingSubmenuHandle: null
            property var pendingSubmenuAnchor: null
            readonly property var menuStub: ({
                opened: false,
                closing: false,
                menuHovered: false,
                childMenu: null
            })
            readonly property var trayMenu: trayMenuLoader.item
                ? trayMenuLoader.item : menuStub
            readonly property var submenu: submenuLoader.item
                ? submenuLoader.item : menuStub

            function showTrayMenu() {
                if (!trayItem.modelData || !trayItem.modelData.hasMenu)
                    return;
                const active = root.trayMenuState
                    ? root.trayMenuState.active
                    : null;
                if (active && active !== trayMenuLoader.item
                        && typeof active.close === "function")
                    active.close();
                trayItem.menuWanted = true;
                if (trayMenuLoader.item && !trayMenuLoader.item.opened)
                    trayMenuLoader.item.open();
            }

            function hideTrayMenu() {
                if (trayMenuLoader.item && trayMenuLoader.item.opened)
                    trayMenuLoader.item.close();
            }

            function requestSubmenu(handle, anchor) {
                if (!handle || !anchor)
                    return;
                const sub = submenuLoader.item;
                if (sub && sub.opened) {
                    if (sub.menuHandle === handle)
                        return;
                    // Otro submenú distinto: cerrar antes de cambiar el
                    // handle evita que QsMenuOpener se quede con el layout
                    // anterior mientras el popup sigue visible.
                    sub.close();
                }
                trayItem.pendingSubmenuHandle = handle;
                trayItem.pendingSubmenuAnchor = anchor;
                trayItem.submenuWanted = true;
                trayItem.openPendingSubmenu();
            }

            function openPendingSubmenu() {
                const sub = submenuLoader.item;
                const parent = trayMenuLoader.item;
                if (!trayItem.submenuWanted || !sub || !parent)
                    return;
                const handle = trayItem.pendingSubmenuHandle;
                const anchor = trayItem.pendingSubmenuAnchor;
                if (!handle || !anchor)
                    return;
                if (sub.opened && sub.menuHandle === handle
                        && sub.anchorItem === anchor)
                    return;
                sub.menuHandle = handle;
                sub.anchorItem = anchor;
                if (!sub.opened)
                    parent.openChild(sub);
                // Quickshell 0.3.2 no carga los hijos de un DBusMenuItem al
                // abrir un QsMenuOpener; forzamos el layout una vez y otra en
                // el siguiente ciclo para cuando el backend responde tarde.
                if (typeof handle.updateLayout === "function") {
                    handle.updateLayout();
                    Qt.callLater(function() {
                        if (submenuLoader.item && submenuLoader.item.opened
                                && submenuLoader.item.menuHandle === handle)
                            handle.updateLayout();
                    });
                }
            }

            implicitWidth: 26
            implicitHeight: 26
            // Un icono recortado por maxWidth no debe seguir capturando
            // hover ni clics fuera de la cápsula: sólo los que caben enteros
            // (o todos en vertical / plegado) quedan activos.
            readonly property bool insideCapsule: root.vertical || root.collapsed
                || trayRow.x + trayItem.x >= -0.5
            // Siguen reservando su sitio para que la fila no salte; se
            // funden y encogen, de derecha a izquierda. Al terminar el
            // fundido desaparecen del todo (visible false): la fila deja de
            // desbordarse sobre los anillos y robarles el hover.
            enabled: !root.collapsed && trayItem.insideCapsule
            visible: !root.collapsed || opacity > 0.01
            opacity: root.collapsed ? 0 : 1
            scale: root.collapsed ? 0.7 : 1

            Behavior on opacity {
                NumberAnimation {
                    // Sin `delay` en Qt Quick: el escalón va en la
                    // duración, así el último icono de la fila se va antes.
                    duration: root.foldDuration - 140
                        + (rep.count - 1 - index) * 22
                    easing.type: Easing.OutQuart
                }
            }

            Behavior on scale {
                NumberAnimation {
                    // Sin `delay` en Qt Quick: el escalón va en la
                    // duración, así el último icono de la fila se va antes.
                    duration: root.foldDuration - 140
                        + (rep.count - 1 - index) * 22
                    easing.type: Easing.OutQuart
                }
            }
            // La cápsula ya es el fondo del grupo; el hover no debe pintar
            // otro bloque encima del icono seleccionado.
            color: "transparent"
            hoverBackground: false

            // SystemTrayItem.icon ya es una URL usable por Image
            // (image://qspixmap/... para pixmaps, image://icon/... para temas).
            IconImage {
                id: trayIcon
                anchors.centerIn: parent
                implicitSize: 16
                transformOrigin: Item.Center
                source: root.normalizeIcon(trayItem.modelData.icon)
                scale: trayHover.hovered ? 1.08 : 1.0

                Behavior on scale {
                    NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
                }

                // Sin tinte: las apps de la bandeja conservan su color original.
            }

            SequentialAnimation {
                id: trayWobble
                loops: 1

                NumberAnimation {
                    target: trayIcon
                    property: "rotation"
                    to: 12
                    duration: 90
                    easing.type: Easing.OutQuad
                }
                NumberAnimation {
                    target: trayIcon
                    property: "rotation"
                    to: -9
                    duration: 95
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: trayIcon
                    property: "rotation"
                    to: 6
                    duration: 85
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: trayIcon
                    property: "rotation"
                    to: -3
                    duration: 75
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: trayIcon
                    property: "rotation"
                    to: 0
                    duration: 85
                    easing.type: Easing.OutQuart
                }
                PauseAnimation { duration: 240 }
            }

            NumberAnimation {
                id: trayResetTilt
                target: trayIcon
                property: "rotation"
                to: 0
                duration: 120
                easing.type: Easing.OutQuart
            }

            // Mismo retardo que el tooltip de recursos. El cierre espera un
            // poco para que el puntero pueda pasar del icono a la burbuja.
            Timer {
                id: hoverOpenTimer
                interval: 350
                repeat: false
                onTriggered: {
                    if (root.collapsed || !trayHover.hovered
                            || !trayItem.modelData || !trayItem.modelData.hasMenu)
                        return;
                    trayItem.showTrayMenu();
                }
            }

            Timer {
                id: hoverCloseTimer
                interval: 250
                repeat: false
                onTriggered: {
                    if (trayHover.hovered || trayMenu.menuHovered
                            || submenu.menuHovered)
                        return;
                    if (trayMenu.opened)
                        trayItem.hideTrayMenu();
                }
            }

            HoverHandler {
                enabled: !HandheldMode.enabled && trayItem.insideCapsule
                id: trayHover

                onHoveredChanged: {
                    if (hovered) {
                        hoverCloseTimer.stop();
                        trayResetTilt.stop();
                        trayWobble.restart();
                        if (trayItem.modelData && trayItem.modelData.hasMenu)
                            hoverOpenTimer.restart();
                    } else {
                        hoverOpenTimer.stop();
                        trayWobble.stop();
                        trayResetTilt.start();
                        if (trayMenu.opened)
                            hoverCloseTimer.restart();
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: trayItem.insideCapsule
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                property bool menuWasOpenOnPress: false
                property bool longPressHandled: false

                onPressed: {
                    menuWasOpenOnPress = trayMenu.opened;
                    longPressHandled = false;
                }

                function toggleMenu() {
                    if (trayMenu.opened)
                        trayItem.hideTrayMenu();
                    else
                        trayItem.showTrayMenu();
                }

                // Pulsación larga en táctil: abre el menú de la bandeja (o
                // la acción secundaria si el icono no tiene menú).
                onPressAndHold: {
                    longPressHandled = true;
                    const tray = trayItem.modelData;
                    if (tray.hasMenu) {
                        if (!trayMenu.opened)
                            trayItem.showTrayMenu();
                    } else {
                        tray.secondaryActivate();
                    }
                }

                onClicked: function (mouse) {
                    if (root.collapsed)
                        return;
                    if (longPressHandled) {
                        longPressHandled = false;
                        return;
                    }

                    const tray = trayItem.modelData;

                    // Si el menú ya estaba abierto al pulsar, este clic debe
                    // cerrarlo, no reabrirlo. Especialmente cuando el popup
                    // perdió el foco al pulsar y ya se cerró solo.
                    if (menuWasOpenOnPress) {
                        menuWasOpenOnPress = false;
                        if (trayMenu.opened)
                            trayItem.hideTrayMenu();
                        return;
                    }

                    if (mouse.button === Qt.MiddleButton) {
                        tray.secondaryActivate();
                        return;
                    }
                    if (mouse.button === Qt.LeftButton && !tray.onlyMenu) {
                        tray.activate();
                        return;
                    }
                    if (tray.hasMenu) {
                        toggleMenu();
                        return;
                    }
                    tray.secondaryActivate();
                }

                onWheel: function (wheel) {
                    trayItem.modelData.scroll(wheel.angleDelta.y, false);
                }
            }

            Loader {
                id: trayMenuLoader
                // El ancla y el handle salen de propiedades explícitas del
                // Loader: dentro de un Component inline, `item` resolvería a
                // Loader.item (el propio TrayMenu) y no al delegado.
                readonly property Item trayAnchor: trayItem
                readonly property var trayHandle: trayItem.modelData
                    ? trayItem.modelData.menu : null
                active: trayItem.menuWanted
                sourceComponent: Component {
                    TrayMenu {
                        id: trayMenuRoot
                        menuHandle: trayMenuLoader.trayHandle
                        anchorItem: trayMenuLoader.trayAnchor
                        barScreen: root.barScreen
                        menuState: root.trayMenuState
                        menusAbove: root.menusAbove
                        vertical: root.vertical
                        barAtLeft: root.barAtLeft

                        onSubmenuRequested: function (handle, anchor) {
                            trayItem.requestSubmenu(handle, anchor);
                        }
                    }
                }
                onLoaded: {
                    if (!trayMenuLoader.item)
                        return;
                    // Se refuerza el ancla antes de abrir, sin depender de
                    // la resolución de ids del Component inline.
                    trayMenuLoader.item.anchorItem = trayItem;
                    if (!trayItem.menuWanted)
                        return;
                    if (!trayMenuLoader.item.menuHandle) {
                        Qt.callLater(function() {
                            if (!trayMenuLoader.item
                                    || (!trayMenuLoader.item.opened
                                        && !trayMenuLoader.item.closing))
                                trayItem.menuWanted = false;
                        });
                        return;
                    }
                    if (!trayMenuLoader.item.opened)
                        trayMenuLoader.item.open();
                }
            }

            // Un nivel de submenú (suficiente para Steam: Juegos → juego).
            // También se crea sólo cuando se pide; se abre a la izquierda
            // porque la bandeja vive a la derecha.
            Loader {
                id: submenuLoader
                readonly property Item trayAnchor: trayItem
                readonly property var trayParentMenu: trayMenuLoader.item
                active: trayItem.submenuWanted
                sourceComponent: Component {
                    TrayMenu {
                        id: submenuRoot
                        menuHandle: null
                        anchorItem: submenuLoader.trayAnchor
                        barScreen: root.barScreen
                        parentMenu: submenuLoader.trayParentMenu
                        menusAbove: root.menusAbove
                        vertical: root.vertical
                        barAtLeft: root.barAtLeft

                        onActivated: trayItem.hideTrayMenu()
                    }
                }
                onLoaded: {
                    if (!submenuLoader.item)
                        return;
                    submenuLoader.item.parentMenu = trayMenuLoader.item;
                    trayItem.openPendingSubmenu();
                }
            }

            Connections {
                target: trayMenuLoader.item
                function onMenuHoveredChanged() {
                    if (!trayMenuLoader.item)
                        return;
                    if (trayMenuLoader.item.menuHovered) {
                        hoverCloseTimer.stop();
                    } else if (!trayHover.hovered) {
                        hoverCloseTimer.restart();
                    }
                }
                function onOpenedChanged() {
                    if (trayMenuLoader.item && trayMenuLoader.item.opened)
                        trayItem.menuWanted = true;
                }
                function onClosingChanged() {
                    if (!trayMenuLoader.item
                            || trayMenuLoader.item.opened
                            || trayMenuLoader.item.closing)
                        return;
                    const child = submenuLoader.item;
                    if (!child || (!child.opened && !child.closing))
                        trayItem.menuWanted = false;
                }
            }

            Connections {
                target: submenuLoader.item
                function onMenuHoveredChanged() {
                    if (!submenuLoader.item)
                        return;
                    if (submenuLoader.item.menuHovered) {
                        hoverCloseTimer.stop();
                    } else if (!trayHover.hovered
                            && !(trayMenuLoader.item
                                && trayMenuLoader.item.menuHovered)) {
                        hoverCloseTimer.restart();
                    }
                }
                function onOpenedChanged() {
                    if (submenuLoader.item && submenuLoader.item.opened)
                        trayItem.submenuWanted = true;
                }
                function onClosingChanged() {
                    if (!submenuLoader.item
                            || submenuLoader.item.opened
                            || submenuLoader.item.closing)
                        return;
                    trayItem.submenuWanted = false;
                    trayItem.pendingSubmenuHandle = null;
                    trayItem.pendingSubmenuAnchor = null;
                    if (trayMenuLoader.item && !trayMenuLoader.item.opened
                            && !trayMenuLoader.item.closing)
                        trayItem.menuWanted = false;
                }
            }
        }
    }

        // Plegar/desplegar la bandeja. Vive en el borde derecho de la
        // cápsula: al plegarla, los iconos se van hacia la izquierda.
        HoverChip {
            id: toggle

            implicitWidth: root.vertical ? 26 : (root.collapsed ? 26 : 22)
            implicitHeight: 26
            color: "transparent"
            hoverBackground: false
            HoverHandler {
                enabled: !HandheldMode.enabled
                id: toggleHover
                cursorShape: Qt.PointingHandCursor
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.setCollapsed(!root.collapsed)
            }
        }

        }
    }

    // Chevron dibujado en vez del icono del tema: el glifo traía aire
    // asimétrico y al girarlo el trazo quedaba 2 px fuera del centro del
    // círculo. Va anclado a la cápsula (el propio círculo) y el trazo se
    // dibuja alrededor de su centro exacto.
    Shape {
        id: chevron
        readonly property real thickness: 1.8
        readonly property real halfWidth: (root.collapsed ? 5 : 4.5) / 2
        readonly property real halfHeight: (root.collapsed ? 9 : 8) / 2
        readonly property real centerX: width / 2
        readonly property real centerY: height / 2
        width: 26
        height: 26
        anchors.right: root.vertical ? undefined : capsule.right
        anchors.verticalCenter: root.vertical ? undefined : capsule.verticalCenter
        anchors.bottom: root.vertical ? capsule.bottom : undefined
        anchors.horizontalCenter: root.vertical ? capsule.horizontalCenter : undefined
        // El chevron comparte el centro real del HoverChip toggle, que vive
        // dentro de trayRow con su margen animado y, en horizontal, es más
        // estrecho (22 px) que el propio chevron (26 px).
        anchors.rightMargin: root.vertical ? 0
            : root.capsulePad * root.open
                + (toggle.width - chevron.width) / 2
        anchors.bottomMargin: root.vertical
            ? root.capsulePad * root.open
                + (toggle.height - chevron.height) / 2
            : 0
        preferredRendererType: Shape.CurveRenderer
        rotation: root.vertical
            ? (root.collapsed ? -90 : 90)
            : (root.collapsed ? 180 : 0)
        transformOrigin: Item.Center

        Behavior on rotation {
            NumberAnimation {
                duration: root.foldDuration - 80
                easing.type: Easing.OutQuart
            }
        }

        ShapePath {
            strokeWidth: chevron.thickness
            strokeColor: toggleHover.hovered
                ? Theme.iconTintHover
                : (root.collapsed ? Theme.iconTint : Theme.iconTintMuted)
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: chevron.centerX - chevron.halfWidth
            startY: chevron.centerY - chevron.halfHeight
            PathLine {
                x: chevron.centerX + chevron.halfWidth
                y: chevron.centerY
            }
            PathLine {
                x: chevron.centerX - chevron.halfWidth
                y: chevron.centerY + chevron.halfHeight
            }
        }
    }
}
