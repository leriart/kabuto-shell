#!/bin/bash
# Kabuto Shell — instalador de la shell de escritorio (fork de Kabuto Shell).
#
#   ./install.sh [-y|--yes] [instalar|desinstalar]
#                             instala la shell, el backend Go, el puente de
#                             escritorios, el arranque automatico y el tema
#                             KDE/accent-theme
#   ./install.sh desinstalar  quita lo que instalo este script
#
# Kabuto Shell es una shell para KDE Plasma 6 Wayland. Multi-distro: detecta
# la familia (debian/arch/fedora/opensuse/gentoo/void/alpine/steamos/bazzite/
# nixos) y resuelve dependencias con el gestor correcto (packaging/). En
# sistemas inmutables (SteamOS, Bazzite) no toca el sistema: todo el runtime
# va a $HOME (packaging/user-bootstrap.sh).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/distro-detect.sh"
source "$SCRIPT_DIR/packaging/install-deps.sh"
detect_distro || true

REPO="$SCRIPT_DIR"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
SHELL_DIR="$CONFIG_HOME/quickshell/kabuto"
AUTOSTART_DIR="$CONFIG_HOME/autostart"
BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
UPDATE_CONF="$CONFIG_HOME/kabuto/update.conf"
KWIN_DIR="$DATA_HOME/kwin/scripts/kabutodesktops/contents/code"
KWIN_HANDHELD_DIR="$DATA_HOME/kwin/scripts/kabutohandheld"
# Resumen del instalador: 1 si el portal de notificaciones quedó enrutado a GTK.
NOTIFICATION_PORTAL_CONFIGURED=0
APP_THEME_SOURCE_DIR="$REPO/integration/theme/app-theme"
APP_THEME_CONFIG_DIR="$CONFIG_HOME/kabuto/app-theme"
KDE_THEME_SOURCE="$REPO/integration/kde"

ACCENT_THEME_REPO="${ACCENT_THEME_REPO:-https://github.com/ezku100/accent-theme.git}"
ACCENT_THEME_SOURCE="${ACCENT_THEME_SOURCE:-$DATA_HOME/accent-theme/source}"
ACCENT_THEME_BIN="$BIN_DIR/accent-theme"
ACCENT_THEME_DESCRIPTOR="$REPO/integration/theme/accent-theme.toml"
ACCENT_THEME_DESCRIPTOR_OLED="$REPO/integration/theme/accent-theme-oled.toml"
ACCENT_THEME_DESCRIPTOR_PERLA="$REPO/integration/theme/accent-theme-perla.toml"
ACCENT_THEME_DESCRIPTOR_GHOST="$REPO/integration/theme/accent-theme-ghost.toml"
ACCENT_THEME_DESCRIPTOR_MAMBA_NEGRA="$REPO/integration/theme/accent-theme-mamba-negra.toml"
ACCENT_THEME_TOKENS="$REPO/integration/theme/required-tokens.txt"
ACCENT_THEME_TEMPLATE_DIR="$CONFIG_HOME/accent-theme/templates/kabuto-shell"
ACCENT_THEME_TEMPLATE_DIR_OLED="$CONFIG_HOME/accent-theme/templates/kabuto-shell-oled"
ACCENT_THEME_TEMPLATE_DIR_PERLA="$CONFIG_HOME/accent-theme/templates/kabuto-shell-perla"
ACCENT_THEME_TEMPLATE_DIR_GHOST="$CONFIG_HOME/accent-theme/templates/kabuto-shell-ghost"
ACCENT_THEME_TEMPLATE_DIR_MAMBA_NEGRA="$CONFIG_HOME/accent-theme/templates/kabuto-shell-mamba-negra"
ACCENT_THEME_INSTALLED_DESCRIPTOR="$CONFIG_HOME/accent-theme/templates.d/kabuto-shell.toml"
ACCENT_THEME_INSTALLED_DESCRIPTOR_OLED="$CONFIG_HOME/accent-theme/templates.d/kabuto-shell-oled.toml"
ACCENT_THEME_INSTALLED_DESCRIPTOR_PERLA="$CONFIG_HOME/accent-theme/templates.d/kabuto-shell-perla.toml"
ACCENT_THEME_INSTALLED_DESCRIPTOR_GHOST="$CONFIG_HOME/accent-theme/templates.d/kabuto-shell-ghost.toml"
ACCENT_THEME_INSTALLED_DESCRIPTOR_MAMBA_NEGRA="$CONFIG_HOME/accent-theme/templates.d/kabuto-shell-mamba-negra.toml"
ACCENT_THEME_PALETTES=(
    "${XDG_CACHE_HOME:-$HOME/.cache}/kabuto/colors.json"
    "${XDG_CACHE_HOME:-$HOME/.cache}/kabuto/colors-oled.json"
    "${XDG_CACHE_HOME:-$HOME/.cache}/kabuto/colors-perla.json"
    "${XDG_CACHE_HOME:-$HOME/.cache}/kabuto/colors-ghost.json"
    "${XDG_CACHE_HOME:-$HOME/.cache}/kabuto/colors-mamba-negra.json"
)
# Dependencias que hacen falta en cualquier compositor.
REQUIRED_THEME_DEPENDENCIES=(matugen python3 inotifywait flock git)
# kreadconfig6 viene de KDE Frameworks: solo se exige en sesiones Plasma.
KDE_ONLY_THEME_DEPENDENCIES=(kreadconfig6)
THEME_APT_PACKAGES="matugen python3 inotify-tools util-linux libkf6config-bin git"
# ID propio de Kabuto para el atajo del menú. No reutilizamos el histórico
# net.local.quickshell-2.desktop: KWin/KGlobalAccel cachea el KService de ese
# componente con el Exec antiguo hasta reiniciar la sesión.
MENU_SHORTCUT_ID="net.local.kabuto-menu"
MENU_SHORTCUT_DESKTOP_ID="${MENU_SHORTCUT_ID}.desktop"
MENU_SHORTCUT_ACTION="_launch"
MENU_SHORTCUT_FRIENDLY="Kabuto Menu"
MENU_SHORTCUT_KEY="Meta"
MENU_SHORTCUT_KEYCODE=16777250
LEGACY_SHORTCUT_ID="net.local.quickshell-2"
MENU_SHORTCUT_SECTION="[services][${MENU_SHORTCUT_DESKTOP_ID}]"
MENU_SHORTCUT_PATTERN="^\[services\]\[${MENU_SHORTCUT_ID//./\\.}\.desktop\]$"
# Atajo que tenía el lanzador de Plasma antes de cederle Meta a Kabuto.
PLASMA_LAUNCHER_BACKUP="$CONFIG_HOME/kabuto/plasma-launcher-shortcut"

# Presentación sobria de la salida: secciones, pasos y avisos. Los colores
# solo se activan en terminal y respetan NO_COLOR; las pruebas capturan
# stdout sin TTY y reciben texto plano.
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != "dumb" ]; then
    C_RESET=$'\033[0m'
    C_TITLE=$'\033[1;36m'
    C_DIM=$'\033[2m'
    C_OK=$'\033[32m'
    C_WARN=$'\033[33m'
    C_ERR=$'\033[31m'
else
    C_RESET="" C_TITLE="" C_DIM="" C_OK="" C_WARN="" C_ERR=""
fi

banner() {
    printf '\n%s  Kabuto Shell%s · installer\n' "$C_TITLE" "$C_RESET"
    printf '%s  Kani runtime / Qt 6 · KDE Plasma 6 Wayland%s\n' "$C_DIM" "$C_RESET"
}

section() {
    printf '\n%s── %s ──%s\n' "$C_TITLE" "$1" "$C_RESET"
}

info() {
    printf '  %s\n' "$*"
}

ok() {
    printf '  %s%s%s %s\n' "$C_OK" "-" "$C_RESET" "$*"
}

warn() {
    printf '%sAVISO:%s %s\n' "$C_WARN" "$C_RESET" "$*" >&2
}

fail() {
    printf '%sERROR:%s %s\n' "$C_ERR" "$C_RESET" "$*" >&2
}

is_truthy() {
    case "${1:-}" in
        1|[Tt][Rr][Uu][Ee]|[Yy][Ee][Ss]|[Oo][Nn]|si|SI|Si|sI|sí|Sí|sÍ|SÍ) return 0 ;;
    esac
    return 1
}

# Mismo interruptor que usan el lanzador, kabuto-repair y el CLI: permite
# ejecutar el instalador en pruebas sin tocar el systemd del usuario.
systemctl_user_enabled() {
    if is_truthy "${KABUTO_NO_SYSTEMCTL:-0}"; then
        return 1
    fi
    command -v systemctl >/dev/null 2>&1
}

json_escape() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

# Escape de reemplazos para sed con delimitador '|': &, \, | y el propio
# delimitador dejarían de ser literales (todas las rutas XDG pueden tenerlos).
escape_sed_replacement() {
    printf '%s' "$1" | sed 's/[\\&|]/\\&/g'
}

# systemd expande % en todas las rutas (ExecStart, Environment...). Dentro
# de comillas dobles también escapan \ y ". Escapamos siempre lo primero.
systemd_escape_quoted() {
    printf '%s' "$1" | sed -e 's/%/%%/g' -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

# Cita un ejecutable para ExecStart= de systemd sólo si la ruta contiene
# caracteres que romperían el parseo (espacios, &, |, comillas...).
systemd_quote_exec() {
    local raw="$1" escaped
    escaped="$(systemd_escape_quoted "$raw")"
    case "$raw" in
        *[!A-Za-z0-9/._+:@,%~-]*)
            printf '"%s"' "$escaped"
            ;;
        *)
            printf '%s' "$escaped"
            ;;
    esac
}

# systemd ya añade las comillas en Environment="...": sólo hay que escapar
# lo que va dentro de ellas.
systemd_escape_env_value() {
    systemd_escape_quoted "$1"
}

# Quotes/escapes de Desktop Entry para Exec=. Sólo cita si hace falta para
# conservar intactas las rutas normales (y los contratos existentes).
desktop_exec_quote() {
    local raw="$1" escaped
    escaped="$(printf '%s' "$raw" | sed -e 's/%/%%/g' -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/`/\\`/g' -e 's/\$/\\$/g')"
    case "$raw" in
        *[!A-Za-z0-9/._+:@,%~-]*)
            printf '"%s"' "$escaped"
            ;;
        *)
            printf '%s' "$escaped"
            ;;
    esac
}

# Decodifica el primer argumento de una línea ExecStart= (systemd) con
# comillas simples/dobles, escapes C básicos y %% -> %.
systemd_decode_exec() {
    local raw="$1" out="" ch quote="" escaped=0 i=0 hex
    raw="${raw#"${raw%%[![:space:]]*}"}"
    while [ "$i" -lt "${#raw}" ]; do
        ch="${raw:i:1}"
        i=$((i + 1))
        if [ "$escaped" = 1 ]; then
            if [ "$ch" = "x" ] && [ $((i + 2)) -le "${#raw}" ]; then
                hex="${raw:i:2}"
                case "$hex" in
                    [0-9A-Fa-f][0-9A-Fa-f])
                        out+="$(printf "\\x$hex")"
                        i=$((i + 2))
                        escaped=0
                        continue
                        ;;
                esac
            fi
            out+="$ch"
            escaped=0
            continue
        fi
        if [ "$quote" = "'" ]; then
            if [ "$ch" = "'" ]; then quote=""; else out+="$ch"; fi
            continue
        fi
        if [ "$quote" = '"' ]; then
            case "$ch" in
                '\') escaped=1 ;;
                '"') quote="" ;;
                *) out+="$ch" ;;
            esac
            continue
        fi
        case "$ch" in
            '\') escaped=1 ;;
            '"') quote='"' ;;
            "'") quote="'" ;;
            [[:space:]]) break ;;
            *) out+="$ch" ;;
        esac
    done
    out="${out//%%/%}"
    printf '%s\n' "$out"
}

