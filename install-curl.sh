#!/usr/bin/env bash
# Caparazón Shell — instalador de un solo comando (curl | bash).
#
#   curl -fsSL https://raw.githubusercontent.com/leriart/caparazon-shell/main/install-curl.sh | bash
#
# Qué hace: clona (o actualiza) este repo en ~/.local/share/caparazon-shell,
# detecta tu distro (Debian/Ubuntu, Arch, Fedora o SteamOS) e instala las
# dependencias que falten con el gestor correcto, y al final ejecuta el
# instalador normal (install.sh). En SteamOS avisa antes de tocar el sistema:
# su raíz es de solo lectura y los paquetes se pierden con cada actualización,
# así que por defecto NO instala paquetes del sistema (pon
# CAPARAZON_STEAMOS_SYSTEM=1 si aun así quieres intentarlo).
#
# Uso avanzado: pasa los mismos argumentos que install.sh, p.ej.
#   curl -fsSL .../install-curl.sh | bash -s -- -y
set -euo pipefail

REPO_URL="https://github.com/leriart/caparazon-shell.git"
DEST="${CAPARAZON_HOME:-$HOME/.local/share/caparazon-shell}"

log() { printf '\033[1m[caparazon]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[aviso]\033[0m %s\n' "$*" >&2; }
die() { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; exit 1; }

command -v git >/dev/null 2>&1 || die "necesito git en el PATH para descargar el proyecto."
command -v bash >/dev/null 2>&1 || die "necesito bash."

# --- Detectar la familia (misma lógica que distro-detect.sh) ---------------
os_release="/etc/os-release"
distro_id=""; family="unknown"
if [ -r "$os_release" ]; then
    distro_id="$(sed -n 's/^ID=//p' "$os_release" | head -n1 | tr -d '"')"
    id_like="$(sed -n 's/^ID_LIKE=//p' "$os_release" | head -n1 | tr -d '"')"
    if [ "$distro_id" = "steamos" ]; then
        family="steamos"
    else
        for candidate in "$distro_id" $id_like; do
            case "$candidate" in
                debian|ubuntu) family="debian"; break ;;
                arch|manjaro|endeavouros|garuda) family="arch"; break ;;
                fedora|rhel|centos) family="fedora"; break ;;
            esac
        done
    fi
fi
log "Distro detectada: ${distro_id:-desconocida} (familia: $family)"

if [ "$family" = "steamos" ]; then
    warn "SteamOS: su raíz es de solo lectura. Los paquetes del sistema instalados"
    warn "aquí se PIERDEN en cada actualización de SteamOS."
    warn "Por defecto este instalador NO toca el sistema en SteamOS: solo copia la"
    warn "shell en tu espacio de usuario. Quickshell arranca si ya lo tienes;"
    warn "si no, hay que compilarlo (ver README §6) o aceptarlo con:"
    warn "  CAPARAZON_STEAMOS_SYSTEM=1 (desactiva steamos-readonly e instala con pacman)"
    if [ "${CAPARAZON_STEAMOS_SYSTEM:-0}" != "1" ]; then
        log "Continúo en modo «solo espacio de usuario» para SteamOS."
    else
        warn "CAPARAZON_STEAMOS_SYSTEM=1: sí voy a instalar paquetes del sistema."
    fi
fi

# --- Descargar o actualizar el proyecto -------------------------------------
if [ -d "$DEST/.git" ]; then
    log "Actualizando Caparazón Shell en $DEST"
    git -C "$DEST" pull --ff-only || die "no pude actualizar $DEST (¿sin red o sin cambios locales?)."
else
    log "Clonando Caparazón Shell en $DEST"
    mkdir -p "$(dirname "$DEST")"
    git clone --depth 1 "$REPO_URL" "$DEST" || die "no pude clonar $REPO_URL."
fi

# --- Delegar en el instalador normal ----------------------------------------
# install.sh detecta la familia, instala dependencias (packaging/) y copia la
# shell + servicio de usuario. En SteamOS sin CAPARAZON_STEAMOS_SYSTEM=1 no
# toca el sistema: ver packaging/install-deps.sh.
cd "$DEST"
log "Ejecutando el instalador de Caparazón Shell…"
exec bash ./install.sh "$@"
