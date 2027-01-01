import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"
import "../appmenu"
import "../music"
import "../wallpaper"

// Menú secundario. Comparte el chrome del menú de apps pero es independiente:
// no tiene buscador y reúne las categorías del raíl (configs rápidas, barra y
// dock, calendario, música, fondos, monitor del sistema, escritorio KDE y
// configs de la shell).
PanelWindow {
    id: root

    required property var menuState
    // Pantalla que instancia este menú (la de su barra). Se pasa como
    // valor plano: la propiedad `screen` de la ventana se re-resuelve al
    // mapearse y, si `visible` depende de ella, Qt avisa de un ciclo.
    required property var menuScreen
    property var notificationHistory: null
    // Estado global de la shell (no molestar, mantener despierto).
    property var quickState: null

    // El tile de sesión pide el menú de energía: lo propaga a la barra.
    signal powerRequested()

    // Métricas del monitor del sistema: llegan desde la barra.
    property int cpuUsage: 0
    property int ramUsage: 0
    property int gpuUsage: 0
    property int swapUsage: 0
    property int networkUsage: 0
    property int temperature: 0
    property string cpuModel: ""
    property var metricSamples: []
    property var resources: null

    // Preferencia compartida entre la categoría Música, sus Configs y el
    // visualizador de fondo. La instancia vive en shell.qml para que siga
    // viva con el menú cerrado.
    property var musicSettings: null

    readonly property bool opened: menuState ? menuState.opened : false
    // El Loader de la barra monta esta ventana al abrir. Sin `armed` nacería
    // ya con `active` en true y los Behavior de entrada no tendrían ninguna
    // transición que animar; se enciende un turno después del montaje.
    property bool armed: false
    readonly property bool active: armed && opened
        && menuState.activeScreen === root.menuScreen
    property bool closing: false

    Component.onCompleted: {
        Qt.callLater(function() {
            root.armed = true;
            // Si la ventana se monta ya abierta, onOpenedChanged no dispara:
            // se aplica aquí el ajuste inicial que haría esa señal.
            if (root.opened && root.category === "calendario"
                    && panelLoader.item
                    && typeof panelLoader.item.resetToToday === "function")
                panelLoader.item.resetToToday();
        });
        if (!root.opened && root.menuState && root.menuState.closing) {
            // Montado cuando el estado global ya está cerrando: retener el
            // fundido y completar el cierre para no dejar la ventana viva.
            root.closing = true;
            closeTimer.restart();
        }
    }
    property bool overlayOpen: false
    // Panel de Configs rápidas cargado (si la categoría activa es la suya):
    // Escape debe cerrar antes su menú flotante que todo el submenú.
    readonly property var quickPanel: root.category === "rapidas"
        ? panelLoader.item : null

    readonly property int animDuration: 220
    // Lenguaje unificado de apertura/cierre (ver tests/test_menus_animacion.py).
    readonly property int animOpen: 260
    readonly property int animClose: 170
    readonly property int cardWidth: {
        const vw = root.menuScreen ? root.menuScreen.width : 1920;
        const limit = Math.max(280, vw - 16);
        if (HandheldMode.enabled)
            return Math.min(limit, Math.max(280, Math.round(vw * 0.94)));
        return Math.min(800, limit,
            Math.max(Math.min(620, limit), Math.round(vw * 0.55)));
    }
    readonly property int cardHeight: {
        const vh = root.menuScreen ? root.menuScreen.height : 1080;
        const limit = Math.max(360, vh - 16);
        if (HandheldMode.enabled)
            return Math.min(limit, Math.max(360, Math.round(vh * 0.92)));
        return Math.min(550, limit,
            Math.max(Math.min(430, limit), Math.round(vh * 0.70)));
    }
    readonly property bool touchLayout: HandheldMode.enabled
    readonly property int railWidth: HandheldMode.enabled ? 84 : 60
    readonly property int railInset: 8
    readonly property int contentSideMargin: root.touchLayout ? 14 : 20
    readonly property int contentVerticalMargin: root.touchLayout ? 14 : 18
    // Radio de la tarjeta: 24 en kabuto (16 + 8), 22 en Liquid Glass
    // (14 + 8) y 0 en los perfiles rectos (Dotsquared, Retro).
    readonly property int cardRadius: Theme.roundness === 0 ? 0 : Theme.roundness + 8
    readonly property string category: menuState ? menuState.category : "calendario"

    readonly property var baseCategories: [
        { key: "rapidas", icon: "sliders",
          theme: ({ icon: "preferences-system" }), label: "Configs rápidas" },
        { key: "barra-dock", icon: "layout",
          theme: ({ icon: "preferences-desktop-display" }), label: "Barra y dock" },
        { key: "calendario", icon: "calendar",
          theme: ({ icon: "notifications" }), label: "Calendario" },
        { key: "musica", icon: "music",
          theme: ({ icon: "audio" }), label: "Música" },
        { key: "audio", icon: "volume-high",
          theme: ({ icon: "audio-volume-high" }), label: "Audio" },
        { key: "fondos", icon: "wallpaper",
          theme: ({ icon: "preferences-desktop-wallpaper" }), label: "Fondos" },
        { key: "sistema", icon: "monitor",
          theme: ({ icon: "utilities-system-monitor" }), label: "Monitor del sistema" },
        { key: "escritorio", icon: "window",
          theme: ({ icon: "preferences-desktop-theme" }), label: "Escritorio KDE" },
        { key: "atajos", icon: "keyboard",
          theme: ({ icon: "preferences-desktop-keyboard" }), label: "Atajos y gestos" },
        { key: "configs", glyph: "兜", label: "Configs de Kabuto Shell" }
    ]

    readonly property var categories: baseCategories

    function close() {
        VirtualKeyboard.hide();
        if (root.menuState)
            root.menuState.close();
    }

    function closeQuickMenus() {
        if (!root.quickPanel || !root.quickPanel.anyMenuOpen
                || typeof root.quickPanel.closeMenus !== "function")
            return false;
        return root.quickPanel.closeMenus();
    }

    function openNotificationApp(entry) {
        if (!entry || entry.length === 0)
            return;
        // kabuto-wm open-app valida el id y resuelve el .desktop en las
        // rutas de aplicaciones; lanzarlo por Process lo mantiene
        // desacoplado de la vida del menú.
        openAppProc.command = ["kabuto-wm", "open-app", entry];
        openAppProc.running = true;
        root.close();
    }

    // La ventana vive solo mientras el menu esta abierto o cerrando (ver
    // Bar.qml): se mapea solo en la pantalla que lo abrio.
    visible: (root.opened || root.closing
        || (root.menuState && root.menuState.closing))
        && root.menuState
        && root.menuState.activeScreen === root.menuScreen
    anchors { top: true; left: true; right: true; bottom: true }
    // En Barra y dock el panel deja pasar el puntero fuera de la tarjeta
    // para poder arrastrar los módulos de la barra con el editor abierto;
    // el resto de categorías mantiene el cierre al pulsar fuera.
    mask: Region {
        item: root.category === "barra-dock" ? card : root.contentItem
    }
    exclusiveZone: -2
    aboveWindows: true
    focusable: root.active
    color: "transparent"
    // Configs se dibuja en Top (AboveLayer), no en Overlay: esa capa queda
    // reservada para barra, dock, notch y el teclado virtual.
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: root.active
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None
    // Scope reconocido por KWin: "utility" queda fuera del WindowHeap del
    // efecto Overview (máscara 0 en WindowFilterModel) sin caer en
    // Notification, que KWin 6.7 desliza con el efecto slidingnotifications
    // al mapear y desmapear. La capa Top queda por encima de las ventanas
    // normales y por debajo de barra/dock/notch (Overlay) y del teclado; en
    // KWin el namespace es metadato de la capa y en niri no cambia nada.
    WlrLayershell.namespace: "utility"

    onOpenedChanged: {
        if (root.opened) {
            root.closing = false;
            closeTimer.stop();
            if (root.category === "calendario" && panelLoader.item && typeof panelLoader.item.resetToToday === "function")
                panelLoader.item.resetToToday();
        } else {
            root.closing = true;
            VirtualKeyboard.hide();
            closeTimer.restart();
        }
    }

    onActiveChanged: if (!root.active)
        VirtualKeyboard.hide();

    onCategoryChanged: {
        // Un diálogo modal dentro de la categoría anterior no puede dejar
        // bloqueado el Escape del menú al destruirse su panel.
        root.overlayOpen = false;
        VirtualKeyboard.hide();
    }

    Timer {
        id: closeTimer
        interval: root.animClose + 20
        onTriggered: {
            root.closing = false;
            if (root.menuState
                    && typeof root.menuState.finishClose === "function")
                root.menuState.finishClose();
        }
    }

    // Cierra primero el overlay interno que tenga el foco (por ejemplo un
    // DropdownChoice abierto o el menú «En la barra»): el Shortcut de ventana
    // se procesa antes que las teclas del ítem enfocado y, sin esto, Escape
    // cerraba todo el menú secundario perdiendo la categoría.
    function closeInnerOverlay() {
        const focused = root.Window.activeFocusItem;
        if (focused && focused.open === true) {
            focused.open = false;
            return true;
        }
        const panel = panelLoader.item;
        if (panel && panel.overlayOpen === true
                && typeof panel.closeOverlay === "function") {
            panel.closeOverlay();
            return true;
        }
        return false;
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.active && !root.overlayOpen
        onActivated: {
            if (root.closeInnerOverlay())
                return;
            if (root.closeQuickMenus())
                return;
            root.close();
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: VirtualKeyboard.hide()
        onClicked: root.close()
    }

    // Observador pasivo: cualquier toque fuera del campo activo oculta el
    // teclado sin robar el evento al control pulsado.
    PointHandler {
        onActiveChanged: {
            if (active)
                VirtualKeyboard.notePointerPress(
                    point.scenePosition.x, point.scenePosition.y);
        }
    }

    Item {
        id: card
        anchors.centerIn: parent
        width: root.cardWidth
        height: root.cardHeight
        // Aparición y cierre en fundido, sin desplazamiento vertical ni pop
        // de escala: el menú no debe subir desde abajo.
        opacity: root.active ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: root.active ? 200 : root.animClose
                easing.type: Easing.OutQuart
            }
        }

        Item {
            id: cardBounds
            anchors.fill: parent
        }

        StyledSurface {
            id: cardSurface
            anchors.fill: parent
            variant: "popup"
            radius: root.cardRadius
            layer.enabled: true
            layer.effect: MultiEffect {
                id: cardFx
                blurMax: 16
                shadowEnabled: true
                shadowColor: Theme.shadowColor
                shadowOpacity: 0.38
                shadowBlur: 0.5
                shadowScale: 0.97
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 16
            }
        }

        // ── Fondo ambiental de Música ──────────────────────────────────
        // Vive en la tarjeta, no en MusicPanel: el panel sólo ocupa el
        // área de contenido y el fondo se cortaba en el rail y los
        // márgenes. Se recorta al radio de la tarjeta y se desvanece al
        // cambiar de categoría. En compacto se mantiene como resplandor
        // central detrás del álbum y de las barras.
        ClippingRectangle {
            id: musicAmbient
            anchors.fill: parent
            // Radio de la tarjeta del perfil (kabuto: radius: 24; rectos: 0).
            radius: root.cardRadius
            color: "transparent"
            readonly property bool compactAmbient: root.category === "musica"
                && panelLoader.item && panelLoader.item.compact
            opacity: root.category === "musica"
                && (root.active || root.closing)
                && panelLoader.item
                && panelLoader.item.ambientActive ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: root.animOpen
                    easing.type: Easing.OutQuart
                }
            }

            // El fundido cruzado evita que el fondo salte de golpe al
            // cambiar de pista; se desenfoca ya compuesto.
            CrossfadeImage {
                id: musicAmbientImage
                anchors.fill: parent
                anchors.margins: -80
                source: root.category === "musica" && panelLoader.item
                    && (root.active || root.closing)
                    ? panelLoader.item.ambientSource : ""
                decodeSize: 320
                duration: 520
                opacity: Theme.lightSurface
                    ? (musicAmbient.compactAmbient ? 0.20 : 0.14)
                    : (musicAmbient.compactAmbient ? 0.72 : 0.55)
                layer.enabled: musicAmbient.opacity > 0
                layer.effect: MultiEffect {
                    // Presupuesto dentro del rango documentado de Qt
                    // (blurMax 2..64): 110 disparaba lookups por píxel en
                    // toda la tarjeta. blurMultiplier extiende el radio
                    // efectivo sin más taps (misma regla de MultiEffect).
                    // autoPaddingEnabled:false: el margen -80 ya sobra
                    // (radio efectivo ~48) y ClippingRectangle recorta
                    // al radio de la tarjeta, sin crecer el layer.
                    autoPaddingEnabled: false
                    blurEnabled: true
                    blur: 1.0
                    blurMax: 48
                    blurMultiplier: 1.0
                    saturation: 0.35
                }
            }

            // Modo normal: oscurecido hacia la derecha para que la letra
            // flotante se lea sobre el fondo.
            Rectangle {
                anchors.fill: parent
                visible: !musicAmbient.compactAmbient
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop {
                        position: 0.0
                        color: Qt.alpha(Theme.surface,
                            Theme.lightSurface ? 0.0 : 0.12)
                    }
                    GradientStop {
                        position: 0.42
                        color: Qt.alpha(Theme.surface,
                            Theme.lightSurface ? 0.55 : 0.28)
                    }
                    GradientStop {
                        position: 1.0
                        color: Qt.alpha(Theme.surface,
                            Theme.lightSurface ? 1.0 : 0.92)
                    }
                }
            }

            // Modo compacto: mismo resplandor ambiental, pero simétrico y
            // oscurecido hacia los bordes; el centro queda iluminado tras
            // la carátula y las barras.
            Rectangle {
                anchors.fill: parent
                visible: musicAmbient.compactAmbient
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop {
                        position: 0.0
                        color: Qt.alpha(Theme.surface,
                            Theme.lightSurface ? 0.72 : 0.86)
                    }
                    GradientStop {
                        position: 0.24
                        color: Qt.alpha(Theme.surface,
                            Theme.lightSurface ? 0.22 : 0.20)
                    }
                    GradientStop {
                        position: 0.5
                        color: Qt.alpha(Theme.surface, 0.0)
                    }
                    GradientStop {
                        position: 0.76
                        color: Qt.alpha(Theme.surface,
                            Theme.lightSurface ? 0.22 : 0.20)
                    }
                    GradientStop {
                        position: 1.0
                        color: Qt.alpha(Theme.surface,
                            Theme.lightSurface ? 0.72 : 0.86)
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: musicAmbient.compactAmbient
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop {
                        position: 0.0
                        color: Qt.alpha(Theme.surface,
                            Theme.lightSurface ? 0.42 : 0.52)
                    }
                    GradientStop {
                        position: 0.28
                        color: Qt.alpha(Theme.surface, 0.0)
                    }
                    GradientStop {
                        position: 0.68
                        color: Qt.alpha(Theme.surface, 0.0)
                    }
                    GradientStop {
                        position: 1.0
                        color: Qt.alpha(Theme.surface,
                            Theme.lightSurface ? 0.65 : 0.78)
                    }
                }
            }
        }

        // El borde de la tarjeta queda encima del fondo ambiental.
        Rectangle {
            anchors.fill: parent
            radius: root.cardRadius
            color: "transparent"
            border.width: 1
            border.color: Theme.m3OutlineVariant
            opacity: musicAmbient.opacity
        }

        // Evita que un clic en el fondo de la tarjeta cierre el menú.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: VirtualKeyboard.hide()
            onClicked: {}
        }

        StyledSurface {
            id: rail
            x: root.railInset
            y: root.railInset
            width: root.railWidth - 2 * root.railInset
            height: parent.height - 2 * root.railInset
            variant: "rail"
            radius: Theme.roundness === 0 ? 0 : Theme.radius + 2

            Column {
                anchors {
                    top: parent.top
                    topMargin: root.touchLayout ? 10 : 12
                    horizontalCenter: parent.horizontalCenter
                }
                spacing: HandheldMode.enabled ? 6 : 3

                Repeater {
                    model: root.categories
                    delegate: RailButton {
                        icon: modelData.icon || ""
                        fallbackIcon: modelData.theme && modelData.theme.icon
                            ? modelData.theme.icon : ""
                        glyph: modelData.glyph || ""
                        label: modelData.label || ""
                        selected: root.category === modelData.key
                        onActivated: {
                            if (root.menuState)
                                root.menuState.category = modelData.key;
                        }

                        // Rail en cascada: los botones desfazan 45 ms; al cerrar
                        // el desfase vale cero.
                        opacity: root.active ? 1 : 0
                        Behavior on opacity {
                            SequentialAnimation {
                                PauseAnimation {
                                    duration: root.active ? index * 45 : 0
                                }
                                NumberAnimation {
                                    duration: root.active ? root.animOpen : root.animClose
                                    easing.type: Easing.OutQuart
                                }
                            }
                        }
                    }
                }
            }

            // Cierre táctil dedicado en el raíl: siempre accesible sin
            // depender de la franja exterior de la tarjeta.
            Item {
                id: railCloseButton
                visible: root.touchLayout
                anchors {
                    bottom: parent.bottom
                    bottomMargin: 8
                    horizontalCenter: parent.horizontalCenter
                }
                width: 48
                height: 48

                StyledSurface {
                    anchors.fill: parent
                    radius: 12
                    variant: closeRailHover.hovered ? "focus" : "chip"
                    showBorder: false
                }

                LineIcon {
                    anchors.centerIn: parent
                    name: "close"
                    size: 22
                    color: Theme.iconTintMuted
                }

                HoverHandler {
                    enabled: !HandheldMode.enabled
                    id: closeRailHover
                    cursorShape: Qt.PointingHandCursor
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.close()
                }
            }
        }

        Item {
            id: contentArea
            anchors {
                left: rail.right
                right: parent.right
                top: parent.top
                bottom: parent.bottom
                leftMargin: root.contentSideMargin + root.railInset
                rightMargin: root.contentSideMargin
                topMargin: root.contentVerticalMargin
                bottomMargin: root.contentVerticalMargin
            }

            Loader {
                id: panelLoader
                objectName: "panelLoader"
                anchors.fill: parent
                // El panel acompaña a la tarjeta con su propio fundido, sin
                // deslizarse desde abajo; al cambiar de sección el contenido
                // ya está asentado.
                opacity: root.active ? 1 : 0
                Behavior on opacity {
                    NumberAnimation {
                        duration: root.active ? root.animOpen : root.animClose
                        easing.type: Easing.OutQuart
                    }
                }
                sourceComponent: {
                    if (root.category === "rapidas")
                        return quickComponent;
                    if (root.category === "barra-dock")
                        return barDockComponent;
                    if (root.category === "escritorio")
                        return desktopConfigsComponent;
                    if (root.category === "configs")
                        return configComponent;
                    if (root.category === "musica")
                        return musicComponent;
                    if (root.category === "audio")
                        return audioComponent;
                    if (root.category === "fondos")
                        return wallpaperComponent;
                    if (root.category === "sistema")
                        return systemComponent;
                    if (root.category === "atajos")
                        return shortcutsComponent;
                    return calendarComponent;
                }
            }

            Component {
                id: quickComponent
                QuickSettingsPanel {
                    anchors.fill: parent
                    quickState: root.quickState
                    musicSettings: root.musicSettings
                    active: root.active
                    cpuUsage: root.cpuUsage
                    ramUsage: root.ramUsage
                    gpuUsage: root.gpuUsage
                    swapUsage: root.swapUsage
                    networkUsage: root.networkUsage
                    temperature: root.temperature
                    onPowerRequested: root.powerRequested()
                }
            }

            Component {
                id: barDockComponent
                BarDockPanel {
                    anchors.fill: parent
                    onCloseRequested: root.close()
                }
            }

            Component {
                id: desktopConfigsComponent
                DesktopConfigsPanel {
                    anchors.fill: parent
                }
            }

            Component {
                id: calendarComponent
                CalendarPanel {
                    anchors.fill: parent
                    active: root.active
                    notificationHistory: root.notificationHistory
                    quickState: root.quickState
                    onNotificationActivated: (entry) =>
                        root.openNotificationApp(entry)
                    onOverlayChanged: (open) => root.overlayOpen = open
                }
            }

            Component {
                id: musicComponent
                MusicPanel {
                    anchors.fill: parent
                    musicSettings: root.musicSettings
                    active: root.active
                }
            }

            Component {
                id: audioComponent
                AudioPanel {
                    anchors.fill: parent
                }
            }

            Component {
                id: wallpaperComponent
                WallpaperPanel {
                    anchors.fill: parent
                }
            }

            Component {
                id: systemComponent
                SystemMonitorPanel {
                    anchors.fill: parent
                    cpu: root.cpuUsage
                    ram: root.ramUsage
                    gpu: root.gpuUsage
                    swap: root.swapUsage
                    network: root.networkUsage
                    temperature: root.temperature
                    cpuModel: root.cpuModel
                    samples: root.metricSamples
                    resources: root.resources
                }
            }

            Component {
                id: shortcutsComponent
                ShortcutPanel {
                    anchors.fill: parent
                }
            }

            Component {
                id: configComponent
                ShellConfigPanel {
                    anchors.fill: parent
                    musicSettings: root.musicSettings
                    onOpenBarDockRequested: {
                        if (root.menuState)
                            root.menuState.category = "barra-dock";
                    }
                }
            }
        }
    }

    Process {
        id: openAppProc
    }
}
