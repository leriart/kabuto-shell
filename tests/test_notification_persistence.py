"""Persistencia del historial de notificaciones y del estado rápido.

El historial y "No molestar"/"Mantener despierto" viven en JSON bajo
``$XDG_CONFIG_HOME/caparazon`` (o ``~/.config/caparazon``). El helper Python
escribe de forma atómica y con bloqueo; la shell lo invoca con Process para
no escribir archivos desde QML.
"""

from __future__ import annotations

import importlib.util
import json
import os
import subprocess
import sys
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
STORE_PATH = (
    REPOSITORY_ROOT / "modules" / "notifications" / "state_store.py"
)
SHELL = REPOSITORY_ROOT / "shell.qml"
HISTORY = (
    REPOSITORY_ROOT / "modules" / "secondmenu" / "NotificationHistory.qml"
)
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"


def _load_store():
    spec = importlib.util.spec_from_file_location(
        "caparazon_state_store", STORE_PATH
    )
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


store = _load_store()


def _entry(**overrides):
    base = {
        "appName": "Telegram",
        "summary": "Mensaje nuevo",
        "body": "<b>Hola</b>   mundo",
        "appIcon": "telegram",
        "image": "image-path",
        "desktopEntry": "org.telegram.desktop",
        "urgency": "normal",
        "timestamp": 1_700_000_000_000,
        "actions": [{"identifier": "reply", "text": "Responder"}],
    }
    base.update(overrides)
    return base


def test_store_roundtrip_preserves_fields_and_cleans_body(tmp_path: Path) -> None:
    target = tmp_path / "notifications.json"
    entry = _entry(
        body="<style>.x{color:red}</style><b>Hola</b> &amp; adiós",
        urgency=2,
    )

    saved = store.add_notification(entry, target)
    assert len(saved) == 1
    item = saved[0]
    assert item["appName"] == "Telegram"
    assert item["summary"] == "Mensaje nuevo"
    assert item["body"] == "Hola & adiós"
    assert item["appIcon"] == "telegram"
    assert item["image"] == "image-path"
    assert item["desktopEntry"] == "org.telegram.desktop"
    assert item["urgency"] == "critical"
    assert item["timestamp"] == 1_700_000_000_000
    assert item["actions"] == [{"identifier": "reply", "text": "Responder"}]

    raw = json.loads(target.read_text(encoding="utf-8"))
    assert raw["version"] == 1
    assert raw["notifications"] == saved
    # La escritura atómica no deja temporales junto al archivo final.
    assert not list(tmp_path.glob(".*.tmp"))
    assert store.load_notifications(target) == saved


def test_store_limits_to_fifty_and_dedupes_repeated_notifications(
    tmp_path: Path,
) -> None:
    target = tmp_path / "notifications.json"
    base_time = 1_700_000_000_000
    for index in range(55):
        store.add_notification(
            _entry(
                summary=f"Aviso {index}",
                body=f"cuerpo {index}",
                timestamp=base_time + index * 1_000,
            ),
            target,
        )

    items = store.load_notifications(target)
    assert len(items) == 50
    # Las más nuevas primero y las más viejas se descartan.
    assert items[0]["summary"] == "Aviso 54"
    assert items[-1]["summary"] == "Aviso 5"

    assert len(store.add_notification(
        _entry(summary="Aviso 54", body="cuerpo 54",
               timestamp=base_time + 55_000),
        target,
    )) == 50
    # Misma huella dentro de la ventana de deduplicación: no se duplica.
    loaded = store.load_notifications(target)
    assert sum(1 for item in loaded if item["summary"] == "Aviso 54") == 1

    # Pasada la ventana, el mismo contenido sí es otro aviso legítimo.
    store.add_notification(
        _entry(summary="Aviso 54", body="cuerpo 54",
               timestamp=base_time + 200_000),
        target,
    )
    loaded = store.load_notifications(target)
    assert sum(1 for item in loaded if item["summary"] == "Aviso 54") == 2


def test_store_handles_missing_corrupt_and_clear(tmp_path: Path) -> None:
    missing = tmp_path / "missing" / "notifications.json"
    assert store.load_notifications(missing) == []

    corrupt = tmp_path / "notifications.json"
    corrupt.write_text("{no es json", encoding="utf-8")
    assert store.load_notifications(corrupt) == []

    # Añadir tras un archivo corrupto lo sustituye por JSON válido.
    saved = store.add_notification(_entry(), corrupt)
    assert len(saved) == 1
    assert json.loads(corrupt.read_text(encoding="utf-8"))["notifications"]

    store.clear_notifications(corrupt)
    assert store.load_notifications(corrupt) == []
    raw = json.loads(corrupt.read_text(encoding="utf-8"))
    assert raw == {"version": 1, "notifications": []}


