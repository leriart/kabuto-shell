// Catálogo de los iconos pixel 16×16 usados por Kabuto.
//
// Los SVG viven en assets/icons/pixel/. El subconjunto original de ReCord
// (Apache-2.0) conserva su nombre de archivo; los iconos pixel originales de
// Kabuto (GPL-3.0) cubren los huecos del shell que antes caían al catálogo
// lineal y, con prefijo kabuto-, versiones redibujadas de arte ReCord que no
// se leía bien a 16 px. Este módulo traduce los nombres canónicos y
// semánticos de Kabuto
// (los mismos que entiende LineIcons.js) al icono pixel equivalente. Si no hay
// equivalente, pixelName()/pixelFileName() devuelven "" para que LineIcon use
// el SVG lineal-kanji de assets/icons/line/ como respaldo.
//
// El estado es ninguno: las funciones devuelven copias y se puede cargar con
// node (require o vm) para probar el manifiesto sin levantar la shell.

// Archivos pixel disponibles: nombre canónico -> archivo exacto.
var ICONS = {
    "active-window": "active-window.svg",
    "airplane": "airplane.svg",
    "apps": "apps.svg",
    "arrow-down": "arrow-down.svg",
    "arrow-left": "arrow-left.svg",
    "arrow-right": "arrow-right.svg",
    "arrow-up": "arrow-up.svg",
    "attach": "attach.svg",
    "balanced": "balanced.svg",
    "battery": "battery.svg",
    "battery-charging": "battery-charging.svg",
    "battery-empty": "battery-empty.svg",
    "battery-full": "battery-full.svg",
    "battery-good": "battery-good.svg",
    "battery-low": "battery-low.svg",
    "bell": "bell.svg",
    "bell-off": "bell-off.svg",
    "bluetooth": "bluetooth.svg",
    "bluetooth-off": "bluetooth-off.svg",
    "book": "book.svg",
    "bookmark": "bookmark.svg",
    "brightness": "brightness.svg",
    "brush": "brush.svg",
    "calendar": "calendar.svg",
    "camera": "camera.svg",
    "camera-off": "camera-off.svg",
    "cassette": "cassette.svg",
    "check": "check.svg",
    "chevron-down": "chevron-down.svg",
    "chevron-left": "chevron-left.svg",
    "chevron-right": "chevron-right.svg",
    "chevron-up": "chevron-up.svg",
    "clipboard": "clipboard.svg",
    "clock": "clock.svg",
    "close": "close.svg",
    "cloud": "cloud.svg",
    "code": "code.svg",
    "copy": "copy.svg",
    "cpu": "cpu.svg",
    "disk": "disk.svg",
    "download": "download.svg",
    "edit": "edit.svg",
    "emoji": "emoji.svg",
    "external": "external.svg",
    "eye": "eye.svg",
    "eye-off": "eye-off.svg",
    "file": "file.svg",
    "flag": "flag.svg",
    "folder": "folder.svg",
    "friends": "friends.svg",
    "gamepad": "gamepad.svg",
    "globe": "globe.svg",
    "handheld": "handheld.svg",
    "headphones": "headphones.svg",
    "headphones-off": "headphones-off.svg",
    "heart": "heart.svg",
    "help": "help.svg",
    "home": "home.svg",
    "image": "image.svg",
    "info": "info.svg",
    "kabuto-apps": "kabuto-apps.svg",
    "kabuto-arrow-down": "kabuto-arrow-down.svg",
    "kabuto-arrow-left": "kabuto-arrow-left.svg",
    "kabuto-arrow-right": "kabuto-arrow-right.svg",
    "kabuto-attach": "kabuto-attach.svg",
    "kabuto-bell": "kabuto-bell.svg",
    "kabuto-bell-off": "kabuto-bell-off.svg",
    "kabuto-camera": "kabuto-camera.svg",
    "kabuto-camera-off": "kabuto-camera-off.svg",
    "kabuto-clock": "kabuto-clock.svg",
    "kabuto-edit": "kabuto-edit.svg",
    "kabuto-emoji": "kabuto-emoji.svg",
    "kabuto-eye": "kabuto-eye.svg",
    "kabuto-eye-off": "kabuto-eye-off.svg",
    "kabuto-headphones": "kabuto-headphones.svg",
    "kabuto-headphones-off": "kabuto-headphones-off.svg",
    "kabuto-mic": "kabuto-mic.svg",
    "kabuto-mic-off": "kabuto-mic-off.svg",
    "kabuto-screen": "kabuto-screen.svg",
    "kabuto-screen-off": "kabuto-screen-off.svg",
    "kabuto-screen-share": "kabuto-screen-share.svg",
    "kabuto-search": "kabuto-search.svg",
    "kabuto-settings": "kabuto-settings.svg",
    "kabuto-volume": "kabuto-volume.svg",
    "kabuto-volume-mute": "kabuto-volume-mute.svg",
    "kabuto-warning": "kabuto-warning.svg",
    "kabuto-waveform": "kabuto-waveform.svg",
    "kabuto-waveform-off": "kabuto-waveform-off.svg",
    "keyboard": "keyboard.svg",
    "layout": "layout.svg",
    "link": "link.svg",
    "list": "list.svg",
    "lock": "lock.svg",
    "logout": "logout.svg",
    "maximize": "maximize.svg",
    "members": "members.svg",
    "memory": "memory.svg",
    "mic": "mic.svg",
    "mic-off": "mic-off.svg",
    "minimize": "minimize.svg",
    "minus": "minus.svg",
    "more": "more.svg",
    "more-vertical": "more-vertical.svg",
    "music": "music.svg",
    "nightlight": "nightlight.svg",
    "pause": "pause.svg",
    "performance": "performance.svg",
    "pin": "pin.svg",
    "play": "play.svg",
    "plus": "plus.svg",
    "power": "power.svg",
    "reboot": "reboot.svg",
    "record": "record.svg",
    "restore": "restore.svg",
    "save": "save.svg",
    "saver": "saver.svg",
    "scale": "scale.svg",
    "screen": "screen.svg",
    "screen-off": "screen-off.svg",
    "screen-share": "screen-share.svg",
    "search": "search.svg",
    "server": "server.svg",
    "settings": "settings.svg",
    "shield": "shield.svg",
    "shutdown": "shutdown.svg",
    "star": "star.svg",
    "stop": "stop.svg",
    "suspend": "suspend.svg",
    "sync": "sync.svg",
    "tag": "tag.svg",
    "temperature": "temperature.svg",
    "trash": "trash.svg",
    "tray": "tray.svg",
    "upload": "upload.svg",
    "user": "user.svg",
    "user-plus": "user-plus.svg",
    "vinyl": "vinyl.svg",
    "volume": "volume.svg",
    "volume-mute": "volume-mute.svg",
    "warning": "warning.svg",
    "weather-cloud": "weather-cloud.svg",
    "weather-fog": "weather-fog.svg",
    "weather-partly": "weather-partly.svg",
    "weather-rain": "weather-rain.svg",
    "weather-snow": "weather-snow.svg",
    "weather-storm": "weather-storm.svg",
    "weather-sun": "weather-sun.svg",
    "waveform": "waveform.svg",
    "waveform-off": "waveform-off.svg",
    "wifi": "wifi.svg",
    "wifi-off": "wifi-off.svg",
    "window": "window.svg",
    "wired": "wired.svg",
    "workspaces": "workspaces.svg",
    "wrench": "wrench.svg"
};

