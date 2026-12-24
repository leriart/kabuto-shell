"""Mapa de dependencias de Caparazón Shell por familia de distro.

El instalador principal (``packaging/install-deps.sh``) usa la MISMA tabla
que este módulo: si cambias un nombre aquí, cámbialo también allí (hay un
test de contrato que lo verifica). La idea es simple: un solo sitio que
traduce «necesito X para Y» a nombres de paquete reales según la familia
detectada, y los sistemas inmutables (SteamOS, Bazzite/Fedora Atomic,
NixOS) quedan como casos aparte porque su raíz no admite paquetes del
sistema persistentes.

Familias: debian, arch, fedora, opensuse, gentoo, void, alpine, steamos,
bazzite, nixos, unknown.
"""

from __future__ import annotations

# Familias que el instalador sabe atender. ``steamos``/``bazzite``/``nixos``
# son las familias inmutables: su raíz no admite paquetes persistentes del
# sistema, así que el runtime va entero a $HOME.
FAMILIES = (
    "debian",
    "arch",
    "fedora",
    "opensuse",
    "gentoo",
    "void",
    "alpine",
    "steamos",
    "bazzite",
    "nixos",
    "unknown",
)

# Comando -> nombre de paquete por familia. ``None`` en una familia significa
# «no existe en los repos: hay que compilarlo o viene de un repo aparte».
# Las claves son *comandos* cuando el programa es un ejecutable; para los que
# no lo son (módulos QML, módulos Python) la clave es el nombre del módulo y
# el check real es de importabilidad, no de PATH (ver install-deps.sh).
PACKAGE_MAP: dict[str, dict[str, str | None]] = {
    "quickshell": {
        "debian": "quickshell",
        "arch": "quickshell",
        "fedora": "quickshell",
        "opensuse": "quickshell",
        "gentoo": "gui-apps/quickshell",
        "void": "quickshell",
        "alpine": "quickshell",
        "steamos": None,
        "bazzite": None,
        "nixos": None,
    },
    "qml6-module-qtquick-effects": {
        "debian": "qml6-module-qtquick-effects",
        "arch": "qt6-declarative",
        "fedora": "qt6-declarative",
        "opensuse": "qt6-declarative",
        "gentoo": "dev-qt/qtdeclarative",
        "void": "qt6-declarative",
        "alpine": "qt6-qtdeclarative",
        "steamos": None,
        "bazzite": None,
        "nixos": None,
    },
    "qml6-module-qtquick-layouts": {
        "debian": "qml6-module-qtquick-layouts",
        "arch": "qt6-declarative",
        "fedora": "qt6-declarative",
        "opensuse": "qt6-declarative",
        "gentoo": "dev-qt/qtdeclarative",
        "void": "qt6-declarative",
        "alpine": "qt6-qtdeclarative",
        "steamos": None,
        "bazzite": None,
        "nixos": None,
    },
    "qml6-module-qtquick-shapes": {
        "debian": "qml6-module-qtquick-shapes",
        "arch": "qt6-declarative",
        "fedora": "qt6-declarative",
        "opensuse": "qt6-declarative",
        "gentoo": "dev-qt/qtdeclarative",
        "void": "qt6-declarative",
        "alpine": "qt6-qtdeclarative",
        "steamos": None,
        "bazzite": None,
        "nixos": None,
    },
    "qml6-module-qtmultimedia": {
        "debian": "qml6-module-qtmultimedia",
        "arch": "qt6-multimedia",
        "fedora": "qt6-qtmultimedia",
        "opensuse": "qt6-multimedia",
        "gentoo": "dev-qt/qtmultimedia",
        "void": "qt6-multimedia",
        "alpine": "qt6-qtmultimedia",
        "steamos": None,
        "bazzite": None,
        "nixos": None,
    },
    "matugen": {
        "debian": "matugen",
        "arch": "matugen",
        "fedora": "matugen",
        "opensuse": "matugen",
        "gentoo": "gui-apps/matugen",
        "void": "matugen",
        "alpine": "matugen",
        "steamos": None,
        "bazzite": None,
        "nixos": None,
    },
    "python3": {
        "debian": "python3",
        "arch": "python",
        "fedora": "python3",
        "opensuse": "python3",
        "gentoo": "dev-lang/python",
        "void": "python3",
        "alpine": "python3",
        "steamos": "python",
        "bazzite": "python3",
        "nixos": None,
    },
    "python3-dateutil": {
        "debian": "python3-dateutil",
        "arch": "python-dateutil",
        "fedora": "python3-dateutil",
        "opensuse": "python3-dateutil",
        "gentoo": "dev-python/python-dateutil",
        "void": "python3-dateutil",
        "alpine": "py3-dateutil",
        "steamos": "python-dateutil",
        "bazzite": "python3-dateutil",
        "nixos": None,
    },
    "python3-gi": {
        "debian": "python3-gi",
        "arch": "python-gobject",
        "fedora": "python3-gobject",
        "opensuse": "python3-gobject",
        "gentoo": "dev-python/pygobject",
        "void": "python3-gi",
        "alpine": "py3-gobject3",
        "steamos": "python-gobject",
        "bazzite": "python3-gobject",
        "nixos": None,
    },
    "inotifywait": {
        "debian": "inotify-tools",
        "arch": "inotify-tools",
        "fedora": "inotify-tools",
        "opensuse": "inotify-tools",
        "gentoo": "dev-util/inotify-tools",
        "void": "inotify-tools",
        "alpine": "inotify-tools",
        "steamos": "inotify-tools",
        "bazzite": "inotify-tools",
        "nixos": None,
    },
    "flock": {
        "debian": "util-linux",
        "arch": "util-linux",
        "fedora": "util-linux",
        "opensuse": "util-linux",
        "gentoo": "sys-apps/util-linux",
        "void": "util-linux",
        "alpine": "util-linux",
        "steamos": "util-linux",
        "bazzite": "util-linux",
        "nixos": None,
    },
    "git": {
        "debian": "git",
        "arch": "git",
        "fedora": "git",
        "opensuse": "git",
        "gentoo": "dev-vcs/git",
        "void": "git",
        "alpine": "git",
        "steamos": "git",
        "bazzite": "git",
        "nixos": None,
    },
    "kreadconfig6": {
        "debian": "libkf6config-bin",
        "arch": "kconfig",
        "fedora": "kf6-kconfig",
        "opensuse": "kf6-kconfig",
        "gentoo": "kde-frameworks/kconfig",
        "void": "kconfig",
        "alpine": "kf6-kconfig",
        "steamos": None,
        "bazzite": "kf6-kconfig",
        "nixos": None,
    },
    "kbuildsycoca6": {
        "debian": "libkf6service-bin",
        "arch": "kservice",
        "fedora": "kf6-kservice",
        "opensuse": "kf6-kservice",
        "gentoo": "kde-frameworks/kservice",
        "void": "kservice",
        "alpine": "kf6-kservice",
        "steamos": None,
        "bazzite": "kf6-kservice",
        "nixos": None,
    },
    "curl": {
        "debian": "curl",
        "arch": "curl",
        "fedora": "curl",
        "opensuse": "curl",
        "gentoo": "net-misc/curl",
        "void": "curl",
        "alpine": "curl",
        "steamos": "curl",
        "bazzite": "curl",
        "nixos": None,
    },
    "wl-paste": {
        "debian": "wl-clipboard",
        "arch": "wl-clipboard",
        "fedora": "wl-clipboard",
        "opensuse": "wl-clipboard",
        "gentoo": "gui-apps/wl-clipboard",
        "void": "wl-clipboard",
        "alpine": "wl-clipboard",
        "steamos": "wl-clipboard",
        "bazzite": "wl-clipboard",
        "nixos": None,
    },
    "mpv": {
        "debian": "mpv",
        "arch": "mpv",
        "fedora": "mpv",
        "opensuse": "mpv",
        "gentoo": "media-video/mpv",
        "void": "mpv",
        "alpine": "mpv",
        "steamos": "mpv",
        "bazzite": "mpv",
        "nixos": None,
    },
    "cava": {
        "debian": "cava",
        "arch": "cava",
        "fedora": "cava",
        "opensuse": "cava",
        "gentoo": "media-sound/cava",
        "void": "cava",
        "alpine": "cava",
        "steamos": "cava",
        "bazzite": "cava",
        "nixos": None,
    },
    "ddcutil": {
        "debian": "ddcutil",
        "arch": "ddcutil",
        "fedora": "ddcutil",
        "opensuse": "ddcutil",
        "gentoo": "sys-apps/ddcutil",
        "void": "ddcutil",
        "alpine": "ddcutil",
        "steamos": "ddcutil",
        "bazzite": "ddcutil",
        "nixos": None,
    },
    "qdbus6": {
        "debian": "qdbus-qt6",
        "arch": "qt6-tools",
        "fedora": "qt6-qttools",
        "opensuse": "qt6-tools",
        "gentoo": "dev-qt/qttools",
        "void": "qt6-tools",
        "alpine": "qt6-qttools",
        "steamos": None,
        "bazzite": "qt6-qttools",
        "nixos": None,
    },
    "gdbus": {
        "debian": "libglib2.0-bin",
        "arch": "glib2",
        "fedora": "glib2",
        "opensuse": "glib2",
        "gentoo": "dev-libs/glib",
        "void": "glib",
        "alpine": "glib",
        "steamos": "glib2",
        "bazzite": "glib2",
        "nixos": None,
    },
    "dbus-monitor": {
        "debian": "dbus-bin",
        "arch": "dbus",
        "fedora": "dbus-tools",
        "opensuse": "dbus-1",
        "gentoo": "sys-apps/dbus",
        "void": "dbus",
        "alpine": "dbus",
        "steamos": "dbus",
        "bazzite": "dbus-tools",
        "nixos": None,
    },
    "kscreen-doctor": {
        "debian": "libkscreen-bin",
        "arch": "libkscreen",
        "fedora": "libkscreen",
        "opensuse": "libkscreen",
        "gentoo": "kde-plasma/libkscreen",
        "void": "libkscreen",
        "alpine": "libkscreen",
        "steamos": None,
        "bazzite": "libkscreen",
        "nixos": None,
    },
    "playerctl": {
        "debian": "playerctl",
        "arch": "playerctl",
        "fedora": "playerctl",
        "opensuse": "playerctl",
        "gentoo": "media-sound/playerctl",
        "void": "playerctl",
        "alpine": "playerctl",
        "steamos": "playerctl",
        "bazzite": "playerctl",
        "nixos": None,
    },
    "xdg-user-dir": {
        "debian": "xdg-user-dirs",
        "arch": "xdg-user-dirs",
        "fedora": "xdg-user-dirs",
        "opensuse": "xdg-user-dirs",
        "gentoo": "x11-misc/xdg-user-dirs",
        "void": "xdg-user-dirs",
        "alpine": "xdg-user-dirs",
        "steamos": "xdg-user-dirs",
        "bazzite": "xdg-user-dirs",
        "nixos": None,
    },
    "flatpak": {
        "debian": "flatpak",
        "arch": "flatpak",
        "fedora": "flatpak",
        "opensuse": "flatpak",
        "gentoo": "sys-apps/flatpak",
        "void": "flatpak",
        "alpine": "flatpak",
        "steamos": "flatpak",
        "bazzite": "flatpak",
        "nixos": None,
    },
}

