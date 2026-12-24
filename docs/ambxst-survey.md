# Levantamiento de Ambxst para Caparazón Shell

Fecha: 2026-12-23
Repo analizado: `https://github.com/Axenide/Ambxst` (rama `main`), clonado en
`/tmp/opencode/ambxst`, commit `bbef2ed` (`version 1.4.2`).
Licencia de Ambxst: **AGPL-3.0** (Caparazón es GPL-3.0). Este informe es un
levantamiento de ideas y patrones de UX; **no copiar código literal de Ambxst**
en Caparazón: cualquier adopción debe reimplementarse con el estilo, los
tokens y la arquitectura de Caparazón.

Alcance revisado en Ambxst: `AGENTS.md`, `README.md`, `shell.qml`,
`config/Config.qml`, `config/defaults/*.js`, `config/AGENTS.md`,
`modules/bar`, `modules/notifications`, `modules/services`, `modules/widgets`
(dashboard, controls, notes, clipboard, metrics, wallpapers, presets, powermenu,
tools, overview), `modules/notch`, `modules/lockscreen`, `modules/desktop`,
`modules/dock`, `modules/shell`, `modules/tools`, `modules/theme`,
`modules/sidebar`, `backend/cmd/ambxst`, `backend/pkg/svc/*` y
`docs/mods/README.md`.

Alcance revisado en Caparazón: `shell.qml`, `DESIGN.md`, `README.md`,
`modules/bar/*`, `modules/secondmenu/*`, `modules/appmenu/*`, `modules/profile/*`,
`modules/dock/*`, `modules/music/*`, `modules/icons/*`, `theme/*`,
`integration/bin/caparazon-wm.py`, `integration/bin/caparazon-shell-ipc.sh`,
`scripts/*`, `packaging/deps.py`, `packaging/install-deps.sh`, `tests/*`.

---

> **2026-12-23 — Implementado en Kabuto:** los presets visuales de Ambxst
> se han reimplementado como perfiles (`theme/StyleProfiles.js`,
> `components/StyledSurface.qml`, tarjeta Apariencia en Configs); Ambxst
> Default y Caelestiax se retiraron por equivaler a Kabuto, quedando 7 perfiles
> inspirados en Ambxst, y el motor de wallpapers
> + extracción de color está en `modules/wallpaper/`, `theme/WallpaperSettings.qml`
> y `scripts/wallpaper.py`. Este documento conserva el levantamiento original.

## 1. Resumen ejecutivo

Ambxst es una shell Quickshell muy completa para Hyprland/Niri/Mango con un
daemon Go propio (`ambxst`) y un binario externo de abstracción del compositor
(`axctl`). Muchas de sus piezas **no aplican** a Caparazón porque en KDE Plasma
el compositor, el bloqueo de sesión, los escritorios, el wallpaper y los
atajos ya son de KWin/Plasma. Sin embargo, tiene varias soluciones de UX y de
servicio que cubren huecos reales de Caparazón, especialmente en **notificaciones
visibles con la barra oculta**, **acciones de notificación**, **historial
persistente**, **centro de control táctil**, **suspensión/reanudación** y
**herramientas de escritorio**.

Las 8 oportunidades de mayor valor, ordenadas:

| # | Oportunidad | Estado actual en Caparazón | Esfuerzo | Impacto |
|---|---|---|---|---|
| 1 | **Toasts de notificación en overlay, independientes de la barra**, con agrupación, acciones, pausa al mantener pulsado/hover, descarte por gesto, sonido y DND | **NO EXISTE** (solo chip dentro de la barra y toasts inline del reloj para captura) | Medio | Muy alto |
| 2 | **Historial de notificaciones persistente + No molestar persistente**, con agrupación por app, urgencia y limpieza | **PARCIAL** (ListModel en memoria de 30, sin urgencia/acciones, DND en memoria) | Bajo-Medio | Alto |
| 3 | **Acciones en notificaciones y notificaciones internas** (batería → «Ahorro», captura/grabación → «Abrir»/«Carpeta», futuras herramientas → copiar formato) | **NO EXISTE** (no se invocan acciones; `notify-send` sin acciones) | Bajo-Medio | Alto |
| 4 | **Suspensión/reanudación + Modo juego/rendimiento**: pausar sondeos al dormir y al ocultar la barra, restaurar estado al despertar, toggle de rendimiento persistente | **NO EXISTE** (ResourceMonitorService y watchers corren siempre; no hay hooks de `PrepareForSleep`) | Bajo-Medio | Alto en SteamOS/ROG Ally |
| 5 | **Configs rápidas más completas**: contraseña WiFi, olvidar Bluetooth, mezclador de audio por app, protección auditiva («ear-bang»), persistir DND/Despierto | **PARCIAL** (WiFi sin contraseña, BT sin olvidar, sin mezclador por app) | Bajo-Medio | Medio-Alto |
| 6 | **Portapapeles enriquecido**: imágenes/archivos, fijar, alias, búsqueda, más de 40 entradas | **PARCIAL** (solo texto, JSON de 40, sin fijar/alias) | Medio | Medio |
| 7 | **Batería con umbral configurable, tiempo restante y acciones** (Ahorro/Ignorar) | **PARCIAL** (anillo y avisos fijos 20/10, sin tiempo restante ni acciones) | Bajo | Medio |
| 8 | **Notas rápidas Markdown** y **presets/escenas** de configuración (guardar/restaurar estilo, barra, dock, sonido, música) | **NO EXISTE** (solo 5 estilos integrados; sin notas) | Medio | Medio |

Otras piezas con valor pero menor prioridad: OCR con `tesseract` (ya instalado
en el host), grabación/captura con notificación de resultado y acciones, Pomodoro,
selector de color (requiere alternativa a `wlr-screencopy`), espejo de cámara,
EasyEffects (está como Flatpak en el host), clima con más detalle, monitor con
discos/zoom, protección de volumen y pequeños pulidos de UX táctil.

---

## 2. Arquitectura de Ambxst (lo que hay y por qué no se porta tal cual)

| Capa | Qué hace Ambxst | Relevancia para Caparazón |
|---|---|---|
| QML/Quickshell | `shell.qml` monta por pantalla `UnifiedShellPanel` (barra + notch + dock), `Variants`, servicios singleton, popups, lockscreen `WlSessionLock`, overview, dashboard, widgets. | Se pueden reutilizar patrones de QML (modelos, overlay `PanelWindow`, agrupación), no la estructura completa. |
| Config reactiva | `config/Config.qml` (>3100 líneas) + `config/defaults/*.js` (15 dominios) + `FileView`/`JsonAdapter` con autosave y `ConfigValidator.js`. | Caparazón ya tiene archivos JSON por dominio (`style.json`, `sound.json`, `music`/`panel` settings, `meters.json`, etc.). No hace falta migrar al sistema de Ambxst. |
| Daemon Go `backend/` | IPC JSON-RPC por socket Unix (`backend/pkg/ipc`), servicios de sistema (notify, clipboard, network, weather, clipboard, etc.) y suscripciones. | Caparazón no tiene daemon Go; su equivalente es `integration/bin/caparazon-wm.py` + scripts Python/bash + servicios QML. Añadir un daemon Go sería sobredimensionado. |
| `axctl` externo | Abstracción de compositor (Hyprland/Niri/Mango), servidor de notificaciones/historial/DND (`Notification.*`), atajos, ventanas, workspaces. **No está en el repo.** | En KDE el equivalente es KWin + `caparazon-wm` + Quickshell Services (Notifications, UPower, Pipewire, Networking, Bluetooth, MPRIS). |
| Protocolos Wayland | `wlr-screencopy`/`wlr-layer-shell` para captura, selector de color, OCR/QR; `wlr-data-control` para portapapeles; `wp_color_management`. | KWin no implementa `wlr-screencopy` como Ambxst espera. Para captura/OCR hay que usar Spectacle (presente en el host) y para color picker una estrategia alternativa. |
| `backend/pkg/svc/*` | `notify`, `clipboard` (SQLite cifrado + FTS5 + imágenes), `network` (nmcli), `powerprofile` (powerprofilesctl/TLP), `nightlight` (wlsunset), `caffeine`, `gamemode`, `sleep` (logind), `ocr` (tesseract + gozxing), `screenshot`/`colorpicker` (wlr-screencopy), `recorder` (gpu-screen-recorder), `wallpaper`, `preset`, `mods`, `linkpreview`, `keystore`, `config`, `weather`, `systemmonitor`. | Sirve de catálogo de funciones y de referencia de protocolos/CLI. En Caparazón se implementan en Python/QML con lo ya disponible. |
| Configuración UI | Ventana `SettingsWindow` + `Dashboard` con pestañas y búsqueda (`SettingsCrawler.js`, `SettingsIndex.qml`). | Caparazón ya tiene su menú secundario con rail; no hace falta un dashboard nuevo. |
| i18n | `translations/{en,es,ru}.json`, `modules/services/I18n.qml`. | Caparazón está en español; no es prioridad. |
| Mods | Paquetes con manifiesto, parches, permisos, actualizaciones programadas y rollback (`docs/mods/README.md`, `backend/pkg/mods/*`). | No aplica al modelo de Caparazón; no priorizar. |

---

## 3. Inventario y cruce por dominio

Estados usados: **YA EXISTE**, **PARCIAL**, **NO EXISTE**, **NO APLICA**
(Hyprland/niri vs KWin/Plasma, o ya cubierto por KDE).

### 3.1 Notificaciones (la brecha más importante)

