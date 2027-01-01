#!/usr/bin/env bash
# Instala las dependencias de Kabuto Shell según la familia de la distro.
# Lo llama install.sh justo antes de require_*; si la familia es "unknown" o
# una dependencia no tiene paquete (quickshell/matugen en SteamOS/Bazzite),
# avisa con el remedio exacto y deja que el instalador siga: la shell se
# copia igual y el servicio avisa si quickshell no aparece en el PATH.
#
# Sistemas inmutables (SteamOS, Bazzite/Fedora Atomic, NixOS): la raíz va en
# solo lectura. Este script NUNCA desactiva steamos-readonly ni usa
# dnf/pacman sobre /usr por su cuenta: corre el bootstrap de usuario
# (packaging/user-bootstrap.sh) que deja todo en $HOME.
#
# Debian/Ubuntu stock no traen quickshell ni matugen en repos oficiales:
# ensure_repo() añade el repo de Dux Labs (PPA en Ubuntu 26/Mint 23 usando
# UBUNTU_CODENAME, u OBS en Debian forky/sid con Qt 6.11; en Debian 13 se
# omite porque ese OBS no es compatible con Qt 6.8). Fedora <44 usa el COPR
# oficial de Quickshell. Si el paquete sigue sin existir, se cae al bootstrap
# de usuario, que instala las cabeceras de compilación en sistemas mutables.
set -u

# Bootstrap de usuario (todo en $HOME, persistente). Se carga siempre; solo
# se ejecuta desde ensure_dependencies() cuando toca.
# shellcheck source=/dev/null
source "${BASH_SOURCE[0]%/*}/user-bootstrap.sh" 2>/dev/null || true
# Compatibilidad con el nombre antiguo del bootstrap de SteamOS.
if declare -F steamos_bootstrap >/dev/null 2>&1; then :; fi

DEPS_REQUIRED=(quickshell qml6-module-qtquick-effects qml6-module-qtquick-layouts
    qml6-module-qtquick-shapes qml6-module-qtmultimedia python3 go inotifywait
    flock git wl-paste)
DEPS_KDE=(kreadconfig6)
DEPS_OPTIONAL=(matugen curl mpv cava ddcutil qdbus6 gdbus dbus-monitor
    kscreen-doctor xdg-user-dir flatpak)
# Comandos que NO son ejecutables: su check es de importabilidad, no de PATH.
DEPS_MODULES=(qml6-module-qtquick-effects qml6-module-qtquick-layouts
    qml6-module-qtquick-shapes qml6-module-qtmultimedia)

# --- sudo/doas --------------------------------------------------------------
_have_priv() {
    [ "$(id -u)" = "0" ] && return 0
    command -v sudo >/dev/null 2>&1 && return 0
    command -v doas >/dev/null 2>&1 && return 0
    return 1
}
_priv() {
    if [ "$(id -u)" = "0" ]; then "$@"
    elif command -v sudo >/dev/null 2>&1; then sudo "$@"
    elif command -v doas >/dev/null 2>&1; then doas "$@"
    else echo "AVISO: sin sudo/doas para: $*" >&2; return 1; fi
}

# --- Comprobación real de presencia -----------------------------------------
# Devuelve 0 si la dependencia ya funciona en este sistema.
dep_present() {
    local cmd="$1"
    case "$cmd" in
        qml6-module-qtquick-effects) _qml_dir_ok Effects ;;
        qml6-module-qtquick-layouts) _qml_dir_ok Layouts ;;
        qml6-module-qtquick-shapes) _qml_dir_ok Shapes ;;
        qml6-module-qtmultimedia) _qml_top_ok Multimedia ;;
        git) command -v git >/dev/null 2>&1 ;;
        *) command -v "$cmd" >/dev/null 2>&1 ;;
    esac
}

