#!/usr/bin/env python3
"""Persistencia atómica de notificaciones y estado rápido de Kabuto Shell.

Guarda dos archivos JSON bajo ``$XDG_CONFIG_HOME/caparazon`` (o
``~/.config/caparazon`` si la variable no está definida):

* ``notifications.json``: las últimas 50 notificaciones con su cuerpo limpio,
  urgencia, marca de tiempo y acciones.
* ``quick.json``: los interruptores "No molestar" y "Mantener despierto".

La shell invoca este helper con ``Process`` para no escribir archivos desde
QML. Todas las escrituras usan un temporal en el mismo directorio y
``os.replace``; las operaciones de lectura-modificación-escritura se
serializan con ``flock`` para no perder avisos si llegan dos seguidos.
Un archivo inexistente o corrupto se trata como vacío, sin romper la shell.
"""

from __future__ import annotations

import argparse
import contextlib
import fcntl
import html
import json
import os
import re
import sys
import tempfile
import time
from collections.abc import Iterator
from pathlib import Path
from typing import Any

MAX_HISTORY = 50
DEDUPE_WINDOW_MS = 60_000

_TAG_RE = re.compile(r"</?[a-z][^>]*>", re.IGNORECASE)
_SCRIPT_RE = re.compile(
    r"<(script|style)\b[^>]*>.*?</\1\s*>", re.IGNORECASE | re.DOTALL
)
_TAG_STRIP_RE = re.compile(r"<[^>]*>")
_SPACE_RE = re.compile(r"\s+")

_URGENCY_ALIASES = {
    "low": "low",
    "0": "low",
    "normal": "normal",
    "1": "normal",
    "critical": "critical",
    "2": "critical",
}


def config_dir() -> Path:
    """Directorio de configuración de Kabuto Shell (ruta compatible con XDG)."""
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    base = Path(xdg) if xdg else Path.home() / ".config"
    return base / "caparazon"


def notifications_path() -> Path:
    """Ruta por defecto de notifications.json."""
    return config_dir() / "notifications.json"


def quick_path() -> Path:
    """Ruta por defecto de quick.json."""
    return config_dir() / "quick.json"


def clean_text(value: Any) -> str:
    """Quita HTML de navegadores y colapsa espacios en una sola línea."""
    text = "" if value is None else str(value)
    if _TAG_RE.search(text):
        text = _SCRIPT_RE.sub(" ", text)
        text = _TAG_STRIP_RE.sub(" ", text)
    text = html.unescape(text)
    return _SPACE_RE.sub(" ", text).strip()


def normalize_urgency(value: Any) -> str:
    """Normaliza la urgencia al nombre que usa el historial."""
    if value is None:
        return "normal"
    if isinstance(value, bool):
        return "normal"
    if isinstance(value, int):
        return _URGENCY_ALIASES.get(str(value), "normal")
    text = str(value).strip().lower()
    return _URGENCY_ALIASES.get(text, "normal")


def normalize_actions(raw: Any) -> list[dict[str, str]]:
    """Convierte las acciones de Quickshell en una lista JSON sencilla."""
    if isinstance(raw, str):
        try:
            raw = json.loads(raw)
        except ValueError:
            return []
    if not isinstance(raw, list):
        return []
    actions: list[dict[str, str]] = []
    for item in raw:
        if not isinstance(item, dict):
            continue
        identifier = str(
            item.get("identifier", item.get("id", "")) or ""
        ).strip()
        text = str(
            item.get("text", item.get("label", identifier)) or ""
        ).strip()
        if not identifier and not text:
            continue
        actions.append(
            {"identifier": identifier or text, "text": text or identifier}
        )
    return actions


def normalize_timestamp(raw: Any) -> int:
    """Convierte la marca de tiempo a milisegundos enteros."""
    if isinstance(raw, bool):
        raw = None
    try:
        value = int(float(raw))
    except (TypeError, ValueError):
        value = int(time.time() * 1000)
    if value <= 0:
        value = int(time.time() * 1000)
    return value


