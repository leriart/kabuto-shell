"""Mapa de dependencias de Caparazón Shell por familia de distro.

El instalador principal (install.sh) usa este módulo para saber qué paquetes
pedirle al gestor de cada familia en vez de adivinar comandos APT. La idea es
simple: un solo sitio que traduce «necesito X para Y» a nombres de paquete
reales según la familia detectada, y SteamOS queda como caso aparte porque su
raíz va en solo lectura y los paquetes del sistema se pierden en cada
actualización de SteamOS.
"""

from __future__ import annotations

# Familias que el instalador sabe atender. ``steamos`` es la familia especial:
# su raíz no admite paquetes persistentes del sistema.
FAMILIES = ("debian", "arch", "fedora", "steamos", "unknown")

# Comando -> nombre de paquete por familia. ``None`` en una familia significa
# «no existe en los repos: hay que compilarlo o viene de un repo aparte».
PACKAGE_MAP: dict[str, dict[str, str | None]] = {
    "quickshell": {
        "debian": "quickshell",
        "arch": "quickshell",
        "fedora": "quickshell",
        "steamos": None,
    },
    "qml6-module-qtquick-effects": {
        "debian": "qml6-module-qtquick-effects",
        "arch": "qt6-declarative",
        "fedora": "qt6-qtquickcontrols2",
        "steamos": None,
    },
    "qml6-module-qtquick-layouts": {
        "debian": "qml6-module-qtquick-layouts",
        "arch": "qt6-declarative",
        "fedora": "qt6-qtquickcontrols2",
        "steamos": None,
    },
    "qml6-module-qtquick-shapes": {
        "debian": "qml6-module-qtquick-shapes",
        "arch": "qt6-declarative",
        "fedora": "qt6-qtquickcontrols2",
        "steamos": None,
    },
    "matugen": {
        "debian": "matugen",
        "arch": "matugen",
        "fedora": "matugen",
        "steamos": None,
    },
    "python3": {
        "debian": "python3",
        "arch": "python",
        "fedora": "python3",
        "steamos": "python",
    },
    "python3-dateutil": {
        "debian": "python3-dateutil",
        "arch": "python-dateutil",
        "fedora": "python3-dateutil",
        "steamos": "python-dateutil",
    },
    "python3-gi": {
        "debian": "python3-gi",
        "arch": "python-gobject",
        "fedora": "python3-gobject",
        "steamos": "python-gobject",
    },
    "inotifywait": {
        "debian": "inotify-tools",
        "arch": "inotify-tools",
        "fedora": "inotify-tools",
        "steamos": "inotify-tools",
    },
    "flock": {
        "debian": "util-linux",
        "arch": "util-linux",
        "fedora": "util-linux",
        "steamos": "util-linux",
    },
    "git": {
        "debian": "git",
        "arch": "git",
        "fedora": "git",
        "steamos": "git",
    },
    "kreadconfig6": {
        "debian": "libkf6config-bin",
        "arch": "kconfig",
        "fedora": "kf6-kconfig",
        "steamos": None,
    },
    "kbuildsycoca6": {
        "debian": "libkf6service-bin",
        "arch": "kservice",
        "fedora": "kf6-kservice",
        "steamos": None,
    },
    "curl": {
        "debian": "curl",
        "arch": "curl",
        "fedora": "curl",
        "steamos": "curl",
    },
    "wl-paste": {
        "debian": "wl-clipboard",
        "arch": "wl-clipboard",
        "fedora": "wl-clipboard",
        "steamos": "wl-clipboard",
    },
    "mpv": {
        "debian": "mpv",
        "arch": "mpv",
        "fedora": "mpv",
        "steamos": "mpv",
    },
    "cava": {
        "debian": "cava",
        "arch": "cava",
        "fedora": "cava",
        "steamos": "cava",
    },
    "ddcutil": {
        "debian": "ddcutil",
        "arch": "ddcutil",
        "fedora": "ddcutil",
        "steamos": "ddcutil",
    },
    "qdbus6": {
        "debian": "qdbus-qt6",
        "arch": "qt6-tools",
        "fedora": "qt6-qttools",
        "steamos": None,
    },
    "gdbus": {
        "debian": "libglib2.0-bin",
        "arch": "glib2",
        "fedora": "glib2",
        "steamos": "glib2",
    },
    "dbus-monitor": {
        "debian": "dbus-bin",
        "arch": "dbus",
        "fedora": "dbus-tools",
        "steamos": "dbus",
    },
    "kscreen-doctor": {
        "debian": "libkscreen-bin",
        "arch": "libkscreen",
        "fedora": "libkscreen",
        "steamos": None,
    },
    "playerctl": {
        "debian": "playerctl",
        "arch": "playerctl",
        "fedora": "playerctl",
        "steamos": "playerctl",
    },
    "xdg-user-dir": {
        "debian": "xdg-user-dirs",
        "arch": "xdg-user-dirs",
        "fedora": "xdg-user-dirs",
        "steamos": "xdg-user-dirs",
    },
    "flatpak": {
        "debian": "flatpak",
        "arch": "flatpak",
        "fedora": "flatpak",
        "steamos": "flatpak",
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


def detect_family(os_release: dict[str, str] | None = None) -> str:
    """Devuelve la familia de la distro a partir de /etc/os-release.

    SteamOS se detecta por ``ID=steamos`` antes que por su base Arch: su raíz
    es de solo lectura, así que hay que tratarlo aparte aunque por dentro sea
    Arch. Todo lo demás mapea por ``ID_LIKE``/``ID`` a debian, arch o fedora;
    si no casa con ninguna, devuelve ``unknown`` y el instalador no toca el
    gestor de paquetes.
    """
    if os_release is None:
        os_release = read_os_release()
    distro_id = os_release.get("ID", "").strip().lower()
    if distro_id == "steamos":
        return "steamos"
    candidates = [
        distro_id,
        *[part.strip().lower() for part in os_release.get("ID_LIKE", "").split()],
    ]
    for candidate in candidates:
        if candidate in ("debian", "ubuntu"):
            return "debian"
        if candidate in ("arch", "manjaro", "endeavouros", "garuda"):
            return "arch"
        if candidate in ("fedora", "rhel", "centos"):
            return "fedora"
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
