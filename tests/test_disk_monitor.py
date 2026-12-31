"""Monitor de discos y tasas de red: script de discos y cableado QML."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
from pathlib import Path

import pytest

from tests.support.backend_helpers import build_backend

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
MONITOR = REPOSITORY_ROOT / "modules" / "bar" / "ResourceMonitor.qml"
RING = REPOSITORY_ROOT / "modules" / "bar" / "ResourceRing.qml"
SERVICE = REPOSITORY_ROOT / "modules" / "bar" / "ResourceMonitorService.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "SystemMonitorPanel.qml"


def test_the_disk_helper_lists_real_mounts_deduplicated(tmp_path: Path) -> None:
    from tests.support.tmpbase import kabuto_tmp_base, legacy_go_candidate

    if shutil.which("go") is None and not (
        (kabuto_tmp_base() / "go" / "bin" / "go").is_file()
        or legacy_go_candidate().is_file()
    ):
        pytest.skip("Go no disponible para compilar el backend")
    binary = build_backend("kabuto-wm", tmp_path / "built")
    rootdir = tmp_path / "mnt-root"
    mediadir = tmp_path / "mnt-media"
    longdir = tmp_path / "mnt-root-subvolumen-largo"
    for d in (rootdir, mediadir, longdir):
        d.mkdir(parents=True)
    procroot = tmp_path / "proc"
    procroot.mkdir()
    (procroot / "mounts").write_text(
        f"/dev/nvme0n1p1 {rootdir} btrfs rw 0 0\n"
        f"/dev/nvme0n1p1 {longdir} btrfs rw 0 0\n"
        "/dev/nvme0n1p2 /boot/efi vfat rw 0 0\n"
        "/dev/nvme0n1p3 /esp vfat rw 0 0\n"
        "/dev/nvme0n1p4 /run/host/fonts btrfs rw 0 0\n"
        f"/dev/sda1 {mediadir} ext4 rw 0 0\n"
        "/dev/loop0 /snap/foo squashfs rw 0 0\n"
        "tmpfs /run tmpfs rw 0 0\n",
        encoding="utf-8",
    )
    tools = tmp_path / "bin"
    tools.mkdir()
    lsblk = tools / "lsblk"
    lsblk.write_text(
        "#!/bin/sh\n"
        "cat <<'EOF'\n"
        'PATH="/dev/nvme0n1p1" LABEL="STEAMOS"\n'
        'PATH="/dev/nvme0n1p2" LABEL="EFI"\n'
        'PATH="/dev/sda1" LABEL="Media Disco"\n'
        "EOF\n",
        encoding="utf-8",
    )
    lsblk.chmod(0o755)
    environ = os.environ | {"PATH": f"{tools}:/usr/bin:/bin"}
    result = subprocess.run(
        [str(binary), "disks", "--proc-root", str(procroot)],
        capture_output=True,
        text=True,
        timeout=10,
        check=False,
        env=environ,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    # Orden por etiqueta en minúsculas: "media" < "mnt-root…" (btrfs dedup
    # conserva el punto más corto: mnt-root, no su subvolumen largo).
    assert [disk["mount"] for disk in data["disks"]] == [str(mediadir), str(rootdir)]
    by_mount = {disk["mount"]: disk for disk in data["disks"]}
    assert by_mount[str(rootdir)]["fstype"] == "btrfs"
    assert by_mount[str(mediadir)]["label"] == "Media Disco"
    assert by_mount[str(mediadir)]["fstype"] == "ext4"
    assert data["totalSize"] == sum(d["size"] for d in data["disks"])
    assert data["totalUsed"] == sum(d["used"] for d in data["disks"])
    assert data["totalAvail"] == sum(d["avail"] for d in data["disks"])
    denom = data["totalUsed"] + data["totalAvail"]
    if denom > 0:
        assert data["overallPercent"] == (data["totalUsed"] * 100 + denom // 2) // denom
    for disk in data["disks"]:
        assert disk["size"] > 0
        assert 0 <= disk["percent"] <= 100


def test_the_service_parses_rates_and_samples_disks() -> None:
    service = SERVICE.read_text(encoding="utf-8")

    assert "property real networkRxBytes: 0" in service
    assert "property real networkTxBytes: 0" in service
    assert "property int diskUsage: 0" in service
    assert "property var disks: []" in service
    assert "function formatRate(bytesPerSec)" in service
    assert "function formatBytes(bytes)" in service
    assert "function disksSummaryTip()" in service
    assert "data.rxRate" in service
    assert "data.txRate" in service
    assert '"kabuto-wm", "disks"' in service
    assert '"kabuto-wm", "watch-resources"' in service
    assert "readonly property int disksRefreshInterval: 15000" in service
    assert "interval: root.disksRefreshInterval" in service
    assert "function refreshDisksIfStale()" in service
    assert "root.disks = Array.isArray(data.disks) ? data.disks : [];" in service


def test_the_bar_has_network_tips_and_a_disks_ring() -> None:
    monitor = MONITOR.read_text(encoding="utf-8")
    ring = RING.read_text(encoding="utf-8")

    assert "columns: root.vertical ? 1 : 7" in monitor
    assert "root.resources.networkRxBytes" in monitor
    assert "root.resources.networkTxBytes" in monitor
    assert 'label: "Discos"' in monitor
    assert 'visible: !root.isHidden("disks")' in monitor
    assert "root.resources.disksSummaryTip()" in monitor

    assert "property string customTipText: \"\"" in ring
    assert "root.customTipText !== \"\"" in ring
    assert "tooltipHeight" in ring
    assert "lineHeight: 1.25" in ring
    assert 'horizontalAlignment: root.tipText.indexOf("\\n") >= 0' in ring

    # El globo multilínea se mide con el mismo lineHeight que dibuja el texto
    # (TextMetrics no aplica lineHeight) y se limita al ancho de la pantalla.
    assert "id: tooltipIntrinsic" in ring
    assert "id: tooltipMeasure" in ring
    assert "Math.ceil(tooltipMeasure.implicitHeight) + 18" in ring
    assert "root.tooltipContentWidth" in ring
    assert "tooltipMaxWidth" in ring
    assert "Text.WrapAtWordBoundaryOrAnywhere" in ring
    assert "cardWidth: root.tooltipWidth" in ring
    assert "cardHeight: root.tooltipHeight" in ring


def test_the_disk_tip_is_a_bounded_summary() -> None:
    service = SERVICE.read_text(encoding="utf-8")
    tip = service[
        service.index("function disksSummaryTip()"):service.index(
            '// "AMD Ryzen 5 5600G', service.index("function disksSummaryTip()"))
    ]

    assert "const maxTipDisks = 6;" in tip
    assert 'lines.push("… y " + (list.length - shown) + " más")' in tip
    assert 'replace(/\\s+/g, " ")' in tip
    assert "Number(d.percent) || 0" in tip


def test_the_system_panel_shows_rates_disks_and_their_switches() -> None:
    panel = PANEL.read_text(encoding="utf-8")

    assert '{ key: "disks", label: "Discos" }' in panel
    assert 'label: "Discos"' in panel
    assert "readonly property bool isNetwork: root.selectedIndex === 4" in panel
    assert "readonly property bool isDisks: root.selectedIndex === 6" in panel
    assert "readonly property var rxSeries: root.allSeries[7] || []" in panel
    assert "readonly property var txSeries: root.allSeries[8] || []" in panel
    assert "readonly property real networkAxisMax" in panel
    assert "id: disksCol" in panel
    assert 'text: "Bajada"' in panel
    assert 'text: "Subida"' in panel
    assert "root.formatRate(root.networkRxBytes)" in panel
    assert "root.formatBytes(root.diskTotalUsed)" in panel
