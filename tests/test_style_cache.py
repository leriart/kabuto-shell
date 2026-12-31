"""Caché de resolución de StyleProfiles.js.

Demuestra que resolvePalette/resolveSurfaces/resolveSurface reutilizan
resultados con las mismas entradas, que las copias devueltas aíslan la caché
frente a mutaciones del consumidor y que cambiar overrides o rices invalida
las entradas y devuelve el resultado nuevo.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
STYLE_PROFILES = REPOSITORY_ROOT / "theme" / "StyleProfiles.js"
STYLE_LOADER = (
    REPOSITORY_ROOT / "tests" / "support" / "style_profiles_loader.js"
)

DARK_PALETTE = r"""
const dark = {
    surface: "#141218",
    surfaceContainerLowest: "#0f0d13",
    surfaceContainerLow: "#1d1b20",
    surfaceContainer: "#211f26",
    surfaceContainerHigh: "#2b2930",
    surfaceContainerHighest: "#36343b",
    fgSurface: "#e6e0e9",
    fgSurfaceVariant: "#cac4d0",
    outline: "#938f99",
    outlineVariant: "#49454f",
    primary: "#d0bcff",
    fgPrimary: "#381e72",
    secondary: "#ccc2dc",
    tertiary: "#efb8c8",
    error: "#f2b8b5",
    errorContainer: "#8c1d18",
    fgErrorContainer: "#f9dedc"
};
"""


def _run(script: str) -> dict:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    source = (
        '"use strict";\nconst S = require(__LOADER__)(__MODULE__);\n'
        + DARK_PALETTE
        + script
    ).replace("__MODULE__", json.dumps(str(STYLE_PROFILES))).replace(
        "__LOADER__", json.dumps(str(STYLE_LOADER))
    )
    result = subprocess.run(
        [node, "-e", source], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_palette_cache_reuses_isolates_and_invalidates_on_override_and_rice() -> None:
    data = _run(r"""
S.resetCacheStats();
const first = S.resolvePalette("neon", dark);
const second = S.resolvePalette("neon", dark);
const reuse = S.cacheStats();
const firstPrimary = first.primary;
const secondPrimary = second.primary;
const distinctObjects = first !== second;
first.primary = "#000000";
const isolated = S.resolvePalette("neon", dark);

const revBeforeOverride = S.cacheStats().revision;
S.setBuiltinOverrides({
    neon: { colors: { primary: "#123456", accent: "#123456" } }
});
const afterOverrideInvalidate = S.cacheStats();
const overridden = S.resolvePalette("neon", dark);
const overriddenAgain = S.resolvePalette("neon", dark);
const overrideStats = S.cacheStats();

const revBeforeReset = overrideStats.revision;
S.resetBuiltinOverride("neon");
const afterResetInvalidate = S.cacheStats();
const restored = S.resolvePalette("neon", dark);

S.setCustomProfiles([{
    id: "rice-cache",
    baseProfile: "neon",
    name: "Rice Cache",
    colors: { primary: "#112233" }
}]);
const riceOne = S.resolvePalette("rice-cache", dark);
const revBeforeRiceChange = S.cacheStats().revision;
S.setCustomProfiles([{
    id: "rice-cache",
    baseProfile: "neon",
    name: "Rice Cache",
    colors: { primary: "#445566" }
}]);
const afterRiceInvalidate = S.cacheStats();
const riceTwo = S.resolvePalette("rice-cache", dark);

