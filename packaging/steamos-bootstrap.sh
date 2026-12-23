#!/usr/bin/env bash
# Bootstrap de Caparazón Shell para SteamOS — todo en espacio de usuario.
#
# SteamOS tiene la raíz en solo lectura (`/usr` se reescribe en cada
# actualización): cualquier paquete de pacman ahí desaparece. Este script
# deja el runtime completo dentro de $HOME, que sí persiste:
#
#   quickshell  -> ~/.local/bin/quickshell        (compilado desde upstream)
#   matugen     -> ~/.local/bin/matugen           (tarball oficial x86_64)
#   módulos QML -> ~/.local/lib/qt6/qml/          (solo si el sistema no los trae)
#
# Nunca desactiva steamos-readonly ni ejecuta pacman sobre /usr. Si algo
# falla (sin red, sin compilador...), avisa con el remedio exacto y sale 0:
# install.sh continúa y la shell queda instalada; arrancará en cuanto
# quickshell exista en el PATH.
#
# Variables:
#   CAPARAZON_STEAMOS_BOOTSTRAP=0   desactiva este bootstrap (solo avisa)
#   CAPARAZON_QUICKSHELL_REF=v0.3.2 rama/tag de Quickshell a compilar
#   CAPARAZON_MATUGEN_VERSION=      versión de matugen (vacío = latest)
set -u

STEAMOS_USER_BIN="${HOME}/.local/bin"
STEAMOS_USER_LIB="${HOME}/.local/lib"
STEAMOS_SRC_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/caparazon-build"
STEAMOS_QML_DIR="${STEAMOS_USER_LIB}/qt6/qml"
QUICKSHELL_REPO="https://github.com/quickshell-mirror/quickshell"
QUICKSHELL_REF="${CAPARAZON_QUICKSHELL_REF:-v0.3.2}"
MATUGEN_REPO="InioX/matugen"
MATUGEN_VERSION="${CAPARAZON_MATUGEN_VERSION:-}"

steamos_log() { printf '[caparazon/steamos] %s\n' "$*"; }
steamos_warn() { printf '[caparazon/steamos] aviso: %s\n' "$*" >&2; }

# --- Quickshell: descargar y compilar a ~/.local si falta ------------------
steamos_quickshell() {
    if command -v quickshell >/dev/null 2>&1; then
        steamos_log "quickshell presente: $(command -v quickshell)"
        return 0
    fi
    steamos_log "quickshell no está en el PATH: lo compilo en $STEAMOS_USER_BIN (sin tocar /usr)…"
    if ! command -v git >/dev/null 2>&1; then
        steamos_warn "falta git para descargar Quickshell. Instálalo en modo usuario o define PATH."
        return 1
    fi
    if ! command -v cmake >/dev/null 2>&1 || ! command -v ninja >/dev/null 2>&1; then
        steamos_warn "faltan cmake/ninja para compilar Quickshell. En SteamOS vienen con el"
        steamos_warn "toolchain de desarrollo; si no están, compílalos igual que Quickshell"
        steamos_warn "(prefijo ~/.local) o instala un Quickshell precompilado manualmente."
        return 1
    fi
    local src="$STEAMOS_SRC_DIR/quickshell"
    mkdir -p "$STEAMOS_SRC_DIR" "$STEAMOS_USER_BIN"
    if [ -d "$src/.git" ]; then
        git -C "$src" fetch --depth 1 origin "tag" "$QUICKSHELL_REF" >/dev/null 2>&1 \
            || git -C "$src" pull --ff-only >/dev/null 2>&1 || true
        git -C "$src" checkout -q "$QUICKSHELL_REF" 2>/dev/null || true
    else
        git clone --depth 1 --branch "$QUICKSHELL_REF" "$QUICKSHELL_REPO" "$src" \
            || { steamos_warn "no pude clonar Quickshell (¿sin red?). Reintenta con conexión."; return 1; }
    fi
    # Quickshell exige recompilar contra cada Qt: si SteamOS trae otra Qt, la
    # compilación desde upstream es la única vía segura.
    local build="$src/build"
    rm -rf "$build"
    cmake -S "$src" -B "$build" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$HOME/.local" \
        -DCRASH_HANDLER=OFF \
        >/dev/null 2>&1 \
        || { steamos_warn "cmake de Quickshell falló: revisa qt6-base/qt6-declarative de desarrollo."; return 1; }
    ninja -C "$build" >/dev/null 2>&1 \
        || { steamos_warn "la compilación de Quickshell falló (log: ninja -C $build). Si es un ABI de Qt,"; steamos_warn "recompila tras la actualización de SteamOS: vuelve a ejecutar este instalador."; return 1; }
    cmake --install "$build" >/dev/null 2>&1 \
        || { steamos_warn "no pude instalar Quickshell en $HOME/.local."; return 1; }
    command -v quickshell >/dev/null 2>&1 \
        && steamos_log "quickshell listo: $(command -v quickshell)" \
        || { steamos_warn "quickshell compiló pero no está en el PATH: añade ~/.local/bin a tu PATH."; return 1; }
}

