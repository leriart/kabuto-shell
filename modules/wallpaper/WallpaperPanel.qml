import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"
import "../icons"
import "../secondmenu"
import "WallpaperLogic.js" as WallpaperLogic

/*
  Panel de fondos de pantalla de Kabuto Shell.

  Se carga como componente dentro del Loader del menú secundario con
  anchors.fill: parent. Tiene su propio Flickable porque el panel del menú no
  hace scroll; las tarjetas crecen por implicitHeight y todo el color sale de
  Theme. Permite activar el motor propio, elegir el esquema de color del
  fondo, la transición, la duración, el zoom lento y un fondo de la galería,
  o volver al wallpaper de KDE.

  Los bloques (Galería, Ajustes del motor y Fondos online) se separan en
  pestañas superiores para aligerar el panel; Galería va primero y es la
  sección por defecto porque es lo más usado.
*/
Item {
    id: root

    property alias contentY: flick.contentY

    // La rueda se captura aquí, por encima del Flickable interior, y se
    // bloquea antes de que la procese: en Wayland táctil el Flickable tiende
    // a devolver la vista al inicio del gesto si recibe pixelDelta.
    WheelHandler {
        blocking: true
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(event) {
            const angle = event.angleDelta ? event.angleDelta.y : 0;
            const pixel = event.pixelDelta ? event.pixelDelta.y : 0;
            // Con un desplegable abierto la rueda mueve su lista, no el panel
            // de detrás (el handler raíz bloquea al hijo).
            if (schemeDropdown.open) {
                schemeDropdown.scrollByWheel(angle !== 0 ? angle : pixel);
                event.accepted = true;
                return;
            }
            if (fillModeDropdown.open) {
                fillModeDropdown.scrollByWheel(angle !== 0 ? angle : pixel);
                event.accepted = true;
                return;
            }
            const maxY = Math.max(0, flick.contentHeight - flick.height);
            if (maxY <= 0) {
                event.accepted = false;
                return;
            }
            const delta = angle !== 0 ? (angle / 120) * 88 : pixel;
            if (delta === 0) {
                event.accepted = true;
                return;
            }
            if (typeof flick.cancelFlick === "function")
                flick.cancelFlick();
            root.contentY = Math.max(0, Math.min(maxY, root.contentY - delta));
            event.accepted = true;
        }
    }

    property string section: "galeria"
    readonly property var sectionRows: [
        { key: "galeria", label: "Galería" },
        { key: "ajustes", label: "Ajustes" },
        { key: "online", label: "Online" }
    ]

    property string filter: "all"
    // Carga incremental de la galería: evita instanciar cientos de imágenes
    // de golpe al abrir el panel. 24 es una pantalla holgada de 4 columnas.
    property int galleryLimit: 24
    readonly property var shownWallpapers:
        root.visibleWallpapers.slice(0, root.galleryLimit)

    onFilterChanged: root.galleryLimit = 24
    onSectionChanged: root.contentY = 0

    readonly property bool touchUi: HandheldMode.enabled
    // Ancho interior real de las tarjetas (ConfigCard usa 16/18 px por lado).
    readonly property int innerWidth: Math.max(0,
        root.width - (root.touchUi ? 36 : 32))
    readonly property int onlineColumns: root.innerWidth >= 520 ? 2 : 1
    readonly property var onlineSourceOptions: [
        { key: "wallhaven", label: "Wallhaven" },
        { key: "motionbgs", label: "MotionBGs" }
    ]
    readonly property var onlineQualityOptions: [
        { key: "best", label: "Mejor (4K/HD)" },
        { key: "light", label: "Ligero (HD)" }
    ]

    readonly property var schemeOptions: [
        {
            key: "scheme-tonal-spot",
            label: "Tonal Spot",
            note: "Acento equilibrado con superficies neutras, el Material 3 clásico."
        },
        {
            key: "scheme-vibrant",
            label: "Vibrante",
            note: "Colores más saturados y vivos a partir del fondo."
        },
        {
            key: "scheme-expressive",
            label: "Expresivo",
            note: "Mezcla atrevida de tonos primarios y terciarios."
        },
        {
            key: "scheme-content",
            label: "Contenido",
            note: "La paleta sigue los colores dominantes de la imagen."
        },
        {
            key: "scheme-fidelity",
            label: "Fidelidad",
            note: "Conserva el color original del fondo con matices suaves."
        },
        {
            key: "scheme-neutral",
            label: "Neutral",
            note: "Superficies casi grises con un acento discreto."
        },
        {
            key: "scheme-monochrome",
            label: "Monocromo",
            note: "Un solo tono para toda la interfaz."
        },
        {
            key: "scheme-rainbow",
            label: "Arcoíris",
            note: "Más variedad de tonos derivados del fondo."
        },
        {
            key: "scheme-fruit-salad",
            label: "Ensalada de frutas",
            note: "Colores juguetones y contrastados."
        }
    ]

    readonly property var fillModeOptions: {
        const modes = WallpaperLogic.fillModes();
        const options = [];
        for (let i = 0; i < modes.length; ++i) {
            const key = modes[i];
            options.push({
                key: key,
                label: WallpaperLogic.fillModeLabel(key)
            });
        }
        return options;
    }

    readonly property var transitionOptions: [
        { key: "fade", label: "Fundido" },
        { key: "zoom", label: "Zoom" },
        { key: "slide", label: "Deslizamiento" }
    ]

    readonly property var rotationOrderOptions: [
        { key: "random", label: "Aleatorio" },
        { key: "sequential", label: "En orden" }
    ]

    readonly property var filterOptions: [
        { key: "all", label: "Todos" },
        { key: "image", label: "Fijos" },
        { key: "animated", label: "Animados" },
        { key: "video", label: "Vídeos" },
        { key: "favorites", label: "Favoritos" }
    ]

    readonly property int galleryColumns: Math.max(2, Math.min(4,
        Math.floor((root.innerWidth + 8) / 132)))

    readonly property var favorites: WallpaperSettings.favorites || []

    readonly property string foldersText: {
        const folders = WallpaperSettings.folders || [];
        return folders.length > 0
            ? folders.join(" · ")
            : "sin carpetas configuradas";
    }

    readonly property string engineStatus:
        WallpaperSettings.enabled && WallpaperSettings.current !== ""
            ? "Motor de Kabuto · " + root.currentWallpaperName()
            : "Fondo de KDE"

    readonly property var visibleWallpapers: {
        const all = WallpaperSettings.wallpapers || [];
        if (root.filter === "all")
            return all;
        const favorites = root.favorites;
        const out = [];
        for (let i = 0; i < all.length; ++i) {
            const item = all[i];
            if (!item)
                continue;
            if (root.filter === "favorites") {
                if (favorites.indexOf(String(item.path || "")) !== -1)
                    out.push(item);
                continue;
            }
            const kind = WallpaperLogic.normalizeKind(item.kind, item.path);
            if (kind === root.filter
                    || (root.filter === "animated" && kind === "video"))
                out.push(item);
        }
        return out;
    }

    function currentWallpaperName() {
        const current = String(WallpaperSettings.current || "");
        if (current.length === 0)
            return "Sin fondo";
        const all = WallpaperSettings.wallpapers || [];
        for (let i = 0; i < all.length; ++i) {
            const item = all[i];
            if (item && item.path === current && item.name)
                return String(item.name);
        }
        const base = WallpaperLogic.baseName(current);
        const dot = base.lastIndexOf(".");
        return dot > 0 ? base.slice(0, dot) : base;
    }

    function schemeNote(key) {
        for (let i = 0; i < root.schemeOptions.length; ++i) {
            if (root.schemeOptions[i].key === key)
                return root.schemeOptions[i].note;
        }
        return "";
    }

    function fillModeNote(key) {
        const mode = WallpaperLogic.normalizeFillMode(key);
        if (mode === "fit")
            return "Muestra la imagen completa con márgenes si hace falta.";
        if (mode === "stretch")
            return "Estira la imagen hasta ocupar toda la pantalla.";
        if (mode === "tile")
            return "Repite la imagen en mosaico conservando su tamaño.";
        if (mode === "pad")
            return "Centra la imagen y rellena el resto con el fondo del tema.";
        return "Llena la pantalla recortando los bordes que sobran.";
    }

    function countFor(filterKey) {
        const all = WallpaperSettings.wallpapers || [];
        if (filterKey === "all")
            return all.length;
        const favorites = root.favorites;
        let count = 0;
        for (let i = 0; i < all.length; ++i) {
            const item = all[i];
            if (!item)
                continue;
            if (filterKey === "favorites") {
                if (favorites.indexOf(String(item.path || "")) !== -1)
                    ++count;
                continue;
            }
            const kind = WallpaperLogic.normalizeKind(item.kind, item.path);
            if (kind === filterKey
                    || (filterKey === "animated" && kind === "video"))
                ++count;
        }
        return count;
    }

    Component.onCompleted: {
        // Carga perezosa: asegura el catálogo al abrir el panel, sin lanzar
        // escaneos en el arranque ni en cada guardado de ajustes.
        WallpaperSettings.ensureCatalog();
    }

    Flickable {
        id: flick

        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: body.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height

    Column {
        id: body

        width: root.width
        spacing: 10

        // ── Cabecera ───────────────────────────────────────────────────
        RowLayout {
            width: parent.width
            height: root.touchUi ? 56 : 44
            spacing: 10

            LineIcon {
                name: "wallpaper"
                size: 24
                color: Theme.m3Primary
                Layout.alignment: Qt.AlignVCenter
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: "Fondos de pantalla"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: root.engineStatus
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }

            StyledSurface {
                id: kdeButton

                readonly property bool available: WallpaperSettings.enabled
                Layout.preferredWidth: kdeLabel.implicitWidth
                    + (root.touchUi ? 32 : 24)
                Layout.preferredHeight: root.touchUi ? 46 : 38
                radius: Theme.radius
                variant: kdeMouse.containsMouse ? "focus" : "chip"
                showBorder: false

                Text {
                    id: kdeLabel

                    anchors.centerIn: parent
                    text: "Usar fondo de KDE"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 13 : 11
                    font.weight: Font.DemiBold
                }

                ActionButton {
                    id: kdeMouse

                    anchors.fill: parent
                    label: "Usar fondo de KDE"
                    description: "Deja que KDE Plasma gestione el fondo de pantalla"
                    hoverEnabled: !HandheldMode.enabled
                    focusRadius: parent.radius
                    onClicked: WallpaperSettings.clearToKde()
                }
            }

            StyledSurface {
                id: refreshButton

                Layout.preferredWidth: Math.max(refreshLabel.implicitWidth,
                    refreshWidest.width) + (root.touchUi ? 32 : 24)
                Layout.preferredHeight: root.touchUi ? 46 : 38
                radius: Theme.radius
                variant: refreshMouse.containsMouse ? "focus" : "chip"
                showBorder: false

                TextMetrics {
                    id: refreshWidest
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 13 : 11
                    font.weight: Font.DemiBold
                    text: "Recargando…"
                }

                Text {
                    id: refreshLabel

                    anchors.centerIn: parent
                    text: WallpaperSettings.scanning
                        ? "Recargando…" : "Recargar"
                    color: WallpaperSettings.scanning
                        ? Theme.textDim : Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 13 : 11
                    font.weight: Font.DemiBold
                }

                ActionButton {
                    id: refreshMouse

                    anchors.fill: parent
                    enabled: !WallpaperSettings.scanning
                    hoverEnabled: !HandheldMode.enabled
                    label: WallpaperSettings.scanning
                        ? "Recargando fondos" : "Recargar fondos"
                    description: "Vuelve a escanear las carpetas de fondos"
                    focusRadius: parent.radius
                    onClicked: WallpaperSettings.refresh()
                }
            }
        }

        // ── Pestañas de sección ────────────────────────────────────────
        // SegmentedChoice ya se adapta al modo táctil (52 px) y al normal
        // (44 px); ocupa el ancho completo bajo la cabecera.
        SegmentedChoice {
            id: sectionTabs

            width: body.width
            options: root.sectionRows
            value: root.section
            onPicked: (key) => root.section = key
        }

        // ── Ajustes del motor ──────────────────────────────────────────
        ConfigCard {
            id: settingsCard

            width: body.width
            visible: root.section === "ajustes"
            // Los desplegables de encaje y esquema flotan por encima de la
            // galería cuando están abiertos.
            z: (schemeDropdown.open || fillModeDropdown.open) ? 20 : 0
            title: "Ajustes de fondos"
            subtitle: "Motor propio, transición y paleta"
            iconKind: "wallpaper"
            contentSpacing: 8

            SettingSwitch {
                Layout.fillWidth: true
                label: "Usar motor de Kabuto"
                note: "En Plasma aplica el fondo con el plugin de Kabuto."
                value: WallpaperSettings.enabled
                onToggled: WallpaperSettings.setEnabled(
                    !WallpaperSettings.enabled)
            }

            Text {
                Layout.fillWidth: true
                visible: WallpaperSettings.kdeSyncRunning
                    || WallpaperSettings.kdeSyncError !== ""
                text: WallpaperSettings.kdeSyncError !== ""
                    ? "No se pudo aplicar el fondo en KDE: "
                        + WallpaperSettings.kdeSyncError
                    : "Aplicando fondo en KDE…"
                color: WallpaperSettings.kdeSyncError !== ""
                    ? Theme.m3Error : Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: WallpaperSettings.lastSaveError !== ""
                text: "No se pudo guardar la configuración de fondos: "
                    + WallpaperSettings.lastSaveError
                color: Theme.m3Error
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            SettingSwitch {
                Layout.fillWidth: true
                label: "Colores del fondo"
                note: "Extrae una paleta Material 3 con matugen; sólo con el motor activo."
                value: WallpaperSettings.colorsFromWallpaper
                onToggled: WallpaperSettings.setColorsFromWallpaper(
                    !WallpaperSettings.colorsFromWallpaper)
            }

            RowLayout {
                id: fillModeRow

                Layout.fillWidth: true
                spacing: 8
                // Igual que el esquema: la fila y su lista se elevan sobre los
                // controles siguientes cuando el desplegable está abierto.
                z: fillModeDropdown.open ? 40 : 0

                Text {
                    text: "Encaje"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    Layout.preferredWidth: 108
                    elide: Text.ElideRight
                }

                DropdownChoice {
                    id: fillModeDropdown

                    Layout.fillWidth: true
                    options: root.fillModeOptions
                    value: WallpaperSettings.fillMode
                    placeholder: "Encaje"
                    onPicked: (key) => WallpaperSettings.setFillMode(key)
                }
            }

            Text {
                Layout.fillWidth: true
                text: root.fillModeNote(WallpaperSettings.fillMode)
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            RowLayout {
                id: schemeRow

                Layout.fillWidth: true
                spacing: 8
                // La fila entera se eleva: la lista del desplegable vive
                // dentro de este RowLayout y debe quedar por encima de los
                // controles siguientes (Transición, Duración, Zoom…).
                z: schemeDropdown.open ? 40 : 0

                Text {
                    text: "Esquema de color"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    Layout.preferredWidth: 108
                    elide: Text.ElideRight
                }

                DropdownChoice {
                    id: schemeDropdown

                    Layout.fillWidth: true
                    options: root.schemeOptions
                    value: WallpaperSettings.scheme
                    placeholder: "Esquema"
                    // Se respeta el máximo de 6 filas visibles del
                    // componente; los 9 esquemas se recorren con rueda o
                    // flechas y el alto se adapta al hueco del panel.
                    onPicked: (key) => WallpaperSettings.setScheme(key)
                }
            }

            Text {
                Layout.fillWidth: true
                text: root.schemeNote(WallpaperSettings.scheme)
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                text: "Transición"
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }

            SegmentedChoice {
                Layout.fillWidth: true
                options: root.transitionOptions
                value: WallpaperSettings.transition
                onPicked: (key) => WallpaperSettings.setTransition(key)
            }

            SettingSlider {
                Layout.fillWidth: true
                label: "Duración"
                value: WallpaperSettings.transitionMs
                from: 200
                to: 1500
                step: 50
                suffix: " ms"
                onCommitted: (value) =>
                    WallpaperSettings.setTransitionMs(value)
            }

            SettingSwitch {
                Layout.fillWidth: true
                label: "Zoom lento"
                note: "Ken Burns suave en imágenes fijas; no se aplica a GIF ni vídeo."
                value: WallpaperSettings.kenBurns
                onToggled: WallpaperSettings.setKenBurns(
                    !WallpaperSettings.kenBurns)
            }

            SettingSwitch {
                Layout.fillWidth: true
                label: "Pausar en pantalla completa"
                note: "Detiene vídeo, GIF, zoom lento y visualizador de audio cuando una ventana ocupa todo el monitor."
                value: WallpaperSettings.pauseFullscreen
                onToggled: WallpaperSettings.setPauseFullscreen(
                    !WallpaperSettings.pauseFullscreen)
            }

            SettingSwitch {
                Layout.fillWidth: true
                label: "Copia ligera de vídeo y GIF"
                note: "Transcodifica una vez a H.264 sin ampliar y evita cargar GIF completos en RAM; se guarda en la caché de Kabuto."
                value: WallpaperSettings.optimizeMedia
                onToggled: WallpaperSettings.setOptimizeMedia(
                    !WallpaperSettings.optimizeMedia)
            }

            SettingSlider {
                Layout.fillWidth: true
                visible: WallpaperSettings.optimizeMedia
                label: "Ancho máximo"
                value: WallpaperSettings.optimizeWidth
                from: WallpaperSettings.minOptimizeWidth
                to: WallpaperSettings.maxOptimizeWidth
                step: 320
                suffix: " px"
                onCommitted: (value) =>
                    WallpaperSettings.setOptimizeWidth(value)
            }

            SettingSlider {
                Layout.fillWidth: true
                visible: WallpaperSettings.optimizeMedia
                label: "Fotogramas por segundo"
                value: WallpaperSettings.optimizeFps
                from: WallpaperSettings.minOptimizeFps
                to: WallpaperSettings.maxOptimizeFps
                step: 5
                suffix: " fps"
                onCommitted: (value) =>
                    WallpaperSettings.setOptimizeFps(value)
            }

            Text {
                Layout.fillWidth: true
                visible: WallpaperSettings.optimizing
                    || WallpaperSettings.optimizeError !== ""
                text: WallpaperSettings.optimizeError !== ""
                    ? "No se pudo preparar la copia ligera: "
                        + WallpaperSettings.optimizeError
                    : "Preparando copia ligera del fondo…"
                color: WallpaperSettings.optimizeError !== ""
                    ? Theme.m3Error : Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            SettingSwitch {
                Layout.fillWidth: true
                label: "Rotación automática"
                note: "Cambia de fondo cada cierto tiempo usando el catálogo de la galería; se pausa en pantalla completa."
                value: WallpaperSettings.rotationEnabled
                onToggled: WallpaperSettings.setRotationEnabled(
                    !WallpaperSettings.rotationEnabled)
            }

            SettingSwitch {
                Layout.fillWidth: true
                visible: WallpaperSettings.rotationEnabled
                label: "Solo favoritas"
                note: "Rota sólo los fondos marcados como favoritos; si no hay ninguno en el catálogo, usa todos."
                value: WallpaperSettings.rotationFavoritesOnly
                onToggled: WallpaperSettings.setRotationFavoritesOnly(
                    !WallpaperSettings.rotationFavoritesOnly)
            }

            RowLayout {
                Layout.fillWidth: true
                visible: WallpaperSettings.rotationEnabled
                spacing: 8

                Text {
                    text: "Cada"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    Layout.preferredWidth: 108
                    elide: Text.ElideRight
                }

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Minutos"
                    value: WallpaperSettings.rotationMinutes
                    from: WallpaperSettings.minRotationMinutes
                    to: WallpaperSettings.maxRotationMinutes
                    step: 15
                    suffix: " min"
                    onCommitted: (value) =>
                        WallpaperSettings.setRotationMinutes(value)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: WallpaperSettings.rotationEnabled
                spacing: 8

                Text {
                    text: "Orden"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    Layout.preferredWidth: 108
                    elide: Text.ElideRight
                }

                SegmentedChoice {
                    Layout.fillWidth: true
                    compact: true
                    options: root.rotationOrderOptions
                    value: WallpaperSettings.rotationOrder
                    onPicked: (key) => WallpaperSettings.setRotationOrder(key)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                StyledSurface {
                    id: extractButton

                    readonly property bool available: WallpaperSettings.enabled
                        && WallpaperSettings.colorsFromWallpaper
                        && WallpaperSettings.current !== ""
                        && !WallpaperSettings.extracting
                    TextMetrics {
                        id: extractWidest
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 13 : 11
                        font.weight: Font.DemiBold
                        text: "Extraer colores ahora"
                    }
                    Layout.preferredWidth: Math.max(extractLabel.implicitWidth,
                        extractWidest.width) + (root.touchUi ? 34 : 28)
                    Layout.preferredHeight: root.touchUi ? 46 : 38
                    radius: Theme.radius
                    variant: extractButton.available ? "primary" : "chip"
                    showBorder: false

                    Text {
                        id: extractLabel

                        anchors.centerIn: parent
                        text: WallpaperSettings.extracting
                            ? "Extrayendo…" : "Extraer colores ahora"
                        color: extractButton.available
                            ? Theme.surfaceItemColor("primary")
                            : Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 13 : 11
                        font.weight: Font.DemiBold
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: WallpaperSettings.extracting
                            ? "Extrayendo colores" : "Extraer colores ahora"
                        description: "Extrae una paleta del fondo actual y aplícala al tema"
                        enabled: extractButton.available
                        focusRadius: parent.radius
                        onClicked: WallpaperSettings.extractColors(true)
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        if (WallpaperSettings.extracting)
                            return "Extrayendo colores…";
                        if (WallpaperSettings.extractError !== "")
                            return WallpaperSettings.extractError;
                        if (WallpaperSettings.lastExtracted !== "")
                            return "Paleta lista: " + WallpaperLogic.baseName(
                                WallpaperSettings.lastExtracted);
                        return "La paleta se aplica al tema de la shell.";
                    }
                    color: WallpaperSettings.extractError !== ""
                        ? Theme.m3Error : Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                }
            }

            // Muestras de la paleta rica extraída del fondo; MatugenPalette
            // las lee de wallpaper-palette.json y las refresca al terminar
            // la extracción.
            RowLayout {
                id: paletteSamples

                Layout.fillWidth: true
                spacing: 8
                visible: MatugenPalette.hasWallpaperPalette
                    && (MatugenPalette.wallpaperSwatches || []).length > 0
                Accessible.role: Accessible.StaticText
                Accessible.name: "Paleta del fondo: "
                    + (MatugenPalette.wallpaperSwatches || []).join(", ")

                Text {
                    text: "Paleta del fondo"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                Row {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: MatugenPalette.wallpaperSwatches || []

                        delegate: StyledSurface {
                            id: paletteSwatch

                            required property var modelData
                            required property int index

                            width: root.touchUi ? 26 : 20
                            height: width
                            radius: width / 2
                            variant: "chip"
                            color: String(modelData || "")
                            showBorder: true
                            borderWidth: 1
                            borderColor: Theme.m3OutlineVariant
                            Accessible.role: Accessible.StaticText
                            Accessible.name: "Color " + (paletteSwatch.index + 1)
                                + " de la paleta del fondo"
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: "Carpetas de fondos"
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    StyledSurface {
                        id: pickFolderButton

                        Layout.preferredWidth: pickFolderLabel.implicitWidth
                            + (root.touchUi ? 32 : 26)
                        Layout.preferredHeight: root.touchUi ? 44 : 32
                        radius: Theme.radius
                        variant: pickFolderHover.hovered
                            ? "primaryFocus" : "primary"
                        showBorder: false

                        Text {
                            id: pickFolderLabel

                            anchors.centerIn: parent
                            text: "Elegir carpeta…"
                            color: Theme.surfaceItemColor("primary")
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchUi ? 13 : 11
                            font.weight: Font.DemiBold
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            id: pickFolderHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        ActionButton {
                            anchors.fill: parent
                            label: "Elegir carpeta…"
                            description: "Añadir una carpeta con fondos de pantalla"
                            focusRadius: parent.radius
                            onClicked: WallpaperSettings.chooseFolder()
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    visible: (WallpaperSettings.folders || []).length === 0
                    text: "Sin carpetas configuradas. Elige una carpeta para buscar fondos."
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                }

                Repeater {
                    model: WallpaperSettings.folders || []

                    delegate: StyledSurface {
                        id: folderRow

                        required property var modelData

                        Layout.fillWidth: true
                        Layout.preferredHeight: root.touchUi ? 48 : 34
                        radius: 10
                        variant: "internalbg"
                        showBorder: false

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 5
                            spacing: 8

                            LineIcon {
                                name: "folder"
                                size: 16
                                color: Theme.iconTintMuted
                            }

                            Text {
                                Layout.fillWidth: true
                                text: String(folderRow.modelData || "")
                                color: Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: 11
                                elide: Text.ElideMiddle
                            }

                            StyledSurface {
                                Layout.preferredWidth: removeLabel.implicitWidth
                                    + (root.touchUi ? 24 : 16)
                                Layout.preferredHeight: root.touchUi ? 36 : 24
                                radius: 8
                                variant: removeHover.hovered ? "focus" : "chip"
                                showBorder: false

                                Text {
                                    id: removeLabel
                                    anchors.centerIn: parent
                                    text: "Quitar"
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: root.touchUi ? 12 : 10
                                    font.weight: Font.DemiBold
                                }

                                HoverHandler {
                                    enabled: !HandheldMode.enabled
                                    id: removeHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                ActionButton {
                                    anchors.fill: parent
                                    label: "Quitar carpeta"
                                    description: "Quitar " + String(folderRow.modelData)
                                    focusRadius: parent.radius
                                    onClicked: WallpaperSettings.removeFolder(
                                        String(folderRow.modelData))
                                }
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    visible: WallpaperSettings.pickError !== ""
                    text: WallpaperSettings.pickError
                    color: Theme.m3Error
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                }
            }
        }

        // ── Fondos online ──────────────────────────────────────────────
        ConfigCard {
            id: onlineCard

            width: body.width
            visible: root.section === "online"
            title: "Fondos online"
            subtitle: "Descarga fondos de Wallhaven y MotionBGs a tu galería"
            iconKind: "wallpaper"
            contentSpacing: 8

            SegmentedChoice {
                Layout.fillWidth: true
                options: root.onlineSourceOptions
                value: WallpaperSettings.onlineSource
                onPicked: (key) => {
                    // Deja que searchOnline aplique el cambio de fuente: así
                    // detecta el contexto nuevo y reinicia página y resultados.
                    const source = WallpaperLogic.normalizeOnlineSource(key);
                    WallpaperSettings.searchOnline(source,
                        WallpaperSettings.onlineQuery, 1);
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                StyledSurface {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.touchUi ? 48 : 40
                    radius: 12
                    variant: "internalbg"
                    showBorder: true
                    borderWidth: 1
                    borderColor: onlineSearchInput.activeFocus
                        ? Theme.m3Primary : Theme.m3OutlineVariant

                    Text {
                        anchors {
                            left: parent.left
                            right: parent.right
                            leftMargin: 12
                            rightMargin: 12
                            verticalCenter: parent.verticalCenter
                        }
                        visible: onlineSearchInput.text.length === 0
                            && !onlineSearchInput.activeFocus
                        text: WallpaperSettings.onlineSource === "motionbgs"
                            ? "Buscar en MotionBGs… (vacío = recientes)"
                            : "Buscar en Wallhaven… (vacío = populares)"
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 13 : 12
                        elide: Text.ElideRight
                    }

                    TextInput {
                        id: onlineSearchInput

                        anchors {
                            left: parent.left
                            right: parent.right
                            leftMargin: 12
                            rightMargin: 12
                            verticalCenter: parent.verticalCenter
                        }
                        height: parent.height
                        clip: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        selectionColor: Theme.m3Primary
                        selectedTextColor: Theme.surfaceItemColor("primary")
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 14 : 12
                        inputMethodHints: Qt.ImhNoPredictiveText
                        selectByMouse: true
                        activeFocusOnPress: true
                        text: WallpaperSettings.onlineQuery
                        onActiveFocusChanged: {
                            if (activeFocus)
                                VirtualKeyboard.fieldFocused(onlineSearchInput);
                            else
                                VirtualKeyboard.fieldBlurred(onlineSearchInput);
                        }
                        onTextEdited: WallpaperSettings.onlineQuery = text
                        onAccepted: {
                            VirtualKeyboard.hide();
                            WallpaperSettings.searchOnline(
                                WallpaperSettings.onlineSource, text, 1);
                        }
                    }
                }

                StyledSurface {
                    id: onlineSearchButton

                    readonly property bool busy: WallpaperSettings.onlineSearching
                    TextMetrics {
                        id: onlineSearchWidest
                        font.family: Theme.fontUI
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        text: "Buscando…"
                    }
                    Layout.preferredWidth: Math.max(searchButtonLabel.implicitWidth,
                        onlineSearchWidest.width) + 28
                    Layout.preferredHeight: root.touchUi ? 48 : 40
                    radius: 12
                    variant: onlineSearchButton.busy ? "chip" : "primary"
                    showBorder: false

                    Text {
                        id: searchButtonLabel

                        anchors.centerIn: parent
                        text: onlineSearchButton.busy ? "Buscando…" : "Buscar"
                        color: onlineSearchButton.busy
                            ? Theme.textDim : Theme.surfaceItemColor("primary")
                        font.family: Theme.fontUI
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: onlineSearchButton.busy
                            ? "Buscando fondos" : "Buscar fondos en línea"
                        description: "Busca fondos en la fuente seleccionada"
                        enabled: !onlineSearchButton.busy
                        focusRadius: parent.radius
                        onClicked: {
                            VirtualKeyboard.hide();
                            WallpaperSettings.searchOnline(
                                WallpaperSettings.onlineSource,
                                onlineSearchInput.text, 1);
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Calidad del vídeo"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    visible: WallpaperSettings.onlineSource === "motionbgs"
                }

                SegmentedChoice {
                    Layout.fillWidth: true
                    visible: WallpaperSettings.onlineSource === "motionbgs"
                    compact: true
                    options: root.onlineQualityOptions
                    value: WallpaperSettings.onlineQuality
                    onPicked: (key) => WallpaperSettings.onlineQuality = key
                }
            }

            Text {
                Layout.fillWidth: true
                visible: WallpaperSettings.onlineError !== ""
                text: WallpaperSettings.onlineError
                color: Theme.m3Error
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: WallpaperSettings.onlineStatus !== ""
                    && WallpaperSettings.onlineError === ""
                text: WallpaperSettings.onlineStatus
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: !WallpaperSettings.onlineSearching
                    && WallpaperSettings.onlineError === ""
                    && (WallpaperSettings.onlineResults || []).length === 0
                text: "Elige una fuente y pulsa Buscar para ver fondos disponibles. Al descargar uno se guarda en tu carpeta de fondos y aparece en la galería."
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            GridLayout {
                id: onlineGrid

                Layout.fillWidth: true
                visible: (WallpaperSettings.onlineResults || []).length > 0
                columns: root.onlineColumns
                columnSpacing: 8
                rowSpacing: 8

                Repeater {
                    model: root.section === "online"
                        ? (WallpaperSettings.onlineResults || []) : []

                    delegate: Rectangle {
                        id: onlineResultCard

                        required property var modelData

                        readonly property bool downloading:
                            WallpaperSettings.onlineDownloading
                                && WallpaperSettings.onlineDownloadingId
                                    === String(modelData.id || "")
                        readonly property bool downloaded:
                            modelData.downloaded === true
                        readonly property string title:
                            String(modelData.title
                                || modelData.id || "Fondo")
                        // Miniatura 16:9 real según el ancho de la tarjeta.
                        readonly property real thumbHeight: Math.max(72,
                            Math.round((Math.max(1, onlineResultCard.width - 12)
                                * 9) / 16))

                        Layout.fillWidth: true
                        Layout.preferredHeight: thumbHeight
                            + (root.touchUi ? 78 : 68)
                        radius: Theme.radiusSmall
                        color: Theme.chip
                        clip: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 4

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: onlineResultCard.thumbHeight
                                radius: Theme.radiusSmall
                                color: Theme.chipHover
                                clip: true

                                LineIcon {
                                    anchors.centerIn: parent
                                    // El placeholder sigue visible mientras
                                    // la miniatura carga (evita el hueco).
                                    visible: String(modelData.thumbUrl || "").length === 0
                                        || onlineThumb.status !== Image.Ready
                                    name: "wallpaper"
                                    size: 24
                                    color: Theme.iconTintMuted
                                }

                                Image {
                                    id: onlineThumb

                                    anchors.fill: parent
                                    visible: status === Image.Ready
                                        && String(modelData.thumbUrl || "").length > 0
                                    source: String(modelData.thumbUrl || "")
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                    smooth: true
                                    sourceSize.width: 320
                                    sourceSize.height: 180
                                }

                                Rectangle {
                                    anchors {
                                        left: parent.left
                                        bottom: parent.bottom
                                        margins: 4
                                    }
                                    height: 16
                                    width: onlineResolution.implicitWidth + 8
                                    radius: 4
                                    color: Theme.chipHover

                                    Text {
                                        id: onlineResolution

                                        anchors.centerIn: parent
                                        text: String(modelData.resolution || "")
                                            + (String(modelData.resolution || "").length > 0
                                                ? " · " : "")
                                            + WallpaperLogic.onlineSourceLabel(
                                                modelData.source)
                                        color: Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: onlineResultCard.title
                                color: Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }

                            StyledSurface {
                                readonly property bool idleBlocked:
                                    WallpaperSettings.onlineDownloading
                                        && !onlineResultCard.downloading
                                Layout.fillWidth: true
                                Layout.preferredHeight: root.touchUi ? 40 : 32
                                radius: 10
                                variant: onlineResultCard.downloaded
                                    || idleBlocked ? "chip" : "primary"
                                showBorder: false

                                Text {
                                    anchors.centerIn: parent
                                    text: onlineResultCard.downloading
                                        ? "Descargando…"
                                        : (onlineResultCard.downloaded
                                            ? "Descargado" : "Descargar")
                                    color: onlineResultCard.downloaded
                                        || idleBlocked
                                        ? Theme.textDim
                                        : Theme.surfaceItemColor("primary")
                                    font.family: Theme.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }

                                ActionButton {
                                    anchors.fill: parent
                                    label: onlineResultCard.downloading
                                        ? "Descargando fondo"
                                        : (onlineResultCard.downloaded
                                            ? "Fondo descargado"
                                            : "Descargar fondo")
                                    description: onlineResultCard.title
                                    enabled: !WallpaperSettings.onlineDownloading
                                        && !onlineResultCard.downloaded
                                    focusRadius: 10
                                    onClicked: WallpaperSettings.downloadOnline(
                                        onlineResultCard.modelData)
                                }
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: (WallpaperSettings.onlineResults || []).length > 0
                spacing: 8

                StyledSurface {
                    readonly property bool canGo: !WallpaperSettings.onlineSearching
                        && WallpaperSettings.onlinePage > 1
                    Layout.preferredWidth: prevOnlineLabel.implicitWidth + 22
                    Layout.preferredHeight: root.touchUi ? 42 : 34
                    radius: 10
                    variant: "chip"
                    showBorder: false

                    Text {
                        id: prevOnlineLabel
                        anchors.centerIn: parent
                        text: "Anterior"
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: "Página anterior"
                        description: "Ver la página anterior de fondos en línea"
                        enabled: !WallpaperSettings.onlineSearching
                            && WallpaperSettings.onlinePage > 1
                        focusRadius: 10
                        onClicked: WallpaperSettings.searchOnline(
                            WallpaperSettings.onlineSource,
                            WallpaperSettings.onlineQuery,
                            WallpaperSettings.onlinePage - 1)
                    }
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: "Página " + WallpaperSettings.onlinePage
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                }

                StyledSurface {
                    Layout.preferredWidth: nextOnlineLabel.implicitWidth + 22
                    Layout.preferredHeight: root.touchUi ? 42 : 34
                    radius: 10
                    variant: "chip"
                    showBorder: false

                    Text {
                        id: nextOnlineLabel
                        anchors.centerIn: parent
                        text: "Siguiente"
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: "Página siguiente"
                        description: "Ver la página siguiente de fondos en línea"
                        enabled: !WallpaperSettings.onlineSearching
                            && WallpaperSettings.onlinePage
                                < WallpaperSettings.onlineLastPage
                        focusRadius: 10
                        onClicked: WallpaperSettings.searchOnline(
                            WallpaperSettings.onlineSource,
                            WallpaperSettings.onlineQuery,
                            WallpaperSettings.onlinePage + 1)
                    }
                }
            }
        }

        // ── Galería ────────────────────────────────────────────────────
        ConfigCard {
            id: galleryCard

            width: body.width
            visible: root.section === "galeria"
            title: "Galería de fondos"
            subtitle: {
                const total = (WallpaperSettings.wallpapers || []).length;
                return total > 0
                    ? total + " fondos disponibles"
                    : "Sin fondos escaneados";
            }
            iconKind: "wallpaper"
            contentSpacing: 8

            // Flow en vez de RowLayout: con recuentos de dos o tres cifras
            // (o en touch) los cuatro filtros no caben en una sola línea y
            // se reparten en varias sin salirse de la tarjeta.
            Flow {
                id: filterFlow

                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: root.filterOptions

                    delegate: StyledSurface {
                        id: filterChip

                        required property var modelData

                        readonly property bool active:
                            (root && root.filter === (filterChip.modelData && filterChip.modelData.key))
                        width: filterLabel.implicitWidth
                            + (root.touchUi ? 30 : 22)
                        height: root.touchUi ? 44 : 36
                        radius: Theme.radiusPill
                        variant: filterChip.active ? "primary" : "chip"
                        showBorder: false

                        StyledSurface {
                            anchors.fill: parent
                            variant: "focus"
                            radius: filterChip.radius
                            showBorder: false
                            opacity: !filterChip.active
                                && filterHover.hovered ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.durFast
                                    easing.type: Easing.OutQuart
                                }
                            }
                        }

                        Text {
                            id: filterLabel

                            anchors.centerIn: parent
                            text: filterChip.modelData ? filterChip.modelData.label : ""
                                + " (" + root.countFor(
                                    (filterChip.modelData ? filterChip.modelData.key : "")) + ")"
                            color: filterChip.active
                                ? Theme.surfaceItemColor("primary")
                                : Theme.text
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchUi ? 13 : 11
                            font.weight: Font.DemiBold
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            id: filterHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        ActionButton {
                            anchors.fill: parent
                            label: "Filtrar " + (filterChip.modelData
                                ? filterChip.modelData.label : "")
                            description: "Mostrar sólo estos fondos"
                            checkable: true
                            checked: filterChip.active
                            focusRadius: Theme.radiusPill
                            onClicked: {
                                if (filterChip.modelData)
                                    root.filter = filterChip.modelData.key;
                            }
                        }
                    }
                }

                Text {
                    visible: WallpaperSettings.scanning
                    height: root.touchUi ? 44 : 36
                    verticalAlignment: Text.AlignVCenter
                    text: "Actualizando…"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 13 : 11
                }
            }

            Text {
                Layout.fillWidth: true
                visible: WallpaperSettings.scanError !== ""
                text: "No se pudieron leer los fondos: "
                    + WallpaperSettings.scanError
                color: Theme.m3Error
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: WallpaperSettings.weError !== ""
                text: "Wallpaper Engine: " + WallpaperSettings.weError
                color: Theme.m3Error
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: WallpaperSettings.weRenderError !== ""
                text: WallpaperSettings.weRenderError
                color: Theme.m3Error
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: WallpaperSettings.weError === ""
                    && WallpaperSettings.weRenderError === ""
                    && (WallpaperSettings.weWallpapers || []).length > 0
                    && !WallpaperSettings.weEngineAvailable
                text: "Wallpaper Engine: "
                    + (WallpaperSettings.weWallpapers || []).length
                    + " fondos detectados. Los vídeos se reproducen nativos; "
                    + "las escenas y webs usan su vista previa hasta instalar "
                    + "linux-wallpaperengine-kde en ~/.local/opt."
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: WallpaperSettings.scanning
                    && (WallpaperSettings.wallpapers || []).length === 0
                text: "Buscando fondos en " + root.foldersText + "…"
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: !WallpaperSettings.scanning
                    && WallpaperSettings.scanError === ""
                    && (WallpaperSettings.wallpapers || []).length === 0
                text: "No hay fondos en " + root.foldersText
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: !WallpaperSettings.scanning
                    && (WallpaperSettings.wallpapers || []).length > 0
                    && root.visibleWallpapers.length === 0
                text: "No hay fondos de este tipo."
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }

            GridLayout {
                id: galleryGrid

                Layout.fillWidth: true
                visible: root.visibleWallpapers.length > 0
                columns: root.galleryColumns
                columnSpacing: 8
                rowSpacing: 8

                Repeater {
                    model: root.section === "galeria"
                        ? root.shownWallpapers : []

                    delegate: Rectangle {
                        id: wallpaperCard

                        required property var modelData

                        readonly property string path:
                            String(modelData.path || "")
                        readonly property string itemName:
                            String(modelData.name
                                || WallpaperLogic.baseName(path))
                        readonly property string kind:
                            WallpaperLogic.normalizeKind(
                                modelData.kind,
                                WallpaperLogic.kindFor(path))
                        readonly property string thumb:
                            String(modelData.thumb || "")
                        readonly property string previewSource:
                            thumb.length > 0 ? thumb
                            : (kind === "image" ? path : "")
                        readonly property bool current:
                            WallpaperSettings.enabled
                            && WallpaperSettings.current === path
                        readonly property real thumbHeight: Math.max(48,
                            Math.round((Math.max(1, wallpaperCard.width - 12)
                                * 9) / 16))

                        Layout.fillWidth: true
                        Layout.preferredHeight: thumbHeight + 34
                        radius: Theme.radiusSmall
                        color: Theme.chip
                        border.width: current ? 2 : 0
                        border.color: Theme.m3Primary
                        clip: true

                        // Hover en dos capas por opacidad (no se interpola
                        // el color de la tarjeta hacia otro tono).
                        StyledSurface {
                            anchors.fill: parent
                            variant: "focus"
                            radius: Theme.radiusSmall
                            showBorder: false
                            opacity: cardMouse.containsMouse
                                && !wallpaperCard.current ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.durFast
                                    easing.type: Easing.OutQuart
                                }
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 4

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight:
                                    wallpaperCard.thumbHeight
                                radius: Theme.radiusSmall
                                color: Theme.chipHover
                                clip: true

                                LineIcon {
                                    anchors.centerIn: parent
                                    // Sigue visible mientras la miniatura
                                    // carga; así no aparece un hueco vacío.
                                    visible: wallpaperCard.previewSource.length
                                            === 0
                                        || previewImage.status !== Image.Ready
                                    name: (wallpaperCard.kind === "video"
                                            || wallpaperCard.kind === "animated")
                                        ? "play" : "wallpaper"
                                    size: 24
                                    color: Theme.iconTintMuted
                                }

                                Image {
                                    id: previewImage

                                    anchors.fill: parent
                                    visible: wallpaperCard.previewSource.length
                                            > 0
                                        && status === Image.Ready
                                    source: WallpaperLogic.fileUrl(wallpaperCard.previewSource)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                    smooth: true
                                    sourceSize.width: 240
                                    sourceSize.height: 135
                                }

                                Rectangle {
                                    anchors {
                                        left: parent.left
                                        bottom: parent.bottom
                                        margins: 4
                                    }
                                    height: 16
                                    width: typeLabel.implicitWidth + 8
                                    radius: 4
                                    color: Theme.chipHover

                                    Text {
                                        id: typeLabel

                                        anchors.centerIn: parent
                                        text: WallpaperLogic.kindLabel(
                                            wallpaperCard.kind)
                                        color: Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: wallpaperCard.itemName
                                color: Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: 11
                                font.weight: wallpaperCard.current
                                    ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        ActionButton {
                            id: cardMouse

                            anchors.fill: parent
                            hoverEnabled: !HandheldMode.enabled
                            label: "Aplicar fondo " + wallpaperCard.itemName
                            description: wallpaperCard.current
                                ? "Fondo de pantalla actual"
                                : "Usar este fondo de pantalla"
                            checkable: true
                            checked: wallpaperCard.current
                            focusRadius: Theme.radiusSmall
                            onClicked: WallpaperSettings.setCurrent(
                                wallpaperCard.path)
                        }

                        // Estrella de favorito: se pinta encima de la tarjeta
                        // y consume su propio clic para no aplicar el fondo.
                        StyledSurface {
                            id: cardFavoriteButton

                            readonly property bool favorite:
                                root.favorites.indexOf(wallpaperCard.path) !== -1

                            anchors {
                                top: parent.top
                                right: parent.right
                                margins: 4
                            }
                            width: root.touchUi ? 36 : 24
                            height: width
                            radius: width / 2
                            variant: cardFavoriteButton.favorite
                                ? "primary" : "chip"
                            showBorder: false

                            LineIcon {
                                anchors.centerIn: parent
                                name: "star"
                                size: root.touchUi ? 16 : 13
                                color: cardFavoriteButton.favorite
                                    ? Theme.surfaceItemColor("primary")
                                    : Theme.iconTint
                            }

                            ActionButton {
                                anchors.fill: parent
                                label: cardFavoriteButton.favorite
                                    ? "Quitar de favoritos" : "Añadir a favoritos"
                                description: "Marca o desmarca "
                                    + wallpaperCard.itemName + " como favorito"
                                checkable: true
                                checked: cardFavoriteButton.favorite
                                focusRadius: width / 2
                                onClicked: WallpaperSettings.toggleFavorite(
                                    wallpaperCard.path)
                            }
                        }
                    }
                }
            }

            StyledSurface {
                id: galleryMoreButton

                readonly property int remaining:
                    root.visibleWallpapers.length - root.shownWallpapers.length
                visible: remaining > 0
                Layout.fillWidth: true
                Layout.preferredHeight: root.touchUi ? 44 : 34
                radius: Theme.radius
                variant: galleryMoreHover.hovered ? "focus" : "chip"
                showBorder: false

                Text {
                    anchors.centerIn: parent
                    width: Math.max(0, parent.width - 24)
                    horizontalAlignment: Text.AlignHCenter
                    text: "Mostrar más fondos (" + galleryMoreButton.remaining
                        + " restantes)"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 13 : 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                HoverHandler {
                    enabled: !HandheldMode.enabled
                    id: galleryMoreHover
                    cursorShape: Qt.PointingHandCursor
                }

                ActionButton {
                    anchors.fill: parent
                    label: "Mostrar más fondos ("
                        + galleryMoreButton.remaining + " restantes)"
                    description: "Amplía la lista de fondos de la galería"
                    focusRadius: parent.radius
                    onClicked: root.galleryLimit += 24
                }
            }
        }
    }
    }
}
