#!/bin/sh
# Wrapper fino de bench-kani.py: reenvía todos los argumentos.
# Uso: scripts/bench-kani.sh --service kabuto-shell.service --seconds 8
set -eu
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec python3 "$script_dir/bench-kani.py" "$@"
