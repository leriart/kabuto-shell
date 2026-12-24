// Catálogo de los iconos lineales propios de Kabuto Shell.
//
// Los SVG viven en assets/icons/line/ con el mismo nombre que la clave de
// ICONS más la extensión .svg. Aquí también se traduce el nombre semántico o
// de tema (por ejemplo "network-wifi" o "audio-volume-high") al nombre lineal
// canónico, para que la barra prefiera su icono propio y pueda caer a
// IconResolver.firstOf cuando el tema no cubra un estado nuevo.
//
// El estado es ninguno: las funciones devuelven copias y se puede cargar con
// node para probar el manifiesto sin levantar la shell.

var ICONS = {
    "active-window": "active-window.svg",
    "airplane": "airplane.svg",
    "awake": "awake.svg",
    "balanced": "balanced.svg",
    "battery": "battery.svg",
    "battery-charging": "battery-charging.svg",
    "battery-low": "battery-low.svg",
    "bluetooth": "bluetooth.svg",
    "bluetooth-off": "bluetooth-off.svg",
    "brightness": "brightness.svg",
    "calendar": "calendar.svg",
    "chevron-down": "chevron-down.svg",
    "chevron-up": "chevron-up.svg",
    "dnd": "dnd.svg",
    "launcher": "launcher.svg",
    "lock": "lock.svg",
    "logout": "logout.svg",
    "mic": "mic.svg",
    "mic-muted": "mic-muted.svg",
    "monitor": "monitor.svg",
    "music": "music.svg",
    "nightlight": "nightlight.svg",
    "notifications": "notifications.svg",
    "performance": "performance.svg",
    "power": "power.svg",
    "reboot": "reboot.svg",
    "record": "record.svg",
    "refresh": "refresh.svg",
    "saver": "saver.svg",
    "screenshot": "screenshot.svg",
    "search": "search.svg",
    "settings": "settings.svg",
    "shutdown": "shutdown.svg",
    "stop": "stop.svg",
    "suspend": "suspend.svg",
    "tray": "tray.svg",
    "update": "update.svg",
    "volume-high": "volume-high.svg",
    "volume-low": "volume-low.svg",
    "volume-medium": "volume-medium.svg",
    "volume-muted": "volume-muted.svg",
    "wifi": "wifi.svg",
    "wifi-off": "wifi-off.svg",
    "wired": "wired.svg",
    "workspaces": "workspaces.svg"
};