| Función de Ambxst | Evidencia en Ambxst | Estado en Caparazón | Evidencia en Caparazón |
|---|---|---|---|
| Popup/toast en overlay independiente de la barra, arriba a la derecha, `PanelWindow` con `WlrLayer.Overlay`, máscara solo sobre el contenido, 350 px | `modules/notifications/NotificationPopup.qml`, `NotificationListView.qml`, `NotificationDelegate.qml` | **NO EXISTE** | Solo `modules/bar/NotificationChip.qml` dentro de `modules/bar/Bar.qml`; si la barra está auto-oculta el aviso no se ve. `Clock.qml` solo tiene un toast inline para captura/grabación. |
| Agrupación por app (`groupsByAppName`) y por resumen (máximo 5 por grupo), expandir/contraer | `modules/services/Notifications.qml`, `modules/notifications/NotificationGroup.qml` | **NO EXISTE** (solo se conserva la última notificación activa) | `shell.qml`: al llegar una nueva se hace `dismiss()` de las anteriores; `NotificationHistory` muestra lista plana. |
| Acciones de notificación (botones desde `notification.actions`), cierre tras invocar y handlers locales | `NotificationActionButtons.qml`, `NotificationDelegate.qml`, `Notifications.attemptInvokeAction()` | **NO EXISTE** | `shell.qml` solo guarda appName/summary/body/appIcon/desktopEntry/stamp; nunca lee `notification.actions` ni invoca acciones. |
| Urgencia crítica con estilo especial (rayas diagonales, texto crítico, márgenes) | `NotificationDelegate.qml`, `DiagonalStripePattern` | **PARCIAL** | `BatteryAlertService` manda `-u critical`/`normal` a `notify-send`; el chip no distingue urgencia y el historial no la guarda. |
| Pausa/reanudación de temporizador al pasar el cursor (`pauseGroupTimers`/`resumeGroupTimers`) | `NotificationGroup.qml`, `Notifications.qml` | **NO EXISTE** | `NotificationChip.qml` tiene `expireTimer` fijo que no se pausa al hover. |
| Descarte: clic central, arrastrar/deslizar con umbral, botón de cerrar, cascada de limpieza total | `NotificationDelegate.qml`, `NotificationGroup.qml`, `widgets/dashboard/widgets/NotificationHistory.qml` | **PARCIAL** (solo clic para descartar la última; «Limpiar» borra el historial) | `NotificationChip.qml`, `modules/secondmenu/NotificationHistory.qml` |
| Imagen adjunta e icono de app con cadena de fallback | `NotificationAppIcon.qml`, `Notifications.qml` (`appIconPath`, imagen) | **PARCIAL** | `NotificationChip` resuelve `appIcon` y fallback genérico; no muestra imagen adjunta. |
| Historial persistente con prioridad, clave de reemplazo (`replaceKey`) y acciones; se recarga al abrir | `Notifications.qml` (`loadHistory`, `Notification.History` vía daemon `axctl`), `NotificationHistory.qml` | **PARCIAL** (en memoria, 30 entradas, se pierde al recargar) | `shell.qml` `ListModel notificationHistoryModel`; `NotificationHistory.qml` |
| No molestar persistente y respetado en popup/historial | `Notifications.qml` (`silent` → `Notification.SetDND`), `NotificationHistory.qml` | **PARCIAL** (en memoria; suprime chip y sonido, pero no se guarda y no hay popup que ocultar) | `shell.qml` `quickState.doNotDisturb`; `QuickSettingsPanel.qml`; `NotificationHistory.qml` |
| Sonidos de notificación con volumen y tema KDE | No tiene equivalente propio; el sonido lo gestiona el entorno/notify daemon | **YA EXISTE (superior)** | `shell.qml` (`playEventSound`, `soundPrefs`), `scripts/playsound.sh`, `NotificationSoundSettings.qml` |
| Notificaciones internas desde CLI/scripts con acciones que copian al portapapeles (color picker, grabación, OCR/QR) | `backend/pkg/svc/notify/notify.go`, `Notifications.notifyInternal`, `handleNotifyRequest` | **NO EXISTE** | No hay API interna de notificación con acciones; se usa `notify-send` en `BatteryAlertService.qml`. |
| Limpieza de cuerpo HTML de navegadores Chromium y tiempo relativo amigable | `notification_utils.js` (`processNotificationBody`, `getFriendlyNotifTimeString`) | **NO EXISTE** | `NotificationHistory.qml` solo calcula `relativeStamp` y pinta el body tal cual. |

**Conclusión del dominio:** Caparazón ya tiene servidor D-Bus, sonidos y
historial básico, pero **la notificación desaparece cuando la barra se oculta**,
no hay acciones, no hay agrupación y el historial/DND no sobreviven a un
recargado. Es la mayor oportunidad.

### 3.2 Centro de control y ajustes rápidos

| Función de Ambxst | Evidencia en Ambxst | Estado en Caparazón | Evidencia en Caparazón |
|---|---|---|---|
| Panel de ajustes rápidos con sliders de volumen/micrófono/brillo y rejilla de tiles | `modules/bar/ControlsButton.qml`, `ControlSliderRow.qml`, `VolumeSlider.qml`, `MicSlider.qml`; dashboard `QuickControls.qml` | **YA EXISTE** | `modules/secondmenu/QuickSettingsPanel.qml` (héroe con reloj/clima/frase, sliders, tiles Bluetooth/Red/Estilo/Energía/Modo avión/Despierto/Luz nocturna/No molestar/Marea/Sesión). |
| Tile WiFi: clic alterna radio; clic derecho/pulsación larga abre panel inline; conectar con contraseña, desconectar, `nm-connection-editor` | `QuickControls.qml`, `controls/WifiPanel.qml`, `WifiNetworkItem.qml`, `backend/pkg/svc/network/service.go` (nmcli) | **PARCIAL** | `QuickSettingsPanel.qml` alterna radio y lista redes; `WifiNetworkMenu.qml` solo llama `network.connect()`/`disconnect()`; **no hay campo de contraseña** ni editor/olvidar red. |
| Tile Bluetooth: clic alterna radio; panel con escaneo, batería %, conectar/desconectar, emparejar y **olvidar** | `QuickControls.qml`, `controls/BluetoothPanel.qml`, `BluetoothDeviceItem.qml` | **PARCIAL** | `BluetoothDeviceMenu.qml` muestra batería y conecta/desconecta; no ofrece olvidar/desemparejar ni gestión de emparejamiento explícita. |
| Mezclador de audio: dispositivo de salida/entrada + volumen por **aplicación** (`Audio.appNodes`, streams) | `services/Audio.qml`, `controls/AudioMixerPanel.qml`, `AudioVolumeEntry.qml` | **NO EXISTE** (solo volumen general y selector de dispositivos) | `QuickSettingsPanel.qml` usa `Pipewire.defaultAudioSink/Source` y lista sinks/sources. |
| Protección auditiva «ear-bang»: limita saltos de volumen >15 %, persistible | `services/Audio.qml` (`protectedSetVolume`, `maxVolumeJump`, `StateService`) | **NO EXISTE** | Sin límite en sliders/rueda. |
| EasyEffects: detectar binario, bypass, presets de salida/entrada, abrir app | `services/EasyEffectsService.qml`, `controls/EasyEffectsPanel.qml` | **NO EXISTE** | Sin integración. En el host está instalado como Flatpak `com.github.wwmm.easyeffects` (no hay binario `easyeffects` en PATH). |
| Toggle de Modo juego y Cafeína (inhibir inactividad) | `services/GameModeClient.qml`, `CaffeineClient.qml`, `QuickControls.qml` | **PARCIAL** | «Despierto» (`IdleInhibitor`) existe en `shell.qml`; no hay Modo juego ni persistencia de estado. |
| Luz nocturna con niveles y estado | `NightLightClient.qml`, `QuickControls.qml`, `backend/pkg/svc/nightlight/service.go` (wlsunset) | **YA EXISTE** | `QuickSettingsPanel.qml` + `caparazon-wm nightlight` (KWin/KDE o wlsunset según compositor). |
| Perfil energético en barra y quick controls | `PowerProfileSelector.qml`, `PowerProfileClient.qml`, `backend/pkg/svc/powerprofile/service.go` (ppd/TLP) | **YA EXISTE (mejor adaptado a SteamOS)** | `modules/bar/PowerProfile.qml`, `modules/profile/ProfileService.qml`, `modules/profile/profile.sh`, `caparazon-wm power-profile` (steamosctl/Solid/ppd). |
| Brillo por monitor + sincronizar todos | `services/Brightness.qml`, `ControlSliderRow.qml`, `QuickControls` (syncBrightness) | **PARCIAL** | `caparazon-wm brightness` (sysfs/DDC); sin toggle de sincronización global. |
| Búsqueda de ajustes y pestañas de configuración (red, BT, audio, EasyEffects, tema, binds, sistema, compositor, shell, mods, acerca de) | `SettingsIndex.qml`, `SettingsCrawler.js`, `ShellPanel.qml`, `ThemePanel.qml`, `SystemPanel.qml`, etc. | **PARCIAL** (Configs propias por tarjetas, sin buscador; no hay panel de compositor/binds porque es KDE) | `modules/secondmenu/ShellConfigPanel.qml`, `ConfigCard.qml` |
| Atajos de selección: clic vs clic derecho/pulsación larga para detalle | `QuickControls.qml` (`onRightClicked`, `onLongPressed`) | **PARCIAL** | Los tiles con submenú usan chevron; no hay gesto de pulsación larga adicional. |

### 3.3 Batería, energía, suspensión y rendimiento