# Parsea una línea Exec= de .desktop en DESKTOP_EXEC_ARGS respetando
# comillas simples/dobles y escapes (rutas con espacios o caracteres raros).
desktop_parse_exec() {
    local raw="$1" ch out="" quote="" escaped=0 i=0
    DESKTOP_EXEC_ARGS=()
    while [ "$i" -lt "${#raw}" ]; do
        ch="${raw:i:1}"
        i=$((i + 1))
        if [ "$escaped" = 1 ]; then
            if [ "$quote" = '"' ]; then
                case "$ch" in
                    '"'|'`'|'$'|'\') out+="$ch" ;;
                    *) out+="\\$ch" ;;
                esac
            else
                out+="$ch"
            fi
            escaped=0
            continue
        fi
        if [ "$quote" = "'" ]; then
            if [ "$ch" = "'" ]; then quote=""; else out+="$ch"; fi
            continue
        fi
        if [ "$quote" = '"' ]; then
            case "$ch" in
                '\') escaped=1 ;;
                '"') quote="" ;;
                *) out+="$ch" ;;
            esac
            continue
        fi
        case "$ch" in
            '\') escaped=1 ;;
            '"') quote='"' ;;
            "'") quote="'" ;;
            [[:space:]])
                if [ -n "$out" ]; then
                    DESKTOP_EXEC_ARGS+=("${out//%%/%}")
                    out=""
                fi
                ;;
            *) out+="$ch" ;;
        esac
    done
    [ -n "$out" ] && DESKTOP_EXEC_ARGS+=("${out//%%/%}")
    return 0
}

usage() {
    cat <<EOF
Uso: $(basename "$0") [-y|--yes] [instalar|desinstalar]

  instalar     Compila e instala el backend Go y la shell en $SHELL_DIR,
               registra el servicio y los atajos de Plasma, y conecta el
               tema KDE y accent-theme con la paleta dinamica.
  desinstalar  Quita lo que instalo este script.

Opciones:
  -y, --yes    No preguntar nada (instalacion no interactiva).
               (tambien se puede con KABUTO_ASSUME_YES=1)

Notas:
  Requiere KDE Plasma 6 Wayland y Go para compilar el backend.
  En sistemas inmutables el runtime de usuario vive en ~/.local.
EOF
}

# Kabuto Shell es exclusiva de KDE Plasma 6 Wayland. Detecta si la sesion
# actual es Plasma para avisar pronto si se lanza desde otro entorno.
current_compositor() {
    if [ -n "${KABUTO_COMPOSITOR:-}" ]; then
        printf '%s\n' "$KABUTO_COMPOSITOR"
        return 0
    fi
    case "${XDG_CURRENT_DESKTOP:-}" in
        *KDE*) printf 'kde\n'; return 0 ;;
    esac
    if pgrep -x plasmashell >/dev/null 2>&1 || pgrep -x kwin_wayland >/dev/null 2>&1; then
        printf 'kde\n'
        return 0
    fi
    printf 'unknown\n'
}

is_kde_session() {
    [ "$(current_compositor)" = "kde" ]
}

# Pregunta al usuario. Sin terminal o con -y responde "si" para no romper
# las instalaciones no interactivas.
confirm() {
    local question="$1"
    local answer=""
    if [ "${ASSUME_YES:-0}" = "1" ]; then
        return 0
    fi
    printf '%s [S/n] ' "$question"
    if ! read -r answer; then
        printf '\n'
        return 0
    fi
    case "$answer" in
        [nN]*) return 1 ;;
        *) return 0 ;;
    esac
}

require_runtime() {
    case "${KABUTO_RUNTIME:-quickshell}" in
        quickshell|qs|qs-cpp)
            if ! command -v quickshell >/dev/null 2>&1 && ! command -v qs >/dev/null 2>&1; then
                warn "quickshell no está en el PATH; KABUTO_RUNTIME=quickshell es el runtime por defecto."
                info "Instala el runtime C++ de tu distribución o usa KABUTO_RUNTIME=kani." >&2
                info "Continuando con la instalación de archivos." >&2
            fi ;;
        *)
            local kani_prefix kani_bin
            kani_prefix="$(dirname "${BIN_DIR%/}")"
            kani_bin="$kani_prefix/opt/kabuto-kani/bin/qs"
            if [ ! -x "$kani_bin" ]; then
                warn "Kani no está en $kani_bin."
                info "Se instala en espacio de usuario (~/.local/opt/kabuto-kani) con packaging/user-bootstrap.sh." >&2
                info "Si omitiste dependencias (KABUTO_SKIP_DEPS=1), repite sin esa variable para instalarlo." >&2
                info "Runtime por defecto: quickshell (sistema)." >&2
                info "Continuando con la instalación de archivos." >&2
            else
                info "Motor seleccionado: Kani ($kani_bin)"
            fi ;;
    esac
}

# El brillo de monitores externos (DDC/CI) lo lanza kabuto-wm con ddcutil.
# No es bloqueante: sin él la shell arranca, pero el brillo externo no
# responde. El brillo interno (sysfs) no lo necesita.
require_brightness_dependencies() {
    if ! command -v ddcutil >/dev/null 2>&1; then
        warn "falta ddcutil; el brillo de monitores externos (DDC/CI) no funcionará."
        local pkg
        pkg="$(_pkg_for ddcutil)"
        [ -n "$pkg" ] || pkg="ddcutil"
        info "Instala: $(install_hint "$pkg")" >&2
    fi
}

