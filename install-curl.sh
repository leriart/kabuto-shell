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
# Actualización: cada ejecución deja la copia en la última versión antes de
# lanzar install.sh (y con ella el instalador normal y el bootstrap de Kani).
# - Copia git: pull --ff-only; si falla por rama distinta o historia no
#   fast-forward (árbol limpio), fetch + checkout/reset a la rama pedida si
#   la copia es del instalador (marcada) o el destino no pierde commits
#   locales. Con cambios locales sin commit, o commits locales divergidos en
#   una copia ajena, se detiene con error claro en vez de seguir usando
#   código viejo; KABUTO_FORCE_CLONE=1 la reemplaza por una limpia.
# - Copia tarball (sin .git): se marca con .kabuto-curl-install y se
#   refresca con el tarball en cada pasada; si la descarga falla, avisa y
#   sigue con la copia local.
# - Clon/tarball nuevos se preparan en un directorio temporal junto al
#   destino y se promocionan con respaldo: un fallo no deja $DEST a medias.
# - Sin red en una copia git válida: aviso y se usa la copia local.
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
        kinoite|aurora|bluefin|silverblue|sericea|onyx|coreos|fedora-atomic)
            family="fedora" ;;
        chimeraos|holoiso) family="arch" ;;
        *)
            for candidate in "$distro_id" $id_like; do
                case "$candidate" in
                    debian|ubuntu|linuxmint|lmde|pop|elementary|zorin|neon|kali|raspbian|deepin|mx|parrot|devuan|pureos|bunsenlabs|sparky|antix|peppermint|q4os|solydxk|tuxedo) family="debian"; break ;;
                    arch|manjaro|endeavouros|garuda|cachyos|artix|archlinux|rebornos|archcraft|arcolinux|blendos) family="arch"; break ;;
                    fedora|rhel|centos|rocky|almalinux|nobara|ultramarine|ol|oracle|oraclelinux) family="fedora"; break ;;
                    opensuse*|sles|sled|opensuse) family="opensuse"; break ;;
                    gentoo) family="gentoo"; break ;;
                    void) family="void"; break ;;
                    alpine|postmarketos) family="alpine"; break ;;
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
# Marca de una copia puesta por este instalador desde tarball (sin .git):
# permite refrescarla en cada pasada sin confundirla con una copia local.
CURL_INSTALL_MARKER=".kabuto-curl-install"

