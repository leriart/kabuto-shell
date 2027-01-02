// Escenarios de los estados de la barra dinámica.
//
// La lógica vive en modules/bar/BarSmartHide.js, que QML carga como
// JavaScript. Aquí se ejecuta ese mismo archivo con node para comprobar los
// estados y la zona clicable sin depender del compositor.
//
// Salida por stdout: JSON con el resultado de cada escenario.

"use strict";

const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const repositoryRoot = path.resolve(__dirname, "..", "..");
const modulePath = path.join(repositoryRoot, "modules", "bar", "BarSmartHide.js");

let context;
try {
    context = vm.createContext({});
    vm.runInContext(fs.readFileSync(modulePath, "utf8"), context, {
        filename: "BarSmartHide.js",
    });
} catch (error) {
    process.stderr.write(`no se pudo cargar ${modulePath}: ${error.message}\n`);
    process.exit(1);
}

const stateFor = context.stateFor;
const smartStateFor = context.smartStateFor;
const maskRect = context.maskRect;
const exclusiveZone = context.exclusiveZone;
const barOffset = context.barOffset;
const windowNear = context.windowNear;
const windowMatches = context.windowMatches;
const anyWindowNear = context.anyWindowNear;
const bodyRect = context.bodyRect;

function same(left, right) {
    if (left === right) {
        return true;
    }
    if (typeof left !== "object" || typeof right !== "object") {
        return false;
    }
    if (left === null || right === null) {
        return false;
    }
    const keys = Object.keys(left);
    if (keys.length !== Object.keys(right).length) {
        return false;
    }
    return keys.every(function (key) {
        return Object.prototype.hasOwnProperty.call(right, key) && same(left[key], right[key]);
    });
}

// Barra arriba en un monitor de 1920x1080: la ventana ocupa todo el ancho y
// 40 px de barra más 12 de aire para la sombra.
const topMetrics = {
    position: "top",
    surfaceWidth: 1920,
    surfaceHeight: 52,
    barThickness: 40,
    shadowPad: 12,
    hotEdge: 6,
};
const bottomMetrics = Object.assign({}, topMetrics, { position: "bottom" });

// Columna en un monitor vertical de 1080x1920: la ventana mide 40 de barra
// más el aire de la sombra y todo el alto de la pantalla.
const leftMetrics = {
    position: "left",
    surfaceWidth: 52,
    surfaceHeight: 1920,
    barThickness: 40,
    shadowPad: 12,
    hotEdge: 6,
};
const rightMetrics = Object.assign({}, leftMetrics, { position: "right" });

// Medidas para la ocultación inteligente por proximidad de ventanas.
const smartMetrics = {
    position: "top",
    screenWidth: 1920,
    screenHeight: 1080,
    screenName: "DP-2",
    barThickness: 40,
    shadowPad: 12,
    barWidthFrac: 0.88,
    hotEdge: 6,
};

// Con QT_SCALE_FACTOR la shell mide en coordenadas QML más pequeñas (1280x720
// al 150 % de un monitor FHD), mientras KWin publica geometría del compositor.
const scaledMetrics = {
    position: "top",
    screenWidth: 1280,
    screenHeight: 720,
    screenName: "DP-2",
    barThickness: 40,
    barWidthFrac: 0.8,
    shellScale: 1.5,
    hotEdge: 32,
};

// Segunda pantalla apilada debajo de la primaria (eDP-1 en (0,1080) con
// escala KDE 1 y QT_SCALE_FACTOR=1.5): KWin publica geometría local a la
// salida en píxeles del compositor y la barra vive en 1280x720 QML.
const secondaryMetrics = {
    position: "top",
    screenWidth: 1280,
    screenHeight: 720,
    screenName: "eDP-1",
    barThickness: 40,
    barWidthFrac: 0.8,
    shellScale: 1.5,
    hotEdge: 16,
};

const nearTop = {
    appId: "app",
    x: 400,
    y: 0,
    width: 800,
    height: 600,
    output: "DP-2",
    minimized: false,
    visible: true,
};
const farWindow = {
    appId: "app",
    x: 400,
    y: 600,
    width: 800,
    height: 200,
    output: "DP-2",
    minimized: false,
    visible: true,
};
// La barra visible termina en y=40: este borde exacto ya está pegado.
const touchingTop = {
    appId: "app",
    x: 400,
    y: 40,
    width: 800,
    height: 200,
    output: "DP-2",
    minimized: false,
    visible: true,
};
// Un píxel más abajo ya no toca la barra con margen 0.
const onePxBelowTop = Object.assign({}, touchingTop, { y: 41 });