// Nombres canónicos de Kabuto (LineIcons.js y huecos propios) -> nombre
// canónico pixel.
var MAPPING = {
    "active-window": "active-window",
    "airplane": "airplane",
    "apps": "kabuto-apps",
    "arrow-down": "kabuto-arrow-down",
    "arrow-left": "kabuto-arrow-left",
    "arrow-right": "kabuto-arrow-right",
    "arrow-up": "arrow-up",
    "attach": "kabuto-attach",
    "awake": "kabuto-eye",
    "balanced": "balanced",
    "battery": "battery",
    "battery-charging": "battery-charging",
    "battery-empty": "battery-empty",
    "battery-full": "battery-full",
    "battery-good": "battery-good",
    "battery-low": "battery-low",
    "behavior": "kabuto-settings",
    "bell": "kabuto-bell",
    "bell-off": "kabuto-bell-off",
    "bluetooth": "bluetooth",
    "bluetooth-off": "bluetooth-off",
    "brightness": "brightness",
    "calendar": "calendar",
    "camera": "kabuto-camera",
    "camera-off": "kabuto-camera-off",
    "cassette": "cassette",
    "check": "check",
    "chevron-down": "chevron-down",
    "chevron-left": "chevron-left",
    "chevron-right": "chevron-right",
    "chevron-up": "chevron-up",
    "clipboard": "clipboard",
    "clock": "kabuto-clock",
    "close": "close",
    "code": "code",
    "copy": "copy",
    "cpu": "cpu",
    "disk": "disk",
    // Nombres canónicos nuevos de LineIcons (recursos del sistema): el set
    // pixel reutiliza su icono más cercano sin dejar huecos de catálogo.
    "disks": "disk",
    "swap": "memory",
    "network": "wired",
    "dnd": "kabuto-bell-off",
    "download": "download",
    "edit": "kabuto-edit",
    "emoji": "kabuto-emoji",
    "external-link": "external",
    "eye": "kabuto-eye",
    "eye-off": "kabuto-eye-off",
    "folder": "folder",
    "games": "gamepad",
    "globe": "globe",
    "grid": "kabuto-apps",
    "handheld": "handheld",
    "headphones": "kabuto-headphones",
    "headphones-off": "kabuto-headphones-off",
    "info": "info",
    "keyboard": "keyboard",
    "launcher": "kabuto-apps",
    "layout": "layout",
    "list": "list",
    "lock": "lock",
    "logout": "logout",
    "maximize": "maximize",
    "memory": "memory",
    "mic": "kabuto-mic",
    "mic-muted": "kabuto-mic-off",
    "mic-off": "kabuto-mic-off",
    "minimize": "minimize",
    "minus": "minus",
    "monitor": "kabuto-screen",
    "multimedia": "kabuto-waveform",
    "music": "music",
    "nightlight": "nightlight",
    "notifications": "kabuto-bell",
    "office": "file",
    "other": "more",
    "palette": "brush",
    "pause": "pause",
    "performance": "performance",
    "pin": "pin",
    "play": "play",
    "plus": "plus",
    "power": "power",
    "reboot": "reboot",
    "recent": "kabuto-clock",
    "record": "record",
    "refresh": "sync",
    "restore": "restore",
    "saver": "saver",
    "scale": "scale",
    "screen": "kabuto-screen",
    "screen-off": "kabuto-screen-off",
    "screen-share": "kabuto-screen-share",
    "screenshot": "kabuto-camera",
    "search": "kabuto-search",
    "settings": "kabuto-settings",
    "shuffle": "sync",
    "shutdown": "shutdown",
    "sliders": "kabuto-settings",
    "star": "star",
    "stop": "stop",
    "suspend": "suspend",
    "sync": "sync",
    "system": "server",
    "temperature": "temperature",
    "timer": "kabuto-clock",
    "trash": "trash",
    "tray": "tray",
    "update": "download",
    "user": "user",
    "utilities": "wrench",
    "vinyl": "vinyl",
    "volume": "kabuto-volume",
    "volume-high": "kabuto-volume",
    "volume-low": "kabuto-volume",
    "volume-medium": "kabuto-volume",
    "volume-mute": "kabuto-volume-mute",
    "volume-muted": "kabuto-volume-mute",
    "wallpaper": "image",
    "warning": "kabuto-warning",
    "weather-cloud": "weather-cloud",
    "weather-fog": "weather-fog",
    "weather-partly": "weather-partly",
    "weather-rain": "weather-rain",
    "weather-snow": "weather-snow",
    "weather-storm": "weather-storm",
    "weather-sun": "weather-sun",
    "waveform": "kabuto-waveform",
    "waveform-off": "kabuto-waveform-off",
    "wifi": "wifi",
    "wifi-off": "wifi-off",
    "window": "window",
    "wired": "wired",
    "workspaces": "workspaces"
};

