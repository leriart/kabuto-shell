#!/bin/bash
# Ejecuta un comando IPC de la shell (menu, menu2, power, overlays).
#
# Acepta las acciones en español (abrir/cerrar/alternar) y en inglés
# (open/close/toggle); a Quickshell siempre le llega el nombre canónico en
# inglés, que es el de los IpcHandler de shell.qml.
#
# La ruta de la shell viva no es fija: install.sh la deja en
# ~/.config/quickshell/kabuto, pero un clon anterior puede seguir
# arrancándose desde su propio directorio. La busca kabuto-shell-path.sh,
# que mira primero la unit systemd que la arranca y, si no hay, el arranque
# automático antiguo.
set -euo pipefail

usage() {
    cat >&2 <<'EOF'
uso: kabuto-shell-ipc <menu|menu2|power|overlays> <abrir|cerrar|alternar|open|close|toggle> [categoria]
EOF
}

if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
    usage
    exit 2
fi

target="${1,,}"
raw_action="${2,,}"
case "$target" in
    menu|menu2|power|overlays) ;;
    *)
        echo "kabuto-shell-ipc: objetivo inválido: $1" >&2
        usage
        exit 2
        ;;
esac
case "$raw_action" in
    abrir|open) action="open" ;;
    cerrar|close) action="close" ;;
    alternar|toggle) action="toggle" ;;
    *)
        echo "kabuto-shell-ipc: acción inválida: $2" >&2
        usage
        exit 2
        ;;
esac
case "$target" in
    overlays)
        if [ "$action" != "close" ] || [ "$#" -ne 2 ]; then
            echo "kabuto-shell-ipc: overlays sólo admite close" >&2
            usage
            exit 2
        fi
        ;;
    menu2)
        if [ "$#" -eq 3 ] && [ "$action" != "open" ]; then
            echo "kabuto-shell-ipc: sólo menu2 open admite categoría" >&2
            usage
            exit 2
        fi
        ;;
    menu|power)
        if [ "$#" -ne 2 ]; then
            echo "kabuto-shell-ipc: $target no admite argumentos extra" >&2
            usage
            exit 2
        fi
        ;;
esac

SELF="$(command -v -- "$0" 2>/dev/null || printf '%s' "$0")"
SELF_DIR="$(cd "$(dirname "$SELF")" && pwd)"
BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"

HELPER=""
for candidate in \
    "$SELF_DIR/kabuto-shell-path.sh" \
    "$SELF_DIR/kabuto-shell-path" \
    "$BIN_DIR/kabuto-shell-path.sh" \
    "$BIN_DIR/kabuto-shell-path"; do
    if [ -x "$candidate" ]; then
        HELPER="$candidate"
        break
    fi
done
if [ -z "$HELPER" ]; then
    HELPER="$(command -v kabuto-shell-path 2>/dev/null || true)"
fi
if [ -z "$HELPER" ] || [ ! -x "$HELPER" ]; then
    echo "kabuto-shell-ipc: no encuentro kabuto-shell-path.sh" >&2
    exit 1
fi

target_dir="$("$HELPER" || true)"
if [ -z "$target_dir" ]; then
    echo "kabuto-shell-ipc: no encuentro la shell de Kabuto" >&2
    echo "  revisado: ${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/kabuto-shell.service" >&2
    echo "  revisado: ${XDG_CONFIG_HOME:-$HOME/.config}/autostart/kabuto.desktop" >&2
    exit 1
fi

ipc_args=("$target" "$action")
if [ "$#" -eq 3 ]; then
    ipc_args+=("$3")
elif [ "$target" = "menu2" ] && [ "$action" = "open" ]; then
    # Kani valida la aridad de las llamadas IPC: menu2.open declara un
    # argumento (la categoría, opcional), así que se envía "" cuando no se
    # pasa. Quickshell C++ lo recibe como cadena vacía y sigue igual.
    ipc_args+=("")
fi

# KGlobalAccel lanza los atajos de comando mediante una unidad transitoria de
# systemd --user, cuyo PATH puede no incluir ~/.local/bin (SteamOS/Bazzite).
# Resolver el binario aquí evita que Meta falle con "quickshell: not found"
# aunque el wrapper sí se encuentre por su ruta absoluta en Exec=.
# Runtime (mismo criterio que el lanzador): Kani es el motor por defecto de
# Kabuto y vive solo en su prefijo propio (<prefix>/opt/kabuto-kani/bin/qs),
# nunca como `qs`/`kani` del PATH. El IPC debe hablar con la MISMA instancia
# que arranca la shell: si la lanzada es kani, este binario tambien; si es
# quickshell (KABUTO_RUNTIME=quickshell), tambien. Sin prefijo kani, fallback
# honesto a quickshell para no romper los atajos.
QUICKSHELL_BIN=""
# Mismo prefijo que el lanzador y packaging/user-bootstrap.sh:
# XDG_BIN_HOME manda si existe (p. ej. ~/bin -> ~); si no, ~/.local.
KANI_PREFIX="$(dirname "${BIN_DIR%/}")"
case "${KABUTO_RUNTIME:-kani}" in
    quickshell)
        if [ -n "${KABUTO_RUNTIME_BIN:-}" ]; then
            QUICKSHELL_BIN="$KABUTO_RUNTIME_BIN"
        fi
        ;;
    kani|qs-rs|qsrs)
        if [ -n "${KABUTO_RUNTIME_BIN:-}" ]; then
            QUICKSHELL_BIN="$KABUTO_RUNTIME_BIN"
        elif [ -x "$KANI_PREFIX/opt/kabuto-kani/bin/qs" ]; then
            QUICKSHELL_BIN="$KANI_PREFIX/opt/kabuto-kani/bin/qs"
        fi
        ;;
    *)
        if [ -x "$KANI_PREFIX/opt/kabuto-kani/bin/qs" ]; then
            QUICKSHELL_BIN="$KANI_PREFIX/opt/kabuto-kani/bin/qs"
        fi
        ;;
esac
if [ -z "$QUICKSHELL_BIN" ]; then
    QUICKSHELL_BIN="$(command -v quickshell 2>/dev/null || true)"
fi
if [ -z "$QUICKSHELL_BIN" ]; then
    for candidate in \
        "$HOME/.local/bin/quickshell" \
        "$BIN_DIR/quickshell" \
        /usr/local/bin/quickshell \
        /usr/bin/quickshell; do
        if [ -x "$candidate" ]; then
            QUICKSHELL_BIN="$candidate"
            break
        fi
    done
fi
if [ -z "$QUICKSHELL_BIN" ]; then
    echo "kabuto-shell-ipc: no encuentro el binario quickshell" >&2
    exit 1
fi
exec "$QUICKSHELL_BIN" -p "$target_dir" ipc call "${ipc_args[@]}"
