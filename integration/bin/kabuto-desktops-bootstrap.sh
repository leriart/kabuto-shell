#!/usr/bin/env bash
# Arranca el puente de escritorios (demonio Go + script KWin) si falta.
# Idempotente: se puede correr en cada login sin duplicar nada.
# Kabuto Shell sólo usa KDE Plasma 6 (KWin).
set -u

BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
DAEMON="$BIN_DIR/kabuto-desktops-daemon"
[ -x "$DAEMON" ] || DAEMON="$(command -v kabuto-desktops-daemon 2>/dev/null || true)"
SCRIPT="$DATA_HOME/kwin/scripts/kabutodesktops/contents/code/main.js"
CACHE_BASE="${XDG_CACHE_HOME:-$HOME/.cache}"
CACHE="$CACHE_BASE/kabuto/desktops.json"
LOG="${TMPDIR:-/tmp}/kabuto-desktops.log"

ere_escape() {
    printf '%s' "$1" | sed 's/[][\\.^$*+?(){}|]/\\&/g'
}

# El demonio queda deliberadamente desacoplado de este script (nohup + disown)
# para sobrevivir al cierre de la sesión de autostart; systemd no lo gestiona.
if [ -n "$DAEMON" ] && [ -x "$DAEMON" ]; then
    daemon_ere="$(ere_escape "$(basename "$DAEMON")")"
    if ! pgrep -f "(^|/)${daemon_ere}($| )" >/dev/null 2>&1; then
        nohup "$DAEMON" >"$LOG" 2>&1 &
        disown
    fi
fi

COMPOSITOR="$(kabuto-wm detect 2>/dev/null || echo kwin)"
if [ "$COMPOSITOR" != "kwin" ]; then
    exit 0
fi

# El caché sirve si es del arranque actual: evita esperar al demonio cuando
# ya hay estado utilizable (y no resucita ventanas de la sesión anterior).
cache_is_current() {
    [ -r "$CACHE" ] || return 1
    local boot=""
    if [ -r /proc/sys/kernel/random/boot_id ]; then
        boot="$(tr -d '[:space:]' < /proc/sys/kernel/random/boot_id)"
    fi
    if [ -z "$boot" ]; then
        return 0
    fi
    grep -Eq "\"bootId\"[[:space:]]*:[[:space:]]*\"${boot}\"" "$CACHE" 2>/dev/null
}

# Herramientas D-Bus disponibles, en orden de preferencia (qdbus6 primero por
# compatibilidad, luego la cadena de respaldo del backend).
DBUS_TOOLS=()
for tool in qdbus6 gdbus busctl qdbus dbus-send; do
    if command -v "$tool" >/dev/null 2>&1; then
        DBUS_TOOLS+=("$tool")
    fi
done

dbus_get_state_once() {
    for tool in "${DBUS_TOOLS[@]}"; do
        case "$tool" in
            qdbus6)
                timeout 3 qdbus6 --session org.kabuto.Desktops /Desktops \
                    org.kabuto.Desktops.GetState >/dev/null 2>&1 && return 0
                ;;
            gdbus)
                timeout 3 gdbus call --session \
                    --dest org.kabuto.Desktops --object-path /Desktops \
                    --method org.kabuto.Desktops.GetState >/dev/null 2>&1 && return 0
                ;;
            busctl)
                timeout 3 busctl --user call org.kabuto.Desktops /Desktops \
                    org.kabuto.Desktops GetState >/dev/null 2>&1 && return 0
                ;;
            qdbus)
                timeout 3 qdbus org.kabuto.Desktops /Desktops \
                    org.kabuto.Desktops.GetState >/dev/null 2>&1 && return 0
                ;;
            dbus-send)
                timeout 3 dbus-send --session --print-reply \
                    --dest=org.kabuto.Desktops /Desktops \
                    org.kabuto.Desktops.GetState >/dev/null 2>&1 && return 0
                ;;
        esac
    done
    return 1
}

gvariant_string() {
    printf '"%s"' "$(printf '%s' "$1" \
        | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')"
}

