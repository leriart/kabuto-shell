// Escenarios de detección de captura del micrófono.
//
// La lógica vive en modules/bar/MicState.js, que QML carga como JavaScript.
// Aquí se ejecuta ese mismo archivo con node y se simula el grafo de
// PipeWire (nodos, links y linkGroups con estado) para comprobar los casos
// que antes dejaban el chip de micrófono oculto.

"use strict";

const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const repositoryRoot = path.resolve(__dirname, "..", "..");
const modulePath = path.join(repositoryRoot, "modules", "bar", "MicState.js");

let context;
try {
    const source = fs
        .readFileSync(modulePath, "utf8")
        .replace(/^\s*\.pragma\s+library\s*$/gm, "");
    context = vm.createContext({});
    vm.runInContext(source, context, { filename: "MicState.js" });
} catch (error) {
    process.stderr.write(`no se pudo cargar ${modulePath}: ${error.message}\n`);
    process.exit(1);
}

const evaluate = context.evaluate;
const isActiveState = context.isActiveState;
const isAudioSourceNode = context.isAudioSourceNode;
const isCaptureStreamNode = context.isCaptureStreamNode;

const FLAGS = { audio: 1, stream: 4, source: 8, sink: 16 };
const ACTIVE = 6;
const PAUSED = 5;
const UNLINKED = 1;

function makeNode(name, type, extra) {
    return Object.assign(
        {
            name: name,
            type: type,
            isStream: (type & FLAGS.stream) !== 0,
            isSink: (type & FLAGS.sink) !== 0,
            audio: {},
            properties: {},
        },
        extra || {},
    );
}

const mic = makeNode("alsa_input.pci.mic", 9, { id: 10 });
const usbMic = makeNode("alsa_input.usb.mic", 9, { id: 11 });
const duplex = makeNode("bluez_input.headset", 25, { id: 12 });
const monitor = makeNode("alsa_output.speaker.monitor", 9, { id: 13 });
const sink = makeNode("alsa_output.speaker", 17, { id: 14 });
const capture = makeNode("Firefox", 13, { id: 20 });
const captureTwo = makeNode("OBS", 13, { id: 21 });
const playback = makeNode("Spotify", 21, { id: 22 });

function connection(source, target, state) {
    return {
        source: source,
        target: target,
        state: state === undefined ? ACTIVE : state,
    };
}

function resultOf(input) {
    const output = evaluate(Object.assign({ flags: FLAGS, activeState: ACTIVE }, input));
    return {
        captureActive: output.captureActive,
        source: output.source ? output.source.name : "",
        captureSource: output.captureSource ? output.captureSource.name : "",
        hasSource: output.hasSource,
        activeCount: output.activeSources.length,
    };
}

function same(value, expected) {
    const keys = Object.keys(expected);
    for (const key of keys) {
        if (value[key] !== expected[key]) {
            return {
                ok: false,
                detail: `${key}: esperado ${JSON.stringify(expected[key])}, obtenido ${JSON.stringify(value[key])}`,
            };
        }
    }
    return { ok: true, detail: JSON.stringify(value) };
}

