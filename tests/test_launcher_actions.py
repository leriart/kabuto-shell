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
    + "\\nthis.__parseQuery = parseQuery;"
    + "\\nthis.__normalizeSearch = normalizeSearch;"
    + "\\nthis.__matchesTokens = matchesTokens;"
    + "\\nthis.__searchTokens = searchTokens;", ctx);
process.stdout.write(JSON.stringify({{
    normalized: ctx.__normalizeSearch("Árbol  Canción"),
    tokens: ctx.__searchTokens("árbol  rápido"),
    matchesAccent: ctx.__matchesTokens("Navegador Firefox", "navegador"),
    matchesReordered: ctx.__matchesTokens("Editor de texto", "texto editor"),
    missesToken: ctx.__matchesTokens("Editor de texto", "texto video"),
    all: A.all(),
    captura: A.search("captura"),
    bloquear: A.search("bloquear"),
    noche: A.search("noche"),
    krunner: A.search("krunner"),
    krunnerExacto: A.byId("krunner"),
    overview: A.byId("overview"),
    actividad: A.search("actividad"),
    siguiente: A.search("siguiente"),
    anterior: A.search("anterior"),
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
            assert "sudo" not in part
            assert "rm " not in part
            assert not part.startswith("/")
        if "screenshot" in action["id"]:
            assert action["overlayClose"] is True
    assert payload["copia"] is True


def test_krunner_and_activities_actions_use_the_closed_cli_catalogue() -> None:
    payload = run_actions()

    krunner = payload["krunnerExacto"]
    assert krunner is not None
    assert krunner["id"] == "krunner"
    assert krunner["command"] == ["kabuto-wm", "krunner", "toggle"]
    assert krunner["icon"] == "search"

    assert payload["krunner"][0]["id"] == "krunner"

    overview = payload["overview"]
    assert overview is not None
    assert overview["command"] == ["kabuto-wm", "overview"]
    assert overview["icon"] == "grid"
    assert overview["overlayClose"] is True

    actividad = {item["id"]: item for item in payload["actividad"]}
    assert set(actividad) == {"activity-next", "activity-prev"}
    assert actividad["activity-next"]["command"] == [
        "kabuto-wm", "activities", "next"
    ]
    assert actividad["activity-next"]["icon"] == "workspaces"
    assert actividad["activity-prev"]["command"] == [
        "kabuto-wm", "activities", "prev"
    ]
    assert actividad["activity-prev"]["icon"] == "workspaces"

    assert [item["id"] for item in payload["siguiente"]][0] == "activity-next"
    assert [item["id"] for item in payload["anterior"]][0] == "activity-prev"


def test_the_catalogue_never_uses_sudo_or_an_arbitrary_shell() -> None:
    payload = run_actions()
    source = ACTIONS.read_text(encoding="utf-8")

    assert "sudo" not in source
    assert "eval(" not in source
    for action in payload["all"]:
        command = action["command"]
        assert command[0] in {"kabuto-wm", "kabuto", "bash"}
        if command[0] == "bash":
            # Las únicas llamadas a bash son las capturas existentes, con un
            # literal fijo que espera el cierre de overlays y ejecuta el CLI.
            assert action["id"].startswith("screenshot-")
            assert command[:2] == ["bash", "-c"]
            assert command[2] in {
                "sleep 0.25; exec kabuto-wm screenshot full",
                "sleep 0.25; exec kabuto-wm screenshot window",
                "sleep 0.25; exec kabuto-wm screenshot region",
            }
            assert len(command) == 3
        else:
            assert command[0].startswith("kabuto")
            for part in command:
                assert ";" not in part
                assert "||" not in part
                assert "&&" not in part
                assert "$(" not in part
                assert "`" not in part
                assert "|" not in part


def test_search_normalizes_accents_and_accepts_tokens_in_any_order() -> None:
    payload = run_actions()
    assert payload["normalized"] == "arbol  cancion"
    assert payload["tokens"] == ["arbol", "rapido"]
    assert payload["matchesAccent"] is True
    assert payload["matchesReordered"] is True
    assert payload["missesToken"] is False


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
    assert 'if (!q && scope !== "actions" && scope !== "windows")' in menu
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