// Copia de los alias semánticos de LineIcons.js para resolver exactamente
// igual que lineName(); los alias extra apuntan a nombres pixel propios de
// Kabuto o de ReCord.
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
    "network": "wired",
    "ethernet": "wired",

    // Batería
    "battery-symbolic": "battery",
    "battery-full-symbolic": "battery-full",
    "battery-good-symbolic": "battery-good",
    "battery-medium": "battery",
    "battery-medium-symbolic": "battery",
    "battery-full-charged": "battery-charging",
    "battery-full-charged-symbolic": "battery-charging",
    "battery-empty-symbolic": "battery-empty",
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
    "restart": "reboot",
    "power-off": "shutdown",
    "hibernate": "suspend",

    // Menú de aplicaciones: categorías, modos y acciones
    "applications-all": "apps",
    "applications-development": "code",
    "applications-engineering": "code",
    "applications-graphics": "palette",
    "applications-internet": "globe",
    "applications-multimedia": "multimedia",
    "applications-office": "office",
    "applications-games": "games",
    "applications-system": "system",
    "applications-utilities": "utilities",
    "applications-other": "other",
    "preferences-desktop-emoticons": "emoji",
    "xclipboard": "clipboard",
    "edit-paste": "clipboard",
    "view-grid": "grid",
    "view-list": "list",
    "media-playback-start": "play",
    "starred": "star",
    "non-starred": "star",
    "folder-open": "folder",
    "view-visible": "eye",
    "view-hidden": "eye-off",
    "document-open-recent": "recent",

    // Menú secundario: categorías del raíl
    "preferences-desktop-display": "layout",
    "preferences-desktop-theme": "layout",
    "preferences-desktop-screen": "layout",
    "utilities-system-monitor": "monitor",
    "audio": "music",

    // Tarjetas de Configs y paneles de niri
    "preferences-desktop-keyboard": "keyboard",
    "preferences-system-windows": "window",
    "preferences-system-windows-actions": "behavior",
    "video-display": "monitor",
    "zoom-fit-best": "scale",
    "transform-scale": "scale",
    "media-optical": "vinyl",
    "media-tape": "cassette",
    "emblem-synchronizing": "sync",
    "emblem-sync": "sync",
    "media-playlist-shuffle": "shuffle",
    "random": "shuffle",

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
    "edit-clear": "trash",
    "edit-delete": "trash",
    "user-trash": "trash",
    "x-office-calendar": "calendar",
    "audio-x-generic": "music",
    "computer": "monitor",
    "edit-find": "search",
    "system-search": "search",
    "start-here": "launcher",
    "pan-down": "chevron-down",
    "go-down": "chevron-down",
    "pan-up": "chevron-up",
    "go-up": "chevron-up",

    // Métricas y almacenamiento (iconos pixel originales de Kabuto)
    "chip": "cpu",
    "processor": "cpu",
    "indicator-sensors-cpu": "cpu",
    "ram": "memory",
    "indicator-sensors-memory": "memory",
    "storage": "disk",
    "ssd": "disk",
    "drive-harddisk": "disks",
    "drive-harddisk-solidstate": "disks",
    "drive-harddisk-root": "disks",
    "drive-multidisk": "disks",
    "media-floppy": "disks",
    "thermometer": "temperature",
    "temp": "temperature",
    "indicator-sensors-temperature": "temperature",

    // Comprobación, avisos e información
    "checkmark": "check",
    "emblem-ok": "check",
    "dialog-ok": "check",
    "dialog-ok-apply": "check",
    "object-select": "check",
    "dialog-information": "info",
    "dialog-information-symbolic": "info",
    "help-about": "info",
    "dialog-warning": "warning",
    "dialog-warning-symbolic": "warning",
    "dialog-error": "warning",
    "dialog-error-symbolic": "warning",
    "data-warning": "warning",
    "emblem-warning": "warning",

    // Acciones y símbolos generales
    "list-add": "plus",
    "add": "plus",
    "list-remove": "minus",
    "remove": "minus",
    "edit-copy": "copy",
    "edit-copy-symbolic": "copy",
    "document-copy": "copy",
    "folder-download": "download",
    "external": "external-link",
    "open-in-new": "external-link",
    "audio-headphones": "headphones",
    "audio-headphones-symbolic": "headphones",
    "audio-headset": "headphones",
    "audio-headset-symbolic": "headphones",
    "user-available": "user",
    "avatar-default": "user",
    "stock-person": "user",

    // Fondos de pantalla
    "wallpaper": "wallpaper",
    "preferences-desktop-wallpaper": "wallpaper",
    "preferences-desktop-wallpaper-symbolic": "wallpaper",
    "image": "wallpaper",
    "image-x-generic": "wallpaper",
    "background": "wallpaper",
    "desktop-wallpaper": "wallpaper",

    // Alias extra para los nombres pixel propios de ReCord
    "users": "friends",
    "people": "friends",
    "group": "friends",
    "pencil": "edit",
    "x": "close",
    "cancel": "close",
    "reload": "sync",

    // Alias extra de cromo y ventanas
    "window-new": "window",
    "window-restore": "restore",
    "application-x-executable": "apps",
    "text-x-generic": "file",
    "web-browser": "globe",
    "gpu": "cpu",
    "video-card": "cpu",
    "indicator-sensors-gpu": "cpu",
    "network-transmit-receive": "network",
    "network-receive": "network",
    "network-transmit": "network",
    "media-flash": "memory",
    "audio-waveform": "waveform",
    "media-playback-pause": "pause",
    "media-playback-paused": "pause",
    "media-skip-backward": "arrow-left",
    "media-skip-forward": "arrow-right",
    "notification-disabled": "dnd",
    "do-not-disturb": "dnd",
    "preferences-desktop-notification": "notifications",
    "preferences-desktop-screensaver": "awake",
    "video-keep-on": "awake",
    "camera-video": "camera",
    "view-fullscreen": "scale"
};

