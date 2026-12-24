# Tema KDE Plasma 6 de Kabuto

Contenido fuente del tema global **Kabuto** para Plasma 6. La guía completa
(arquitectura, materialización desde Colloid, paleta dinámica, fallbacks y
límites) está en [`docs/kde-theme.md`](../../docs/kde-theme.md).

Los temas Plasma y Aurorae se construyen al instalar a partir de
[`upstream/colloid/`](upstream/colloid/) (Colloid KDE de Vinceliuice,
GPL-3.0; ver `SOURCE.md`, `LICENSE` y `AUTHORS`): se aplica la variante
sólida, la paleta Material 3 de Kabuto y los metadatos Plasma 6. Los archivos
originales de Colloid se conservan sin modificar como trazabilidad.

Resumen de instalación (sin `sudo`, todo en `$XDG_DATA_HOME`):

```sh
python3 scripts/kde-theme-sync.py --install --sync --no-apply
python3 scripts/kde-theme-sync.py --print-config
# Aplicar cuando se quiera (Configuración del Sistema → Tema global → Kabuto
# o con las herramientas estándar de Plasma):
python3 scripts/kde-theme-sync.py --apply --variant kabuto
```

Fallbacks si Papirus no está: el sincronizador parchea la copia instalada de
`contents/defaults` y elige por orden `Papirus-Dark` → `Papirus` →
`breeze-dark` → `breeze` → `Adwaita` → `hicolor` (oscuro) y `Papirus` →
`Papirus-Light` → `breeze` → `breeze-dark` → `Adwaita` → `hicolor`
(claro/Perla). Punteros: `breeze_cursors` → `Adwaita`; sonidos: `ocean` →
`oxygen` → `freedesktop`. No se copian iconos, punteros ni sonidos de
terceros.

Archivos principales:

- `look-and-feel/org.kabuto.shell*.desktop/`: temas globales Kabuto, Kabuto
  Claro y Kabuto Perla con `contents/defaults`, splash propio (kanji 兜) y
  vista previa.
- `upstream/colloid/`: recursos completos de Colloid KDE (tema Plasma,
  iconos de applets y decoración Aurorae redondeada) con su licencia GPL-3.0.
- `color-schemes/Kabuto*.colors`: esquemas Material 3 opacos; `--sync`
  actualiza `Kabuto.colors` desde la paleta activa de la shell.
- `plasma/wallpapers/org.kabuto.shell.wallpaper/`: plugin QML propio de fondo
  para Plasma 6 (imagen, GIF y vídeo con dos capas y transiciones
  solapadas sin hueco; `Transparent=true` lo deja transparente cuando el motor
  QML `WallpaperLayer.qml` de la shell dibuja; `contents/config/main.xml` define `Path`, `Transition`,
  `DurationMs`, `KenBurns` y `FillMode`). Se instala en
  `$XDG_DATA_HOME/plasma/wallpapers/org.kabuto.shell.wallpaper/` con
  `kde-theme-sync.py --install` y se borra con `--uninstall`; no usa
  `QtQuick.Controls` ni código de terceros.

En `$XDG_DATA_HOME` se instalan `desktoptheme/kabuto`, `kabuto-light` y
`kabuto-perla`, las decoraciones Aurorae `Kabuto`, `KabutoLight` y
`KabutoPerla`, los tres temas globales, los esquemas y el plugin de fondos.

El fondo elegido en Kabuto Shell se lleva a Plasma con
`scripts/kde-wallpaper-sync.py` (desde `theme/WallpaperSettings.qml` o a mano):
aplica `org.kabuto.shell.wallpaper` por `org.kde.PlasmaShell.evaluateScript`
usando `qdbus6`/`gdbus`/`dbus-send`, o cae a `org.kde.image` si el plugin no
está instalado. No escribe archivos ni actúa fuera de una sesión Plasma.
