#!/usr/bin/env bash
# Bootstrap de Kabuto Shell en espacio de usuario — para sistemas
# inmutables (SteamOS, Bazzite/Fedora Atomic, NixOS) o sin paquete del
# gestor para quickshell/matugen. Todo el runtime queda en $HOME, que
# persiste tras actualizar el sistema:
#
#   quickshell  -> ~/.local/bin/quickshell        (paquete, contenedor o compilado)
#   matugen     -> ~/.local/bin/matugen           (paquete, tarball oficial o cargo)
#   módulos QML -> ~/.local/lib/qt6/qml/          (Quickshell y módulos de usuario)
#   go          -> ~/.local/bin/go o perfil nix   (para compilar el backend)
#
# Nunca desactiva steamos-readonly ni ejecuta pacman/dnf sobre /usr.
# En Bazzite usa primero Homebrew (preinstalado en /home/linuxbrew);
# en SteamOS instala Homebrew en ~/.linuxbrew si no está; como último
# recurso compila Quickshell con cmake a ~/.local.
#
# Variables:
#   KABUTO_USER_BOOTSTRAP=0    desactiva este bootstrap (solo avisa)
#   KABUTO_QUICKSHELL_REF=v0.3.2 rama/tag de Quickshell a compilar
#   KABUTO_MATUGEN_VERSION=    versión de matugen (vacío = latest)
#   KABUTO_RUNTIME=            kani (defecto) | quickshell (escape C++)
#   KABUTO_KANI_TARBALL=       bundle local de Kani (+ .sha256 hermano)
#   KABUTO_KANI_URL=           URL del release de Kani (vacío = canónica)
#   KABUTO_KANI_SHA256=        sha256 esperado del bundle de Kani
#   KABUTO_QSRS_VERSION=       versión de Kani (defecto 0.1.29)
#   KANI_REPO_DIR=             checkout de Kani para compilar desde fuente
set -u

# Instalador de cava real en usuario (usado por el runtime de SteamOS y
# disponible como fallback de compilacion si el paquete no se pudo extraer).
BOOTSTRAP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$BOOTSTRAP_DIR/user-cava.sh" 2>/dev/null || true
# Runtime de SteamOS (paquetes del propio repo extraidos en ~/.local).
# shellcheck source=/dev/null
source "$BOOTSTRAP_DIR/steamos-runtime.sh" 2>/dev/null || true

USER_BIN="${XDG_BIN_HOME:-$HOME/.local/bin}"
USER_DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
USER_LIB="${HOME}/.local/lib"
if [ -n "${XDG_BIN_HOME:-}" ]; then
    USER_PREFIX="$(dirname "$USER_BIN")"
else
    USER_PREFIX="$HOME/.local"
fi
USER_SRC_DIR="${USER_DATA}/kabuto-build"
USER_QML_DIR="${USER_LIB}/qt6/qml"
USER_QS_PREFIX="${USER_PREFIX}/opt/kabuto-quickshell"
# Runtime Kani (proyecto aparte en https://github.com/leriart/kani):
# prefijo propio porque ~/.local/bin/qs ya es symlink a quickshell C++.
USER_QSRS_PREFIX="${USER_PREFIX}/opt/kabuto-kani"
QUICKSHELL_REPO="https://github.com/quickshell-mirror/quickshell"
QUICKSHELL_REF="${KABUTO_QUICKSHELL_REF:-v0.3.2}"
MATUGEN_REPO="InioX/matugen"
MATUGEN_VERSION="${KABUTO_MATUGEN_VERSION:-}"

user_log() { printf '[kabuto/user] %s\n' "$*"; }
user_warn() { printf '[kabuto/user] aviso: %s\n' "$*" >&2; }

# --- Homebrew ---------------------------------------------------------------
# Bazzite trae brew en /home/linuxbrew/.linuxbrew; SteamOS no trae nada y
# el sitio oficial lo instala en ~/.linuxbrew sin sudo.
brew_prefix() {
    if command -v brew >/dev/null 2>&1; then
        brew --prefix 2>/dev/null && return 0
    fi
    for prefix in /home/linuxbrew/.linuxbrew "$HOME/.linuxbrew"; do
        if [ -x "$prefix/bin/brew" ]; then
            printf '%s\n' "$prefix"
            return 0
        fi
    done
    return 1
}

ensure_brew() {
    local prefix
    prefix="$(brew_prefix || true)"
    [ -n "$prefix" ] && export PATH="$prefix/bin:$PATH" && return 0
    # SteamOS (y otros inmutables sin brew): instalación oficial en ~/.local.
    if [ "$DISTRO_FAMILY" = "steamos" ] || [ "$DISTRO_FAMILY" = "bazzite" ]; then
        user_log "instalo Homebrew en ~/.linuxbrew (sin sudo, persiste)…"
        if command -v curl >/dev/null 2>&1 && command -v bash >/dev/null 2>&1; then
            NONINTERACTIVE=1 bash -c \
                "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" \
                >/dev/null 2>&1 || true
            prefix="$(brew_prefix || true)"
            [ -n "$prefix" ] && export PATH="$prefix/bin:$PATH" && return 0
        fi
        user_warn "no pude instalar Homebrew; sigo con la ruta de compilación."
        return 1
    fi
    return 1
}