var HAS_OWN = Object.prototype.hasOwnProperty;

function own(map, key) {
    return HAS_OWN.call(map, key);
}

// Traduce un nombre exacto (canónico Kabuto, nombre pixel o alias) al nombre
// canónico pixel; "" si no tiene equivalente en el set pixel.
function targetFor(name) {
    if (own(MAPPING, name)) {
        var mapped = MAPPING[name];
        if (own(ICONS, mapped))
            return mapped;
    }
    if (own(ICONS, name))
        return name;
    return "";
}

function resolveName(raw) {
    var direct = targetFor(raw);
    if (direct.length > 0)
        return direct;

    if (own(ALIASES, raw)) {
        var aliasTarget = targetFor(ALIASES[raw]);
        if (aliasTarget.length > 0)
            return aliasTarget;
    }

    if (raw.endsWith(".svg")) {
        var withoutExtension = raw.slice(0, raw.length - 4);
        var extensionTarget = targetFor(withoutExtension);
        if (extensionTarget.length > 0)
            return extensionTarget;
    }

    if (raw.endsWith("-symbolic")) {
        var stem = raw.slice(0, raw.length - "-symbolic".length);
        var stemTarget = targetFor(stem);
        if (stemTarget.length > 0)
            return stemTarget;
        if (own(ALIASES, stem)) {
            var stemAlias = targetFor(ALIASES[stem]);
            if (stemAlias.length > 0)
                return stemAlias;
        }
    }

    var lower = raw.toLowerCase();
    if (lower !== raw) {
        var lowerTarget = targetFor(lower);
        if (lowerTarget.length > 0)
            return lowerTarget;
        if (own(ALIASES, lower)) {
            var lowerAlias = targetFor(ALIASES[lower]);
            if (lowerAlias.length > 0)
                return lowerAlias;
        }
    }

    return "";
}