_qml_search_bases() {
    local entry
    for entry in "${QML2_IMPORT_PATH:-}:${QML_IMPORT_PATH:-}"; do
        [ -n "$entry" ] && printf '%s\n' "$entry"
    done | tr ':' '\n'
    printf '%s\n' \
        "/usr/lib/qt6/qml" "/usr/lib64/qt6/qml" \
        "/usr/lib/x86_64-linux-gnu/qt6/qml" \
        "/usr/lib/aarch64-linux-gnu/qt6/qml" \
        "/run/current-system/sw/lib/qt6/qml" \
        "/etc/profiles/per-user/${USER:-$(id -un 2>/dev/null || printf user)}/lib/qt6/qml" \
        "${HOME}/.nix-profile/lib/qt6/qml" \
        "${HOME}/.local/lib/qt6/qml"
}

_qml_dir_ok() {
    local mod="$1" base
    while IFS= read -r base; do
        [ -n "$base" ] && [ -d "$base/QtQuick/$mod" ] && return 0
    done < <(_qml_search_bases)
    # Fallback: qmlimportscanner/qmake6 si existen.
    if command -v qmake6 >/dev/null 2>&1; then
        base="$(qmake6 -query QT_INSTALL_QML 2>/dev/null || true)"
        [ -n "$base" ] && [ -d "$base/QtQuick/$mod" ] && return 0
    fi
    return 1
}

_qml_top_ok() {
    local mod="$1" base
    while IFS= read -r base; do
        [ -n "$base" ] && [ -d "$base/Qt$mod" ] && return 0
    done < <(_qml_search_bases)
    if command -v qmake6 >/dev/null 2>&1; then
        base="$(qmake6 -query QT_INSTALL_QML 2>/dev/null || true)"
        [ -n "$base" ] && [ -d "$base/Qt$mod" ] && return 0
    fi
    return 1
}

_pkg_for() {  # comando -> paquete en la familia actual ("" si no existe)
    local cmd="$1"
    case "$cmd" in
        quickshell) case "$DISTRO_FAMILY" in debian|arch|fedora|void) echo quickshell;; gentoo) echo gui-apps/quickshell;; *) echo "";; esac ;;
        matugen) case "$DISTRO_FAMILY" in debian|arch|fedora|void) echo matugen;; gentoo) echo gui-apps/matugen;; *) echo "";; esac ;;
        qml6-module-qtquick-effects|qml6-module-qtquick-layouts|qml6-module-qtquick-shapes)
            case "$DISTRO_FAMILY" in
                debian) echo "$cmd" ;;
                arch) echo qt6-declarative ;;
                fedora) echo qt6-qtdeclarative ;;
                opensuse) echo qt6-declarative-imports ;;
                gentoo) echo dev-qt/qtdeclarative ;;
                void) echo qt6-declarative ;;
                alpine) echo qt6-qtdeclarative ;;
                *) echo "" ;;
            esac ;;
        qml6-module-qtmultimedia)
            case "$DISTRO_FAMILY" in
                debian) echo qml6-module-qtmultimedia ;;
                arch|void) echo qt6-multimedia ;;
                fedora|alpine) echo qt6-qtmultimedia ;;
                opensuse) echo qt6-multimedia-imports ;;
                gentoo) echo dev-qt/qtmultimedia ;;
                *) echo "" ;;
            esac ;;
        python3) case "$DISTRO_FAMILY" in arch|steamos) echo python;; gentoo) echo dev-lang/python;; *) echo python3;; esac ;;
        go) case "$DISTRO_FAMILY" in debian) echo golang-go;; arch|opensuse|void|alpine) echo go;; fedora) echo golang;; gentoo) echo dev-lang/go;; *) echo "";; esac ;;
        inotifywait) case "$DISTRO_FAMILY" in gentoo) echo dev-util/inotify-tools;; *) echo inotify-tools;; esac ;;
        flock) case "$DISTRO_FAMILY" in gentoo) echo sys-apps/util-linux;; *) echo util-linux;; esac ;;
        git) case "$DISTRO_FAMILY" in gentoo) echo dev-vcs/git;; *) echo git;; esac ;;
        wl-paste) case "$DISTRO_FAMILY" in gentoo) echo gui-apps/wl-clipboard;; *) echo wl-clipboard;; esac ;;
        kreadconfig6) case "$DISTRO_FAMILY" in debian) echo libkf6config-bin;; arch) echo kconfig;; fedora|opensuse|bazzite|alpine) echo kf6-kconfig;; gentoo) echo kde-frameworks/kconfig;; void) echo kconfig;; *) echo "";; esac ;;
        kbuildsycoca6) case "$DISTRO_FAMILY" in debian) echo libkf6service-bin;; arch|void) echo kservice;; fedora|opensuse|bazzite|alpine) echo kf6-kservice;; gentoo) echo kde-frameworks/kservice;; *) echo "";; esac ;;
        curl) case "$DISTRO_FAMILY" in gentoo) echo net-misc/curl;; *) echo curl;; esac ;;
        mpv) case "$DISTRO_FAMILY" in gentoo) echo media-video/mpv;; *) echo mpv;; esac ;;
        cava) case "$DISTRO_FAMILY" in gentoo) echo media-sound/cava;; *) echo cava;; esac ;;
        ddcutil) case "$DISTRO_FAMILY" in gentoo) echo sys-apps/ddcutil;; *) echo ddcutil;; esac ;;
        qdbus6) case "$DISTRO_FAMILY" in debian) echo qdbus-qt6;; arch|void) echo qt6-tools;; fedora|bazzite|alpine) echo qt6-qttools;; opensuse) echo qt6-tools-qdbus;; gentoo) echo dev-qt/qttools;; *) echo "";; esac ;;
        gdbus) case "$DISTRO_FAMILY" in debian) echo libglib2.0-bin;; gentoo) echo dev-libs/glib;; void|alpine) echo glib;; *) echo glib2;; esac ;;
        dbus-monitor) case "$DISTRO_FAMILY" in debian) echo dbus-bin;; fedora|bazzite) echo dbus-tools;; opensuse) echo dbus-1;; gentoo) echo sys-apps/dbus;; void|alpine|arch|steamos) echo dbus;; *) echo "";; esac ;;
        kscreen-doctor) case "$DISTRO_FAMILY" in debian) echo libkscreen-bin;; arch|fedora|opensuse|bazzite|void|alpine) echo libkscreen;; gentoo) echo kde-plasma/libkscreen;; *) echo "";; esac ;;
        xdg-user-dir) case "$DISTRO_FAMILY" in gentoo) echo x11-misc/xdg-user-dirs;; *) echo xdg-user-dirs;; esac ;;
        flatpak) case "$DISTRO_FAMILY" in gentoo) echo sys-apps/flatpak;; *) echo flatpak;; esac ;;
        *) echo "" ;;
    esac
}

