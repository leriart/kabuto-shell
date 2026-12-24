# Tema global de KDE Plasma 6 para Kabuto Shell

Kabuto Shell puede convivir con una sesión Plasma 6 con el mismo lenguaje
visual que la shell: **Material 3 opaco**, superficies sólidas, jerarquía por
tonos, acento lavanda `#d0bcff`, esquinas redondeadas y **sin blur** ni
transparencia en paneles, menús, diálogos ni tooltips. El paquete se instala
en el XDG del usuario (nunca con `sudo` ni tocando `/usr`, `/etc` u `/opt`) y
aparece en **Configuración del Sistema → Tema global** como **Kabuto**, con
variantes **Kabuto Claro** y **Kabuto Perla**.

Los dibujos de Plasma y Aurorae no se improvisan a mano: se materializan a
partir de los recursos completos de **Colloid KDE** (Vinceliuice,
GPL-3.0), que se conservan sin modificar en `integration/kde/upstream/colloid/`
con su licencia y trazabilidad en `SOURCE.md`. El sincronizador aplica sobre
esa base la paleta Material 3 activa de Kabuto, la variante sólida de Colloid,
los metadatos de Plasma 6 y los nombres de Kabuto. Ver
[`integration/kde/upstream/colloid/SOURCE.md`](../integration/kde/upstream/colloid/SOURCE.md).

## Filosofía

| Rasgo de Kabuto / Caparazón | Traducción a Plasma 6 |
| --- | --- |
| Material 3 opaco y tonal | `Kabuto.colors` con grupos `[Colors:*]` opacos (`R,G,B`, sin alfa) y `ColorEffects` estándar de KDE. |
| Acento lavanda `#d0bcff` | `Selection.BackgroundNormal`, `DecorationFocus`/`DecorationHover`, `ForegroundActive`/`ForegroundLink` y los SVG vía `ColorScheme-Highlight`. |
| Superficies Kabuto `#141218` / `#211f26` / `#2b2930` / `#e6e0e9` | `View` = `#141218`, `Window`/paneles = `#211f26`, `Button`/tooltip = `#2b2930`, texto = `#e6e0e9`. |
| Base Colloid completa y bien dibujada | Widgets, diálogos, iconos monócromos de applets, botones y marcos redondeados de Colloid, con su variante `solid/` aplicada como principal. |
| Sin blur ni transparencia adaptativa | `[AdaptiveTransparency] enabled=false`, `[ContrastEffect] enabled=false`, `Shadow=false`, `UseTextShadow=false` y `X-KDE-PluginInfo-blur=false`. |
| Colores que siguen al esquema activo | Los SVG usan las clases `ColorScheme-*` de KSvg; además el sincronizador reescribe los valores de respaldo de `<style id="current-color-scheme">` y los acentos fijos heredados con la paleta activa. |
| Iconos lineales Kabuto en el cromo de la shell | La shell conserva sus `LineIcon`; en KDE los iconos de applets de Colloid y los botones Aurorae aportan el juego completo de SVG. |
| Kanji 兜 / sello de marca | `contents/splash/images/kabuto.svg` reutiliza `assets/kabuto-logo.svg` (GPL-3.0, original del repo). |
| Paleta activa de la shell | `scripts/kde-theme-sync.py --sync` regenera `Kabuto.colors`, `desktoptheme/kabuto/` y la decoración `Kabuto` desde `~/.cache/caparazon/colors*.json`. |

La tipografía de la shell (`Noto Sans Display`, `Noto Serif`, `Noto Sans CJK
JP`) no se impone a toda la sesión desde el tema global para no pisar la
configuración de fuentes del usuario; el splash usa `Noto Sans Display` con
respaldo del sistema.

## Estructura

Material fuente bajo `integration/kde/`:

