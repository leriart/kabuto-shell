"""Acciones del sistema en el buscador del menú de aplicaciones (prefijo :)."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
ACTIONS = REPOSITORY_ROOT / "modules" / "appmenu" / "LauncherActions.js"
LOGIC = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenuLogic.js"
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"


def run_actions() -> dict:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = f"""
const A = require({json.dumps(str(ACTIONS))});
const fs = require("node:fs");
const vm = require("node:vm");
const ctx = vm.createContext({{}});
vm.runInContext(fs.readFileSync({json.dumps(str(LOGIC))}, "utf8")
    + "\\nthis.__parseQuery = parseQuery;", ctx);
process.stdout.write(JSON.stringify({{
    all: A.all(),
    captura: A.search("captura"),
    bloquear: A.search("bloquear"),
    noche: A.search("noche"),
    vacio: A.search(""),
    limite: A.search("", 2),
    exacto: A.byId("lock"),
    desconocido: A.byId("no-existe"),
    copia: (() => {{
        const list = A.all();
        list[0].command.push("mutado");
        return A.byId(list[0].id).command.indexOf("mutado") === -1;
    }})(),
    queries: [
        ":", ":captura", "<", "=", ">", "/", "texto"
    ].map((text) => ctx.__parseQuery(text))
}}));
"""
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=30, check=False
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_the_catalogue_is_closed_safe_and_unique() -> None:
    payload = run_actions()
    actions = payload["all"]
    ids = [action["id"] for action in actions]

    assert len(actions) >= 6
    assert len(ids) == len(set(ids))
    assert "lock" in ids
    assert "screenshot-full" in ids
    assert "colorpicker" in ids
    for action in actions:
        assert action["label"]
        assert action["subtitle"]
        assert action["icon"]
        assert isinstance(action["command"], list) and action["command"]
        assert "sudo" not in action["command"]
        for part in action["command"]:
            assert "rm " not in part
            assert not part.startswith("/")
        if "screenshot" in action["id"]:
            assert action["overlayClose"] is True
    assert payload["copia"] is True


def test_search_scores_and_empty_query_lists_everything() -> None:
    payload = run_actions()

    assert {item["id"] for item in payload["captura"]} == {
        "screenshot-full", "screenshot-window", "screenshot-region"
    }
    assert payload["bloquear"][0]["id"] == "lock"
    assert [item["id"] for item in payload["noche"]] == [
        "nightlight-on", "nightlight-off"
    ]
    assert len(payload["vacio"]) == len(payload["all"])
    assert len(payload["limite"]) == 2
    assert payload["exacto"]["id"] == "lock"
    assert payload["desconocido"] is None


def test_the_spotlight_parser_accepts_the_actions_prefix() -> None:
    payload = run_actions()
    queries = payload["queries"]

    assert queries[0]["prefix"] == ":"
    assert queries[0]["scope"] == "actions"
    assert queries[0]["query"] == ""
    assert queries[1] == {
        "prefix": ":",
        "scope": "actions",
        "query": "captura",
        "text": ":captura",
    }
    assert queries[2]["scope"] == "emoji"
    assert queries[3]["scope"] == "calculator"
    assert queries[4]["scope"] == "clipboard"
    assert queries[5]["scope"] == "files"
    assert queries[6]["scope"] == ""
    assert queries[6]["prefix"] == ""
    assert queries[6]["query"] == "texto"


def test_app_menu_wires_actions_into_the_spotlight() -> None:
    menu = APP_MENU.read_text(encoding="utf-8")

    assert 'import "LauncherActions.js" as LauncherActions' in menu
    assert '{ key: ":", label: "acciones" }' in menu
    assert '{ key: "actions",   label: "Acciones" }' in menu
    assert 'if (!q && scope !== "actions")' in menu
    assert "LauncherActions.search(q," in menu
    assert 'kind: "system"' in menu
    assert "function launchSystemAction(action)" in menu
    assert '["kabuto-shell-ipc", "overlays", "close"]' in menu
    assert '["systemd-run", "--user", "--scope", "--collect"]' in menu
    assert "root.activateSpotlight" in menu
    assert 'else if (item.kind === "system")' in menu
    assert "root.launchSystemAction(item.systemAction);" in menu
    assert "LineIcon {" in menu
    assert 'modelData.kind === "system"' in menu
    assert "QtQuick.Controls" not in menu