# --- Repositorios extra para quickshell/matugen ------------------------------
# curl y gpg suelen faltar en instalaciones mínimas; sin ellos no se puede
# verificar ni añadir un repositorio firmado. Sólo se instalan si hay apt/priv.
_ensure_apt_repo_tools() {
    command -v apt-get >/dev/null 2>&1 || return 1
    local -a missing=()
    command -v curl >/dev/null 2>&1 || missing+=(curl)
    command -v gpg >/dev/null 2>&1 || missing+=(gnupg)
    [ -d /etc/ssl/certs ] || missing+=(ca-certificates)
    [ "${#missing[@]}" -eq 0 ] && return 0
    _have_priv || return 1
    _priv apt-get update -y >/dev/null 2>&1 || true
    _priv apt-get install -y --no-install-recommends "${missing[@]}" >/dev/null 2>&1 || true
    command -v curl >/dev/null 2>&1 && command -v gpg >/dev/null 2>&1
}

_repo_url_ok() {
    local url="$1"
    if command -v curl >/dev/null 2>&1; then
        curl -fsIL --connect-timeout 10 --max-time 20 "$url" >/dev/null 2>&1
    elif command -v wget >/dev/null 2>&1; then
        wget -q --spider --timeout=20 "$url" >/dev/null 2>&1
    else
        return 1
    fi
}

_ubuntu_codename() {
    local suite="${DISTRO_UBUNTU_CODENAME:-${DISTRO_CODENAME:-}}"
    printf '%s\n' "$suite" | tr '[:upper:]' '[:lower:]'
}