```
integration/kde/
├── README.md
├── color-schemes/
│   ├── Kabuto.colors          # oscuro Material 3 (lavanda #d0bcff)
│   ├── KabutoLight.colors     # claro Material 3
│   └── KabutoPerla.colors     # Perla cálido (papel/tinta)
├── upstream/colloid/          # recursos originales de Colloid KDE (GPL-3.0)
│   ├── LICENSE / AUTHORS / SOURCE.md
│   ├── plasma/desktoptheme/
│   │   ├── Colloid-dark/      # tema Plasma completo (base oscura)
│   │   ├── Colloid-light/     # capa clara que se superpone a la base
│   │   └── icons/             # iconos monócromos de applets
│   └── aurorae/
│       ├── Colloid-dark-round/  # decoración redondeada oscura
│       ├── Colloid-light-round/ # decoración redondeada clara
│       └── common/              # botones de ventana (close, maximize, …)
├── look-and-feel/
│   ├── org.kabuto.shell.desktop/       # Kabuto (oscuro, tema kabuto)
│   ├── org.kabuto.shell.light.desktop/ # Kabuto Claro (tema kabuto-light)
│   └── org.kabuto.shell.perla.desktop/ # Kabuto Perla (tema kabuto-perla)
│       ├── metadata.json     # Plasma/LookAndFeel, X-Plasma-APIVersion=2
│       └── contents/
│           ├── defaults      # kdeglobals, plasmarc, kwinrc, kcminputrc, ksplashrc
│           ├── previews/preview.png
│           └── splash/Splash.qml + images/kabuto.svg
└── plasma/
    └── wallpapers/
        └── org.kabuto.shell.wallpaper/   # Plugin QML de fondo de Plasma 6
            ├── metadata.json             # KPackageStructure: Plasma/Wallpaper
            └── contents/
                ├── config/main.xml       # Path, Transition, DurationMs, KenBurns, FillMode
                └── ui/
                    ├── main.qml          # WallpaperItem + dos capas + transiciones
                    ├── MediaLayer.qml    # Imagen, GIF y vídeo silenciado en bucle
                    └── WallpaperCore.js  # Tipos, URL y plan de transición (node)
```

Los temas de Plasma y Aurorae **no se guardan generados en el repositorio**:
se construyen en la instalación a partir de `upstream/colloid/` y la paleta.
En `$XDG_DATA_HOME` (por defecto `~/.local/share`) quedan:

- `plasma/look-and-feel/org.kabuto.shell*.desktop/`
- `plasma/desktoptheme/kabuto/`, `kabuto-light/` y `kabuto-perla/`
- `aurorae/themes/Kabuto/`, `KabutoLight/` y `KabutoPerla/`
- `color-schemes/Kabuto*.colors`
- `plasma/wallpapers/org.kabuto.shell.wallpaper/` (plugin QML de fondo)

Cada tema Plasma instalado incluye el juego completo de Colloid (más de 100
SVG/SVGZ: `widgets/`, `dialogs/`, `icons/`, `weather/`…), con la capa
`solid/widgets` y `solid/dialogs` aplicada como principal y sin carpetas
`solid/` ni `translucent/`.

No se incluye `contents/layouts/org.kde.plasma.desktop-layout.js` a propósito:
aplicar el tema global no debe reiniciar ni sobrescribir la disposición de
paneles y escritorios del usuario.

### Cómo se materializa cada tema

1. Se copia `Colloid-dark`; para las variantes claras (Kabuto Claro, Kabuto
   Perla o una paleta activa clara) se superpone `Colloid-light`, igual que
   hace el instalador de Colloid.
2. Se copia `icons/` de Colloid dentro del tema y se aplican `solid/widgets/`
   y `solid/dialogs/` sobre `widgets/` y `dialogs/`.
3. Se recoloran todos los `.svg`/`.svgz`: los bloques
   `<style id="current-color-scheme">` con los roles Material 3 de Kabuto
   (`Text`, `Background`, `Highlight`, `View*`, `Button*`,
   `HeaderBackground`, `Frame`, `Neutral/Positive/NegativeText`) y los
   acentos fijos heredados que Colloid usaba para el azul de Breeze.
