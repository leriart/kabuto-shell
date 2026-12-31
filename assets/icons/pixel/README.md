# Iconos pixel 16×16

Esta carpeta reúne dos conjuntos con el mismo formato pixel 16×16
(`viewBox="0 0 16 16"`, `shape-rendering="crispEdges"` y grupos
`<g fill="#fff">` con rectángulos de 1×1 que `LineIcon` tiñe con el token del
tema):

## ReCord (Apache-2.0)

Subconjunto de los iconos pixel 16×16 originales de
[leriart/ReCord](https://github.com/leriart/ReCord/tree/main/assets/icons),
distribuidos bajo **Apache License 2.0** (ver
`LICENSE-ReCord-Apache-2.0.txt`). Se conservan intactos los archivos
originales de ReCord con sus nombres de archivo originales:

`apps`, `arrow-down`, `arrow-left`, `arrow-right`, `attach`, `bell`,
`bell-off`, `book`, `bookmark`, `brush`, `calendar`, `camera`, `camera-off`,
`check`, `chevron-down`, `chevron-left`, `chevron-right`, `chevron-up`,
`clock`, `close`, `cloud`, `code`, `copy`, `download`, `edit`, `emoji`,
`external`, `eye`, `eye-off`, `file`, `flag`, `folder`, `friends`, `gamepad`,
`globe`, `headphones`, `headphones-off`, `heart`, `help`, `home`, `image`,
`info`, `link`, `lock`, `logout`, `members`, `mic`, `mic-off`, `minus`,
`more`, `more-vertical`, `music`, `pause`, `pin`, `play`, `plus`, `save`,
`screen`, `screen-off`, `screen-share`, `search`, `server`, `settings`,
`shield`, `star`, `stop`, `sync`, `tag`, `trash`, `upload`, `user`,
`user-plus`, `volume`, `volume-mute`, `warning`, `waveform`, `waveform-off`
y `wrench`.

Algunos de esos nombres canónicos se redibujaron para que se lean mejor a
15–16 px: el archivo original de ReCord sigue en esta carpeta con su licencia
Apache-2.0, mientras que `PixelIcons.js` mapea el nombre del cromo a una
versión original de Kabuto con prefijo `kabuto-` (GPL-3.0).

## Originales de Kabuto (GPL-3.0)

Iconos pixel 16×16 originales de Kabuto Shell, dibujados para este repositorio
y distribuidos bajo **GPL-3.0** (ver `LICENSE` en la raíz). No proceden de
ReCord, Nerd Font, Lucide, Solar ni de ningún otro set de terceros. Incluyen
los huecos del cromo que antes caían al catálogo lineal, los redibujados del
lote base y las versiones `kabuto-*` que sustituyen arte ReCord poco legible:

`active-window`, `airplane`, `arrow-up`, `balanced`, `battery`,
`battery-charging`, `battery-empty`, `battery-full`, `battery-good`,
`battery-low`, `bluetooth`, `bluetooth-off`, `brightness`, `cassette`,
`clipboard`, `cpu`, `disk`, `handheld`, `kabuto-apps`, `kabuto-arrow-down`,
`kabuto-arrow-left`, `kabuto-arrow-right`, `kabuto-attach`, `kabuto-bell`,
`kabuto-bell-off`, `kabuto-camera`, `kabuto-camera-off`, `kabuto-clock`,
`kabuto-edit`, `kabuto-emoji`, `kabuto-eye`, `kabuto-eye-off`,
`kabuto-headphones`, `kabuto-headphones-off`, `kabuto-mic`,
`kabuto-mic-off`, `kabuto-screen`, `kabuto-screen-off`,
`kabuto-screen-share`, `kabuto-search`, `kabuto-settings`, `kabuto-volume`,
`kabuto-volume-mute`, `kabuto-warning`, `kabuto-waveform`,
`kabuto-waveform-off`, `keyboard`, `layout`, `list`, `maximize`, `memory`,
`minimize`, `nightlight`, `performance`, `power`, `reboot`, `record`,
`restore`, `saver`, `scale`, `shutdown`, `suspend`, `temperature`, `tray`,
`vinyl`, `weather-cloud`, `weather-fog`, `weather-partly`, `weather-rain`,
`weather-snow`, `weather-storm`, `weather-sun`, `wifi`, `wifi-off`, `window`,
`wired` y `workspaces`.

## Uso

Los iconos se usan cuando el estilo de iconos activo es `pixel` (perfiles
ReCore y ReCore Paper y el ajuste global de iconos). Si un nombre de Kabuto no
tiene equivalente en este conjunto, `PixelIcons.js` devuelve vacío y
`LineIcon` cae automáticamente al catálogo lineal-kanji de
`assets/icons/line/`.

No se incluyen logotipos ni marcas de terceros, ni iconos Solar/Lucide del
tema ReCore: todos los archivos de esta carpeta son originales de ReCord o de
Kabuto. La auditoría de símbolos de chat/terceros se mantiene fuera del cromo
de Kabuto.
