"""Demanda real del sampler compartido (watch-resources + discos).

El servicio duerme sin consumidores visibles y se despierta al adquirir el
primero; GameMode manda sobre la demanda. Los consumidores cableados son
los anillos de barra (horizontal y vertical), el panel del sistema y los
anillos activos del héroe de Configs rápidas. El globo de ResourceRing es
sólo un lector: no adquiere ni añade timers por sí solo.
"""

from __future__ import annotations

import re
import shutil
import subprocess
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SERVICE = REPOSITORY_ROOT / "modules" / "bar" / "ResourceMonitorService.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "SystemMonitorPanel.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
QUICK = REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml"
RING = REPOSITORY_ROOT / "modules" / "bar" / "ResourceRing.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _extract_function(source: str, name: str) -> str:
    marker = f"function {name}("
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    in_string: str | None = None
    escaped = False
    for index in range(opening, len(source)):
        char = source[index]
        if in_string is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == in_string:
                in_string = None
            continue
        if char in {'"', "'"}:
            in_string = char
            continue
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start : index + 1]
    raise AssertionError(f"función sin cerrar: {name}")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        import pytest

        pytest.skip("node no disponible")
    return node


def _gateway_block(source: str, gateway: str) -> str:
    """Bloque desde la puerta `want` hasta el cierre del else-if."""
    start = source.index(gateway)
    end = source.index("Component.onDestruction", start)
    return source[start:end]


# ── Lógica pura del refcount (node) ───────────────────────────────────────