4. Se escriben `metadata.json` y `metadata.desktop` de KPackage Plasma 6
   (`KPackageStructure: Plasma/Theme`, `Id` = `kabuto`/`kabuto-light`/
   `kabuto-perla`, licencia `GPL-3.0-or-later` con autoría de Kabuto Shell y
   Colloid), `plasmarc` con transparencia adaptativa y contraste desactivados
   y `colors` con el esquema de la variante.
5. Para Aurorae se copia `Colloid-{dark,light}-round/`, se añaden los SVG de
   `common/` y se recoloran; se escribe `<Id>rc` con los colores de texto y
   pestaña de la paleta (conservando el layout redondeado de Colloid) y los
   metadatos `KWin/Aurorae` con `blur=false`.

Los SVG generados conservan las clases `ColorScheme-*` para que KSvg siga
aplicando el esquema de color activo en tiempo de ejecución; los valores de
respaldo se actualizan igualmente para que el resultado sea correcto incluso
si una versión de KSvg no sustituyera alguna clase.

### Formato real de Plasma 6 usado

Los formatos se contrastaron con Plasma 6.7.3 del host (solo lectura):

- **Tema global:** `metadata.json` con `KPackageStructure: Plasma/LookAndFeel`,
  `KPlugin.Id`, `Keywords` y `X-Plasma-APIVersion: "2"`; `contents/defaults`
  usa KConfig con grupos `[archivo][sección]`:
  `[kdeglobals][General] ColorScheme=Kabuto`, `[plasmarc][Theme] name=kabuto`,
  `[kdeglobals][Icons] Theme=Papirus-Dark`, `[kcminputrc][Mouse] cursorTheme=…`,
  `[kdeglobals][Sounds] Theme=ocean`,
  `[kwinrc][org.kde.kdecoration2] library=org.kde.kwin.aurorae` +
  `theme=__aurorae__svg__Kabuto`, y `[ksplashrc][KSplash] Theme=…`.
  Kabuto Claro usa `kabuto-light` / `__aurorae__svg__KabutoLight` y Kabuto
  Perla `kabuto-perla` / `__aurorae__svg__KabutoPerla`.
- **Tema Plasma:** `metadata.json` + `metadata.desktop` con
  `X-KDE-PluginInfo-Name=<id>`. Los SVG de Colloid usan 9-slice con IDs
  `topleft`, `top`, `topright`, `left`, `center`, `right`, `bottomleft`,
  `bottom`, `bottomright`, `hint-*-margin`, `hint-*-inset` y
  `mask-*`/`shadow-*`; el panel tiene `thick-center` y `hint-tile-center`.
  KSvg recolorea las clases `ColorScheme-*` con el esquema activo.
- **Menús/popups:** los menús contextuales y diálogos usan
  `dialogs/background.svgz`; los fondos de applets, `widgets/background.svgz`.
- **Aurorae:** `metadata.json` (`KWin/Aurorae`) + `metadata.desktop`
  (obligatorio para el cargador) + `decoration.svg` con prefijos
  `decoration-*` / `decoration-inactive-*`, máscara `mask-*`, sombras
  `shadow_*` y botones `close.svg`, `maximize.svg`, `minimize.svg`,
  `restore.svg`, `keepabove.svg`, `keepbelow.svg`, `alldesktops.svg` con
  estados `active-center`, `hover-center`, `pressed-center`,
  `inactive-center` y `deactivated-center`. El plugin lee `<Nombre>rc`
  (`Kabutorc`, `KabutoLightrc`, `KabutoPerlarc`).
- **Foco/accento:** `Selection.BackgroundNormal` = primario y texto
  `onPrimary`; `Window/View/Button/... DecorationFocus` = primario. Todos los
  colores son opacos (`R,G,B` sin cuarto componente).

## Sincronizador `scripts/kde-theme-sync.py`

Script Python estándar (sin dependencias externas), sin `sudo` ni
`systemctl`. Opciones:

```sh
# Instalar los tres temas globales, temas Plasma, Aurorae y esquemas, y
# sincronizar Kabuto con la paleta activa.
python3 scripts/kde-theme-sync.py --install --sync

# Regenerar Kabuto.colors, desktoptheme/kabuto/ y la decoración Kabuto tras
# cambiar de paleta/fondo en la shell.
python3 scripts/kde-theme-sync.py --sync

# Ver la configuración efectiva (JSON) sin escribir nada.
python3 scripts/kde-theme-sync.py --print-config

# Aplicar a la sesión: plasma-apply-lookandfeel, plasma-apply-colorscheme,
# kwriteconfig6 (si existen) y fusión atómica de kdeglobals/kwinrc/plasmarc/…
python3 scripts/kde-theme-sync.py --apply --variant kabuto

# Simular la aplicación sin ejecutar herramientas externas (pruebas/CI).
python3 scripts/kde-theme-sync.py --install --apply --no-apply
KABUTO_NO_SYSTEMCTL=1 python3 scripts/kde-theme-sync.py --install --sync

# Desinstalar solo los archivos del tema (no toca kdeglobals ni otros ajustes).
python3 scripts/kde-theme-sync.py --uninstall
```

Opciones adicionales: `--variant kabuto|light|perla` (paquete global y
esquema a aplicar; por defecto `kabuto`), `--palette RUTA.json` (paleta
explícita), `--style material|oled|perla|ghost|mamba-negra` y
`--palette-source accent|wallpaper`. La variante `kabuto` sigue la paleta
activa de la shell; `light` y `perla` aplican su paleta base estática para
que `kdeglobals` coincida con `KabutoLight.colors`/`KabutoPerla.colors`.

### Resolución de la paleta activa

1. Si se pasa `--palette`, se usa ese JSON.
2. Si no, se lee `style.json` de `$XDG_CONFIG_HOME/caparazon/` o
   `~/.config/caparazon/` (los campos `style` y `paletteSource`, igual que
   `theme/ThemeStyle.qml`) y se busca:
   - `paletteSource=wallpaper` → `colors-wallpaper-<style>.json`;
   - `paletteSource=accent` → `colors.json` (material), `colors-oled.json`,
     `colors-perla.json`, `colors-ghost.json` o `colors-mamba-negra.json`.
3. Se busca en `$XDG_CACHE_HOME/caparazon/` y `~/.cache/caparazon/`, con
   respaldo a `colors.json` y a la paleta base oscura `#141218/#211f26/#2b2930`.
4. `--sync` escribe `Kabuto.colors` con las 17 claves Material 3 de la shell
   (todas opacas), deriva el resto de roles KDE sin colores ajenos a la paleta
   y mantiene contraste ≥ 4.5:1 en los pares críticos. Además reconstruye
   `desktoptheme/kabuto/` (eligiendo plantilla Colloid oscura o clara según
   la luminancia de la superficie) y la decoración `Kabuto` con esa paleta.

Los esquemas `KabutoLight.colors` y `KabutoPerla.colors` se instalan con su
paleta base estática (Material 3 claro y papel cálido Perla); `--sync` no
los pisa con la paleta oscura.

### Configuración que escribe `--apply`

Con `--apply` (sin `--no-apply`/`KABUTO_NO_SYSTEMCTL`) se intenta, en este
orden: `plasma-apply-lookandfeel --apply org.kabuto.shell[.light|.perla].desktop`,
`plasma-apply-colorscheme Kabuto[Light|Perla]` y `kwriteconfig6` para las
claves de `kdeglobals`, `plasmarc`, `kwinrc`, `kcminputrc` y `ksplashrc`.
Después se fusionan de forma atómica esos mismos archivos en
`$XDG_CONFIG_HOME` conservando el resto de claves del usuario. `kdeglobals`
recibe el esquema completo (`[Colors:*]`, `[ColorEffects:*]`, `[WM]`,
`[General]`, `[KDE]`) más `[Icons]`, `[Sounds]` y `widgetStyle=Breeze`.
`--no-apply` (o `KABUTO_NO_SYSTEMCTL=1`) desactiva solo las herramientas
externas; si se pasó `--apply` sigue generando los archivos de configuración
en el XDG indicado (útil en tests con XDG temporales).