brew_install() {  # brew_install <formula>
    if command -v brew >/dev/null 2>&1; then
        brew install -q "$1" >/dev/null 2>&1 && return 0
        user_warn "brew install $1 falló; prueba a mano: brew install $1"
    fi
    return 1
}

# --- Privilegios y dependencias de compilación ------------------------------
user_priv() {
    if [ "$(id -u)" = "0" ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    elif command -v doas >/dev/null 2>&1; then
        doas "$@"
    else
        return 1
    fi
}

user_system_mutable() {
    [ "${DISTRO_IMMUTABLE:-0}" = "1" ] && return 1
    case "${DISTRO_FAMILY:-unknown}" in
        steamos|bazzite|nixos) return 1 ;;
    esac
    if [ -e /run/ostree-booted ] || [ -e /ostree ] \
        || command -v rpm-ostree >/dev/null 2>&1; then
        return 1
    fi
    return 0
}

user_install_pkg_list() {
    local manager="$1"
    shift
    local pkg
    case "$manager" in
        apt)
            command -v apt-get >/dev/null 2>&1 || return 1
            user_priv apt-get update -y >/dev/null 2>&1 || true
            if ! user_priv env DEBIAN_FRONTEND=noninteractive \
                    apt-get install -y --no-install-recommends "$@" >/dev/null 2>&1; then
                for pkg in "$@"; do
                    user_priv apt-get install -y --no-install-recommends "$pkg" \
                        >/dev/null 2>&1 || true
                done
            fi ;;
        dnf)
            command -v dnf >/dev/null 2>&1 || return 1
            for pkg in "$@"; do
                user_priv dnf install -y "$pkg" >/dev/null 2>&1 || true
            done ;;
        pacman)
            command -v pacman >/dev/null 2>&1 || return 1
            user_priv pacman -Sy --noconfirm --needed "$@" >/dev/null 2>&1 \
                || { for pkg in "$@"; do
                        user_priv pacman -S --noconfirm --needed "$pkg" >/dev/null 2>&1 || true
                    done; } ;;
        zypper)
            command -v zypper >/dev/null 2>&1 || return 1
            for pkg in "$@"; do
                user_priv zypper --non-interactive install "$pkg" >/dev/null 2>&1 || true
            done ;;
        apk)
            command -v apk >/dev/null 2>&1 || return 1
            for pkg in "$@"; do
                user_priv apk add --no-cache "$pkg" >/dev/null 2>&1 || true
            done ;;
        emerge)
            command -v emerge >/dev/null 2>&1 || return 1
            for pkg in "$@"; do
                user_priv emerge --ask=n "$pkg" >/dev/null 2>&1 || true
            done ;;
        xbps)
            command -v xbps-install >/dev/null 2>&1 || return 1
            for pkg in "$@"; do
                user_priv xbps-install -Sy "$pkg" >/dev/null 2>&1 || true
            done ;;
        *) return 1 ;;
    esac
    return 0
}

# Instala las cabeceras y herramientas necesarias para compilar Quickshell
# cuando el paquete de la distro no existe o no es compatible (por ejemplo
# Debian 13 con Qt 6.8). Nunca toca sistemas inmutables.
user_install_quickshell_build_deps() {
    if ! user_system_mutable; then
        user_warn "sistema inmutable: no instalo cabeceras de compilación en el sistema."
        return 1
    fi
    if [ "${KABUTO_USER_BUILD_DEPS:-1}" = "0" ]; then
        user_warn "KABUTO_USER_BUILD_DEPS=0: no instalo dependencias de compilación."
        return 1
    fi
    local -a pkgs=()
    local manager=""
    case "${DISTRO_FAMILY:-unknown}" in
        debian)
            manager="apt"
            pkgs=(build-essential cmake ninja-build pkg-config git \
                qt6-base-dev qt6-base-dev-tools qt6-declarative-dev \
                qt6-declarative-dev-tools qt6-declarative-private-dev \
                qt6-wayland-dev qt6-wayland-dev-tools \
                qt6-wayland-private-dev qt6-shadertools-dev \
                qt6-svg-dev libwayland-dev libwayland-bin wayland-protocols \
                libpipewire-0.3-dev libjemalloc-dev libcli11-dev spirv-tools) ;;
        fedora)
            manager="dnf"
            pkgs=(gcc-c++ make cmake ninja-build pkgconf-pkg-config git \
                qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtwayland-devel \
                qt6-qtshadertools-devel qt6-qtsvg-devel wayland-devel \
                wayland-protocols-devel pipewire-devel jemalloc-devel \
                cli11-devel spirv-tools) ;;
        arch)
            manager="pacman"
            pkgs=(base-devel cmake ninja pkgconf git qt6-base qt6-declarative \
                qt6-wayland qt6-shadertools qt6-svg wayland wayland-protocols \
                pipewire jemalloc cli11 spirv-tools) ;;
        opensuse)
            manager="zypper"
            pkgs=(gcc gcc-c++ make cmake ninja pkgconf-pkg-config git \
                qt6-base-devel qt6-declarative-devel qt6-declarative-private-devel \
                qt6-wayland-devel qt6-wayland-private-devel qt6-shadertools-devel \
                qt6-svg-devel wayland-devel wayland-protocols-devel pipewire-devel \
                jemalloc-devel cli11-devel spirv-tools) ;;
        alpine)
            manager="apk"
            pkgs=(build-base cmake ninja pkgconf git qt6-qtbase-dev \
                qt6-qtdeclarative-dev qt6-qtwayland-dev qt6-qtshadertools-dev \
                qt6-qtsvg-dev wayland-dev wayland-protocols pipewire-dev \
                jemalloc-dev cli11-dev spirv-tools cargo) ;;
        gentoo)
            manager="emerge"
            pkgs=(dev-build/cmake dev-build/ninja dev-vcs/git dev-qt/qtbase \
                dev-qt/qtdeclarative dev-qt/qtwayland dev-qt/qtshadertools \
                dev-qt/qtsvg dev-libs/wayland dev-libs/wayland-protocols \
                media-video/pipewire dev-libs/jemalloc dev-cpp/cli11 \
                dev-util/spirv-tools) ;;
        void)
            manager="xbps"
            pkgs=(base-devel cmake ninja pkgconf git qt6-base qt6-declarative \
                qt6-wayland qt6-shadertools qt6-svg wayland wayland-protocols \
                pipewire jemalloc cli11 spirv-tools) ;;
        *)
            user_warn "familia '${DISTRO_FAMILY:-unknown}' sin mapa de compilación; continúo."
            return 1 ;;
    esac
    user_log "instalando dependencias de compilación de Quickshell (${DISTRO_FAMILY})…"
    user_install_pkg_list "$manager" "${pkgs[@]}" || {
        user_warn "no pude instalar todas las dependencias de compilación; revisa el gestor de paquetes."
        return 1
    }
    return 0
}

