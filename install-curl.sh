#!/bin/sh
# Kabuto Shell — instalador de un solo comando (curl | bash).
# Licencia GPL-3.0.
#
#   curl -fsSL https://raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh | bash
#
# Repositorio por defecto: el fork público actual (leriart/kabuto-shell).
# Para apuntar a otro fork/rama sin editar el script:
#   KABUTO_REPO_URL=https://github.com/USUARIO/kabuto-shell.git
#   KABUTO_BRANCH=main
#   KABUTO_TARBALL_URL=https://github.com/USUARIO/kabuto-shell/archive/refs/heads/main.tar.gz
#
# Qué hace: clona (o actualiza) este repo en ~/.local/share/kabuto-shell
# —o descarga el tarball si no hay git—, detecta tu distro KDE (Debian/
# Ubuntu, Arch y derivadas, Fedora y derivadas, openSUSE, Gentoo, Void,
# Alpine, SteamOS, Bazzite, NixOS…) e instala las dependencias que falten
# con el gestor correcto, y al final ejecuta el instalador normal
# (install.sh). En sistemas inmutables (SteamOS, Bazzite) NO toca el sistema:
# su raíz es de solo lectura y los paquetes se pierden con cada
# actualización, así que todo el runtime queda en tu espacio de usuario.
# En SteamOS, KABUTO_STEAMOS_SYSTEM=1 autoriza además pacman (no
# recomendado: se pierde en el próximo update).
#
# La ruta por defecto es ~/.local/share/kabuto-shell; se puede cambiar
# con KABUTO_HOME. Para reemplazar una carpeta no vacía que no sea una copia
# de Kabuto hace falta KABUTO_FORCE_CLONE=1.
#
# Uso avanzado: pasa los mismos argumentos que install.sh, p.ej.
#   curl -fsSL .../install-curl.sh | bash -s -- -y
set -eu

# Fork actual por defecto; se puede sobrescribir por entorno.
BRANCH="${KABUTO_BRANCH:-}"
REPO_URL="${KABUTO_REPO_URL:-https://github.com/leriart/kabuto-shell.git}"
TARBALL_URL="${KABUTO_TARBALL_URL:-https://github.com/leriart/kabuto-shell/archive/refs/heads/${BRANCH:-main}.tar.gz}"
DEST="${KABUTO_HOME:-$HOME/.local/share/kabuto-shell}"

log() { printf '\033[1m[kabuto]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[aviso]\033[0m %s\n' "$*" >&2; }
die() { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; exit 1; }

export GIT_TERMINAL_PROMPT="${GIT_TERMINAL_PROMPT:-0}"

# --- Detectar la familia (misma lógica que distro-detect.sh) ---------------
os_release="${KABUTO_OS_RELEASE:-/etc/os-release}"
[ -r "$os_release" ] || os_release="/usr/lib/os-release"
distro_id=""; family="unknown"
if [ -r "$os_release" ]; then
    distro_id="$(sed -n 's/^ID=//p' "$os_release" | head -n1 | tr -d '"'"'" | tr '[:upper:]' '[:lower:]')"
    id_like="$(sed -n 's/^ID_LIKE=//p' "$os_release" | head -n1 | tr -d '"'"'" | tr '[:upper:]' '[:lower:]')"
    case "$distro_id" in
        steamos) family="steamos" ;;
        bazzite) family="bazzite" ;;
        nixos)   family="nixos" ;;
        *)
            for candidate in "$distro_id" $id_like; do
                case "$candidate" in
                    debian|ubuntu|linuxmint|pop|elementary|zorin|kali|raspbian|deepin|mx|parrot) family="debian"; break ;;
                    arch|manjaro|endeavouros|garuda|cachyos|artix|archlinux|rebornos) family="arch"; break ;;
                    fedora|rhel|centos|rocky|almalinux|nobara|ultramarine) family="fedora"; break ;;
                    opensuse*|sles|sled|opensuse) family="opensuse"; break ;;
                    gentoo) family="gentoo"; break ;;
                    void) family="void"; break ;;
                    alpine) family="alpine"; break ;;
                esac
            done ;;
    esac
fi
if [ "${KABUTO_DETECT_ONLY:-0}" = "1" ]; then
    printf '%s\n' "$family"
    exit 0