| Función de Ambxst | Evidencia en Ambxst | Estado en Caparazón | Evidencia en Caparazón |
|---|---|---|---|
| Indicador circular de batería con color según nivel, porcentaje y popup con estado/tiempo restante/profiles | `services/Battery.qml`, `bar/BatteryIndicator.qml` | **PARCIAL** | `modules/bar/BatteryIndicator.qml` (anillo, %, colores, clic abre Configs rápidas); sin tiempo restante ni popup de detalle. |
| Avisos de batería baja: umbral configurable (11–50 %, defecto 20), crítico a 10 %, acción «Power saver»/«Ignore», urgencia crítica, `replaceKey` y prioridad de historial | `services/Battery.qml` (`evaluateBatteryAlert`, `sendBatteryAlert`), `config/defaults/performance.js` (`batteryLowThreshold`) | **PARCIAL** | `modules/bar/BatteryAlertService.qml`: umbrales fijos 20/10, `notify-send` sin acciones; rearma al cargar. |
| Hora de vaciado/llenado (`timeToEmpty`, `timeToFull`) | `services/Battery.qml` (`formatTime`) | **NO EXISTE** | `BatteryIndicator.qml` no los muestra. |
| Escucha `PrepareForSleep`/`Session.Lock` de logind y coordina pausa/reanudación de servicios (wifi/BT/clima/portapapeles/brillo/sysmon), `wakeReady` 3 s | `backend/pkg/svc/sleep/service.go`, `services/SuspendManager.qml`, `services/IdleService.qml` | **NO EXISTE** | No hay hooks de suspensión en QML; los procesos de sondeo siguen vivos durante suspensión/reanudación. |
| Idle listeners configurables (bajar brillo, bloquear, apagar pantalla, suspender) | `IdleService.qml`, `IdleMonitor.qml`, `config/defaults/system.js` (`idle`) | **NO APLICA / NO PRIORITARIO** | KDE Plasma/SteamOS gestionan inactividad/bloqueo; duplicarlo puede chocar. Sí aporta el hook de suspensión. |
| Modo juego: estado persistido, reduce animaciones y desactiva blur/sombras del compositor; pausa efectos | `services/GameModeClient.qml`, `CompositorConfig.qml`, `backend/pkg/svc/gamemode/service.go` | **NO EXISTE** | Caparazón no tiene un modo de rendimiento. |
| Monitorización solo mientras es visible / última ventana de dashboard abierta | `SystemResources.qml` (`monitoringActive`), `MetricsTab.qml` | **NO EXISTE** (sondeo continuo 1 s) | `modules/bar/ResourceMonitorService.qml` + `resource-monitor.sh` corren siempre. |
| Preferencias de rendimiento: transición blur, preview de ventanas, wavy line, girar carátula, pausar wallpapers en fullscreen, persistir pestañas, umbral de batería | `config/defaults/performance.js` | **PARCIAL** | Caparazón tiene ajustes de música/visualizador y escala; no agrupa toggles de rendimiento. |
| Cafeína persistente entre reinicios | `backend/pkg/svc/caffeine/service.go` (`states.json`) | **PARCIAL** (activo en sesión, no persiste) | `shell.qml` `quickState.keepAwake` + `IdleInhibitor`. |
| Apagar pantalla por DPMS | `backend/cmd/ambxst/screen.go` | **NO APLICA / NO PRIORITARIO** | KDE/kscreen-doctor lo gestionan. |

### 3.4 Portapapeles

| Función de Ambxst | Evidencia en Ambxst | Estado en Caparazón | Evidencia en Caparazón |
|---|---|---|---|
| Historial persistente cifrado (SQLite + FTS5), 50 no fijados + fijados ilimitados, alias, reordenar, borrar, limpiar, modo tmpfs | `backend/pkg/svc/clipboard/store.go`, `service.go`, `services/ClipboardService.qml` | **PARCIAL** (JSON de 40 entradas de solo texto) | `modules/appmenu/clipboard-watch.py`, `ClipboardHistoryService.qml` |
| Soporte de imágenes y archivos (`text/uri-list`, PNG), miniaturas y copia respetando MIME | `ClipboardTab.qml`, `ClipboardPreview.qml`, `ClipboardService.qml` (`copyItem`, `imagePath`, `dataUrl`) | **PARCIAL** (solo miniatura si el texto es ruta de imagen conocida; el watcher descarta binarios y NUL) | `clipboard-watch.py` (descarta si hay `\0`), `AppMenu.qml` (miniatura condicionada a sufijos .png/.jpg/.jpeg/.webp) |
| Fijar/alias/borrar entradas y previsualización expandida | `ClipboardTab.qml` (`togglePin`, `setAlias`, `enterDeleteMode`, `aliasMode`) | **NO EXISTE** (solo limpiar todo) | `AppMenu.qml` `clearClipboard()` |
| Búsqueda en contenido y alias, caché de contenido completo | `ClipboardTab.qml`, `ClipboardService.qml` | **PARCIAL** (búsqueda en texto en memoria) | `AppMenu.qml` `filterClipboard` |
| Previsualización de enlaces (título, descripción, favicon) | `backend/pkg/svc/linkpreview/service.go`, `ClipboardTab.qml` | **NO EXISTE** | — |
| Copiar al portapapeles desde la UI y servir selección desde el propio gestor | `ClipboardService.qml` (`copyItem`, `copyText`, `copyData`, `copyFile`) | **YA EXISTE** (vía `Quickshell.clipboardText`) | `AppMenu.qml` `copyClipboard` |
| Limpiar selección actual | `clipboard.clearClipboard` | **NO EXISTE** | Solo limpia el historial JSON. |

### 3.5 Notas, lanzador, emoji y calculadora

| Función de Ambxst | Evidencia en Ambxst | Estado en Caparazón | Evidencia en Caparazón |
|---|---|---|---|
| Notas rápidas: editor HTML enriquecido y Markdown, índice `index.json`, archivos UUID en `~/.local/share/ambxst-notes`, búsqueda, crear/renombrar/borrar, formato | `widgets/dashboard/notes/NotesTab.qml` (~3500 líneas), `notes_utils.js`, `config/defaults/system.js` | **NO EXISTE** | — |
| Lanzador unificado con prefijos (`cc`, `ee`, `tt`, `ww`, `nn`), apps, portapapeles, emoji, tmux, wallpapers | `widgets/launcher/LauncherView.qml`, `services/GlobalShortcuts.qml`, `config/defaults/prefix.js` | **PARCIAL / YA EXISTE en lo esencial** (búsqueda con ámbitos `<`, `=`, `>`, `/`; apps, emoji, portapapeles, archivos, calculadora) | `modules/appmenu/AppMenu.qml`, `InputMode.js`, `EmojiData.js`, `Calculator.js` |
| Selector de emojis con búsqueda | `widgets/dashboard/emoji/EmojiTab.qml`, `assets/emojis.json` | **YA EXISTE** | `AppMenu.qml` + `EmojiData.js`, pegado con `wtype`/portapapeles |
| Calculadora | No se encontró módulo dedicado de calculadora en Ambxst | **YA EXISTE** | `AppMenu.qml` + `Calculator.js` |
| Historial de uso de apps | `UsageTracker.qml`, `AxctlBackend` (`Application.RecordUsage`) | **YA EXISTE** | Historial de uso en el menú central (README y `AppMenu.qml`) |
| Buscador de aplicaciones con sustituciones de iconos (Steam, etc.) | `services/AppSearch.qml` | **YA EXISTE** | `modules/icons/IconResolver.qml` y lógica de `AppMenu.qml` |

### 3.6 Captura, grabación, OCR/QR, color picker, cámara y Pomodoro

| Función de Ambxst | Evidencia en Ambxst | Estado en Caparazón | Evidencia en Caparazón |
|---|---|---|---|
| Captura de pantalla con overlay de selección congelada, región/ventana/pantalla, notificaciones | `modules/tools/ScreenshotTool.qml`, `ScreenshotOverlay.qml`, `services/Screenshot.qml`, `backend/pkg/svc/screenshot` (wlr-screencopy) | **PARCIAL** | `caparazon-wm screenshot [full|window|region]` con Spectacle (o niri); opciones y retardo en `Clock.qml`/`QuickSettingsPanel.qml`; sin overlay ni acciones post-captura (solo toast inline). |
| Grabación de pantalla con `gpu-screen-recorder`, estado/tiempo, pausa, opciones, notificación con acciones «Abrir»/«Abrir carpeta» | `services/ScreenRecorder.qml`, `backend/pkg/svc/recorder/service.go` | **PARCIAL** | `caparazon-wm record start/stop/pause/resume/status/settings/set` + opciones (resolución, fps, cursor, códec, audio) en `QuickSettingsPanel.qml`; sin notificación global con acciones. |
| OCR de región: selección → `tesseract` (idiomas configurables) → copiar texto → notificación | `backend/pkg/svc/ocr/service.go`, `Screenshot.qml` (`_runRecognition`, `ocrLangs`), `QuickSettingsPanel` de herramientas | **NO EXISTE** | `tesseract` está instalado en el host (`/usr/bin/tesseract`). |
| QR/códigos de barras: selección → `gozxing` (QR, EAN/UPC, Code128/39/93, Codabar, ITF, Aztec, DataMatrix) → copiar | `backend/pkg/svc/ocr/barcode.go`, `Screenshot.qml` | **NO EXISTE** | `zbarimg` no está en el host; requeriría dependencia extra o decodificador empaquetado. |
| Selector de color: lupa layer-shell, copia HEX y notificación con acciones «Copy HEX/RGB/HSV» | `backend/cmd/ambxst/cmds_colorpicker.go`, `backend/internal/colorpicker/*` | **NO EXISTE** | Depende de `wlr-screencopy` (incompatible con KWin); habría que rediseñar (ver §5). |
| «Google Lens»: guardar captura y abrir Lens | `scripts/google_lens.sh`, `ToolsMenu.qml` (`lensPath=/tmp/image.png`) | **NO EXISTE** | Bajo valor/privacidad dudosa; no priorizar. |
| Espejo de cámara web en overlay arrastrable, voltear, cambiar proporción | `modules/tools/MirrorWindow.qml` (QtMultimedia `Camera`/`CaptureSession`) | **NO EXISTE** | Bajo valor para handheld; opcional. |
| Pomodoro en reloj: trabajo/descanso, pausa, alarma, sincronizar Spotify, notificación con acciones Check/Stop, IPC | `bar/clock/Pomodoro.qml`, `PomodoroSound.qml`, `services/PomodoroIpc.qml`, `config/defaults/system.js` | **NO EXISTE** | Podría añadirse al reloj/barra o a una tarjeta de Configs. |
| Notificaciones de resultado de captura/grabación | `Screenshot.qml`, `ScreenRecorder.qml` (`sendSavedNotification` con `open`/`open-folder`) | **PARCIAL** | `Clock.qml` muestra toast efímero con ruta clicable, pero no queda historial ni acciones. |

### 3.7 Clima, calendario, monitor del sistema y música

