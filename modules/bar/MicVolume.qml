import Quickshell
import Quickshell.Services.Pipewire
import QtQuick
import "./MicState.js" as MicState

// Volumen del micrófono que está capturando (por defecto o la fuente real).
// Sólo aparece cuando hay una captura activa: un enlace en estado Active de
// una fuente de audio (nunca un monitor ni una salida) a un stream de entrada.
VolumeChip {
    id: root

    readonly property var pipewireNodes: Pipewire.nodes ? Pipewire.nodes.values : []
    readonly property var pipewireLinkGroups: Pipewire.linkGroups ? Pipewire.linkGroups.values : []
    readonly property var pipewireLinks: Pipewire.links ? Pipewire.links.values : []
    readonly property var pipewireFlags: ({
        audio: PwNodeType.Audio,
        stream: PwNodeType.Stream,
        source: PwNodeType.Source,
        sink: PwNodeType.Sink
    })
    readonly property var micState: MicState.evaluate({
        defaultSource: Pipewire.defaultAudioSource,
        preferredSource: Pipewire.preferredDefaultAudioSource,
        nodes: root.pipewireNodes,
        groups: root.pipewireLinkGroups,
        links: root.pipewireLinks,
        activeState: PwLinkState.Active,
        flags: root.pipewireFlags
    })
    readonly property var source: root.micState.source
    readonly property bool micActive: root.micState.captureActive

    // Mantiene los nodos y enlaces vivos desde el arranque. Sin trackear
    // links/linkGroups, PwLink.state queda en Unlinked y nunca llega a Active.
    PwObjectTracker { objects: root.pipewireNodes }
    PwObjectTracker { objects: root.pipewireLinkGroups }
    PwObjectTracker { objects: root.pipewireLinks }

    audioNode: root.source
    microphone: true
    property bool wantsVisible: root.micActive
    visible: root.wantsVisible
}
