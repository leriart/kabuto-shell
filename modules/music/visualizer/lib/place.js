// Geometría de colocación de la caja del visualizador: giro y perspectiva.
//
// Adaptada de Ryoku (https://github.com/ryoku-dev/ryoku), GPL-3.0:
// ui/lib/place.js. Kabuto Shell es GPL-3.0; ver docs/visualizer-ryoku.md.
// Todo trabaja en píxeles: una fracción del ancho y una del alto son
// longitudes distintas, así que girar entre ellas no sería un giro real.

function tiltMatrix(ax, ay, w, h) {
    if (!(w > 0) || !(h > 0))
        return identity();
    var a = ax * Math.PI / 180, b = ay * Math.PI / 180;
    var sa = Math.sin(a), ca = Math.cos(a);
    var sb = Math.sin(b), cb = Math.cos(b);
    var d = 1.2 * Math.max(w, h);
    var lean = [
        [cb, sb * sa, 0, 0],
        [0, ca, 0, 0],
        [0, 0, 1, 0],
        [sb / d, -cb * sa / d, 0, 1]
    ];
    // El desplazamiento posterior al inclinado se multiplica por w con él,
    // lo que mantiene el centro en su sitio.
    var m = mul(shift(w / 2, h / 2), mul(lean, shift(-w / 2, -h / 2)));

    // La perspectiva cruda saca la caja de su rectángulo: el borde cercano
    // crece y el lejano se queda corto. Una afinidad compuesta después de
    // una matriz proyectiva actúa sobre el punto ya dividido, así que ajusta
    // la imagen recién calculada otra vez dentro de la caja.
    var q = [project(m, 0, 0), project(m, w, 0), project(m, 0, h), project(m, w, h)];
    var minX = Math.min(q[0].x, q[1].x, q[2].x, q[3].x);
    var maxX = Math.max(q[0].x, q[1].x, q[2].x, q[3].x);
    var minY = Math.min(q[0].y, q[1].y, q[2].y, q[3].y);
    var maxY = Math.max(q[0].y, q[1].y, q[2].y, q[3].y);
    var sx = w / Math.max(1e-6, maxX - minX);
    var sy = h / Math.max(1e-6, maxY - minY);
    var fit = mul(shift(w / 2, h / 2),
                  mul(scale(sx, sy), shift(-(minX + maxX) / 2, -(minY + maxY) / 2)));
    return mul(fit, m);
}

// Inclina sobre los ejes propios de la caja y después gira. Qt compone la
// lista `transform` fuera de `rotation`, así que dar los dos a la vez invierte
// el orden y deforma las barras.
function boxMatrix(deg, ax, ay, w, h) {
    return mul(spin(deg, w / 2, h / 2), tiltMatrix(ax, ay, w, h));
}

function spin(deg, cx, cy) {
    var a = deg * Math.PI / 180;
    var c = Math.cos(a), s = Math.sin(a);
    var r = [[c, -s, 0, 0], [s, c, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]];
    return mul(shift(cx, cy), mul(r, shift(-cx, -cy)));
}

function scale(sx, sy) {
    return [[sx, 0, 0, 0], [0, sy, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]];
}

function identity() {
    return [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]];
}

function shift(dx, dy) {
    return [[1, 0, 0, dx], [0, 1, 0, dy], [0, 0, 1, 0], [0, 0, 0, 1]];
}

function mul(m, n) {
    var out = [];
    for (var r = 0; r < 4; r++) {
        out.push([]);
        for (var c = 0; c < 4; c++) {
            var s = 0;
            for (var k = 0; k < 4; k++)
                s += m[r][k] * n[k][c];
            out[r].push(s);
        }
    }
    return out;
}

// En orden de filas y plano, que es el orden que espera Qt.matrix4x4.
function flat(m) {
    return m[0].concat(m[1], m[2], m[3]);
}

function project(m, x, y) {
    var w = m[3][0] * x + m[3][1] * y + m[3][3];
    return {
        x: (m[0][0] * x + m[0][1] * y + m[0][3]) / w,
        y: (m[1][0] * x + m[1][1] * y + m[1][3]) / w
    };
}

function turn(x, y, a) {
    var c = Math.cos(a), s = Math.sin(a);
    return { x: x * c - y * s, y: x * s + y * c };
}

function intoBox(dx, dy, deg) {
    return turn(dx, dy, -deg * Math.PI / 180);
}

function centreOf(box, screen) {
    return { x: (box.x + box.w / 2) * screen.w, y: (box.y + box.h / 2) * screen.h };
}

function gripAt(box, deg, screen) {
    var c = centreOf(box, screen);
    var o = turn(box.w * screen.w / 2, box.h * screen.h / 2, deg * Math.PI / 180);
    return { x: c.x + o.x, y: c.y + o.y };
}

function anchorAt(box, deg, screen) {
    var c = centreOf(box, screen);
    var o = turn(-box.w * screen.w / 2, -box.h * screen.h / 2, deg * Math.PI / 180);
    return { x: c.x + o.x, y: c.y + o.y };
}

function resize(base, deg, dx, dy, screen, min) {
    var l = intoBox(dx, dy, deg);
    var wpx = Math.max(min.w * screen.w, base.w * screen.w + l.x);
    var hpx = Math.max(min.h * screen.h, base.h * screen.h + l.y);
    var a = anchorAt(base, deg, screen);
    var half = turn(wpx / 2, hpx / 2, deg * Math.PI / 180);
    var cx = a.x + half.x;
    var cy = a.y + half.y;
    return {
        x: (cx - wpx / 2) / screen.w,
        y: (cy - hpx / 2) / screen.h,
        w: wpx / screen.w,
        h: hpx / screen.h
    };
}

function angleAt(cx, cy, px, py) {
    return Math.atan2(py - cy, px - cx) * 180 / Math.PI;
}

function magnet(deg, step, tol) {
    var snap = Math.round(deg / step) * step;
    return Math.abs(deg - snap) < tol ? snap : deg;
}

function wrap(deg) {
    var d = deg % 360;
    return d < 0 ? d + 360 : d;
}

function shortestTurn(from, to) {
    return ((to - from + 540) % 360) - 180;
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = { turn, intoBox, centreOf, gripAt, anchorAt, resize,
                       angleAt, magnet, wrap, shortestTurn,
                       boxMatrix, spin,
                       tiltMatrix, identity, flat, project };
}