| Función de Ambxst | Evidencia en Ambxst | Estado en Caparazón | Evidencia en Caparazón |
|---|---|---|---|
| Clima con Open-Meteo: ubicación por ciudad/GeoIP, 7 días, viento, amanecer/atardecer, gradiente día/noche, reintentos, caché | `services/WeatherService.qml`, `widgets/dashboard/widgets/WeatherWidget.qml`, `backend/pkg/svc/weather/*`, `bar/clock/Weather.qml` | **PARCIAL** | `modules/secondmenu/WeatherService.qml` + `weather.sh` (Open-Meteo, GeoIP vía ipinfo, caché 15 min, actual + 7 días); sin búsqueda de ciudad, viento ni amanecer/atardecer. |
| Calendario mensual | `widgets/dashboard/widgets/calendar/Calendar.qml` | **YA EXISTE (superior en eventos)** | `CalendarPanel.qml`, `CalendarService.qml`, `gcal.py` (Google Calendar iCal, recurrencias, caché, historial de notificaciones) |
| Monitor del sistema: CPU/RAM/GPU/temperaturas/discos, historial 50–250 puntos, zoom, intervalo configurable, hostname/OS/logo, pausa al ocultar y pausa al hover | `services/SystemResources.qml`, `widgets/dashboard/metrics/MetricsTab.qml`, `backend/pkg/svc/systemmonitor/*` | **PARCIAL** | `SystemMonitorPanel.qml` + `ResourceMonitorService.qml` (CPU, RAM, GPU, swap, red, temp; historial 120; toggles de anillos en barra; modelo CPU). Faltan discos, hostname/OS, zoom/intervalo y pausa del sondeo. |
| Reproductor MPRIS: selección de jugador, controles, volumen, shuffle/loop, posición | `services/MprisController.qml`, `widgets/dashboard/widgets/FullPlayer.qml`, `bar/MediaChip.qml` | **YA EXISTE (superior)** | `MusicPanel.qml`, `DockMenu`, `MediaChip.qml`, `LyricsService.qml` (letras sincronizadas), `Spectrum.qml`, `DesktopVisualizer.qml`, `MareaVisualizer.qml`. |
| Actualizaciones de la shell: cache de última comprobación, notificación | `services/UpdateService.qml`, `UpdateChip`/`Clock` | **YA EXISTE** | `UpdateChip.qml`, `UpdateStatus`, `integration/bin/caparazon-update*.sh`, tarjeta Shell en `ShellConfigPanel.qml`. |

### 3.8 Temas, presets, wallpapers, IA, tmux y mods

| Función de Ambxst | Evidencia en Ambxst | Estado en Caparazón | Evidencia en Caparazón |
|---|---|---|---|
| Tema con paleta dinámica, OLED/light, gradientes/halftone, generadores de temas para terminales/GTK/Qt/Discord (`*Generator.qml`) | `modules/theme/*`, `config/defaults/theme.js` | **PARCIAL / YA EXISTE** (Caparazón tiene matugen + 5 estilos + app-theme) | `theme/*`, `integration/theme/*`, `ShellConfigPanel.qml`, `caparazon-wm app-theme` |
| Presets oficiales y de usuario: copiar archivos de config seleccionados (`bar.js`, `dock.js`, `theme.js`, etc.), renombrar/actualizar/borrar, autor/URL, CLI `preset` | `services/PresetsService.qml`, `widgets/presets/PresetsTab.qml`, `backend/pkg/svc/preset/service.go`, `assets/presets/*` | **NO EXISTE** (solo estilos de paleta predefinidos + ciclo rápido) | `ShellConfigPanel.qml` (`styleRows`, `StyleCycle.js`) |
| Gestor de wallpapers: galería, miniaturas, filtros, video wallpaper, extracción de paleta/matugen, por monitor | `widgets/dashboard/wallpapers/*`, `services/WallpaperCommandService.qml`, `backend/pkg/svc/wallpaper` | **NO APLICA** | KDE Plasma/`plasma-apply-wallpaperimage` gestiona el fondo; Caparazón ya deriva la paleta con matugen/accent-theme. |
| Asistente IA multi-proveedor (OpenAI, Gemini, Anthropic, Mistral, Groq, Ollama, MiniMax), streaming, historial en JSON, sidebar, comando de shell con aprobación | `services/Ai.qml` (~1100 líneas), `modules/sidebar/AssistantSidebar.qml`, `ai/strategies/*`, `services/KeyStore.qml`, `widgets/config/AiPanel.qml` | **NO EXISTE** | Alto esfuerzo, requiere claves/red, modelo de seguridad; no parece prioridad para SteamOS/ROG Ally. |
| Gestor de sesiones tmux | `widgets/dashboard/tmux/TmuxTab.qml` (~2250 líneas) | **NO APLICA / NO PRIORITARIO** | Uso de escritorio avanzado; no encaja con el objetivo handheld. |
| Gestor de mods con manifiesto/parches/permisos/rollback/actualizaciones | `docs/mods/README.md`, `backend/pkg/mods/*`, `services/ModsService.qml` | **NO APLICA** | Innecesario en el modelo de Caparazón. |
| Selector de layout/ventanas (dwindle/master/scrolling), overview/workspaces, config de compositor, editor de keybinds, lockscreen PAM, iconos de escritorio, esquinas redondeadas, marcos de pantalla, notch | `bar/LayoutSelector*`, `widgets/overview/*`, `services/CompositorConfig.qml`, `BindsPanel.qml`, `modules/lockscreen/*`, `modules/desktop/*`, `modules/corners/*`, `modules/frame/*`, `modules/notch/*` | **NO APLICA** | KWin/Plasma aportan compositor, escritorios, bloqueo, atajos globales y fondo; Caparazón ya tiene barra, dock y menús propios. |

### 3.9 Integración, estado, IPC y otros servicios

| Función de Ambxst | Evidencia en Ambxst | Estado en Caparazón | Evidencia en Caparazón |
|---|---|---|---|
| Persistencia de estado de sesión en JSON (`StateService`): último jugador MPRIS, protección de volumen, sync de brillo, intervalo/zoom de métricas, pestañas | `services/StateService.qml`, `backend/pkg/svc/states` | **PARCIAL** | `PanelSettings`, `MusicSettings`, `meters.json`; falta persistir DND/Despierto/Modo juego. |
| IPC/atajos: daemon JSON-RPC + FIFO de comandos (`launcher`, `clipboard`, `emoji`, `dashboard`, `screenshot`, `screenrecord`, `powermenu`, `notify`, etc.) | `services/GlobalShortcuts.qml`, `backend/pkg/ipc/*`, `backend/cmd/ambxst` | **PARCIAL** | `caparazon-shell-ipc.sh` solo expone `menu`, `menu2`, `power` con abrir/cerrar/alternar. |
| Gestión de suspensión/wake y pausa de suscripciones | `services/SuspendManager.qml`, `backend/pkg/svc/sleep/service.go` | **NO EXISTE** | Ver §3.3. |
| Recarga en caliente de temas/acento | `modules/theme/Colors.qml` (lee `colors.json`) | **YA EXISTE** | `theme/Theme.qml`, watcher de tema de iconos, recarga de paleta de matugen. |
| Sonidos de eventos del sistema | No equivalente | **YA EXISTE** | `scripts/playsound.sh` + `sound.json` (temas de sonido KDE). |
| Configuración validada con defaults y migración | `config/ConfigValidator.js`, `config/defaults/*.js` | **PARCIAL** | Archivos JSON con defaults en QML/scripts. |

---

## 4. Matriz resumen de estados

| Estado | Dominios/funciones |
|---|---|
| **YA EXISTE** | Barra/dock/menús, servidor de notificaciones D-Bus y sonidos, emoji, calculadora, lanzador con ámbitos, calendario Google, música/letras/visualizador, monitor básico, tema dinámico, perfil energético (SteamOS/Plasma/ppd), brillo, luz nocturna, perfil energético, captura y grabación base, actualización, temas KDE, «Despierto», portapapeles de texto, WiFi/BT básicos, clima actual+7 días. |
| **PARCIAL** | Notificaciones (solo chip, sin acciones/agrupación/persistencia), historial y DND, portapapeles (solo texto, sin fijar/alias/imágenes), configuración rápida (WiFi sin contraseña, BT sin olvidar, sin mezclador por app), batería (umbral fijo, sin tiempo restante ni acciones), monitor (sin pausa al ocultar), clima (sin ciudad/amanecer/viento), captura/grabación (sin acciones post-evento), IPC (pocos comandos), persistencia de estado (DND/Despierto no persisten). |
| **NO EXISTE** | Toasts overlay independientes de la barra, acciones de notificación, historial persistente, notas, mezclador por app, protección auditiva, EasyEffects, Modo juego, hooks de suspensión/reanudación, OCR, QR, selector de color, Pomodoro, espejo de cámara, presets/escenas, asistente IA, tmux. |
| **NO APLICA** | Lockscreen PAM/WlSessionLock, overview/Mission Control, layouts/workspaces/reglas de ventana, ajustes de compositor (blur/sombras/bordes), editor de keybinds, iconos de escritorio, gestor de wallpapers/video, esquinas/marcos/notch, mods, generadores de tema externos, idle listeners propios, backend Go/axctl. |

---

## 5. Oportunidades priorizadas (accionables)

### P0 — Toasts de notificación independientes de la barra + acciones + historial persistente

**Por qué es la prioridad #1:** la barra y el dock de Caparazón se auto-ocultan
por diseño. Hoy una notificación solo se ve como chip dentro de la barra; si la
barra está oculta (o la pantalla está en modo limpio), el usuario solo oye el
sonido y pierde el aviso. Además no se pueden atender acciones de apps
(responder, abrir, archivar, etc.) ni recuperar avisos tras recargar la shell.

**Qué tomar de Ambxst (patrón, no código):**

- `NotificationPopup.qml`: `PanelWindow` overlay independiente, esquina
  superior derecha, ancho ~350 px, capa `WlrLayer.Overlay`, `exclusionMode:
  Ignore`, máscara `Region` limitada al contenido, sin foco de teclado.
- `NotificationDelegate.qml` / `NotificationGroup.qml`: agrupación por app y
  por resumen (máximo 5 visibles), urgencia crítica resaltada, botones de
  acción, pausa del temporizador al hover, descarte con clic central/arrastre,
  contador de grupo y expandir/contraer.
- `Notifications.qml`: modelo único con `popup`/historial, `replaceKey`,
  prioridad de historial, DND (`silent`), pausa/reanudación de timers, acciones
  locales y acciones del bus; `NotificationHistory.qml`: historial agrupado,
  toggle DND, limpieza en cascada.
- `notification_utils.js`: tiempo relativo y limpieza de bodies de navegadores
  Chromium (quitar primer bloque `<a ...>`).
- `Screenshot.qml`/`ScreenRecorder.qml`: notificaciones con acciones «Abrir» y
  «Abrir carpeta».

**Diseño propuesto para Caparazón:**

