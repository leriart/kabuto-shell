// Temporizador Pomodoro de Kabuto Shell: lógica pura, sin QML ni relojes
// propios. El estado se calcula siempre contra la marca de tiempo `nowMs`,
// así el temporizador sobrevive a suspensión y reinicios sin acumular
// deriva. Se prueba con node desde tests/test_pomodoro_math.py.
//
// Estado serializable:
//   { workMinutes, breakMinutes, phase: "work"|"break", running,
//     remaining (segundos), endsAt (ms epoch, 0 si está en pausa) }
//
// Inspirado en el concepto de Pomodoro de Ambxst (AGPL-3.0), reescrito desde
// cero para Kabuto Shell; no comparte código con ese proyecto.

var WORK_MIN = 1;
var WORK_MAX = 120;
var BREAK_MIN = 1;
var BREAK_MAX = 60;
var DEFAULT_WORK = 25;
var DEFAULT_BREAK = 5;

function finiteNumber(value, fallback) {
    if (value === null || value === undefined || value === "")
        return fallback;
    var number = Number(value);
    return isFinite(number) ? number : fallback;
}

function clampInt(value, minimum, maximum, fallback) {
    var number = Math.round(finiteNumber(value, fallback));
    if (number < minimum)
        return minimum;
    if (number > maximum)
        return maximum;
    return number;
}

function phaseOf(value) {
    return value === "break" ? "break" : "work";
}

function nextPhase(phase) {
    return phaseOf(phase) === "work" ? "break" : "work";
}

function durationSeconds(state, phase) {
    var key = phaseOf(phase === undefined ? state && state.phase : phase);
    if (key === "break")
        return clampInt(state && state.breakMinutes, BREAK_MIN, BREAK_MAX,
            DEFAULT_BREAK) * 60;
    return clampInt(state && state.workMinutes, WORK_MIN, WORK_MAX,
        DEFAULT_WORK) * 60;
}

// Normaliza cualquier objeto (incluido uno viejo o corrupto) y, si estaba
// en marcha, avanza las fases que hayan vencido hasta `nowMs`. Nunca deja
// `endsAt` en el pasado ni bucles infinitos si el reloj salta de golpe.
function normalizeState(raw, nowMs) {
    var source = raw && typeof raw === "object" ? raw : {};
    var now = finiteNumber(nowMs, Date.now());
    var work = clampInt(source.workMinutes, WORK_MIN, WORK_MAX, DEFAULT_WORK);
    var rest = clampInt(source.breakMinutes, BREAK_MIN, BREAK_MAX,
        DEFAULT_BREAK);
    var phase = phaseOf(source.phase);
    var running = source.running === true;
    var duration = durationSeconds(
        { workMinutes: work, breakMinutes: rest }, phase);
    var remaining = clampInt(source.remaining, 0, duration, duration);
    var endsAt = finiteNumber(source.endsAt, 0);

    if (running) {
        if (endsAt <= 0)
            endsAt = now + Math.max(1, remaining > 0 ? remaining : duration) * 1000;

        var guard = 0;
        while (endsAt <= now && guard < 1000) {
            phase = nextPhase(phase);
            endsAt += durationSeconds(
                { workMinutes: work, breakMinutes: rest }, phase) * 1000;
            guard += 1;
        }
        if (endsAt <= now) {
            // Marca de tiempo absurda (siglos en el pasado): se reinicia la
            // fase actual en vez de encadenar miles de vueltas.
            endsAt = now + durationSeconds(
                { workMinutes: work, breakMinutes: rest }, phase) * 1000;
        }
        remaining = Math.max(1, Math.ceil((endsAt - now) / 1000));
        return {
            workMinutes: work,
            breakMinutes: rest,
            phase: phase,
            running: true,
            remaining: remaining,
            endsAt: endsAt
        };
    }

    if (remaining <= 0)
        remaining = duration;
    return {
        workMinutes: work,
        breakMinutes: rest,
        phase: phase,
        running: false,
        remaining: remaining,
        endsAt: 0
    };
}

// Un paso del reloj: devuelve el estado normalizado y la fase que acaba de
// terminar ("" si nada cambió de fase). Pensado para el Timer de la shell.
function tickState(state, nowMs) {
    var source = state && typeof state === "object" ? state : {};
    var beforePhase = phaseOf(source.phase);
    var wasRunning = source.running === true;
    var next = normalizeState(source, nowMs);
    var completed = wasRunning && next.running && next.phase !== beforePhase
        ? beforePhase
        : "";
    return { state: next, completed: completed };
}

function remainingSeconds(state, nowMs) {
    return normalizeState(state, nowMs).remaining;
}

