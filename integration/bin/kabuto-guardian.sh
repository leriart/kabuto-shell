#!/bin/bash
# Kabuto — guardián del render.
#
# Cuando el driver gráfico se queda sin memoria, Quickshell pierde el
# contexto GL ("Graphics device lost, cleaning up scenegraph and releasing
# RHI"). El proceso sigue vivo, así que systemd no lo reinicia, pero algunas
# superficies dejan de pintarse: por ejemplo el cristal de la barra
# desaparece y sólo quedan los iconos flotando.
#
# Este vigilante lee el log de la instancia activa y reinicia la shell en
# cuanto aparece la pérdida de contexto. Cada arranque de Quickshell crea un
# directorio nuevo en `quickshell/by-id`, así que el log se resuelve por el
# PID vivo (`quickshell/by-pid/<pid>`) cada pocos segundos. Vive en el
# arranque automático del usuario y no escribe nada en disco.
set -u

SERVICE="${KABUTO_SERVICE:-kabuto-shell.service}"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
BIN_DIR="${XDG_BIN_HOME:-${HOME:-}/.local/bin}"

contains_gamescope() {
    case "$1" in
        *[Gg][Aa][Mm][Ee][Ss][Cc][Oo][Pp][Ee]*) return 0 ;;
    esac
    return 1
}

is_truthy() {
    case "${1:-}" in
        1|[Tt][Rr][Uu][Ee]|[Yy][Ee][Ss]|[Oo][Nn]|si|SI|Si|sI|sí|Sí|sÍ|SÍ) return 0 ;;
    esac
    return 1
}

kabuto_no_systemctl() {
    is_truthy "${KABUTO_NO_SYSTEMCTL:-0}"
}

systemctl_enabled() {
    kabuto_no_systemctl && return 1
    command -v systemctl >/dev/null 2>&1
}

ere_escape() {
    printf '%s' "$1" | sed 's/[][\\.^$*+?(){}|]/\\&/g'
}

guardian_session_env=""
guardian_in_gamescope() {
    local value key
    for value in "${XDG_CURRENT_DESKTOP:-}" "${DESKTOP_SESSION:-}" "${XDG_SESSION_DESKTOP:-}"; do
        if contains_gamescope "$value"; then
            return 0
        fi
    done
    if systemctl_enabled; then
        if [ -z "$guardian_session_env" ]; then
            guardian_session_env="$(systemctl --user show-environment 2>/dev/null || true)"
        fi
        if [ -n "$guardian_session_env" ]; then
            for key in XDG_CURRENT_DESKTOP DESKTOP_SESSION XDG_SESSION_DESKTOP; do
                value="$(printf '%s\n' "$guardian_session_env" \
                    | sed -n "s/^$key=//p" | head -n 1)"
                if contains_gamescope "$value"; then
                    return 0
                fi
            done
        fi
    fi
    return 1
}

# En modo juegos (gamescope) no hay Plasma/KWin que vigilar: el guardián sale
# sin tocar kabuto-shell.service.
if guardian_in_gamescope; then
    echo "kabuto-guardian: sesión gamescope detectada; no se vigila la shell." >&2
    exit 0
fi

# Con systemd desactivado (pruebas/entornos aislados) no se consulta el
# gestor de usuario ni se lanza una shell real: estado seguro y salida.
if kabuto_no_systemctl; then
    echo "kabuto-guardian: KABUTO_NO_SYSTEMCTL activo; no se vigila la shell." >&2
    exit 0
fi

# La ruta de la shell la dice la unit que la arranca. Al arrancar como
# servicio systemd el PATH incluye ~/.local/bin; si se lanza desde un
# autostart antiguo con PATH mínimo, busca también junto a este script.
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HELPER="$(command -v kabuto-shell-path 2>/dev/null || true)"
if [ ! -x "$HELPER" ]; then
    for candidate in \
        "$SELF/kabuto-shell-path" \
        "$SELF/kabuto-shell-path.sh" \
        "$BIN_DIR/kabuto-shell-path" \
        "$BIN_DIR/kabuto-shell-path.sh"; do
        if [ -x "$candidate" ]; then
            HELPER="$candidate"
            break
        fi
    done
fi

# Una sola instancia por sesión: durante una actualización podría convivir
# con el autostart antiguo. Si flock no está disponible, sigue sin bloqueo.
if command -v flock >/dev/null 2>&1; then
    lock_file="${KABUTO_GUARDIAN_LOCK:-$RUNTIME_DIR/kabuto-guardian.lock}"
    if exec 9>"$lock_file" 2>/dev/null; then
        if ! flock -n 9; then
            exit 0
        fi
    fi
fi

# Al inicio de sesión la shell puede tardar en aparecer: el guardián espera
# en vez de rendirse y dejar la sesión sin vigilancia.
wait_for_shell() {
    local deadline=$((SECONDS + 60))
    while [ "$SECONDS" -lt "$deadline" ]; do
        if [ -n "$HELPER" ] && [ -x "$HELPER" ]; then
            SHELL_PATH="$("$HELPER" 2>/dev/null || true)"
        fi
        [ -n "$SHELL_PATH" ] && return 0
        sleep 1
    done
    return 1
}

SHELL_PATH=""
if ! wait_for_shell; then
    echo "kabuto-guardian: no encuentro la ruta de la shell de Kabuto" >&2
    exit 1
fi