# Preflight honesto: abortar pronto y claro en vez de dejar un servicio en
# bucle. Kabuto Shell necesita KDE Plasma 6 sobre Wayland; con
# KABUTO_ALLOW_UNSUPPORTED=1 se continúa bajo responsabilidad del usuario.
preflight_session() {
    local fatal=0
    # Sesión X11: Quickshell necesita Wayland con layer-shell.
    if [ "${XDG_SESSION_TYPE:-}" = "x11" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
        warn "sesión X11 detectada; Kabuto Shell necesita KDE Plasma 6 Wayland."
        info "Elige la sesión Wayland en SDDM y reejecuta." >&2
        [ "${KABUTO_ALLOW_UNSUPPORTED:-0}" = "1" ] || fatal=1
    fi
    if ! is_kde_session; then
        warn "no se detectó una sesión KDE Plasma 6; Kabuto Shell usa KWin, KConfig y los servicios de KDE."
        info "Inicia una sesión Plasma 6 Wayland o fuerza con KABUTO_ALLOW_UNSUPPORTED=1." >&2
        [ "${KABUTO_ALLOW_UNSUPPORTED:-0}" = "1" ] || fatal=1
    fi
    # Gamescope (SteamOS Gaming Mode): ahí manda Gamescope, no Plasma.
    if [ "${DISTRO_FAMILY:-}" = "steamos" ] && [ -z "${WAYLAND_DISPLAY:-}" ] \
        && [ "${XDG_SESSION_TYPE:-}" != "wayland" ]; then
        warn "(SteamOS) entra en Desktop Mode; en Gaming Mode no hay sesión Plasma."
    fi
    if [ "$fatal" = "1" ]; then
        fail "entorno no soportado (ver arriba). Fuerza con KABUTO_ALLOW_UNSUPPORTED=1 si sabes lo que haces."
        exit 1
    fi
}

require_theme_dependencies() {
    local missing=()
    local dependency
    for dependency in "${REQUIRED_THEME_DEPENDENCIES[@]}"; do
        command -v "$dependency" >/dev/null 2>&1 || missing+=("$dependency")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        local -a pkgs=()
        local cmd
        for cmd in "${missing[@]}"; do
            local pkg
            pkg="$(_pkg_for "$cmd")"
            [ -n "$pkg" ] && pkgs+=("$pkg") || pkgs+=("$cmd")
        done
        fail "faltan dependencias del tema: ${missing[*]}"
        info "Instala: $(install_hint "${pkgs[@]}")" >&2
        info "(matugen puede venir del bootstrap de usuario si no hay paquete.)" >&2
        exit 1
    fi
}

require_kde_theme_dependencies() {
    local missing=()
    local dependency
    for dependency in "${KDE_ONLY_THEME_DEPENDENCIES[@]}"; do
        command -v "$dependency" >/dev/null 2>&1 || missing+=("$dependency")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        local -a pkgs=()
        local cmd
        for cmd in "${missing[@]}"; do
            local pkg
            pkg="$(_pkg_for "$cmd")"
            [ -n "$pkg" ] && pkgs+=("$pkg") || pkgs+=("$cmd")
        done
        fail "faltan dependencias de KDE para el tema: ${missing[*]}"
        info "Instala: $(install_hint "${pkgs[@]}")" >&2
        exit 1
    fi
}

install_shell() {
    info "Copia de la shell en $SHELL_DIR"
    if [ -d "$REPO/.git" ]; then
        git -C "$REPO" pull --ff-only >/dev/null 2>&1 || warn "no se pudo actualizar el clon (¿cambios locales?); sigo con lo que hay."
    fi
    mkdir -p "$SHELL_DIR"
    cp -r "$REPO/shell.qml" "$REPO/modules" "$REPO/theme" \
        "$REPO/components" "$REPO/assets" "$REPO/scripts" "$SHELL_DIR/"
    mkdir -p "$SHELL_DIR/integration"
    rm -rf "$SHELL_DIR/integration/kde" "$SHELL_DIR/integration/sounds"
    cp -R "$KDE_THEME_SOURCE" "$SHELL_DIR/integration/kde"
    cp -R "$REPO/integration/sounds" "$SHELL_DIR/integration/sounds"
    # Plantillas de systemd para que `kabuto repair` funcione desde la copia
    # instalada (antes solo existían en el repo).
    rm -rf "$SHELL_DIR/integration/systemd"
    cp -R "$REPO/integration/systemd" "$SHELL_DIR/integration/systemd"
    # Restos de versiones anteriores: los presets/escenas y el backend Python
    # se retiraron; no deben quedar copiados en la shell instalada.
    rm -f "$SHELL_DIR/scripts/presets.py" \
        "$SHELL_DIR/scripts/kde-theme-sync.py" \
        "$SHELL_DIR/scripts/kde-wallpaper-sync.py" \
        "$SHELL_DIR/scripts/wallpaper.py" \
        "$SHELL_DIR/scripts/lyrics/lyrics.py" \
        "$SHELL_DIR/modules/music/spectrumfeed.py" \
        "$SHELL_DIR/modules/notifications/state_store.py" \
        "$SHELL_DIR/modules/appmenu/clipboard-watch.py" \
        "$SHELL_DIR/modules/secondmenu/gcal.py" \
        "$SHELL_DIR/modules/secondmenu/PresetsPanel.qml"
    rm -rf "$SHELL_DIR/assets/presets"
    # El lanzador lo ejecuta systemd como ExecStart. Sin el, el servicio
    # falla con 203/EXEC, entra en bucle de reinicios y systemd lo bloquea
    # ("start of the service was attempted too often").
    chmod 755 "$SHELL_DIR/scripts/kabuto-shell" 2>/dev/null || true
    chmod 755 "$SHELL_DIR/scripts/playsound.sh" 2>/dev/null || true
    ok "Shell copiada"
}

backend_go_bin() {
    if [ -n "${GO:-}" ] && [ -x "${GO}" ]; then
        printf '%s\n' "${GO}"
        return 0
    fi
    if command -v go >/dev/null 2>&1; then
        command -v go
        return 0
    fi
    return 1
}

build_backend() {
    if [ -n "${KABUTO_BACKEND_BIN:-}" ] && [ -d "$KABUTO_BACKEND_BIN" ] \
            && [ -x "$KABUTO_BACKEND_BIN/kabuto-wm" ]; then
        printf '%s\n' "$KABUTO_BACKEND_BIN"
        return 0
    fi
    local go_bin
    if ! go_bin="$(backend_go_bin)"; then
        fail "falta Go para compilar el backend de Kabuto Shell."
        info "Instala: $(install_hint "$(_pkg_for go)")" >&2
        info "o define GO=/ruta/a/go y vuelve a ejecutar el instalador." >&2
        exit 1
    fi
    local out
    out="$(mktemp -d "${TMPDIR:-/tmp}/kabuto-backend.XXXXXX")"
    if ! GO="$go_bin" sh "$REPO/scripts/build-backend.sh" "$out" \
            >"$out/build.log" 2>&1; then
        cat "$out/build.log" >&2
        rm -rf "$out"
        fail "no se pudo compilar el backend Go (scripts/build-backend.sh)."
        exit 1
    fi
    rm -f "$out/build.log"
    printf '%s\n' "$out"
}

install_binary() {
    local source="$1" dest="$2"
    local dir tmp
    dir="$(dirname "$dest")"
    mkdir -p "$dir"
    # Copia a un temporal en el mismo directorio y renombra: nunca desaparece
    # el binario destino mientras la shell lo invoca ("Process failed to start").
    tmp="$(mktemp "$dir/.$(basename "$dest").XXXXXX")" || return 1
    if ! install -m755 "$source" "$tmp"; then
        rm -f "$tmp"
        return 1
    fi
    if ! mv -f "$tmp" "$dest"; then
        rm -f "$tmp"
        return 1
    fi
    chmod 755 "$dest" 2>/dev/null || true
}

install_bridge() {
    info "Compilando e instalando el backend Go y los comandos en $BIN_DIR"
    mkdir -p "$BIN_DIR" "$KWIN_DIR"
    local backend_tmp
    backend_tmp="$(build_backend)"
    local binary name
    for binary in "$backend_tmp"/*; do
        [ -f "$binary" ] || continue
        name="$(basename "$binary")"
        install_binary "$binary" "$BIN_DIR/$name"
    done
    if [ "${KABUTO_BACKEND_BIN:-}" != "$backend_tmp" ]; then
        rm -rf "$backend_tmp"
    fi
    # Restos del backend Python anterior.
    rm -f "$BIN_DIR/niri-solo-maximize"
    # Scripts de apoyo que siguen siendo shell puro.
    [ -f "$REPO/integration/bin/kabuto-desktops-bootstrap.sh" ] \
        && install -m755 "$REPO/integration/bin/kabuto-desktops-bootstrap.sh" "$BIN_DIR/kabuto-desktops-bootstrap.sh"
    [ -f "$REPO/integration/bin/kabuto-guardian.sh" ] \
        && install -m755 "$REPO/integration/bin/kabuto-guardian.sh" "$BIN_DIR/kabuto-guardian.sh"
    [ -f "$REPO/integration/bin/kabuto-shell-ipc.sh" ] \
        && install -m755 "$REPO/integration/bin/kabuto-shell-ipc.sh" "$BIN_DIR/kabuto-shell-ipc"
    [ -f "$REPO/integration/bin/kabuto-shell-path.sh" ] \
        && install -m755 "$REPO/integration/bin/kabuto-shell-path.sh" "$BIN_DIR/kabuto-shell-path"
    install -m644 \
        "$REPO/integration/kwin/kabutodesktops/contents/code/main.js" \
        "$KWIN_DIR/main.js"
    # Paquete KWin del modo touch/handheld y mosaico automático: kabuto-wm
    # handheld lo carga con los interruptores del estado guardado.
    rm -rf "$KWIN_HANDHELD_DIR"
    mkdir -p "$KWIN_HANDHELD_DIR/contents/code"
    install -m644 \
        "$REPO/integration/kwin/kabutohandheld/metadata.json" \
        "$KWIN_HANDHELD_DIR/metadata.json"
    install -m644 \
        "$REPO/integration/kwin/kabutohandheld/contents/code/main.js" \
        "$KWIN_HANDHELD_DIR/contents/code/main.js"
    # Los filtros de pantalla usan un perfil ICC por salida (KScreen). Se
    # retira el antiguo efecto KWin con script kabutofilter si existía.
    rm -rf "$DATA_HOME/kwin/effects/kabutofilter"
    if command -v kwriteconfig6 >/dev/null 2>&1; then
        kwriteconfig6 --file kwinrc --group Plugins --key kabutofilterEnabled false --notify >/dev/null 2>&1 || true
    fi
}

install_app_theme_assets() {
    mkdir -p "$APP_THEME_CONFIG_DIR/templates" "$APP_THEME_CONFIG_DIR/templates.d"
    cp -Rf "$APP_THEME_SOURCE_DIR/templates/." "$APP_THEME_CONFIG_DIR/templates/"
    cp -Rf "$APP_THEME_SOURCE_DIR/templates.d/." "$APP_THEME_CONFIG_DIR/templates.d/"
}

update_branch() {
    local dir="$1"
    local branch
    branch="$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    if [ -n "$branch" ] && [ "$branch" != "HEAD" ]; then
        printf '%s\n' "$branch"
        return 0
    fi
    branch="$(git -C "$REPO" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    if [ -n "$branch" ] && [ "$branch" != "HEAD" ]; then
        printf '%s\n' "$branch"
        return 0
    fi
    printf 'main\n'
}

install_updater() {
    local shell_path="$1"
    local update_repo=""
    if [ -d "$REPO/.git" ]; then
        update_repo="$REPO"
    fi
    info "Instalando el actualizador automático"
    mkdir -p "$BIN_DIR" "$(dirname "$UPDATE_CONF")"
    install -m755 "$REPO/integration/bin/kabuto-update-check.sh" "$BIN_DIR/"
    install -m755 "$REPO/integration/bin/kabuto-update.sh" "$BIN_DIR/"
    local tmp_conf=""
    tmp_conf="$(mktemp "${UPDATE_CONF}.XXXXXX" 2>/dev/null || true)"
    if [ -n "$tmp_conf" ]; then
        printf '{\n  "repo": "%s",\n  "branch": "%s",\n  "shell": "%s"\n}\n' \
            "$(json_escape "$update_repo")" \
            "$(json_escape "$(update_branch "$shell_path")")" \
            "$(json_escape "$shell_path")" > "$tmp_conf" \
            && mv "$tmp_conf" "$UPDATE_CONF" \
            || rm -f "$tmp_conf"
    else
        printf '{\n  "repo": "%s",\n  "branch": "%s",\n  "shell": "%s"\n}\n' \
            "$(json_escape "$update_repo")" \
            "$(json_escape "$(update_branch "$shell_path")")" \
            "$(json_escape "$shell_path")" > "$UPDATE_CONF"
    fi
}

# Comandos de usuario de Kabuto Shell: kabuto-shell es el lanzador instalado
# dentro de la copia de la shell; el resto de binarios ya viven en $BIN_DIR.
install_cli_aliases() {
    local shell_path="$1"
    if [ -f "$shell_path/scripts/kabuto-shell" ]; then
        cat > "$BIN_DIR/kabuto-shell" <<EOF
#!/bin/sh
exec "$shell_path/scripts/kabuto-shell" "\$@"
EOF
        chmod 755 "$BIN_DIR/kabuto-shell"
    fi
}

install_scale() {
    # La escala de la interfaz viaja como variable de entorno del servicio.
    # El arranque automático sigue siendo el de siempre (env ... quickshell):
    # si este drop-in falta o el fichero no existe, systemd arranca igual con
    # escala 1, así que nunca puede dejar la shell sin arrancar.
    local dropin_dir="$CONFIG_HOME/systemd/user/kabuto-shell.service.d"
    local scale_env
    info "Preparando la escala de la interfaz"
    mkdir -p "$dropin_dir"
    # Ruta de config absoluta resuelta en instalación (respeta XDG_CONFIG_HOME):
    # el drop-in histórico fija esta misma línea para compatibilidad.
    cat > "$dropin_dir/scale.conf" <<EOF
[Service]
EnvironmentFile=-%h/.config/kabuto/scale.env
EOF
    # Si XDG_CONFIG_HOME no es ~/.config, añade el drop-in con la ruta real.
    if [ "$CONFIG_HOME" != "$HOME/.config" ]; then
        scale_env="$(systemd_quote_exec "$CONFIG_HOME/kabuto/scale.env")"
        cat > "$dropin_dir/scale-xdg.conf" <<EOF
[Service]
EnvironmentFile=-$scale_env
EOF
    fi
    if systemctl_user_enabled; then
        systemctl --user daemon-reload 2>/dev/null || true
    fi
}

install_autostart() {
    info "Registrando el arranque automático"
    mkdir -p "$AUTOSTART_DIR"
    # El arranque llama a este lanzador: sin permiso de ejecución systemd
    # falla con 203/EXEC y la shell no arranca (pasa si el repo se copió
    # desde un zip o un montaje que pierde los permisos).
    if [ -f "$SHELL_DIR/scripts/kabuto-shell" ]; then
        chmod 755 "$SHELL_DIR/scripts/kabuto-shell"
    fi
    if [ ! -x "$SHELL_DIR/scripts/kabuto-shell" ]; then
        warn "falta $SHELL_DIR/scripts/kabuto-shell o no es ejecutable"
    fi
    local bridge_exec
    bridge_exec="$(desktop_exec_quote "$BIN_DIR/kabuto-desktops-bootstrap.sh")"
    sed -e "s|@BRIDGE_EXEC@|$(escape_sed_replacement "$bridge_exec")|g" \
        -e "s|@BIN_DIR@|$(escape_sed_replacement "$BIN_DIR")|g" \
        "$REPO/integration/autostart/kabuto-desktops-bridge.desktop.in" \
        > "$AUTOSTART_DIR/kabuto-desktops-bridge.desktop"
    # El guardián ya no depende del autostart XDG (que no siempre se ejecuta
    # en Plasma/SteamOS): va como servicio systemd con el resto de la sesión.
    rm -f "$AUTOSTART_DIR/kabuto-guardian.desktop"
}

# xdg-desktop-portal resuelve org.freedesktop.portal.Notification con los
# backends de $XDG_CONFIG_HOME/xdg-desktop-portal/portals.conf. En Plasma
# 6.7/SteamOS, /usr/share/xdg-desktop-portal/portals/plasmanotify.portal
# declara org.freedesktop.impl.portal.desktop.plasmanotify, pero
# plasma-workspace no instala ese servicio ni binario y kde-portals.conf no
# incluye la interfaz Notification: las apps Flatpak fallan con "The name is
# not activatable" antes de llegar a la shell. El portal GTK sí está instalado
# y expone Notification (AddNotification/RemoveNotification), así que se fija
# esa interfaz a gtk en la configuración del usuario sin tocar /usr.
# Se preservan comentarios, otras claves y secciones; si el usuario ya fijó
# otra preferencia válida se respeta, y solo se corrige plasmanotify (roto en
# este empaquetado). KABUTO_PORTAL_DIR permite pruebas aisladas.
install_notification_portal() {
    local portal_dir="${KABUTO_PORTAL_DIR:-/usr/share/xdg-desktop-portal/portals}"
    local portal_conf="$CONFIG_HOME/xdg-desktop-portal/portals.conf"
    local key="org.freedesktop.impl.portal.Notification"
    NOTIFICATION_PORTAL_CONFIGURED=0
    if [ ! -f "$portal_dir/gtk.portal" ]; then
        warn "portal de notificaciones: no está el backend GTK ($portal_dir/gtk.portal); no se modifica portals.conf."
        return 0
    fi
    local source_file="$portal_conf"
    if [ ! -f "$portal_conf" ]; then
        source_file="/dev/null"
    fi
    local found="0" last="" query
    query="$(awk -v key="$key" '
        function trim(s) {
            sub(/^[[:space:]]+/, "", s)
            sub(/[[:space:]]+$/, "", s)
            return s
        }
        {
            line = $0
            sub(/\r$/, "", line)
            trimmed = trim(line)
            if (trimmed ~ /^\[.*\]$/) {
                in_pref = (trimmed == "[preferred]")
                next
            }
            if (!in_pref) next
            eq = index(trimmed, "=")
            if (eq == 0) next
            if (trim(substr(trimmed, 1, eq - 1)) == key) {
                found++
                last = trim(substr(trimmed, eq + 1))
            }
        }
        END { printf "%d\n%s\n", found + 0, last }
    ' "$source_file")"
    {
        IFS= read -r found || found=0
        IFS= read -r last || last=""
    } <<< "$query"
    found="${found:-0}"
    local normalized="${last,,}"
    if [ "$found" != "0" ]; then
        if [ "$normalized" = "gtk" ]; then
            NOTIFICATION_PORTAL_CONFIGURED=1
            ok "Portal de notificaciones: ya está enrutado a GTK"
            return 0
        fi
        case "$normalized" in
            plasmanotify|org.freedesktop.impl.portal.desktop.plasmanotify) ;;
            *)
                warn "portals.conf ya define $key=$last; se respeta tu preferencia y no se cambia."
                return 0
                ;;
        esac
    fi
    if ! mkdir -p "$(dirname "$portal_conf")"; then
        warn "no se pudo crear $(dirname "$portal_conf"); no se cambia el portal de notificaciones."
        return 0
    fi
    local tmp action="added"
    if ! tmp="$(mktemp "${portal_conf}.XXXXXX" 2>/dev/null)"; then
        warn "no se pudo escribir $portal_conf; no se cambia el portal de notificaciones."
        return 0
    fi
    if [ "$found" != "0" ]; then
        action="replaced"
        if ! awk -v key="$key" -v replacement="$key=gtk" '
            function trim(s) {
                sub(/^[[:space:]]+/, "", s)
                sub(/[[:space:]]+$/, "", s)
                return s
            }
            {
                line = $0
                sub(/\r$/, "", line)
                trimmed = trim(line)
                if (trimmed ~ /^\[.*\]$/) {
                    in_pref = (trimmed == "[preferred]")
                    print $0
                    next
                }
                if (in_pref) {
                    eq = index(trimmed, "=")
                    if (eq > 0 && trim(substr(trimmed, 1, eq - 1)) == key) {
                        if (!done) {
                            print replacement
                            done = 1
                        }
                        next
                    }
                }
                print $0
            }
        ' "$source_file" > "$tmp"; then
            rm -f "$tmp"
            warn "no se pudo preparar $portal_conf; no se cambia el portal de notificaciones."
            return 0
        fi
    else
        if ! awk -v key="$key" -v insertion="$key=gtk" '
            function trim(s) {
                sub(/^[[:space:]]+/, "", s)
                sub(/[[:space:]]+$/, "", s)
                return s
            }
            {
                line = $0
                sub(/\r$/, "", line)
                trimmed = trim(line)
                if (trimmed ~ /^\[.*\]$/) {
                    if (in_pref) {
                        print insertion
                        for (i = 1; i <= blanks; i++) print ""
                    }
                    blanks = 0
                    in_pref = 0
                    if (trimmed == "[preferred]" && !seen_pref) {
                        in_pref = 1
                        seen_pref = 1
                    }
                    print $0
                    last_blank = 0
                    next
                }
                if (in_pref) {
                    if (trimmed == "") {
                        blanks++
                        next
                    }
                    for (i = 1; i <= blanks; i++) print ""
                    blanks = 0
                    print $0
                    last_blank = 0
                    next
                }
                print $0
                last_blank = (trimmed == "")
            }
            END {
                if (in_pref) {
                    print insertion
                    for (i = 1; i <= blanks; i++) print ""
                } else if (!seen_pref) {
                    if (NR > 0 && !last_blank) print ""
                    print "[preferred]"
                    print insertion
                }
            }
        ' "$source_file" > "$tmp"; then
            rm -f "$tmp"
            warn "no se pudo preparar $portal_conf; no se cambia el portal de notificaciones."
            return 0
        fi
    fi
    if ! cat "$tmp" > "$portal_conf"; then
        rm -f "$tmp"
        warn "no se pudo actualizar $portal_conf; no se cambia el portal de notificaciones."
        return 0
    fi
    rm -f "$tmp"
    NOTIFICATION_PORTAL_CONFIGURED=1
    if [ "$action" = "replaced" ]; then
        ok "Portal de notificaciones corregido: plasmanotify no existe; se usa el backend GTK"
    else
        ok "Portal de notificaciones enrutado a GTK para apps Flatpak"
    fi
    info "Reinicia la sesión o xdg-desktop-portal para aplicar el cambio de portal."
    return 0
}

# Al desinstalar se retira solo la preferencia que apunta a gtk, conservando
# el resto de claves, secciones y comentarios de portals.conf. Si el usuario
# cambió el valor por otra implementación no se toca; si el archivo queda sin
# contenido se elimina (y el directorio si queda vacío).
remove_notification_portal() {
    local portal_conf="$CONFIG_HOME/xdg-desktop-portal/portals.conf"
    local key="org.freedesktop.impl.portal.Notification"
    [ -f "$portal_conf" ] || return 0
    local found="0" last="" query normalized
    query="$(awk -v key="$key" '
        function trim(s) {
            sub(/^[[:space:]]+/, "", s)
            sub(/[[:space:]]+$/, "", s)
            return s
        }
        {
            line = $0
            sub(/\r$/, "", line)
            trimmed = trim(line)
            if (trimmed ~ /^\[.*\]$/) {
                in_pref = (trimmed == "[preferred]")
                next
            }
            if (!in_pref) next
            eq = index(trimmed, "=")
            if (eq == 0) next
            if (trim(substr(trimmed, 1, eq - 1)) == key) {
                found++
                last = trim(substr(trimmed, eq + 1))
            }
        }
        END { printf "%d\n%s\n", found + 0, last }
    ' "$portal_conf")"
    {
        IFS= read -r found || found=0
        IFS= read -r last || last=""
    } <<< "$query"
    normalized="${last,,}"
    if [ "${found:-0}" = "0" ] || [ "$normalized" != "gtk" ]; then
        return 0
    fi
    local tmp tmp_clean
    if ! tmp="$(mktemp "${portal_conf}.XXXXXX" 2>/dev/null)"; then
        return 0
    fi
    if ! tmp_clean="$(mktemp "${portal_conf}.XXXXXX" 2>/dev/null)"; then
        rm -f "$tmp"
        return 0
    fi
    if ! awk -v key="$key" '
        function trim(s) {
            sub(/^[[:space:]]+/, "", s)
            sub(/[[:space:]]+$/, "", s)
            return s
        }
        {
            line = $0
            sub(/\r$/, "", line)
            trimmed = trim(line)
            if (trimmed ~ /^\[.*\]$/) {
                in_pref = (trimmed == "[preferred]")
                print $0
                next
            }
            if (in_pref) {
                eq = index(trimmed, "=")
                if (eq > 0 && trim(substr(trimmed, 1, eq - 1)) == key) {
                    value = tolower(trim(substr(trimmed, eq + 1)))
                    if (value == "gtk") next
                }
            }
            print $0
        }
    ' "$portal_conf" > "$tmp"; then
        rm -f "$tmp" "$tmp_clean"
        return 0
    fi
    if ! awk '
        function trim(s) {
            sub(/^[[:space:]]+/, "", s)
            sub(/[[:space:]]+$/, "", s)
            return s
        }
        function flush() {
            if (!in_pref) return
            if (pref_nonblank) {
                print "[preferred]"
                for (i = 1; i <= count; i++) print buffered[i]
            }
            delete buffered
            count = 0
            pref_nonblank = 0
            in_pref = 0
        }
        {
            line = $0
            sub(/\r$/, "", line)
            trimmed = trim(line)
            if (trimmed ~ /^\[.*\]$/) {
                flush()
                if (trimmed == "[preferred]") {
                    in_pref = 1
                    next
                }
                print $0
                next
            }
            if (in_pref) {
                buffered[++count] = $0
                if (trimmed != "") pref_nonblank = 1
                next
            }
            print $0
        }
        END { flush() }
    ' "$tmp" > "$tmp_clean"; then
        rm -f "$tmp" "$tmp_clean"
        return 0
    fi
    rm -f "$tmp"
    if grep -q '[^[:space:]]' "$tmp_clean"; then
        if ! cat "$tmp_clean" > "$portal_conf"; then
            rm -f "$tmp_clean"
            warn "no se pudo actualizar $portal_conf al desinstalar"
            return 0
        fi
    else
        rm -f "$portal_conf" "$tmp_clean"
        rmdir "$(dirname "$portal_conf")" 2>/dev/null || true
    fi
    rm -f "$tmp_clean"
    info "Preferencia del portal de notificaciones retirada de portals.conf"
    return 0
}

install_guardian_service() {
    info "Instalando el servicio de usuario kabuto-guardian.service"
    local unit_dir="$CONFIG_HOME/systemd/user"
    local unit_path="$unit_dir/kabuto-guardian.service"
    mkdir -p "$unit_dir"
    local guardian_exec guardian_env
    guardian_exec="$(systemd_quote_exec "$BIN_DIR/kabuto-guardian.sh")"
    guardian_env="$(systemd_escape_env_value "$BIN_DIR")"
    sed -e "s|@BIN_DIR@/kabuto-guardian\.sh|$(escape_sed_replacement "$guardian_exec")|g" \
        -e "s|@BIN_DIR@|$(escape_sed_replacement "$guardian_env")|g" \
        "$REPO/integration/systemd/kabuto-guardian.service.in" \
        > "$unit_path"
    chmod 644 "$unit_path"
    if systemctl_user_enabled; then
        systemctl --user daemon-reload \
            || warn "no se pudo recargar systemd --user"
        systemctl --user reset-failed kabuto-guardian.service >/dev/null 2>&1 \
            || true
        if ! systemctl --user enable kabuto-guardian.service; then
            warn "no se pudo habilitar kabuto-guardian.service"
            mkdir -p "$unit_dir/default.target.wants"
            ln -sfn "$unit_path" \
                "$unit_dir/default.target.wants/kabuto-guardian.service"
            systemctl --user daemon-reload 2>/dev/null || true
        fi
        # restart lo arranca si no corría y recarga el script si ya estaba vivo.
        systemctl --user restart kabuto-guardian.service >/dev/null 2>&1 \
            || warn "no se pudo iniciar kabuto-guardian.service"
    else
        mkdir -p "$unit_dir/default.target.wants"
        ln -sfn "$unit_path" \
            "$unit_dir/default.target.wants/kabuto-guardian.service"
    fi
}

stop_stale_app_units() {
    # systemd convierte cada .desktop de autostart en una unit app-*: un
    # resto del arranque antiguo (por ejemplo un .bak) abriría una segunda
    # shell junto a la del servicio.
    if ! systemctl_user_enabled; then
        return 0
    fi
    local unit
    while IFS= read -r unit; do
        [ -n "$unit" ] || continue
        systemctl --user disable --now "$unit" >/dev/null 2>&1 || true
    done < <(
        systemctl --user list-units --all --no-legend --plain 'app-kabuto*' \
            2>/dev/null | cut -d' ' -f1
    )
}

# El drop-in 10-runtime-escape.conf era el escape antiguo que forzaba Kani.
# Con Quickshell por defecto deja el servicio apuntando al runtime equivocado
# (y si Kani falla o se cuelga, la shell no arranca). Se retira al instalar,
# salvo que esta instalación pida Kani explícitamente.
remove_legacy_runtime_dropin() {
    local dropin="$CONFIG_HOME/systemd/user/kabuto-shell.service.d/10-runtime-escape.conf"
    [ -f "$dropin" ] || return 0
    case "${KABUTO_RUNTIME:-quickshell}" in
        kani|qs-rs|qsrs) return 0 ;;
    esac
    rm -f "$dropin"
    info "Retirado drop-in antiguo que forzaba Kani ($dropin)"
}

install_shell_service() {
    local shell_path="$1"
    info "Instalando el servicio de usuario kabuto-shell.service"
    local unit_dir="$CONFIG_HOME/systemd/user"
    local unit_path="$unit_dir/kabuto-shell.service"
    mkdir -p "$unit_dir"
    local launcher_exec service_env
    launcher_exec="$(systemd_quote_exec "$shell_path/scripts/kabuto-shell")"
    service_env="$(systemd_escape_env_value "$BIN_DIR")"
    sed -e "s|@SHELL_LAUNCHER@|$(escape_sed_replacement "$launcher_exec")|g" \
        -e "s|@BIN_DIR@|$(escape_sed_replacement "$service_env")|g" \
        "$REPO/integration/systemd/kabuto-shell.service.in" \
        > "$unit_path"
    chmod 644 "$unit_path"
    # Si el lanzador no está, el servicio no puede arrancar: se avisa con
    # el remedy, no con un 203/EXEC cinco minutos después.
    if [ ! -x "$shell_path/scripts/kabuto-shell" ]; then
        fail "falta $shell_path/scripts/kabuto-shell o no es ejecutable."
        info "El servicio no arrancará hasta arreglarlo. Fix:" >&2
        info "install -m755 $REPO/scripts/kabuto-shell $shell_path/scripts/kabuto-shell" >&2
    fi
    # Un drop-in antiguo que fuerce Kani impediría usar Quickshell por defecto
    # aunque la unidad nueva ya no declare KABUTO_RUNTIME.
    remove_legacy_runtime_dropin
    # El arranque deja de ser un .desktop de autostart: ahora lo manda
    # systemd, que sobrevive a una actualización del repo.
    stop_stale_app_units
    rm -f "$AUTOSTART_DIR"/kabuto.desktop*
    local was_active=0
    if systemctl_user_enabled; then
        systemctl --user daemon-reload \
            || warn "no se pudo recargar systemd --user"
        systemctl --user disable --now app-kabuto@autostart.service >/dev/null 2>&1 \
            || true
        # Si el servicio fallo muchas veces, systemd lo bloquea ("start request
        # repeated too quickly"): hay que limpiar ese estado antes de arrancarlo.
        systemctl --user reset-failed kabuto-shell.service >/dev/null 2>&1 || true
        if systemctl --user is-active --quiet kabuto-shell.service 2>/dev/null; then
            was_active=1
        fi
        # El servicio arranca con default.target (fiable en SteamOS/Plasma aunque
        # graphical-session.target no se active) y también con la sesión gráfica.
        systemctl --user disable kabuto-shell.service >/dev/null 2>&1 || true
        if ! systemctl --user enable --now kabuto-shell.service; then
            warn "no se pudo habilitar kabuto-shell.service"
            mkdir -p "$unit_dir/default.target.wants"
            ln -sfn "$unit_path" \
                "$unit_dir/default.target.wants/kabuto-shell.service"
            systemctl --user daemon-reload 2>/dev/null || true
            systemctl --user start kabuto-shell.service 2>/dev/null \
                || true
        fi
    else
        mkdir -p "$unit_dir/default.target.wants"
        ln -sfn "$unit_path" \
            "$unit_dir/default.target.wants/kabuto-shell.service"
    fi
    # El escáner QML de Quickshell cachea la lista de tipos por carpeta; tras
    # quitar/renombrar archivos (p. ej. PresetsPanel) una caché vieja puede
    # dejar tipos nuevos como "not a type". Es caché regenerable: se limpia
    # antes de reiniciar la shell.
    rm -rf "$CACHE_HOME/quickshell/qmlcache"
    # Reinstalar con la shell ya abierta debe cargar los archivos nuevos ya:
    # enable --now no reinicia un servicio activo.
    if systemctl_user_enabled && [ "$was_active" = "1" ]; then
        systemctl --user restart kabuto-shell.service \
            || warn "no se pudo reiniciar kabuto-shell.service"
    fi
}

existing_shell_dir() {
    local unit="$CONFIG_HOME/systemd/user/kabuto-shell.service"
    local autostart="$AUTOSTART_DIR/kabuto.desktop"
    local raw launcher path
    if [ -f "$unit" ]; then
        raw="$(sed -n 's/^ExecStart=//p' "$unit" | head -n 1)"
        launcher="$(systemd_decode_exec "$raw")"
        case "$launcher" in
            */scripts/kabuto-shell)
                path="${launcher%/scripts/kabuto-shell}"
                if [ -f "$path/shell.qml" ]; then
                    printf '%s\n' "$path"
                    return 0
                fi
                ;;
        esac
    fi
    [ -f "$autostart" ] || return 1
    raw="$(sed -n 's/^Exec=//p' "$autostart" | head -n 1)"
    desktop_parse_exec "$raw"
    path=""
    if [ "${#DESKTOP_EXEC_ARGS[@]}" -gt 0 ]; then
        case "${DESKTOP_EXEC_ARGS[0]}" in
            */scripts/kabuto-shell)
                path="${DESKTOP_EXEC_ARGS[0]%/scripts/kabuto-shell}"
                ;;
        esac
        if [ -z "$path" ] && [ "${#DESKTOP_EXEC_ARGS[@]}" -ge 3 ]; then
            local i
            for ((i = 0; i + 2 < ${#DESKTOP_EXEC_ARGS[@]}; i++)); do
                if [ "${DESKTOP_EXEC_ARGS[i + 1]}" = "-p" ]; then
                    path="${DESKTOP_EXEC_ARGS[i + 2]}"
                    break
                fi
            done
        fi
    fi
    [ -n "$path" ] || return 1
    [ -f "$path/shell.qml" ] || return 1
    printf '%s\n' "$path"
}

# Restos de atajos de versiones antiguas: net.local.kabuto-*.desktop*
# (incluidos los que acabaron con doble .desktop), el antiguo atajo principal
# net.local.quickshell-2.desktop y sus secciones en kglobalshortcutsrc. El
# atajo nuevo (net.local.kabuto-menu.desktop) nunca se toca.
cleanup_legacy_shortcuts() {
    local applications="$DATA_HOME/applications"
    local file base shortcuts tmp
    local dir
    for dir in "$applications" "$DATA_HOME/kglobalaccel"; do
        [ -d "$dir" ] || continue
        for file in "$dir"/net.local.kabuto-*.desktop* \
                    "$dir"/net.local.quickshell-2.desktop*; do
            [ -e "$file" ] || [ -L "$file" ] || continue
            base="$(basename "$file")"
            [ "$base" = "$MENU_SHORTCUT_DESKTOP_ID" ] && continue
            rm -f "$file"
        done
    done
    shortcuts="$CONFIG_HOME/kglobalshortcutsrc"
    [ -f "$shortcuts" ] || return 0
    if ! grep -Eq '^\[(services\]\[)?net\.local\.(kabuto-|quickshell-2\.desktop)' "$shortcuts"; then
        return 0
    fi
    tmp="$(mktemp "${shortcuts}.XXXXXX" 2>/dev/null || true)"
    [ -n "$tmp" ] || return 0
    if ! NEW_SECTION="$MENU_SHORTCUT_SECTION" NEW_TOP="[${MENU_SHORTCUT_DESKTOP_ID}]" awk '
        /^\[/ {
            skip = 0
            if ($0 ~ /^\[services\]\[net\.local\.kabuto-[^]]*\]$/ \
                && $0 != ENVIRON["NEW_SECTION"]) {
                skip = 1
            } else if ($0 ~ /^\[services\]\[net\.local\.quickshell-2\.desktop[^]]*\]$/) {
                skip = 1
            } else if ($0 ~ /^\[net\.local\.kabuto-[^]]*\]$/ \
                && $0 != ENVIRON["NEW_TOP"]) {
                skip = 1
            } else if ($0 ~ /^\[net\.local\.quickshell-2\.desktop[^]]*\]$/) {
                skip = 1
            }
        }
        !skip { print }
    ' "$shortcuts" > "$tmp"; then
        rm -f "$tmp"
        return 0
    fi
    cat "$tmp" > "$shortcuts"
    rm -f "$tmp"
}