_install_duxlabs_ppa() {
    local suite="$1"
    local base="https://ppa.launchpadcontent.net/duxlabs/dux-repo/ubuntu"
    _ensure_apt_repo_tools || {
        echo "AVISO: faltan curl/gpg con permisos para añadir el PPA de Dux Labs." >&2
        return 1
    }
    if ! _repo_url_ok "$base/dists/$suite/Release"; then
        echo "AVISO: el PPA de Dux Labs no publica paquetes para «$suite»; no lo añado." >&2
        return 1
    fi
    _priv install -dm755 /etc/apt/keyrings 2>/dev/null || true
    local key_fpr="6354D7C7146C2DD8F98892895ABFA2A5F21E824E"
    if curl -fsSL --connect-timeout 15 --max-time 30 \
            "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x${key_fpr}" \
            | gpg --dearmor 2>/dev/null \
            | _priv tee /etc/apt/keyrings/duxlabs-dux-repo.gpg >/dev/null; then
        printf 'deb [signed-by=/etc/apt/keyrings/duxlabs-dux-repo.gpg] %s %s main\n' \
            "$base" "$suite" \
            | _priv tee /etc/apt/sources.list.d/duxlabs-dux-repo.list >/dev/null || return 1
        return 0
    fi
    echo "AVISO: no pude descargar la clave del PPA de Dux Labs." >&2
    return 1
}

_install_dux_debian_obs() {
    local component="${1:-Debian_Testing}"
    local base="https://download.opensuse.org/repositories/home:/duxlabs-dev:/dux-repo/${component}"
    _ensure_apt_repo_tools || {
        echo "AVISO: faltan curl/gpg con permisos para añadir el repositorio OBS." >&2
        return 1
    }
    if ! _repo_url_ok "$base/Release"; then
        echo "AVISO: el repositorio OBS de Dux Labs ($component) no está disponible." >&2
        return 1
    fi
    _priv install -dm755 /etc/apt/keyrings 2>/dev/null || true
    if curl -fsSL --connect-timeout 15 --max-time 30 "$base/Release.key" \
            | gpg --dearmor 2>/dev/null \
            | _priv tee /etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg >/dev/null; then
        printf 'deb [signed-by=/etc/apt/keyrings/home-duxlabs-dev-dux-repo.gpg] %s/ /\n' \
            "$base" \
            | _priv tee /etc/apt/sources.list.d/dux-repo.list >/dev/null || return 1
        return 0
    fi
    echo "AVISO: no pude descargar la clave del repositorio OBS de Dux Labs." >&2
    return 1
}

ensure_repo() {
    case "$DISTRO_FAMILY" in
        debian)
            # Dux Labs: PPA en Ubuntu 26.04/26.10 y derivadas con esa base
            # (Linux Mint 23 usa UBUNTU_CODENAME=resolute); OBS en Debian
            # forky/sid (Qt 6.11). El OBS actual no es compatible con Qt 6.8
            # de Debian 13: ahí se compila Quickshell en espacio de usuario.
            is_ubuntu=0
            if [ "${DISTRO_ID:-}" = "ubuntu" ] || [ "${DISTRO_ID:-}" = "neon" ]; then
                is_ubuntu=1
            fi
            case " ${DISTRO_ID_LIKE:-} " in
                *" ubuntu "*) is_ubuntu=1 ;;
            esac
            if command -v quickshell >/dev/null 2>&1 \
                && command -v matugen >/dev/null 2>&1; then
                return 0
            fi
            if [ "$is_ubuntu" = "1" ]; then
                local suite
                suite="$(_ubuntu_codename)"
                if [ -z "$suite" ]; then
                    echo "AVISO: no pude deducir la suite de Ubuntu/Mint (VERSION_CODENAME/UBUNTU_CODENAME vacíos)." >&2
                    return 1
                fi
                _install_duxlabs_ppa "$suite" || return 1
                return 0
            fi
            case "${DISTRO_CODENAME:-${DISTRO_VERSION_ID:-}}" in
                forky|14)
                    _install_dux_debian_obs Debian_Testing || return 1 ;;
                sid|unstable)
                    _install_dux_debian_obs Debian_Unstable || return 1 ;;
                testing)
                    _install_dux_debian_obs Debian_Testing || return 1 ;;
                trixie|13|bookworm|12|bullseye|11|bookworm|"")
                    echo "AVISO: Debian ${DISTRO_CODENAME:-${DISTRO_VERSION_ID:-desconocida}} usa Qt 6.8 o anterior; el OBS de Dux Labs necesita Qt 6.11 y no es compatible." >&2
                    echo "       Se omite el repositorio; Quickshell se compilará en ~/.local si hace falta." >&2
                    return 1 ;;
                *)
                    echo "AVISO: sin repositorio compatible para Debian ${DISTRO_CODENAME:-${DISTRO_VERSION_ID:-desconocida}}; usando bootstrap de usuario." >&2
                    return 1 ;;
            esac ;;
        fedora)
            # F44+ trae quickshell y matugen oficiales; antes: COPR de quickshell.
            if command -v quickshell >/dev/null 2>&1 \
                && command -v matugen >/dev/null 2>&1; then
                return 0
            fi
            if ! command -v quickshell >/dev/null 2>&1; then
            case "${DISTRO_VERSION_ID:-}" in
                44|45|46|rawhide) ;;
                *)
                    if ! command -v dnf >/dev/null 2>&1; then return 1; fi
                    if ! dnf copr --help >/dev/null 2>&1; then
                        _priv dnf install -y dnf-plugins-core >/dev/null 2>&1 || true
                    fi
                    _priv dnf copr enable -y errornointernet/quickshell >/dev/null 2>&1 || true ;;
            esac
            fi ;;
        *) : ;;
    esac
}

