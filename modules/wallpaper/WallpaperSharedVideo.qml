import QtMultimedia
import QtQuick
import "WallpaperLogic.js" as WallpaperLogic

/*
  Hub único del vídeo de fondo compartido entre pantallas (sólo se instancia
  cuando el runtime anuncia `video-frame-relay`, es decir Kani; en Quickshell
  C++ ni se crea).

  Cada pantalla puede tener un vídeo distinto (fondo por pantalla), así que
  el hub mantiene una rejilla de decodificadores por pareja (slot, url) en vez
  de un único reproductor por slot: con el mismo fondo en todas las pantallas
  hay UNA URL por slot y por tanto UN decodificador por slot (1 fd al .mp4);
  con dos vídeos distintos hay dos URLs y dos decodificadores, uno por URL.
  El registro es el de siempre — cada WallpaperLayer registra su interés
  `{url, isFront}` por slot con `registerSlot(screenId, slot, url, isFront)` —
  y la fuente efectiva por slot sigue resolviéndose con
  `WallpaperLogic.sharedResolveSource` (manda el frontal). Sobre esa base, la
  rejilla `playerSlots` = `sharedDistinctUrls(slotOwners)` crea un
  reproductor por URL distinta activa; el relay de cada pantalla se enlaza al
  sink de SU url (`sinkForSlotUrl(slot, url)`), no a un sink fijo por slot.

  Demanda agregada por (slot, url): cada pantalla marca
  `setDemand(screenId, slot, wanted)` según `shouldPlayVideo`. El hub
  reproduce el decodificador de una URL sólo cuando alguna pantalla que tiene
  registrada exactamente esa URL la demanda (`sharedAnyDemandForUrl`). La
  pausa por pantalla completa de una salida congela su relay
  (`relay.paused`), no el decodificador de su URL, mientras otra pantalla
  siga reproduciendo ese vídeo; GameMode (sin demanda de ninguna pantalla) sí
  pausa todos los reproductores.

  Decisión de contrato: el antiguo `sinkFor(slot)` / `playerFor(slot)` /
  `sourceFor(slot)` (un reproductor por slot) se mantiene como atajo
  compatible que devuelve el reproductor de la fuente EFECTIVA del slot
  (`sharedResolveSource`). Con una sola URL por slot es exactamente el
  comportamiento histórico. Con dos URLs, las capas deben pedir
  `sinkForSlotUrl` / `playerForSlotUrl` con la URL de su capa: cada pantalla
  pinta los fotogramas de su propio decodificador. Si el hub no pudiera crear
  un reproductor para una URL (sin capacidad), la capa cae a su MediaPlayer
  local (fallback completo, nunca pantalla negra): `sharedPlayerReady` es
  false y el renderer local se usa si `sharedActive` es false.

  El hub vive en ShellRoot, así que sobrevive a la desconexión de una
  pantalla: el host no muere con la primera pantalla. `hostEpoch` sube al
  crearse el hub; las capas consumidoras se suscriben a los sinks de ese
  epoch. Si el hub desaparece (recarga de la shell), las capas vuelven a su
  decodificador local sin romper (`sharedVideo` pasa a null).

  Los relays consumidores viven en WallpaperLayer (uno por destino y slot,
  en WallpaperSharedRelay.qml): cada relay necesita el QVideoSink del
  VideoOutput destino de esa pantalla, que sólo conoce la capa dueña.
*/
Item {
    id: root

    visible: false

    // screenId -> slot -> {url, isFront}; slot -> {screenId: true}.
    property var slotOwners: ({ 0: ({}), 1: ({}) })
    property var slotDemand: ({ 0: ({}), 1: ({}) })
    property bool hostActive: false
    property int hostEpoch: 0
    // Reproductores vivos por (slot|url): {key: {slot, url, player, sinkOut}}.
    // Se reconstruye desde sharedDistinctUrls sin tocar los que ya existen.
    property var playerSlots: ({})

    signal hostChanged
    signal demandChanged
    // Cambia la rejilla completa (nace o muere un (slot,url)): las capas
    // re-enlazan sus relays al sink de su URL.
    signal slotsChanged

    readonly property bool anyDemandA: Object.keys(root.slotDemand[0]).length > 0
    readonly property bool anyDemandB: Object.keys(root.slotDemand[1]).length > 0
    readonly property string sourceA: WallpaperLogic.sharedResolveSource(
        Object.keys(root.slotOwners[0]).map(function (k) { return root.slotOwners[0][k]; }))
    readonly property string sourceB: WallpaperLogic.sharedResolveSource(
        Object.keys(root.slotOwners[1]).map(function (k) { return root.slotOwners[1][k]; }))
    // Pares (slot, url) distintos en vivo: 1 entrada por URL por slot.
    readonly property var distinctUrls: WallpaperLogic.sharedDistinctUrls(root.slotOwners)
    // Nº de decodificadores vivos (contrato de tests y de depuración).
    readonly property int playerCount: Object.keys(root.playerSlots).length
    // Hay más de una URL activa: cada pantalla necesita su propio sink.
    readonly property bool multiUrl: root.distinctUrls.length > 1

    // ── Componente de un decodificador compartido ───────────────────────
    // `hub` es el hub dueño: dentro de un componente inline `root` es este
    // propio nodo, no el Item raíz, así que la referencia se pasa al crear.
    component SharedPlayer: Item {
        required property var hub
        required property string slotUrl
        required property int slotIndex
        property string sourceUrl: ""
        readonly property var player: sharedPlayer
        readonly property var sink: sinkOut.videoSink

        VideoOutput {
            id: sinkOut
            visible: false
            width: 1
            height: 1
        }

        MediaPlayer {
            id: sharedPlayer
            videoOutput: sinkOut
            audioOutput: null
            autoPlay: false
            loops: MediaPlayer.Infinite
            onMediaStatusChanged: hub.applyPlayback()
            onPlaybackStateChanged: hub.applyPlayback()
            onHasVideoChanged: hub.applyPlayback()
            onSourceChanged: hub.applyPlayback()
        }

        onSourceUrlChanged: {
            sharedPlayer.source = sourceUrl !== ""
                ? WallpaperLogic.fileUrl(sourceUrl) : "";
            hub.applyPlayback();
        }
    }

    // ── Rejilla dinámica de reproductores ───────────────────────────────
    property var slotNodes: ({})

    function syncPlayerSlots() {
        const wanted = root.distinctUrls;
        const wantedKeys = ({});
        for (let i = 0; i < wanted.length; ++i) {
            wantedKeys[WallpaperLogic.sharedPlayerKey(wanted[i].slot, wanted[i].url)] = wanted[i];
        }
        // Muere: slot sin ningún registro (o URL ya sin interés).
        const existingKeys = Object.keys(root.slotNodes);
        for (let k = 0; k < existingKeys.length; ++k) {
            const key = existingKeys[k];
            if (!Object.prototype.hasOwnProperty.call(wantedKeys, key)) {
                const node = root.slotNodes[key];
                if (node && node.player) {
                    node.player.pause();
                    node.player.stop();
                }
                if (node)
                    node.destroy();
                const nodes = Object.assign({}, root.slotNodes);
                delete nodes[key];
                root.slotNodes = nodes;
                const slots = Object.assign({}, root.playerSlots);
                delete slots[key];
                root.playerSlots = slots;
            }
        }
        // Nace: URL nueva en el slot.
        for (let i = 0; i < wanted.length; ++i) {
            const entry = wanted[i];
            const key = WallpaperLogic.sharedPlayerKey(entry.slot, entry.url);
            if (Object.prototype.hasOwnProperty.call(root.slotNodes, key))
                continue;
            const node = playerComponent.createObject(root, {
                hub: root,
                slotUrl: entry.url,
                slotIndex: entry.slot
            });
            if (!node)
                continue;
            node.sourceUrl = entry.url;
            const nodes = Object.assign({}, root.slotNodes);
            nodes[key] = node;
            root.slotNodes = nodes;
            const slots = Object.assign({}, root.playerSlots);
            slots[key] = {
                slot: entry.slot,
                url: entry.url,
                player: node.player,
                sinkOut: node
            };
            root.playerSlots = slots;
        }
        root.slotsChanged();
        root.applyPlayback();
    }

    Component {
        id: playerComponent
        SharedPlayer {}
    }

    function slotEntryFor(slot, url) {
        const key = WallpaperLogic.sharedPlayerKey(slot, url);
        if (key === "")
            return null;
        return root.playerSlots[key] || null;
    }

    // Sink de la URL concreta de un slot (nil si aún no hay reproductor).
    function sinkForSlotUrl(slot, url) {
        const entry = root.slotEntryFor(slot, url);
        return entry ? entry.sinkOut.sink : null;
    }

    function playerForSlotUrl(slot, url) {
        const entry = root.slotEntryFor(slot, url);
        return entry ? entry.player : null;
    }

    // Atajos compatibles por slot: la URL efectiva (frontal manda).
    function sinkFor(slot) {
        const url = root.sourceFor(slot);
        return url !== "" ? root.sinkForSlotUrl(slot, url) : null;
    }

    function playerFor(slot) {
        const url = root.sourceFor(slot);
        return url !== "" ? root.playerForSlotUrl(slot, url) : null;
    }

    function sourceFor(slot) {
        return slot === 0 ? root.sourceA : root.sourceB;
    }

    function anyDemandFor(slot) {
        return slot === 0 ? root.anyDemandA : root.anyDemandB;
    }

    function registerSlot(screenId, slot, url, isFront) {
        if (!screenId || (slot !== 0 && slot !== 1))
            return;
        const byScreen = Object.assign({}, root.slotOwners[slot]);
        byScreen[screenId] = {
            url: url ? String(url) : "",
            isFront: isFront === true
        };
        const all = Object.assign({}, root.slotOwners);
        all[slot] = byScreen;
        root.slotOwners = all;
    }

    function unregisterSlot(screenId, slot) {
        if (!screenId || (slot !== 0 && slot !== 1))
            return;
        const byScreen = Object.assign({}, root.slotOwners[slot]);
        const had = Object.prototype.hasOwnProperty.call(byScreen, screenId);
        delete byScreen[screenId];
        const all = Object.assign({}, root.slotOwners);
        all[slot] = byScreen;
        root.slotOwners = all;
        root.setDemand(screenId, slot, false);
        if (had)
            root.applyPlayback();
    }

    function setDemand(screenId, slot, wanted) {
        if (!screenId || (slot !== 0 && slot !== 1))
            return;
        const wantedBoolean = wanted === true;
        const current = root.slotDemand[slot][screenId] === true;
        if (current === wantedBoolean)
            return;
        const byScreen = Object.assign({}, root.slotDemand[slot]);
        if (wantedBoolean)
            byScreen[screenId] = true;
        else
            delete byScreen[screenId];
        const all = Object.assign({}, root.slotDemand);
        all[slot] = byScreen;
        root.slotDemand = all;
        root.demandChanged();
        root.applyPlayback();
    }

    function canPlay(player) {
        return !!player
            && player.source !== ""
            && player.error === MediaPlayer.NoError
            && player.mediaStatus !== MediaPlayer.NoMedia
            && player.mediaStatus !== MediaPlayer.LoadingMedia
            && player.mediaStatus !== MediaPlayer.InvalidMedia;
    }

    function applySlotUrlPlayback(slot, url) {
        const entry = root.slotEntryFor(slot, url);
        if (!entry || !entry.player)
            return;
        const player = entry.player;
        const want = WallpaperLogic.sharedShouldPlayPlayer({
            anyDemand: root.hostActive
                && WallpaperLogic.sharedAnyDemandForUrl(
                    root.slotOwners[slot], root.slotDemand[slot], url),
            hasSource: url !== "",
            canPlay: root.canPlay(player)
        });
        if (want) {
            if (player.playbackState !== MediaPlayer.PlayingState)
                player.play();
        } else if (player.playbackState === MediaPlayer.PlayingState) {
            player.pause();
        }
    }

    function applySlotPlayback(slot) {
        const urls = root.distinctUrls;
        for (let i = 0; i < urls.length; ++i) {
            if (urls[i].slot === slot)
                root.applySlotUrlPlayback(slot, urls[i].url);
        }
    }

    function applyPlayback() {
        root.applySlotPlayback(0);
        root.applySlotPlayback(1);
    }

    function becomeHost() {
        if (root.hostActive)
            return;
        root.hostEpoch += 1;
        root.hostActive = true;
        root.hostChanged();
        root.syncPlayerSlots();
        root.applyPlayback();
    }

    function resignHost() {
        if (!root.hostActive)
            return;
        root.hostActive = false;
        const keys = Object.keys(root.slotNodes);
        for (let i = 0; i < keys.length; ++i) {
            const node = root.slotNodes[keys[i]];
            if (node && node.player) {
                node.player.pause();
                node.player.stop();
            }
        }
        root.hostChanged();
    }

    onSlotsChanged: root.applyPlayback()
    onDistinctUrlsChanged: root.syncPlayerSlots()
    onAnyDemandAChanged: root.applyPlayback()
    onAnyDemandBChanged: root.applyPlayback()

    Component.onCompleted: root.becomeHost()
    Component.onDestruction: root.resignHost()
}