## Plugin de fondos `org.kabuto.shell.wallpaper`

`integration/kde/plasma/wallpapers/org.kabuto.shell.wallpaper/` es un plugin
QML propio para Plasma 6 (GPL-3.0-or-later, sin código de terceros ni
`QtQuick.Controls`). Se instala en
`$XDG_DATA_HOME/plasma/wallpapers/org.kabuto.shell.wallpaper/` con
`kde-theme-sync.py --install` y se borra con `--uninstall`. Su `metadata.json`
declara `KPackageStructure: Plasma/Wallpaper` y su raíz QML es un
`WallpaperItem` de `org.kde.plasma.plasmoid`.

Configuración (`contents/config/main.xml`, grupo `General`): `Path` (ruta real
del fondo), `Transition` (`fade`, `zoom` o `slide`), `DurationMs` (200–1500 ms,
300 ms por defecto como `animDuration` de Ax-Less),
`KenBurns` (zoom lento en imágenes fijas) y `FillMode` (modo de encaje de
Plasma; 2 = recorte). El plugin no expone `config.qml` propio: la selección se
gestiona desde Kabuto Shell y se aplica por D-Bus.

Comportamiento:

- **Capas con fuente propia** (`layerA` y `layerB`): imagen fija con `Image`,
  GIF con `AnimatedImage` y vídeo con el elemento `Video` de QtMultimedia
  (como Ax-Less, que evita el `VideoOutput` suelto). La capa entrante carga
  oculta mientras la actual sigue a opacidad 1; nunca se comparte una única
  fuente entre ambas y la reproducción se reanuda al cargar (`onSourceChanged`,
  `onPlaying`, `onHasVideoChanged`). En la sincronización normal de Kabuto el
  plugin recibe `Transparent=true` y no pinta nada: el motor QML de la shell
  es el único que dibuja.
- **Transición real (Ax-Less)**: al llegar el contenido listo
  (`Image.Ready`, `LoadedMedia`/`BufferedMedia` o `InvalidMedia`) se espera un
  asentamiento de **120 ms** y comienza una animación **solapada**: la capa
  nueva se coloca encima (`z: 1`) y entra con opacidad `OutCubic` y escala
  0.97→1.0 `OutBack`, mientras la vieja sigue opaca debajo (`z: 0`,
  `opacity: 1`), de modo que nunca se ve el fondo negro entre wallpapers
  (también para imágenes fijas). La fase dura `transitionMs × 4/3`. Un
  timeout de seguridad de **3000 ms** fuerza el cambio si el formato nunca
  avisa; si la entrante aún no ha pintado (un GIF de >100 MB tarda más), la
  vieja se mantiene debajo opaca y un temporizador de limpieza la vacía cuando
  la nueva avisa `Ready`, sin enseñar nunca el fondo negro. Al terminar, la
  capa saliente se vacía para liberar su decodificador y la nueva baja a
  `z: 0`. La primera
  carga es directa, sin transición. `onConfigurationChanged` vuelve a leer
  `Path` en el momento con `Qt.callLater` para que
  `evaluateScript`/`reloadConfig` nunca deje una ruta vieja en caché.
- **Cola y errores**: cambios rápidos encolan el último destino y nunca dejan
  las dos capas vacías; un archivo corrupto se trata como capa lista sobre el
  fondo liso de Kabuto para no bloquear la sesión.
- **Ken Burns**: animación lenta (escala 1.02↔1.08 y desplazamiento mínimo)
  sólo sobre imágenes fijas y sobre el contenido interno, sin tocar la
  opacidad/escala de la capa que anima la transición.