1. Crear un servicio/almacén central (p. ej. `modules/notifications/NotificationCenter.qml`
   o extender `shell.qml`) que sea la única fuente para:
   - notificaciones activas/popup (referencia viva a la notificación de
     `NotificationServer`, para poder invocar acciones);
   - historial persistente en JSON bajo `~/.config/caparazon-shell/` o
     `~/.cache/caparazon/` (con `FileView`/`JsonAdapter` o helper Python si se
     respeta «QML no escribe ficheros»), máx. ~50–100 entradas, deduplicación
     por `replaceKey` (app + resumen si no viene) y prioridad de urgencia;
   - estado DND persistente (compartido con Configs rápidas/Calendario);
   - API interna `notify({summary, body, appName, appIcon, urgency,
     expireTimeout, replaceKey, actions})` para avisos propios (batería,
     captura, grabación, herramientas futuras).
2. Eliminar de `shell.qml` el `dismiss()` de todas las notificaciones anteriores
   al llegar una nueva; mantener `notification.tracked = true` mientras esté en
   toast o en el historial y cerrar solo al expirar/descartar. Mantener el
   sonido actual (`playEventSound`) condicionado a DND y volumen.
3. Nueva ventana de toast (`modules/notifications/ToastWindow.qml`): `PanelWindow`
   overlay en esquina superior derecha (adaptar a orientación/posición de barra
   si se quiere), `visible` solo con toasts activos, margen seguro respecto a
   barra/dock; `Region` para no bloquear clics fuera de las tarjetas; sin
   `QtQuick.Controls` (usar `Rectangle`, `Text`, `MouseArea`, `HoverHandler`
   y tokens de `theme/Theme.qml`; respetar DESIGN: superficies del tema, sin
   transparencias nuevas; la sombra/glow salen de `Theme.qml`).
4. Táctil/handheld: botones de acción de **44–48 px** de alto (Ambxst usa 32;
   subir para dedos), deslizar hacia arriba/abajo para descartar, pulsación
   larga o toque para expandir grupo y pausar el temporizador (equivalente al
   hover en ratón), texto de cuerpo máximo 3–4 líneas con elipsis, icono 48 px.
   Evitar que el toast capture foco de teclado.
5. Acciones: leer `notification.actions` de Quickshell (`identifier`, `label`),
   guardar la notificación viva y llamar a la acción correspondiente; para
   notificaciones internas, ejecutar handlers locales. Verificar la API exacta
   de la versión de Quickshell instalada (0.3+) antes de implementar.
6. Historial en `NotificationHistory.qml`: agrupar por app, mostrar urgencia y
   si es crítico, botón DND persistente, limpiar todo, mostrar 5 por grupo con
   «Ver más», y conservar la apertura de la app (`openNotificationApp`). El chip
   de la barra (`NotificationChip.qml`) puede seguir existiendo (útil cuando la
   barra está visible) pero debe consumir el mismo modelo central y no tener un
   temporizador propio que compita: el cierre lo decide el centro.
7. Ajustes/Configs: umbral de batería y persistencia de DND; opcionalmente
   toggles «toasts activos», «pausar al pasar el cursor», duración.

**Archivos de Caparazón a tocar:**
`shell.qml` (NotificationServer, carga del centro/toast, historial),
`modules/notifications/` (nuevo: `NotificationCenter.qml`, `ToastWindow.qml`,
`ToastCard.qml`, `ToastActions.qml`, `notification_utils.js`),
`modules/bar/NotificationChip.qml`, `modules/bar/Bar.qml` (si se mantiene chip),
`modules/secondmenu/NotificationHistory.qml`, `modules/secondmenu/CalendarPanel.qml`
(si cambia el contrato del modelo), `modules/secondmenu/QuickSettingsPanel.qml`
(DND/estado rápido), `modules/bar/BatteryAlertService.qml`, `modules/bar/Clock.qml`
(o migrar sus toasts de captura/grabación al centro global), tests nuevos
(`tests/test_notifications_*`).

**Dependencias:** ninguna nueva (Quickshell `Notifications`, `FileView`/`JsonAdapter`/
Python ya disponible). Sin root.

**Riesgos:** no robar foco; no duplicar notificaciones al recargar
(`keepOnReload: true`); múltiples pantallas (elegir pantalla activa/principal,
p. ej. `ShellLayout.primaryScreen`, en lugar de `screens[0]` como Ambxst);
ciclo de vida de objetos de notificación en Quickshell; que `notify-send -A` o
acciones de apps externas no funcionen si no se conserva la instancia viva;
respetar el estilo Material 3 y la regla de no usar `QtQuick.Controls`.

**Esfuerzo estimado:** medio (2–4 días de trabajo bien acotado). Impacto: muy alto.

---

### P1 — Configs rápidas más completas (WiFi con contraseña, BT olvidar, mezclador por app, protección auditiva, persistencia)

**Qué aporta Ambxst y por qué:**

- **WiFi con contraseña y gestión:** `WifiNetworkItem.qml` + `network/service.go`
  (nmcli) permiten conectar a redes nuevas pidiendo contraseña, desconectar y
  abrir `nm-connection-editor`. Caparazón hoy llama `network.connect()` sin
  pedir credenciales, por lo que redes nuevas con contraseña probablemente
  fallen; además no hay «olvidar».
  - Implementación: investigar si Quickshell Networking de la versión instalada
    expone el secreto/agente (p. ej. propiedad del objeto `Network` o método
    `connect(psk)`) y, si no, añadir subcomando en `caparazon-wm` que use
    `nmcli` (presente en SteamOS/Plasma, sin root) para conectar/olvidar;
    añadir `TextInput` con `passwordMode` al `WifiNetworkMenu.qml` (patrón visual
    de Caparazón, sin `QtQuick.Controls` si no se usa en ese panel; se puede usar
    `TextInput` de QtQuick). No hacer eco de la contraseña en logs.
- **Bluetooth olvidar/emparejar:** `BluetoothDeviceItem.qml` ofrece batería,
  conectar/desconectar y «Forget». Añadir acción de pulsación larga o botón
  secundario en `BluetoothDeviceMenu.qml` para olvidar dispositivo
  (`device.forget()` si Quickshell lo expone, o `bluetoothctl remove` vía
  helper) y mostrar estado de emparejamiento. Bajo esfuerzo.
- **Mezclador por aplicación:** `Audio.qml` (`appNodes`, `outputAppNodes`,
  `inputAppNodes`) y `AudioMixerPanel.qml` listan streams de PipeWire con slider
  y mute por app. Caparazón ya usa `Pipewire` en `QuickSettingsPanel.qml`;
  añadir una sección/desplegable «Aplicaciones» en `AudioDeviceMenu.qml` o en
  `QuickSettingsPanel` filtrando `Pipewire.nodes` con `node.isStream &&
  node.audio`, nombre en `node.properties["application.name"]`, slider y mute.
  También se puede integrar en Configs > Música o Audio. Esfuerzo medio.
- **Protección auditiva («ear-bang»):** `Audio.qml` limita saltos de volumen
  > 15 % y lo persiste. En Caparazón aplicarlo a rueda/teclas y saltos bruscos
  de sliders (con cuidado: en arrastre continuo hay que permitir seguir al dedo;
  limitar el delta por evento o aplicar solo en cambios no arrastrados), con
  aviso/indicador opcional. Muy útil con auriculares en ROG Ally. Bajo esfuerzo.
- **Persistir DND y «Despierto»:** Ambxst persiste cafeína y DND. En Caparazón
  `quickState` vive solo en memoria en `shell.qml`; guardarlo en un JSON de
  estado (`~/.config/caparazon-shell/quickstate.json` o incluir DND en
  `sound.json`/ajustes) y restaurarlo al arrancar. Bajo esfuerzo.
- **EasyEffects (opcional):** `EasyEffectsService.qml` detecta disponibilidad,
  bypass, presets de salida/entrada. En el host está como Flatpak
  (`com.github.wwmm.easyeffects`), no como binario en PATH: habría que invocar
  `flatpak run --command=easyeffects com.github.wwmm.easyeffects ...` o
  comprobar el export del Flatpak. Añadir tile en Configs rápidas/Configs con
  bypass y lista de presets solo si está instalado; si no, ocultar. Esfuerzo
  medio, valor medio (depende de que el usuario use EasyEffects).

**Archivos:** `modules/secondmenu/QuickSettingsPanel.qml`,
`WifiNetworkMenu.qml`, `WifiNetworks.js`, `BluetoothDeviceMenu.qml`,
`BluetoothDevice.js`, `AudioDeviceMenu.qml`, `shell.qml` (quickState
persistente), quizá `modules/secondmenu/ShellConfigPanel.qml` (toggle
protección/EasyEffects), `integration/bin/caparazon-wm.py` (subcomandos
wifi/bt si hace falta), tests.

**Dependencias:** `nmcli`/NetworkManager y BlueZ (ya en Plasma/SteamOS), PipeWire
(ya usado), `flatpak` para EasyEffects. Sin root.

---

### P1 — Suspensión/reanudación (SteamOS) + Modo juego/rendimiento

**Qué tomar de Ambxst:**

- `backend/pkg/svc/sleep/service.go` escucha en el bus de sistema
  `org.freedesktop.login1.Manager.PrepareForSleep` y `Session.Lock`; emite
  `SUSPEND`/`WAKE`/`LOCK`.
- `SuspendManager.qml` expone `preparingForSleep`/`wakingUp`, marca
  `wakeReady` 3 s después de despertar para no lanzar componentes pesados de
  golpe; `ClipboardService`, `NetworkService`, `BluetoothService`,
  `WeatherService`, `Brightness`, `SystemResources` pausan/reactivan sus
  watchers o refrescan al despertar.
- `GameModeClient` + `CompositorConfig`: estado persistente que reduce
  animaciones y desactiva blur/sombras del compositor; pausa wallpapers en
  fullscreen; `SystemResources` solo se suscribe mientras su pestaña está
  abierta.

**Diseño para Caparazón (sin tocar KDE):**

1. Nuevo `modules/system/SuspendService.qml` (o en `shell.qml`): proceso
   `gdbus monitor --system --dest org.freedesktop.login1 --object-path
   /org/freedesktop/login1` o `dbus-monitor` filtrando `PrepareForSleep`
   (evitar depender de `python3-gi` si no hace falta; `gdbus` está en el host).
   Al suspender: detener `ResourceMonitorService` (sampler), pausar
   `ActiveWindowService`/`WorkspacesService`/`ClipboardHistoryService` si es
   posible, detener temporizadores de clima/calendario y visualizador; al
   despertar: esperar 2–3 s, reanudar sampler, refrescar clima, calendario,
   perfil energético, brillo/luz nocturna y estado de red/BT (Quickshell
   actualiza UPower/red/BT por D-Bus; forzar consultas de `caparazon-wm`
   `brightness`/`nightlight`/`power-profile`).
   No bloquear sesión ni apagar pantalla: eso ya lo hace KDE/SteamOS.