install_shortcut() {
    local applications="$DATA_HOME/applications"
    local desktop="$applications/$MENU_SHORTCUT_DESKTOP_ID"
    info "Instalando el atajo global del menú"
    mkdir -p "$applications"
    cleanup_legacy_shortcuts
    # Exec estable: el wrapper resuelve la shell viva y traduce las acciones.
    # No dependemos de la ruta de config ni del binario de Quickshell, que
    # pueden cambiar entre instalaciones o sesiones.
    local shortcut_exec
    shortcut_exec="$(desktop_exec_quote "$BIN_DIR/kabuto-shell-ipc")"
    sed -e "s|@BIN_DIR@/kabuto-shell-ipc|$(escape_sed_replacement "$shortcut_exec")|g" \
        "$REPO/integration/shortcuts/kabuto-menu.desktop.in" \
        > "$desktop"
    chmod 644 "$desktop"
    # Copia en la ruta que escanea KGlobalAccelD (kglobalaccel/*.desktop):
    # permite registrar el componente en caliente aunque ksycoca aún no haya
    # incorporado la entrada de applications, y sirve de respaldo al arrancar.
    # KIO sólo acepta lanzar un .desktop fuera de applications si es ejecutable
    # (KDesktopFile::isAuthorizedDesktopFile): sin el bit +x KGlobalAccel
    # registra el atajo pero ApplicationLauncherJob lo rechaza con "Access
    # denied, not owned by root and executable flag not set". El shebang de la
    # plantilla y el modo 755 lo hacen confiable de inmediato.
    local kglobalaccel_dir="$DATA_HOME/kglobalaccel"
    mkdir -p "$kglobalaccel_dir"
    cp -f "$desktop" "$kglobalaccel_dir/$MENU_SHORTCUT_DESKTOP_ID"
    chmod 755 "$kglobalaccel_dir/$MENU_SHORTCUT_DESKTOP_ID"
    if [ "${DISTRO_FAMILY:-unknown}" = "steamos" ]; then
        install -m644 \
            "$REPO/integration/shortcuts/steamos-gaming-mode.desktop" \
            "$applications/steamos-gaming-mode.desktop"
    fi
    install_plasma_path
    bind_shortcut_key
    clear_legacy_menu_shortcut_kglobalaccel
    refresh_service_cache
    register_menu_shortcut_kglobalaccel
}

