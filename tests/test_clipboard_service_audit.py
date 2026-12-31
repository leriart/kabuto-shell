"""Cola serializada y backoff del watcher en ClipboardHistoryService."""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SERVICE = (
    REPOSITORY_ROOT / "modules" / "appmenu" / "ClipboardHistoryService.qml"
)


def _source() -> str:
    return SERVICE.read_text(encoding="utf-8")


def test_history_mutations_share_a_single_serialized_queue() -> None:
    service = _source()

    for old in ("clearProcess", "removeProcess", "pinProcess", "unpinProcess"):
        assert f"id: {old}" not in service
    assert "id: mutationProcess" in service
    assert "property var mutationQueue: []" in service
    assert "function enqueueMutation(command)" in service
    assert "function runNextMutation()" in service
    assert "if (mutationProcess.running || root.mutationQueue.length === 0)" in service
    assert "mutationProcess.command = next;" in service
    assert "mutationProcess.running = true;" in service
    assert "root.mutationQueue = root.mutationQueue.slice(1);" in service

    clear = service.split("function clear(keepPinned)", 1)[1].split(
        "function removeAt(index)", 1
    )[0]
    remove = service.split("function removeAt(index)", 1)[1].split(
        "function pinAt(index)", 1
    )[0]
    pin = service.split("function pinAt(index)", 1)[1].split(
        "function unpinAt(index)", 1
    )[0]
    unpin = service.split("function unpinAt(index)", 1)[1]
    each = (clear, remove, pin, unpin)

    assert all("root.enqueueMutation(" in block for block in each)
    assert '["kabuto-clipboard", "clear", "--keep-pinned"]' in clear
    assert '"kabuto-clipboard", "remove", "--index", String(value)' in remove
    assert '"kabuto-clipboard", "pin", "--index", String(value)' in pin
    assert '"kabuto-clipboard", "unpin", "--index", String(value)' in unpin

    exited = service.split("id: mutationProcess", 1)[1].split(
        "function enqueueMutation", 1
    )[0]
    assert "file.reload();" in exited
    assert "root.runNextMutation();" in exited


def test_watcher_backoff_resets_to_1200_after_long_lived_process() -> None:
    service = _source()
    watcher = service.split("id: watcher", 1)[1].split(
        "id: restartTimer", 1
    )[0]

    assert "const lived = Date.now() - root.watcherStartedAt;" in watcher
    assert "if (lived > 30000)" in watcher
    assert "root.watcherRetryDelay = 1200;" in watcher
    assert "restartTimer.interval = root.watcherRetryDelay;" in watcher
    assert "Math.min(root.watcherRetryDelay * 2, 30000)" in watcher
    assert "2400" not in watcher
    assert "watcherRetryDelay: 1200" in service