# Qué hace falta de verdad para que la shell arranque, por familia. Lo demás
# (grabación con GPU Screen Recorder, brillo DDC/CI, espectro...) es opcional:
# la shell arranca sin ello y solo pierde esa función concreta.
REQUIRED_PACKAGES: frozenset[str] = frozenset(
    {
        "quickshell",
        "qml6-module-qtquick-effects",
        "qml6-module-qtquick-layouts",
        "qml6-module-qtquick-shapes",
        "qml6-module-qtmultimedia",
        "python3",
        "python3-dateutil",
        "python3-gi",
        "inotifywait",
        "flock",
        "git",
        "wl-paste",
    }
)

# Dependencias que solo usa la sesión Plasma (tema dinámico accent-theme).
# Sin kreadconfig6 el tema no puede leer el acento de KDE: el instalador lo
# exige solo ahí, igual que hacía el script original.
KDE_REQUIRED = frozenset({"kreadconfig6"})

# Dependencias opcionales por funcionalidad. El instalador las ofrece, pero
# nunca bloquea la instalación si faltan.
OPTIONAL_PACKAGES: frozenset[str] = frozenset(
    PACKAGE_MAP.keys() - REQUIRED_PACKAGES - KDE_REQUIRED
)


def detect_family(
    os_release: dict[str, str] | None = None,
    ostree_booted: bool = False,
) -> str:
    """Devuelve la familia de la distro a partir de /etc/os-release.

    SteamOS y Bazzite se detectan por ``ID`` exacto antes que por su base:
    su raíz es de solo lectura, así que hay que tratarlos aparte aunque por
    dentro sean Arch/Fedora. Todo lo demás mapea por ``ID_LIKE``/``ID``;
    si no casa con ninguna, devuelve ``unknown`` y el instalador no toca el
    gestor de paquetes.
    """
    if os_release is None:
        os_release = read_os_release()
    distro_id = os_release.get("ID", "").strip().lower()
    if distro_id == "steamos":
        return "steamos"
    if distro_id == "bazzite":
        return "bazzite"
    if distro_id == "nixos":
        return "nixos"
    if ostree_booted and distro_id in ("", "fedora"):
        return "bazzite"
    candidates = [
        distro_id,
        *[part.strip().lower() for part in os_release.get("ID_LIKE", "").split()],
    ]
    for candidate in candidates:
        if candidate in ("debian", "ubuntu", "linuxmint", "pop", "zorin"):
            return "debian"
        if candidate in ("arch", "manjaro", "endeavouros", "garuda", "cachyos"):
            return "arch"
        if candidate in ("fedora", "rhel", "centos", "nobara"):
            return "fedora"
        if candidate.startswith("opensuse") or candidate in ("sles", "sled"):
            return "opensuse"
        if candidate == "gentoo":
            return "gentoo"
        if candidate == "void":
            return "void"
        if candidate == "alpine":
            return "alpine"
    return "unknown"


def read_os_release(path: str = "/etc/os-release") -> dict[str, str]:
    """Lee /etc/os-release como dict ID/ID_LIKE/...; vacío si no se puede."""
    result: dict[str, str] = {}
    try:
        with open(path, encoding="utf-8", errors="ignore") as handle:
            for raw_line in handle:
                line = raw_line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                key, value = line.split("=", 1)
                result[key.strip()] = value.strip().strip('"').strip("'")
    except OSError:
        return {}
    return result


def package_for(command: str, family: str) -> str | None:
    """Nombre de paquete que aporta ``command`` en ``family`` (None si no hay)."""
    entry = PACKAGE_MAP.get(command)
    if entry is None:
        return None
    return entry.get(family)


def packages_for(commands, family: str) -> list[str]:
    """Paquetes únicos para ``commands`` en ``family``, sin los que no existen."""
    seen: set[str] = set()
    result: list[str] = []
    for command in commands:
        name = package_for(command, family)
        if name and name not in seen:
            seen.add(name)
            result.append(name)
    return result


def missing_packages(commands, family: str, available: set[str]) -> list[str]:
    """Paquetes de ``commands`` que aún no están disponibles en el sistema."""
    return [name for name in packages_for(commands, family) if name not in available]