2. **Pausa por visibilidad:** `ResourceMonitorService.qml` puede exponer un
   método `setActive(bool)` y un contador de consumidores (barra visible, panel
   Monitor abierto, Configs rápido abierto). Si la barra está auto-oculta y no
   hay panel abierto, el sampler puede detenerse o bajar a 1 muestra/5 s; al
   revelar barra/menú se reanuda. Mantener el historial al reanudar. Verificar
   que los anillos de la barra se actualicen al mostrarse (pedir una muestra
   inmediata). Alternativa más simple: al suspender parar y al despertar
   reiniciar; la pausa por ocultado es una mejora posterior.
3. **Modo juego/rendimiento:** flag persistente (p. ej. en `ShellConfigPanel`,
   guardado en JSON) y tile en `QuickSettingsPanel`. Con el flag activo:
   desactivar `DesktopVisualizer`, pausar `Spectrum`/espectro de música, acortar
   animaciones (`Theme.dur`/duraciones de menús), ocultar toasts no críticos o
   reducir su duración, pausar sampler de recursos a intervalo lento, no
   actualizar el clima si no está visible. **No** tocar efectos de KWin
   globalmente (blur/sombras) para no alterar el escritorio ni requerir
   reiniciar KWin; a lo sumo ofrecer un aviso. En SteamOS el modo juego de
   Steam ya es otra sesión; este modo sirve para «Modo escritorio» en ROG Ally
   con juegos en ventana/fullscreen.
4. **Verificación en SteamOS:** comprobar en el host que
   `gdbus monitor` recibe `PrepareForSleep` en la sesión de usuario (suele
   requerir permisos de lectura de signals, disponibles para el usuario).

**Archivos:** `shell.qml`, nuevo `modules/system/SuspendService.qml` (o
`modules/bar/SuspendService.qml`), `modules/bar/ResourceMonitorService.qml`,
`modules/bar/resource-monitor.sh`, `modules/music/DesktopVisualizer.qml`,
`modules/music/MusicSettings.qml`, `modules/secondmenu/QuickSettingsPanel.qml`,
`modules/secondmenu/ShellConfigPanel.qml`, `modules/secondmenu/SecondMenu.qml`
(propagar estado), tests.

**Dependencias:** `gdbus`/`dbus-monitor`/`loginctl` (presentes), sin root.

**Esfuerzo:** bajo-medio. **Impacto:** alto en portátil/ROG Ally (batería y
estabilidad tras suspender).

---

### P1 — Batería y energía con más información y acciones

- **Umbral configurable:** llevar `batteryLowThreshold` (11–50, defecto 20) a un
  JSON de configuración de Caparazón y a `BatteryAlertService.qml`; añadir
  control en `ShellConfigPanel.qml` (por ejemplo en tarjeta «Shell» o nueva
  tarjeta «Sistema»). Mantener crítico fijo a 10 %.
- **Acciones en aviso de batería:** cuando exista el centro de toasts/acciones,
  sustituir `notify-send` por la API interna con acciones «Ahorro» (ejecuta
  `caparazon-wm power-profile --set power-saver` si está disponible) e
  «Ignorar»; urgencia crítica en el 10 %, `expireTimeout` 10 s, `replaceKey`
  para no duplicar. Alternativa provisional: `notify-send -A` y capturar la
  acción con un `Process` (menos limpio).
- **Tiempo restante/carga:** leer `UPower.displayDevice.timeToEmpty` y
  `timeToFull` (Quickshell UPower) y mostrarlos en un tooltip/popup del
  indicador de batería o en la tarjeta héroe de Configs rápidas (Ambxst muestra
  estado, tiempo y porcentaje y botones de perfil). Mantener clic en
  `BatteryIndicator` abriendo Configs rápidas y añadir un popup o integrarlo en
  la tarjeta de energía existente. Bajo esfuerzo.
- **Persistencia/rebote de alertas:** guardar el último umbral avisado por
  sesión (si se recarga con 15 %, evitar spam inmediato o rearmar de forma
  controlada) y rearmar al enchufar cargador (ya hace).
- **Botón «Suspender» en `PowerMenu.qml`:** Ambxst incluye suspender/hibernar.
  Caparazón tiene bloquear/cerrar sesión/apagar/reiniciar; añadir «Suspender»
  con `systemctl suspend` (comprobar en SteamOS; `loginctl suspend` como
  alternativa) con el mismo tratamiento de despedida. Bajo esfuerzo.

**Archivos:** `modules/bar/BatteryAlertService.qml`,
`modules/bar/BatteryIndicator.qml`, `modules/secondmenu/QuickSettingsPanel.qml`,
`modules/secondmenu/ShellConfigPanel.qml`, `modules/bar/PowerMenu.qml`,
`shell.qml`, tests.

---

### P1 — Portapapeles enriquecido

**Qué aporta Ambxst:** historial persistente con imágenes y archivos, fijar
elementos, alias, reordenar, borrar, búsqueda en contenido completo, vista
previa y limpieza de selección. Caparazón ya tiene una base sólida (búsqueda,
deduplicación, limpieza, miniaturas para rutas de imagen), pero pierde
imágenes/archivos copiados y no permite fijar ni aliasar.

**Diseño escalonado para Caparazón:**

1. **Watcher con MIME:** `modules/appmenu/clipboard-watch.py` hoy lee solo texto
   (`wl-paste --watch`). Añadir captura de imágenes (p. ej. `wl-paste --type
   image/png --watch` o un watcher/polling de `wl-paste --list-types`) que
   guarde PNG/JPEG/WebP en `~/.cache/caparazon/clipboard-images/<hash>.<ext>`
   con límite de tamaño (p. ej. 8–16 MB) y cree entrada
   `{kind:"image", path, mime, ts, pinned:false, alias:""}`. Para archivos,
   detectar `text/uri-list`. Mantener entradas de texto actuales compatibles.
2. **Modelo y UI:** extender `ClipboardHistoryService.qml` para exponer
   `kind`, `path`, `mime`, `pinned`, `alias`; en `AppMenu.qml` vista
   Portapapeles: chip de fijado, acciones fijar/alias/borrar (reutilizar el
   patrón de menú flotante ya existente), limpiar selección actual y copiar
   imágenes con `wl-copy --type image/png < archivo` vía `Process` (wl-copy ya
   está en `~/.local/bin`), o texto con `Quickshell.clipboardText`.
3. **Límites/privacidad:** fijados sin límite práctico (o 200), no fijados 50,
   borrar imágenes huérfanas, opción de limpiar todo; no hace falta SQLite
   cifrado ni FTS5 de Ambxst: JSON + filtro en Python/QML es suficiente y más
   ligero.
4. **Opcional (más adelante):** previsualización de enlaces (título/favicon)
   mediante script curl cacheado, como `linkpreview` de Ambxst; posponer por
   privacidad/red.

**Archivos:** `modules/appmenu/clipboard-watch.py`,
`modules/appmenu/ClipboardHistoryService.qml`, `modules/appmenu/AppMenu.qml`,
tests de Python/QML. **Dependencias:** `wl-paste`/`wl-copy` (presentes), sin
root. **Esfuerzo:** medio.

---

### P2 — Notas rápidas Markdown

**Qué aporta Ambxst:** `NotesTab.qml` (editor HTML/Markdown, índice, búsqueda,
títulos, crear/borrar/renombrar, orden). Es una funcionalidad ausente en
Caparazón y útil para notas rápidas en escritorio/handheld.

**Propuesta ligera (no portar las 3500 líneas):**

- Nueva categoría «Notas» en `SecondMenu.qml` (junto a Configs rápidas,
  Calendario, Música, Monitor, Configs) o botón en el menú de aplicaciones.
  Preferible en el menú secundario con `ConfigCard`/tema actual, o en el menú
  central como cuarto modo si se quiere invocar rápido.
- Editor Markdown/plain simple con `TextEdit` o `TextArea` (QtQuick básico; no
  `QtQuick.Controls` si se mantiene la regla de DESIGN), vista previa opcional
  mínima o solo edición de texto; lista con búsqueda por título, crear, borrar,
  renombrar, ordenar por fecha.
- Almacenamiento `~/.local/share/caparazon/notes/*.md` + `index.json` con UUID.
  **Convención de Caparazón:** evitar que QML escriba ficheros directamente;
  crear `scripts/notes.py` (o subcomandos `notes` en `caparazon-wm`) y llamarlo
  con `Process`/`StdioCollector`, dejando QML como vista.
- Guardado automático con debounce, tamaño máximo y nombres saneados.
- Fase 2: prefijo/atajo para «nueva nota» e IPC `caparazon-shell-ipc ... notas`
  (extender `GlobalShortcuts.qml`/IPC, ver P2 IPC).

**Archivos:** `modules/secondmenu/SecondMenu.qml`, nuevo
`modules/secondmenu/NotesPanel.qml`, `scripts/notes.py` (o
`integration/bin/caparazon-wm.py`), `modules/secondmenu/ShellConfigPanel.qml`
(opcional), tests. **Esfuerzo:** medio. **Dependencias:** python3 (ya está).

---

### P2 — Presets/escenas de configuración

**Qué aporta Ambxst:** `PresetsService.qml` + `PresetsTab.qml` + backend:
guardan copias de los JSON de configuración seleccionados (bar, dock, theme,
workspaces, etc.), tienen presets oficiales incluidos, permiten renombrar,
actualizar, borrar y muestran autor; se aplican desde UI o CLI.

**Propuesta para Caparazón:**

- Directorio `~/.config/caparazon-shell/presets/<nombre>/` con archivos JSON
  elegidos: estilo/paleta (`style.json`), configuración de barra/dock/escala
  (el archivo que use `PanelSettings`/`ShellConfigPanel`), `sound.json`,
  ajustes de `MusicSettings`, `meters.json`, quizá `quickstate.json` (DND).
  Excluir datos de máquina (clima/calendario, `weather.json`, credenciales,
  rutas de monitores si no son portables).
