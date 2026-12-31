.pragma library
// Coordina el `kabuto-state ensure` de tray.json entre todas las bandejas.
//
// Sólo el primer Tray visible asegura el archivo; los demás esperan a que el
// propietario termine y recargan su FileView con `reloadConfig()`. Si el
// propietario desaparece antes de terminar, el siguiente Tray toma el relevo.

var trays = []
var owner = null
var ensureDone = false

function register(tray) {
    if (!tray)
        return false
    if (trays.indexOf(tray) < 0)
        trays.push(tray)
    if (owner === null || trays.indexOf(owner) < 0) {
        owner = tray
        return !ensureDone
    }
    return false
}

function unregister(tray) {
    var index = trays.indexOf(tray)
    if (index >= 0)
        trays.splice(index, 1)
    if (owner !== tray)
        return
    owner = trays.length > 0 ? trays[0] : null
    if (owner && !ensureDone && typeof owner.ensureNow === "function")
        owner.ensureNow()
}

function markDone() {
    ensureDone = true
}

function reloadAll() {
    for (var i = 0; i < trays.length; ++i) {
        var tray = trays[i]
        if (tray && typeof tray.reloadConfig === "function")
            tray.reloadConfig()
    }
}

function reset() {
    trays = []
    owner = null
    ensureDone = false
}
