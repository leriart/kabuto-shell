"""Contrato de ``kabuto-clipboard``: historial atómico del portapapeles."""

from __future__ import annotations

import json
import os
import subprocess
from pathlib import Path

import pytest

from tests.support.backend_helpers import build_backend

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SERVICE = (
    REPOSITORY_ROOT / "modules" / "appmenu" / "ClipboardHistoryService.qml"
)


@pytest.fixture(scope="module")
def clipboard(tmp_path_factory: pytest.TempPathFactory) -> Path:
    return build_backend(
        "kabuto-clipboard", tmp_path_factory.mktemp("clipboard-bin")
    )


def _env(home: Path, xdg_cache: bool = True) -> dict[str, str]:
    env = dict(os.environ)
    env["HOME"] = str(home)
    if xdg_cache:
        env["XDG_CACHE_HOME"] = str(home / "xdg-cache")
    else:
        env.pop("XDG_CACHE_HOME", None)
    return env


def _run(clipboard: Path, payload: bytes, env: dict[str, str]) -> None:
    result = subprocess.run(  # noqa: S603
        [str(clipboard)],
        input=payload,
        capture_output=True,
        check=False,
        env=env,
        timeout=10,
    )
    assert result.returncode == 0, result.stderr


def _command(
    clipboard: Path,
    args: list[str],
    env: dict[str, str],
    payload: bytes = b"",
) -> subprocess.CompletedProcess[bytes]:
    return subprocess.run(  # noqa: S603
        [str(clipboard), *args],
        input=payload,
        capture_output=True,
        check=False,
        env=env,
        timeout=10,
    )


def _history(path: Path) -> list[dict[str, object]]:
    return json.loads(path.read_text(encoding="utf-8"))["items"]


def test_the_watcher_records_and_dedupes_text(
    clipboard: Path, tmp_path: Path
) -> None:
    env = _env(tmp_path)
    target = tmp_path / "xdg-cache" / "kabuto" / "clipboard-history.json"

    _run(clipboard, b"uno", env)
    _run(clipboard, b"dos", env)
    _run(clipboard, b"uno", env)
    items = _history(target)

    assert [item["text"] for item in items] == ["uno", "dos"]
    assert isinstance(items[0]["ts"], (int, float))
    assert not list(target.parent.glob(".clipboard-*.json"))


def test_the_watcher_ignores_binaries_nul_and_blank(
    clipboard: Path, tmp_path: Path
) -> None:
    env = _env(tmp_path)
    target = tmp_path / "xdg-cache" / "kabuto" / "clipboard-history.json"

    _run(clipboard, b"hola", env)
    _run(clipboard, b"\xff\xfe", env)
    _run(clipboard, b"hola\x00mundo", env)
    _run(clipboard, b"   \n", env)
    _run(clipboard, b"", env)

    assert [item["text"] for item in _history(target)] == ["hola"]


def test_the_watcher_limits_items_and_characters(
    clipboard: Path, tmp_path: Path
) -> None:
    env = _env(tmp_path)
    target = tmp_path / "xdg-cache" / "kabuto" / "clipboard-history.json"
    target.parent.mkdir(parents=True, exist_ok=True)
    existing = [
        {"text": f"viejo {index}", "ts": index} for index in range(40)
    ]
    target.write_text(
        json.dumps({"items": existing}), encoding="utf-8"
    )

    _run(clipboard, b"nuevo", env)
    items = _history(target)
    assert len(items) == 40
    assert items[0]["text"] == "nuevo"
    assert items[-1]["text"] == "viejo 38"

    _run(clipboard, b"x" * 100_010, env)
    items = _history(target)
    assert len(items[0]["text"]) == 100_000


def test_the_watcher_falls_back_to_home_cache(
    clipboard: Path, tmp_path: Path
) -> None:
    env = _env(tmp_path, xdg_cache=False)
    _run(clipboard, b"hola", env)
    target = tmp_path / ".cache" / "kabuto" / "clipboard-history.json"

    assert [item["text"] for item in _history(target)] == ["hola"]
    assert not list(target.parent.glob(".clipboard-*.json"))