- Helper Python (mismo patrón que notas) para listar/guardar/aplicar/renombrar/
  borrar; aplicar recarga en caliente (los `FileView`/`watchChanges` existentes
  ya recargan muchos archivos; para los que no, reiniciar la shell o notificar
  recarga).
- UI: nueva tarjeta «Perfiles» en `ShellConfigPanel.qml` con lista, botón
  «Guardar actual», «Aplicar», «Actualizar», «Renombrar», «Borrar»; incluir 2–3
  presets integrados útiles («Compacto táctil», «Escritorio», «Ahorro») si se
  pueden validar sin romper configuraciones existentes. Cuidado con
  `ThemeStyle.setAutoStyle`: al aplicar un preset de estilo fijar el mismo
  mecanismo que usa la UI actual.
- CLI opcional: subcomando `caparazon-wm preset list|apply|save` o en
  `caparazon-shell-ipc`.

**Archivos:** `modules/secondmenu/ShellConfigPanel.qml`, nuevo
`scripts/presets.py` o subcomando en `caparazon-wm.py`, `secondmenu/SegmentedChoice`/
`ConfigCard` ya existentes, tests. **Esfuerzo:** medio (bajo si solo guarda y
aplica los JSON actuales). **Dependencias:** python3.

---

### P2 — Herramientas de captura: notificaciones con acciones + OCR (y QR/color picker como opcionales)

1. **Acciones post-captura/grabación (bajo, alto valor):** aprovechar el centro
   de toasts del P0. Al terminar `caparazon-wm screenshot`/`record`, lanzar
   notificación interna con acciones «Abrir» (`caparazon-wm open <ruta>`),
   «Abrir carpeta» (`xdg-open <carpeta>`) y opcionalmente «Copiar ruta»; en
   `Clock.qml` puede mantenerse el toast inline o migrarse. `caparazon-wm
   screenshot` ya imprime JSON con `path`; `record` ya tiene estado con
   `lastPath`/ruta en `QuickSettingsPanel` (verificar contrato). En `Clock.qml`
   ya hay `toastPath` clicable; globalizarlo da historial y acciones táctiles
   grandes.
2. **OCR (medio, valor medio):** usar `spectacle -b -n -r -o <tmp.png>` para
   selección de región (ya instalado, funciona en KWin) y `tesseract <tmp.png>
   stdout -l spa+eng` (tesseract está en `/usr/bin/tesseract`; comprobar
   `tesseract --list-langs` en el host para packs `spa`/`eng`). Añadir
   subcomando `caparazon-wm ocr` que haga captura + OCR + copia a portapapeles
   (`wl-copy` o devolver texto para que QML use `Quickshell.clipboardText`) y
   devuelva JSON; en QML mostrar resultado en toast con acciones «Copiar»/«Ver»
   o al menos copiar automáticamente. Tile en Configs rápidas/Configs
   («Utilidades») y opción de idiomas en Configs. Evitar bloquear el hilo de UI;
   usar `Process` asíncrono. Dependencia: `spectacle` y `tesseract` (ambos
   presentes en el host); sin root. Si faltan packs de idioma, detectar y avisar.
3. **QR/códigos de barras (medio-alto, depende de dependencia):** el host no
   tiene `zbarimg`. Opciones sin root: (a) pedir al usuario instalar un Flatpak
   con decodificador o usar Python + biblioteca pura si se empaqueta; (b) usar
   `zbarimg` si aparece en el sistema; (c) posponer. El patrón de Ambxst
   (`ocr.barcode`, copiar resultado, notificar) es bueno, pero la dependencia
   no está garantizada en SteamOS. Marcar como opcional.
4. **Selector de color (alto/rediseño):** el enfoque de Ambxst (lupa layer-shell
   + `wlr-screencopy`) **no es portable a KWin**. Alternativa posible:
   capturar pantalla completa con Spectacle a un PNG temporal, mostrarlo en un
   overlay QML con lupa y permitir pulsar un píxel; calcular el color en QML o
   en Python (Pillow no está garantizado; se puede usar `QImage` desde un
   helper o Qt.py, o `convert`/ImageMagick si está). Es un desarrollo medio-alto
   con dependencias inciertas; no priorizar frente a P0/P1. Si se hace, seguir
   el patrón de notificación con acciones «Copiar HEX/RGB/HSV» de Ambxst
   (`cmds_colorpicker.go`), que encaja perfecto con el centro de toasts.
5. **Pomodoro (bajo-medio, valor bajo-medio):** añadir widget/menú en el reloj o
   tarjeta en Configs con tiempos trabajo/descanso configurables, iniciar/pausar/
   reiniciar, sonido con `scripts/playsound.sh`/`PlaySound` y notificación
   interna con acciones «Comprobar»/«Detener»; sin sincronización Spotify
   inicialmente. Bajo riesgo.
6. **Espejo de cámara (bajo, valor bajo):** `MirrorWindow.qml` usa QtMultimedia
   (`Camera`, `CaptureSession`, `VideoOutput`); se podría crear un overlay QML
   similar; comprobar que el módulo QtMultimedia esté disponible en Quickshell
   en SteamOS. No es prioridad.
7. **Google Lens/IA/tmux:** no priorizar.

---

### P3 — Pulidos pequeños de bajo coste (quick wins)

- **Formato de tiempo relativo y limpieza de bodies** de Ambxst
  (`notification_utils.js`): aplicarlo en el nuevo historial/toasts; en
  particular, quitar el bloque `<a ...>` inicial que meten Chrome/Edge/Brave en
  notificaciones web.
- **Agrupar por app con tope de 5 visibles** y mostrar «+N» / «Ver más».
- **Icono de app**: mantener fallback actual de `NotificationChip` y añadir
  imágenes adjuntas si el centro de toasts lo permite (`image` de la
  notificación; Quickshell `NotificationServer` tiene `imageSupported: true`).
- **Persistir estado de Configs rápidas** (DND, despierto, modo juego) y ojo con
  `keepOnReload` de notificaciones.
- **Umbral de batería configurable** y acciones (ver P1).
- **`PowerMenu`:** añadir «Suspender».
- **Monitor del sistema:** mostrar uso de disco y, si se implementa pausa por
  visibilidad, evitar sondeo continuo; añadir intervalo/zoom solo si se quiere.
- **Clima:** añadir búsqueda de ciudad, viento y amanecer/atardecer si se
  reutiliza el backend de `weather.sh` (bajo valor).
- **Portapapeles:** botón para limpiar la selección actual además del historial.
- **Táctil:** revisar que los tiles de Configs rápidas tengan áreas ≥44 px,
  soporte de pulsación larga para detalles/acciones y textos con elipsis.
- **IPC:** ampliar `caparazon-shell-ipc.sh`/IPC de Quickshell con comandos
  útiles (`nota`, `portapapeles`, `captura`, `dnd`, `modo-juego`) como en
  `GlobalShortcuts.qml` de Ambxst; útil para atajos y scripts.

---

## 6. Lo que NO conviene portar (o no aplica) y por qué

| Pieza de Ambxst | Motivo |
|---|---|
| Lockscreen `WlSessionLock` + PAM (`modules/lockscreen`, `ambxst-auth`) | KDE Plasma ya ofrece bloqueo de sesión con PAM; duplicarlo puede romper el bloqueo del sistema. |
| Overview/Mission Control, `LayoutSelector`, workspaces y scrolling layout | KWin/Plasma gestionan escritorios y efectos; Caparazón ya tiene pager de escritorios y niri-configs para niri. |
| `CompositorConfig`, `CompositorTomlWriter`, `BindsPanel`, editor de keybinds | Escritura de configuración de Hyprland/Niri/Mango; en KDE los atajos y efectos son de KDE. Además Caparazón ya tiene `caparazon-wm` para sus ajustes niri. |
| Wallpaper propio/video wallpaper y extracción de paleta | Plasma gestiona el fondo; Caparazón ya usa matugen/accent-theme para la paleta. |
| Desktop icons (`DesktopService`, `Desktop.qml`) | Plasma ya tiene escritorio/iconos; no es objetivo de la shell. |
| Screen corners/frame, notch/dynamic island, OSD propio | Estética/estructura de Ambxst; Caparazón tiene su propia barra flotante y diseño; KDE ya muestra OSD de volumen/brillo. |
| Mods manager (manifiestos, parches, permisos, rollback) | Modelo de distribución de Ambxst; complejidad alta y riesgo de romper la shell; no aporta al usuario objetivo. |
| Daemon Go + `axctl` + IPC JSON-RPC completo | Caparazón ya tiene `caparazon-wm.py` y servicios QML; añadir un daemon Go/`axctl` sería una reescritura de arquitectura. |
| Generadores de tema para terminales/GTK/Qt/Discord | Caparazón ya integra matugen/accent-theme y su propio app-theme; se puede valorar algún generador puntual, pero no es prioritario. |
| AI assistant (multi-proveedor, tool shell con aprobación) | Alto esfuerzo, gestión de API keys/red, superficie de seguridad; poco alineado con handheld/SteamOS. Si se quisiera, mejor como proyecto separado (p. ej. Ollama local) y no en esta fase. |
| tmux manager | Uso de terminal avanzado, no objetivo. |
| Idle listeners propios (bloqueo/suspensión por inactividad) | KDE/SteamOS ya lo hacen; solo tomar el hook de suspensión para pausar/reanudar la shell. |
| Backend de perfil energético ppd/TLP | Caparazón ya tiene un backend mejor adaptado (steamosctl/Solid/ppd) en `profile.sh`/`caparazon-wm`. |
| Nightlight con `wlsunset` / DPMS propio | Caparazón ya tiene luz nocturna vía `caparazon-wm` (KDE/KWin/wlsunset según caso). |
| i18n multiidioma | No es prioridad; Caparazón está en español. |

---

## 7. Dependencias y viabilidad en SteamOS / ROG Ally

Comprobación de solo lectura en el host (SteamOS, Plasma 6.7.3, sin instalar
nada):

