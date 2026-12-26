#!/usr/bin/env bash
# Lista los discos reales montados con su espacio ocupado y libre en JSON.
#
# Filtra sistemas de archivos virtuales, dispositivos loop/zram y subvolúmenes
# Btrfs duplicados del mismo dispositivo físico (conserva el punto de montaje
# más corto). No necesita Python: usa df y lsblk del sistema.
set -u

declare -A labels=()
if command -v lsblk >/dev/null 2>&1; then
    while IFS= read -r line; do
        [[ "$line" =~ PATH=\"([^\"]*)\" ]] || continue
        path="${BASH_REMATCH[1]}"
        [[ "$line" =~ LABEL=\"([^\"]*)\" ]] || continue
        label="${BASH_REMATCH[1]}"
        if [[ -n "$path" && -n "$label" ]]; then
            labels["$path"]="$label"
        fi
    done < <(lsblk -P -o PATH,LABEL 2>/dev/null || true)
fi

json_escape() {
    local value="$1"
    value="${value//\\/\\\\}"
    value="${value//\"/\\\"}"
    value="${value//$'\n'/\\n}"
    value="${value//$'\r'/\\r}"
    value="${value//$'\t'/\\t}"
    value="${value//$'\b'/\\b}"
    value="${value//$'\f'/\\f}"
    printf '%s' "$value"
}

declare -A disk_label=()
declare -A disk_mount=()
declare -A disk_fstype=()
declare -A disk_size=()
declare -A disk_used=()
declare -A disk_avail=()
declare -A disk_percent=()
sources=()

if command -v df >/dev/null 2>&1; then
    first=1
    while IFS= read -r line; do
        if (( first )); then
            first=0
            continue
        fi
        read -r source fstype size_s used_s avail_s pcent_s target <<< "$line" || true
        [[ "$source" == /dev/* ]] || continue
        [[ "$source" == /dev/loop* || "$source" == /dev/zram* ]] && continue
        case "$fstype" in
            tmpfs|devtmpfs|squashfs|overlay|efivarfs|tracefs|proc|sysfs|\
            devpts|cgroup|cgroup2|debugfs|securityfs|fusectl|configfs|pstore|\
            mqueue|hugetlbfs|ramfs|autofs|fuse.portal|fuse.gvfsd-fuse)
                continue
                ;;
        esac
        # ESP/arranque y montajes de host de contenedores/Flatpak: no son
        # discos de usuario y ensuciaban la lista con particiones del sistema.
        case "$target" in
            /boot|/boot/*|/efi|/esp|/run/host|/run/host/*) continue ;;
        esac
        [[ "$size_s" =~ ^[0-9]+$ ]] || continue
        [[ "$used_s" =~ ^[0-9]+$ ]] || continue
        [[ "$avail_s" =~ ^[0-9]+$ ]] || continue
        size=$size_s
        used=$used_s
        avail=$avail_s
        (( size > 0 )) || continue

        pcent_clean="${pcent_s%\%}"
        if [[ "$pcent_clean" =~ ^[0-9]+$ ]]; then
            percent=$pcent_clean
        else
            percent=$(( (used * 100 + size / 2) / size ))
        fi
        (( percent < 0 )) && percent=0
        (( percent > 100 )) && percent=100

        # Múltiples subvolúmenes Btrfs comparten el mismo /dev/sdXN: nos
        # quedamos con el punto de montaje más corto (p. ej. "/" antes que "/home").
        if [[ -n "${disk_mount[$source]:-}" && ${#disk_mount[$source]} -le ${#target} ]]; then
            continue
        fi
        if [[ -z "${disk_mount[$source]:-}" ]]; then
            sources+=("$source")
        fi

        if [[ "$target" == "/" ]]; then
            if [[ -n "${labels[$source]:-}" ]]; then
                label="${labels[$source]} (/)"
            else
                label="Sistema (/)"
            fi
        else
            label="${labels[$source]:-}"
            if [[ -z "$label" ]]; then
                label="${target##*/}"
                [[ -n "$label" ]] || label="$target"
            fi
        fi

        disk_label["$source"]="$label"
        disk_mount["$source"]="$target"
        disk_fstype["$source"]="$fstype"
        disk_size["$source"]="$size"
        disk_used["$source"]="$used"
        disk_avail["$source"]="$avail"
        disk_percent["$source"]="$percent"
    # -l: sólo sistemas locales; evita que un montaje de red bloquee el muestreo.
    done < <(df -B1 -l --output=source,fstype,size,used,avail,pcent,target 2>/dev/null || true)
fi

total_size=0
total_used=0
total_avail=0
for source in "${sources[@]}"; do
    total_size=$(( total_size + disk_size["$source"] ))
    total_used=$(( total_used + disk_used["$source"] ))
    total_avail=$(( total_avail + disk_avail["$source"] ))
done
denom=$(( total_used + total_avail ))
if (( denom > 0 )); then
    overall=$(( (total_used * 100 + denom / 2) / denom ))
else
    overall=0
fi
(( overall < 0 )) && overall=0
(( overall > 100 )) && overall=100

sorted_sources=""
if (( ${#sources[@]} > 0 )); then
    sorted_sources="$(
        for source in "${sources[@]}"; do
            if [[ "${disk_mount[$source]}" == "/" ]]; then
                order=0
            else
                order=1
            fi
            label_lc="${disk_label[$source],,}"
            printf '%d\t%s\t%s\n' "$order" "$label_lc" "$source"
        done | LC_ALL=C sort -t $'\t' -k1,1n -k2,2 -k3,3
    )"
fi

printf '{"overallPercent":%d,"totalSize":%d,"totalUsed":%d,"totalAvail":%d,"disks":[' \
    "$overall" "$total_size" "$total_used" "$total_avail"
first=1
while IFS=$'\t' read -r order label_lc source; do
    [[ -n "${source:-}" ]] || continue
    if (( !first )); then
        printf ','
    fi
    first=0
    printf '{"device":"%s","label":"%s","mount":"%s","fstype":"%s","size":%d,"used":%d,"avail":%d,"percent":%d}' \
        "$(json_escape "$source")" \
        "$(json_escape "${disk_label[$source]}")" \
        "$(json_escape "${disk_mount[$source]}")" \
        "$(json_escape "${disk_fstype[$source]}")" \
        "${disk_size[$source]}" "${disk_used[$source]}" \
        "${disk_avail[$source]}" "${disk_percent[$source]}"
done <<< "$sorted_sources"
printf ']}\n'