fi
log "Distro detectada: ${distro_id:-desconocida} (familia: $family)"

if [ "$family" = "steamos" ]; then
    warn "SteamOS: su raíz es de solo lectura. Los paquetes del sistema instalados"
    warn "aquí se PIERDEN en cada actualización de SteamOS."
    warn "Por defecto este instalador NO toca el sistema en SteamOS: solo deja el"
    warn "runtime en tu espacio de usuario (persistente). Si aun así quieres"
    warn "pacman del sistema, usa KABUTO_STEAMOS_SYSTEM=1 (no recomendado)."
    if [ "${KABUTO_STEAMOS_SYSTEM:-0}" != "1" ]; then
        log "Continúo en modo «solo espacio de usuario» para SteamOS."
    else
        warn "KABUTO_STEAMOS_SYSTEM=1: sí voy a instalar paquetes del sistema."
    fi
fi

if [ "$family" = "bazzite" ]; then
    warn "Bazzite: raíz inmutable (rpm-ostree). «dnf install» sobre /usr fallaría;"
    warn "dejo el runtime en tu espacio de usuario (Homebrew/~/.local), que persiste."
fi

if [ -e /run/ostree-booted ] || command -v rpm-ostree >/dev/null 2>&1; then
    if [ "$family" != "bazzite" ] && [ "$family" != "steamos" ]; then
        warn "Sistema ostree detectado: trato el runtime como espacio de usuario."
    fi
fi

# --- Proteger el destino antes de borrar o clonar ---------------------------
# Un KABUTO_HOME mal puesto no debe terminar en `rm -rf $HOME` ni en la raíz.
home_dir="${HOME:-}"
dest_trimmed="${DEST%/}"
home_trimmed="${home_dir%/}"
case "$DEST" in
    ""|/|//) die "KABUTO_HOME no puede ser la raíz del sistema." ;;
esac
if [ -z "$dest_trimmed" ]; then
    die "KABUTO_HOME no puede ser la raíz del sistema."
fi
if [ -n "$home_trimmed" ] && [ "$dest_trimmed" = "$home_trimmed" ]; then
    die "KABUTO_HOME no puede ser tu directorio personal ($home_dir)."
fi
if command -v readlink >/dev/null 2>&1; then
    dest_real="$(readlink -f -- "$DEST" 2>/dev/null || true)"
    home_real=""
    if [ -n "$home_dir" ]; then
        home_real="$(readlink -f -- "$home_dir" 2>/dev/null || true)"
    fi
    if [ -n "$dest_real" ]; then
        case "$dest_real" in
            /) die "KABUTO_HOME no puede ser la raíz del sistema." ;;
        esac
        if [ -n "$home_real" ] && [ "${dest_real%/}" = "${home_real%/}" ]; then
            die "KABUTO_HOME no puede ser tu directorio personal ($home_dir)."
        fi
    fi
fi

FORCE_CLONE="${KABUTO_FORCE_CLONE:-0}"

is_kabuto_dir() {
    [ -f "$DEST/shell.qml" ]
}

# Sólo se reemplaza un destino inexistente, vacío o que ya sea Kabuto;
# cualquier otra carpeta exige confirmación explícita.
ensure_safe_target() {
    if [ ! -e "$DEST" ]; then
        return 0
    fi
    if [ -d "$DEST" ] && [ -z "$(ls -A "$DEST" 2>/dev/null)" ]; then
        return 0
    fi
    if is_kabuto_dir; then
        return 0
    fi
    if [ "$FORCE_CLONE" = "1" ]; then
        warn "KABUTO_FORCE_CLONE=1: sobrescribo $DEST (no parecía una copia de Kabuto)."
        return 0
    fi
    die "el destino $DEST existe, no está vacío y no parece una copia de Kabuto Shell; revisa KABUTO_HOME o repite con KABUTO_FORCE_CLONE=1 para sobrescribirlo."
}

