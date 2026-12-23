#!/usr/bin/env bash
# Instala las dependencias de Caparazón Shell según la familia de la distro.
# Lo llama install.sh justo antes de require_*; si la familia es "unknown" o
# una dependencia no tiene paquete (quickshell/matugen en SteamOS), avisa con
# el remedio exacto y deja que el instalador siga: la shell se copia igual y
# el servicio avisa si quickshell no aparece en el PATH.
#
# SteamOS: la raíz va en solo lectura (steamos-readonly). Este script NUNCA
# desactiva el solo-lectura por su cuenta: si detecta SteamOS, avisa de que
# los paquetes del sistema se pierden en cada actualización y deja que el
# usuario decida con CAPARAZON_STEAMOS_SYSTEM=1 (ver README, modo SteamOS).
set -u

# Bootstrap de SteamOS (todo en espacio de usuario, persistente). Se carga
# siempre; solo se ejecuta en familia steamos desde ensure_dependencies().
# shellcheck source=/dev/null
source "${BASH_SOURCE[0]%/*}/steamos-bootstrap.sh" 2>/dev/null || true

DEPS_REQUIRED=(quickshell qml6-module-qtquick-effects qml6-module-qtquick-layouts
    qml6-module-qtquick-shapes python3 python3-dateutil python3-gi inotifywait
    flock git wl-paste)
DEPS_KDE=(kreadconfig6)
DEPS_OPTIONAL=(matugen curl mpv cava ddcutil qdbus6 gdbus dbus-monitor
    kscreen-doctor playerctl xdg-user-dir flatpak)

_pkg_for() {  # comando -> paquete en la familia actual ("" si no existe)
    local cmd="$1"
    case "$cmd" in
        quickshell) case "$DISTRO_FAMILY" in debian|arch|fedora) echo quickshell;; *) echo "";; esac ;;
        qml6-module-qtquick-effects|qml6-module-qtquick-layouts|qml6-module-qtquick-shapes)
            case "$DISTRO_FAMILY" in
                debian) echo "$cmd" ;;
                arch) echo qt6-declarative ;;
                fedora) echo qt6-qtquickcontrols2 ;;
                *) echo "" ;;
            esac ;;
        matugen) case "$DISTRO_FAMILY" in debian|arch|fedora) echo matugen;; *) echo "";; esac ;;
        python3) case "$DISTRO_FAMILY" in arch|steamos) echo python;; *) echo python3;; esac ;;
        python3-dateutil) case "$DISTRO_FAMILY" in arch|steamos) echo python-dateutil;; *) echo python3-dateutil;; esac ;;
        python3-gi) case "$DISTRO_FAMILY" in arch|steamos) echo python-gobject;; *) echo python3-gi;; esac ;;
        inotifywait) echo inotify-tools ;;
        flock) echo util-linux ;;
        git) echo git ;;
        wl-paste) echo wl-clipboard ;;
        kreadconfig6) case "$DISTRO_FAMILY" in debian) echo libkf6config-bin;; arch) echo kconfig;; fedora) echo kf6-kconfig;; *) echo "";; esac ;;
        curl) echo curl ;;
        mpv) echo mpv ;;
        cava) echo cava ;;
        ddcutil) echo ddcutil ;;
        qdbus6) case "$DISTRO_FAMILY" in debian) echo qdbus-qt6;; arch) echo qt6-tools;; fedora) echo qt6-qttools;; *) echo "";; esac ;;
        gdbus) case "$DISTRO_FAMILY" in debian) echo libglib2.0-bin;; *) echo glib2;; esac ;;
        dbus-monitor) case "$DISTRO_FAMILY" in debian) echo dbus-bin;; arch|steamos) echo dbus;; fedora) echo dbus-tools;; *) echo "";; esac ;;
        kscreen-doctor) case "$DISTRO_FAMILY" in debian) echo libkscreen-bin;; arch|fedora) echo libkscreen;; *) echo "";; esac ;;
        playerctl) echo playerctl ;;
        xdg-user-dir) case "$DISTRO_FAMILY" in debian) echo xdg-user-dirs;; *) echo xdg-user-dirs;; esac ;;
        flatpak) echo flatpak ;;
        *) echo "" ;;
    esac
}