_install_pkgs() {  # instala la lista con el gestor de la familia
    local pkgs=("$@")
    [ "${#pkgs[@]}" -gt 0 ] || return 0
    case "$DISTRO_FAMILY" in
        debian)
            command -v apt-get >/dev/null 2>&1 || { echo "AVISO: no hay apt-get en el PATH." >&2; return 1; }
            _priv apt-get update -y >/dev/null 2>&1 || true
            # Por paquete: un nombre malo no tumba la tanda entera.
            local p; for p in "${pkgs[@]}"; do
                _priv apt-get install -y --no-install-recommends "$p" >/dev/null 2>&1 \
                    || echo "AVISO: no pude instalar «$p» (¿existe en tus repos?)." >&2
            done ;;
        arch)
            command -v pacman >/dev/null 2>&1 || { echo "AVISO: no hay pacman en el PATH." >&2; return 1; }
            _priv pacman -Sy --noconfirm --needed "${pkgs[@]}" ;;
        fedora)
            command -v dnf >/dev/null 2>&1 || { echo "AVISO: no hay dnf en el PATH." >&2; return 1; }
            _priv dnf install -y "${pkgs[@]}" ;;
        opensuse)
            command -v zypper >/dev/null 2>&1 || { echo "AVISO: no hay zypper en el PATH." >&2; return 1; }
            _priv zypper --non-interactive install "${pkgs[@]}" ;;
        gentoo)
            command -v emerge >/dev/null 2>&1 || { echo "AVISO: no hay emerge en el PATH." >&2; return 1; }
            _priv emerge --ask=n "${pkgs[@]}" ;;
        void)
            command -v xbps-install >/dev/null 2>&1 || { echo "AVISO: no hay xbps-install en el PATH." >&2; return 1; }
            _priv xbps-install -Sy "${pkgs[@]}" ;;
        alpine)
            command -v apk >/dev/null 2>&1 || { echo "AVISO: no hay apk en el PATH." >&2; return 1; }
            _priv apk add --no-cache "${pkgs[@]}" ;;
        steamos)
            # Solo con consentimiento explícito: la raíz es de solo lectura y
            # todo lo instalado ahí desaparece con la próxima actualización.
            if [ "${KABUTO_STEAMOS_SYSTEM:-0}" != "1" ]; then
                echo "AVISO (SteamOS): no instalo paquetes del sistema sin KABUTO_STEAMOS_SYSTEM=1." >&2
                echo "       La raíz de SteamOS es de solo lectura y los paquetes se pierden" >&2
                echo "       en cada actualización. Ver la sección SteamOS del README." >&2
                return 1
            fi
            _priv steamos-readonly disable || true
            _priv pacman -Sy --noconfirm --needed "${pkgs[@]}" ;;
        bazzite)
            # Bazzite es Fedora Atomic: dnf sobre /usr falla con ROFS.
            # Vía persistente: Homebrew (ver user-bootstrap.sh).
            echo "AVISO (Bazzite): raíz inmutable; no uso dnf sobre /usr." >&2
            echo "       Uso Homebrew en espacio de usuario (persiste tras actualizar)." >&2
            return 1 ;;
        nixos)
            echo "AVISO (NixOS): sin gestor imperativo; instala con home-manager/nix-shell" >&2
            echo "       y vuelve a ejecutar: quickshell, matugen, qt6.qtdeclarative…" >&2
            return 1 ;;
        *)
            echo "AVISO: familia '$DISTRO_FAMILY' desconocida; instala a mano: ${pkgs[*]}" >&2
            return 1 ;;
    esac
}

