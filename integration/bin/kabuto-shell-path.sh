#!/bin/bash
# Devuelve la ruta de la carpeta de la shell viva de Kabuto.
#
# La ruta no es fija: install.sh la deja en ~/.config/quickshell/kabuto,
# pero una instalación existente puede arrancarse desde su propio clon.
# Desde que la shell arranca como servicio, la fuente de verdad es la unit
# kabuto-shell.service; el .desktop de autostart queda como compatibilidad
# con las instalaciones anteriores a ese cambio.
set -u

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
SYSTEMD_UNIT="$CONFIG_HOME/systemd/user/kabuto-shell.service"
AUTOSTART_FILE="$CONFIG_HOME/autostart/kabuto.desktop"
FALLBACK_SHELL_DIR="$CONFIG_HOME/quickshell/kabuto"

is_truthy() {
    case "${1:-}" in
        1|[Tt][Rr][Uu][Ee]|[Yy][Ee][Ss]|[Oo][Nn]|si|SI|Si|sI|sí|Sí|sÍ|SÍ) return 0 ;;
    esac
    return 1
}

systemctl_enabled() {
    if is_truthy "${KABUTO_NO_SYSTEMCTL:-0}"; then
        return 1
    fi
    command -v systemctl >/dev/null 2>&1
}

# Decodifica un valor path= de `systemctl show` (puede traer espacios sin
# comillas y escapes \xHH de systemd); no corta en el primer espacio.
systemd_unescape_path() {
    local raw="$1" out="" ch hex i=0
    raw="${raw#"${raw%%[![:space:]]*}"}"
    raw="${raw%"${raw##*[![:space:]]}"}"
    case "$raw" in
        \"*\") raw="${raw:1:${#raw}-2}" ;;
    esac
    while [ "$i" -lt "${#raw}" ]; do
        ch="${raw:i:1}"
        i=$((i + 1))
        if [ "$ch" = '\' ] && [ "$i" -lt "${#raw}" ]; then
            ch="${raw:i:1}"
            i=$((i + 1))
            if [ "$ch" = "x" ] && [ $((i + 2)) -le "${#raw}" ]; then
                hex="${raw:i:2}"
                case "$hex" in
                    [0-9A-Fa-f][0-9A-Fa-f])
                        out+="$(printf "\\x$hex")"
                        i=$((i + 2))
                        continue
                        ;;
                esac
            fi
            out+="$ch"
        else
            out+="$ch"
        fi
    done
    out="${out//%%/%}"
    printf '%s\n' "$out"
}

# Decodifica el primer argumento de una línea ExecStart= de systemd.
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

# Parsea Exec= de un .desktop respetando comillas/escapes.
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

# Del lanzador (scripts/kabuto-shell) sale la carpeta de la shell.
shell_root_from_launcher() {
    local launcher="$1" detected
    [ -n "$launcher" ] || return 1
    [ -f "$launcher" ] || return 1
    detected="$(cd "$(dirname "$launcher")/.." && pwd)"
    [ -f "$detected/shell.qml" ] || return 1
    printf '%s\n' "$detected"
}

# 1. La unit instalada: su ExecStart apunta al lanzador.
if [ -r "$SYSTEMD_UNIT" ]; then
    raw_exec="$(sed -n 's/^ExecStart=//p' "$SYSTEMD_UNIT" | head -n 1)"
    launcher="$(systemd_decode_exec "$raw_exec")"
    detected="$(shell_root_from_launcher "$launcher" || true)"
    if [ -n "$detected" ]; then
        printf '%s\n' "$detected"
        exit 0
    fi
fi

# 2. systemd en vivo: la unit puede estar fuera de XDG o haber cambiado.
if systemctl_enabled; then
    exec_start="$(systemctl --user show kabuto-shell.service \
        -p ExecStart --value 2>/dev/null || true)"
    launcher="$(printf '%s\n' "$exec_start" \
        | sed -n 's/.*path=\(.*\) ; argv.*/\1/p' | head -n 1)"
    if [ -z "$launcher" ]; then
        launcher="$(printf '%s\n' "$exec_start" \
            | sed -n 's/.*path=\([^ ;]*\).*/\1/p' | head -n 1)"
    fi
    launcher="$(systemd_unescape_path "$launcher")"
    detected="$(shell_root_from_launcher "$launcher" || true)"
    if [ -n "$detected" ]; then
        printf '%s\n' "$detected"
        exit 0
    fi
fi

# 3. Autostart antiguo (instalaciones previas al servicio).
if [ -r "$AUTOSTART_FILE" ]; then
    raw_exec="$(sed -n 's/^Exec=//p' "$AUTOSTART_FILE" | head -n 1)"
    desktop_parse_exec "$raw_exec"
    if [ "${#DESKTOP_EXEC_ARGS[@]}" -gt 0 ]; then
        case "${DESKTOP_EXEC_ARGS[0]}" in
            */scripts/kabuto-shell)
                launcher="${DESKTOP_EXEC_ARGS[0]}"
                detected="$(shell_root_from_launcher "$launcher" || true)"
                if [ -n "$detected" ]; then
                    printf '%s\n' "$detected"
                    exit 0
                fi
                ;;
        esac
        i=0
        while [ $((i + 2)) -lt "${#DESKTOP_EXEC_ARGS[@]}" ]; do
            if [ "${DESKTOP_EXEC_ARGS[i + 1]}" = "-p" ]; then
                detected="${DESKTOP_EXEC_ARGS[i + 2]}"
                if [ -f "$detected/shell.qml" ]; then
                    printf '%s\n' "$detected"
                    exit 0
                fi
            fi
            i=$((i + 1))
        done
    fi
fi

# 4. Ruta por defecto de XDG.
if [ -f "$FALLBACK_SHELL_DIR/shell.qml" ]; then
    printf '%s\n' "$FALLBACK_SHELL_DIR"
    exit 0
fi

exit 1
