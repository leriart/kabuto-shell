// Escenarios de la extracción de paleta de WallpaperSettings.qml.
//
// Extrae las funciones reales del singleton QML (paletteExtraSources,
// paletteTarget, extractCommand, extractColors y handleExtractExit) y las
// ejecuta con node sobre un `root` y un `extractProcess` falsos. Comprueba
// que una extracción con fondos por pantalla (perScreen) termina tras un
// ciclo y no se relanza en bucle.
//
// Salida por stdout: JSON con el resultado de cada escenario.

"use strict";

const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const repositoryRoot = path.resolve(__dirname, "..", "..");
const settingsPath = path.join(repositoryRoot, "theme", "WallpaperSettings.qml");
const logicPath = path.join(
    repositoryRoot, "modules", "wallpaper", "WallpaperLogic.js"
);
const source = fs.readFileSync(settingsPath, "utf8");
const WallpaperLogic = require(logicPath);

function extractFunction(sourceText, name) {
    const marker = "function " + name + "(";
    const start = sourceText.indexOf(marker);
    if (start < 0)
        throw new Error("no se encontró function " + name);
    const opening = sourceText.indexOf("{", start);
    let depth = 0;
    let quote = null;
    let escaped = false;
    let lineComment = false;
    let blockComment = false;
    for (let index = opening; index < sourceText.length; index += 1) {
        const char = sourceText[index];
        const next = sourceText[index + 1];
        if (lineComment) {
            if (char === "\n")
                lineComment = false;
            continue;
        }
        if (blockComment) {
            if (char === "*" && next === "/") {
                blockComment = false;
                index += 1;
            }
            continue;
        }
        if (quote !== null) {
            if (escaped)
                escaped = false;
            else if (char === "\\")
                escaped = true;
            else if (char === quote)
                quote = null;
            continue;
        }
        if (char === "/" && next === "/") {
            lineComment = true;
            index += 1;
            continue;
        }
        if (char === "/" && next === "*") {
            blockComment = true;
            index += 1;
            continue;
        }
        if (char === "\"" || char === "'" || char === "`") {
            quote = char;
            continue;
        }
        if (char === "{") {
            depth += 1;
        } else if (char === "}") {
            depth -= 1;
            if (depth === 0)
                return sourceText.slice(start, index + 1);
        }
    }
    throw new Error("función sin cerrar: " + name);
}

const FUNCTION_NAMES = [
    "paletteExtraSources",
    "paletteTarget",
    "extractCommand",
    "extractColors",
    "handleExtractExit",
];
const functionsSource = FUNCTION_NAMES
    .map((name) => extractFunction(source, name))
    .join("\n\n");

function makeRuntime() {
    const launches = [];
    const root = {
        enabled: true,
        colorsFromWallpaper: true,
        current: "/wp/global.jpg",
        scheme: "scheme-tonal-spot",
        perScreen: { "eDP-1": "/wp/extra.jpg" },
        scriptPath: "kabuto-wallpaper",
        cacheDir: "/tmp/kabuto-cache",
        syncing: false,
        extracting: false,
        extractError: "",
        extractStdout: "",
        extractStderr: "",
        extractPending: false,
        lastExtracted: "",
        lastExtractedTarget: "",
        lastExtractedScheme: "",
        lastExtractTarget: "",
        lastExtractScheme: "",
        failedExtractTarget: "",
        failedExtractScheme: "",
        paletteSyncCount: 0,
        kdeThemeSyncCount: 0,
        syncPaletteSource() {
            this.paletteSyncCount += 1;
        },
        scheduleKdeThemeSync() {
            this.kdeThemeSyncCount += 1;
        },
    };
    const extractProcess = { running: false, command: null };
    const sandbox = {
        root,
        extractProcess,
        WallpaperLogic,
        MatugenPalette: { reload() {} },
        console,
    };
    vm.createContext(sandbox);
    vm.runInContext(functionsSource, sandbox, {
        filename: "WallpaperSettings.qml",
    });
    root.paletteExtraSources = sandbox.paletteExtraSources;
    root.paletteTarget = sandbox.paletteTarget;
    root.extractCommand = sandbox.extractCommand;
    root.extractColors = sandbox.extractColors;
    root.handleExtractExit = sandbox.handleExtractExit;
    // Envuelve extractCommand para contar los lanzamientos reales.
    const rawExtractCommand = sandbox.extractCommand;
    root.extractCommand = function() {
        const command = rawExtractCommand();
        launches.push(command.slice());
        return command;
    };
    function finishExtraction(exitCode, stdout, stderr) {
        extractProcess.running = false;
        root.extractStdout = stdout || "";
        root.extractStderr = stderr || "";
        root.handleExtractExit(exitCode);
    }
    return { root, extractProcess, launches, finishExtraction };
}

function successPayload(sourcePath) {
    return JSON.stringify({
        ok: true,
        source: sourcePath,
        scheme: "scheme-tonal-spot",
        palette: { surface: "#000000" },
        swatches: [],
        files: [],
    });
}

const out = {};

