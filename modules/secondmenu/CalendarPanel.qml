import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "../profile"
import "../../theme"
import "../../components"
import "../icons"
import "CalendarMath.js" as Cal

// Categoría Calendario del menú secundario: mes con el clima integrado en
// cada día a la izquierda; reloj, notificaciones/eventos y acciones a la
// derecha.
Item {
    id: root

    readonly property bool touchUi: HandheldMode.enabled

    property var notificationHistory: null
    // Estado global de la shell (no molestar, mantener despierto).
    property var quickState: null
    // El panel se marca activo al abrirse; los servicios externos y la
    // primera consulta de eventos se lanzan tras el primer fotograma para
    // que la entrada no arranque media docena de procesos a la vez.
    property bool active: false
    property bool started: false
    property bool servicesStarted: false
    property bool linkDialogRequested: false

    property string view: "notifications"
    property var selectedDay: root.today()

    signal overlayChanged(bool open)

    readonly property string selectedKey: Cal.dayKey(
        root.selectedDay.year, root.selectedDay.month, root.selectedDay.day)

    // Clima compartido con la barra (singleton WeatherService).
    readonly property var weather: WeatherService

    // Eventos locales del día, con la forma que espera DayEvents.
    readonly property var localDayEvents: LocalEvents
        .eventsForDay(root.selectedKey).map(function(event) {
            return {
                name: event.title,
                start: root.selectedKey + "T"
                    + (event.time || "00:00") + ":00",
                all_day: !event.time,
                calendar_name: event.yearly ? "Local · anual" : "Local",
                color: Theme.m3Primary,
                local_id: event.id
            };
        })

    property int remindChoice: 0
    readonly property var remindOptions: [
        { label: "Sin aviso", minutes: -1 },
        { label: "En el momento", minutes: 0 },
        { label: "15 min antes", minutes: 15 },
        { label: "1 h antes", minutes: 60 },
        { label: "1 día antes", minutes: 1440 }
    ]
    property bool yearlyChoice: false
    property int eventHour: 9
    property int eventMinute: 0
    property bool eventHasTime: false
    property bool addFormOpen: false
    property bool eventPm: false
    readonly property string eventTimeLabel: {
        const h12 = root.eventHour % 12 === 0 ? 12 : root.eventHour % 12;
        return h12 + ":" + String(root.eventMinute).padStart(2, "0")
            + (root.eventHour < 12 ? " a. m." : " p. m.");
    }

    signal notificationActivated(string entry)

    readonly property var clockLocale: Qt.locale("es_MX")
    readonly property bool use24h: ShellLayout.clock24h

    property int viewYear: new Date().getFullYear()
    property int viewMonth: new Date().getMonth() + 1

    readonly property var grid: Cal.monthGrid(root.viewYear, root.viewMonth)
    readonly property string monthLabel: Cal.monthLabel(root.viewYear, root.viewMonth)

    // Pronóstico indexado por "AAAA-MM-DD" para pintarlo dentro de las celdas.
    readonly property var weatherByDay: {
        const map = {};
        for (let i = 0; i < weather.days.length; ++i) {
            const day = weather.days[i];
            if (day && day.date)
                map[day.date] = day;
        }
        return map;
    }

    readonly property string activityLabel: session.label.length > 0
        ? (session.systemWide ? "Sistema " : "Activo ") + session.label
        : ""
    readonly property string profileSubtitle:
        root.clockLocale.toString(clock.date, "dddd d 'de' MMMM")
        + (root.activityLabel.length > 0 ? "  ·  " + root.activityLabel : "")
    readonly property string periodLabel: {
        if (root.use24h)
            return "";
        const raw = root.clockLocale.toString(clock.date, "ap")
            .replace(/[^A-Za-z]/g, "").toUpperCase();
        if (raw.length >= 2)
            return raw.charAt(0) + "." + raw.charAt(1) + ".";
        return raw;
    }
    readonly property string clockSubtitle: {
        const parts = [];
        if (root.periodLabel.length > 0)
            parts.push(root.periodLabel);
        if (root.activityLabel.length > 0)
            parts.push(root.activityLabel);
        return parts.join(" · ");
    }
    readonly property string clockTime: {
        const minute = clock.date.getMinutes();
        if (root.use24h) {
            const hour24 = clock.date.getHours();
            return (hour24 < 10 ? "0" : "") + hour24 + ":"
                + (minute < 10 ? "0" : "") + minute;
        }
        const hour = clock.date.getHours() % 12;
        const hour12 = hour === 0 ? 12 : hour;
        return (hour12 < 10 ? "0" : "") + hour12 + ":"
            + (minute < 10 ? "0" : "") + minute;
    }
    readonly property string selectedDayLabel: {
        const date = new Date(
            root.selectedDay.year, root.selectedDay.month - 1,
            root.selectedDay.day);
        return root.clockLocale.toString(date, "dddd d 'de' MMMM");
    }

    // Cambiar de año mueve viewMonth y viewYear a la vez: se agrupa el
    // recálculo en un solo turno para no lanzar dos kabuto-gcal events.
    property bool rangeUpdateQueued: false
    function queueRangeUpdate() {
        if (root.rangeUpdateQueued)
            return;
        root.rangeUpdateQueued = true;
        Qt.callLater(function() {
            root.rangeUpdateQueued = false;
            root.updateRange();
        });
    }
    onViewYearChanged: root.queueRangeUpdate()
    onViewMonthChanged: root.queueRangeUpdate()

    function today() {
        const now = new Date();
        return {
            year: now.getFullYear(),
            month: now.getMonth() + 1,
            day: now.getDate()
        };
    }

    function setView(value) {
        if (value !== "events" && value !== "notifications")
            return;
        if (root.view === value)
            return;

        root.view = value;
        settings.setView(value);
    }

    function selectDay(year, month, day) {
        root.selectedDay = { year: year, month: month, day: day };
    }

    function openLinkDialog() {
        root.linkDialogRequested = true;
        linkDialogLoader.active = true;
        if (linkDialogLoader.item)
            linkDialogLoader.item.opened = true;
        root.overlayChanged(true);
    }

    Timer {
        id: startupTimer
        interval: 90
        repeat: false
        onTriggered: root.startUp()
    }

    Timer {
        id: servicesTimer
        interval: 80
        repeat: false
        onTriggered: root.servicesStarted = true
    }

    function startUp() {
        if (!root.active || root.started)
            return;
        root.started = true;
        root.updateRange();
        servicesTimer.restart();
    }

    onActiveChanged: {
        if (root.active && !root.started)
            startupTimer.restart();
    }

    function updateRange() {
        if (!root.started)
            return;
        const first = new Date(root.viewYear, root.viewMonth - 1, 1);
        const last = new Date(root.viewYear, root.viewMonth, 0);
        const from = new Date(first.getFullYear(), first.getMonth() - 1, 1);
        const to = new Date(last.getFullYear(), last.getMonth() + 1, 0);
        calendar.setRange(
            Cal.dayKey(from.getFullYear(), from.getMonth() + 1, from.getDate()),
            Cal.dayKey(to.getFullYear(), to.getMonth() + 1, to.getDate())
        );
    }

    function resetToToday() {
        const now = new Date();
        root.viewYear = now.getFullYear();
        root.viewMonth = now.getMonth() + 1;
        root.selectDay(now.getFullYear(), now.getMonth() + 1, now.getDate());
    }

    function shiftMonth(delta) {
        let month = root.viewMonth + delta;
        let year = root.viewYear;
        while (month < 1) {
            month += 12;
            year -= 1;
        }
        while (month > 12) {
            month -= 12;
            year += 1;
        }
        root.viewMonth = month;
        root.viewYear = year;
        root.selectDay(
            year, month, Math.min(root.selectedDay.day, Cal.monthDays(year, month)));
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    ProfileService {
        id: profile
    }

    SessionService {
        id: session
        active: root.servicesStarted
    }

    PanelSettings {
        id: settings
        onLoadedChanged: {
            if (settings.loaded)
                root.view = settings.view;
        }
    }

    NotificationSoundSettings {
        id: notificationSound
    }

    CalendarService {
        id: calendar
        active: root.started
    }

    Row {
        id: mainLayout
        anchors.fill: parent
        spacing: 12

        // ── Calendario del mes con pronóstico en cada día ─────────────
        StyledSurface {
            id: calendarCard
            width: mainLayout.width - rightColumn.width - mainLayout.spacing
            height: mainLayout.height
            radius: Theme.radius
            variant: "card"
            showBorder: false

            Column {
                id: calendarInner
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 14
                anchors.bottomMargin: 14
                spacing: 8

                Item {
                    id: monthHeader
                    width: parent.width
                    height: root.touchUi ? 44 : 30

                    // El badge G abre el diálogo de calendarios enlazados.
                    StyledSurface {
                        id: googleBadge
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.touchUi ? 40 : 24
                        height: root.touchUi ? 40 : 24
                        radius: width / 2
                        variant: calendar.linked ? "primary" : "chip"
                        showBorder: false

                        Text {
                            anchors.centerIn: parent
                            text: "G"
                            color: calendar.linked
                                ? Theme.surfaceItemColor("primary")
                                : Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchUi ? 14 : 12
                            font.weight: Font.DemiBold
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            cursorShape: Qt.PointingHandCursor
                        }

                        ActionButton {
                            anchors.fill: parent
                            label: "Calendarios de Google"
                            description: calendar.linked
                                ? "Editar los calendarios vinculados"
                                : "Vincular un calendario de Google"
                            focusRadius: googleBadge.width / 2
                            onClicked: root.openLinkDialog()
                        }
                    }

                    Row {
                        anchors.left: googleBadge.right
                        anchors.leftMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5

                        Text {
                            text: Cal.monthName(root.viewMonth)
                            color: Theme.text
                            font.family: Theme.fontUI
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }

                        Text {
                            text: root.viewYear
                            color: Theme.m3Primary
                            font.family: Theme.fontUI
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3

                        StyledSurface {
                            id: todayButton
                            anchors.verticalCenter: parent.verticalCenter
                            width: root.touchUi ? 52 : 44
                            height: root.touchUi ? 40 : 24
                            radius: height / 2
                            variant: todayHover.hovered ? "focus" : "chip"
                            showBorder: false

                            Text {
                                anchors.centerIn: parent
                                text: "Hoy"
                                color: Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchUi ? 12 : 10
                                font.weight: Font.DemiBold
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: todayHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            ActionButton {
                                anchors.fill: parent
                                label: "Hoy"
                                description: "Ir al día de hoy"
                                focusRadius: todayButton.height / 2
                                onClicked: root.resetToToday()
                            }
                        }

                        Item {
                            id: prevButton
                            anchors.verticalCenter: parent.verticalCenter
                            width: root.touchUi ? 40 : 24
                            height: root.touchUi ? 40 : 24

                            StyledSurface {
                                anchors.fill: parent
                                radius: width / 2
                                variant: prevHover.hovered ? "focus" : "chip"
                                showBorder: false
                                opacity: root.touchUi || prevHover.hovered ? 1 : 0
                            }

                            LineIcon {
                                anchors.centerIn: parent
                                name: "chevron-left"
                                size: root.touchUi ? 20 : 18
                                color: Theme.iconTint
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: prevHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            ActionButton {
                                anchors.fill: parent
                                label: "Mes anterior"
                                description: "Mostrar el mes anterior"
                                focusRadius: prevButton.width / 2
                                onClicked: root.shiftMonth(-1)
                            }
                        }

                        Item {
                            id: nextButton
                            anchors.verticalCenter: parent.verticalCenter
                            width: root.touchUi ? 40 : 24
                            height: root.touchUi ? 40 : 24

                            StyledSurface {
                                anchors.fill: parent
                                radius: width / 2
                                variant: nextHover.hovered ? "focus" : "chip"
                                showBorder: false
                                opacity: root.touchUi || nextHover.hovered ? 1 : 0
                            }

                            LineIcon {
                                anchors.centerIn: parent
                                name: "chevron-right"
                                size: root.touchUi ? 20 : 18
                                color: Theme.iconTint
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: nextHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            ActionButton {
                                anchors.fill: parent
                                label: "Mes siguiente"
                                description: "Mostrar el mes siguiente"
                                focusRadius: nextButton.width / 2
                                onClicked: root.shiftMonth(1)
                            }
                        }
                    }
                }

                Item {
                    id: weekdayRow
                    width: parent.width
                    height: 16

                    Row {
                        anchors.fill: parent

                        Repeater {
                            model: Cal.WEEKDAY_LABELS

                            delegate: Text {
                                width: weekdayRow.width / 7
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }

                Item {
                    id: gridArea
                    width: parent.width
                    height: parent.height - monthHeader.height - weekdayRow.height
                        - 2 * calendarInner.spacing

                    Column {
                        id: weeksColumn
                        anchors.fill: parent
                        spacing: 4

                        Repeater {
                            model: root.grid

                            delegate: Row {
                                id: weekRow
                                width: weeksColumn.width
                                height: (weeksColumn.height
                                    - 5 * weeksColumn.spacing) / 6

                                Repeater {
                                    model: modelData

                                    delegate: Item {
                                        id: cellItem
                                        property var cell: modelData
                                        property bool today: cell.current
                                            && Cal.isToday(cell.year, cell.month, cell.day)
                                        property bool selected: Cal.isSameDay(
                                            root.selectedDay,
                                            {
                                                year: cell.year,
                                                month: cell.month,
                                                day: cell.day
                                            })
                                        property var colors: Cal.colorsForDay(
                                            calendar.byDay, cell.year, cell.month,
                                            cell.day, calendar.calendarIds())
                                        property bool hasLocal:
                                            LocalEvents.hasEvents(Cal.dayKey(
                                                cell.year, cell.month, cell.day))
                                        property var forecast: root.weatherByDay[
                                            Cal.dayKey(cell.year, cell.month, cell.day)]
                                            || null

                                        width: weekRow.width / 7
                                        height: weekRow.height

                                        Rectangle {
                                            id: cellBackground
                                            anchors.fill: parent
                                            anchors.margins: 2
                                            radius: 10
                                            color: cellItem.selected
                                                ? Theme.m3Primary
                                                : (cellItem.today
                                                    ? Qt.alpha(Theme.m3Primary, 0.18)
                                                    : (cellHover.hovered
                                                        && cellItem.cell.current
                                                        ? Theme.chipHover
                                                        : Qt.alpha(Theme.chipHover, 0.55)))
                                            border.width: cellItem.today
                                                && !cellItem.selected ? 1 : 0
                                            border.color: Theme.m3Primary
                                            opacity: cellItem.cell.current ? 1 : 0.4

                                            Behavior on color {
                                                ColorAnimation {
                                                    duration: Theme.durFast
                                                    easing.type: Easing.OutQuart
                                                }
                                            }
                                        }

                                        HoverHandler {
                                            enabled: !HandheldMode.enabled
                                            id: cellHover
                                            cursorShape: Qt.PointingHandCursor
                                        }

                                        Text {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.leftMargin: 8
                                            anchors.topMargin: 6
                                            text: cellItem.cell.day
                                            color: cellItem.selected
                                                ? Theme.m3OnPrimary
                                                : (cellItem.cell.current
                                                    ? Theme.text : Theme.textDim)
                                            font.family: Theme.fontUI
                                            font.pixelSize: 11
                                            font.weight: cellItem.today || cellItem.selected
                                                ? Font.DemiBold : Font.Normal
                                        }

                                        // Puntos de calendarios con eventos (tope 3).
                                        Row {
                                            anchors.left: parent.left
                                            anchors.bottom: parent.bottom
                                            anchors.leftMargin: 8
                                            anchors.bottomMargin: 7
                                            spacing: 2
                                            visible: (cellItem.colors.length > 0
                                                || cellItem.hasLocal)
                                                && !(cellItem.selected && cellItem.width >= 96)
                                            z: 2

                                            Repeater {
                                                model: cellItem.colors.length > 3
                                                    ? [Theme.textDim]
                                                    : cellItem.colors

                                                delegate: Rectangle {
                                                    width: 4
                                                    height: 4
                                                    radius: 2
                                                    color: modelData
                                                }
                                            }

                                            Rectangle {
                                                visible: cellItem.hasLocal
                                                width: 4
                                                height: 4
                                                radius: 2
                                                color: Theme.m3Primary
                                            }
                                        }

                                        // Etiqueta "Evento" sobre el día elegido:
                                        // sólo en celdas anchas donde no pisa el
                                        // número del día; en estrechas quedan los
                                        // puntos de color.
                                        StyledSurface {
                                            id: eventPill
                                            visible: (cellItem.colors.length > 0
                                                    || cellItem.hasLocal)
                                                && cellItem.selected
                                                && cellItem.width >= 96
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.topMargin: 6
                                            anchors.rightMargin: 6
                                            height: 16
                                            width: eventText.implicitWidth + 10
                                            radius: 8
                                            variant: "primaryFocus"
                                            showBorder: false
                                            z: 2

                                            Text {
                                                id: eventText
                                                anchors.centerIn: parent
                                                text: "Evento"
                                                color: Theme.surfaceItemColor("primary")
                                                font.family: Theme.fontUI
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                            }
                                        }

                                        // Clima del día: icono y máxima. En
                                        // celdas estrechas con eventos se oculta
                                        // para no pisar los puntos de color.
                                        Row {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: parent.bottom
                                            anchors.bottomMargin: 6
                                            spacing: 3
                                            visible: cellItem.forecast !== null
                                                && !isNaN(cellItem.forecast.max)
                                                && cellItem.width >= 64
                                                && (cellItem.colors.length === 0
                                                    || cellItem.width >= 96)
                                            z: 2

                                            IconImage {
                                                anchors.verticalCenter: parent.verticalCenter
                                                implicitSize: 14
                                                source: IconResolver.firstOf([
                                                    weather.iconFor(cellItem.forecast
                                                        ? cellItem.forecast.code : -1),
                                                    "weather-few-clouds"
                                                ])
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: cellItem.selected
                                                        ? Theme.m3OnPrimary
                                                        : (cellItem.cell.current
                                                            ? Theme.iconTint
                                                            : Theme.iconTintMuted)
                                                }
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: cellItem.forecast
                                                    ? cellItem.forecast.max + "°" : ""
                                                color: cellItem.selected
                                                    ? Theme.m3OnPrimary
                                                    : (cellItem.cell.current
                                                        ? Theme.text : Theme.textDim)
                                                font.family: Theme.fontUI
                                                font.pixelSize: 10
                                                font.weight: Font.Medium
                                            }
                                        }

                                        ActionButton {
                                            anchors.fill: parent
                                            label: "Día " + cellItem.cell.day
                                                + " de " + Cal.monthName(
                                                    cellItem.cell.month)
                                                + " de " + cellItem.cell.year
                                            description: (cellItem.today
                                                    ? "Hoy. " : "")
                                                + (cellItem.selected
                                                    ? "Seleccionado"
                                                    : "Seleccionar día")
                                            checkable: true
                                            checked: cellItem.selected
                                            focusRadius: 10
                                            onClicked: root.selectDay(
                                                cellItem.cell.year,
                                                cellItem.cell.month,
                                                cellItem.cell.day)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── Columna derecha: reloj, notificaciones/eventos ────────────
        Column {
            id: rightColumn
            width: Math.max(220, Math.min(280,
                Math.round(mainLayout.width * 0.36)))
            height: mainLayout.height
            spacing: 10

            Item {
                id: clockHeader
                width: parent.width
                height: 74

                Column {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0

                    Text {
                        text: root.clockTime
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: 46
                        font.weight: Font.DemiBold
                        lineHeight: 0.95
                    }

                    Text {
                        text: root.clockSubtitle
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        width: rightColumn.width - weatherPill.width - 8
                    }
                }

                StyledSurface {
                    id: weatherPill
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.topMargin: 4
                    visible: weather.ready
                    width: weatherPillRow.width + 20
                    height: 30
                    radius: 15
                    variant: "primary"
                    showBorder: false

                    Row {
                        id: weatherPillRow
                        anchors.centerIn: parent
                        spacing: 5

                        IconImage {
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: 15
                            source: IconResolver.firstOf([
                                weather.iconFor(weather.code), "weather-few-clouds"
                            ])
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.surfaceItemColor("primary")
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: isNaN(weather.temperature)
                                ? "" : Math.round(weather.temperature) + "°C"
                            color: Theme.surfaceItemColor("primary")
                            font.family: Theme.fontUI
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }

            Item {
                id: switchRow
                width: parent.width
                height: root.touchUi ? 44 : 28

                Row {
                    anchors.fill: parent
                    spacing: 4

                    Repeater {
                        model: [
                            { key: "notifications", label: "Notificaciones" },
                            { key: "events", label: "Eventos" }
                        ]

                        delegate: Item {
                            id: viewButton
                            required property var modelData
                            readonly property bool active: root.view === modelData.key
                            width: (switchRow.width - 4) / 2
                            height: switchRow.height

                            StyledSurface {
                                anchors.fill: parent
                                radius: 12
                                variant: viewButton.active
                                    ? "primary"
                                    : (viewHover.hovered ? "focus" : "chip")
                                showBorder: false
                            }

                            Text {
                                anchors.centerIn: parent
                                text: viewButton.modelData.label
                                color: viewButton.active
                                    ? Theme.surfaceItemColor("primary")
                                    : Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchUi ? 12 : 10
                                font.weight: viewButton.active
                                    ? Font.DemiBold : Font.Normal
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: viewHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            ActionButton {
                                anchors.fill: parent
                                label: "Ver " + viewButton.modelData.label
                                description: "Cambiar la vista de la columna derecha"
                                checkable: true
                                checked: viewButton.active
                                focusRadius: 12
                                onClicked: root.setView(viewButton.modelData.key)
                            }
                        }
                    }
                }
            }

            Item {
                id: rightContent
                width: parent.width
                height: rightColumn.height - clockHeader.height - switchRow.height
                    - 2 * rightColumn.spacing

                NotificationHistory {
                    anchors.fill: parent
                    visible: root.view === "notifications"
                    model: root.notificationHistory
                    quickState: root.quickState
                    showTitle: true
                    showVolumeControl: true
                    volume: notificationSound.volume
                    onVolumeCommitted: (value) =>
                        notificationSound.setVolume(value)
                    onNotificationActivated: (entry) =>
                        root.notificationActivated(entry)
                }

                Loader {
                    id: eventsCardLoader
                    anchors.fill: parent
                    active: root.view === "events"
                    visible: active
                    sourceComponent: Component {
                        StyledSurface {
                            id: eventsCard
                            anchors.fill: parent
                            visible: root.view === "events"
                            radius: Theme.radius
                            variant: "card"
                            showBorder: false

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 8

                                RowLayout {
                                    id: eventsHeader
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 22
                                    spacing: 8

                                    Text {
                                        text: "Eventos"
                                        color: Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        horizontalAlignment: Text.AlignRight
                                        text: root.selectedDayLabel
                                        color: Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }

                                Text {
                                    id: eventsHint
                                    readonly property var firstError:
                                        calendar.errors && calendar.errors.length > 0
                                            ? calendar.errors[0] : null
                                    readonly property string notice: {
                                        if (!calendar.ready && calendar.loading)
                                            return "Cargando eventos…";
                                        if (firstError !== null) {
                                            const msg = String(firstError.message
                                                || firstError || "");
                                            return msg.length > 0
                                                ? "No se pudieron leer eventos: " + msg
                                                : "No se pudieron leer eventos";
                                        }
                                        if (!calendar.linked)
                                            return "Vincula un calendario con el botón G";
                                        if (calendar.stale)
                                            return "Mostrando eventos en caché; sin conexión";
                                        return "";
                                    }
                                    Layout.fillWidth: true
                                    visible: notice.length > 0
                                    text: notice
                                    color: firstError !== null
                                        ? Theme.m3Error : Theme.textDim
                                    font.family: Theme.fontUI
                                    font.pixelSize: 10
                                    wrapMode: Text.WordWrap
                                }

                                DayEvents {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.minimumHeight: 0
                                    visible: !root.addFormOpen
                                    showCard: false
                                    emptyLabel: !calendar.ready && calendar.loading
                                        ? "Cargando eventos…"
                                        : "Sin eventos este día"
                                    events: root.localDayEvents.concat(
                                        calendar.eventsForDay(root.selectedKey))
                                    onDeleteRequested: (id) =>
                                        LocalEvents.removeEvent(id)
                                }

                                // Agregar un evento local al día seleccionado.
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: root.touchUi ? 40 : 30
                                    visible: !root.addFormOpen

                                    StyledSurface {
                                        anchors.fill: parent
                                        radius: Theme.radius
                                        variant: "chip"
                                        showBorder: false
                                    }

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 6

                                        LineIcon {
                                            name: "plus"
                                            size: 14
                                            color: Theme.iconTint
                                        }

                                        Text {
                                            text: "Nuevo evento"
                                            color: Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: root.touchUi ? 13 : 12
                                        }
                                    }

                                    ActionButton {
                                        anchors.fill: parent
                                        label: "Nuevo evento"
                                        description: "Agregar un evento local al día seleccionado"
                                        focusRadius: Theme.radius
                                        onClicked: root.addFormOpen = true
                                    }
                                }

                                // El formulario sustituye a la lista mientras está
                                // abierto y se desplaza si el panel es bajo: así sus
                                // botones nunca quedan fuera de la tarjeta.
                                Flickable {
                                    id: eventFormScroll
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.minimumHeight: 0
                                    visible: root.addFormOpen
                                    clip: true
                                    contentWidth: width
                                    contentHeight: addForm.implicitHeight
                                    boundsBehavior: Flickable.StopAtBounds
                                    interactive: contentHeight > height

                                    Column {
                                        id: addForm
                                        width: parent.width
                                        height: implicitHeight
                                        spacing: 6
                                        visible: root.addFormOpen
                                        Flow {
                                            width: parent.width
                                            height: childrenRect.height
                                            spacing: 6

                                            Repeater {
                                                model: [
                                                    { label: "Cumpleaños", yearly: true },
                                                    { label: "Reunión", yearly: false },
                                                    { label: "Pago", yearly: false },
                                                    { label: "Viaje", yearly: false },
                                                    { label: "Salud", yearly: false }
                                                ]

                                                delegate: Item {
                                                    required property var modelData
                                                    width: chipText.implicitWidth + 18
                                                    height: 26

                                                    StyledSurface {
                                                        anchors.fill: parent
                                                        radius: Theme.radius
                                                        variant: "chip"
                                                        showBorder: false
                                                    }

                                                    Text {
                                                        id: chipText
                                                        anchors.centerIn: parent
                                                        text: modelData.label
                                                        color: Theme.text
                                                        font.family: Theme.fontUI
                                                        font.pixelSize: 11
                                                    }

                                                    ActionButton {
                                                        anchors.fill: parent
                                                        label: modelData.label
                                                        description: "Usar este título para el evento"
                                                        focusRadius: Theme.radius
                                                        onClicked: {
                                                            titleInput.text =
                                                                modelData.label;
                                                            root.yearlyChoice =
                                                                modelData.yearly;
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        StyledSurface {
                                            width: parent.width
                                            height: 32
                                            radius: Theme.radius
                                            variant: titleInput.activeFocus
                                                ? "focus" : "internalbg"
                                            showBorder: true
                                            borderWidth: titleInput.activeFocus ? 1 : -1
                                            borderColor: titleInput.activeFocus
                                                ? Theme.m3Primary : Theme.m3OutlineVariant

                                            Text {
                                                anchors {
                                                    left: parent.left
                                                    verticalCenter: parent.verticalCenter
                                                    leftMargin: 10
                                                }
                                                visible: titleInput.text.length === 0
                                                text: "Nuevo evento local…"
                                                color: Theme.textDim
                                                font.family: Theme.fontUI
                                                font.pixelSize: 12
                                            }

                                            TextInput {
                                                id: titleInput
                                                anchors {
                                                    left: parent.left
                                                    right: parent.right
                                                    verticalCenter: parent.verticalCenter
                                                    leftMargin: 10
                                                    rightMargin: 10
                                                }
                                                color: Theme.text
                                                selectionColor: Theme.m3Primary
                                                selectedTextColor: Theme.m3OnPrimary
                                                font.family: Theme.fontUI
                                                font.pixelSize: 12
                                                clip: true
                                                selectByMouse: true
                                                inputMethodHints:
                                                    Qt.ImhNoPredictiveText
                                                onActiveFocusChanged: {
                                                    if (activeFocus)
                                                        VirtualKeyboard.fieldFocused(
                                                            titleInput);
                                                    else
                                                        VirtualKeyboard.fieldBlurred(
                                                            titleInput);
                                                }
                                            }
                                        }

                                        Flow {
                                            width: parent.width
                                            height: childrenRect.height
                                            spacing: 6

                                            Item {
                                                width: 110
                                                height: 30

                                                StyledSurface {
                                                    anchors.fill: parent
                                                    radius: Theme.radius
                                                    variant: "chip"
                                                    showBorder: false
                                                }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: root.eventHasTime
                                                        ? root.eventTimeLabel
                                                        : "Hora"
                                                    color: Theme.text
                                                    font.family: Theme.fontUI
                                                    font.pixelSize: 12
                                                }

                                                ActionButton {
                                                    anchors.fill: parent
                                                    label: "Elegir hora"
                                                    description: root.eventHasTime
                                                        ? "Hora del evento: " + root.eventTimeLabel
                                                        : "El evento no tiene hora"
                                                    focusRadius: Theme.radius
                                                    onClicked: timePicker.visible = true
                                                }
                                            }

                                            Item {
                                                width: remindText.implicitWidth + 18
                                                height: 30

                                                StyledSurface {
                                                    anchors.fill: parent
                                                    radius: Theme.radius
                                                    variant: remindHover.hovered
                                                        ? "focus" : "chip"
                                                    showBorder: false
                                                }

                                                Text {
                                                    id: remindText
                                                    anchors.centerIn: parent
                                                    text: "Aviso: " + root.remindOptions[
                                                        root.remindChoice].label
                                                    color: Theme.text
                                                    font.family: Theme.fontUI
                                                    font.pixelSize: 11
                                                }

                                                HoverHandler {
                                                    enabled: !HandheldMode.enabled
                                                    id: remindHover
                                                    cursorShape: Qt.PointingHandCursor
                                                }

                                                ActionButton {
                                                    anchors.fill: parent
                                                    label: "Aviso: " + root.remindOptions[
                                                        root.remindChoice].label
                                                    description: "Cambiar el aviso del evento"
                                                    focusRadius: Theme.radius
                                                    onClicked: root.remindChoice =
                                                        (root.remindChoice + 1)
                                                        % root.remindOptions.length
                                                }
                                            }

                                            Item {
                                                width: yearlyText.implicitWidth + 18
                                                height: 30

                                                StyledSurface {
                                                    anchors.fill: parent
                                                    radius: Theme.radius
                                                    variant: root.yearlyChoice
                                                        ? "primary"
                                                        : (yearlyHover.hovered
                                                            ? "focus" : "chip")
                                                    showBorder: false
                                                }

                                                Text {
                                                    id: yearlyText
                                                    anchors.centerIn: parent
                                                    text: "Cada año"
                                                    color: root.yearlyChoice
                                                        ? Theme.surfaceItemColor("primary")
                                                        : Theme.text
                                                    font.family: Theme.fontUI
                                                    font.pixelSize: 11
                                                }

                                                HoverHandler {
                                                    enabled: !HandheldMode.enabled
                                                    id: yearlyHover
                                                    cursorShape: Qt.PointingHandCursor
                                                }

                                                ActionButton {
                                                    anchors.fill: parent
                                                    label: "Cada año"
                                                    description: "Repetir el evento todos los años"
                                                    checkable: true
                                                    checked: root.yearlyChoice
                                                    focusRadius: Theme.radius
                                                    onClicked: root.yearlyChoice =
                                                        !root.yearlyChoice
                                                }
                                            }

                                            Item {
                                                width: 76
                                                height: 30

                                                StyledSurface {
                                                    anchors.fill: parent
                                                    radius: Theme.radius
                                                    variant: cancelHover.hovered
                                                        ? "focus" : "chip"
                                                    showBorder: false
                                                }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "Cancelar"
                                                    color: Theme.text
                                                    font.family: Theme.fontUI
                                                    font.pixelSize: 11
                                                }

                                                HoverHandler {
                                                    enabled: !HandheldMode.enabled
                                                    id: cancelHover
                                                    cursorShape: Qt.PointingHandCursor
                                                }

                                                ActionButton {
                                                    anchors.fill: parent
                                                    label: "Cancelar evento"
                                                    description: "Cerrar el formulario sin agregar el evento"
                                                    focusRadius: Theme.radius
                                                    onClicked: {
                                                        titleInput.text = "";
                                                        root.addFormOpen = false;
                                                        VirtualKeyboard.fieldBlurred(
                                                            titleInput);
                                                    }
                                                }
                                            }

                                            Item {
                                                width: 76
                                                height: 30
                                                opacity: titleInput.text.trim().length > 0
                                                    ? 1 : 0.5

                                                StyledSurface {
                                                    anchors.fill: parent
                                                    radius: Theme.radius
                                                    variant: "primary"
                                                    showBorder: false
                                                }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "Agregar"
                                                    color: Theme.surfaceItemColor("primary")
                                                    font.family: Theme.fontUI
                                                    font.pixelSize: 11
                                                    font.weight: Font.DemiBold
                                                }

                                                HoverHandler {
                                                    enabled: !HandheldMode.enabled
                                                    id: addHover
                                                    cursorShape: Qt.PointingHandCursor
                                                }

                                                ActionButton {
                                                    anchors.fill: parent
                                                    label: "Agregar evento"
                                                    description: "Guardar el evento local en el día seleccionado"
                                                    enabled: titleInput.text.trim()
                                                        .length > 0
                                                    focusRadius: Theme.radius
                                                    onClicked: {
                                                        LocalEvents.addEvent(
                                                            titleInput.text,
                                                            root.selectedKey,
                                                            root.eventHasTime
                                                                ? String(root.eventHour)
                                                                    .padStart(2, "0")
                                                                    + ":"
                                                                    + String(root.eventMinute)
                                                                        .padStart(2, "0")
                                                                : "",
                                                            root.remindOptions[
                                                                root.remindChoice].minutes,
                                                            root.yearlyChoice);
                                                        titleInput.text = "";
                                                        root.addFormOpen = false;
                                                        VirtualKeyboard.fieldBlurred(
                                                            titleInput);
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Selector flotante de hora para eventos locales.
    Item {
        id: timePicker
        anchors.fill: parent
        visible: false
        z: 50

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Theme.shadowColor, 0.66)
            MouseArea {
                anchors.fill: parent
                onClicked: timePicker.visible = false
            }
        }

        Item {
            anchors.centerIn: parent
            // En pantallas muy estrechas el diálogo no pasa del alto útil:
            // las ruedas se acortan con el hueco y el título se trunca.
            width: Math.min(300, Math.max(220, parent.width - 32))
            height: Math.min(260, Math.max(200, parent.height - 32))

            StyledSurface {
                anchors.fill: parent
                radius: Theme.radius + 6
                variant: "popup"
                showBorder: true
            }

            Column {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.max(0, parent.width - 12)
                    horizontalAlignment: Text.AlignHCenter
                    text: root.eventTimeLabel
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 34
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 18

                    Repeater {
                        model: [
                            { label: "Hora", max: 12, hour: true },
                            { label: "Min", max: 60, hour: false }
                        ]

                        delegate: Column {
                            required property var modelData
                            spacing: 4

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: 11
                            }

                            ListView {
                                id: wheel
                                width: 64
                                height: Math.max(54, Math.min(90,
                                    parent.parent.parent.height - 130))
                                clip: true
                                model: modelData.max
                                snapMode: ListView.SnapToItem
                                highlightRangeMode: ListView.StrictlyEnforceRange
                                preferredHighlightBegin: 30
                                preferredHighlightEnd: 60
                                currentIndex: modelData.hour
                                    ? (root.eventHour % 12)
                                    : root.eventMinute
                                onCurrentIndexChanged: {
                                    root.eventHasTime = true;
                                    if (modelData.hour) {
                                        root.eventHour = currentIndex
                                            + (root.eventPm ? 12 : 0);
                                    } else {
                                        root.eventMinute = currentIndex;
                                    }
                                }

                                delegate: Text {
                                    required property int index
                                    width: 64
                                    height: 30
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: modelData.hour
                                        ? String(index === 0 ? 12 : index)
                                        : String(index).padStart(2, "0")
                                    color: index === wheel.currentIndex
                                        ? Theme.m3Primary : Theme.textDim
                                    font.family: Theme.fontUI
                                    font.pixelSize: index === wheel.currentIndex
                                        ? 20 : 14
                                    font.weight: index === wheel.currentIndex
                                        ? Font.DemiBold : Font.Normal

                                    TapHandler {
                                        onTapped: wheel.currentIndex = index
                                    }
                                }
                            }
                        }
                    }

                    Column {
                        spacing: 4

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: " "
                            font.pixelSize: 11
                        }

                        Repeater {
                            model: ["a. m.", "p. m."]

                            delegate: Item {
                                required property string modelData
                                width: 56
                                height: 42

                                StyledSurface {
                                    anchors.fill: parent
                                    radius: Theme.radius
                                    variant: (modelData === "p. m.")
                                        === root.eventPm
                                        ? "primary" : "chip"
                                    showBorder: false
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: (modelData === "p. m.")
                                        === root.eventPm
                                        ? Theme.surfaceItemColor("primary")
                                        : Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 12
                                }

                                    ActionButton {
                                        anchors.fill: parent
                                        label: "Usar " + modelData
                                        description: modelData === "p. m."
                                            ? "Horario de tarde"
                                            : "Horario de mañana"
                                        checkable: true
                                        checked: (modelData === "p. m.")
                                            === root.eventPm
                                        focusRadius: Theme.radius
                                        onClicked: {
                                            root.eventHasTime = true;
                                            root.eventPm = modelData === "p. m.";
                                            root.eventHour = (root.eventHour % 12)
                                                + (root.eventPm ? 12 : 0);
                                        }
                                    }
                            }
                        }
                    }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10

                    Repeater {
                        model: ["Sin hora", "Listo"]

                        delegate: Item {
                            required property string modelData
                            width: 90
                            height: 30

                            StyledSurface {
                                anchors.fill: parent
                                radius: Theme.radius
                                variant: modelData === "Listo"
                                    ? "primary" : "chip"
                                showBorder: false
                            }

                            Text {
                                anchors.centerIn: parent
                                text: modelData
                                color: modelData === "Listo"
                                    ? Theme.surfaceItemColor("primary")
                                    : Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: 12
                            }

                            ActionButton {
                                anchors.fill: parent
                                label: modelData
                                description: modelData === "Sin hora"
                                    ? "Quitar la hora del evento"
                                    : "Confirmar la hora del evento"
                                focusRadius: Theme.radius
                                onClicked: {
                                    if (modelData === "Sin hora")
                                        root.eventHasTime = false;
                                    else
                                        root.eventHasTime = true;
                                    timePicker.visible = false;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // El diálogo de calendarios enlazados sólo se monta al pulsar la G.
    Loader {
        id: linkDialogLoader
        anchors.fill: parent
        active: false
        onLoaded: {
            if (root.linkDialogRequested && item)
                item.opened = true;
        }
        sourceComponent: Component {
            CalendarLinkDialog {
                anchors.fill: parent
                calendars: calendar.calendars
                onChanged: calendar.refresh()
                onClosed: root.overlayChanged(false)
            }
        }
    }

    Component.onCompleted: {
        if (root.active && !root.started)
            startupTimer.restart();
    }
    Component.onDestruction: root.overlayChanged(false)
}