def test_clear_empties_history_atomically_and_ignores_stdin(
    clipboard: Path, tmp_path: Path
) -> None:
    env = _env(tmp_path)
    target = tmp_path / "xdg-cache" / "kabuto" / "clipboard-history.json"

    _run(clipboard, b"uno", env)
    _run(clipboard, b"dos", env)
    result = _command(clipboard, ["clear"], env, payload=b"no debe entrar")

    assert result.returncode == 0, result.stderr
    assert _history(target) == []
    assert (target.parent / "clipboard-history.json.lock").is_file()
    assert not list(target.parent.glob(".clipboard-*.json"))
    assert not (tmp_path / ".cache" / "kabuto" / "clipboard-history.json").exists()


def test_clear_creates_empty_history_under_xdg_cache(
    clipboard: Path, tmp_path: Path
) -> None:
    env = _env(tmp_path)
    target = tmp_path / "xdg-cache" / "kabuto" / "clipboard-history.json"

    result = _command(clipboard, ["clear"], env)

    assert result.returncode == 0, result.stderr
    assert _history(target) == []
    assert not list(target.parent.glob(".clipboard-*.json"))


def test_remove_deletes_only_the_requested_index(
    clipboard: Path, tmp_path: Path
) -> None:
    env = _env(tmp_path)
    target = tmp_path / "xdg-cache" / "kabuto" / "clipboard-history.json"

    _run(clipboard, b"uno", env)
    _run(clipboard, b"dos", env)
    _run(clipboard, b"tres", env)
    before = _history(target)
    assert [item["text"] for item in before] == ["tres", "dos", "uno"]

    result = _command(
        clipboard, ["remove", "--index", "1"], env, payload=b"no debe entrar"
    )

    assert result.returncode == 0, result.stderr
    after = _history(target)
    assert [item["text"] for item in after] == ["tres", "uno"]
    assert after == [before[0], before[2]]
    assert not list(target.parent.glob(".clipboard-*.json"))


def test_remove_rejects_invalid_indexes_without_touching_history(
    clipboard: Path, tmp_path: Path
) -> None:
    env = _env(tmp_path)
    target = tmp_path / "xdg-cache" / "kabuto" / "clipboard-history.json"

    _run(clipboard, b"uno", env)
    _run(clipboard, b"dos", env)
    original = target.read_text(encoding="utf-8")

    for args in (
        ["remove", "--index", "-1"],
        ["remove", "--index", "2"],
        ["remove", "--index", "abc"],
        ["remove"],
        ["remove", "--index"],
    ):
        result = _command(clipboard, args, env, payload=b"nuevo")
        assert result.returncode != 0, args
        assert target.read_text(encoding="utf-8") == original, args

    assert [item["text"] for item in _history(target)] == ["dos", "uno"]
    assert not list(target.parent.glob(".clipboard-*.json"))


def test_remove_missing_history_is_an_error(
    clipboard: Path, tmp_path: Path
) -> None:
    env = _env(tmp_path)
    target = tmp_path / "xdg-cache" / "kabuto" / "clipboard-history.json"

    result = _command(clipboard, ["remove", "--index", "0"], env)

    assert result.returncode != 0
    assert not target.exists()