# La sesion Plasma no suele traer ~/.local/bin en el PATH (SteamOS, Bazzite).
# Un script en plasma-workspace/env lo anade al iniciar sesion para que los
# atajos, Konsole y los menus encuentren kabuto-wm y quickshell.
install_plasma_path() {
    local env_dir="$CONFIG_HOME/plasma-workspace/env"
    local env_file="$env_dir/10-kabuto-path.sh"
    mkdir -p "$env_dir"
    cat > "$env_file" <<EOF
# Generado por el instalador de Kabuto Shell: anade $BIN_DIR al PATH de Plasma.
case ":\$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) export PATH="$BIN_DIR:\$PATH" ;;
esac
EOF
}

refresh_service_cache() {
    local builder
    for builder in kbuildsycoca6 kbuildsycoca5; do
        if command -v "$builder" >/dev/null 2>&1; then
            "$builder" --noincremental >/dev/null 2>&1 || true
        fi
    done
}

refresh_shortcut_hint() {
    if pgrep -x kwin_wayland >/dev/null 2>&1; then
        info "El atajo global de KDE se registra en caliente; si no responde, reinicia la sesión."
    fi
}

# --- KGlobalAccel (D-Bus) -------------------------------------------------

kglobalaccel_call() {
    local method="$1"
    shift
    command -v gdbus >/dev/null 2>&1 || return 0
    gdbus call --session \
        --dest org.kde.kglobalaccel --object-path /kglobalaccel \
        --method "org.kde.KGlobalAccel.$method" "$@" \
        >/dev/null 2>&1 || true
}