| Herramienta | Estado en el host | Uso propuesto | Vía sin root |
|---|---|---|---|
| `tesseract` | `/usr/bin/tesseract` | OCR de región (Spectacle → tesseract) | Sí; comprobar packs de idioma (`tesseract --list-langs`). |
| `zbarimg` | No instalado | QR/códigos de barras | No garantizado; posponer o usar Flatpak/decodificador alternativo. |
| `spectacle` | `/usr/bin/spectacle` | Captura de región existente y OCR/color picker basado en captura | Sí. |
| `wl-paste` / `wl-copy` | `~/.local/bin/` | Portapapeles enriquecido y copiado de OCR/imágenes | Sí (ya es dependencia de Caparazón). |
| `gpu-screen-recorder` | No en PATH del host | Grabación (Caparazón ya lo usa vía Flatpak/instalación documentada) | Sí vía Flatpak; no es nuevo. |
| `easyeffects` | No en PATH; Flatpak `com.github.wwmm.easyeffects` instalado | Bypass/presets de audio | Sí, invocando Flatpak o wrapper; validar CLI. |
| `ddcutil` | `/usr/bin/ddcutil` | Brillo externo (ya usado) | Sí. |
| `brightnessctl` | No instalado | Brillo interno (Caparazón usa sysfs vía caparazon-wm) | No necesario. |
| `powerprofilesctl` | No instalado | Perfil energético (Caparazón usa `steamosctl`/Solid) | No necesario; no portar backend ppd de Ambxst. |
| `steamosctl` | `/usr/bin/steamosctl` | Perfil energético existente | Sí. |
| `gdbus` / `dbus-monitor` / `loginctl` / `systemd-inhibit` | Presentes | Suspend/reanudación, señales de logind | Sí. |
| `qdbus6` | Presente | Integraciones KDE puntuales (si hicieran falta) | Sí. |
| `matugen`, `python3`, `curl` | Presentes | Tema, helpers, clima | Sí. |
| `kscreen-doctor` | Presente | Pantallas/DPMS si alguna vez se necesita | Sí. |
| `/usr/bin/notify-send` | Presente | Avisos actuales de batería (migrar a API interna con acciones) | Sí. |

Notas de viabilidad:

- **SteamOS tiene raíz inmutable**: todo lo propuesto vive en
  `~/.config`, `~/.cache`, `~/.local/share`, scripts del repo y Flatpak/CLI
  existentes. No se necesita `rpm-ostree`/`pacman` ni root.
- **KDE/Plasma**: usar Quickshell Services ya disponibles (`Notifications`,
  `UPower`, `Pipewire`, `Networking`, `Bluetooth`, `Mpris`, `UPower`,
  `IdleInhibitor`) y `caparazon-wm` para lo demás; evitar protocolos
  `wlr-screencopy`/`wlr-data-control` propios de Ambxst.
- **Multi-monitor y auto-ocultado**: la ventana de toast debe ser overlay
  independiente y no depender de que la barra esté mapeada/visible; Caparazón ya
  tiene `ShellLayout.primaryScreen` y patrón de `PanelWindow` overlay en
  `SecondMenu.qml`/`PowerMenu.qml` que se puede reutilizar.
- **Tema y DESIGN.md**: los componentes nuevos deben usar `theme/Theme.qml`
  (colores opacos, radios, tipografía, sombras/glow de Theme), `Rectangle`/`Text`/
  `MouseArea`/`HoverHandler`/`Flickable`, sin `QtQuick.Controls` salvo donde ya
  se use puntualmente (los paneles actuales usan QtQuick básico). Respetar
  alturas táctiles (44–48 px en acciones de toast, tiles y listas).
- **Licencia**: Ambxst es AGPL-3.0; Caparazón es GPL-3.0. No pegar código;
  reimplementar con los patrones descritos y, si se reutiliza alguna idea muy
  concreta, documentar inspiración sin copia literal.

---

## 8. Mapa rápido de referencias

### Ambxst (`/tmp/opencode/ambxst`)

- Notificaciones: `modules/services/Notifications.qml`,
  `modules/notifications/*`, `modules/widgets/dashboard/widgets/NotificationHistory.qml`,
  `backend/pkg/svc/notify/notify.go`.
- Ajustes rápidos/dashboard: `modules/widgets/dashboard/Dashboard.qml`,
  `widgets/dashboard/widgets/QuickControls.qml`,
  `widgets/dashboard/controls/{WifiPanel,WifiNetworkItem,BluetoothPanel,BluetoothDeviceItem,AudioMixerPanel,EasyEffectsPanel,ColorPickerView,SettingsIndex}.qml`,
  `modules/services/{Audio,NetworkService,BluetoothService,EasyEffectsService}.qml`.
- Batería/energía/suspensión: `modules/services/{Battery,PowerProfileClient,SuspendManager,IdleService,GameModeClient,CaffeineClient,SystemResources}.qml`,
  `modules/bar/{BatteryIndicator,PowerProfileSelector}.qml`,
  `backend/pkg/svc/{powerprofile,caffeine,gamemode,sleep,systemmonitor}/`.
- Portapapeles: `modules/services/ClipboardService.qml`,
  `widgets/dashboard/clipboard/*`, `backend/pkg/svc/clipboard/*`,
  `backend/pkg/svc/linkpreview/service.go`.
- Notas: `widgets/dashboard/notes/NotesTab.qml`, `notes_utils.js`.
- Herramientas: `modules/widgets/tools/ToolsMenu.qml`,
  `modules/tools/{MirrorWindow,ScreenshotTool,ScreenrecordTool}.qml`,
  `modules/services/{Screenshot,ScreenRecorder}.qml`,
  `backend/pkg/svc/{ocr,recorder}/`, `backend/cmd/ambxst/cmds_colorpicker.go`,
  `backend/internal/colorpicker/*`, `scripts/google_lens.sh`.
- Presets/temas: `modules/services/PresetsService.qml`,
  `widgets/presets/PresetsTab.qml`, `backend/pkg/svc/preset/service.go`,
  `assets/presets/*`, `modules/theme/*`.
- IA/tmux/mods: `modules/services/Ai.qml`, `modules/sidebar/*`,
  `widgets/dashboard/tmux/TmuxTab.qml`, `widgets/dashboard/controls/ModsPanel.qml`,
  `backend/pkg/mods/*`, `docs/mods/README.md`.
- Clima/calendario: `modules/services/WeatherService.qml`,
  `widgets/dashboard/widgets/WeatherWidget.qml`,
  `widgets/dashboard/widgets/calendar/Calendar.qml`, `backend/pkg/svc/weather/*`.
- Sistema/UI: `shell.qml`, `config/Config.qml`, `config/defaults/*.js`,
  `modules/bar/BarContent.qml`, `modules/shell/*`, `modules/notch/*`,
  `modules/lockscreen/*`, `modules/widgets/overview/*`,
  `modules/desktop/*`, `modules/dock/*`.

### Caparazón (`/home/deck/Documents/GitHub/caparazon-shell`)

- Entrada y notificaciones: `shell.qml`, `modules/bar/NotificationChip.qml`,
  `modules/secondmenu/NotificationHistory.qml`,
  `modules/secondmenu/NotificationSoundSettings.qml`,
  `modules/bar/BatteryAlertService.qml`, `modules/bar/Clock.qml`.
- Ajustes rápidos y menú secundario: `modules/secondmenu/SecondMenu.qml`,
  `QuickSettingsPanel.qml`, `QuickTile.qml`, `QuickMiniTile.qml`,
  `AudioDeviceMenu.qml`, `WifiNetworkMenu.qml`, `WifiNetworks.js`,
  `BluetoothDeviceMenu.qml`, `BluetoothDevice.js`, `CalendarPanel.qml`,
  `CalendarService.qml`, `MusicPanel.qml`, `LyricsService.qml`,
  `SystemMonitorPanel.qml`, `ShellConfigPanel.qml`, `ConfigCard.qml`,
  `SettingSwitch.qml`, `SettingSlider.qml`, `SegmentedChoice.qml`,
  `DropdownChoice.qml`, `PositionPicker.qml`, `ScalePicker.qml`.
- Barra/dock/música/energía: `modules/bar/Bar.qml`,
  `modules/bar/BatteryIndicator.qml`, `modules/bar/PowerProfile.qml`,
  `modules/bar/PowerMenu.qml`, `modules/bar/ResourceMonitorService.qml`,
  `modules/bar/resource-monitor.sh`, `modules/bar/WorkspacesService.qml`,
  `modules/bar/ActiveWindowService.qml`, `modules/profile/ProfileService.qml`,
  `modules/profile/profile.sh`, `modules/dock/Dock.qml`,
  `modules/music/{MusicSettings,Spectrum,DesktopVisualizer}.qml`.
- Menú central/portapapeles: `modules/appmenu/AppMenu.qml`,
  `ClipboardHistoryService.qml`, `clipboard-watch.py`, `EmojiData.js`,
  `Calculator.js`, `InputMode.js`, `modules/icons/*`.
- Sistema y CLI: `integration/bin/caparazon-wm.py`,
  `integration/bin/caparazon-shell-ipc.sh`, `integration/kwin/*`,
  `integration/systemd/*`, `scripts/playsound.sh`,
  `packaging/deps.py`, `packaging/install-deps.sh`,
  `packaging/steamos-runtime.sh`.
- Tema/reglas de diseño: `theme/Theme.qml`, `DESIGN.md`, `README.md`.

---

## 9. Orden recomendado de implementación

1. **Centro de notificaciones + toasts overlay + historial/DND persistente +
   acciones** (P0). Es la base para reutilizar toasts con acciones en batería,
   captura, grabación, Pomodoro y futuras herramientas.
2. **Batería/energía con acciones y umbral configurable**, **suspensión/
   reanudación** y **persistencia de DND/Despierto** (bajos riesgos, alto valor
   en SteamOS/ROG Ally).
3. **Configs rápidas**: contraseña WiFi/olvidar Bluetooth, protección auditiva,
   mezclador por app y Modo juego/rendimiento (pausa de sondeos al ocultar barra).
4. **Portapapeles enriquecido** y **acciones post-captura/grabación**.
5. **OCR** (con `spectacle` + `tesseract` presentes) y **presets/escenas**.
6. **Notas rápidas** y extras opcionales (Pomodoro, EasyEffects, color picker
   alternativo, cámara, QR si se resuelve dependencia).

Con esto, Caparazón conserva su filosofía KDE/Plasma y su diseño Material 3,
pero incorpora lo más valioso de Ambxst para una experiencia táctil, visible
con la barra oculta y eficiente en batería en SteamOS/ROG Ally.
