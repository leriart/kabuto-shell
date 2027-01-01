#!/bin/sh
# Compila el bundle de Kani (https://github.com/leriart/kani) desde un
# checkout externo, con su propio Qt, en espacio de usuario y sin sudo.
# Kabuto ya no vendoriza el árbol de Kani: este wrapper solo localiza el
# checkout y delega en su scripts/bundle.sh. Deja el tarball y su sha256 en
# el directorio de salida, listo para packaging/user-bootstrap.sh.
#
#   scripts/build-kani.sh [OUT_DIR]
#
# Árbol de Kani (primer scripts/bundle.sh válido que se encuentre):
#   KANI_REPO_DIR, ../kani junto a este repo, ~/.local/src/kani,
#   $XDG_CACHE_HOME/kabuto/kani-src (o ~/.cache/kabuto/kani-src). Si no hay
#   ninguno y KANI_GIT_URL está definida, clona ahí la rama por defecto
#   (sin rama: la del repo remoto) con git --depth 1.
#
# QT_DIR: build oficial de Qt (>= 6.12) con headers privados, p. ej. el
# descargado con aqtinstall en ~/.local/opt/kabuto-kani-toolchain/qt.
# Si no se define, se busca en el toolchain de usuario habitual y por ultimo
# en el PATH (qmake6/qmake). Requiere cargo, cmake >= 3.30, meson, ninja,
# git, patchelf, jq, clang, lld, wayland-scanner y wayland-protocols.
#
# KANI_TARGET_CPU: tuning de CPU del bundle (lo propaga bundle.sh, ver alli).
# Por defecto x86-64-v3 (Steam Deck y maquinas modernas); con "generic" se omite
# el flag (build portable). Ej.: KANI_TARGET_CPU=generic scripts/build-kani.sh
set -eu
repo="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
out="${1:-$repo/dist}"
mkdir -p "$out"

# --- Localiza el árbol de Kani ------------------------------------------------
kani_dir="${KANI_REPO_DIR:-}"
cache_src="${XDG_CACHE_HOME:-$HOME/.cache}/kabuto/kani-src"
if [ -z "$kani_dir" ] || [ ! -x "$kani_dir/scripts/bundle.sh" ]; then
    for cand in "$repo/../kani" "$HOME/.local/src/kani" "$cache_src"; do
        if [ -x "$cand/scripts/bundle.sh" ]; then
            kani_dir="$cand"
            break
        fi
    done
fi
if [ -z "$kani_dir" ] || [ ! -x "$kani_dir/scripts/bundle.sh" ]; then
    if [ -n "${KANI_GIT_URL:-}" ] && command -v git >/dev/null 2>&1; then
        mkdir -p "$(dirname "$cache_src")"
        echo "build-kani: clono Kani desde $KANI_GIT_URL en $cache_src"
        git clone --depth 1 "$KANI_GIT_URL" "$cache_src"
        kani_dir="$cache_src"
    fi
fi
if [ -z "$kani_dir" ] || [ ! -x "$kani_dir/scripts/bundle.sh" ]; then
    echo "build-kani: no encuentro un checkout de Kani (scripts/bundle.sh)." >&2
    echo "  Define KANI_REPO_DIR=/ruta/a/kani, clona https://github.com/leriart/kani" >&2
    echo "  en ../kani junto a este repo o en ~/.local/src/kani, o define" >&2
    echo "  KANI_GIT_URL=https://github.com/leriart/kani.git para clonar en $cache_src" >&2
    exit 1
fi

# --- Qt 6 + qsb (igual que antes) ---------------------------------------------
qt_dir="${QT_DIR:-}"
if [ -z "$qt_dir" ]; then
    tc="$HOME/.local/opt/kabuto-kani-toolchain/qt"
    if [ -d "$tc" ]; then
        qt_dir="$(find "$tc" -maxdepth 3 -name qmake -o -maxdepth 3 -name qmake6 2>/dev/null | head -n1)"
        [ -n "$qt_dir" ] && qt_dir="$(dirname "$(dirname "$qt_dir")")"
    fi
fi
if [ -z "$qt_dir" ]; then
    for q in qmake6 qmake; do
        if command -v "$q" >/dev/null 2>&1; then
            qt_dir="$(dirname "$(dirname "$(command -v "$q")")")"
            break
        fi
    done
fi
[ -n "$qt_dir" ] && { [ -x "$qt_dir/bin/qmake" ] || [ -x "$qt_dir/bin/qmake6" ]; } || {
    echo "build-kani: no encuentro Qt (define QT_DIR=<qt> o instala aqtinstall)" >&2
    exit 1
}
# Validación temprana: qmake sin sufijo puede ser Qt 5 (Arch lo instala así)
# y el fallo de qt-build-utils por dentro de cargo ("Could not find a prl
# path for Qt module: Multimedia") era críptico. Kani necesita Qt 6.
qmake_check="$qt_dir/bin/qmake"
[ -x "$qt_dir/bin/qmake6" ] && qmake_check="$qt_dir/bin/qmake6"
case "$("$qmake_check" -query QT_VERSION 2>/dev/null)" in
    6.*) ;;
    *) echo "build-kani: $qmake_check no es un Qt 6 (QT_DIR=$qt_dir)" >&2; exit 1 ;;
esac

# qsb (Qt Shader Tools) lo invoca quickshell-widgets/build.rs; en Arch vive
# en /usr/lib/qt6/bin, fuera del PATH habitual.
if ! command -v qsb >/dev/null 2>&1; then
    for qsb_dir in /usr/lib/qt6/bin /usr/lib/qt/bin; do
        if [ -x "$qsb_dir/qsb" ]; then
            PATH="$qsb_dir:$PATH"
            export PATH
            break
        fi
    done
fi

echo "build-kani: Kani en $kani_dir"
echo "build-kani: Qt en $qt_dir"
echo "build-kani: salida en $out"
sh "$kani_dir/scripts/bundle.sh" "$qt_dir" "$out"
