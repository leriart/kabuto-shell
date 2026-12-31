.pragma library
// Coordinador compartido del estado de grabación para todos los Clock.
//
// Cada barrera (monitor/orientación) tiene su propio Clock, pero kabuto-wm
// graba una sola vez para toda la sesión. En vez de que cada Clock lance su
// propio `kabuto-wm record status` (y su propio sondeo cada 2 s), sólo el
// Clock propietario consulta el CLI y reparte el resultado al resto. El
// propietario se elige por orden de registro y se promociona al siguiente
// cuando el actual se destruye (cambio de orientación/forma o de monitor).

var clocks = []
var owner = null
var generation = 0
var statusInFlight = false
var statusClock = null
var statusRequest = -1
var commandInFlight = false
var commandClock = null
var lastPayload = null

function isOwner(clock) {
    return owner === clock
}

function applyTo(clock, payload) {
    if (!clock || !payload || typeof clock.applyRecordPayload !== "function")
        return
    clock.applyRecordPayload(payload)
}

function broadcast(payload, except) {
    for (var i = 0; i < clocks.length; ++i) {
        var clock = clocks[i]
        if (!clock || clock === except)
            continue
        applyTo(clock, payload)
    }
}

function register(clock) {
    if (!clock)
        return false
    if (clocks.indexOf(clock) < 0)
        clocks.push(clock)
    if (owner === null || clocks.indexOf(owner) < 0)
        owner = clock
    if (lastPayload !== null)
        applyTo(clock, lastPayload)
    return owner === clock
}

function unregister(clock) {
    var index = clocks.indexOf(clock)
    if (index >= 0)
        clocks.splice(index, 1)
    if (statusClock === clock) {
        statusInFlight = false
        statusClock = null
        statusRequest = -1
    }
    if (commandClock === clock) {
        commandInFlight = false
        commandClock = null
        generation += 1
    }
    if (owner !== clock)
        return
    owner = clocks.length > 0 ? clocks[0] : null
    if (owner && typeof owner.refreshRecordStatus === "function")
        owner.refreshRecordStatus()
}

function canRequestStatus(clock) {
    return owner === clock && !statusInFlight && !commandInFlight
}

function beginStatus(clock) {
    if (!canRequestStatus(clock))
        return -1
    statusInFlight = true
    statusClock = clock
    statusRequest = generation
    return statusRequest
}

function completeStatus(clock, request, payload) {
    if (statusClock !== clock)
        return false
    statusInFlight = false
    statusClock = null
    statusRequest = -1
    if (request !== generation || commandInFlight)
        return false
    lastPayload = payload
    broadcast(payload, clock)
    return true
}

function releaseStatus(clock, request) {
    if (statusClock !== clock)
        return
    if (request !== undefined && statusRequest !== request)
        return
    statusInFlight = false
    statusClock = null
    statusRequest = -1
}

function beginCommand(clock) {
    generation += 1
    commandInFlight = true
    commandClock = clock
}

function completeCommand(clock, payload) {
    if (commandClock === clock) {
        commandInFlight = false
        commandClock = null
    }
    lastPayload = payload
    broadcast(payload, clock)
}

function endCommand(clock) {
    if (commandClock !== clock)
        return
    commandInFlight = false
    commandClock = null
}

function reset() {
    clocks = []
    owner = null
    generation = 0
    statusInFlight = false
    statusClock = null
    statusRequest = -1
    commandInFlight = false
    commandClock = null
    lastPayload = null
}