user_qt6_version() {
    local version="" candidate
    for candidate in qmake6 /usr/lib/qt6/bin/qmake6 /usr/lib64/qt6/bin/qmake6 \
        /usr/lib/x86_64-linux-gnu/qt6/bin/qmake6 \
        /usr/lib/aarch64-linux-gnu/qt6/bin/qmake6; do
        if command -v "$candidate" >/dev/null 2>&1 || [ -x "$candidate" ]; then
            version="$("$candidate" -query QT_VERSION 2>/dev/null || true)"
            [ -n "$version" ] && break
        fi
    done
    if [ -z "$version" ] && command -v pkg-config >/dev/null 2>&1; then
        version="$(pkg-config --modversion Qt6Core 2>/dev/null || true)"
    fi
    if [ -z "$version" ] && command -v dpkg-query >/dev/null 2>&1; then
        local pkg raw
        for pkg in libqt6core6t64 libqt6core6; do
            raw="$(dpkg-query -W -f='${Version}' "$pkg" 2>/dev/null || true)"
            case "$raw" in
                [0-9]*)
                    version="${raw%%+*}"
                    version="${version%%-*}"
                    break ;;
            esac
        done
    fi
    printf '%s\n' "$version"
}

# --- Runtime Kani: motor por defecto, proyecto aparte ---------------------
# Kani (https://github.com/leriart/kani) es un proyecto independiente; Kabuto
# lo consume por release publicado y lo instala en su prefijo propio
# ($USER_QSRS_PREFIX), NUNCA como `qs`/`kani` en el PATH, para no reemplazar
# el quickshell del sistema. Al desinstalar Kabuto ese prefijo se borra.
# Solo se invoca con el runtime por defecto (kani) o KABUTO_RUNTIME=kani;
# KABUTO_RUNTIME=quickshell mantiene el flujo C++ intacto.
# Orden de origen del bundle:
#   1. KABUTO_KANI_TARBALL=/ruta/kani-<ver>-x86_64.tar.gz (+ .sha256 o
#      KABUTO_KANI_SHA256)
#   2. dist/kani-<ver>-x86_64.tar.gz del repo (deja de existir en
#      instalaciones limpias; sigue funcionando como caché local)
#   3. release publicado en GitHub: KABUTO_KANI_URL o la canónica
#      https://github.com/leriart/kani/releases/download/v<ver>/kani-<ver>-<arch>.tar.gz
#      con verificación sha256 (KABUTO_KANI_SHA256 o .sha256 hermano)
#   4. compilación desde un checkout de Kani (KANI_REPO_DIR,
#      ~/.local/src/kani o ../kani junto al repo de Kabuto) con su
#      scripts/bundle.sh si hay cargo y Qt (QT_DIR o el toolchain de
#      ~/.local/opt/kabuto-kani-toolchain/qt)
# Sin bundle ni red se avisa y el lanzador cae a quickshell.
QSRS_VERSION="${KABUTO_QSRS_VERSION:-0.1.29}"
# URL canónica del release de Kani; KABUTO_KANI_URL la sobreescribe.
KANI_RELEASE_BASE="https://github.com/leriart/kani/releases/download"

