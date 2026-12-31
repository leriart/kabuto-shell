pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Eventos locales del calendario de Kabuto Shell: cumpleaños, pendientes y
// recordatorios que viven sólo en esta máquina, sin cuentas ni
// sincronización. Adaptado de theme/LocalEvents.qml de Caparazón Shell
// (GPL-3.0, ver FORK.md/CONTRIBUTING.md) con la ruta XDG de Kabuto.
//
// Se guardan en $XDG_CONFIG_HOME/kabuto/local-events.json. Cada evento puede
// repetirse cada año (cumpleaños) y avisar con una notificación en el momento
// o antes (15 min, 1 h, 1 día). El aviso se marca por ocurrencia para no
// repetirlo. El singleton se referencia desde shell.qml para avisar aunque el
// calendario esté cerrado.
QtObject {
    id: root

    readonly property string configDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/kabuto";
    }
    readonly property string configPath: root.configDir
        + "/local-events.json"

    property var events: []
    property bool loaded: false
    // Serializa las escrituras: addEvent+checkReminders o el aviso periódico
    // pueden llamar a save() en el mismo tick y Process ignora el segundo
    // comando si el primero sigue en marcha.
    property bool savePending: false

    function save() {
        if (!root.loaded)
            return;
        if (writer.running) {
            root.savePending = true;
            return;
        }
        root.savePending = false;
        writer.command = [
            "kabuto-state", "merge", root.configPath,
            JSON.stringify({ events: root.events })
        ];
        writer.running = true;
    }

    function addEvent(title, date, time, remindMinutes, repeatYearly) {
        const clean = String(title || "").trim();
        if (clean.length === 0 || !date)
            return;
        const next = root.events.slice();
        next.push({
            id: Date.now().toString(36) + Math.floor(Math.random() * 1e6),
            title: clean,
            date: date,
            time: time || "",
            remind: remindMinutes,
            yearly: repeatYearly === true,
            notifiedFor: ""
        });
        root.events = next;
        root.save();
        root.checkReminders();
    }

    function removeEvent(id) {
        const next = root.events.filter(function(event) {
            return event.id !== id;
        });
        if (next.length === root.events.length)
            return;
        root.events = next;
        root.save();
    }

    // Eventos que caen en un día "AAAA-MM-DD", incluidos los anuales.
    function eventsForDay(key) {
        const monthDay = String(key || "").substr(5);
        return root.events.filter(function(event) {
            if (!event || !event.date)
                return false;
            return event.date === key
                || (event.yearly === true
                    && String(event.date).substr(5) === monthDay);
        });
    }

    function hasEvents(key) {
        return root.eventsForDay(key).length > 0;
    }

    function occurrence(event, year) {
        const parts = String(event.date || "1970-01-01").split("-");
        const y = event.yearly === true ? year : Number(parts[0]);
        const time = event.time && event.time.indexOf(":") > 0
            ? event.time.split(":") : ["9", "0"];
        return new Date(y, Number(parts[1]) - 1, Number(parts[2]),
            Number(time[0]), Number(time[1]));
    }

    function reminderDue(event, now, year) {
        if (event.remind === null || event.remind === undefined
                || event.remind < 0)
            return "";
        const when = root.occurrence(event, year);
        if (isNaN(when.getTime()))
            return "";
        const due = new Date(when.getTime() - event.remind * 60000);
        const key = when.toISOString();
        if (now >= due && now < new Date(when.getTime() + 86400000)
                && event.notifiedFor !== key)
            return key;
        return "";
    }

    function checkReminders() {
        if (!root.loaded)
            return;
        const now = new Date();
        let changed = false;
        const next = root.events.map(function(event) {
            if (!event || !event.date)
                return event;
            // Ocurrencia de este año y la siguiente, por si el aviso de un
            // evento de enero cae en diciembre.
            for (let i = 0; i < 2; ++i) {
                const key = root.reminderDue(event, now,
                    now.getFullYear() + i);
                if (key.length === 0)
                    continue;
                const label = event.time
                    ? event.title + " · " + event.time
                    : event.title;
                Quickshell.execDetached([
                    "gdbus", "call", "--session",
                    "--dest", "org.freedesktop.Notifications",
                    "--object-path", "/org/freedesktop/Notifications",
                    "--method", "org.freedesktop.Notifications.Notify",
                    "Kabuto Shell", "0", "appointment-soon",
                    "Recordatorio", label, "[]", "{}", "5000"
                ]);
                event = Object.assign({}, event, { notifiedFor: key });
                changed = true;
                break;
            }
            return event;
        });
        if (changed) {
            root.events = next;
            root.save();
        }
    }

    property Timer reminderTimer: Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.checkReminders()
    }

    property Process ensureFile: Process {
        running: true
        command: [
            "kabuto-state", "ensure", root.configPath, '{"events":[]}'
        ]
        onExited: file.reload()
    }

    property Process writer: Process {
        onExited: {
            if (root.savePending)
                root.save();
        }
    }

    property FileView file: FileView {
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(text());
                root.events = data && Array.isArray(data.events)
                    ? data.events : [];
            } catch (error) {
                root.events = [];
            }
            root.loaded = true;
            root.checkReminders();
        }
    }
}
