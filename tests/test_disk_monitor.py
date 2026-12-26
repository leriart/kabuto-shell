"""Monitor de discos y tasas de red: script de discos y cableado QML."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
DISKS = REPOSITORY_ROOT / "modules" / "bar" / "disks-info.sh"
MONITOR = REPOSITORY_ROOT / "modules" / "bar" / "ResourceMonitor.qml"
RING = REPOSITORY_ROOT / "modules" / "bar" / "ResourceRing.qml"
SERVICE = REPOSITORY_ROOT / "modules" / "bar" / "ResourceMonitorService.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "SystemMonitorPanel.qml"


def test_the_disk_helper_exists_and_is_executable() -> None:
    assert DISKS.is_file()
    assert DISKS.stat().st_mode & 0o111


def test_the_disk_helper_lists_real_mounts_deduplicated(tmp_path: Path) -> None:
    bash = shutil.which("bash")
    if bash is None:
        pytest.skip("bash no disponible")
    tools = tmp_path / "bin"
    tools.mkdir()
    df = tools / "df"
    df.write_text(
        "#!/bin/sh\n"
        "cat <<'EOF'\n"
        "Filesystem Type 1B-blocks Used Available Use% Mounted on\n"
        "/dev/nvme0n1p1 btrfs 1000000 400000 600000 40% /\n"
        "/dev/nvme0n1p1 btrfs 1000000 400000 600000 40% /home\n"
        "/dev/nvme0n1p1 btrfs 1000000 400000 600000 40% /var\n"
        "/dev/nvme0n1p2 vfat 500000 100000 400000 20% /boot/efi\n"
        "/dev/nvme0n1p3 vfat 100000 10000 90000 10% /esp\n"
        "/dev/nvme0n1p4 btrfs 100000 10000 90000 10% /run/host/fonts\n"
        "/dev/sda1 ext4 2000000 1500000 500000 75% /mnt/media\n"
        "/dev/loop0 squashfs 100 50 50 50% /snap/foo\n"
        "tmpfs tmpfs 1000 0 1000 0% /run\n"
        "EOF\n",
        encoding="utf-8",
    )
    df.chmod(0o755)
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
        [bash, str(DISKS)],
        capture_output=True,
        text=True,
        timeout=10,
        check=False,
        env=environ,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["overallPercent"] == 63
    assert data["totalSize"] == 3000000
    assert data["totalUsed"] == 1900000
    assert data["totalAvail"] == 1100000
    assert [disk["mount"] for disk in data["disks"]] == ["/", "/mnt/media"]
    assert data["disks"][0]["label"] == "STEAMOS (/)"
    assert data["disks"][0]["percent"] == 40
    assert data["disks"][1]["label"] == "Media Disco"
    assert data["disks"][1]["fstype"] == "ext4"


def test_the_service_parses_rates_and_samples_disks() -> None:
    service = SERVICE.read_text(encoding="utf-8")

    assert "property real networkRxBytes: 0" in service
    assert "property real networkTxBytes: 0" in service
    assert "property int diskUsage: 0" in service
    assert "property var disks: []" in service
    assert "function formatRate(bytesPerSec)" in service
    assert "function formatBytes(bytes)" in service
    assert "function disksSummaryTip()" in service
    assert "fields[7]" in service
    assert "fields[8]" in service
    assert "modules/bar/disks-info.sh" in service
    assert "interval: 15000" in service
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
