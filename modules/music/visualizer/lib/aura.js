// Matemática de bandas del estilo `aura`: pliega el espectro en doce
// sectores, los pondera por perfil de frecuencias, deriva su energía y suaviza
// con ataque/caída asimétricos.
//
// Adaptada de Ryoku (https://github.com/ryoku-dev/ryoku), GPL-3.0:
// ui/lib/aura.js (a su vez portado del visualizador orgánico de bordes de
// iNiR, también GPL-3.0). Ver docs/visualizer-ryoku.md. Sin imports de QML:
// se prueba con node y la comparten AuraMotion y los tests.

// Una de las seis ponderaciones fijas del eje de frecuencias (0..1, graves a
// agudos): cuánto cuenta una banda en esa posición para el campo.
function profileWeight(name, x) {
    var p = Math.max(0, Math.min(1, x));
    if (name === "bass")
        return 0.44 + 1.86 * Math.exp(-4.2 * p);
    if (name === "warm")
        return 1.82 - 1.08 * p;
    if (name === "vocal") {
        var d = (p - 0.46) / 0.17;
        return 0.48 + 1.72 * Math.exp(-d * d);
    }
    if (name === "treble")
        return 0.44 + 1.86 * Math.pow(p, 1.75);
    if (name === "smile")
        return 0.52 + 1.56 * Math.pow(Math.abs(p - 0.5) * 2, 1.45);
    return 1;
}

// Mezcla una parte (`strength`, 0..1) de la inclinación del perfil en los
// niveles: 0 deja el espectro intacto y 1 aplica el perfil puro.
function applyProfile(levels, name, strength) {
    if (!levels || !levels.length || name === "flat" || !(strength > 0))
        return levels;
    var out = new Array(levels.length);
    for (var i = 0; i < levels.length; i++) {
        var w = profileWeight(name, levels.length > 1 ? i / (levels.length - 1) : 0.5);
        out[i] = levels[i] * (1 + (w - 1) * Math.max(0, Math.min(1, strength)));
    }
    return out;
}

// Pliega `levels` en doce sectores iguales. Cada sector toma la media y el
// máximo de su tramo, los mezcla hacia el máximo y eleva el resultado con una
// potencia suave para que la música baja también mueva el campo.
function sectors(levels) {
    var n = 12;
    var out = new Array(n);
    var m = levels ? levels.length : 0;
    if (m === 0) {
        for (var z = 0; z < n; z++)
            out[z] = 0;
        return out;
    }
    for (var i = 0; i < n; i++) {
        var from = Math.floor(m * i / n);
        var to = Math.max(from + 1, Math.ceil(m * (i + 1) / n));
        var total = 0, peak = 0;
        for (var j = from; j < to; j++) {
            var level = Math.max(0, Math.min(1, Number(levels[j]) || 0));
            total += level;
            if (level > peak)
                peak = level;
        }
        var avg = total / Math.max(1, to - from);
        out[i] = Math.pow(Math.min(1, avg * 0.66 + peak * 0.54), 0.68);
    }
    return out;
}

// Pase de contraste sobre los sectores crudos: reparte cada sector frente al
// mínimo y máximo del frame y mezcla parte de ese contraste según lo fuerte
// que suene el frame. Sin él una pista suave mueve todos los sectores igual y
// el campo se ve como una sola mancha. La energía pondera los sectores graves,
// que el shader lee como motores del campo.
function frame(raw) {
    var n = raw.length;
    var min = 1, max = 0, sum = 0;
    if (n === 0)
        return { levels: [], energy: 0, max: 0 };
    for (var i = 0; i < n; i++) {
        if (raw[i] < min) min = raw[i];
        if (raw[i] > max) max = raw[i];
        sum += raw[i] * (1.35 - (i / (n - 1 || 1)) * 0.55);
    }
    var energy = Math.min(1, sum / 9.6);
    var spread = Math.max(0.10, max - min);
    var activity = Math.min(1, Math.pow(max, 0.72) * 1.16);
    var levels = new Array(n);
    for (var j = 0; j < n; j++) {
        var contrast = Math.max(0, Math.min(1, (raw[j] - min) / spread));
        levels[j] = Math.min(1, raw[j] * 0.34 + contrast * activity * 0.76);
    }
    return { levels: levels, energy: energy, max: max };
}

// Seguimiento de un polo con tasas de ataque y caída distintas, el paso
// independiente de los fps que usa el movimiento orgánico de iNiR: los
// transitorios suben de golpe y el resto se hunde suave.
function follow(cur, target, dt, attack, release) {
    var rate = target > cur ? attack : release;
    return cur + (target - cur) * (1 - Math.exp(-dt * rate));
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = { profileWeight, applyProfile, sectors, frame, follow };
}