def test_pin_keeps_entry_first_and_exempt_from_limit(
    clipboard: Path, tmp_path: Path
) -> None:
    env = _env(tmp_path)
    target = tmp_path / "xdg-cache" / "kabuto" / "clipboard-history.json"

    _run(clipboard, b"uno", env)
    _run(clipboard, b"dos", env)
    result = _command(clipboard, ["pin", "--index", "1"], env)
    assert result.returncode == 0, result.stderr
    items = _history(target)
    assert [item["text"] for item in items] == ["uno", "dos"]
    assert items[0].get("pinned") is True
    assert items[1].get("pinned") is not True

    # Copiar de nuevo la entrada fijada la mueve arriba sin perder el pin.
    _run(clipboard, b"uno", env)
    items = _history(target)
    assert items[0]["text"] == "uno" and items[0].get("pinned") is True

    # 40 entradas nuevas no desplazan a la fijada.
    target.write_text(json.dumps({"items": items}), encoding="utf-8")
    for index in range(45):
        _run(clipboard, f"nuevo {index}".encode(), env)
    items = _history(target)
    assert items[0]["text"] == "uno" and items[0].get("pinned") is True
    assert len([item for item in items if item.get("pinned") is True]) == 1
    assert len([item for item in items
                if item.get("pinned") is not True]) == 40

    # Desfijar devuelve la entrada al orden normal (conserva el contenido).
    pinned_index = next(i for i, item in enumerate(items)
                        if item.get("pinned") is True)
    result = _command(clipboard, ["unpin", "--index", str(pinned_index)], env)
    assert result.returncode == 0, result.stderr
    items = _history(target)
    assert len(items) == 40
    assert all(item.get("pinned") is not True for item in items)
    assert len([item for item in items if item["text"] == "uno"]) == 1

    for args in (
        ["pin", "--index", "-1"],
        ["pin", "--index", "999"],
        ["pin"],
        ["pin", "--index", "abc"],
    ):
        bad = _command(clipboard, args, env)
        assert bad.returncode != 0, args
    assert _command(clipboard, ["unpin", "--index", "999"], env).returncode != 0


def test_clear_keep_pinned_only_removes_unpinned(
    clipboard: Path, tmp_path: Path
) -> None:
    env = _env(tmp_path)
    target = tmp_path / "xdg-cache" / "kabuto" / "clipboard-history.json"

    _run(clipboard, b"uno", env)
    _run(clipboard, b"dos", env)
    _run(clipboard, b"tres", env)
    assert _command(clipboard, ["pin", "--index=1"], env).returncode == 0
    result = _command(clipboard, ["clear", "--keep-pinned"], env,
                      payload=b"no debe entrar")

    assert result.returncode == 0, result.stderr
    items = _history(target)
    assert [item["text"] for item in items] == ["dos"]
    assert items[0].get("pinned") is True
    assert _command(clipboard, ["clear", "--bogus"], env).returncode == 2


def test_the_service_invokes_the_go_watcher() -> None:
    service = SERVICE.read_text(encoding="utf-8")
    assert "kabuto-clipboard" in service
    assert "python3" not in service
    assert "clipboard-watch.py" not in service


def test_the_service_mutates_with_cli_and_respects_privacy_setting() -> None:
    service = SERVICE.read_text(encoding="utf-8")

    assert '"kabuto-clipboard", "clear"' in service
    assert '"kabuto-clipboard", "remove", "--index"' in service
    assert "file.writeAdapter()" not in service
    assert "ThemeStyle.configDir" in service
    assert '"/clipboard.json"' in service
    assert "property bool enabled: true" in service
    assert "running: root.enabled" in service
    assert "watcherRetryDelay: 1200" in service
    assert "Math.min(root.watcherRetryDelay * 2, 30000)" in service
    assert "lived > 30000" in service
    assert "onEnabledChanged" in service


def test_the_watcher_ignores_sensitive_copies(
    clipboard: Path, tmp_path: Path
) -> None:
    """wl-paste marca así lo que copia un gestor de contraseñas."""
    env = _env(tmp_path)
    target = tmp_path / "xdg-cache" / "kabuto" / "clipboard-history.json"

    _run(clipboard, b"texto normal", env)
    sensitive = dict(env, CLIPBOARD_STATE="sensitive")
    _run(clipboard, b"clave secreta", sensitive)
    _run(clipboard, b"otro normal", env)

    assert [item["text"] for item in _history(target)] == [
        "otro normal",
        "texto normal",
    ]