is_kabuto_dir() {
    [ -f "$DEST/shell.qml" ] && [ -f "$DEST/install.sh" ]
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

# --- Utilidades de copia ----------------------------------------------------
# Promociona un árbol ya preparado en un directorio hermano de $DEST con
# respaldo: la copia anterior pasa a .old.$$ y sólo se borra si el nuevo
# quedó en su sitio; si algo falla se restaura la anterior.
promote_staged_dir() {
    staged="$1"
    if [ ! -f "$staged/install.sh" ] || [ ! -f "$staged/shell.qml" ]; then
        return 1
    fi
    dest_parent="$(dirname "$DEST")"
    dest_base="$(basename "$DEST")"
    mkdir -p "$dest_parent" || return 1
    old="$dest_parent/.$dest_base.old.$$"
    rm -rf "$old"
    had_old=0
    if [ -e "$DEST" ]; then
        if mv "$DEST" "$old" 2>/dev/null; then
            had_old=1
        elif cp -a "$DEST" "$old" 2>/dev/null; then
            had_old=1
            rm -rf "$DEST" 2>/dev/null || true
        else
            warn "no pude apartar la copia anterior de $DEST."
            return 1
        fi
    fi
    if ! mv "$staged" "$DEST" 2>/dev/null; then
        rm -rf "$DEST" 2>/dev/null || true
        if ! cp -a "$staged" "$DEST" 2>/dev/null; then
            rm -rf "$DEST" 2>/dev/null || true
            if [ "$had_old" = "1" ] && [ -e "$old" ]; then
                mv "$old" "$DEST" 2>/dev/null \
                    || cp -a "$old" "$DEST" 2>/dev/null || true
            fi
            rm -rf "$old" 2>/dev/null || true
            return 1
        fi
        rm -rf "$staged" 2>/dev/null || true
    fi
    rm -rf "$old" 2>/dev/null || true
    return 0
}

# Descarga el tarball del repo y deja el árbol validado en $1 (se crea).
fetch_repo_tarball() {
    dest_tmp="$1"
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        warn "necesito curl o wget para descargar el tarball del proyecto."
        return 1
    fi
    if ! command -v tar >/dev/null 2>&1; then
        warn "falta tar para descomprimir el tarball del proyecto."
        return 1
    fi
    tmpdl="$(mktemp -d)" || { warn "no pude crear un temporal."; return 1; }
    fetched=0
    if command -v curl >/dev/null 2>&1; then
        if curl -fsSL --connect-timeout 20 "$TARBALL_URL" \
                -o "$tmpdl/repo.tar.gz" 2>/dev/null; then
            fetched=1
        fi
    fi
    if [ "$fetched" != "1" ] && command -v wget >/dev/null 2>&1; then
        if wget -qO "$tmpdl/repo.tar.gz" "$TARBALL_URL" 2>/dev/null; then
            fetched=1
        fi
    fi
    if [ "$fetched" != "1" ] || [ ! -s "$tmpdl/repo.tar.gz" ]; then
        rm -rf "$tmpdl"
        warn "no pude descargar $TARBALL_URL."
        return 1
    fi
    if ! tar -xzf "$tmpdl/repo.tar.gz" -C "$tmpdl" 2>/dev/null; then
        rm -rf "$tmpdl"
        warn "no pude descomprimir el tarball."
        return 1
    fi
    # El tarball de GitHub trae una carpeta raíz con el nombre del repo
    # (kabuto-shell-main/, …). No dependemos del nombre: buscamos la que
    # contiene install.sh y shell.qml (o la raíz si vienen sueltos).
    tree=""
    for candidate in "$tmpdl"/*/; do
        candidate="${candidate%/}"
        if [ -d "$candidate" ] && [ -f "$candidate/install.sh" ] \
                && [ -f "$candidate/shell.qml" ]; then
            tree="$candidate"
            break
        fi
    done
    if [ -z "$tree" ] && [ -f "$tmpdl/install.sh" ] \
            && [ -f "$tmpdl/shell.qml" ]; then
        tree="$tmpdl"
        rm -f "$tmpdl/repo.tar.gz" 2>/dev/null || true
    fi
    if [ -z "$tree" ]; then
        rm -rf "$tmpdl"
        warn "el tarball no trae la carpeta esperada (install.sh y shell.qml)."
        return 1
    fi
    rm -rf "$dest_tmp"
    if ! mkdir -p "$dest_tmp" || ! cp -a "$tree"/. "$dest_tmp"/; then
        rm -rf "$tmpdl" "$dest_tmp"
        warn "no pude preparar la copia descargada."
        return 1
    fi
    rm -rf "$tmpdl"
    return 0
}

# Coloca un árbol de tarball en $DEST con marca para futuras actualizaciones.
replace_dest_with_tarball() {
    src_tree="$1"
    if [ ! -f "$src_tree/install.sh" ] || [ ! -f "$src_tree/shell.qml" ]; then
        return 1
    fi
    dest_parent="$(dirname "$DEST")"
    dest_base="$(basename "$DEST")"
    mkdir -p "$dest_parent" || return 1
    stage="$dest_parent/.$dest_base.new.$$"
    rm -rf "$stage"
    if ! mkdir -p "$stage" || ! cp -a "$src_tree"/. "$stage"/; then
        rm -rf "$stage"
        return 1
    fi
    : > "$stage/$CURL_INSTALL_MARKER" 2>/dev/null || true
    if ! promote_staged_dir "$stage"; then
        rm -rf "$stage"
        return 1
    fi
    return 0
}

# Actualiza una copia git limpia a la última versión de la rama pedida (o de
# la rama actual si KABUTO_BRANCH no se define).
# Devuelve: 0 al día; 1 si no se pudo traer el remoto (red/remoto); 2 si la
# rama destino no se puede recolocar sin descartar commits locales (copia no
# gestionada por el instalador y divergida). El llamador ya comprobó que no
# hay cambios locales sin commit (status --porcelain).
stale_target=""
update_git_checkout() {
    branch="$BRANCH"
    current="$(git -C "$DEST" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    managed=0
    if [ -f "$DEST/$CURL_INSTALL_MARKER" ]; then
        managed=1
    fi
    target="$branch"
    if [ -z "$target" ]; then
        if [ -n "$current" ] && [ "$current" != "HEAD" ]; then
            target="$current"
        else
            target="main"
        fi
    fi
    stale_target="$target"
    # 1) Camino rápido: fast-forward si estamos en la rama destino (o no se
    #    pudo leer la rama actual).
    if [ -z "$branch" ] || [ -z "$current" ] || [ "$current" = "HEAD" ] \
            || [ "$current" = "$target" ]; then
        if [ -n "$branch" ]; then
            if git -C "$DEST" pull --ff-only origin "$branch" >/dev/null 2>&1; then
                return 0
            fi
        else
            if git -C "$DEST" pull --ff-only >/dev/null 2>&1; then
                return 0
            fi
        fi
    fi
    # 2) Rama distinta o historia no fast-forward: traer la rama destino.
    if ! git -C "$DEST" fetch --prune origin "$target" >/dev/null 2>&1; then
        return 1
    fi
    # 3) ¿Se puede recolocar el árbol en FETCH_HEAD sin perder commits?
    #    Las copias creadas por el instalador (marcadas) son desechables; una
    #    copia ajena sólo se mueve si el destino es ancestro de FETCH_HEAD.
    safe=0
    if [ "$managed" = "1" ] || [ "$FORCE_CLONE" = "1" ]; then
        safe=1
    else
        probe="HEAD"
        if [ "$current" != "$target" ] \
                && git -C "$DEST" show-ref --verify --quiet "refs/heads/$target" 2>/dev/null; then
            probe="$target"
        fi
        if git -C "$DEST" merge-base --is-ancestor "$probe" FETCH_HEAD 2>/dev/null; then
            safe=1
        fi
    fi
    if [ "$safe" != "1" ]; then
        return 2
    fi
    if [ "$current" = "$target" ]; then
        if git -C "$DEST" reset --hard FETCH_HEAD >/dev/null 2>&1; then
            return 0
        fi
        return 1
    fi
    # checkout -B crea/ajusta la rama local en FETCH_HEAD; reset --hard deja
    # también el índice y el árbol idénticos a la punta remota.
    if git -C "$DEST" checkout -q -B "$target" FETCH_HEAD >/dev/null 2>&1; then
        if git -C "$DEST" reset --hard FETCH_HEAD >/dev/null 2>&1; then
            return 0
        fi
    fi
    if git -C "$DEST" reset --hard FETCH_HEAD >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

# --- Descargar o actualizar el proyecto -------------------------------------
need_install=0
if [ -d "$DEST/.git" ] && is_kabuto_dir; then
    dirty="$(git -C "$DEST" status --porcelain --untracked-files=no 2>/dev/null || true)"
    if [ -n "$dirty" ]; then
        if [ "$FORCE_CLONE" = "1" ]; then
            warn "la copia $DEST tiene cambios locales; KABUTO_FORCE_CLONE=1: la reemplazo por una copia limpia."
        else
            die "la copia $DEST tiene cambios locales sin commit; guárdalos o descártalos, o repite con KABUTO_FORCE_CLONE=1 para reemplazarla por una copia limpia."
        fi
    else
        log "Actualizando Kabuto Shell en $DEST"
        update_rc=0
        update_git_checkout || update_rc=$?
        if [ "$update_rc" = "0" ]; then
            : > "$DEST/$CURL_INSTALL_MARKER" 2>/dev/null || true
            need_install=1
        elif [ "$update_rc" = "2" ]; then
            die "la copia $DEST tiene commits locales que no están en origin/${stale_target:-main}; no la recoloco sola. Guárdalos, cámbialos de rama o repite con KABUTO_FORCE_CLONE=1 para reemplazarla por una copia limpia."
        elif is_kabuto_dir; then
            warn "no pude actualizar $DEST (¿sin red o remoto inaccesible?); continúo con la copia local."
            need_install=1
        else
            die "no pude actualizar $DEST y la copia local no es utilizable (falta install.sh o shell.qml)."
        fi
    fi
elif is_kabuto_dir; then
    if [ -f "$DEST/$CURL_INSTALL_MARKER" ]; then
        log "Actualizando copia sin git de Kabuto Shell en $DEST"
        tmp_stage="$(mktemp -d)" || die "no pude crear un temporal."
        if fetch_repo_tarball "$tmp_stage/repo"; then
            if ! replace_dest_with_tarball "$tmp_stage/repo"; then
                rm -rf "$tmp_stage"
                die "no pude colocar la actualización en $DEST."
            fi
            rm -rf "$tmp_stage"
            need_install=1
        else
            rm -rf "$tmp_stage"
            warn "no pude descargar la actualización; continúo con la copia local de $DEST."
            need_install=1
        fi
    elif [ "$FORCE_CLONE" = "1" ]; then
        log "KABUTO_FORCE_CLONE=1: reemplazo la copia sin git de $DEST por una instalación nueva."
    else
        log "Reutilizo la copia existente en $DEST"
        warn "la copia $DEST no es un repo git ni una instalación tarball marcada; no la actualizo sola. Repite con KABUTO_FORCE_CLONE=1 para reemplazarla por la última o instálala con git."
        need_install=1
    fi
fi

if [ "$need_install" != "1" ]; then
    # Instalación nueva (o reemplazo forzado): validar el destino y preparar
    # el árbol en un temporal hermano antes de tocarlo.
    ensure_safe_target
    dest_parent="$(dirname "$DEST")"
    dest_base="$(basename "$DEST")"
    mkdir -p "$dest_parent" || die "no pude crear $dest_parent."
    if command -v git >/dev/null 2>&1; then
        log "Clonando Kabuto Shell en $DEST"
        stage="$dest_parent/.$dest_base.new.$$"
        rm -rf "$stage"
        clone_ok=0
        if [ -n "$BRANCH" ]; then
            if git clone --depth 1 --branch "$BRANCH" "$REPO_URL" "$stage"; then
                clone_ok=1
            fi
        else
            if git clone --depth 1 "$REPO_URL" "$stage"; then
                clone_ok=1
            fi
        fi
        if [ "$clone_ok" != "1" ]; then
            rm -rf "$stage"
            if [ -n "$BRANCH" ]; then
                die "no pude clonar $REPO_URL ($BRANCH). Revisa la conexión o KABUTO_REPO_URL."
            fi
            die "no pude clonar $REPO_URL (revisa la conexión o KABUTO_REPO_URL)."
        fi
        if [ ! -f "$stage/install.sh" ] || [ ! -f "$stage/shell.qml" ]; then
            rm -rf "$stage"
            die "el clon no trae install.sh y shell.qml; revisa KABUTO_REPO_URL/KABUTO_BRANCH."
        fi
        if ! promote_staged_dir "$stage"; then
            rm -rf "$stage"
            die "no pude colocar el clon en $DEST."
        fi
        : > "$DEST/$CURL_INSTALL_MARKER" 2>/dev/null || true
    else
        warn "sin git en el PATH: descargo el tarball en lugar de clonar."
        tmp_stage="$(mktemp -d)" || die "no pude crear un temporal."
        if ! fetch_repo_tarball "$tmp_stage/repo"; then
            rm -rf "$tmp_stage"
            die "no pude descargar o preparar $TARBALL_URL."
        fi
        if ! replace_dest_with_tarball "$tmp_stage/repo"; then
            rm -rf "$tmp_stage"
            die "no pude colocar la copia de Kabuto Shell en $DEST."
        fi
        rm -rf "$tmp_stage"
    fi
fi

# Alpine y otras imágenes mínimas pueden no traer bash; install.sh sí lo usa.
# En sistemas inmutables no se toca el gestor del sistema.
ensure_bash() {
    if command -v bash >/dev/null 2>&1; then
        return 0
    fi
    warn "falta bash; intento instalarlo para poder ejecutar el instalador normal."
    priv=""
    if [ "$(id -u)" != "0" ]; then
        if command -v sudo >/dev/null 2>&1; then
            priv="sudo"
        elif command -v doas >/dev/null 2>&1; then
            priv="doas"
        else
            die "falta bash y no hay sudo/doas para instalarlo; instálalo con tu gestor (Alpine: apk add bash; Debian/Ubuntu: apt-get install bash; Arch: pacman -S bash; Void: xbps-install -S bash) y vuelve a ejecutar el instalador."
        fi
    fi
    case "$family" in
        alpine)
            if command -v apk >/dev/null 2>&1; then
                $priv apk add --no-cache bash >/dev/null 2>&1 || true
            fi ;;
        debian)
            if command -v apt-get >/dev/null 2>&1; then
                $priv apt-get update -qq >/dev/null 2>&1 || true
                $priv env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq bash >/dev/null 2>&1 || true
            fi ;;
        arch)
            if command -v pacman >/dev/null 2>&1; then
                $priv pacman -S --noconfirm --needed bash >/dev/null 2>&1 || true
            fi ;;
        fedora)
            if command -v dnf >/dev/null 2>&1; then
                $priv dnf install -y -q bash >/dev/null 2>&1 || true
            fi ;;
        opensuse)
            if command -v zypper >/dev/null 2>&1; then
                $priv zypper --non-interactive install bash >/dev/null 2>&1 || true
            fi ;;
        gentoo)
            if command -v emerge >/dev/null 2>&1; then
                $priv emerge -q app-shells/bash >/dev/null 2>&1 || true
            fi ;;
        void)
            if command -v xbps-install >/dev/null 2>&1; then
                $priv xbps-install -Sy bash >/dev/null 2>&1 || true
            fi ;;
    esac
    command -v bash >/dev/null 2>&1 \
        || die "falta bash; instálalo con tu gestor (Alpine: apk add bash; Debian/Ubuntu: apt-get install bash; Arch: pacman -S bash; Void: xbps-install -S bash) y vuelve a ejecutar el instalador."
}

# --- Delegar en el instalador normal ----------------------------------------
# install.sh detecta la familia, instala dependencias (packaging/) y copia la
# shell + servicio de usuario. En sistemas inmutables no toca el sistema.
[ -d "$DEST" ] || die "no existe $DEST tras preparar el proyecto."
[ -f "$DEST/install.sh" ] || die "no encuentro $DEST/install.sh tras preparar el proyecto."
cd "$DEST"
ensure_bash
log "Ejecutando el instalador de Kabuto Shell…"
# Redirigir stdin a la terminal sólo al lanzar install.sh: si se hace antes,
# bash deja de leer el resto del script que llega por la tubería de curl.
if ( : </dev/tty ) 2>/dev/null; then
    exec bash ./install.sh "$@" </dev/tty
fi
exec bash ./install.sh "$@"