# Versión de Kani ya instalada en el prefijo (vacío si no se puede leer).
# El bundle la declara en SOURCES («kani 0.1.29 for x86_64…»); si falta, se
# busca en el binario. Sin esto, un prefijo viejo (p. ej. 0.1.25 sin las
# máscaras táctiles reaplicadas a escala) se quedaba como «presente» aunque
# QSRS_VERSION subiera y el toque dejaba de funcionar.
kani_installed_version() {
    local prefix="${1:-$USER_QSRS_PREFIX}"
    if [ -r "$prefix/SOURCES" ]; then
        sed -n 's/^kani \([0-9][0-9.]*\).*/\1/p' "$prefix/SOURCES" \
            | head -n 1
        return 0
    fi
    if [ -x "$prefix/bin/qs" ]; then
        grep -a -o "kani [0-9][0-9.]*" "$prefix/bin/qs" 2>/dev/null \
            | head -n 1 | sed 's/^kani //'
    fi
}
user_qs_rs() {
    if [ -x "$USER_QSRS_PREFIX/bin/qs" ]; then
        local installed
        installed="$(kani_installed_version)"
        if [ "$installed" = "$QSRS_VERSION" ]; then
            user_log "Kani $QSRS_VERSION presente: $USER_QSRS_PREFIX/bin/qs"
            return 0
        fi
        user_log "Kani instalado ${installed:-desconocido} ≠ $QSRS_VERSION: actualizando $USER_QSRS_PREFIX…"
    fi
    # Nada de `command -v kani|qs`: un binario suelto en el PATH no es el
    # bundle verificado de Kani; se instala el nuestro en su prefijo.
    local arch
    arch="$(uname -m)"
    case "$arch" in
        x86_64|amd64) arch="x86_64" ;;
        *) user_warn "Kani precompilado solo para x86_64 (tu arch: $arch); uso quickshell."
           return 1 ;;
    esac
    local repo_root=""
    repo_root="$(CDPATH= cd -- "$BOOTSTRAP_DIR/.." 2>/dev/null && pwd || true)"
    local tarball="${KABUTO_KANI_TARBALL:-}"
    local tmpdl=""
    tmpdl="$(mktemp -d 2>/dev/null || true)"
    # 2) dist/ local del repo (caché en esta máquina; en instalaciones
    #    limpias no existe y se salta al paso 3).
    if [ -z "$tarball" ] && [ -n "$repo_root" ]; then
        local dist="$repo_root/dist/kani-${QSRS_VERSION}-${arch}.tar.gz"
        [ -f "$dist" ] && tarball="$dist"
    fi
    # 3) Release publicado en GitHub (por defecto la URL canónica).
    if [ -z "$tarball" ]; then
        local release_url="${KABUTO_KANI_URL:-$KANI_RELEASE_BASE/v${QSRS_VERSION}/kani-${QSRS_VERSION}-${arch}.tar.gz}"
        local dl="$tmpdl/kani-${QSRS_VERSION}-${arch}.tar.gz"
        local dl_ok=0
        if command -v curl >/dev/null 2>&1; then
            curl -fsSL "$release_url" -o "$dl" 2>/dev/null && dl_ok=1
        elif command -v wget >/dev/null 2>&1; then
            wget -q -O "$dl" "$release_url" 2>/dev/null && dl_ok=1
        fi
        if [ "$dl_ok" = "1" ] && [ -f "$dl" ]; then
            tarball="$dl"
            # .sha256 hermano del release (si KABUTO_KANI_SHA256 no manda,
            # la verificación posterior lo usa sin tocar la lógica).
            if [ -z "${KABUTO_KANI_SHA256:-}" ]; then
                local sha_url="${release_url}.sha256" sha_dl="$dl.sha256" sha_ok=0
                if command -v curl >/dev/null 2>&1; then
                    curl -fsSL "$sha_url" -o "$sha_dl" 2>/dev/null && sha_ok=1
                elif command -v wget >/dev/null 2>&1; then
                    wget -q -O "$sha_dl" "$sha_url" 2>/dev/null && sha_ok=1
                fi
                [ "$sha_ok" != "1" ] && rm -f "$sha_dl"
            fi
        else
            user_warn "no pude descargar el release de Kani ($release_url); pruebo a compilar o uso quickshell."
            rm -f "$dl" "$dl.sha256" 2>/dev/null || true
        fi
    fi
    # 4) Compilar desde un checkout de Kani, si existe uno.
    if [ -z "$tarball" ]; then
        local kani_src=""
        for cand in "${KANI_REPO_DIR:-}" "$HOME/.local/src/kani" \
            ${repo_root:+"$repo_root/../kani"}; do
            [ -n "$cand" ] && [ -x "$cand/scripts/bundle.sh" ] && { kani_src="$cand"; break; }
        done
        if [ -n "$kani_src" ] && [ -n "$repo_root" ] \
            && [ -x "$repo_root/scripts/build-kani.sh" ]; then
            local qt_guess="${QT_DIR:-$HOME/.local/opt/kabuto-kani-toolchain/qt}"
            if command -v cargo >/dev/null 2>&1 \
                && { [ -x "$qt_guess/bin/qmake" ] || command -v qmake6 >/dev/null 2>&1 \
                     || command -v qmake >/dev/null 2>&1; }; then
                user_log "Kani no está empaquetado: compilo el checkout de $kani_src (puede tardar)…"
                if KABUTO_KANI_TARBALL="" KANI_REPO_DIR="$kani_src" sh "$repo_root/scripts/build-kani.sh" "$repo_root/dist" >/dev/null 2>&1; then
                    local built="$repo_root/dist/kani-${QSRS_VERSION}-${arch}.tar.gz"
                    [ -f "$built" ] && tarball="$built"
                fi
            fi
        elif [ -n "$kani_src" ]; then
            user_warn "hay checkout de Kani en $kani_src pero falta cargo/Qt para compilarlo."
        else
            user_warn "sin bundle de Kani, sin red y sin checkout (KANI_REPO_DIR, ~/.local/src/kani o ../kani)."
        fi
    fi
    if [ -z "$tarball" ] || [ ! -f "$tarball" ]; then
        user_warn "no hay bundle de Kani; define KABUTO_KANI_TARBALL o KABUTO_KANI_URL, o compila con scripts/build-kani.sh"
        user_warn "mientras tanto uso quickshell."
        [ -n "$tmpdl" ] && rm -rf "$tmpdl"
        return 1
    fi
    local expected="" actual=""
    if [ -n "${KABUTO_KANI_SHA256:-}" ]; then
        expected="$KABUTO_KANI_SHA256"
    elif [ -f "$tarball.sha256" ]; then
        expected="$(awk '{print $1}' "$tarball.sha256" | head -n1)"
    fi
    actual="$(sha256sum "$tarball" 2>/dev/null | awk '{print $1}')"
    if [ -n "$expected" ]; then
        if [ -z "$actual" ] || [ "$expected" != "$actual" ]; then
            user_warn "checksum sha256 de Kani no coincide ($actual ≠ $expected); no lo instalo."
            [ -n "$tmpdl" ] && rm -rf "$tmpdl"
            return 1
        fi
    else
        user_warn "bundle de Kani sin .sha256; lo instalo solo por ser local."
    fi
    local tmp dest
    tmp="$(mktemp -d)"
    dest="$tmp/unpack"
    mkdir -p "$dest"
    if ! tar -xzf "$tarball" -C "$dest" --strip-components=1 2>/dev/null \
        || [ ! -x "$dest/bin/qs" ]; then
        user_warn "el tarball de Kani no dejó bin/qs utilizable; uso quickshell."
        rm -rf "$tmp"
        [ -n "$tmpdl" ] && rm -rf "$tmpdl"
        return 1
    fi
    mkdir -p "$(dirname "$USER_QSRS_PREFIX")"
    # Actualización atómica con respaldo: un fallo al mover el bundle nuevo
    # deja el prefijo anterior en su sitio (la shell sigue arrancando).
    local prev="${USER_QSRS_PREFIX}-prev"
    rm -rf "$prev"
    if [ -e "$USER_QSRS_PREFIX" ]; then
        mv "$USER_QSRS_PREFIX" "$prev" 2>/dev/null \
            || cp -a "$USER_QSRS_PREFIX" "$prev" 2>/dev/null || true
    fi
    if ! mv "$dest" "$USER_QSRS_PREFIX" 2>/dev/null; then
        rm -rf "$USER_QSRS_PREFIX"
        cp -a "$dest" "$USER_QSRS_PREFIX" 2>/dev/null || true
    fi
    if [ ! -x "$USER_QSRS_PREFIX/bin/qs" ]; then
        user_warn "no pude instalar Kani en $USER_QSRS_PREFIX; restauro el anterior."
        rm -rf "$USER_QSRS_PREFIX"
        if [ -e "$prev" ]; then
            mv "$prev" "$USER_QSRS_PREFIX" 2>/dev/null \
                || cp -a "$prev" "$USER_QSRS_PREFIX" 2>/dev/null || true
        fi
        rm -rf "$tmp"
        [ -n "$tmpdl" ] && rm -rf "$tmpdl"
        return 1
    fi
    rm -rf "$prev"
    rm -rf "$tmp"
    [ -n "$tmpdl" ] && rm -rf "$tmpdl"
    user_log "Kani $QSRS_VERSION instalado en $USER_QSRS_PREFIX (sha256 verificado)."
    return 0
}