El motor de fondos es **un solo QML**, `modules/wallpaper/WallpaperLayer.qml`,
y se monta en **todas las sesiones**, también en KDE Plasma: dos capas
alternas con fuente propia, `Image` para fondos fijos, `AnimatedImage` para
GIF y `Video` de QtMultimedia para vídeo (el mismo camino que Ax-Less), carga
en la capa trasera, asentamiento de 120 ms y transición solapada de Ax-Less.
En Plasma el plugin `org.kabuto.shell.wallpaper` recibe `Transparent=true` y
no pinta ni decodifica nada; así no hay dos GIFs a la vez ni fondo negro entre
cambios. `WallpaperLayer.qml` se dibuja en la capa `Background` de
layer-shell por encima del fondo del escritorio y por debajo de ventanas,
barra y dock (click-through, `exclusiveZone: -2`).

## Sincronizador de fondos `scripts/kde-wallpaper-sync.py`

Script Python estándar que lleva el fondo elegido en Kabuto Shell a KDE
Plasma 6:

```sh
# Leer wallpaper.json y aplicarlo a todos los escritorios de Plasma.
python3 scripts/kde-wallpaper-sync.py

# Valores explícitos (es lo que usa WallpaperSettings.qml).
python3 scripts/kde-wallpaper-sync.py --path ~/Pictures/fondo.png \
    --transition zoom --duration-ms 900 --ken-burns=1

# Ver el script de evaluateScript sin llamar a D-Bus.
python3 scripts/kde-wallpaper-sync.py --path ~/Pictures/fondo.png --print-script
```

- **Disparo desde la shell**: `theme/WallpaperSettings.qml` ejecuta el script
  con `Process` (con un pequeño debounce) cuando el motor está activo y cambia
  `current`, `enabled`, `transition`, `transitionMs` o `kenBurns`, y también al
  cargar si ya estaba activo. Hay estado discreto (`kdeSyncRunning`,
  `kdeSyncError`) que el panel muestra sin bloquear la UI. Apagar el motor o
  `clearToKde()` **no** llama al sincronizador: deja de gestionar el fondo de
  KDE sin pisar lo que el usuario tenga en Plasma.
- **Sólo en Plasma**: si `XDG_CURRENT_DESKTOP`/`XDG_SESSION_DESKTOP` no indican
  KDE/Plasma ni `KDE_FULL_SESSION` está activo, termina sin llamar a D-Bus. En
  niri no hace nada.
- **Aplicación idempotente**: llama a
  `org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript` con un
  script ES5 que recorre `desktops()` (y `activities()`/`desktopsForActivity`
  cuando existen) y escribe `wallpaperPlugin`, `currentConfigGroup =
  ["Wallpaper", <plugin>, "General"]` y las claves con `writeConfig` +
  `reloadConfig`. Usa `qdbus6`, `gdbus` o `dbus-send` en ese orden según estén
  disponibles y prueba el siguiente si uno falla. No escribe archivos ni usa
  `sudo`/`systemctl`.
- **Plugin propio → transparente**: con `org.kabuto.shell.wallpaper`
  instalado, el sincronizador le pasa `Transparent=true` (y la ruta/opciones
  para tenerlas registradas); el motor QML `WallpaperLayer.qml` de la shell es
  el único que dibuja imágenes, GIF y vídeo y el que hace la transición.
- **Fallback sin plugin → primer fotograma fijo**: si el plugin de Kabuto no
  está en `$XDG_DATA_HOME` ni en `$XDG_DATA_DIRS`, un GIF o vídeo no se manda
  a `org.kde.image` (no queremos un segundo GIF ni un vídeo sin reproductor):
  el sincronizador llama a `scripts/wallpaper.py frame` para extraer y cachear
  por ruta/mtime/tamaño en `$XDG_CACHE_HOME/caparazon/wallpapers/frames/` una
  imagen PNG (GIF) o JPEG de alta calidad (vídeo) con el **primer fotograma**,
  y aplica esa imagen fija con `Image`, `FillMode`, `PreviewImage=null` y
  `ForceImageAnimation=false`. Si `ffmpeg` falta o falla, devuelve error y no
  cambia el fondo de KDE.
