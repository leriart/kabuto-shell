import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"
import "../appmenu"
import "../../theme/StyleProfiles.js" as StyleProfiles
import "../../theme/TextureMedia.js" as TextureMedia

/*
  Selector de estilos visuales de Kabuto Shell.

  Muestra los 44 perfiles de StyleProfiles.js (Kabuto, los 7 de inspiración
  Ambxst, Lithic, Material, Adwaita, Fluent, los originales Neón, Aurora,
  Nord, Tokyo Night, Gruvbox y Brutalista, la pareja ReCore/ReCore Paper,
  Nothing, Waybar, Tablero, Breeze, Cómic, Neón sobre cristal, Marea Ukiyo,
  Musgo Umbrío, Yume Pastel, Tetsu-Oni, Duelo Arcade, HUD Orbital, Nácar
  lunar, Cauce de luz, Pixel 8 Bits, Pixel Mamba, Tinta Acuarela, Acuarela
  Mamba, Terminal CRT, Textura, Vidrio Mamba, Tinta Mamba, Cristal Anime y Mamba Anime, y los rices propios) en una cuadrícula de
  tarjetas compactas con vista previa
  real de StyledSurface. El catálogo va primero: un buscador y chips por
  familia envueltos en Flow filtran al instante sin desplegables flotantes, y
  la rejilla usa celdas de ancho fijo para que al filtrar no se estiren las
  tarjetas restantes. Cada tarjeta marca si es el estilo actual, si tiene
  ajustes propios o si es de alto consumo. Debajo quedan los ajustes generales:
  iconos globales (Automático/Lineales/Pixel) y fuente de paleta, seguidos de
  la tarjeta de textura para imagen, GIF, vídeo o enlace directo.

  Todo sale del módulo de tema y de components/StyledSurface: sin colores
  hardcodeados ni controles de Qt.
*/
ColumnLayout {
    id: styleProfilesPanel

    height: implicitHeight
    spacing: 8

    property var profileList: StyleProfiles.profiles()
    property string hoveredId: ""
    property string filterText: ""
    property string filterGroup: "all"

    readonly property var iconOptions: [
        { key: "auto", label: "Automático" },
        { key: "line", label: "Lineales" },
        { key: "pixel", label: "Pixel" }
    ]

    readonly property var paletteModeOptions: [
        { key: "profile", label: "Propia" },
        { key: "active", label: "Activa" },
        { key: "wallpaper", label: "Fondo" }
    ]

    readonly property var filterGroups: [
        { key: "all", label: "Todos" },
        { key: "ambxst", label: "Ambxst" },
        { key: "lenguajes", label: "Lenguajes" },
        { key: "originales", label: "Originales" },
        { key: "shells", label: "Shells" },
        { key: "recore", label: "ReCore" },
        { key: "rices", label: "Rices" }
    ]

    readonly property string iconStyleLabel:
        Theme.iconStyle === "pixel" ? "Pixel ReCord" : "Lineales"

    readonly property bool filterActive:
        styleProfilesPanel.filterText.trim().length > 0
        || styleProfilesPanel.filterGroup !== "all"

    readonly property var filteredProfiles: {
        const all = styleProfilesPanel.profileList || [];
        const query = styleProfilesPanel.filterText.trim().toLowerCase();
        const group = styleProfilesPanel.filterGroup;
        const out = [];
        for (let i = 0; i < all.length; ++i) {
            const item = all[i];
            if (!item)
                continue;
            if (group !== "all"
                    && styleProfilesPanel.typeOf(item.id) !== group)
                continue;
            if (query.length > 0) {
                const info = StyleProfiles.profile(item.id) || item;
                const description = info && info.description
                    ? String(info.description) : "";
                const haystack = [item.name, item.id, item.kanji, description]
                    .join(" ").toLowerCase();
                if (haystack.indexOf(query) < 0)
                    continue;
            }
            out.push(item);
        }
        return out;
    }

    signal editRequested(string id)

    function descriptionFor(id) {
        const info = StyleProfiles.profile(StyleProfiles.normalizeId(id));
        return info && info.description ? String(info.description) : "";
    }

    function typeOf(id) {
        const key = String(id || "");
        if (key.indexOf("rice-") === 0)
            return "rices";
        if (key === "recore" || key === "recore-paper")
            return "recore";
        if (key === "nothing" || key === "waybar" || key === "dashboard"
                || key === "breeze")
            return "shells";
        if (key === "kabuto" || key === "lithic" || key === "material"
                || key === "adwaita" || key === "fluent")
            return "lenguajes";
        if (key === "dotsquared" || key.indexOf("frutiger-") === 0
                || key === "gnome" || key === "liquid-glass"
                || key === "manga" || key === "retro")
            return "ambxst";
        return "originales";
    }

    function profileIconLabel() {
        return Theme.profileIconStyle === "pixel" ? "Pixel ReCord" : "Lineales";
    }

    function paletteModeNote() {
        const mode = String(Theme.profilePaletteMode || "profile");
        if (mode === "active")
            return "Sigue la paleta elegida en Apariencia → Paleta (con la fuente global de acento o fondo).";
        if (mode === "wallpaper") {
            return Theme.wallpaperPaletteAvailable
                ? "Usa la paleta extraída del fondo de pantalla."
                : "Aún no hay paleta del fondo extraída; se usará la paleta activa.";
        }
        return "Usa los colores propios del perfil; si no define ninguno, sigue la paleta activa.";
    }

    function hasProfileOverride(id) {
        if (typeof ThemeStyle.hasProfileOverride !== "function")
            return false;
        return ThemeStyle.hasProfileOverride(id) === true;
    }

    function isHighConsumption(id) {
        return typeof StyleProfiles.isHighConsumption === "function"
            && StyleProfiles.isHighConsumption(id) === true;
    }

    function setFilterGroup(key) {
        const wanted = String(key || "all");
        let valid = false;
        for (let i = 0; i < styleProfilesPanel.filterGroups.length; ++i) {
            if (styleProfilesPanel.filterGroups[i].key === wanted) {
                valid = true;
                break;
            }
        }
        styleProfilesPanel.filterGroup = valid ? wanted : "all";
    }

    function typeLabel(id) {
        const group = styleProfilesPanel.typeOf(id);
        for (let i = 0; i < styleProfilesPanel.filterGroups.length; ++i) {
            if (styleProfilesPanel.filterGroups[i].key === group)
                return String(styleProfilesPanel.filterGroups[i].label);
        }
        return "";
    }

    function clearFilters() {
        filterInput.focus = false;
        VirtualKeyboard.fieldBlurred(filterInput);
        styleProfilesPanel.filterText = "";
        styleProfilesPanel.filterGroup = "all";
    }

    // La lista se refresca cuando ThemeStyle carga o guarda rices, sin dejar
    // de consumir el catálogo puro de StyleProfiles.
    Connections {
        target: ThemeStyle

        function onProfileRevisionChanged() {
            const revision = Number(ThemeStyle.profileRevision);
            if (isFinite(revision) && revision < 0)
                return;
            styleProfilesPanel.profileList = StyleProfiles.profiles();
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        PillButton {
            primary: true
            icon: "sliders"
            label: "Editar tema / rice"
            onActivated: styleProfilesPanel.editRequested(ThemeStyle.profile)
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: "Estilo activo: " + Theme.profileKanji + " "
                    + Theme.profileName
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: HandheldMode.enabled ? 12 : 11
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: "Iconos activos: "
                    + (Theme.iconStyle === "pixel" ? "Pixel ReCord" : "Lineales")
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: HandheldMode.enabled ? 11 : 10
                horizontalAlignment: Text.AlignRight
                wrapMode: Text.WordWrap
            }
        }
    }

    // El catálogo va primero: buscador y chips de familia siempre a la vista.
    StyledSurface {
        Layout.fillWidth: true
        Layout.preferredHeight: HandheldMode.enabled ? 40 : 32
        radius: Theme.radiusSmall
        variant: filterInput.activeFocus ? "focus" : "internalbg"
        showBorder: true
        borderWidth: filterInput.activeFocus ? 1 : -1
        borderColor: filterInput.activeFocus
            ? Theme.m3Primary : Theme.m3OutlineVariant

        Text {
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: 10
                rightMargin: 10
            }
            visible: filterInput.text.length === 0
            text: "Buscar estilo, kanji o descripción"
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: HandheldMode.enabled ? 13 : 11
            elide: Text.ElideRight
        }

        TextInput {
            id: filterInput

            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: 10
                rightMargin: 10
            }
            text: styleProfilesPanel.filterText
            color: Theme.text
            selectionColor: Theme.m3Primary
            selectedTextColor: Theme.m3OnPrimary
            font.family: Theme.fontUI
            font.pixelSize: HandheldMode.enabled ? 13 : 11
            selectByMouse: true
            clip: true
            onTextEdited: styleProfilesPanel.filterText = text
            Keys.onEscapePressed: styleProfilesPanel.clearFilters()
            Keys.onReturnPressed: styleProfilesPanel.filterText = text
            onActiveFocusChanged: {
                if (activeFocus)
                    VirtualKeyboard.fieldFocused(filterInput);
                else
                    VirtualKeyboard.fieldBlurred(filterInput);
            }
        }
    }

    // Filtros por familia en chips envueltos: sin desplegable flotante, se
    // seleccionan con un toque y se recolocan solos en una o dos filas.
    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: filterFlow.height

        Flow {
            id: filterFlow

            width: parent.width
            height: childrenRect.height
            spacing: 6

            Repeater {
                model: styleProfilesPanel.filterGroups

                delegate: StyledSurface {
                    id: filterChip

                    required property var modelData

                    readonly property bool current:
                        !!(styleProfilesPanel && styleProfilesPanel.filterGroup === filterChip.modelData.key)

                    width: filterChipLabel.implicitWidth
                        + (HandheldMode.enabled ? 28 : 20)
                    height: HandheldMode.enabled ? 36 : 26
                    radius: height / 2
                    variant: filterChip.current ? "primary" : "chip"
                    showBorder: false
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: "Filtrar estilos: "
                        + String(filterChip.modelData.label)
                    Accessible.checked: filterChip.current

                    Keys.onReturnPressed: styleProfilesPanel.setFilterGroup(
                        filterChip.modelData.key)
                    Keys.onSpacePressed: styleProfilesPanel.setFilterGroup(
                        filterChip.modelData.key)

                    StyledSurface {
                        anchors.fill: parent
                        variant: "focus"
                        radius: height / 2
                        showBorder: false
                        opacity: !filterChip.current && filterChipHover.hovered
                            ? 1 : 0

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.durFast
                                easing.type: Easing.OutQuart
                            }
                        }
                    }

                    Text {
                        id: filterChipLabel
                        anchors.centerIn: parent
                        text: String(filterChip.modelData.label)
                        color: filterChip.current
                            ? Theme.surfaceItemColor("primary") : Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: HandheldMode.enabled ? 12 : 10
                        font.weight: Font.DemiBold
                    }

                    HoverHandler {
                        id: filterChipHover
                        enabled: !HandheldMode.enabled
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: styleProfilesPanel.setFilterGroup(
                            filterChip.modelData.key)
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: styleProfilesPanel.filteredProfiles.length
                + " de " + styleProfilesPanel.profileList.length + " estilos"
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: HandheldMode.enabled ? 11 : 10
            elide: Text.ElideRight
        }

        PillButton {
            visible: styleProfilesPanel.filterActive
            primary: false
            icon: "close"
            label: "Limpiar filtro"
            onActivated: styleProfilesPanel.clearFilters()
        }
    }

    Text {
        Layout.fillWidth: true
        text: "Las tarjetas marcadas como Alto consumo usan shaders de máscara y gastan más GPU."
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: HandheldMode.enabled ? 11 : 10
        wrapMode: Text.WordWrap
    }

    Flow {
        id: profileGrid

        Layout.fillWidth: true
        Layout.preferredHeight: childrenRect.height
        spacing: HandheldMode.enabled ? 10 : 8
        visible: styleProfilesPanel.filteredProfiles.length > 0

        // Ancho de celda fijo por columnas para que al filtrar no se
        // estiren las tarjetas restantes ni cambie su distribución.
        // En tarjetas estrechas se pasa a 3 columnas: con 4 los nombres
        // largos («Neón sobre cristal») se elidían.
        readonly property int columns: HandheldMode.enabled ? 3
            : (width >= 600 ? 4 : 3)
        readonly property real cellWidth: Math.max(96,
            Math.floor((width - spacing * (columns - 1)) / columns))
        readonly property real cellHeight: HandheldMode.enabled ? 122 : 102

        Repeater {
            model: styleProfilesPanel.filteredProfiles

            delegate: Item {
                id: profileCard

                required property var modelData

                readonly property bool current:
                    ThemeStyle.profile === profileCard.modelData.id
                readonly property bool modified:
                    styleProfilesPanel.hasProfileOverride(
                        profileCard.modelData.id)
                readonly property bool highConsumption:
                    styleProfilesPanel.isHighConsumption(
                        profileCard.modelData.id)

                width: profileGrid.cellWidth
                height: profileGrid.cellHeight

                // La tarjeta usa las superficies del perfil (primary/focus/chip)
                // en vez de un relleno m3Primary crudo: en Manga, Liquid Glass,
                // etc. conserva su textura y su opacidad.
                StyledSurface {
                    anchors.fill: parent
                    radius: Theme.radiusSmall
                    variant: profileCard.current
                        ? "primary"
                        : (cardHover.hovered ? "focus" : "chip")
                    showBorder: true
                    borderWidth: profileCard.current ? 2 : 1
                    borderColor: profileCard.current
                        ? Theme.m3Primary
                        : (cardHover.hovered
                            ? Theme.m3Outline
                            : Theme.m3OutlineVariant)
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 4

                    StyledSurface {
                        id: preview

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: HandheldMode.enabled ? 64 : 48
                        profileId: profileCard.modelData.id
                        variant: "popup"
                        radius: -1
                        showBorder: true

                        Item {
                            anchors.fill: parent
                            anchors.margins: 6

                            StyledSurface {
                                id: barSample

                                anchors {
                                    top: parent.top
                                    left: parent.left
                                }
                                width: parent.width * 0.74
                                height: 9
                                profileId: profileCard.modelData.id
                                variant: "bar"
                                radius: -1
                            }

                            Item {
                                id: chipSamples

                                anchors {
                                    top: barSample.bottom
                                    left: parent.left
                                    right: parent.right
                                    topMargin: 4
                                }
                                height: 11

                                StyledSurface {
                                    anchors {
                                        top: parent.top
                                        bottom: parent.bottom
                                        left: parent.left
                                    }
                                    width: parent.width * 0.44
                                    profileId: profileCard.modelData.id
                                    variant: "chip"
                                    radius: -1
                                }

                                StyledSurface {
                                    anchors {
                                        top: parent.top
                                        bottom: parent.bottom
                                        left: parent.left
                                        leftMargin: parent.width * 0.50
                                    }
                                    width: parent.width * 0.24
                                    profileId: profileCard.modelData.id
                                    variant: "chip"
                                    radius: -1
                                }
                            }

                            StyledSurface {
                                anchors {
                                    bottom: parent.bottom
                                    horizontalCenter: parent.horizontalCenter
                                }
                                width: parent.width * 0.58
                                height: 13
                                profileId: profileCard.modelData.id
                                variant: "dock"
                                radius: -1
                            }

                            Row {
                                anchors {
                                    top: parent.top
                                    right: parent.right
                                }
                                spacing: 3

                                StyledSurface {
                                    visible: profileCard.current
                                    width: actualLabel.implicitWidth + 8
                                    height: 15
                                    radius: 7
                                    variant: "primary"
                                    showBorder: false

                                    Text {
                                        id: actualLabel
                                        anchors.centerIn: parent
                                        text: "Actual"
                                        color: Theme.surfaceItemColor("primary")
                                        font.family: Theme.fontUI
                                        font.pixelSize: 8
                                        font.weight: Font.DemiBold
                                    }
                                }

                                StyledSurface {
                                    visible: profileCard.modified
                                    width: modifiedLabel.implicitWidth + 8
                                    height: 15
                                    radius: 7
                                    variant: "chipHover"
                                    showBorder: false

                                    Text {
                                        id: modifiedLabel
                                        anchors.centerIn: parent
                                        text: "Modificado"
                                        color: Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: 8
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: profileCard.modelData.kanji
                            color: profileCard.current
                                ? Theme.surfaceItemColor("primary")
                                : Theme.text
                            font.family: Theme.fontJP
                            font.pixelSize: HandheldMode.enabled ? 13 : 12
                            font.weight: Font.DemiBold
                        }

                        Text {
                            Layout.fillWidth: true
                            text: profileCard.modelData.name
                            color: profileCard.current
                                ? Theme.surfaceItemColor("primary")
                                : Theme.text
                            font.family: Theme.fontUI
                            font.pixelSize: HandheldMode.enabled ? 11 : 10
                            font.weight: profileCard.current
                                ? Font.DemiBold
                                : Font.Normal
                            elide: Text.ElideRight
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 16
                        spacing: 4

                        Text {
                            Layout.fillWidth: true
                            text: styleProfilesPanel.typeLabel(
                                profileCard.modelData.id)
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: HandheldMode.enabled ? 10 : 9
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            visible: profileCard.highConsumption
                            Layout.preferredWidth:
                                highConsumptionLabel.implicitWidth + 12
                            Layout.preferredHeight: 16
                            radius: 8
                            color: Theme.m3ErrorContainer
                            antialiasing: true

                            Text {
                                id: highConsumptionLabel
                                anchors.centerIn: parent
                                text: "Alto consumo"
                                color: Theme.m3OnErrorContainer
                                font.family: Theme.fontUI
                                font.pixelSize: HandheldMode.enabled ? 10 : 9
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }

                HoverHandler {
                    enabled: !HandheldMode.enabled
                    id: cardHover
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: {
                        if (hovered) {
                            styleProfilesPanel.hoveredId =
                                profileCard.modelData.id;
                        } else if (styleProfilesPanel.hoveredId
                                === profileCard.modelData.id) {
                            styleProfilesPanel.hoveredId = "";
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        // El estilo visual es independiente de la paleta y
                        // de la forma: no debe cambiar ninguna de las dos ni
                        // apagar el modo automático de paleta.
                        ThemeStyle.setProfile(profileCard.modelData.id);
                    }
                }
            }
        }
    }

    StyledSurface {
        Layout.fillWidth: true
        visible: styleProfilesPanel.filteredProfiles.length === 0
        implicitHeight: emptyState.implicitHeight + 28
        radius: Theme.radiusSmall
        variant: "chip"
        showBorder: false

        ColumnLayout {
            id: emptyState

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 14
            }
            spacing: 8

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: "Ningún estilo coincide con el filtro. Prueba con otro nombre o toca Limpiar filtro."
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: HandheldMode.enabled ? 12 : 11
                wrapMode: Text.WordWrap
                elide: Text.ElideRight
            }

            PillButton {
                Layout.alignment: Qt.AlignHCenter
                primary: false
                icon: "close"
                label: "Limpiar filtro"
                onActivated: styleProfilesPanel.clearFilters()
            }
        }
    }

    Text {
        Layout.fillWidth: true
        text: styleProfilesPanel.descriptionFor(
            styleProfilesPanel.hoveredId !== ""
                ? styleProfilesPanel.hoveredId
                : ThemeStyle.profile)
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: HandheldMode.enabled ? 11 : 10
        wrapMode: Text.WordWrap
    }

    Text {
        Layout.fillWidth: true
        Layout.topMargin: 4
        text: "Ajustes generales del estilo"
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: HandheldMode.enabled ? 11 : 10
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }

    GridLayout {
        id: globalSettingsGrid

        Layout.fillWidth: true
        columns: HandheldMode.enabled ? 1 : 2
        columnSpacing: 8
        rowSpacing: 8

        // Selector global de iconos: no cambia el perfil visual ni la paleta.
        StyledSurface {
            Layout.fillWidth: true
            Layout.fillHeight: !HandheldMode.enabled
            implicitHeight: iconSettings.implicitHeight + 20
            radius: Theme.radiusSmall
            variant: "chip"
            showBorder: false

            ColumnLayout {
                id: iconSettings

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 10
                }
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: "Iconos del shell"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: HandheldMode.enabled ? 12 : 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                SegmentedChoice {
                    Layout.fillWidth: true
                    compact: true
                    options: styleProfilesPanel.iconOptions
                    value: ThemeStyle.iconStyle
                    onPicked: (key) => ThemeStyle.setIconStyle(key)
                }

                Text {
                    Layout.fillWidth: true
                    text: "Automático sigue al perfil visual ("
                        + styleProfilesPanel.profileIconLabel()
                        + " con " + Theme.profileName + "). "
                        + "Lineales usa los SVG kanji; Pixel usa el set ReCord de 16×16."
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: HandheldMode.enabled ? 11 : 10
                    wrapMode: Text.WordWrap
                }
            }
        }

        // Fuente de paleta del estilo activo: colores propios del perfil, paleta
        // activa de Apariencia o paleta extraída del fondo de pantalla.
        StyledSurface {
            Layout.fillWidth: true
            Layout.fillHeight: !HandheldMode.enabled
            implicitHeight: paletteSettings.implicitHeight + 20
            radius: Theme.radiusSmall
            variant: "chip"
            showBorder: false

            ColumnLayout {
                id: paletteSettings

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 10
                }
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: "Paleta del estilo"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: HandheldMode.enabled ? 12 : 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                SegmentedChoice {
                    Layout.fillWidth: true
                    compact: true
                    options: styleProfilesPanel.paletteModeOptions
                    value: Theme.profilePaletteMode
                    onPicked: (key) => ThemeStyle.setProfilePaletteMode(key)
                }

                Text {
                    Layout.fillWidth: true
                    text: styleProfilesPanel.paletteModeNote()
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: HandheldMode.enabled ? 11 : 10
                    wrapMode: Text.WordWrap
                }
            }
        }

    }
    // Textura multimedia de la apariencia «Textura»: ruta local o enlace
    // directo a una imagen, GIF animado o vídeo. Se guarda en style.json y
    // se comparte con los rices derivados de Textura.
    StyledSurface {
        Layout.fillWidth: true
        implicitHeight: textureSettings.implicitHeight + 20
        radius: Theme.radiusSmall
        variant: "chip"
        showBorder: false

        ColumnLayout {
            id: textureSettings

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 10
            }
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: "Textura de la apariencia"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: HandheldMode.enabled ? 12 : 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    visible: Theme.profileUsesTexture
                    text: "Activa"
                    color: Theme.m3Primary
                    font.family: Theme.fontUI
                    font.pixelSize: HandheldMode.enabled ? 11 : 10
                    font.weight: Font.DemiBold
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                StyledSurface {
                    Layout.fillWidth: true
                    Layout.preferredHeight: HandheldMode.enabled ? 40 : 30
                    radius: Theme.radiusSmall
                    variant: textureInput.activeFocus
                        ? "focus" : "internalbg"
                    showBorder: true
                    borderWidth: textureInput.activeFocus ? 1 : -1
                    borderColor: textureInput.activeFocus
                        ? Theme.m3Primary : Theme.m3OutlineVariant

                    Text {
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: 10
                            rightMargin: 10
                        }
                        visible: textureInput.text.length === 0
                        text: "Ruta o URL de imagen, GIF o vídeo"
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: HandheldMode.enabled ? 13 : 11
                        elide: Text.ElideRight
                    }

                    TextInput {
                        id: textureInput

                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: 10
                            rightMargin: 10
                        }
                        text: String(ThemeStyle.textureSource || "")
                        property string syncedSource: String(
                            ThemeStyle.textureSource || "")
                        color: Theme.text
                        selectionColor: Theme.m3Primary
                        selectedTextColor: Theme.m3OnPrimary
                        font.family: Theme.fontUI
                        font.pixelSize: HandheldMode.enabled ? 13 : 11
                        selectByMouse: true
                        clip: true
                        inputMethodHints: Qt.ImhNoPredictiveText

                        function syncSource() {
                            const current = String(
                                ThemeStyle.textureSource || "");
                            if (textureInput.activeFocus
                                    && textureInput.text
                                        !== textureInput.syncedSource)
                                return;
                            textureInput.text = current;
                            textureInput.syncedSource = current;
                        }

                        function commit() {
                            const value = String(text || "").trim();
                            textureInput.text = value;
                            if (value !== String(
                                    ThemeStyle.textureSource || ""))
                                ThemeStyle.setTextureSource(value);
                            textureInput.syncedSource = String(
                                ThemeStyle.textureSource || "");
                        }

                        onEditingFinished: textureInput.commit()
                        onActiveFocusChanged: {
                            if (activeFocus) {
                                VirtualKeyboard.fieldFocused(textureInput);
                            } else {
                                VirtualKeyboard.fieldBlurred(textureInput);
                                textureInput.commit();
                            }
                        }
                    }
                }

                PillButton {
                    label: "Elegir"
                    icon: "folder"
                    onActivated: ThemeStyle.chooseTextureFile()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Opacidad"
                    compact: true
                    from: 5
                    to: 100
                    step: 5
                    suffix: " %"
                    value: Math.round(
                        Number(ThemeStyle.textureOpacity || 0.68) * 100)
                    onCommitted: (value) => ThemeStyle.setTextureOpacity(
                        value / 100)
                }

                PillButton {
                    visible: String(ThemeStyle.textureSource || "").length > 0
                    label: "Quitar"
                    icon: "trash"
                    onActivated: {
                        ThemeStyle.clearTextureSource();
                        textureInput.text = "";
                        textureInput.syncedSource = "";
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: String(ThemeStyle.textureSource || "").length > 0
                    ? TextureMedia.sourceSummary(ThemeStyle.textureSource,
                        ThemeStyle.homeDir)
                    : "Sin textura: el estilo Textura conserva su degradado tonal."
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: HandheldMode.enabled ? 11 : 10
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: String(ThemeStyle.texturePickError || "").length > 0
                text: String(ThemeStyle.texturePickError || "")
                color: Theme.m3Error
                font.family: Theme.fontUI
                font.pixelSize: HandheldMode.enabled ? 11 : 10
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: ThemeStyle.textureCachePreparing === true
                text: "Preparando la textura optimizada en segundo plano…"
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: HandheldMode.enabled ? 11 : 10
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                visible: String(ThemeStyle.textureCacheError || "").length > 0
                text: String(ThemeStyle.textureCacheError || "")
                color: Theme.m3Error
                font.family: Theme.fontUI
                font.pixelSize: HandheldMode.enabled ? 11 : 10
                wrapMode: Text.WordWrap
            }

            Text {
                Layout.fillWidth: true
                text: "Se aplica al estilo Textura y a sus rices. Acepta imágenes (PNG, JPG, WebP, SVG, AVIF), GIF animados, vídeos MP4/WebM/MKV/MOV y enlaces directos http(s)."
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: HandheldMode.enabled ? 11 : 10
                wrapMode: Text.WordWrap
            }
        }

        Connections {
            target: ThemeStyle
            function onTextureSourceChanged() {
                textureInput.syncSource();
            }
        }
    }
}