def test_refcount_acquire_release_and_sleep_semantics_with_node() -> None:
    """acquire/release: 2 clientes → 1 sigue muestreando; 0 → para todo."""
    source = contents(SERVICE)
    acquire = _extract_function(source, "acquire")
    release = _extract_function(source, "release")
    start = _extract_function(source, "startSampling")
    stop = _extract_function(source, "stopSampling")
    refresh = _extract_function(source, "refreshDisksIfStale")

    script = f"""
const calls = {{ start: 0, stop: 0, refresh: 0 }};
function fakeProc() {{ return {{ running: false }}; }}
const sampler = fakeProc();
const samplerRestart = {{ stopped: false, stop() {{ this.stopped = true; }} }};
const disksProbe = fakeProc();
const disksTimer = {{ running: false, restarted: false,
    restart() {{ this.restarted = true; this.running = true; }},
    stop() {{ this.running = false; }} }};
const GameMode = {{ active: false }};
const root = {{
    clients: 0, samplingActive: false, demandActive: false,
    disksLastReadAt: 0, disksRefreshInterval: 15000,
    samplerStartedAt: 0,
    acquire: null, release: null, startSampling: null, stopSampling: null,
    refreshDisksIfStale: null,
}};
root.startSampling = {start.replace("function startSampling", "function startSampling", 1)};
root.stopSampling = {stop.replace("function stopSampling", "function stopSampling", 1)};
root.acquire = {acquire.replace("function acquire", "function acquire", 1)};
root.release = {release.replace("function release", "function release", 1)};
root.refreshDisksIfStale = {refresh.replace("function refreshDisksIfStale", "function refreshDisksIfStale", 1)};
// samplingActive/demandActive son derivados: se recalculan como en QML.
function syncDerived() {{
    root.demandActive = root.clients > 0;
    root.samplingActive = root.demandActive && !GameMode.active;
}}
const origStart = root.startSampling;
root.startSampling = function() {{ calls.start++; syncDerived(); origStart(); }};
const origStop = root.stopSampling;
root.stopSampling = function() {{ calls.stop++; origStop(); }};
syncDerived();
root.acquire();
const afterFirst = {{ clients: root.clients, sampling: root.samplingActive,
    sampler: sampler.running, disks: disksProbe.running }};
root.acquire();
const afterSecond = {{ clients: root.clients, startCalls: calls.start }};
root.release();
const afterReleaseOne = {{ clients: root.clients, sampler: sampler.running,
    stopped: calls.stop }};
root.release();
const afterReleaseAll = {{ clients: root.clients, sampler: sampler.running,
    disksTimer: disksTimer.running, restartStopped: samplerRestart.stopped }};
root.release();
const afterExtra = {{ clients: root.clients, stopCalls: calls.stop }};
// GameMode manda: adquirir con el juego activo no arranca nada.
GameMode.active = true;
root.acquire();
syncDerived();
const inGame = {{ clients: root.clients, sampling: root.samplingActive,
    sampler: sampler.running }};
process.stdout.write(JSON.stringify({{ afterFirst, afterSecond,
    afterReleaseOne, afterReleaseAll, afterExtra, inGame }}));
"""
    result = subprocess.run(
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    import json

    payload = json.loads(result.stdout)
    assert payload["afterFirst"]["clients"] == 1
    assert payload["afterFirst"]["sampling"] is True
    assert payload["afterFirst"]["sampler"] is True
    assert payload["afterSecond"]["clients"] == 2
    assert payload["afterSecond"]["startCalls"] == 1
    # Queda un cliente: el sampler sigue y nada se paró.
    assert payload["afterReleaseOne"]["clients"] == 1
    assert payload["afterReleaseOne"]["sampler"] is True
    assert payload["afterReleaseOne"]["stopped"] == 0
    # Último fuera: procesos parados, backoff cancelado, Timer parado.
    assert payload["afterReleaseAll"]["clients"] == 0
    assert payload["afterReleaseAll"]["sampler"] is False
    assert payload["afterReleaseAll"]["disksTimer"] is False
    assert payload["afterReleaseAll"]["restartStopped"] is True
    # Liberar de más no baja de cero ni repite la parada.
    assert payload["afterExtra"]["clients"] == 0
    assert payload["afterExtra"]["stopCalls"] == 1
    # GameMode: hay cliente pero samplingActive es false y no arranca.
    assert payload["inGame"]["clients"] == 1
    assert payload["inGame"]["sampling"] is False
    assert payload["inGame"]["sampler"] is False


def test_disks_refresh_is_stale_bounded_with_node() -> None:
    """refreshDisksIfStale: sin lectura o >15 s lanza; fresca no relanza."""
    source = contents(SERVICE)
    refresh = _extract_function(source, "refreshDisksIfStale")

    script = f"""
const disksProbe = {{ running: false }};
const disksTimer = {{ restarted: false,
    restart() {{ this.restarted = true; }} }};
const root = {{
    samplingActive: true, disksLastReadAt: 0, disksRefreshInterval: 15000,
    refreshDisksIfStale: null,
}};
root.refreshDisksIfStale = {refresh.replace("function refreshDisksIfStale", "function refreshDisksIfStale", 1)};
const now = Date.now();
const out = {{}};
root.refreshDisksIfStale();
out.neverRead = disksProbe.running;
disksProbe.running = false;
root.disksLastReadAt = now - 1000;
root.refreshDisksIfStale();
out.fresh = disksProbe.running;
root.disksLastReadAt = now - 20000;
root.refreshDisksIfStale();
out.stale = disksProbe.running;
root.samplingActive = false;
disksProbe.running = false;
root.disksLastReadAt = 0;
root.refreshDisksIfStale();
out.inactive = disksProbe.running;
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    import json

    payload = json.loads(result.stdout)
    assert payload["neverRead"] is True
    assert payload["fresh"] is False
    assert payload["stale"] is True
    assert payload["inactive"] is False


# ── Contratos de wiring ───────────────────────────────────────────────────


def test_service_gates_sampler_and_disks_on_demand_and_game_mode() -> None:
    """Sampler/discos arrancan dormidos y sólo con demanda sin Gaming."""
    source = contents(SERVICE)

    assert "property int clients: 0" in source
    assert "readonly property bool demandActive: root.clients > 0" in source
    assert "readonly property bool samplingActive:" in source
    assert "root.demandActive && !GameMode.active" in source

    sampler = source[source.index("id: sampler\n"):]
    sampler = sampler[: sampler.index("id: disksProbe")]
    assert "running: false" in sampler
    assert "if (!root.samplingActive)" in sampler
    assert "samplerRestart.restart()" in sampler

    disks = source[source.index("id: disksProbe"):]
    assert "running: false" in disks
    assert "root.samplingActive" in disks
    assert "root.disksLastReadAt = Date.now();" in disks

    # GameMode manda sobre la demanda en ambos sentidos.
    assert "Connections {" in source
    assert "function onActiveChanged()" in source
    assert "root.stopSampling()" in source
    assert "root.startSampling()" in source
    # Historial acotado intacto.
    assert "readonly property int historySize: 120" in source
    assert "function pushSample(sample)" in source


def test_bar_acquires_only_for_rendered_rings() -> None:
    """Barra horizontal: demanda por slot visible; vertical: por ringsShown."""
    source = contents(BAR)

    assert "property bool holdingResources: false" in source
    # Refcount simétrico: se recuerda qué servicio hizo acquire() para
    # liberar ESE al reasignar/destruir (no el nuevo).
    assert "property var heldResources: null" in source
    assert "bar.heldResources = bar.resources;" in source
    assert 'typeof bar.resources.acquire === "function"' in source
    assert 'typeof held.release === "function"' in source
    assert "function syncResourceDemand()" in source
    assert "bar.resources.acquire()" in source
    assert "held.release()" in source
    assert "onResourcesWantedChanged: bar.syncResourceDemand()" in source
    assert "onRenderActiveChanged: bar.syncResourceDemand()" in source
    assert "onShownChanged: bar.syncResourceDemand()" in source
    assert "Component.onDestruction:" in source

    # Horizontal: slot cargado, visible, con opacidad. La demanda se
    # refresca desde los Loaders (pueden seguir nulos al arrancar) vía
    # refreshHorizontalResourcesDemand().
    assert "readonly property bool resourcesDemand:" in source
    assert "function refreshHorizontalResourcesDemand()" in source
    assert "function refreshVerticalResourcesDemand()" in source
    assert 'slot.moduleId === "resources"' in source
    assert "slot.loaded.visible !== false" in source
    assert "slot.opacity > 0" in source
    assert "item.resourcesDemand === true" in source
    assert "bar.horizontalContent.item.resourcesDemand" not in source
    assert "bar.shown" in source

    # Vertical: column ringsShown (bandeja plegada + módulo visible).
    assert "readonly property bool ringsShown:" in source
    assert "onRingsShownChanged: bar.syncResourceDemand()" in source
    assert "onItemChanged: bar.syncResourceDemand()" in source
    assert "onLoaded: bar.syncResourceDemand()" in source
    assert 'BarLayout.isVisible("resources")' in source
    assert "verticalContent.item.ringsShownV" not in source
    assert "item.ringsShownV === true" in source
    assert "property alias resourcesV: resourceMonitorV" in source

    # Una sola adquisición por barra (horizontal XOR vertical).
    assert source.count("bar.resources.acquire()") == 1
    assert source.count("held.release()") == 2  # sync + destrucción
    assert source.count("bar.heldResources.release()") == 1  # reasignación
    assert source.count("bar.resources.release()") == 0


def test_system_panel_acquires_while_shown_with_ancestors() -> None:
    """El panel adquiere al montarse visible y libera al ocultarse/irse."""
    source = contents(PANEL)

    assert "property bool holdingDemand: false" in source
    # Refcount simétrico: se recuerda qué servicio hizo acquire() para
    # liberar ESE al reasignar/destruir (no el nuevo).
    assert "property var heldResources: null" in source
    assert "root.heldResources = root.resources;" in source
    assert "function syncDemand()" in source
    assert "root.resources.acquire()" in source
    assert "held.release()" in source
    assert "onVisibleChanged: root.syncDemand()" in source
    assert "onOpacityChanged: root.syncDemand()" in source
    assert "onResourcesChanged: root.syncDemand()" in source
    assert "Component.onCompleted: root.syncDemand()" in source
    assert "Component.onDestruction:" in source
    # No basta el `visible` local del panel: se recorren los ancestros.
    assert "function _ancestorsShown()" in source
    assert "node.visible === false" in source
    assert "root.opacity > 0" in source
    # Guardas defensivas del servicio opcional.
    assert 'typeof root.resources.acquire === "function"' in source
    assert source.count("root.resources.acquire()") == 1
    assert source.count("held.release()") == 2  # sync + destrucción
    assert source.count("root.heldResources.release()") == 1  # reasignación
    assert source.count("root.resources.release()") == 0


def test_quick_settings_acquires_only_when_the_hero_rings_are_active() -> None:
    """Configs rápidas no consume con calendario/Música; Sistema se autorregula."""
    source = contents(QUICK)

    assert "property bool holdingResourceDemand: false" in source
    assert "function syncResourceDemand()" in source
    assert "root.active && root.heroCardShowsRings" in source
    assert source.count("ResourceMonitorService.acquire()") == 1
    assert source.count("ResourceMonitorService.release()") == 2
    assert "onHeroCardShowsRingsChanged: root.syncResourceDemand()" in source
    assert "onActiveChanged: {" in source
    assert "root.syncResourceDemand();" in source
    assert "Component.onDestruction:" in source
    # No hay una adquisición global por categoría que contara dos veces el
    # panel Sistema o despertara Configs rápidas sin anillos visibles.
    shell = contents(SHELL)
    assert "holdingSecondMenuResources" not in shell
    assert "resourceService.acquire()" not in shell


def test_ring_tooltip_is_a_bounded_reader_not_a_consumer() -> None:
    """ResourceRing no adquiere demanda ni añade un timer de refresco."""
    source = contents(RING)

    assert "acquire" not in source
    assert "release" not in source
    assert "id: tipRefresh" not in source
    assert "tooltipRevision" not in source


def test_dock_stays_out_of_resource_demand() -> None:
    """El dock no consume métricas: no debe adquirir demanda del sampler."""
    for relative in (
        "modules/dock/Dock.qml",
        "modules/dock/IntegratedDock.qml",
    ):
        source = contents(REPOSITORY_ROOT / relative)
        assert "resourceService" not in source, relative
        assert "acquire" not in source, relative