# --- Quickshell -------------------------------------------------------------
user_quickshell() {
    if command -v quickshell >/dev/null 2>&1; then
        user_log "quickshell presente: $(command -v quickshell)"
        return 0
    fi
    # 1) Homebrew (Bazzite preinstalado; SteamOS tras ensure_brew).
    ensure_brew || true
    if command -v brew >/dev/null 2>&1; then
        user_log "intento «brew install quickshell»…"
        brew_install quickshell && command -v quickshell >/dev/null 2>&1 \
            && { user_log "quickshell listo vía brew."; return 0; }
    fi
    # 2) Compilación a ~/.local (SteamOS y fallback genérico).
    user_log "quickshell no está en el PATH: lo compilo en espacio de usuario…"
    local qt_version qt_major qt_minor rest
    qt_version="$(user_qt6_version)"
    if [ -n "$qt_version" ]; then
        qt_major="${qt_version%%.*}"
        rest="${qt_version#*.}"
        qt_minor="${rest%%.*}"
        if [ "$qt_major" -lt 6 ] 2>/dev/null \
            || { [ "$qt_major" = "6" ] && [ "$qt_minor" -lt 6 ]; } 2>/dev/null; then
            user_warn "Quickshell 0.3.2 necesita Qt >= 6.6 y el sistema tiene Qt $qt_version."
            user_warn "En Ubuntu 24.04/Mint 22 (Qt 6.4) no se puede compilar: usa Ubuntu 26.04/Mint 23"
            user_warn "o un contenedor con Qt 6.6+; el resto de la shell se instala igual."
            return 1
        fi
    fi
    user_install_quickshell_build_deps || true
    qt_version="$(user_qt6_version)"
    if [ -n "$qt_version" ]; then
        qt_major="${qt_version%%.*}"
        rest="${qt_version#*.}"
        qt_minor="${rest%%.*}"
        if [ "$qt_major" -lt 6 ] 2>/dev/null \
            || { [ "$qt_major" = "6" ] && [ "$qt_minor" -lt 6 ]; } 2>/dev/null; then
            user_warn "Quickshell 0.3.2 necesita Qt >= 6.6 y el sistema tiene Qt $qt_version."
            return 1
        fi
    fi
    if ! command -v git >/dev/null 2>&1; then
        user_warn "falta git para descargar Quickshell. Instálalo en modo usuario o define PATH."
        return 1
    fi
    if ! command -v cmake >/dev/null 2>&1 || ! command -v ninja >/dev/null 2>&1; then
        user_warn "faltan cmake/ninja para compilar Quickshell."
        user_warn "En sistemas mutables ejecuta: sudo apt/dnf/pacman install cmake ninja-build;"
        user_warn "en inmutables usa un contenedor con el toolchain o instala un Quickshell precompilado."
        return 1
    fi
    local src="$USER_SRC_DIR/quickshell"
    mkdir -p "$USER_SRC_DIR" "$USER_BIN" "$USER_QML_DIR"
    if [ -d "$src/.git" ]; then
        git -C "$src" fetch --depth 1 origin "tag" "$QUICKSHELL_REF" >/dev/null 2>&1 \
            || git -C "$src" pull --ff-only >/dev/null 2>&1 || true
        git -C "$src" checkout -q "$QUICKSHELL_REF" 2>/dev/null || true
    else
        git clone --depth 1 --branch "$QUICKSHELL_REF" "$QUICKSHELL_REPO" "$src" \
            || { user_warn "no pude clonar Quickshell (¿sin red?). Reintenta con conexión."; return 1; }
    fi
    local build="$src/build"
    local qs_prefix="${USER_QS_PREFIX:-${USER_PREFIX}/opt/kabuto-quickshell}"
    local jemalloc_flag="-DUSE_JEMALLOC=OFF"
    if command -v pkg-config >/dev/null 2>&1 \
        && pkg-config --exists jemalloc 2>/dev/null; then
        jemalloc_flag="-DUSE_JEMALLOC=ON"
    fi
    rm -rf "$build"
    cmake -S "$src" -B "$build" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$qs_prefix" \
        -DINSTALL_QMLDIR="$USER_QML_DIR" \
        -DCRASH_HANDLER=OFF \
        -DDISTRIBUTOR="Kabuto Shell user bootstrap" \
        -DSERVICE_PAM=OFF -DSERVICE_POLKIT=OFF \
        -DSCREENCOPY=OFF -DX11=OFF -DI3=OFF -DHYPRLAND=OFF \
        "$jemalloc_flag" \
        >/dev/null 2>&1 \
        || { user_warn "cmake de Quickshell falló: revisa qt6-base/qt6-declarative de desarrollo y Qt >= 6.6."; return 1; }
    ninja -C "$build" >/dev/null 2>&1 \
        || { user_warn "la compilación de Quickshell falló (log: ninja -C $build). Si es un ABI de Qt,"; user_warn "recompila tras la actualización del sistema: vuelve a ejecutar este instalador."; return 1; }
    cmake --install "$build" >/dev/null 2>&1 \
        || { user_warn "no pude instalar Quickshell en $qs_prefix."; return 1; }
    if [ ! -x "$qs_prefix/bin/quickshell" ]; then
        user_warn "la instalación de Quickshell no dejó $qs_prefix/bin/quickshell."
        return 1
    fi
    # Envoltorio con QML_IMPORT_PATH para que Quickshell encuentre su módulo
    # instalado en ~/.local/lib/qt6/qml (INSTALL_QMLDIR) y los del sistema.
    cat > "$USER_BIN/quickshell" <<WRAP
#!/bin/sh
QML_DIR="$USER_QML_DIR"
export QML_IMPORT_PATH="\$QML_DIR\${QML_IMPORT_PATH:+:\$QML_IMPORT_PATH}"
export QML2_IMPORT_PATH="\$QML_DIR\${QML2_IMPORT_PATH:+:\$QML2_IMPORT_PATH}"
exec "$qs_prefix/bin/quickshell" "\$@"
WRAP
    chmod 755 "$USER_BIN/quickshell"
    ln -sf quickshell "$USER_BIN/qs"
    command -v quickshell >/dev/null 2>&1 \
        && user_log "quickshell listo: $(command -v quickshell)" \
        || { user_warn "quickshell compiló pero no está en el PATH: añade $USER_BIN a tu PATH."; return 1; }
}