- **Variables de entorno**: `KABUTO_NO_KDE_WALLPAPER=1` desactiva cualquier
  contacto con Plasma; `KABUTO_NO_SYSTEMCTL=1` sigue afectando sólo a
  `kde-theme-sync.py`. `PATH` decide qué herramientas D-Bus se usan (útil en
  pruebas con binarios falsos).

## Integración con `install.sh`

`./install.sh` ejecuta `scripts/kde-theme-sync.py --install --sync --no-apply`
durante la instalación (también en sesiones niri: el tema queda listo en
`$XDG_DATA_HOME`). Además copia `integration/kde/` y el sincronizador dentro
de la shell instalada y deja el comando de usuario:

```sh
kabuto-kde-theme --print-config
kabuto-kde-theme --sync             # tras cambiar la paleta del shell
kabuto-kde-theme --apply            # aplica Kabuto en la sesión Plasma
kabuto-kde-theme --apply --variant light
```

`--install --sync --no-apply` instala y sincroniza sin modificar la selección
de tema activa del usuario; aplicarlo se deja a `--apply` o a Configuración
del Sistema → Tema global → **Kabuto**. `./install.sh desinstalar` llama a
`--uninstall` y elimina `kabuto-kde-theme`.

## Fallbacks

- **Origen Colloid:** si faltara `integration/kde/upstream/colloid/`, el
  sincronizador falla con un error legible y no escribe un tema a medias. La
  instalación de `./install.sh` copia `integration/kde/` completo (incluido
  `upstream/colloid/`) dentro de la shell instalada para que
  `kabuto-kde-theme --sync` funcione después.
- **Iconos:** el `defaults` estático referencia `Papirus-Dark` (oscuro) y
  `Papirus` (claro/Perla). Al instalar, el script detecta qué hay realmente
  en `$XDG_DATA_HOME`, `~/.local/share`, `~/.icons`, `$XDG_DATA_DIRS` y
  `/usr/share` y escribe en la copia instalada el primer candidato presente:
  - oscuro: `Papirus-Dark` → `Papirus` → `breeze-dark` → `breeze` → `Adwaita` → `hicolor`;
  - claro/Perla: `Papirus` → `Papirus-Light` → `breeze` → `breeze-dark` → `Adwaita` → `hicolor`;
  - último recurso: `breeze`.
  No se copian assets de Papirus ni de terceros; solo se referencia el tema
  instalado por el usuario.
- **Punteros:** `breeze_cursors` (incluido con Plasma) → `Adwaita` → `breeze`
  → `WhiteSur-cursors`; último recurso `breeze_cursors`.
- **Sonidos:** `ocean` (incluido en Plasma/Breeze) → `oxygen` → `freedesktop`
  → `breeze`; último recurso `ocean`. Si no hay tema de sonidos, KDE ignora
  el valor sin romper nada.
- **Tema Plasma y widgets no cubiertos:** Colloid ya incluye el juego estándar
  de Plasma; si un widget o versión futura pide un SVG ausente, Plasma aplica
  el fallback normal al tema `default` del sistema.
- **Color dinámico:** los SVG usan clases `ColorScheme-*` con
  `fill="currentColor"` y un bloque `<style id="current-color-scheme">` con
  los valores de la paleta Kabuto como respaldo. Plasma/KSvg sustituye esos
  colores con el esquema activo; si una versión concreta no sustituyera
  alguna clase, el archivo sigue viéndose con la paleta correcta.
- **Aurorae:** si KWin no puede cargar `decoration.svg` o el paquete, la
  decoración vuelve a Breeze; el tema global sigue aplicando colores, Plasma,
  iconos y splash. Los tres temas Aurorae son independientes de Breeze.
- **Splash:** si `ksplashrc` no encuentra el tema, Plasma usa el splash por
  defecto; `Splash.qml` sólo importa `QtQuick` y `org.kde.kirigami` (presente
  en Plasma 6) y toma sus colores de `Kirigami.Theme`.
- **Estilo de aplicaciones:** se usa el estilo `Breeze` de Qt/Plasma
  (`widgetStyle=Breeze`), no Kvantum, para no exigir paquetes extra.