def normalize_entry(raw: Any) -> dict[str, Any] | None:
    """Normaliza una notificación para el JSON persistido."""
    if not isinstance(raw, dict):
        return None
    timestamp = raw.get("timestamp", raw.get("stamp"))
    actions = normalize_actions(raw.get("actions", raw.get("actionsJson")))
    return {
        "appName": str(raw.get("appName", "") or ""),
        "summary": str(raw.get("summary", "") or ""),
        "body": clean_text(raw.get("body", "")),
        "appIcon": str(raw.get("appIcon", "") or ""),
        "image": str(raw.get("image", "") or ""),
        "desktopEntry": str(raw.get("desktopEntry", "") or ""),
        "urgency": normalize_urgency(raw.get("urgency", "normal")),
        "timestamp": normalize_timestamp(timestamp),
        "actions": actions,
    }


def _fingerprint(entry: dict[str, Any]) -> tuple[str, str, str, str, str]:
    return (
        entry["appName"],
        entry["summary"],
        entry["body"],
        entry["desktopEntry"],
        entry["urgency"],
    )


def normalize_history(entries: Any) -> list[dict[str, Any]]:
    """Ordena, deduplica y limita el historial a MAX_HISTORY entradas."""
    if not isinstance(entries, list):
        return []
    normalized: list[dict[str, Any]] = []
    for raw in entries:
        entry = normalize_entry(raw)
        if entry is not None:
            normalized.append(entry)

    # Las más nuevas primero; el orden es estable para que la entrada recién
    # añadida gane cuando comparte timestamp con una existente.
    normalized.sort(key=lambda item: item["timestamp"], reverse=True)

    kept: list[dict[str, Any]] = []
    for entry in normalized:
        fingerprint = _fingerprint(entry)
        duplicate = False
        for previous in kept:
            if _fingerprint(previous) != fingerprint:
                continue
            if (
                abs(entry["timestamp"] - previous["timestamp"])
                <= DEDUPE_WINDOW_MS
            ):
                duplicate = True
                break
        if duplicate:
            continue
        kept.append(entry)
        if len(kept) >= MAX_HISTORY:
            break
    return kept


def _ensure_parent(path: str | Path) -> None:
    Path(path).parent.mkdir(parents=True, exist_ok=True)


@contextlib.contextmanager
def _locked(path: str | Path) -> Iterator[None]:
    """Bloqueo entre procesos para las operaciones de escritura."""
    _ensure_parent(path)
    lock_path = f"{path}.lock"
    with open(lock_path, "a+", encoding="utf-8") as lock:
        fcntl.flock(lock.fileno(), fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(lock.fileno(), fcntl.LOCK_UN)


def _read_json(path: str | Path) -> Any:
    try:
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    except (OSError, ValueError):
        return None


def _atomic_write(path: str | Path, payload: Any) -> None:
    """Escribe JSON con fsync y reemplazo atómico."""
    target = Path(path)
    _ensure_parent(target)
    fd, tmp = tempfile.mkstemp(
        prefix=f".{target.name}-", suffix=".tmp", dir=str(target.parent)
    )
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, ensure_ascii=False, separators=(",", ":"))
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp, target)
    finally:
        try:
            os.unlink(tmp)
        except FileNotFoundError:
            pass


def _history_entries_from_data(data: Any) -> list[Any]:
    if isinstance(data, list):
        return data
    if isinstance(data, dict):
        for key in ("notifications", "items", "history"):
            value = data.get(key)
            if isinstance(value, list):
                return value
    return []


def load_notifications(path: str | Path | None = None) -> list[dict[str, Any]]:
    """Lee y normaliza el historial; archivo ausente/corrupto -> []."""
    target = Path(path) if path is not None else notifications_path()
    data = _read_json(target)
    return normalize_history(_history_entries_from_data(data))


def save_notifications(
    entries: Any, path: str | Path | None = None
) -> list[dict[str, Any]]:
    """Guarda el historial normalizado de forma atómica."""
    target = Path(path) if path is not None else notifications_path()
    normalized = normalize_history(entries)
    _atomic_write(target, {"version": 1, "notifications": normalized})
    return normalized