# --- matugen ----------------------------------------------------------------
user_matugen_cargo() {
    command -v cargo >/dev/null 2>&1 || return 1
    user_log "compilando matugen con cargo en $USER_PREFIX…"
    CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}" \
        cargo install matugen --locked --root "$USER_PREFIX" >/dev/null 2>&1 || return 1
    if [ -x "$USER_PREFIX/bin/matugen" ]; then
        mkdir -p "$USER_BIN"
        if [ "$USER_PREFIX/bin" != "$USER_BIN" ]; then
            install -m755 "$USER_PREFIX/bin/matugen" "$USER_BIN/matugen" || return 1
        fi
        return 0
    fi
    return 1
}

user_matugen() {
    if command -v matugen >/dev/null 2>&1; then
        user_log "matugen presente: $(command -v matugen)"
        return 0
    fi
    if command -v brew >/dev/null 2>&1; then
        user_log "intento «brew install matugen»…"
        brew_install matugen && command -v matugen >/dev/null 2>&1 \
            && { user_log "matugen listo vía brew."; return 0; }
    fi
    user_log "matugen no está en el PATH: descargo el tarball oficial a $USER_BIN…"
    local arch
    arch="$(uname -m)"
    case "$arch" in
        x86_64|amd64) arch="x86_64" ;;
        aarch64|arm64) arch="aarch64" ;;
        *) arch="" ;;
    esac
    if [ -n "$arch" ] && command -v curl >/dev/null 2>&1; then
        local version="$MATUGEN_VERSION" url=""
        if [ -z "$version" ]; then
            version="$(curl -fsSL "https://api.github.com/repos/$MATUGEN_REPO/releases/latest" 2>/dev/null \
                | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p' | head -n1 || true)"
        fi
        if [ -n "$version" ]; then
            url="https://github.com/$MATUGEN_REPO/releases/download/v${version}/matugen-${version}-${arch}.tar.gz"
            local tmp
            tmp="$(mktemp -d)"
            if curl -fsSL "$url" -o "$tmp/matugen.tar.gz" 2>/dev/null \
                && tar -xzf "$tmp/matugen.tar.gz" -C "$tmp" 2>/dev/null; then
                local bin
                bin="$(find "$tmp" -maxdepth 3 -type f -name matugen | head -n1 || true)"
                if [ -n "$bin" ]; then
                    mkdir -p "$USER_BIN"
                    install -m755 "$bin" "$USER_BIN/matugen" 2>/dev/null || true
                    if [ -x "$USER_BIN/matugen" ] \
                        && "$USER_BIN/matugen" --version >/dev/null 2>&1; then
                        rm -rf "$tmp"
                        user_log "matugen $version instalado en $USER_BIN/matugen"
                        return 0
                    fi
                    rm -f "$USER_BIN/matugen"
                fi
            fi
            rm -rf "$tmp"
            user_warn "el tarball de matugen $version no sirve en este sistema; pruebo con cargo."
        fi
    elif ! command -v curl >/dev/null 2>&1; then
        user_warn "falta curl para descargar matugen; pruebo con cargo."
    fi
    if user_matugen_cargo; then
        user_log "matugen listo en $USER_BIN/matugen (cargo)"
        return 0
    fi
    user_warn "no pude instalar matugen: descarga el binario de tu arquitectura o compílalo con cargo."
    return 1
}