- **Fondos en Plasma:** el motor de la shell (`WallpaperLayer.qml`) dibuja en
  todas las sesiones; el plugin de Kabuto queda transparente y, sin él, el
  sincronizador cae a `org.kde.image` con la imagen fija o el primer fotograma
  del GIF/vídeo. Si `plasmashell` no responde, no hay sesión Plasma o falla la
  extracción del fotograma en el fallback, no se toca nada y la shell muestra
  el error discreto en el panel.

Variables de entorno para forzar la detección: `KABUTO_KDE_ICON_THEME`,
`KABUTO_KDE_CURSOR_THEME`, `KABUTO_KDE_SOUND_THEME` y
`KABUTO_KDE_SOURCE` (directorio fuente alternativo de `integration/kde`).

## Verificación y límites

`tests/test_kde_theme.py` valida sin arrancar Plasmashell:

- estructura, metadatos y `defaults` de los tres temas globales;
- que los esquemas `.colors` tienen grupos y claves KDE completos, todos los
  colores opacos, los tokens Kabuto esperados y contraste WCAG de los pares
  principales (oscuro, claro y Perla);
- que los temas Plasma materializados desde Colloid son XML válido, incluyen
  el juego completo de widgets, usan la variante sólida, conservan IDs/hints
  y se recolorean con la paleta de cada variante (sin azules heredados de
  Breeze);
- que las tres decoraciones Aurorae materializadas desde Colloid tienen
  metadatos Plasma 6, rc con colores de la paleta, marco redondeado completo
  y botones SVG con todos sus estados;
- que el script compila, instala/sincroniza/desinstala en XDG temporales,
  regenera `.colors`, SVG y `kdeglobals` desde una paleta activa y no ejecuta
  herramientas externas con `--no-apply`/`KABUTO_NO_SYSTEMCTL=1`;
- que los archivos propios de Kabuto no introducen hex ajenos y que Colloid
  conserva su licencia GPL-3.0 y procedencia;
- el plugin `org.kabuto.shell.wallpaper` (metadatos, configuración, raíz
  `WallpaperItem`, dos capas, transiciones solapadas sin hueco, 120 ms/3 s, imagen/GIF/
  vídeo, sin `QtQuick.Controls`) y su instalación/desinstalación;
- el sincronizador `kde-wallpaper-sync.py` con binarios falsos de `qdbus6`/
  `gdbus`/`dbus-send` y `ffmpeg` en `tests/test_wallpaper_kde.py` (parámetros,
  ruta real, GIF/vídeo al plugin o primer fotograma cacheado en el fallback a
  `org.kde.image`, omisión fuera de Plasma o con la variable de desactivación
  y ausencia de escrituras de configuración).

Limitaciones conocidas:

- La carga visual final en Plasmashell/KWin real se comprueba en la sesión
  del usuario; las pruebas automáticas no arrancan Plasma. Al cambiar de
  paleta con `--sync` puede ser necesario reiniciar Plasmashell o volver a
  seleccionar el tema para que KSvg descarte su caché de SVG.
- El plugin de fondos depende de `QtMultimedia` para GIF y vídeo; sin ese
  módulo QML, ambos se degradan como archivo fallido y sólo quedan las
  imágenes fijas con `Image`. En Plasma el plugin sólo se aplica en la
  sesión activa del usuario (`evaluateScript`), sin tocar configuraciones de
  otras cuentas.
- La sustitución dinámica de `ColorScheme-*` dentro de los SVG depende de
  KSvg; el esquema de color de apps Qt/KDE sigue siempre a `Kabuto.colors`.
- Los SVG de Colloid se distribuyen bajo GPL-3.0 y se conservan en
  `integration/kde/upstream/colloid/`; cualquier cambio en Kabuto debe
  mantener esa licencia y atribución.
- El splash no reproduce animaciones complejas ni vídeo; solo un fundido de
  entrada, un anillo de acento con rotación lenta y el kanji 兜.