# Instala lo que falte de la lista dada; los que no tengan paquete en esta
# familia se avisan con el remedio (bootstrap de usuario).
install_missing_deps() {
    local -a want=("$@") pkgs=() nopkg=() cmd pkg
    for cmd in "${want[@]}"; do
        dep_present "$cmd" && continue
        pkg="$(_pkg_for "$cmd")"
        if [ -n "$pkg" ]; then pkgs+=("$pkg"); else nopkg+=("$cmd"); fi
    done
    if [ "${#nopkg[@]}" -gt 0 ]; then
        echo "AVISO: sin paquete accionable en '$DISTRO_FAMILY' para: ${nopkg[*]}" >&2
        echo "       Quickshell y matugen se dejan en ~/.local con el bootstrap de usuario" >&2
        echo "       (ver README). La shell se instala igual; sin ellos no arranca." >&2
    fi
    [ "${#pkgs[@]}" -gt 0 ] && _install_pkgs "${pkgs[@]}" || true
}

# Flathub + grabadora de pantalla (la función que el README prometía).
ensure_flatpak_recorder() {
    command -v flatpak >/dev/null 2>&1 || return 0
    flatpak remote-add --if-not-exists --user flathub \
        https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1 || true
    if ! flatpak info --user com.dec05eba.gpu_screen_recorder >/dev/null 2>&1 \
        && ! flatpak info com.dec05eba.gpu_screen_recorder >/dev/null 2>&1; then
        flatpak install -y --user flathub com.dec05eba.gpu_screen_recorder >/dev/null 2>&1 \
            || echo "AVISO: no pude instalar GPU Screen Recorder (grabación de pantalla)." >&2
    fi
}

# Comando exacto para instalar paquetes de una familia (para mensajes).
install_hint() {
    local -a pkgs=("$@")
    [ "${#pkgs[@]}" -gt 0 ] || { printf 'nada\n'; return 0; }
    # Filtra vacíos (paquetes sin nombre en esta familia).
    local -a real=()
    local p
    for p in "${pkgs[@]}"; do [ -n "$p" ] && real+=("$p"); done
    [ "${#real[@]}" -gt 0 ] || { printf 'nada\n'; return 0; }
    pkgs=("${real[@]}")
    case "$DISTRO_FAMILY" in
        debian) printf 'sudo apt install %s\n' "${pkgs[*]}" ;;
        arch|steamos) printf 'sudo pacman -S %s\n' "${pkgs[*]}" ;;
        fedora|bazzite) printf 'sudo dnf install %s\n' "${pkgs[*]}" ;;
        opensuse) printf 'sudo zypper install %s\n' "${pkgs[*]}" ;;
        gentoo) printf 'sudo emerge %s\n' "${pkgs[*]}" ;;
        void) printf 'sudo xbps-install -S %s\n' "${pkgs[*]}" ;;
        alpine) printf 'sudo apk add %s\n' "${pkgs[*]}" ;;
        nixos) printf 'nix-shell -p %s\n' "${pkgs[*]}" ;;
        *) printf 'instala con tu gestor: %s\n' "${pkgs[*]}" ;;
    esac
}