# --- Go ----------------------------------------------------------------------
# El backend de Kabuto Shell es Go y se compila al instalar. En sistemas
# inmutables se deja una toolchain de usuario (extraída del repo en SteamOS o
# vía Homebrew en Bazzite); nunca se escribe en /usr.
user_go() {
    if command -v go >/dev/null 2>&1; then
        user_log "go presente: $(command -v go)"
        return 0
    fi
    if command -v brew >/dev/null 2>&1; then
        user_log "intento «brew install go»…"
        brew_install go && command -v go >/dev/null 2>&1 \
            && { user_log "go listo vía brew."; return 0; }
    fi
    user_warn "falta Go para compilar el backend (instala go en tu espacio de usuario)."
    return 1
}

# --- Módulos QML de Qt6 en usuario si el sistema no los trae ----------------
user_qml_has_dir() {
    local mod="$1" base entry
    for base in "$USER_QML_DIR" "${HOME}/.nix-profile/lib/qt6/qml" \
        "/run/current-system/sw/lib/qt6/qml" \
        "/etc/profiles/per-user/${USER:-$(id -un 2>/dev/null || printf user)}/lib/qt6/qml" \
        "/usr/lib/qt6/qml" "/usr/lib64/qt6/qml" \
        "/usr/lib/x86_64-linux-gnu/qt6/qml" \
        "/usr/lib/aarch64-linux-gnu/qt6/qml" \
        "${QML2_IMPORT_PATH:-}" "${QML_IMPORT_PATH:-}"; do
        case "$base" in
            *:*) for entry in $(printf '%s\n' "$base" | tr ':' ' '); do
                     [ -n "$entry" ] && [ -d "$entry/$mod" ] && return 0
                 done ;;
            "") ;;
            *) [ -d "$base/$mod" ] && return 0 ;;
        esac
    done
    return 1
}

user_qml_modules() {
    local mod
    for mod in QtQuick/Effects QtQuick/Layouts QtQuick/Shapes; do
        user_qml_has_dir "$mod" && continue
        user_warn "falta el módulo QML $mod en las rutas habituales del sistema."
        user_warn "Instala las importaciones de Qt6 (qml6-module-qtquick-effects/layouts/shapes,"
        user_warn "qt6-declarative-imports o equivalentes) y vuelve a ejecutar el instalador."
        return 1
    done
    return 0
}