const cases = [
    {
        id: "active_capture_default",
        name: "Un enlace activo del micro por defecto muestra el chip",
        run: () =>
            resultOf({
                defaultSource: mic,
                nodes: [mic, capture],
                groups: [connection(mic, capture)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: true,
                source: mic.name,
                captureSource: mic.name,
                hasSource: true,
                activeCount: 1,
            }),
    },
    {
        id: "paused_capture_hidden",
        name: "Un enlace pausado no cuenta como captura activa",
        run: () =>
            resultOf({
                defaultSource: mic,
                nodes: [mic, capture],
                links: [connection(mic, capture, PAUSED)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: false,
                source: mic.name,
                captureSource: "",
                hasSource: true,
                activeCount: 0,
            }),
    },
    {
        id: "unlinked_capture_hidden",
        name: "Un enlace desenlazado no cuenta como captura activa",
        run: () =>
            resultOf({
                defaultSource: mic,
                nodes: [mic, capture],
                groups: [connection(mic, capture, UNLINKED)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: false,
                source: mic.name,
                captureSource: "",
                hasSource: true,
                activeCount: 0,
            }),
    },
    {
        id: "null_default_with_active_capture",
        name: "Sin fuente por defecto, la captura activa resuelve el micro real",
        run: () =>
            resultOf({
                defaultSource: null,
                nodes: [mic, capture],
                links: [connection(mic, capture)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: true,
                source: mic.name,
                captureSource: mic.name,
                hasSource: true,
                activeCount: 1,
            }),
    },
    {
        id: "capture_differs_from_default",
        name: "Si se captura otro micro distinto al por defecto, se usa el capturado",
        run: () =>
            resultOf({
                defaultSource: mic,
                nodes: [mic, usbMic, capture],
                groups: [connection(usbMic, capture)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: true,
                source: usbMic.name,
                captureSource: usbMic.name,
                hasSource: true,
                activeCount: 1,
            }),
    },
    {
        id: "default_active_wins_over_other",
        name: "Si el micro por defecto también captura, se prefiere ése",
        run: () =>
            resultOf({
                defaultSource: mic,
                nodes: [mic, usbMic, capture, captureTwo],
                groups: [
                    connection(usbMic, captureTwo),
                    connection(mic, capture),
                ],
            }),
        expect: (value) =>
            same(value, {
                captureActive: true,
                source: mic.name,
                captureSource: mic.name,
                hasSource: true,
                activeCount: 2,
            }),
    },
    {
        id: "preferred_source_when_captured",
        name: "Si el por defecto no captura, la fuente preferida capturada manda",
        run: () =>
            resultOf({
                defaultSource: mic,
                preferredSource: usbMic,
                nodes: [mic, usbMic, capture],
                links: [connection(usbMic, capture)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: true,
                source: usbMic.name,
                captureSource: usbMic.name,
                hasSource: true,
                activeCount: 1,
            }),
    },
    {
        id: "monitor_capture_ignored",
        name: "Capturar el monitor del altavoz no se confunde con el micrófono",
        run: () =>
            resultOf({
                defaultSource: null,
                nodes: [monitor, capture],
                groups: [connection(monitor, capture)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: false,
                source: "",
                captureSource: "",
                hasSource: false,
                activeCount: 0,
            }),
    },
    {
        id: "playback_link_ignored",
        name: "Un enlace de reproducción de una app no activa el micrófono",
        run: () =>
            resultOf({
                defaultSource: mic,
                nodes: [mic, playback, sink],
                groups: [connection(playback, sink)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: false,
                source: mic.name,
                captureSource: "",
                hasSource: true,
                activeCount: 0,
            }),
    },
    {
        id: "mic_to_sink_ignored",
        name: "Un enlace del micro a una salida no es una captura de app",
        run: () =>
            resultOf({
                defaultSource: mic,
                nodes: [mic, sink],
                links: [connection(mic, sink)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: false,
                source: mic.name,
                captureSource: "",
                hasSource: true,
                activeCount: 0,
            }),
    },
    {
        id: "duplex_headset_capture",
        name: "Un auricular dúplex (fuente y salida) detecta su captura",
        run: () =>
            resultOf({
                defaultSource: null,
                nodes: [duplex, capture],
                groups: [connection(duplex, capture)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: true,
                source: duplex.name,
                captureSource: duplex.name,
                hasSource: true,
                activeCount: 1,
            }),
    },
    {
        id: "default_source_without_capture",
        name: "Sin captura, el micro por defecto sigue disponible para Configs rápidas",
        run: () =>
            resultOf({
                defaultSource: mic,
                nodes: [mic, capture],
                groups: [],
            }),
        expect: (value) =>
            same(value, {
                captureActive: false,
                source: mic.name,
                captureSource: "",
                hasSource: true,
                activeCount: 0,
            }),
    },
    {
        id: "hardware_source_fallback",
        name: "Sin fuente por defecto ni captura, cae al primer micro disponible",
        run: () =>
            resultOf({
                defaultSource: null,
                nodes: [capture, mic, usbMic],
                links: [],
            }),
        expect: (value) =>
            same(value, {
                captureActive: false,
                source: mic.name,
                captureSource: "",
                hasSource: true,
                activeCount: 0,
            }),
    },
    {
        id: "preferred_source_fallback",
        name: "Sin fuente por defecto, la preferida va antes que el primer micro",
        run: () =>
            resultOf({
                defaultSource: null,
                preferredSource: usbMic,
                nodes: [mic, usbMic],
                links: [],
            }),
        expect: (value) =>
            same(value, {
                captureActive: false,
                source: usbMic.name,
                captureSource: "",
                hasSource: true,
                activeCount: 0,
            }),
    },
    {
        id: "no_microphone_available",
        name: "Sin micros ni captura, no hay fuente que mostrar",
        run: () =>
            resultOf({
                defaultSource: null,
                nodes: [capture, playback, sink, monitor],
                links: [connection(monitor, capture), connection(playback, sink)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: false,
                source: "",
                captureSource: "",
                hasSource: false,
                activeCount: 0,
            }),
    },
    {
        id: "groups_and_links_dedupe",
        name: "Grupo y enlace del mismo micro no duplican la fuente activa",
        run: () =>
            resultOf({
                defaultSource: null,
                nodes: [mic, capture],
                groups: [connection(mic, capture)],
                links: [connection(mic, capture)],
            }),
        expect: (value) =>
            same(value, {
                captureActive: true,
                source: mic.name,
                captureSource: mic.name,
                hasSource: true,
                activeCount: 1,
            }),
    },
    {
        id: "state_transition_reacts",
        name: "El estado del enlace se lee en cada evaluación (pausa → activo)",
        run: () => {
            const link = connection(mic, capture, PAUSED);
            const paused = resultOf({
                defaultSource: mic,
                nodes: [mic, capture],
                groups: [link],
            });
            link.state = ACTIVE;
            const active = resultOf({
                defaultSource: mic,
                nodes: [mic, capture],
                groups: [link],
            });
            return { paused: paused.captureActive, active: active.captureActive };
        },
        expect: (value) =>
            same(value, { paused: false, active: true }),
    },
    {
        id: "node_classification_flags",
        name: "La clasificación de nodos respeta los bits de PwNodeType",
        run: () => ({
            mic: isAudioSourceNode(mic, FLAGS),
            duplex: isAudioSourceNode(duplex, FLAGS),
            monitor: isAudioSourceNode(monitor, FLAGS),
            sink: isAudioSourceNode(sink, FLAGS),
            playback: isAudioSourceNode(playback, FLAGS),
            captureSource: isAudioSourceNode(capture, FLAGS),
            inputStream: isCaptureStreamNode(capture, FLAGS),
            outputStream: isCaptureStreamNode(playback, FLAGS),
            sinkTarget: isCaptureStreamNode(sink, FLAGS),
            micTarget: isCaptureStreamNode(mic, FLAGS),
        }),
        expect: (value) =>
            same(value, {
                mic: true,
                duplex: true,
                monitor: false,
                sink: false,
                playback: false,
                captureSource: false,
                inputStream: true,
                outputStream: false,
                sinkTarget: false,
                micTarget: false,
            }),
    },
    {
        id: "active_state_helper",
        name: "Sólo PwLinkState.Active (o el estado activo pedido) cuenta",
        run: () => ({
            active: isActiveState(ACTIVE, ACTIVE),
            paused: isActiveState(PAUSED, ACTIVE),
            unlinked: isActiveState(UNLINKED, ACTIVE),
            undefined: isActiveState(undefined, ACTIVE),
            custom: isActiveState(99, 99),
        }),
        expect: (value) =>
            same(value, {
                active: true,
                paused: false,
                unlinked: false,
                undefined: false,
                custom: true,
            }),
    },
];

const results = cases.map((item) => {
    try {
        const outcome = item.expect(item.run());
        return {
            id: item.id,
            name: item.name,
            ok: outcome.ok,
            detail: outcome.detail,
        };
    } catch (error) {
        return {
            id: item.id,
            name: item.name,
            ok: false,
            detail: `error: ${error.message}`,
        };
    }
});

process.stdout.write(`${JSON.stringify({ cases: results }, null, 2)}\n`);