const cases = [
    {
        id: "anclada",
        detail: "anclada se queda visible aunque no haya ratón",
        run: () => stateFor(true, false),
        expected: "anchored",
    },
    {
        id: "anclada-con-raton",
        detail: "anclada sigue igual con el ratón encima",
        run: () => stateFor(true, true),
        expected: "anchored",
    },
    {
        id: "dinamica-sin-raton",
        detail: "dinámica sin ratón se aparta al filo",
        run: () => stateFor(false, false),
        expected: "hidden",
    },
    {
        id: "dinamica-con-raton",
        detail: "dinámica con el ratón al filo se revela",
        run: () => stateFor(false, true),
        expected: "revealed",
    },
    {
        id: "mascara-oculta-arriba",
        detail: "oculta arriba, la franja sensible queda en el filo superior",
        run: () => maskRect("hidden", topMetrics),
        expected: { x: 0, y: 0, width: 1920, height: 6 },
    },
    {
        id: "mascara-oculta-abajo",
        detail: "oculta abajo, la franja sensible queda en el filo inferior",
        run: () => maskRect("hidden", bottomMetrics),
        expected: { x: 0, y: 46, width: 1920, height: 6 },
    },
    {
        id: "mascara-oculta-izquierda",
        detail: "oculta a la izquierda, la franja sensible queda en el filo",
        run: () => maskRect("hidden", leftMetrics),
        expected: { x: 0, y: 0, width: 6, height: 1920 },
    },
    {
        id: "mascara-oculta-derecha",
        detail: "oculta a la derecha, la franja sensible queda al otro filo",
        run: () => maskRect("hidden", rightMetrics),
        expected: { x: 46, y: 0, width: 6, height: 1920 },
    },
    {
        id: "mascara-arriba",
        detail: "arriba la barra acepta el cuerpo menos el aire de la sombra",
        run: () => maskRect("revealed", topMetrics),
        expected: { x: 0, y: 0, width: 1920, height: 40 },
    },
    {
        id: "mascara-abajo",
        detail: "abajo el cuerpo se pega al filo inferior",
        run: () => maskRect("revealed", bottomMetrics),
        expected: { x: 0, y: 12, width: 1920, height: 40 },
    },
    {
        id: "mascara-izquierda",
        detail: "a la izquierda el cuerpo ocupa el filo",
        run: () => maskRect("revealed", leftMetrics),
        expected: { x: 0, y: 0, width: 40, height: 1920 },
    },
    {
        id: "mascara-derecha",
        detail: "a la derecha la columna deja el aire de la sombra por dentro",
        run: () => maskRect("revealed", rightMetrics),
        expected: { x: 12, y: 0, width: 40, height: 1920 },
    },
    {
        id: "mascara-fraccion-revelada-arriba",
        detail: "con ancho fraccional sólo el tramo de la barra acepta clics",
        run: () => maskRect("revealed", {
            ...topMetrics,
            barWidthFrac: 0.84,
            edgeInset: 4,
        }),
        expected: { x: 154, y: 4, width: 1613, height: 40 },
    },
    {
        id: "mascara-fraccion-oculta-arriba",
        detail: "oculta, la franja sensible tampoco tapa los laterales",
        run: () => maskRect("hidden", {
            ...topMetrics,
            barWidthFrac: 0.84,
        }),
        expected: { x: 154, y: 0, width: 1613, height: 6 },
    },
    {
        id: "mascara-fraccion-revelada-abajo",
        detail: "abajo con inset de forma la máscara coincide con la superficie",
        run: () => maskRect("revealed", {
            ...bottomMetrics,
            barWidthFrac: 0.84,
            edgeInset: 4,
        }),
        expected: { x: 154, y: 8, width: 1613, height: 40 },
    },
    {
        id: "oculta-offset-deslizamiento",
        detail: "oculta se desliza fuera de pantalla como el dock",
        run: () => barOffset("hidden", topMetrics),
        expected: 52,
    },
    {
        id: "revelada-offset-cero",
        detail: "revelada queda en su sitio",
        run: () => barOffset("revealed", topMetrics),
        expected: 0,
    },
    {
        id: "anclada-reserva-franja",
        detail: "anclada reserva su grosor en el compositor",
        run: () => exclusiveZone(true, 40),
        expected: 40,
    },
    {
        id: "dinamica-no-reserva",
        detail: "dinámica no reserva nada: las ventanas llegan al borde",
        run: () => exclusiveZone(false, 40),
        expected: 0,
    },
    {
        id: "anclada-reserva-escala",
        detail: "con QT_SCALE_FACTOR la reserva se convierte a píxeles nativos",
        run: () => exclusiveZone(true, 40, 4, 1.25),
        expected: 55,
    },
    {
        id: "inteligente-escritorio-vacio",
        detail: "sin ventanas cerca la barra dinámica se queda visible",
        run: () => smartStateFor(false, false, false),
        expected: "revealed",
    },
    {
        id: "inteligente-ventana-cerca",
        detail: "con una ventana cerca la barra se oculta",
        run: () => smartStateFor(false, false, true),
        expected: "hidden",
    },
    {
        id: "inteligente-raton-manda",
        detail: "el puntero sobre la barra la revela aunque haya ventana cerca",
        run: () => smartStateFor(false, true, true),
        expected: "revealed",
    },
    {
        id: "inteligente-anclada-manda",
        detail: "anclada ignora ventanas y puntero",
        run: () => smartStateFor(true, false, true),
        expected: "anchored",
    },
    {
        id: "inteligente-fullscreen-oculta",
        detail: "en fullscreen ni la anclada se queda fija: oculta en reposo",
        run: () => smartStateFor(true, false, false, true),
        expected: "hidden",
    },
    {
        id: "inteligente-fullscreen-revela",
        detail: "en fullscreen el puntero en el filo la revela",
        run: () => smartStateFor(true, true, false, true),
        expected: "revealed",
    },
    {
        id: "inteligente-fullscreen-dinamica",
        detail: "sin anclar y sin puntero, fullscreen oculta aunque no haya ventana cerca",
        run: () => smartStateFor(false, false, false, true),
        expected: "hidden",
    },
    {
        id: "inteligente-sin-ventanas-con-apps",
        detail: "sin geometrías de ventanas no se oculta aunque windowAppIds no esté vacío",
        run: () => smartStateFor(
            false,
            false,
            anyWindowNear(smartMetrics, [], 0)
        ),
        expected: "revealed",
    },
    {
        id: "inteligente-ventana-lejos",
        detail: "una ventana lejos deja la barra visible",
        run: () => smartStateFor(
            false,
            false,
            anyWindowNear(smartMetrics, [farWindow], 0)
        ),
        expected: "revealed",
    },
    {
        id: "inteligente-ventana-pegada",
        detail: "una ventana pegada o solapando la barra la oculta",
        run: () => smartStateFor(
            false,
            false,
            anyWindowNear(smartMetrics, [touchingTop], 0)
        ),
        expected: "hidden",
    },
    {
        id: "cuerpo-arriba",
        detail: "la barra horizontal flota centrada con su ancho efectivo",
        run: () => bodyRect(smartMetrics),
        expected: { x: 115, y: 0, width: 1690, height: 40 },
    },
    {
        id: "ventana-cerca-arriba",
        detail: "una ventana que solapa la barra está cerca",
        run: () => windowNear(smartMetrics, nearTop, 0),
        expected: true,
    },
    {
        id: "ventana-lejos",
        detail: "una ventana en el centro no molesta a la barra",
        run: () => windowNear(smartMetrics, farWindow, 0),
        expected: false,
    },
    {
        id: "ventana-pegada-borde",
        detail: "con margen 0 el borde exacto de la barra cuenta como contacto",
        run: () => windowNear(smartMetrics, touchingTop, 0),
        expected: true,
    },
    {
        id: "ventana-a-un-pixel",
        detail: "un píxel de separación ya no oculta la barra con margen 0",
        run: () => windowNear(smartMetrics, onePxBelowTop, 0),
        expected: false,
    },
    {
        id: "ventana-margen-explicito",
        detail: "un margen explícito mayor amplía la zona sólo si se pide",
        run: () => windowNear(smartMetrics, onePxBelowTop, 24),
        expected: true,
    },
    {
        id: "ventana-se-mueve-cerca",
        detail: "al mover la ventana hacia el borde se acerca a la barra",
        run: () => windowNear(
            smartMetrics,
            Object.assign({}, farWindow, { y: 10, height: 120 }),
            0
        ),
        expected: true,
    },
    {
        id: "ventana-otra-pantalla",
        detail: "una ventana de otro monitor no oculta esta barra",
        run: () => windowNear(
            smartMetrics,
            Object.assign({}, nearTop, { output: "eDP-1" }),
            0
        ),
        expected: false,
    },
    {
        id: "ventana-sin-salida",
        detail: "sin salida publicada no se puede asegurar que sea de esta pantalla",
        run: () => windowNear(
            smartMetrics,
            Object.assign({}, nearTop, { output: "" }),
            0
        ),
        expected: false,
    },
    {
        id: "ventana-minimizada",
        detail: "una ventana minimizada no cuenta como ventana abierta",
        run: () => windowNear(
            smartMetrics,
            Object.assign({}, nearTop, { minimized: true }),
            0
        ),
        expected: false,
    },
    {
        id: "ventana-otro-escritorio",
        detail: "una ventana de otro escritorio no oculta la barra",
        run: () => windowNear(
            smartMetrics,
            Object.assign({}, nearTop, { visible: false }),
            0
        ),
        expected: false,
    },
    {
        id: "ventana-no-normal",
        detail: "una ventana que no es normal (dock, skipTaskbar...) no oculta",
        run: () => windowNear(
            smartMetrics,
            Object.assign({}, nearTop, { normalWindow: false }),
            0
        ),
        expected: false,
    },
    {
        id: "ventana-geometria-vacia",
        detail: "una ventana sin tamaño válido no oculta la barra",
        run: () => windowNear(
            smartMetrics,
            Object.assign({}, nearTop, { width: 0, height: 0 }),
            0
        ),
        expected: false,
    },
    {
        id: "cualquier-ventana-cerca",
        detail: "basta una ventana cercana entre varias para ocultar",
        run: () => anyWindowNear(smartMetrics, [farWindow, nearTop], 0),
        expected: true,
    },
    {
        id: "escalada-ventana-fuera-tramo",
        detail: "con QT_SCALE_FACTOR la ventana física se pasa a coordenadas QML",
        run: () => windowNear(scaledMetrics, {
            x: 50, y: 0, width: 110, height: 100,
            output: "DP-2", minimized: false, visible: true,
        }, 0),
        expected: false,
    },
    {
        id: "escalada-ventana-cerca",
        detail: "una ventana que sí solapa la barra escalada sigue contando",
        run: () => windowNear(scaledMetrics, {
            x: 300, y: 20, width: 900, height: 400,
            output: "DP-2", minimized: false, visible: true,
        }, 0),
        expected: true,
    },
    {
        id: "escalada-sin-ventana-cerca",
        detail: "el estado inteligente sigue revelado si la ventana no está cerca",
        run: () => smartStateFor(
            false,
            false,
            anyWindowNear(scaledMetrics, [{
                x: 50, y: 0, width: 110, height: 100,
                output: "DP-2", minimized: false, visible: true,
            }], 0)
        ),
        expected: "revealed",
    },
    {
        id: "segunda-pantalla-cuerpo",
        detail: "la barra de la segunda pantalla se centra en su ancho lógico",
        run: () => bodyRect(secondaryMetrics),
        expected: { x: 128, y: 0, width: 1024, height: 40 },
    },
    {
        id: "segunda-pantalla-ventana-cerca",
        detail: "una ventana maximizada en eDP-1 toca la barra de eDP-1",
        run: () => windowNear(secondaryMetrics, {
            x: 8, y: 8, width: 1904, height: 1064,
            output: "eDP-1", minimized: false, visible: true,
        }, 0),
        expected: true,
    },
    {
        id: "segunda-pantalla-ventana-otra-salida",
        detail: "una ventana maximizada en DP-2 no oculta la barra de eDP-1",
        run: () => windowNear(secondaryMetrics, {
            x: 0, y: 0, width: 1920, height: 1080,
            output: "DP-2", minimized: false, visible: true,
        }, 0),
        expected: false,
    },
    {
        id: "segunda-pantalla-ventana-lejos",
        detail: "una ventana centrada en eDP-1 no toca la barra superior",
        run: () => windowNear(secondaryMetrics, {
            x: 900, y: 300, width: 400, height: 300,
            output: "eDP-1", minimized: false, visible: true,
        }, 0),
        expected: false,
    },
    {
        id: "segunda-pantalla-estado-con-ventana-en-primaria",
        detail: "sólo una ventana en DP-2 deja visible la barra de eDP-1",
        run: () => smartStateFor(false, false, anyWindowNear(secondaryMetrics, [{
            x: 0, y: 0, width: 1920, height: 1080,
            output: "DP-2", minimized: false, visible: true,
        }], 0)),
        expected: "revealed",
    },
    {
        id: "segunda-pantalla-estado-propia-cerca",
        detail: "una ventana en eDP-1 que toca la barra la oculta",
        run: () => smartStateFor(false, false, anyWindowNear(secondaryMetrics, [{
            x: 8, y: 8, width: 1904, height: 1064,
            output: "eDP-1", minimized: false, visible: true,
        }], 0)),
        expected: "hidden",
    },
    {
        id: "segunda-pantalla-revelado-raton",
        detail: "el puntero revela la barra de eDP-1 aunque la ventana la tape",
        run: () => smartStateFor(false, true, true),
        expected: "revealed",
    },
    {
        id: "pantalla-sin-nombre-no-oculta",
        detail: "sin nombre de salida propio ninguna ventana oculta la barra",
        run: () => windowNear(
            Object.assign({}, secondaryMetrics, { screenName: "" }),
            {
                x: 8, y: 8, width: 1904, height: 1064,
                output: "eDP-1", minimized: false, visible: true,
            },
            0
        ),
        expected: false,
    },
    {
        id: "pantalla-sin-nombre-y-ventana-sin-salida",
        detail: "sin identidad en ninguno de los dos lados no se oculta",
        run: () => windowMatches(
            Object.assign({}, secondaryMetrics, { screenName: "" }),
            {
                x: 0, y: 0, width: 1920, height: 1080,
                output: "", minimized: false, visible: true,
            }
        ),
        expected: false,
    },
    {
        id: "segunda-pantalla-ventana-sin-salida-no-oculta",
        detail: "una ventana sin salida publicada no oculta la barra de eDP-1",
        run: () => windowNear(secondaryMetrics, {
            x: 8, y: 8, width: 1904, height: 1064,
            output: "", minimized: false, visible: true,
        }, 0),
        expected: false,
    },
    {
        id: "segunda-pantalla-nombre-normalizado",
        detail: "los nombres de salida se comparan sin espacios ni mayúsculas",
        run: () => windowNear(
            Object.assign({}, secondaryMetrics, { screenName: " eDP-1 " }),
            {
                x: 8, y: 8, width: 1904, height: 1064,
                output: "edp-1", minimized: false, visible: true,
            },
            0
        ),
        expected: true,
    },
    {
        id: "segunda-pantalla-sin-geometria-no-oculta",
        detail: "sin dimensiones válidas de pantalla la barra no se oculta",
        run: () => windowNear(
            Object.assign({}, secondaryMetrics, {
                screenWidth: 0,
                screenHeight: 0,
            }),
            {
                x: 8, y: 8, width: 1904, height: 1064,
                output: "eDP-1", minimized: false, visible: true,
            },
            0
        ),
        expected: false,
    },
    {
        id: "segunda-pantalla-mascara-oculta",
        detail: "la franja sensible de la segunda pantalla queda en su filo",
        run: () => maskRect("hidden", {
            ...secondaryMetrics,
            surfaceWidth: 1280,
            surfaceHeight: 52,
            shadowPad: 12,
        }),
        expected: { x: 128, y: 0, width: 1024, height: 16 },
    },
];

const results = {};
for (const item of cases) {
    let value;
    try {
        value = item.run();
    } catch (error) {
        value = `error: ${error.message}`;
    }
    results[item.id] = {
        ok: same(value, item.expected),
        expected: item.expected,
        value: value === undefined ? null : value,
        detail: item.detail,
    };
}

process.stdout.write(JSON.stringify(results));