// Nombres de tema y semánticos que ya usan la barra y los menús.
var ALIASES = {
    // Red
    "network-wifi": "wifi",
    "network-wireless": "wifi",
    "network-wireless-symbolic": "wifi",
    "network-wireless-signal-excellent-symbolic": "wifi",
    "network-wireless-connected-symbolic": "wifi",
    "network-wireless-connected": "wifi",
    "network-wireless-offline-symbolic": "wifi-off",
    "network-wireless-disabled-symbolic": "wifi-off",
    "network-wireless-disconnected-symbolic": "wifi-off",
    "network-wireless-disconnected": "wifi-off",
    "network-wireless-offline": "wifi-off",
    "network-wired": "wired",
    "network-wired-symbolic": "wired",
    "network-wired-activated": "wired",
    "network-workgroup": "wired",

    // Batería
    "battery-symbolic": "battery",
    "battery-full": "battery",
    "battery-full-symbolic": "battery",
    "battery-good": "battery",
    "battery-good-symbolic": "battery",
    "battery-medium": "battery",
    "battery-medium-symbolic": "battery",
    "battery-full-charged": "battery",
    "battery-full-charged-symbolic": "battery",
    "battery-empty": "battery-low",
    "battery-empty-symbolic": "battery-low",
    "battery-low-symbolic": "battery-low",
    "battery-caution": "battery-low",
    "battery-caution-symbolic": "battery-low",
    "battery-full-charging": "battery-charging",
    "battery-full-charging-symbolic": "battery-charging",
    "battery-good-charging": "battery-charging",
    "battery-good-charging-symbolic": "battery-charging",
    "battery-medium-charging": "battery-charging",
    "battery-medium-charging-symbolic": "battery-charging",
    "battery-low-charging": "battery-charging",
    "battery-low-charging-symbolic": "battery-charging",
    "battery-caution-charging": "battery-charging",
    "battery-caution-charging-symbolic": "battery-charging",
    "battery-empty-charging": "battery-charging",
    "battery-empty-charging-symbolic": "battery-charging",

    // Perfil de energía
    "power-profile-power-saver-symbolic": "saver",
    "battery-profile-powersave": "saver",
    "power-profile-balanced-symbolic": "balanced",
    "battery-profile-balanced": "balanced",
    "power-profile-performance-symbolic": "performance",
    "battery-profile-performance": "performance",

    // Bluetooth
    "bluetooth-active-symbolic": "bluetooth",
    "bluetooth-active": "bluetooth",
    "preferences-system-bluetooth": "bluetooth",
    "bluetooth-disabled-symbolic": "bluetooth-off",
    "bluetooth-disabled": "bluetooth-off",

    // Audio
    "audio-volume-high": "volume-high",
    "audio-volume-high-symbolic": "volume-high",
    "audio-volume-medium": "volume-medium",
    "audio-volume-medium-symbolic": "volume-medium",
    "audio-volume-low": "volume-low",
    "audio-volume-low-symbolic": "volume-low",
    "audio-volume-muted": "volume-muted",
    "audio-volume-muted-symbolic": "volume-muted",
    "audio-input-microphone": "mic",
    "audio-input-microphone-symbolic": "mic",
    "microphone-sensitivity-medium": "mic",
    "microphone": "mic",
    "microphone-sensitivity-muted": "mic-muted",
    "mic-off": "mic-muted",

    // Sesión y energía
    "system-lock-screen": "lock",
    "system-log-out": "logout",
    "application-exit": "logout",
    "system-suspend": "suspend",
    "system-suspend-hibernate": "suspend",
    "system-shutdown": "shutdown",
    "preferences-system-power": "power",
    "system-reboot": "reboot",

    // Ajustes y utilidades
    "preferences-system": "settings",
    "preferences-system-symbolic": "settings",
    "night-light": "nightlight",
    "redshift": "nightlight",
    "weather-clear-night": "nightlight",
    "contrast": "nightlight",
    "display-brightness": "brightness",
    "display-brightness-symbolic": "brightness",
    "software-update-available": "update",
    "system-software-update": "update",
    "system-update": "update",
    "view-refresh": "refresh",
    "view-refresh-symbolic": "refresh",
    "media-record": "record",
    "media-playback-stop": "stop",
    "camera-photo": "screenshot",
    "airplane-mode": "airplane",
    "airplane-mode-symbolic": "airplane",
    "notifications-disabled": "dnd",
    "notifications-disabled-symbolic": "dnd",
    "notification": "notifications",
    "notifications": "notifications",
    "x-office-calendar": "calendar",
    "audio-x-generic": "music",
    "computer": "monitor",
    "edit-find": "search",
    "system-search": "search",
    "start-here": "launcher",
    "pan-down": "chevron-down",
    "go-down": "chevron-down",
    "pan-up": "chevron-up",
    "go-up": "chevron-up"
};

var HAS_OWN = Object.prototype.hasOwnProperty;

function own(map, key) {
    return HAS_OWN.call(map, key);
}

// Nombre canónico del icono lineal para un nombre exacto, de archivo, alias o
// nombre de tema. Devuelve "" si no hay icono propio: el llamador decide si
// cae a IconResolver.firstOf.
function lineName(name) {
    var raw = typeof name === "string" ? name.trim() : "";
    if (raw.length === 0)
        return "";

    if (own(ICONS, raw))
        return raw;
    if (own(ALIASES, raw))
        return ALIASES[raw];

    if (raw.endsWith(".svg")) {
        var withoutExtension = raw.slice(0, raw.length - 4);
        if (own(ICONS, withoutExtension))
            return withoutExtension;
    }

    if (raw.endsWith("-symbolic")) {
        var stem = raw.slice(0, raw.length - "-symbolic".length);
        if (own(ICONS, stem))
            return stem;
        if (own(ALIASES, stem))
            return ALIASES[stem];
    }

    var lower = raw.toLowerCase();
    if (lower !== raw) {
        if (own(ICONS, lower))
            return lower;
        if (own(ALIASES, lower))
            return ALIASES[lower];
    }

    return "";
}

// Si el nombre (o alias) apunta a un icono declarado en el manifiesto.
function known(name) {
    return lineName(name).length > 0;
}

// Nombre exacto del archivo SVG, o "" si no existe en el manifiesto.
function fileName(name) {
    var canonical = lineName(name);
    return canonical.length > 0 ? ICONS[canonical] : "";
}

// Lista ordenada de nombres canónicos.
function names() {
    return Object.keys(ICONS).sort();
}

// Lista ordenada de nombres de archivo exactos.
function fileNames() {
    return names().map(function(name) {
        return ICONS[name];
    });
}

// Manifiesto copiado: nombres canónicos con su archivo exacto.
function entries() {
    return names().map(function(name) {
        return { name: name, file: ICONS[name] };
    });
}

// Copia del mapa semántico para pruebas o depuración.
function aliases() {
    var copy = {};
    Object.keys(ALIASES).sort().forEach(function(alias) {
        copy[alias] = ALIASES[alias];
    });
    return copy;
}
