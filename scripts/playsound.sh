#!/usr/bin/env bash
# Reproduce el sonido de un evento con el tema de sonido activo de KDE.
#
#   playsound.sh <evento> [volumen]
#
# `volumen` es un porcentaje de 0 a 100; sin él suena al 100 %. La shell
# pasa el volumen elegido para las notificaciones, así se puede bajar sin
# tocar el volumen general del sistema.
#
# Los eventos usan los nombres de la especificación XDG de temas de
# sonido (dialog-warning, audio-volume-change, message-new-instant...),
# que ocean, freedesktop y oxygen instalan bajo /usr/share/sounds. El tema
# propio `recore` (RECORD Signal Pack de ReCord/ReCore, CC0) instala
# además los nombres originales del pack (hover, select, open...).
#
# El tema se lee de kdeglobals ([Sounds] Theme) en cada reproducción: es
# la clave que Plasma escribe al aplicar un tema en Preferencias, así que
# un tema recién instalado y aplicado suena sin reiniciar nada. Sin
# clave, el estándar de KDE es ocean.
#
# La resolución sigue la cascada del estándar: primero el tema activo y
# después los de reserva (freedesktop, ocean, oxygen) y, al final, el pack
# `recore` de Kabuto por si el sistema no trae temas estándar. mpv es el
# reproductor preferido (acepta .oga/.ogg/.wav/.flac y volumen porcentual);
# si falta se cae a pw-play, paplay o ffplay, y si no hay ninguno se sale
# con código 127 (aviso por stderr sólo con KABUTO_PLAYSOUND_WARN=1). No usa
# sudo y lanza el reproductor desacoplado con setsid para no dejar zombis.
set -u

event="${1:-}"
[ -n "$event" ] || exit 0
# El evento lo elige la shell, pero se valida igual: nada de rutas ni
# metacaracteres.
if [[ ! "$event" =~ ^[A-Za-z0-9._-]+$ ]]; then
    exit 0
fi

# Volumen opcional en porcentaje. Un valor raro no rompe el sonido: se
# vuelve al 100 %.
volume="${2:-100}"
if [[ ! "$volume" =~ ^[0-9]+$ ]]; then
    volume=100
else
    volume=$((10#$volume))
    [ "$volume" -le 100 ] || volume=100
fi

is_truthy() {
    case "${1:-}" in
        1|[Tt][Rr][Uu][Ee]|[Yy][Ee][Ss]|[Oo][Nn]|si|SI|Si|sI|sí|Sí|sÍ|SÍ) return 0 ;;
    esac
    return 1
}

warn() {
    if is_truthy "${KABUTO_PLAYSOUND_WARN:-0}"; then
        printf 'playsound.sh: %s\n' "$*" >&2
    fi
}

play_detached() {
    if command -v setsid >/dev/null 2>&1; then
        # Desacoplado: el sonido sigue aunque la shell muera; el hijo queda
        # reparentado al salir este script (sin zombis).
        setsid "$@" >/dev/null 2>&1 </dev/null &
    else
        "$@" >/dev/null 2>&1 </dev/null &
    fi
}

player=""
for tool in mpv pw-play paplay ffplay; do
    if command -v "$tool" >/dev/null 2>&1; then
        player="$tool"
        break
    fi
done

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
theme="$(awk -F= '
    /^\[Sounds\]/ { in_sounds = 1; next }
    /^\[/ { in_sounds = 0 }
    in_sounds && $1 == "Theme" { gsub(/[[:space:]]/, "", $2); print $2; exit }
' "$config_home/kdeglobals" 2>/dev/null)"
theme="${theme:-ocean}"

data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
data_dirs="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"

search_dirs=("$data_home")
IFS=: read -ra extra_dirs <<< "$data_dirs"
search_dirs+=("${extra_dirs[@]}")

for name in "$theme" freedesktop ocean oxygen recore; do
    for dir in "${search_dirs[@]}"; do
        [ -n "$dir" ] || continue
        for base in "$dir/sounds/$name/stereo" "$dir/sounds/$name"; do
            for ext in oga ogg wav flac; do
                # Los temas XDG suelen agrupar por categoría
                # (notification/, action/, alert/...); Ocean los deja planos.
                for candidate in "$base/$event.$ext" "$base"/*/"$event.$ext"; do
                    if [ -f "$candidate" ]; then
                        case "$player" in
                            mpv)
                                play_detached mpv --no-video \
                                    --volume="$volume" --really-quiet "$candidate"
                                ;;
                            pw-play)
                                printf -v pw_volume '%d.%02d' \
                                    "$((volume / 100))" "$((volume % 100))"
                                play_detached pw-play --volume="$pw_volume" "$candidate"
                                ;;
                            paplay)
                                pa_volume=$(( (volume * 65536 + 50) / 100 ))
                                play_detached paplay --volume="$pa_volume" "$candidate"
                                ;;
                            ffplay)
                                play_detached ffplay -nodisp -autoexit \
                                    -loglevel quiet -volume "$volume" "$candidate"
                                ;;
                            *)
                                warn "no hay reproductor de audio disponible (mpv, pw-play, paplay ni ffplay) para $event"
                                exit 127
                                ;;
                        esac
                        exit 0
                    fi
                done
            done
        done
    done
done