# KGlobalAccel usa actionId de 4 strings: componente único, acción única y
# sus nombres visibles.
kglobalaccel_action_id() {
    printf '["%s","%s","%s","%s"]' "$1" "$2" "$3" "$4"
}

# Traduce una secuencia de KDE (Alt+F1, Ctrl+Space, Meta...) al entero de
# teclas combinadas de Qt que espera KGlobalAccel. Devuelve 1 si no sabe
# interpretarla para no aplicar un atajo equivocado en caliente.
shortcut_to_qt_keycode() {
    local spec="$1"
    case "${spec,,}" in
        ""|none) return 1 ;;
        meta) printf '%s' "$MENU_SHORTCUT_KEYCODE"; return 0 ;;
    esac
    local combined=0 part upper key num
    local -a parts=()
    local IFS='+'
    read -r -a parts <<< "$spec"
    [ "${#parts[@]}" -gt 0 ] || return 1
    for part in "${parts[@]}"; do
        part="${part#"${part%%[![:space:]]*}"}"
        part="${part%"${part##*[![:space:]]}"}"
        upper="${part^^}"
        [ -n "$upper" ] || return 1
        case "$upper" in
            CTRL|CONTROL) combined=$((combined | 0x04000000)) ;;
            ALT) combined=$((combined | 0x08000000)) ;;
            SHIFT) combined=$((combined | 0x02000000)) ;;
            META|SUPER|WIN) combined=$((combined | 0x10000000)) ;;
            *)
                key=0
                case "$upper" in
                    F*)
                        num="${upper#F}"
                        case "$num" in
                            ''|*[!0-9]*) return 1 ;;
                        esac
                        if [ "$num" -ge 1 ] && [ "$num" -le 24 ]; then
                            key=$((0x01000030 + num - 1))
                        else
                            return 1
                        fi
                        ;;
                    [A-Z]) key="$(printf '%d' "'$upper")" ;;
                    [0-9]) key=$((0x30 + 10#$upper)) ;;
                    SPACE) key=$((0x20)) ;;
                    TAB) key=$((0x01000001)) ;;
                    ESC|ESCAPE) key=$((0x01000000)) ;;
                    RETURN|ENTER) key=$((0x01000004)) ;;
                    BACKSPACE) key=$((0x01000003)) ;;
                    DELETE|DEL) key=$((0x01000007)) ;;
                    INSERT|INS) key=$((0x01000006)) ;;
                    HOME) key=$((0x01000010)) ;;
                    END) key=$((0x01000011)) ;;
                    PAGEUP|PAGE_UP|PGUP) key=$((0x01000016)) ;;
                    PAGEDOWN|PAGE_DOWN|PGDOWN) key=$((0x01000017)) ;;
                    LEFT) key=$((0x01000012)) ;;
                    RIGHT) key=$((0x01000013)) ;;
                    UP) key=$((0x01000014)) ;;
                    DOWN) key=$((0x01000015)) ;;
                    PRINT) key=$((0x01000009)) ;;
                    *) return 1 ;;
                esac
                combined=$((combined | key))
                ;;
        esac
    done
    [ "$combined" -ne 0 ] || return 1
    printf '%s' "$combined"
}

