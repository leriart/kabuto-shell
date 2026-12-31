# Tema de sonido ReCore

Tema de sonido XDG/KDE (`recore`) para Kabuto Shell. Todos los WAV de
`stereo/` son copias byte a byte de los archivos de la raíz del **RECORD Signal
Pack** de [leriart/ReCord](https://github.com/leriart/ReCord/tree/main/sounds),
dedicado al dominio público bajo **CC0 1.0 Universal** (ver `LICENSE.txt`). El
pack está incluido en ReCore y es audio sintetizado original de leriart: no
contiene audio extraído de ningún juego ni de terceros (los sets opcionales de
Kenney/uisfx del repositorio original no se incluyen).

Los WAV originales del pack viven en `assets/sounds/recore/` con su
`LICENSE.txt` y `manifest.json`. Este tema añade, además de los nombres
originales (`hover.wav`, `select.wav`, `open.wav`, `close.wav`, `send.wav`,
`type.wav`, `back.wav`, `navigate.wav`, `toggle.wav`, `boot.wav`,
`receive.wav`, `reply.wav`, `mention.wav`, `mute.wav`, `unmute.wav`,
`deafen.wav`, `undeafen.wav`, `join.wav`, `leave.wav`, `disconnect.wav`,
`reconnect.wav`, `ring.wav`, `success.wav`, `error.wav`, `clip.wav`,
`camera-on.wav`, `camera-off.wav`, `stream-on.wav`, `stream-off.wav`,
`ptt-on.wav`, `ptt-off.wav`, `stage.wav`), copias con los nombres de evento
estándar de KDE/XDG (`ocean`):

| Evento estándar | Origen en el pack |
| --- | --- |
| `alarm-clock-elapsed` | `ring.wav` |
| `audio-volume-change` | `toggle.wav` |
| `battery-caution` | `mention.wav` |
| `battery-full` | `success.wav` |
| `battery-low` | `error.wav` |
| `bell` | `receive.wav` |
| `bell-window-system` | `mention.wav` |
| `button-pressed` | `select.wav` |
| `button-pressed-modifier` | `toggle.wav` |
| `complete-media-burn` | `clip.wav` |
| `complete-media-error` | `error.wav` |
| `completion-fail` | `error.wav` |
| `completion-partial` | `mention.wav` |
| `completion-rotation` | `clip.wav` |
| `completion-success` | `success.wav` |
| `desktop-login` | `boot.wav` |
| `desktop-logout` | `disconnect.wav` |
| `device-added` | `join.wav` |
| `device-removed` | `leave.wav` |
| `dialog-error` | `error.wav` |
| `dialog-error-critical` | `error.wav` |
| `dialog-error-serious` | `error.wav` |
| `dialog-information` | `receive.wav` |
| `dialog-question` | `mention.wav` |
| `dialog-warning` | `error.wav` |
| `dialog-warning-auth` | `mention.wav` |
| `game-over-loser` | `leave.wav` |
| `game-over-winner` | `success.wav` |
| `media-insert-request` | `clip.wav` |
| `message-attention` | `mention.wav` |
| `message-contact-in` | `receive.wav` |
| `message-contact-out` | `send.wav` |
| `message-highlight` | `mention.wav` |
| `message-new-email` | `receive.wav` |
| `message-new-instant` | `receive.wav` |
| `message-sent-instant` | `send.wav` |
| `outcome-failure` | `error.wav` |
| `outcome-success` | `success.wav` |
| `phone-incoming-call` | `ring.wav` |
| `power-plug` | `reconnect.wav` |
| `power-unplug` | `disconnect.wav` |
| `service-login` | `join.wav` |
| `service-logout` | `leave.wav` |
| `theme-demo` | `boot.wav` |
| `trash-empty` | `close.wav` |
| `camera-shutter` | `camera-on.wav` |
| `network-connectivity-established` | `reconnect.wav` |
| `network-connectivity-lost` | `disconnect.wav` |
| `screen-capture` | `clip.wav` |
| `suspend-error` | `error.wav` |
| `suspend-start` | `stream-off.wav` |
| `suspend-stop` | `stream-on.wav` |
| `system-ready` | `boot.wav` |
| `window-attention` | `mention.wav` |
| `window-close` | `close.wav` |
| `window-new` | `open.wav` |
| `window-question` | `mention.wav` |
| `window-slide-in` | `open.wav` |
| `window-slide-out` | `close.wav` |

Los eventos que ya usa la shell (`audio-volume-change`, `dialog-error`,
`dialog-warning`, `dialog-information`, `completion-success`,
`message-new-instant`) están presentes. `index.theme` declara
`Directories=stereo` e `Inherits=ocean,freedesktop` como respaldo.

## Instalación

Copia `integration/sounds/recore/` en `$XDG_DATA_HOME/sounds/recore/` y
selecciona el tema `ReCore` en la configuración de sonido de Plasma o con
`plasma-apply-desktoptheme`/`kwriteconfig6`.

## Licencia

CC0 1.0 Universal. Ver `LICENSE.txt`; procedencia: RECORD Signal Pack,
leriart/ReCord, audio sintetizado original.