def test_quick_state_roundtrip_preserves_future_keys_and_corruption(
    tmp_path: Path,
) -> None:
    target = tmp_path / "quick.json"
    assert store.load_quick_state(target) == {
        "doNotDisturb": False,
        "keepAwake": False,
    }

    target.write_text(json.dumps({
        "doNotDisturb": True,
        "keepAwake": False,
        "futureKey": "conservar",
    }), encoding="utf-8")
    assert store.load_quick_state(target) == {
        "doNotDisturb": True,
        "keepAwake": False,
    }

    saved = store.save_quick_state(False, True, target)
    assert saved == {"doNotDisturb": False, "keepAwake": True}
    raw = json.loads(target.read_text(encoding="utf-8"))
    assert raw["doNotDisturb"] is False
    assert raw["keepAwake"] is True
    assert raw["futureKey"] == "conservar"

    target.write_text("roto", encoding="utf-8")
    assert store.load_quick_state(target) == {
        "doNotDisturb": False,
        "keepAwake": False,
    }
    assert store.save_quick_state(True, False, target) == {
        "doNotDisturb": True,
        "keepAwake": False,
    }
    assert json.loads(target.read_text(encoding="utf-8"))


def test_cli_uses_xdg_config_home_and_clears_history(tmp_path: Path) -> None:
    env = dict(os.environ)
    env["XDG_CONFIG_HOME"] = str(tmp_path / "xdg")
    env["HOME"] = str(tmp_path / "home")
    entry = json.dumps(_entry(urgency="critical"))

    added = subprocess.run(  # noqa: S603
        [
            sys.executable, str(STORE_PATH), "add-history",
            "--entry", entry,
        ],
        capture_output=True,
        text=True,
        check=False,
        env=env,
        timeout=10,
    )
    assert added.returncode == 0, added.stderr
    target = tmp_path / "xdg" / "caparazon" / "notifications.json"
    assert target.is_file()
    assert json.loads(target.read_text(encoding="utf-8"))[
        "notifications"
    ][0]["urgency"] == "critical"

    loaded = subprocess.run(  # noqa: S603
        [sys.executable, str(STORE_PATH), "load-history"],
        capture_output=True,
        text=True,
        check=True,
        env=env,
        timeout=10,
    )
    assert len(json.loads(loaded.stdout)["notifications"]) == 1

    cleared = subprocess.run(  # noqa: S603
        [sys.executable, str(STORE_PATH), "clear-history"],
        capture_output=True,
        text=True,
        check=False,
        env=env,
        timeout=10,
    )
    assert cleared.returncode == 0
    assert json.loads(target.read_text(encoding="utf-8"))["notifications"] == []

    saved = subprocess.run(  # noqa: S603
        [
            sys.executable, str(STORE_PATH), "save-quick",
            "--do-not-disturb", "true",
            "--keep-awake", "true",
        ],
        capture_output=True,
        text=True,
        check=False,
        env=env,
        timeout=10,
    )
    assert saved.returncode == 0, saved.stderr
    quick_target = tmp_path / "xdg" / "caparazon" / "quick.json"
    assert json.loads(quick_target.read_text(encoding="utf-8")) == {
        "doNotDisturb": True,
        "keepAwake": True,
    }


def test_shell_wires_persistent_history_and_quick_state() -> None:
    contents = SHELL.read_text(encoding="utf-8")

    assert "notifications.json" in contents
    assert "quick.json" in contents
    assert "keepOnReload: true" in contents
    assert "actionsSupported: true" in contents
    assert "notification.actions" in contents
    assert "action.invoke()" in contents
    assert "desktopEntry: String(notification.desktopEntry" in contents
    assert "notificationHistoryLimit: 50" in contents
    assert '"load-history"' in contents
    assert '"add-history"' in contents
    assert '"load-quick"' in contents
    assert '"save-quick"' in contents
    assert "XDG_CONFIG_HOME" in contents
    assert "onDoNotDisturbChanged" in contents
    assert "onKeepAwakeChanged" in contents
    assert "function saveQuickState()" in contents
    assert "function applyLoadedHistory(raw)" in contents
    assert "function applyQuickState(raw)" in contents
    # El helper escribe atómicamente y serializa con flock.
    store_source = STORE_PATH.read_text(encoding="utf-8")
    assert "os.replace(tmp, target)" in store_source
    assert "fcntl.flock" in store_source
    assert "MAX_HISTORY = 50" in store_source


def test_history_clear_button_also_clears_the_json_file() -> None:
    contents = HISTORY.read_text(encoding="utf-8")

    assert "root.model.clear()" in contents
    assert "clearHistoryFile()" in contents
    assert '"clear-history"' in contents
    assert "Process {" in contents
    # Sigue consumiendo los campos del ListModel de la shell.
    for field in ("appName", "summary", "body", "stamp",
                  "desktopEntry", "image"):
        assert field in contents
    # Acciones de la notificación activa en el historial.
    assert "liveActions" in contents
    assert "invokeLiveAction" in contents


def test_dnd_suppresses_sound_and_chip_but_still_records_history() -> None:
    shell = SHELL.read_text(encoding="utf-8")
    bar = BAR.read_text(encoding="utf-8")

    server_start = shell.index("NotificationServer {")
    handler = shell[server_start:shell.index("\n    // Historial", server_start)]
    record_at = handler.index("shellRoot.recordNotification(notification)")
    sound_guard_at = handler.index("if (!quickState.doNotDisturb)")
    assert record_at < sound_guard_at, (
        "el historial debe guardarse también cuando No molestar silencia el sonido"
    )
    assert "shellRoot.playEventSound(" in handler
    assert "soundPrefs.notificationVolume" in handler

    # La barra se revela y el chip se suprime con No molestar.
    assert "notificationVisible:" in bar
    assert "!(bar.quickState && bar.quickState.doNotDisturb)" in bar
    assert "suppressed:" in bar
