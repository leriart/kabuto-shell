"""Contrato del índice único de iconos (`kabuto-wm icon-index`).

Antes IconResolver lanzaba dos procesos bash con find (app maxdepth 3 y
usuario/deep maxdepth 2/4). Ahora un único proceso Go emite en streaming
registros etiquetados U/A con los mismos límites, symlinks y prioridades.
Este test fija el CLI, el formato, la equivalencia de profundidades/symlinks
con un fixture de disco y que el QML ya no usa bash/find.
"""

from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path

import pytest

from tests.support.backend_helpers import build_backend, go_binary

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
RESOLVER = REPOSITORY_ROOT / "modules" / "icons" / "IconResolver.qml"
MAIN_GO = REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm" / "main.go"


@pytest.fixture(scope="module")
def kabuto_wm(tmp_path_factory: pytest.TempPathFactory) -> Path:
    try:
        go_binary()
    except RuntimeError:
        pytest.skip("Go no disponible para compilar el backend")
    return build_backend("kabuto-wm", tmp_path_factory.mktemp("wm-bin"))


def run_index(binary: Path, *args: str, env: dict[str, str] | None = None) -> str:
    """Ejecuta `kabuto-wm icon-index ...` y devuelve stdout."""
    environ = os.environ.copy()
    if env:
        environ.update(env)
    result = subprocess.run(  # noqa: S603
        [str(binary), "icon-index", *args],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
        env=environ,
    )
    assert result.returncode == 0, result.stderr
    return result.stdout


def touch(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("x", encoding="utf-8")


def test_the_qml_uses_one_go_traversal_without_bash_find() -> None:
    contents = RESOLVER.read_text(encoding="utf-8")

    assert '"kabuto-wm"' in contents
    assert '"icon-index"' in contents
    assert '"--build"' in contents
    # Sin los dos procesos bash/find antiguos ni el deep: de shell.
    assert "id: appIconScan" not in contents
    assert contents.count("id: iconScan") == 1
    assert '"bash"' not in contents
    assert 'find "$d" -maxdepth 3' not in contents
    assert 'depth=4; d="${d#deep:}"' not in contents
    # El reparto por etiqueta conserva la prioridad de cada índice.
    assert 'line.startsWith("A\\t")' in contents
    assert 'line.startsWith("U\\t")' in contents
    assert "root.appIconScanMap[name]" in contents
    assert "current.group < group" in contents
    assert "current.rank >= rank" in contents
    assert 'root.scanMap[name] = path' in contents
    # Un solo rescan reinicia el proceso único.
    assert "iconScan.running = false" in contents
    assert "iconScan.running = true" in contents


def test_the_cli_is_registered_in_main() -> None:
    contents = MAIN_GO.read_text(encoding="utf-8")

    assert '"icon-index"' in contents
    assert "iconIndexCommand(rest)" in contents
    assert "icon-index" in contents.split("const usage", 1)[1].split("func main", 1)[0]


def test_icon_index_depths_and_symlinks_match_the_old_find(
    kabuto_wm: Path, tmp_path: Path
) -> None:
    """Fixture equivalente a maxdepth 2/4 (U) y 3 (A), symlinks y raíz link."""
    user = tmp_path / "user"
    touch(user / "top.png")
    touch(user / "sub" / "mid.png")
    touch(user / "sub" / "deep" / "low.png")  # depth 3: fuera en U (max 2)

    deep = tmp_path / "deep"
    touch(deep / "a" / "b" / "c" / "d.png")  # depth 4: dentro en deep
    touch(deep / "a" / "b" / "c" / "e" / "f.png")  # depth 5: fuera

    app = tmp_path / "app"
    touch(app / "a" / "b" / "c.png")  # depth 3: dentro en app (max 3)
    touch(app / "a" / "b" / "c" / "d.png")  # depth 4: fuera
    (app / "linkfile.png").symlink_to(app / "a" / "b" / "c.png")
    (app / "broken.png").symlink_to(tmp_path / "nope.png")
    (app / "linkdir").symlink_to(app / "a", target_is_directory=True)

    link_root = tmp_path / "linkroot"
    link_root.symlink_to(app, target_is_directory=True)

    out = run_index(
        kabuto_wm,
        "--roots",
        "--user-root", str(user),
        "--deep-root", str(deep),
        "--app-root", f"2:{app}",
        "--app-root", f"0:{link_root}",  # raíz symlink: sin registros
    )

    def has(prefix: str, path: Path) -> bool:
        return f"{prefix}\t{path}\n" in out or f"{prefix}\t{path}" in out.splitlines()

    assert has("U", user / "top.png")
    assert has("U", user / "sub" / "mid.png")
    assert has("U", deep / "a" / "b" / "c" / "d.png")
    assert "A\t2\t" + str(app / "a" / "b" / "c.png") in out
    assert "A\t2\t" + str(app / "linkfile.png") in out

    assert str(user / "sub" / "deep" / "low.png") not in out
    assert str(deep / "a" / "b" / "c" / "e" / "f.png") not in out
    assert str(app / "a" / "b" / "c" / "d.png") not in out
    assert "broken.png" not in out
    assert "linkdir" not in out

    # Sin registros A del grupo 0: la raíz symlink no se siguió.
    assert "A\t0\t" not in out


def test_icon_index_build_derives_roots_from_env(
    kabuto_wm: Path, tmp_path: Path
) -> None:
    """--build reproduce userIconRoots/appIconRoots desde HOME/XDG."""
    home = tmp_path / "home"
    data_home = home / ".local" / "share"
    touch(data_home / "icons" / "Papirus-Dark" / "scalable" / "apps" / "demo.svg")
    touch(data_home / "applications" / "demo.png")

    out = run_index(
        kabuto_wm,
        "--build",
        env={
            "HOME": str(home),
            "XDG_DATA_HOME": str(data_home),
            "XDG_DATA_DIRS": "/nonexistent-kabuto-test",
        },
    )

    # Usuario depth 2: applications/demo.png (profundidad 1).
    assert "U\t" + str(data_home / "applications" / "demo.png") in out
    # App grupo 0 (Papirus-Dark), depth 3: scalable/apps/demo.svg.
    assert (
        "A\t0\t"
        + str(data_home / "icons" / "Papirus-Dark" / "scalable" / "apps" / "demo.svg")
        in out
    )


def test_icon_index_unknown_option_is_an_error(kabuto_wm: Path) -> None:
    result = subprocess.run(  # noqa: S603
        [str(kabuto_wm), "icon-index", "--nope"],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 2