function startState(state, nowMs) {
    var now = finiteNumber(nowMs, Date.now());
    var current = normalizeState(state, now);
    if (current.remaining <= 0)
        current.remaining = durationSeconds(current, current.phase);
    current.running = true;
    current.endsAt = now + current.remaining * 1000;
    return current;
}

function pauseState(state, nowMs) {
    var now = finiteNumber(nowMs, Date.now());
    var current = normalizeState(state, now);
    if (current.running) {
        current.remaining = Math.max(1,
            Math.ceil((current.endsAt - now) / 1000));
        current.running = false;
        current.endsAt = 0;
    }
    return current;
}

function toggleState(state, nowMs) {
    var source = state && typeof state === "object" ? state : {};
    return source.running === true
        ? pauseState(source, nowMs)
        : startState(source, nowMs);
}

function resetState(state, nowMs, phaseOverride) {
    var now = finiteNumber(nowMs, Date.now());
    var current = normalizeState(state, now);
    var phase = phaseOverride === "work" || phaseOverride === "break"
        ? phaseOverride
        : current.phase;
    return {
        workMinutes: current.workMinutes,
        breakMinutes: current.breakMinutes,
        phase: phase,
        running: false,
        remaining: durationSeconds(current, phase),
        endsAt: 0
    };
}

// Salta a la otra fase. Si el temporizador estaba en marcha, arranca la
// nueva fase de inmediato; si estaba en pausa, se queda listo para empezar.
function skipState(state, nowMs) {
    var now = finiteNumber(nowMs, Date.now());
    var current = normalizeState(state, now);
    var phase = nextPhase(current.phase);
    var duration = durationSeconds(current, phase);
    var next = {
        workMinutes: current.workMinutes,
        breakMinutes: current.breakMinutes,
        phase: phase,
        running: current.running,
        remaining: duration,
        endsAt: 0
    };
    if (next.running)
        next.endsAt = now + duration * 1000;
    return next;
}

// Cambia la duración de una fase respetando el tiempo restante si es la
// fase activa: subir minutos alarga el tramo actual; bajarlos por debajo de
// lo ya transcurrido reinicia la fase con la duración nueva.
function setMinutesState(state, phaseKey, value, nowMs) {
    var now = finiteNumber(nowMs, Date.now());
    var current = normalizeState(state, now);
    var key = phaseKey === "break" ? "break" : "work";
    var next = {
        workMinutes: current.workMinutes,
        breakMinutes: current.breakMinutes,
        phase: current.phase,
        running: current.running,
        remaining: current.remaining,
        endsAt: current.endsAt
    };
    var previousMinutes = key === "work"
        ? current.workMinutes : current.breakMinutes;
    if (key === "work")
        next.workMinutes = clampInt(value, WORK_MIN, WORK_MAX, previousMinutes);
    else
        next.breakMinutes = clampInt(value, BREAK_MIN, BREAK_MAX,
            previousMinutes);

    if (key === current.phase) {
        var deltaSeconds = ((key === "work" ? next.workMinutes
            : next.breakMinutes) - previousMinutes) * 60;
        var nextDuration = durationSeconds(next, key);
        var nextRemaining = current.remaining + deltaSeconds;
        if (nextRemaining <= 0)
            nextRemaining = nextDuration;
        next.remaining = Math.min(nextDuration, Math.max(1, nextRemaining));
        if (next.running)
            next.endsAt = now + next.remaining * 1000;
    }
    return next;
}

function formatTime(seconds) {
    var total = Math.max(0, Math.floor(finiteNumber(seconds, 0)));
    var minutes = Math.floor(total / 60);
    var rest = total % 60;
    var minuteText = minutes < 10 ? "0" + minutes : String(minutes);
    var secondText = rest < 10 ? "0" + rest : String(rest);
    return minuteText + ":" + secondText;
}

function progress(state, nowMs) {
    var current = normalizeState(state, nowMs);
    var duration = durationSeconds(current, current.phase);
    if (duration <= 0)
        return 0;
    return Math.max(0, Math.min(1, 1 - current.remaining / duration));
}

if (typeof module !== "undefined" && module && module.exports) {
    module.exports = {
        WORK_MIN: WORK_MIN,
        WORK_MAX: WORK_MAX,
        BREAK_MIN: BREAK_MIN,
        BREAK_MAX: BREAK_MAX,
        DEFAULT_WORK: DEFAULT_WORK,
        DEFAULT_BREAK: DEFAULT_BREAK,
        clampInt: clampInt,
        phaseOf: phaseOf,
        nextPhase: nextPhase,
        durationSeconds: durationSeconds,
        normalizeState: normalizeState,
        tickState: tickState,
        remainingSeconds: remainingSeconds,
        startState: startState,
        pauseState: pauseState,
        toggleState: toggleState,
        resetState: resetState,
        skipState: skipState,
        setMinutesState: setMinutesState,
        formatTime: formatTime,
        progress: progress
    };
}
