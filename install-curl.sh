#!/usr/bin/env bash
# Kabuto Shell — instalador de un solo comando (curl | bash).
# Fork de Caparazón Shell (GPL-3.0).
#
#   curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell-1/main/install-curl.sh | bash
#
# Repositorio por defecto: el fork público actual (leriart/caparazon-shell-1).
# Para apuntar a otro fork/rama sin editar el script:
#   KABUTO_REPO_URL=https://github.com/USUARIO/kabuto-shell.git
#   KABUTO_TARBALL_URL=https://github.com/USUARIO/kabuto-shell/archive/refs/heads/main.tar.gz
#
# Qué hace: clona (o actualiza) este repo en ~/.local/share/caparazon-shell
# —o descarga el tarball si no hay git—, detecta tu distro KDE (Debian/
# Ubuntu, Arch y derivadas, Fedora y derivadas, openSUSE, Gentoo, Void,
# Alpine, SteamOS, Bazzite, NixOS…) e instala las dependencias que falten
# con el gestor correcto, y al final ejecuta el instalador normal
# (install.sh). En sistemas inmutables (SteamOS, Bazzite) NO toca el sistema:
# su raíz es de solo lectura y los paquetes se pierden con cada
# actualización, así que todo el runtime queda en tu espacio de usuario.
# En SteamOS, CAPARAZON_STEAMOS_SYSTEM=1 autoriza además pacman (no
# recomendado: se pierde en el próximo update).
#
# La ruta por defecto (~/.local/share/caparazon-shell) se conserva por
# compatibilidad con el upstream y con instalaciones existentes; se puede
# cambiar con KABUTO_HOME o CAPARAZON_HOME.
#
# Uso avanzado: pasa los mismos argumentos que install.sh, p.ej.
#   curl -fsSL .../install-curl.sh | bash -s -- -y
set -euo pipefail

# Fork actual por defecto; se puede sobrescribir por entorno.
REPO_URL="${KABUTO_REPO_URL:-${CAPARAZON_REPO_URL:-https://github.com/leriart/caparazon-shell-1.git}}"
TARBALL_URL="${KABUTO_TARBALL_URL:-${CAPARAZON_TARBALL_URL:-https://github.com/leriart/caparazon-shell-1/archive/refs/heads/main.tar.gz}}"
DEST="${KABUTO_HOME:-${CAPARAZON_HOME:-$HOME/.local/share/caparazon-shell}}"

log() { printf '\033[1m[kabuto]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[aviso]\033[0m %s\n' "$*" >&2; }
die() { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; exit 1; }

command -v bash >/dev/null 2>&1 || die "necesito bash."
export GIT_TERMINAL_PROMPT="${GIT_TERMINAL_PROMPT:-0}"

# Los prompts (sudo, confirm del instalador) necesitan la terminal real:
# bajo `curl | bash` stdin es el propio script. Si podemos, lo redirigimos.
if [ -r /dev/tty ] && [ -w /dev/tty ] 2>/dev/null; then
    { exec 0</dev/tty; } 2>/dev/null || true
fi

# --- Detectar la familia (misma lógica que distro-detect.sh) ---------------
os_release="/etc/os-release"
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
                    debian|ubuntu|linuxmint|pop|zorin) family="debian"; break ;;
                    arch|manjaro|endeavouros|garuda|cachyos) family="arch"; break ;;
                    fedora|rhel|centos|nobara) family="fedora"; break ;;
                    opensuse*|sles|sled) family="opensuse"; break ;;
                    gentoo) family="gentoo"; break ;;
                    void) family="void"; break ;;
                    alpine) family="alpine"; break ;;
                esac
            done ;;
    esac
fi
log "Distro detectada: ${distro_id:-desconocida} (familia: $family)"

if [ "$family" = "steamos" ]; then
    warn "SteamOS: su raíz es de solo lectura. Los paquetes del sistema instalados"
    warn "aquí se PIERDEN en cada actualización de SteamOS."
    warn "Por defecto este instalador NO toca el sistema en SteamOS: solo deja el"
    warn "runtime en tu espacio de usuario (persistente). Si aun así quieres"
    warn "pacman del sistema, usa CAPARAZON_STEAMOS_SYSTEM=1 (no recomendado)."
    if [ "${CAPARAZON_STEAMOS_SYSTEM:-0}" != "1" ]; then
        log "Continúo en modo «solo espacio de usuario» para SteamOS."
    else
        warn "CAPARAZON_STEAMOS_SYSTEM=1: sí voy a instalar paquetes del sistema."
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

# --- Descargar o actualizar el proyecto -------------------------------------
# Con git: clon/pull. Sin git: tarball (luego install.sh pedirá git como
# dependencia del gestor, no como condición para llegar hasta aquí).
if command -v git >/dev/null 2>&1; then
    if [ -d "$DEST/.git" ]; then
        log "Actualizando Kabuto Shell en $DEST"
        git -C "$DEST" pull --ff-only \
            || warn "no pude actualizar $DEST (¿sin red o cambios locales?); sigo con lo local."
    elif [ -e "$DEST/shell.qml" ]; then
        log "Reutilizo la copia existente en $DEST"
    else
        log "Clonando Kabuto Shell en $DEST"
        mkdir -p "$(dirname "$DEST")"
        rm -rf "$DEST"
        git clone --depth 1 "$REPO_URL" "$DEST" \
            || die "no pude clonar $REPO_URL (¿sin red o repo privado? hazlo público o usa un token)."
    fi
else
    warn "sin git en el PATH: descargo el tarball en lugar de clonar."
    if [ ! -f "$DEST/shell.qml" ]; then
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
        # (caparazon-shell-main/, kabuto-shell-main/…). No dependemos del nombre:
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

# --- Delegar en el instalador normal ----------------------------------------
# install.sh detecta la familia, instala dependencias (packaging/) y copia la
# shell + servicio de usuario. En sistemas inmutables no toca el sistema.
cd "$DEST"
log "Ejecutando el instalador de Kabuto Shell…"
exec bash ./install.sh "$@"