kglobalaccel_keys_from_shortcuts() {
    local list="$1"
    local -a tokens=()
    local token code out="" first=1
    local IFS=','
    read -r -a tokens <<< "$list"
    for token in "${tokens[@]}"; do
        token="${token#"${token%%[![:space:]]*}"}"
        token="${token%"${token##*[![:space:]]}"}"
        [ -n "$token" ] || continue
        if ! code="$(shortcut_to_qt_keycode "$token")"; then
            return 1
        fi
        if [ "$first" -eq 1 ]; then
            out="[([${code},0,0,0],)"
            first=0
        else
            out="${out},([${code},0,0,0],)"
        fi
    done
    if [ "$first" -eq 1 ]; then
        printf '[]'
    else
        printf '%s]' "$out"
    fi
}

bind_shortcut_key() {
    # El atajo global lo gestiona KGlobalAccel de Plasma.
    local file="$CONFIG_HOME/kglobalshortcutsrc"
    local had_menu=0
    mkdir -p "$CONFIG_HOME"
    touch "$file"
    if grep -qF "$MENU_SHORTCUT_SECTION" "$file"; then
        had_menu=1
        sed -i "/$MENU_SHORTCUT_PATTERN/,/^\[/ s|^_launch=.*|_launch=$MENU_SHORTCUT_KEY|" \
            "$file"
    else
        printf '\n%s\n_launch=%s\n' "$MENU_SHORTCUT_SECTION" "$MENU_SHORTCUT_KEY" \
            >> "$file"
    fi
    free_meta_for_kabuto "$file" "$had_menu"
}

# KGlobalAccel no dispara ninguna de las dos acciones cuando dos comparten el
# mismo atajo. plasmashell usa Meta por defecto para su lanzador, así que se
# queda con sus demás atajos activos (Alt+F1) y Meta pasa a ser exclusivo del
# menú de Kabuto Shell.
free_meta_for_kabuto() {
    local file="$1"
    local had_menu="${2:-0}"
    local line value current new_value new_line tmp changed=0
    local i ch escaped token keys_csv cleaned_raw
    local -a fields=() active_items=() filtered=()
    [ -f "$file" ] || return 0
    line="$(grep -m1 '^activate application launcher=' "$file" 2>/dev/null || true)"
    current="${line#*=}"
    current="${current%%,*}"
    if [ -n "$current" ] && ! printf '%s' "$current" | grep -q "Meta"; then
        if [ ! -e "$PLASMA_LAUNCHER_BACKUP" ]; then
            # Una versión anterior ya le había quitado Meta sin guardar copia.
            if [ "$had_menu" = "1" ] && [ "$current" = "Alt+F1" ]; then
                current='Meta\tAlt+F1'
            fi
            mkdir -p "$(dirname "$PLASMA_LAUNCHER_BACKUP")"
            printf '%s\n' "$current" > "$PLASMA_LAUNCHER_BACKUP"
        fi
        return 0
    fi
    # Se guarda para devolverlo al desinstalar. Sin línea manda el valor de
    # fábrica de Plasma, Meta y Alt+F1.
    mkdir -p "$(dirname "$PLASMA_LAUNCHER_BACKUP")"
    printf '%s\n' "${current:-Meta\tAlt+F1}" > "$PLASMA_LAUNCHER_BACKUP"
    [ -n "$line" ] || return 0
    value="${line#*=}"
    # KGlobalAccel serializa cada acción como tres campos separados por comas
    # sin escapar: claves activas, claves por defecto y nombre visible. Dentro
    # de un campo las alternativas van separadas por un tabulador, que KConfig
    # guarda como la secuencia literal \t; una coma escapada (\,) pertenece al
    # campo. Sólo se quita Meta de las claves ACTIVAS: el campo de defaults se
    # conserva para que KDE muestre su valor original.
    local cur=""
    escaped=0
    for ((i = 0; i < ${#value}; i++)); do
        ch="${value:i:1}"
        if [ "$escaped" = 1 ]; then
            cur+="$ch"
            escaped=0
        elif [ "$ch" = "\\" ]; then
            cur+="$ch"
            escaped=1
        elif [ "$ch" = "," ]; then
            fields+=("$cur")
            cur=""
        else
            cur+="$ch"
        fi
    done
    fields+=("$cur")
    [ "${#fields[@]}" -ge 2 ] || return 0
    local active="${fields[0]}"
    active="${active//\\t/$'\t'}"
    local IFS=$'\t'
    read -r -a active_items <<< "$active"
    for token in "${active_items[@]}"; do
        token="${token#"${token%%[![:space:]]*}"}"
        token="${token%"${token##*[![:space:]]}"}"
        if [ "${token,,}" = "meta" ]; then
            changed=1
            continue
        fi
        [ -n "$token" ] && filtered+=("$token")
    done
    [ "$changed" = 1 ] || return 0
    if [ "${#filtered[@]}" -eq 0 ]; then
        filtered=(Alt+F1)
    fi
    keys_csv="$(IFS=','; printf '%s' "${filtered[*]}")"
    cleaned_raw="$(IFS=$'\t'; printf '%s' "${filtered[*]}")"
    cleaned_raw="${cleaned_raw//$'\t'/\\t}"
    new_value="$cleaned_raw"
    for ((i = 1; i < ${#fields[@]}; i++)); do
        new_value+=",${fields[$i]}"
    done
    new_line="${line%%=*}=${new_value}"
    tmp="$(mktemp "${file}.XXXXXX" 2>/dev/null || true)"
    if [ -n "$tmp" ]; then
        if ORIG_LINE="$line" NEW_LINE="$new_line" awk '
            BEGIN {
                orig = ENVIRON["ORIG_LINE"]
                repl = ENVIRON["NEW_LINE"]
                done = 0
            }
            !done && $0 == orig { print repl; done = 1; next }
            { print }
        ' "$file" > "$tmp"; then
            cat "$tmp" > "$file"
        fi
        rm -f "$tmp"
    fi
    # Aplicarlo en caliente evita reiniciar KWin o cerrar la sesión. Antes se
    # guardan los códigos actuales para devolver los mismos al desinstalar.
    if command -v gdbus >/dev/null 2>&1; then
        local keys action_id
        action_id="$(kglobalaccel_action_id "plasmashell" "activate application launcher" "" "")"
        gdbus call --session \
            --dest org.kde.kglobalaccel --object-path /kglobalaccel \
            --method org.kde.KGlobalAccel.shortcutKeys "$action_id" 2>/dev/null \
            | sed -n 's/^(\(\[.*\]\),)$/\1/p' \
            > "$PLASMA_LAUNCHER_BACKUP.keys" || true
        if keys="$(kglobalaccel_keys_from_shortcuts "$keys_csv")"; then
            kglobalaccel_call setShortcutKeys "$action_id" "$keys" 4
        fi
    fi
}

clear_legacy_menu_shortcut_kglobalaccel() {
    command -v gdbus >/dev/null 2>&1 || return 0
    local action_id
    action_id="$(kglobalaccel_action_id \
        "${LEGACY_SHORTCUT_ID}.desktop" "$MENU_SHORTCUT_ACTION" \
        "$MENU_SHORTCUT_FRIENDLY" "$MENU_SHORTCUT_FRIENDLY")"
    kglobalaccel_call setShortcutKeys "$action_id" "[]" 4
}

register_menu_shortcut_kglobalaccel() {
    command -v gdbus >/dev/null 2>&1 || return 0
    local action_id
    action_id="$(kglobalaccel_action_id \
        "$MENU_SHORTCUT_DESKTOP_ID" "$MENU_SHORTCUT_ACTION" \
        "$MENU_SHORTCUT_FRIENDLY" "$MENU_SHORTCUT_FRIENDLY")"
    kglobalaccel_call doRegister "$action_id"
    # Flags 6 = SetPresent (2) | NoAutoloading (4). Sin SetPresent la acción
    # recién registrada guarda las teclas pero queda con isPresent=false: D-Bus
    # la lista y invokeShortcut() funciona, pero pulsar Meta no dispara nada
    # porque KGlobalAccelD descarta acciones inactivas en keyEvent().
    kglobalaccel_call setShortcutKeys "$action_id" \
        "[([${MENU_SHORTCUT_KEYCODE},0,0,0],)]" 6
}

clear_menu_shortcut_kglobalaccel() {
    command -v gdbus >/dev/null 2>&1 || return 0
    local action_id
    action_id="$(kglobalaccel_action_id \
        "$MENU_SHORTCUT_DESKTOP_ID" "$MENU_SHORTCUT_ACTION" \
        "$MENU_SHORTCUT_FRIENDLY" "$MENU_SHORTCUT_FRIENDLY")"
    kglobalaccel_call setShortcutKeys "$action_id" "[]" 4
}

remove_shortcut() {
    cleanup_legacy_shortcuts
    rm -f "$DATA_HOME/applications/$MENU_SHORTCUT_DESKTOP_ID"
    rm -f "$DATA_HOME/kglobalaccel/$MENU_SHORTCUT_DESKTOP_ID"
    rm -f "$DATA_HOME/applications/steamos-gaming-mode.desktop"
    local file="$CONFIG_HOME/kglobalshortcutsrc"
    if [ -f "$file" ]; then
        sed -i "/$MENU_SHORTCUT_PATTERN/,/^\[/ s|^_launch=.*|_launch=none|" "$file"
        restore_plasma_launcher "$file"
    fi
    clear_menu_shortcut_kglobalaccel
}

# Devuelve a Plasma el atajo que free_meta_for_kabuto le quitó.
restore_plasma_launcher() {
    local file="$1"
    local previous escaped keys="" action_id
    [ -f "$PLASMA_LAUNCHER_BACKUP" ] || return 0
    previous="$(cat "$PLASMA_LAUNCHER_BACKUP")"
    keys="$(cat "$PLASMA_LAUNCHER_BACKUP.keys" 2>/dev/null || true)"
    rm -f "$PLASMA_LAUNCHER_BACKUP" "$PLASMA_LAUNCHER_BACKUP.keys"
    # El archivo separa los atajos con \t literal: sed no debe interpretarlo.
    escaped="$(printf '%s' "$previous" | sed 's/[\\&|]/\\&/g')"
    sed -i "s|^\(activate application launcher=\)[^,]*|\1$escaped|" "$file"
    # En caliente. Sin códigos guardados sólo se conocen los de fábrica.
    if [ -z "$keys" ]; then
        case "$previous" in
            'Meta') keys="[([16777250,0,0,0],)]" ;;
            'Meta\tAlt+F1') keys="[([16777250,0,0,0],),([150994992,0,0,0],)]" ;;
        esac
    fi
    if [ -n "$keys" ] && command -v gdbus >/dev/null 2>&1; then
        action_id="$(kglobalaccel_action_id "plasmashell" "activate application launcher" "" "")"
        kglobalaccel_call setShortcutKeys "$action_id" "$keys" 4
    fi
}

# Drop-ins de escala que instala este script. Sólo se borran los nuestros y
# el directorio si queda vacío: no se descartan drop-ins personalizados.
remove_scale_dropins() {
    local dropin_dir="$CONFIG_HOME/systemd/user/kabuto-shell.service.d"
    [ -d "$dropin_dir" ] || return 0
    rm -f "$dropin_dir/scale.conf" "$dropin_dir/scale-xdg.conf"
    rmdir "$dropin_dir" 2>/dev/null || true
}

fetch_theme_engine() {
    info "Obteniendo el motor accent-theme"
    if [ -d "$ACCENT_THEME_SOURCE/.git" ]; then
        git -C "$ACCENT_THEME_SOURCE" pull --ff-only >/dev/null 2>&1 || true
    elif [ -d "$ACCENT_THEME_SOURCE" ]; then
        info "usando el checkout local $ACCENT_THEME_SOURCE"
    else
        mkdir -p "$(dirname "$ACCENT_THEME_SOURCE")"
        case "$ACCENT_THEME_REPO" in
            http*) git clone --depth 1 "$ACCENT_THEME_REPO" "$ACCENT_THEME_SOURCE" ;;
            *) git clone "$ACCENT_THEME_REPO" "$ACCENT_THEME_SOURCE" ;;
        esac
    fi
}

install_theme_engine() {
    info "Instalando el motor accent-theme"
    bash "$ACCENT_THEME_SOURCE/install.sh" instalar
}

# El watcher de accent-theme sólo regenera cuando cambia kdeglobals. Si
# Plasma escribe el nuevo AccentColor del wallpaper antes de que arranque el
# servicio, la shell se quedaba con la paleta anterior hasta el siguiente
# cambio de fondo. Un ExecStartPre genera una vez al arrancar (sin bloquear
# el servicio si falla) y el watcher sigue atento a los cambios posteriores.
install_accent_startup_generate() {
    local dropin_dir="$CONFIG_HOME/systemd/user/accent-theme.service.d"
    local accent_exec
    mkdir -p "$dropin_dir"
    accent_exec="$(systemd_quote_exec "$ACCENT_THEME_BIN")"
    cat > "$dropin_dir/10-generate-on-start.conf" <<EOF
[Service]
ExecStartPre=-$accent_exec generate --source auto --once
EOF
    if systemctl_user_enabled; then
        systemctl --user daemon-reload 2>/dev/null || true
        systemctl --user try-restart accent-theme.service >/dev/null 2>&1 || true
    fi
}

register_kabuto_theme() {
    info "Registrando las plantillas y paletas de Kabuto Shell"
    "$ACCENT_THEME_BIN" register --app kabuto-shell \
        --descriptor "$ACCENT_THEME_DESCRIPTOR"
    "$ACCENT_THEME_BIN" register --app kabuto-shell-oled \
        --descriptor "$ACCENT_THEME_DESCRIPTOR_OLED"
    "$ACCENT_THEME_BIN" register --app kabuto-shell-perla \
        --descriptor "$ACCENT_THEME_DESCRIPTOR_PERLA"
    "$ACCENT_THEME_BIN" register --app kabuto-shell-ghost \
        --descriptor "$ACCENT_THEME_DESCRIPTOR_GHOST"
    "$ACCENT_THEME_BIN" register --app kabuto-shell-mamba-negra \
        --descriptor "$ACCENT_THEME_DESCRIPTOR_MAMBA_NEGRA"
    "$ACCENT_THEME_BIN" generate
}

link_xdg_cache() {
    if [ "$CACHE_HOME" = "$HOME/.cache" ]; then
        return 0
    fi
    mkdir -p "$CACHE_HOME" "$HOME/.cache/kabuto"
    if [ -L "$CACHE_HOME/kabuto" ]; then
        rm -f "$CACHE_HOME/kabuto"
    elif [ -e "$CACHE_HOME/kabuto" ]; then
        warn "$CACHE_HOME/kabuto ya existe y no es un enlace."
        info "Enlaza a mano si lo quieres usar: $HOME/.cache/kabuto" >&2
        return 0
    fi
    ln -s "$HOME/.cache/kabuto" "$CACHE_HOME/kabuto"
}

validate_one_palette() {
    local palette="$1"
    local missing_tokens=""
    local token
    if [ ! -f "$palette" ]; then
        fail "el motor no generó $palette"
        return 1
    fi
    while read -r token || [ -n "$token" ]; do
        [ -z "$token" ] && continue
        if ! grep -q "\"$token\"" "$palette"; then
            missing_tokens="$missing_tokens $token"
        fi
    done < "$ACCENT_THEME_TOKENS"
    if [ -n "$missing_tokens" ]; then
        fail "la paleta $palette no contiene:$missing_tokens"
        return 1
    fi
    info "Paleta validada: $(basename "$palette")"
}

validate_palette() {
    local palette
    for palette in "${ACCENT_THEME_PALETTES[@]}"; do
        validate_one_palette "$palette"
    done
}

install_kde_theme() {
    local shell_path="${1:-$SHELL_DIR}"
    # Copia también los recursos dentro de la shell instalada para que
    # kabuto-kde-theme pueda resincronizar la paleta más adelante.
    if [ -d "$KDE_THEME_SOURCE" ] && [ "$shell_path" != "$REPO" ] \
            && [ -w "$shell_path" ] 2>/dev/null; then
        mkdir -p "$shell_path/integration"
        rm -rf "$shell_path/integration/kde" "$shell_path/integration/sounds"
        cp -R "$KDE_THEME_SOURCE" "$shell_path/integration/kde"
        cp -R "$REPO/integration/sounds" "$shell_path/integration/sounds"
    fi
    local theme_bin="$BIN_DIR/kabuto-kde-theme"
    if [ ! -x "$theme_bin" ] && [ -x "$REPO/backend/bin/kabuto-kde-theme" ]; then
        theme_bin="$REPO/backend/bin/kabuto-kde-theme"
    fi
    if [ -x "$theme_bin" ]; then
        if "$theme_bin" --install --sync --no-apply >/dev/null 2>&1; then
            ok "Tema global de KDE instalado (Kabuto, Kabuto Claro, Kabuto Perla)"
            info "Seleccionable en Configuracion del Sistema > Tema global > Kabuto"
        else
            warn "no se pudo instalar el tema global Kabuto de KDE"
        fi
    else
        warn "falta el binario kabuto-kde-theme; no se instaló el tema global Kabuto"
    fi
}

remove_kde_theme() {
    local theme_bin="$BIN_DIR/kabuto-kde-theme"
    if [ -x "$theme_bin" ]; then
        "$theme_bin" --uninstall >/dev/null 2>&1 || true
    fi
    rm -f "$BIN_DIR/kabuto-kde-theme"
}

install_theme() {
    install_app_theme_assets
    install_kde_theme "${ACTIVE_SHELL_DIR:-$SHELL_DIR}"
    info "Conectando el tema accent-theme"
    require_theme_dependencies
    require_kde_theme_dependencies
    fetch_theme_engine
    install_theme_engine
    # El motor externo puede arrastrar registros de paletas de la shell de
    # versiones anteriores; se retiran antes de registrar las de Kabuto.
    rm -f "$CONFIG_HOME/accent-theme/templates.d/"*shell*.toml
    rm -rf "$CONFIG_HOME/accent-theme/templates/"*shell*
    install_accent_startup_generate
    register_kabuto_theme
    link_xdg_cache
    validate_palette
    # Sincroniza KDE y las apps (Kvantum/GTK/Qt) con la paleta activa real
    # de la shell, que puede venir del wallpaper elegido y del estilo activo.
    if [ -x "$BIN_DIR/kabuto-kde-theme" ]; then
        "$BIN_DIR/kabuto-kde-theme" --sync --no-apply >/dev/null 2>&1 \
            || warn "no se pudo sincronizar la paleta con KDE y las apps"
    fi
}

remove_kabuto_theme() {
    rm -f "$ACCENT_THEME_INSTALLED_DESCRIPTOR" \
        "$ACCENT_THEME_INSTALLED_DESCRIPTOR_OLED" \
        "$ACCENT_THEME_INSTALLED_DESCRIPTOR_PERLA" \
        "$ACCENT_THEME_INSTALLED_DESCRIPTOR_GHOST" \
        "$ACCENT_THEME_INSTALLED_DESCRIPTOR_MAMBA_NEGRA"
    rm -rf "$ACCENT_THEME_TEMPLATE_DIR" \
        "$ACCENT_THEME_TEMPLATE_DIR_OLED" \
        "$ACCENT_THEME_TEMPLATE_DIR_PERLA" \
        "$ACCENT_THEME_TEMPLATE_DIR_GHOST" \
        "$ACCENT_THEME_TEMPLATE_DIR_MAMBA_NEGRA"
    rm -rf "$APP_THEME_CONFIG_DIR"
    rm -f "$CONFIG_HOME/kabuto/app-theme.json"
    remove_kde_theme
    rm -f "$CONFIG_HOME/systemd/user/accent-theme.service.d/10-generate-on-start.conf"
    rmdir "$CONFIG_HOME/systemd/user/accent-theme.service.d" 2>/dev/null || true
    rm -f "${ACCENT_THEME_PALETTES[@]}"
    if [ -L "$CACHE_HOME/kabuto" ]; then
        rm -f "$CACHE_HOME/kabuto"
    fi
}

uninstall_theme() {
    remove_kabuto_theme
    if [ ! -f "$ACCENT_THEME_SOURCE/install.sh" ]; then
        return 0
    fi
    info "Desinstalando el motor accent-theme"
    bash "$ACCENT_THEME_SOURCE/install.sh" desinstalar
}

uninstall() {
    banner
    section "Desinstalando Kabuto Shell"
    if systemctl_user_enabled; then
        systemctl --user disable --now kabuto-shell.service >/dev/null 2>&1 || true
        systemctl --user disable --now kabuto-guardian.service >/dev/null 2>&1 || true
    fi
    rm -f "$CONFIG_HOME/systemd/user/kabuto-shell.service"
    rm -f "$CONFIG_HOME/systemd/user/kabuto-guardian.service"
    rm -f "$CONFIG_HOME/systemd/user/default.target.wants/kabuto-shell.service" \
        "$CONFIG_HOME/systemd/user/graphical-session.target.wants/kabuto-shell.service" \
        "$CONFIG_HOME/systemd/user/default.target.wants/kabuto-guardian.service" \
        "$CONFIG_HOME/systemd/user/graphical-session.target.wants/kabuto-guardian.service"
    remove_scale_dropins
    if [ -x "$BIN_DIR/kabuto-wm" ]; then
        "$BIN_DIR/kabuto-wm" screen-filter --off >/dev/null 2>&1 || true
    fi
    rm -rf "$SHELL_DIR"
    # Kani es exclusivo de Kabuto: sin Kabuto no queda motor. Se borra su
    # prefijo propio opt/kabuto-kani (bin/qs + bundle); nunca se toca el
    # `qs`/`quickshell` del sistema porque Kani jamas se instalo ahi.
    # Prefijo de usuario: mismo criterio que packaging/user-bootstrap.sh y el
    # lanzador (XDG_BIN_HOME manda; por defecto ~/.local). Se conservan los
    # candidatos históricos por si la instalación era anterior.
    rm -rf "$(dirname "${BIN_DIR%/}")/opt/kabuto-kani" \
        "$(dirname "${BIN_DIR%/}")/opt/kabuto-kani-prev" \
        "${XDG_DATA_HOME:-$HOME/.local/share}/../opt/kabuto-kani" \
        "$HOME/.local/opt/kabuto-kani" 2>/dev/null || true
    rm -f "$BIN_DIR/kani"
    # Drop-in de prueba/opcional creado por el usuario (KANI_RHI=vulkan):
    # sin Kabuto no debe quedar un Environment fantasma que systemd siga
    # aplicando a una unidad inexistente. Se retira con el resto.
    rm -f "$CONFIG_HOME/systemd/user/kabuto-shell.service.d/kani-vulkan.conf"
    rm -f "$CONFIG_HOME/systemd/user/kabuto-shell.service.d/10-runtime-escape.conf"
    rmdir "$CONFIG_HOME/systemd/user/kabuto-shell.service.d" 2>/dev/null || true
    if [ -n "${XDG_RUNTIME_DIR:-}" ] && systemctl_user_enabled; then
        systemctl --user daemon-reload >/dev/null 2>&1 || true
    fi
    rm -f "$AUTOSTART_DIR/kabuto.desktop"
    rm -f "$AUTOSTART_DIR/kabuto-desktops-bridge.desktop"
    rm -f "$AUTOSTART_DIR/kabuto-guardian.desktop"
    rm -f "$BIN_DIR/kabuto-desktops-bootstrap.sh"
    rm -f "$BIN_DIR/kabuto-desktops-daemon"
    rm -f "$BIN_DIR/kabuto-guardian.sh"
    rm -f "$BIN_DIR/kabuto-update-check.sh"
    rm -f "$BIN_DIR/kabuto-update.sh"
    rm -f "$BIN_DIR/kabuto-wm" "$BIN_DIR/kabuto-shell" \
        "$BIN_DIR/kabuto-shell-ipc" "$BIN_DIR/kabuto-shell-path"
    rm -f "$BIN_DIR/kabuto" "$BIN_DIR/kabuto-cli" \
        "$BIN_DIR/kabuto-wallpaper" "$BIN_DIR/kabuto-kde-wallpaper" \
        "$BIN_DIR/kabuto-kde-theme" "$BIN_DIR/kabuto-deps" \
        "$BIN_DIR/kabuto-texture" \
        "$BIN_DIR/kabuto-spectrumfeed" "$BIN_DIR/kabuto-state" \
        "$BIN_DIR/kabuto-clipboard" "$BIN_DIR/kabuto-gcal" \
        "$BIN_DIR/kabuto-lyrics"
    rm -f "$CONFIG_HOME/systemd/user/kabuto-shell.service"
    rm -f "$BIN_DIR/niri-solo-maximize"
    rm -f "$UPDATE_CONF"
    rm -rf "$DATA_HOME/kwin/scripts/kabutodesktops" \
        "$DATA_HOME/kwin/scripts/kabutohandheld" \
        "$DATA_HOME/kwin/effects/kabutofilter" \
        "$DATA_HOME/kabuto/screen-filter"
    rm -f "$CONFIG_HOME/kabuto/screen-filter-origins.json"
    rm -f "$CONFIG_HOME/plasma-workspace/env/10-kabuto-path.sh"
    remove_shortcut
    remove_notification_portal
    uninstall_theme
    section "Resumen"
    ok "Kabuto Shell, servicio, atajos y tema retirados"
    info "Tu configuración de Kabuto Shell se conserva."
    info "Si queda un proceso de la shell: pkill -f 'kani -p $SHELL_DIR'"
}

COMMAND="instalar"
ASSUME_YES="${KABUTO_ASSUME_YES:-0}"
for argument in "$@"; do
    case "$argument" in
        -y|--yes) ASSUME_YES=1 ;;
        instalar|desinstalar) COMMAND="$argument" ;;
        -h|--help|help) COMMAND="help" ;;
        *)
            fail "opción desconocida: $argument"
            usage >&2
            exit 1
            ;;
    esac