# --- NixOS: perfil de usuario con nix (sin tocar el sistema) ----------------
user_nixos_install() {
    command -v nix >/dev/null 2>&1 || {
        user_warn "NixOS sin comando nix en el PATH; activa los paquetes con home-manager:"
        user_warn "  quickshell, matugen, go, qt6.qtdeclarative, qt6.qtmultimedia"
        return 1
    }
    user_log "NixOS: instalo quickshell, matugen y go en el perfil de usuario…"
    if command -v nix >/dev/null 2>&1; then
        if nix profile add nixpkgs#quickshell nixpkgs#matugen nixpkgs#go \
                >/dev/null 2>&1; then
            :
        elif nix profile install nixpkgs#quickshell nixpkgs#matugen nixpkgs#go \
                >/dev/null 2>&1; then
            :
        elif nix-env -iA nixos.quickshell nixos.matugen nixos.go \
                >/dev/null 2>&1; then
            :
        else
            user_warn "nix profile/nix-env no pudo instalar quickshell/matugen/go."
            user_warn "Añádelos a environment.systemPackages o home.packages y reejecuta."
            return 1
        fi
    fi
    case ":$PATH:" in
        *":$HOME/.nix-profile/bin:"*) ;;
        *) PATH="$HOME/.nix-profile/bin:$PATH"; export PATH ;;
    esac
    return 0
}

# --- PATH: ~/.local/bin primero (el servicio de usuario ya lo pone delante) -
user_ensure_path() {
    case ":$PATH:" in
        *":$USER_BIN:"*) ;;
        *) export PATH="$USER_BIN:$PATH"
           user_log "PATH actualizado en esta sesión: $USER_BIN va primero." ;;
    esac
}

# Punto de entrada: lo llama ensure_dependencies() de packaging/install-deps.sh
# en familias inmutables o cuando el gestor no tiene el paquete.
# Nunca devuelve error fatal: install.sh continúa.
user_bootstrap() {
    if [ "${KABUTO_USER_BOOTSTRAP:-1}" = "0" ] || [ "${KABUTO_STEAMOS_BOOTSTRAP:-1}" = "0" ]; then
        user_warn "bootstrap de usuario desactivado (solo aviso)."
        return 0
    fi
    user_ensure_path
    # SteamOS ya empaqueta quickshell, matugen y las utilidades en su propio
    # repositorio: se extraen en ~/.local (sin sudo, sin compilar, sin tocar
    # /usr). No se intenta Homebrew ni cmake/ninja, que no vienen de serie.
    if [ "${DISTRO_FAMILY:-unknown}" = "steamos" ] \
        && declare -F steamos_stage_runtime >/dev/null 2>&1; then
        user_log "SteamOS: extraigo el runtime de los paquetes del sistema en tu espacio de usuario (persistente); no toco /usr ni desactivo steamos-readonly."
        steamos_stage_runtime || true
        # Si el repo de SteamOS no trajo matugen, se intenta el tarball oficial.
        command -v matugen >/dev/null 2>&1 || user_matugen || true
        # Cava real: si la extraccion del paquete fallo, se intenta compilar.
        if declare -F user_cava_install >/dev/null 2>&1; then
            user_cava_real_present || user_cava_install || true
        fi
        user_go || true
        user_qml_modules || true
        # Kani es el motor por defecto tambien en SteamOS: intenta el bundle
        # (dist/, release, KABUTO_KANI_TARBALL o compilación) sin tocar /usr.
        case "${KABUTO_RUNTIME:-kani}" in
            kani|qs-rs|qsrs) user_qs_rs || true ;;
        esac
        if command -v quickshell >/dev/null 2>&1; then
            user_log "quickshell OK — la shell podrá arrancar."
        else
            user_warn "quickshell sigue sin estar en el PATH: la shell se instala igual y"
            user_warn "arrancará en cuanto lo tengas en $USER_BIN (ver README)."
        fi
        return 0
    fi
    case "${DISTRO_FAMILY:-unknown}" in
        steamos) user_log "SteamOS: dejo todo el runtime en tu espacio de usuario (persistente); no toco /usr ni desactivo steamos-readonly." ;;
        bazzite) user_log "Bazzite: raíz inmutable (rpm-ostree); dejo todo el runtime en tu espacio de usuario (persistente)." ;;
        nixos)
            user_log "NixOS: instalo el runtime en el perfil de usuario con nix."
            user_nixos_install || true
            user_qml_modules || true
            # NixOS también usa Kani por defecto si hay bundle disponible.
            case "${KABUTO_RUNTIME:-kani}" in
                kani|qs-rs|qsrs) user_qs_rs || true ;;
            esac
            if command -v quickshell >/dev/null 2>&1; then
                user_log "quickshell OK — la shell podrá arrancar."
            else
                user_warn "quickshell sigue sin estar en el PATH; añádelo con home-manager/nix profile."
            fi
            return 0 ;;
        *)       user_log "sin paquete del gestor para quickshell/matugen: bootstrap en espacio de usuario." ;;
    esac
    case "${KABUTO_RUNTIME:-kani}" in
        kani|qs-rs|qsrs) user_qs_rs || true ;;
    esac
    user_quickshell || true
    user_matugen || true
    user_go || true
    user_qml_modules || true
    if command -v quickshell >/dev/null 2>&1; then
        user_log "quickshell OK — la shell podrá arrancar."
    else
        user_warn "quickshell sigue sin estar en el PATH: la shell se instala igual y"
        user_warn "arrancará en cuanto lo tengas en $USER_BIN (ver README)."
    fi
    return 0
}