# --- matugen: tarball oficial x86_64 a ~/.local/bin si falta ----------------
steamos_matugen() {
    if command -v matugen >/dev/null 2>&1; then
        steamos_log "matugen presente: $(command -v matugen)"
        return 0
    fi
    steamos_log "matugen no está en el PATH: descargo el tarball oficial a $STEAMOS_USER_BIN…"
    command -v curl >/dev/null 2>&1 || { steamos_warn "falta curl para descargar matugen."; return 1; }
    local version="$MATUGEN_VERSION" url=""
    if [ -z "$version" ]; then
        version="$(curl -fsSL "https://api.github.com/repos/$MATUGEN_REPO/releases/latest" 2>/dev/null \
            | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p' | head -n1 || true)"
    fi
    [ -n "$version" ] || { steamos_warn "no pude saber la última versión de matugen (¿sin red?)."; return 1; }
    url="https://github.com/$MATUGEN_REPO/releases/download/v${version}/matugen-${version}-x86_64.tar.gz"
    local tmp
    tmp="$(mktemp -d)"
    if ! curl -fsSL "$url" -o "$tmp/matugen.tar.gz" 2>/dev/null; then
        steamos_warn "falló la descarga de matugen $version desde $url."
        rm -rf "$tmp"; return 1
    fi
    mkdir -p "$STEAMOS_USER_BIN"
    if ! tar -xzf "$tmp/matugen.tar.gz" -C "$tmp" 2>/dev/null; then
        steamos_warn "el tarball de matugen no se pudo descomprimir."
        rm -rf "$tmp"; return 1
    fi
    local bin
    bin="$(find "$tmp" -maxdepth 3 -type f -name matugen | head -n1 || true)"
    if [ -z "$bin" ]; then
        steamos_warn "el tarball no contiene un binario «matugen» reconocible."
        rm -rf "$tmp"; return 1
    fi
    install -m755 "$bin" "$STEAMOS_USER_BIN/matugen" || { rm -rf "$tmp"; return 1; }
    rm -rf "$tmp"
    steamos_log "matugen $version instalado en $STEAMOS_USER_BIN/matugen"
}

# --- Módulos QML de Qt6 en usuario si el sistema no los trae ----------------
steamos_qml_modules() {
    local have=0 mod
    for mod in QtQuick/Effects QtQuick/Layouts QtQuick/Shapes; do
        if [ -d "/usr/lib/qt6/qml/$mod" ] || [ -d "$STEAMOS_QML_DIR/$mod" ]; then
            have=1
        fi
    done
    [ "$have" = "1" ] && return 0
    steamos_warn "los módulos QML QtQuick (Effects/Layouts/Shapes) no están en /usr/lib/qt6/qml."
    steamos_warn "Copia esas tres carpetas a $STEAMOS_QML_DIR desde un sistema con el mismo Qt"
    steamos_warn "o compílalas: sin ellas el dock y las sombras no renderizan."
    return 1
}

# --- PATH: ~/.local/bin primero (el servicio de usuario ya lo pone delante) -
steamos_ensure_path() {
    case ":$PATH:" in
        *":$STEAMOS_USER_BIN:"*) ;;
        *) export PATH="$STEAMOS_USER_BIN:$PATH"
           steamos_log "PATH actualizado en esta sesión: $STEAMOS_USER_BIN va primero." ;;
    esac
}

# Punto de entrada: lo llama ensure_dependencies() de packaging/install-deps.sh
# solo en familia steamos. Nunca devuelve error fatal: install.sh continúa.
steamos_bootstrap() {
    if [ "${CAPARAZON_STEAMOS_BOOTSTRAP:-1}" = "0" ]; then
        steamos_warn "CAPARAZON_STEAMOS_BOOTSTRAP=0: salto el bootstrap de usuario (solo aviso)."
        return 0
    fi
    steamos_log "SteamOS: dejo todo el runtime en tu espacio de usuario (persistente);"
    steamos_log "no toco /usr ni desactivo steamos-readonly."
    steamos_ensure_path
    steamos_quickshell || true
    steamos_matugen || true
    steamos_qml_modules || true
    # Resumen final: qué quedó y qué falta, sin alarmar.
    if command -v quickshell >/dev/null 2>&1; then
        steamos_log "quickshell OK — la shell podrá arrancar."
    else
        steamos_warn "quickshell sigue sin estar en el PATH: la shell se instala igual y"
        steamos_warn "arrancará en cuanto compiles Quickshell a ~/.local (ver README §7.8)."
    fi
    return 0
}