// 1) Extracción con perScreen: el destino es current|extra; al terminar
//    con éxito se actualiza lastExtractedTarget y no se relanza.
{
    const rt = makeRuntime();
    const target = rt.root.paletteTarget();
    const started = rt.root.extractColors();
    const command = rt.extractProcess.command.slice();
    const launchedBeforeExit = rt.launches.length;
    rt.finishExtraction(0, successPayload("/wp/global.jpg"));
    const repeat = rt.root.extractColors();
    out.perScreenSuccess = {
        target,
        started,
        launchesBeforeExit: launchedBeforeExit,
        launches: rt.launches.length,
        running: rt.extractProcess.running,
        extracting: rt.root.extracting,
        pending: rt.root.extractPending,
        lastExtracted: rt.root.lastExtracted,
        lastExtractedTarget: rt.root.lastExtractedTarget,
        lastExtractedScheme: rt.root.lastExtractedScheme,
        failedTarget: rt.root.failedExtractTarget,
        failedScheme: rt.root.failedExtractScheme,
        extractError: rt.root.extractError,
        command,
        repeat,
        paletteSyncCount: rt.root.paletteSyncCount,
        kdeThemeSyncCount: rt.root.kdeThemeSyncCount,
    };
    // El botón «Extraer colores ahora» (force) sí puede relanzar una vez.
    rt.root.extractColors(true);
    const launchedAfterForce = rt.launches.length;
    rt.finishExtraction(0, successPayload("/wp/global.jpg"));
    out.perScreenForce = {
        launchesAfterForce: launchedAfterForce,
        launches: rt.launches.length,
        running: rt.extractProcess.running,
    };
}

// 2) Un fallo con perScreen no se relanza en bucle; cambiar el esquema
//    permite un nuevo intento.
{
    const rt = makeRuntime();
    const target = rt.root.paletteTarget();
    rt.root.extractColors();
    rt.finishExtraction(1, "", JSON.stringify({ error: "sin ffmpeg" }));
    const repeat = rt.root.extractColors();
    out.perScreenFailure = {
        target,
        launches: rt.launches.length,
        running: rt.extractProcess.running,
        extractError: rt.root.extractError,
        failedTarget: rt.root.failedExtractTarget,
        failedScheme: rt.root.failedExtractScheme,
        lastExtractedTarget: rt.root.lastExtractedTarget,
        repeat,
    };
    rt.root.scheme = "scheme-vibrant";
    rt.root.extractColors();
    out.failureRetryScheme = {
        launches: rt.launches.length,
        running: rt.extractProcess.running,
        lastExtractScheme: rt.root.lastExtractScheme,
    };
}

// 3) Cambiar perScreen mientras se extrae encola el destino nuevo y, al
//    salir el resultado obsoleto, se lanza una sola extracción para el actual.
{
    const rt = makeRuntime();
    const firstTarget = rt.root.paletteTarget();
    rt.root.extractColors();
    rt.root.perScreen = Object.assign({}, rt.root.perScreen, {
        "DP-1": "/wp/extra2.jpg",
    });
    const pendingCall = rt.root.extractColors();
    rt.finishExtraction(0, successPayload("/wp/global.jpg"));
    const secondTarget = rt.root.paletteTarget();
    const command = rt.extractProcess.command.slice();
    out.stalePending = {
        firstTarget,
        secondTarget,
        pendingCall,
        launchesAfterStale: rt.launches.length,
        running: rt.extractProcess.running,
        lastExtractTarget: rt.root.lastExtractTarget,
        pending: rt.root.extractPending,
        command,
    };
    rt.finishExtraction(0, successPayload("/wp/global.jpg"));
    out.staleDone = {
        launches: rt.launches.length,
        running: rt.extractProcess.running,
        lastExtractedTarget: rt.root.lastExtractedTarget,
        lastExtractedScheme: rt.root.lastExtractedScheme,
    };
}

// 4) Volver al fondo anterior mientras se extrae otro: la paleta anterior
//    se invalidó al iniciar la extracción nueva, así que al volver se
//    re-extrae una sola vez y termina.
{
    const rt = makeRuntime();
    rt.root.perScreen = {};
    rt.root.extractColors();
    rt.finishExtraction(0, successPayload("/wp/global.jpg"));
    rt.root.current = "/wp/other.jpg";
    rt.root.extractColors();
    rt.root.current = "/wp/global.jpg";
    rt.root.extractColors();
    rt.finishExtraction(0, successPayload("/wp/other.jpg"));
    out.backToPrevious = {
        launchesAfterPending: rt.launches.length,
        running: rt.extractProcess.running,
        lastExtractTarget: rt.root.lastExtractTarget,
        pending: rt.root.extractPending,
    };
    rt.finishExtraction(0, successPayload("/wp/global.jpg"));
    out.backToPreviousDone = {
        launches: rt.launches.length,
        running: rt.extractProcess.running,
        lastExtractedTarget: rt.root.lastExtractedTarget,
        lastExtractedScheme: rt.root.lastExtractedScheme,
    };
}

process.stdout.write(JSON.stringify(out));
