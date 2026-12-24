#!/usr/bin/env bash
# Arranca el puente de escritorios (demonio Go + script KWin) si falta.
# Idempotente: se puede correr en cada login sin duplicar nada.
# Kabuto Shell sólo usa KDE Plasma 6 (KWin).
DAEMON="$HOME/.local/bin/ezku-desktops-daemon"
[ -x "$DAEMON" ] || DAEMON="$(command -v ezku-desktops-daemon 2>/dev/null || true)"
SCRIPT="$HOME/.local/share/kwin/scripts/ezkudesktops/contents/code/main.js"

if [ -n "$DAEMON" ] && [ -x "$DAEMON" ]; then
    pgrep -f "ezku-desktops-daemon" >/dev/null || {
        nohup "$DAEMON" >/tmp/ezku-desktops.log 2>&1 &
        disown
    }
fi

COMPOSITOR="$(caparazon-wm detect 2>/dev/null || echo kwin)"
if [ "$COMPOSITOR" != "kwin" ]; then
    exit 0
fi

for _ in $(seq 1 30); do
    qdbus6 --session org.ezku.Desktops /Desktops org.ezku.Desktops.GetState >/dev/null 2>&1 && break
    sleep 1
done

if ! qdbus6 --session org.kde.KWin /Scripting org.kde.kwin.Scripting.isScriptLoaded ezkudesktops 2>/dev/null | grep -qi true; then
    qdbus6 --session org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript "$SCRIPT" ezkudesktops >/dev/null 2>&1
    qdbus6 --session org.kde.KWin /Scripting org.kde.kwin.Scripting.start >/dev/null 2>&1
fi