current_log=""
tail_pid=""
reader_pid=""
missing_polls=0
missing_limit=3
seen_active=0
prev_pid=""

# Detiene el lector y el tail real. El `$!` de un pipeline apunta al subshell
# del while, no a `tail -F`; guardamos el PID del proceso de sustitución para
# que al cambiar de log no quede un tail huérfano.
stop_tail() {
    if [ -n "$tail_pid" ]; then
        kill "$tail_pid" 2>/dev/null || true
    fi
    if [ -n "$reader_pid" ]; then
        kill "$reader_pid" 2>/dev/null || true
    fi
    if [ -n "$tail_pid" ]; then
        wait "$tail_pid" 2>/dev/null || true
        tail_pid=""
    fi
    if [ -n "$reader_pid" ]; then
        wait "$reader_pid" 2>/dev/null || true
        reader_pid=""
    fi
}

start_tail() {
    local log="$1"
    local fd
    exec {fd}< <(tail -F -n 0 -- "$log" 2>/dev/null)
    tail_pid=$!
    (
        while IFS= read -r line <&"$fd"; do
            case "$line" in
                *"Graphics device lost"*)
                    if ! guardian_in_gamescope; then
                        if systemctl_enabled; then
                            systemctl --user restart "$SERVICE" || true
                        fi
                    fi
                    # Deja respirar al arranque para no encadenar reinicios.
                    sleep 5
                    ;;
            esac
        done
    ) &
    reader_pid=$!
    exec {fd}<&-
}

cleanup() {
    stop_tail
}
trap cleanup EXIT
trap 'exit 0' TERM INT HUP

shell_path_ere="$(ere_escape "$SHELL_PATH")"
while true; do
    pid="$(pgrep -f "(^|/)(quickshell|qs|kani) -p ${shell_path_ere}($| )" 2>/dev/null | head -n 1 || true)"
    service_state=""

    # Arranque fallido, unidad que no llegó a iniciarse o sesión que no la
    # levantó: sin shell no hay ni barra ni menús, así que si lleva ~6 s
    # ausente se relanza. Si la unidad estuvo activa y quedó inactiva sin
    # fallo, fue `systemctl --user stop` y se respeta. Los contadores son
    # por sondeo, no por segundos: missing_limit sigue valiendo 3 sondeos
    # aunque el intervalo en reposo sea de 10 s (el estado inactivo tras
    # verla activa no se relanza igual, así que no hay recuperación peor).
    if [ -n "$pid" ]; then
        # El proceso vivo ya confirma que la unidad está activa: no hace
        # falta preguntar a systemd en cada sondeo.
        seen_active=1
        missing_polls=0
    else
        if systemctl_enabled; then
            service_state="$(systemctl --user show --property=ActiveState --value \
                "$SERVICE" 2>/dev/null | head -n 1 || true)"
        fi
        if [ "$service_state" = "active" ] \
            || [ "$service_state" = "activating" ] \
            || [ "$service_state" = "reloading" ]; then
            # systemd la está levantando o ya corre: no se duplica.
            seen_active=1
            missing_polls=0
        elif [ "$service_state" = "inactive" ] && [ "$seen_active" = "1" ]; then
            missing_polls=0
        else
            missing_polls=$((missing_polls + 1))
            if [ "$missing_polls" -ge "$missing_limit" ]; then
                missing_polls=0
                seen_active=0
                if guardian_in_gamescope; then
                    exit 0
                fi
                if systemctl_enabled && systemctl --user cat "$SERVICE" >/dev/null 2>&1; then
                    if [ "$service_state" = "failed" ]; then
                        systemctl --user reset-failed "$SERVICE" >/dev/null 2>&1 || true
                    fi
                    # La shell la trae el servicio: se reinicia, no se duplica.
                    systemctl --user restart "$SERVICE" 2>/dev/null || true
                elif ! kabuto_no_systemctl; then
                    setsid sh "$SHELL_PATH/scripts/kabuto-shell" >/dev/null 2>&1 &
                fi
            fi
        fi
    fi

    log=""
    if [ -n "$pid" ]; then
        # Quickshell C++ usa quickshell/by-pid; Kani/qs pueden usar su propio
        # directorio. Se elige el log que exista para el PID vivo.
        for log_root in quickshell kani qs; do
            candidate_log="$RUNTIME_DIR/$log_root/by-pid/$pid/log.log"
            if [ -e "$candidate_log" ]; then
                log="$candidate_log"
                break
            fi
        done
    fi

    if [ -n "$log" ] && [ "$log" != "$current_log" ]; then
        stop_tail
        current_log="$log"
        start_tail "$log"
    fi

    # Sondeo adaptativo: al arrancar o tras un cambio (pid/log nuevos) se
    # vigila cada 2 s; con la misma shell estable se baja a 10 s para reducir
    # forks en reposo (pgrep + sleep). La pérdida de contexto se detecta al
    # instante por el tail, no por este sondeo, así que no se empeora la
    # recuperación. Si el PID desaparece, la próxima pasada vuelve a 2 s:
    # el coste es hasta 10 s para notar la pérdida, no 10 s por cada ausencia.
    if [ -n "$pid" ] && [ "$pid" = "$prev_pid" ] \
        && [ -n "$log" ] && [ "$log" = "$current_log" ] \
        && [ "$seen_active" = "1" ]; then
        sleep 10
    else
        sleep 2
    fi
    prev_pid="$pid"
done