process.stdout.write(JSON.stringify({
    firstPrimary,
    secondPrimary,
    distinctObjects,
    reuse,
    isolated: isolated.primary,
    revBeforeOverride,
    afterOverrideInvalidate,
    overridden: overridden.primary,
    overriddenAgainSame: overridden.primary === overriddenAgain.primary,
    overrideHits: overrideStats.paletteHits,
    overrideMisses: overrideStats.paletteMisses,
    revBeforeReset,
    afterResetInvalidate,
    restored: restored.primary,
    riceOne: riceOne.primary,
    revBeforeRiceChange,
    afterRiceInvalidate,
    riceTwo: riceTwo.primary
}));
""")
    assert data["firstPrimary"] == "#35f2ff"
    assert data["secondPrimary"] == "#35f2ff"
    assert data["distinctObjects"] is True
    reuse = data["reuse"]
    assert reuse["paletteHits"] == 1
    assert reuse["paletteMisses"] == 1
    assert reuse["paletteEntries"] == 1
    # Mutar la copia devuelta no envenena la entrada cacheada.
    assert data["isolated"] == "#35f2ff"

    # Un override de integrado invalida y pasa a usar los colores nuevos.
    assert data["afterOverrideInvalidate"]["revision"] == (
        data["revBeforeOverride"] + 1
    )
    assert data["afterOverrideInvalidate"]["paletteEntries"] == 0
    assert data["overridden"] == "#123456"
    assert data["overriddenAgainSame"] is True
    assert data["overrideHits"] >= 2
    # Restablecer el override vuelve al original de fábrica.
    assert data["afterResetInvalidate"]["revision"] == (
        data["revBeforeReset"] + 1
    )
    assert data["restored"].lower() == "#35f2ff"
    # Cambiar un rice invalida su resultado cacheado.
    assert data["riceOne"] == "#112233"
    assert data["afterRiceInvalidate"]["revision"] == (
        data["revBeforeRiceChange"] + 1
    )
    assert data["afterRiceInvalidate"]["paletteEntries"] == 0
    assert data["riceTwo"] == "#445566"


def test_surface_cache_reuses_deep_isolates_and_invalidates() -> None:
    data = _run(r"""
S.resetCacheStats();
// Dos clones separados con el mismo contenido (como varias instancias de
// StyledSurface en una tarjeta) comparten la entrada por contenido.
const cloneA = S.profile("neon");
const cloneB = S.profile("neon");
const one = S.resolveSurfaces(cloneA, dark);
const two = S.resolveSurfaces(cloneB, dark);
const objectReuse = S.cacheStats();
const sameBefore = JSON.stringify(one) === JSON.stringify(two);
const originalColor = one.card.color;
one.card.stops[0].color = "#000000";
one.card.border.width = 99;
one.card.halo = { mutated: true };
const afterMutation = S.resolveSurfaces(cloneB, dark);

// Cambiar el objeto borrador en memoria cambia la clave de contenido.
cloneA.paletteMode = "active";
const activeDraft = S.resolveSurfaces(cloneA, dark);

// resolveSurface usa su propia caché y también aísla la copia.
S.resetCacheStats();
const single = S.resolveSurface("kabuto", "card", dark);
const singleAgain = S.resolveSurface("kabuto", "card", dark);
const singleStats = S.cacheStats();
single.stops[0].color = "#123456";
const singleIsolated = S.resolveSurface("kabuto", "card", dark);

// Override de superficies de un integrado: invalida y aplica la receta nueva.
const beforeOverride = S.resolveSurfaces("recore", dark);
const revBefore = S.cacheStats().revision;
S.setBuiltinOverrides({
    recore: {
        surfaces: {
            card: {
                kind: "solid",
                opacity: 1,
                stops: [["#abcdef", 0]],
                border: { color: "outline", width: 0 },
                itemColor: "fgSurface"
            }
        }
    }
});
const overrideStats = S.cacheStats();
const afterOverride = S.resolveSurfaces("recore", dark);
S.resetBuiltinOverride("recore");
const afterReset = S.resolveSurfaces("recore", dark);

// Un rice nuevo y su actualización también invalidan sus superficies.
S.setCustomProfiles([{
    id: "rice-surf",
    baseProfile: "recore",
    name: "Rice Surf",
    surfaces: {
        card: {
            kind: "solid",
            opacity: 1,
            stops: [["#101010", 0]],
            border: { color: "outline", width: 0 },
            itemColor: "fgSurface"
        }
    }
}]);
const riceSurfacesOne = S.resolveSurfaces("rice-surf", dark);
const revBeforeRice = S.cacheStats().revision;
S.setCustomProfiles([{
    id: "rice-surf",
    baseProfile: "recore",
    name: "Rice Surf",
    surfaces: {
        card: {
            kind: "solid",
            opacity: 1,
            stops: [["#202020", 0]],
            border: { color: "outline", width: 0 },
            itemColor: "fgSurface"
        }
    }
}]);
const riceStats = S.cacheStats();
const riceSurfacesTwo = S.resolveSurfaces("rice-surf", dark);