# Punto de entrada que llama install.sh: requeridos (+KDE si toca) primero,
# opcionales después sin bloquear nunca.
ensure_dependencies() {
    # KABUTO_SKIP_DEPS=1: no tocar el gestor de paquetes ni descargar nada
    # (pruebas, entornos sin sudo o instalaciones a mano). Solo avisa lo que
    # falta. Se comprueba antes del bootstrap para no salir a la red en tests.
    if [ "${KABUTO_SKIP_DEPS:-0}" = "1" ]; then
        echo "AVISO: KABUTO_SKIP_DEPS=1: no instalo dependencias, solo aviso." >&2
        local -a all=("${DEPS_REQUIRED[@]}")
        if is_kde_session; then all+=("${DEPS_KDE[@]}"); fi
        local cmd
        for cmd in "${all[@]}"; do
            dep_present "$cmd" || echo "AVISO: falta $cmd (paquete: $(_pkg_for "$cmd"))." >&2
        done
        return 0
    fi
    # Sistemas inmutables: bootstrap completo en espacio de usuario.
    # Nunca toca /usr salvo KABUTO_STEAMOS_SYSTEM=1 en SteamOS.
    if [ "${DISTRO_FAMILY:-}" = "steamos" ] || [ "${DISTRO_FAMILY:-}" = "bazzite" ] \
        || [ "${DISTRO_FAMILY:-}" = "nixos" ] || [ "${DISTRO_IMMUTABLE:-0}" = "1" ]; then
        if declare -F user_bootstrap >/dev/null 2>&1; then
            user_bootstrap || true
        fi
        # La grabadora de pantalla (GPU Screen Recorder) va en Flatpak de
        # usuario también en sistemas inmutables: no toca /usr ni necesita
        # sudo, y es la que graba audio de forma fiable.
        ensure_flatpak_recorder || true
        if [ "${DISTRO_FAMILY:-}" = "steamos" ] && [ "${KABUTO_STEAMOS_SYSTEM:-0}" != "1" ]; then
            local -a missing=()
            local dep
            for dep in "${DEPS_REQUIRED[@]}"; do
                dep_present "$dep" || missing+=("$dep")
            done
            if is_kde_session; then
                for dep in "${DEPS_KDE[@]}"; do
                    dep_present "$dep" || missing+=("$dep")
                done
            fi
            if [ "${#missing[@]}" -gt 0 ]; then
                echo "AVISO (SteamOS): faltan dependencias en espacio de usuario: ${missing[*]}" >&2
                echo "       La raíz es de solo lectura y no se toca; revisa la red/repos" >&2
                echo "       o instálalas a mano en ~/.local (ver README §7.8)." >&2
            fi
            return 0
        fi
        if [ "${DISTRO_FAMILY:-}" = "steamos" ]; then
            echo "AVISO (SteamOS): KABUTO_STEAMOS_SYSTEM=1: además instalo paquetes del" >&2
            echo "       sistema con pacman (se perderán en la próxima actualización)." >&2
        fi
        # Bazzite/NixOS/ostree: no llamar al gestor del sistema.
        case "${DISTRO_FAMILY:-}" in
            steamos) ;;
            *) return 0 ;;
        esac
    fi
    ensure_repo || true
    local -a required=("${DEPS_REQUIRED[@]}")
    if is_kde_session; then required+=("${DEPS_KDE[@]}"); fi
    install_missing_deps "${required[@]}"
    # Kani es opt-in (KABUTO_RUNTIME=kani) y vive en su prefijo propio; el
    # defecto actual es el quickshell C++ del sistema.
    case "${KABUTO_RUNTIME:-quickshell}" in
        kani|qs-rs|qsrs)
            if declare -F user_qs_rs >/dev/null 2>&1; then
                user_qs_rs || true
            fi
            ;;
    esac
    # Si tras el gestor sigue faltando quickshell/matugen, bootstrap de usuario.
    if ! command -v quickshell >/dev/null 2>&1 || ! command -v matugen >/dev/null 2>&1; then
        if declare -F user_bootstrap >/dev/null 2>&1; then
            user_bootstrap || true
        fi
    fi
    install_missing_deps "${DEPS_OPTIONAL[@]}" || true
    ensure_flatpak_recorder || true
}
