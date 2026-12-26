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

# La ruta de la shell la dice la unit que la arranca. Al arrancar como
# servicio systemd el PATH incluye ~/.local/bin; si se lanza desde un
# autostart antiguo con PATH mínimo, busca también junto a este script.
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HELPER="$(command -v kabuto-shell-path 2>/dev/null || true)"
if [ ! -x "$HELPER" ]; then
    for candidate in \
        "$SELF/kabuto-shell-path" \
        "$SELF/kabuto-shell-path.sh" \
        "${HOME:-}/.local/bin/kabuto-shell-path" \
        "${HOME:-}/.local/bin/kabuto-shell-path.sh"; do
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
                    systemctl --user restart "$SERVICE" || true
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

while true; do
    pid="$(pgrep -f "quickshell -p $SHELL_PATH" 2>/dev/null | head -n 1 || true)"
    service_state=""

    # Arranque fallido, unidad que no llegó a iniciarse o sesión que no la
    # levantó: sin shell no hay ni barra ni menús, así que si lleva ~6 s
    # ausente se relanza. Si la unidad estuvo activa y quedó inactiva sin
    # fallo, fue `systemctl --user stop` y se respeta.
    if [ -n "$pid" ]; then
        # El proceso vivo ya confirma que la unidad está activa: no hace
        # falta preguntar a systemd cada 2 s.
        seen_active=1
        missing_polls=0
    else
        service_state="$(systemctl --user show --property=ActiveState --value \
            "$SERVICE" 2>/dev/null | head -n 1 || true)"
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
                if systemctl --user cat "$SERVICE" >/dev/null 2>&1; then
                    if [ "$service_state" = "failed" ]; then
                        systemctl --user reset-failed "$SERVICE" >/dev/null 2>&1 || true
                    fi
                    # La shell la trae el servicio: se reinicia, no se duplica.
                    systemctl --user restart "$SERVICE" 2>/dev/null || true
                else
                    setsid sh "$SHELL_PATH/scripts/kabuto-shell" >/dev/null 2>&1 &
                fi
            fi
        fi
    fi

    log=""
    if [ -n "$pid" ] && [ -e "$RUNTIME_DIR/quickshell/by-pid/$pid/log.log" ]; then
        log="$RUNTIME_DIR/quickshell/by-pid/$pid/log.log"
    fi

    if [ -n "$log" ] && [ "$log" != "$current_log" ]; then
        stop_tail
        current_log="$log"
        start_tail "$log"
    fi

    sleep 2
done