process.stdout.write(JSON.stringify({
    objectReuse,
    sameBefore,
    isolated: afterMutation.card,
    neonOriginalColor: originalColor,
    activeCard: activeDraft.card,
    singleSame: singleIsolated.stops[0].color !== "#123456",
    singleStats: {
        hits: singleStats.surfaceHits,
        misses: singleStats.surfaceMisses
    },
    revBefore,
    overrideStats: {
        revision: overrideStats.revision,
        entries: overrideStats.surfacesEntries
    },
    overrideColor: afterOverride.card.stops[0].color,
    resetColor: afterReset.card.stops[0].color.toLowerCase(),
    beforeOverridePrimary: beforeOverride.card.color,
    riceOne: riceSurfacesOne.card.stops[0].color,
    revBeforeRice,
    riceStats: {
        revision: riceStats.revision,
        entries: riceStats.surfacesEntries
    },
    riceTwo: riceSurfacesTwo.card.stops[0].color
}));
""")
    assert data["objectReuse"]["surfacesHits"] == 1
    assert data["objectReuse"]["surfacesMisses"] == 1
    assert data["objectReuse"]["surfacesEntries"] == 1
    assert data["sameBefore"] is True
    # La mutación anidada de la primera copia no afecta a la siguiente.
    assert data["isolated"]["stops"][0]["color"] == (
        data["neonOriginalColor"].lower()
    )
    assert data["isolated"]["border"]["width"] != 99
    assert "halo" not in data["isolated"]
    # El modo de paleta del objeto forma parte de la clave.
    assert data["activeCard"]["color"] != data["neonOriginalColor"]
    assert data["singleStats"] == {"hits": 1, "misses": 1}
    assert data["singleSame"] is True

    assert data["overrideStats"]["revision"] == data["revBefore"] + 1
    assert data["overrideStats"]["entries"] == 0
    assert data["overrideColor"].lower() == "#abcdef"
    assert data["resetColor"] != "#abcdef"
    assert data["resetColor"] == data["beforeOverridePrimary"].lower()

    assert data["riceOne"] == "#101010"
    assert data["riceStats"]["revision"] == data["revBeforeRice"] + 1
    assert data["riceStats"]["entries"] == 0
    assert data["riceTwo"] == "#202020"


def test_cache_uses_canonical_ids_and_validates_legacy_aliases() -> None:
    data = _run(r"""
S.resetCacheStats();
const withAlias = S.resolvePalette("ryoku-lithic", dark);
const withCanonical = S.resolvePalette("  LITHIC ", dark);
const stats = S.cacheStats();
const surfacesAlias = S.resolveSurfaces("ryoku-lithic", dark);
const surfacesCanonical = S.resolveSurfaces("LITHIC", dark);
const surfaceStats = S.cacheStats();
process.stdout.write(JSON.stringify({
    samePalette: withAlias.primary === withCanonical.primary,
    paletteHits: stats.paletteHits,
    paletteMisses: stats.paletteMisses,
    sameSurfaces: JSON.stringify(surfacesAlias) === JSON.stringify(surfacesCanonical),
    surfacesHits: surfaceStats.surfacesHits,
    surfacesMisses: surfaceStats.surfacesMisses
}));
""")
    assert data["samePalette"] is True
    assert data["paletteHits"] == 1
    assert data["paletteMisses"] == 1
    assert data["sameSurfaces"] is True
    # resolveSurfaces("ryoku-lithic") y ("LITHIC") comparten id canónico.
    assert data["surfacesHits"] == 1
    assert data["surfacesMisses"] == 1