_install_pkgs() {  # instala la lista con el gestor de la familia
    local pkgs=("$@")
    [ "${#pkgs[@]}" -gt 0 ] || return 0
    case "$DISTRO_FAMILY" in
        debian)
            command -v apt-get >/dev/null 2>&1 || { echo "AVISO: no hay apt-get en el PATH." >&2; return 1; }
            sudo apt-get update -y && sudo apt-get install -y "${pkgs[@]}" ;;
        arch)
            command -v pacman >/dev/null 2>&1 || { echo "AVISO: no hay pacman en el PATH." >&2; return 1; }
            sudo pacman -Sy --noconfirm --needed "${pkgs[@]}" ;;
        fedora)
            command -v dnf >/dev/null 2>&1 || { echo "AVISO: no hay dnf en el PATH." >&2; return 1; }
            sudo dnf install -y "${pkgs[@]}" ;;
        steamos)
            # Solo con consentimiento explícito: la raíz es de solo lectura y
            # todo lo instalado ahí desaparece con la próxima actualización.
            if [ "${CAPARAZON_STEAMOS_SYSTEM:-0}" != "1" ]; then
                echo "AVISO (SteamOS): no instalo paquetes del sistema sin CAPARAZON_STEAMOS_SYSTEM=1." >&2
                echo "       La raíz de SteamOS es de solo lectura y los paquetes se pierden" >&2
                echo "       en cada actualización. Ver la sección SteamOS del README." >&2
                return 1
            fi
            sudo steamos-readonly disable || true
            sudo pacman -Sy --noconfirm --needed "${pkgs[@]}" ;;
        *)
            echo "AVISO: familia '$DISTRO_FAMILY' desconocida; instala a mano: ${pkgs[*]}" >&2
            return 1 ;;
    esac
}

# Instala lo que falte de la lista dada; los que no tengan paquete en esta
# familia se avisan con el remedio (compilar desde el repo oficial).
install_missing_deps() {
    local -a want=("$@") pkgs=() nopkg=() cmd pkg
    for cmd in "${want[@]}"; do
        command -v "$cmd" >/dev/null 2>&1 && continue
        pkg="$(_pkg_for "$cmd")"
        if [ -n "$pkg" ]; then pkgs+=("$pkg"); else nopkg+=("$cmd"); fi
    done
    if [ "${#nopkg[@]}" -gt 0 ]; then
        echo "AVISO: sin paquete en '$DISTRO_FAMILY' para: ${nopkg[*]}" >&2
        echo "       Quickshell y matugen se compilan desde sus repos oficiales" >&2
        echo "       (ver README §6). La shell se instala igual; sin ellos no arranca." >&2
    fi
    [ "${#pkgs[@]}" -gt 0 ] && _install_pkgs "${pkgs[@]}" || true
}

# Punto de entrada que llama install.sh: requeridos (+KDE si toca) primero,
# opcionales después sin bloquear nunca.
ensure_dependencies() {
    # SteamOS: bootstrap completo en espacio de usuario (Quickshell/matugen
    # en ~/.local). Nunca toca /usr salvo CAPARAZON_STEAMOS_SYSTEM=1, y aun
    # así el bootstrap corre primero para dejar lo persistente listo.
    if [ "${DISTRO_FAMILY:-}" = "steamos" ]; then
        if declare -F steamos_bootstrap >/dev/null 2>&1; then
            steamos_bootstrap || true
        fi
        if [ "${CAPARAZON_SKIP_DEPS:-0}" = "1" ]; then
            return 0
        fi
        if [ "${CAPARAZON_STEAMOS_SYSTEM:-0}" != "1" ]; then
            echo "AVISO (SteamOS): no instalo paquetes del sistema (raíz de solo lectura;" >&2
            echo "       se perderían en la próxima actualización). Lo que falte va en" >&2
            echo "       ~/.local: ver README §7.8." >&2
            return 0
        fi
        echo "AVISO (SteamOS): CAPARAZON_STEAMOS_SYSTEM=1: además instalo paquetes del" >&2
        echo "       sistema con pacman (se perderán en la próxima actualización)." >&2
    fi
    # CAPARAZON_SKIP_DEPS=1: no tocar el gestor de paquetes (pruebas,
    # entornos sin sudo o instalaciones a mano). Solo avisa lo que falta.
    if [ "${CAPARAZON_SKIP_DEPS:-0}" = "1" ]; then
        echo "AVISO: CAPARAZON_SKIP_DEPS=1: no instalo dependencias, solo aviso." >&2
        local -a all=("${DEPS_REQUIRED[@]}")
        if is_kde_session; then all+=("${DEPS_KDE[@]}"); fi
        local cmd
        for cmd in "${all[@]}"; do
            command -v "$cmd" >/dev/null 2>&1 || echo "AVISO: falta $cmd (paquete: $(_pkg_for "$cmd"))." >&2
        done
        return 0
    fi
    local -a required=("${DEPS_REQUIRED[@]}")
    if is_kde_session; then required+=("${DEPS_KDE[@]}"); fi
    install_missing_deps "${required[@]}"
    install_missing_deps "${DEPS_OPTIONAL[@]}" || true
}