kwin_call_tool() {
    local tool="$1" method="$2" script="${3:-}" name="${4:-}"
    local q_script q_name
    case "$tool" in
        qdbus6|qdbus)
            qdbus_call() {
                local qtool="$1"
                shift
                if [ "$qtool" = "qdbus6" ]; then
                    qdbus6 --session "$@"
                else
                    qdbus "$@"
                fi
            }
            case "$method" in
                loadScript)
                    qdbus_call "$tool" org.kde.KWin /Scripting \
                        org.kde.kwin.Scripting.loadScript "$script" "$name"
                    ;;
                unloadScript)
                    qdbus_call "$tool" org.kde.KWin /Scripting \
                        org.kde.kwin.Scripting.unloadScript "$name"
                    ;;
                isScriptLoaded)
                    qdbus_call "$tool" org.kde.KWin /Scripting \
                        org.kde.kwin.Scripting.isScriptLoaded "$name"
                    ;;
                start)
                    qdbus_call "$tool" org.kde.KWin /Scripting \
                        org.kde.kwin.Scripting.start
                    ;;
            esac
            ;;
        gdbus)
            q_script="$(gvariant_string "$script")"
            q_name="$(gvariant_string "$name")"
            case "$method" in
                loadScript)
                    gdbus call --session --dest org.kde.KWin \
                        --object-path /Scripting \
                        --method org.kde.kwin.Scripting.loadScript \
                        "$q_script" "$q_name"
                    ;;
                unloadScript)
                    gdbus call --session --dest org.kde.KWin \
                        --object-path /Scripting \
                        --method org.kde.kwin.Scripting.unloadScript "$q_name"
                    ;;
                isScriptLoaded)
                    gdbus call --session --dest org.kde.KWin \
                        --object-path /Scripting \
                        --method org.kde.kwin.Scripting.isScriptLoaded "$q_name"
                    ;;
                start)
                    gdbus call --session --dest org.kde.KWin \
                        --object-path /Scripting \
                        --method org.kde.kwin.Scripting.start
                    ;;
            esac
            ;;
        busctl)
            case "$method" in
                loadScript)
                    busctl --user call org.kde.KWin /Scripting \
                        org.kde.kwin.Scripting loadScript ss "$script" "$name"
                    ;;
                unloadScript)
                    busctl --user call org.kde.KWin /Scripting \
                        org.kde.kwin.Scripting unloadScript s "$name"
                    ;;
                isScriptLoaded)
                    busctl --user call org.kde.KWin /Scripting \
                        org.kde.kwin.Scripting isScriptLoaded s "$name"
                    ;;
                start)
                    busctl --user call org.kde.KWin /Scripting \
                        org.kde.kwin.Scripting start
                    ;;
            esac
            ;;
        dbus-send)
            case "$method" in
                loadScript)
                    dbus-send --session --print-reply --dest=org.kde.KWin \
                        /Scripting org.kde.kwin.Scripting.loadScript \
                        "string:$script" "string:$name"
                    ;;
                unloadScript)
                    dbus-send --session --print-reply --dest=org.kde.KWin \
                        /Scripting org.kde.kwin.Scripting.unloadScript \
                        "string:$name"
                    ;;
                isScriptLoaded)
                    dbus-send --session --print-reply --dest=org.kde.KWin \
                        /Scripting org.kde.kwin.Scripting.isScriptLoaded \
                        "string:$name"
                    ;;
                start)
                    dbus-send --session --print-reply --dest=org.kde.KWin \
                        /Scripting org.kde.kwin.Scripting.start
                    ;;
            esac
            ;;
    esac
}

kwin_call() {
    local method="$1" script="${2:-}" name="${3:-}" tool
    for tool in "${DBUS_TOOLS[@]}"; do
        if kwin_call_tool "$tool" "$method" "$script" "$name"; then
            return 0
        fi
    done
    return 1
}

WAIT_SECONDS="${KABUTO_DESKTOPS_BOOTSTRAP_TIMEOUT:-30}"
case "$WAIT_SECONDS" in
    ''|*[!0-9]*) WAIT_SECONDS=30 ;;
esac
# Sin ninguna herramienta D-Bus no tiene sentido esperar 30 s a que responda
# el demonio: se salta el bucle y se intenta sólo la carga si hay forma.
if [ "${#DBUS_TOOLS[@]}" -gt 0 ]; then
    deadline=$((SECONDS + WAIT_SECONDS))
    while [ "$SECONDS" -lt "$deadline" ]; do
        cache_is_current && break
        # timeout evita que una herramienta D-Bus colgada bloquee el arranque.
        dbus_get_state_once && break
        cache_is_current && break
        sleep 1
    done
fi

# Recarga siempre el script puente al iniciar sesión: si una actualización
# cambió main.js, un isScriptLoaded=true dejaba cargada la versión antigua en
# KWin hasta el siguiente reinicio.
if kwin_call isScriptLoaded "" kabutodesktops 2>/dev/null | grep -qi true; then
    kwin_call unloadScript "" kabutodesktops >/dev/null 2>&1 || true
fi
kwin_call loadScript "$SCRIPT" kabutodesktops >/dev/null 2>&1 || true
kwin_call start >/dev/null 2>&1 || true
