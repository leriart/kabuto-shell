#!/usr/bin/env bash
# Detecta la familia de la distro para el instalador multiplataforma.
# Lo lee install.sh: define DISTRO_FAMILY (debian|arch|fedora|steamos|unknown)
# y DISTRO_ID. SteamOS se detecta por ID=steamos antes que por su base Arch.
detect_distro() {
    local os_release="${CAPARAZON_OS_RELEASE:-/etc/os-release}"
    DISTRO_ID="" DISTRO_FAMILY="unknown"
    [ -r "$os_release" ] || return 0
    DISTRO_ID="$(sed -n 's/^ID=//p' "$os_release" | head -n1 | tr -d '"')"
    local id_like
    id_like="$(sed -n 's/^ID_LIKE=//p' "$os_release" | head -n1 | tr -d '"')"
    if [ "$DISTRO_ID" = "steamos" ]; then
        DISTRO_FAMILY="steamos"
        return 0
    fi
    local candidate
    for candidate in "$DISTRO_ID" $id_like; do
        case "$candidate" in
            debian|ubuntu) DISTRO_FAMILY="debian"; return 0 ;;
            arch|manjaro|endeavouros|garuda) DISTRO_FAMILY="arch"; return 0 ;;
            fedora|rhel|centos) DISTRO_FAMILY="fedora"; return 0 ;;
        esac
    done
}