def add_notification(
    entry: Any, path: str | Path | None = None
) -> list[dict[str, Any]]:
    """Añade una notificación al historial con bloqueo y deduplicación."""
    target = Path(path) if path is not None else notifications_path()
    normalized = normalize_entry(entry)
    if normalized is None:
        return load_notifications(target)
    with _locked(target):
        existing = load_notifications(target)
        merged = normalize_history([normalized, *existing])
        _atomic_write(target, {"version": 1, "notifications": merged})
        return merged


def clear_notifications(path: str | Path | None = None) -> None:
    """Vacía el historial persistido (y crea el JSON si no existía)."""
    target = Path(path) if path is not None else notifications_path()
    with _locked(target):
        _atomic_write(target, {"version": 1, "notifications": []})


def _coerce_bool(value: Any) -> bool:
    if isinstance(value, bool):
        return value
    if isinstance(value, (int, float)):
        return value != 0
    if isinstance(value, str):
        return value.strip().lower() in {"1", "true", "yes", "on"}
    return False


def _read_quick_raw(path: str | Path | None = None) -> dict[str, Any]:
    target = Path(path) if path is not None else quick_path()
    data = _read_json(target)
    return data if isinstance(data, dict) else {}


def load_quick_state(path: str | Path | None = None) -> dict[str, bool]:
    """Lee quick.json; inexistente o corrupto devuelve ambos en false."""
    data = _read_quick_raw(path)
    return {
        "doNotDisturb": _coerce_bool(data.get("doNotDisturb", False)),
        "keepAwake": _coerce_bool(data.get("keepAwake", False)),
    }


def save_quick_state(
    do_not_disturb: Any,
    keep_awake: Any,
    path: str | Path | None = None,
) -> dict[str, bool]:
    """Guarda DND y «Mantener despierto» preservando claves futuras."""
    target = Path(path) if path is not None else quick_path()
    with _locked(target):
        data = _read_quick_raw(target)
        data["doNotDisturb"] = _coerce_bool(do_not_disturb)
        data["keepAwake"] = _coerce_bool(keep_awake)
        _atomic_write(target, data)
    return load_quick_state(target)


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Estado persistente de notificaciones de Kabuto Shell"
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    load_history = subparsers.add_parser("load-history")
    load_history.add_argument("--path", default=None)

    add_history = subparsers.add_parser("add-history")
    add_history.add_argument("--path", default=None)
    add_history.add_argument("--entry", default=None)

    clear_history = subparsers.add_parser("clear-history")
    clear_history.add_argument("--path", default=None)

    load_quick = subparsers.add_parser("load-quick")
    load_quick.add_argument("--path", default=None)

    save_quick = subparsers.add_parser("save-quick")
    save_quick.add_argument("--path", default=None)
    save_quick.add_argument("--do-not-disturb", default="false")
    save_quick.add_argument("--keep-awake", default="false")

    return parser


def main(argv: list[str] | None = None) -> int:
    """Punto de entrada CLI usado por los procesos QML."""
    args = _build_parser().parse_args(argv)
    if args.command == "load-history":
        print(
            json.dumps(
                {"version": 1, "notifications": load_notifications(args.path)},
                ensure_ascii=False,
                separators=(",", ":"),
            )
        )
        return 0
    if args.command == "add-history":
        raw = args.entry
        if raw is None:
            raw = sys.stdin.read()
        try:
            entry = json.loads(raw) if raw is not None else None
        except ValueError:
            return 1
        add_notification(entry, args.path)
        return 0
    if args.command == "clear-history":
        clear_notifications(args.path)
        return 0
    if args.command == "load-quick":
        print(
            json.dumps(
                load_quick_state(args.path),
                ensure_ascii=False,
                separators=(",", ":"),
            )
        )
        return 0
    if args.command == "save-quick":
        save_quick_state(args.do_not_disturb, args.keep_awake, args.path)
        return 0
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