done

case "$COMMAND" in
    instalar)
        banner
        section "Comprobando entorno"
        preflight_session
        ensure_dependencies
        require_runtime
        require_brightness_dependencies

        section "Instalando shell"
        EXISTING_SHELL_DIR="$(existing_shell_dir || true)"
        if [ -n "$EXISTING_SHELL_DIR" ] && [ "$EXISTING_SHELL_DIR" != "$SHELL_DIR" ]; then
            info "Reutilizando la shell existente en $EXISTING_SHELL_DIR"
            if [ -f "$EXISTING_SHELL_DIR/scripts/kabuto-shell" ]; then
                chmod 755 "$EXISTING_SHELL_DIR/scripts/kabuto-shell"
            else
                # El lanzador lo ejecuta systemd como ExecStart: si falta,
                # el servicio no arranca (203/EXEC).
                mkdir -p "$EXISTING_SHELL_DIR/scripts"
                install -m755 "$REPO/scripts/kabuto-shell" \
                    "$EXISTING_SHELL_DIR/scripts/kabuto-shell"
            fi
            ACTIVE_SHELL_DIR="$EXISTING_SHELL_DIR"
        else
            install_shell
            ACTIVE_SHELL_DIR="$SHELL_DIR"
        fi

        # Orden seguro: primero archivos, puente y tema; el servicio arranca
        # al final. Si el tema falla, no queda una shell a medias arrancada.
        section "Integración y arranque"
        install_bridge "$ACTIVE_SHELL_DIR"
        install_autostart
        install_updater "$ACTIVE_SHELL_DIR"
        install_notification_portal

        section "Tema y apariencia"
        install_theme

        section "Servicio y atajos"
        install_shell_service "$ACTIVE_SHELL_DIR"
        install_guardian_service
        install_cli_aliases "$ACTIVE_SHELL_DIR"
        install_scale
        install_shortcut "$ACTIVE_SHELL_DIR"
        refresh_shortcut_hint

        section "Resumen"
        ok "Shell instalada en $ACTIVE_SHELL_DIR"
        ok "Binarios Go en $BIN_DIR (kabuto-wm, kabuto, kabuto-kde-theme, kabuto-wallpaper…)"
        ok "Servicio de usuario kabuto-shell.service activado al iniciar sesión"
        ok "Tema global de KDE y paletas accent-theme (5 estilos)"
        if [ "${NOTIFICATION_PORTAL_CONFIGURED:-0}" = "1" ]; then
            ok "Portal de notificaciones: apps Flatpak enrutadas al backend GTK"
            info "Reinicia la sesión (o xdg-desktop-portal) para aplicar el portal de notificaciones"
        fi
        info "Atajo global: $MENU_SHORTCUT_KEY abre el menú central"
        printf '\n  Próximos pasos:\n'
        info "1. Probar ahora: $BIN_DIR/kabuto-shell (motor Kani)"
        info "2. Reinicia la sesión para aplicar el atajo global y el servicio"
        ;;
    desinstalar)
        uninstall
        ;;
    help)
        usage
        ;;
esac