// Nombre canónico del icono pixel (sin extensión) para un nombre o alias de
// Kabuto. Devuelve "" si no hay equivalente pixel.
function pixelName(name) {
    var raw = typeof name === "string" ? name.trim() : "";
    if (raw.length === 0)
        return "";
    return resolveName(raw);
}

// Nombre exacto del archivo SVG pixel, o "" si no hay equivalente pixel.
function pixelFileName(name) {
    var canonical = pixelName(name);
    return canonical.length > 0 && own(ICONS, canonical) ? ICONS[canonical] : "";
}

// Si el nombre (o alias) apunta a un icono del set pixel.
function known(name) {
    return pixelFileName(name).length > 0;
}

// Lista ordenada de nombres canónicos pixel.
function names() {
    return Object.keys(ICONS).sort();
}

// Lista ordenada de nombres de archivo pixel exactos.
function fileNames() {
    return names().map(function(name) {
        return ICONS[name];
    });
}

// Manifiesto copiado: nombres canónicos pixel con su archivo exacto.
function entries() {
    return names().map(function(name) {
        return { name: name, file: ICONS[name] };
    });
}

// Copia del mapa canónico de Kabuto a pixel para pruebas o depuración.
function mappings() {
    var copy = {};
    Object.keys(MAPPING).sort().forEach(function(name) {
        copy[name] = MAPPING[name];
    });
    return copy;
}

// Copia del mapa semántico para pruebas o depuración.
function aliases() {
    var copy = {};
    Object.keys(ALIASES).sort().forEach(function(alias) {
        copy[alias] = ALIASES[alias];
    });
    return copy;
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = {
        ICONS: ICONS,
        MAPPING: MAPPING,
        ALIASES: ALIASES,
        pixelName: pixelName,
        pixelFileName: pixelFileName,
        known: known,
        names: names,
        fileNames: fileNames,
        entries: entries,
        mappings: mappings,
        aliases: aliases
    };
}