# --- Descargar o actualizar el proyecto -------------------------------------
# Con git: clon/pull. Sin git: tarball (luego install.sh pedirá git como
# dependencia del gestor, no como condición para llegar hasta aquí).
if command -v git >/dev/null 2>&1; then
    if [ -d "$DEST/.git" ] && is_kabuto_dir; then
        log "Actualizando Kabuto Shell en $DEST"
        if [ -n "$BRANCH" ]; then
            git -C "$DEST" pull --ff-only origin "$BRANCH" \
                || warn "no pude actualizar $DEST (¿sin red o cambios locales?); sigo con lo local."
        else
            git -C "$DEST" pull --ff-only \
                || warn "no pude actualizar $DEST (¿sin red o cambios locales?); sigo con lo local."
        fi
    elif is_kabuto_dir; then
        log "Reutilizo la copia existente en $DEST"
    else
        ensure_safe_target
        log "Clonando Kabuto Shell en $DEST"
        mkdir -p "$(dirname "$DEST")"
        rm -rf "$DEST"
        if [ -n "$BRANCH" ]; then
            git clone --depth 1 --branch "$BRANCH" "$REPO_URL" "$DEST" \
                || die "no pude clonar $REPO_URL ($BRANCH). Revisa la conexión o KABUTO_REPO_URL."
        else
            git clone --depth 1 "$REPO_URL" "$DEST" \
                || die "no pude clonar $REPO_URL (revisa la conexión o KABUTO_REPO_URL)."
        fi
    fi
else
    warn "sin git en el PATH: descargo el tarball en lugar de clonar."
    if ! is_kabuto_dir; then
        ensure_safe_target
        command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 \
            || die "necesito git, curl o wget para descargar el proyecto."
        tmp="$(mktemp -d)"
        trap 'rm -rf "$tmp"' EXIT
        if command -v curl >/dev/null 2>&1; then
            curl -fsSL "$TARBALL_URL" -o "$tmp/repo.tar.gz" \
                || die "no pude descargar $TARBALL_URL."
        else
            wget -qO "$tmp/repo.tar.gz" "$TARBALL_URL" \
                || die "no pude descargar $TARBALL_URL."
        fi
        mkdir -p "$(dirname "$DEST")"
        rm -rf "$DEST"
        # El tarball de GitHub trae una carpeta raíz con el nombre del repo
        # (kabuto-shell-main/, kabuto-shell-main/…). No dependemos del nombre:
        # buscamos la carpeta que contiene install.sh y shell.qml.
        tar -xzf "$tmp/repo.tar.gz" -C "$tmp" \
            || die "no pude descomprimir el tarball."
        src=""
        for candidate in "$tmp"/*/; do
            candidate="${candidate%/}"
            if [ -f "$candidate/install.sh" ] && [ -f "$candidate/shell.qml" ]; then
                src="$candidate"
                break
            fi
        done
        [ -n "$src" ] || die "el tarball no trae la carpeta esperada (install.sh y shell.qml)."
        mkdir -p "$DEST"
        cp -a "$src"/. "$DEST"/
        rm -rf "$tmp"
        trap - EXIT
    else
        log "Reutilizo la copia existente en $DEST"
    fi
fi

# Alpine y otras imágenes mínimas pueden no traer bash; install.sh sí lo usa.
ensure_bash() {
    if command -v bash >/dev/null 2>&1; then
        return 0
    fi
    if command -v apk >/dev/null 2>&1; then
        if [ "$(id -u)" = "0" ]; then
            apk add --no-cache bash >/dev/null 2>&1 || true
        elif command -v sudo >/dev/null 2>&1; then
            sudo apk add --no-cache bash >/dev/null 2>&1 || true
        elif command -v doas >/dev/null 2>&1; then
            doas apk add --no-cache bash >/dev/null 2>&1 || true
        fi
    fi
    command -v bash >/dev/null 2>&1 \
        || die "falta bash; instálalo con tu gestor (Alpine: apk add bash; Void: xbps-install -S bash) y vuelve a ejecutar el instalador."
}

# --- Delegar en el instalador normal ----------------------------------------
# install.sh detecta la familia, instala dependencias (packaging/) y copia la
# shell + servicio de usuario. En sistemas inmutables no toca el sistema.
cd "$DEST"
ensure_bash
log "Ejecutando el instalador de Kabuto Shell…"
# Redirigir stdin a la terminal sólo al lanzar install.sh: si se hace antes,
# bash deja de leer el resto del script que llega por la tubería de curl.
if ( : </dev/tty ) 2>/dev/null; then
    exec bash ./install.sh "$@" </dev/tty
fi
exec bash ./install.sh "$@"
