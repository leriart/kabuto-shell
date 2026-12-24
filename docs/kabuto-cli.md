# `kabuto` — CLI unificado de Kabuto Shell

`integration/bin/kabuto-cli.py` es un CLI en Python 3.11+ (sólo biblioteca
estándar) para instalar, diagnosticar y manejar Kabuto Shell. Se puede ejecutar
directamente desde el repositorio:

```sh
python3 integration/bin/kabuto-cli.py --help
```

Tras `./install.sh` queda instalado como `$BIN_DIR/kabuto` (normalmente
`~/.local/bin/kabuto`) y se desinstala junto con el resto de binarios.

Respeta `XDG_CONFIG_HOME`, `XDG_CACHE_HOME` y `XDG_DATA_HOME`; la configuración
vive en `$XDG_CONFIG_HOME/caparazon` y la caché en
`$XDG_CACHE_HOME/caparazon`.

## Comandos principales

| Grupo | Comandos |
| --- | --- |
| Información | `help`, `version`, `path [shell\|config\|cache\|repo]`, `status [--json]`, `doctor [--json]`, `check-update` |
| Instalación | `install [args...]`, `uninstall [--yes\|-y]` / `goodbye`, `update`, `repair` |
| Servicio | `restart`, `reload`, `start`, `stop`, `quit`, `logs [--lines N] [--follow]` |
| Menús e IPC | `menu [toggle\|open\|close]`, `panel [categoría\|toggle\|close]`, `power [toggle\|open\|close]`, `ipc <args...>`, `wm <args...>` |
| Apariencia | `style ...`, `wallpaper ...` |

### Ejemplos

```sh
kabuto status --json
kabuto doctor
kabuto style palette oled --no-restart
kabuto style profile frutiger-aero --no-restart
kabuto wallpaper list --json
kabuto wallpaper set ~/Pictures/fondo.png --transition fade --no-restart
kabuto panel fondos
kabuto logs --lines 50
```

## Detección de rutas

- **Repositorio**: `KABUTO_REPO`, `CAPARAZON_REPO`, `update.conf` en la
  configuración (`repo`), o el directorio actual/sus padres si contienen
  `install.sh` y `shell.qml`.
- **Shell viva**: unit `caparazon-shell.service`, autostart antiguo, ruta XDG
  `$XDG_CONFIG_HOME/quickshell/caparazon`, `caparazon-shell-path` y
  `update.conf` (`shell`).
- **Scripts**: `<repo>/scripts/...` o `<shell>/scripts/...` (el script
  `wallpaper.py` se copia dentro de la shell instalada).

## Notas

- `update` lee `update.conf` (`repo`, `branch`, `shell`), rechaza cambios
  locales rastreados con código 2, hace `git pull --ff-only origin <rama>`,
  ejecuta el instalador y reinicia el servicio si systemd está disponible.
- `style` reinicia la shell si el servicio está activo, salvo que se pase
  `--no-restart`; `wallpaper.json` además se recarga en caliente.
- `KABUTO_NO_SYSTEMCTL=1` evita ejecutar `systemctl --user` (útil en pruebas o
  entornos sin systemd).
