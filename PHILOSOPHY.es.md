# Filosofía de Kabuto Shell

**Kabuto Shell** (兜) es un shell de escritorio propio para **KDE Plasma 6
Wayland**. Nació como fork de Caparazón Shell para aprovechar una base QML
libre bajo GPL-3.0, pero su identidad, su lenguaje visual, su arquitectura de
ejecución y sus decisiones de producto son de Kabuto. La procedencia legal se
conserva en [`FORK.md`](FORK.md), [`NOTICE`](NOTICE) y [`LICENSE`](LICENSE);
el proyecto **no depende** de Caparazón Shell para instalarse, ejecutarse ni
evolucionar.

## El nombre

兜 (*kabuto*) es el casco del samurái: una pieza que protege sin estorbar y
que se reconoce por su silueta antes que por su adorno. Esa es la ambición de
Kabuto Shell: una capa de mando serena sobre KDE, con carácter propio, que se
siente sólida y deja trabajar.

## Principios

1. **KDE nativo, no un escritorio dentro de otro.** KWin, KConfig, PowerDevil,
   KScreen, KGlobalAccel y los servicios de Plasma siguen siendo el motor. La
   shell no reimplementa el escritorio: lo ordena, lo viste y lo hace rápido.
2. **Laca, tinta y sello.** La base es Material 3 tonal y opaca de Kabuto,
   pero la identidad viene del sello 兜 y de los signos kanji: superficies
   limpias, trazos lineales, tinta de alto contraste y acentos usados con
   disciplina. La pantalla de sesión es un **sello radial** alrededor del mon
   central, no una fila genérica de botones.
3. **Calma operativa.** Menos ruido visual, menos capas, menos cosas que
   tapen otras. La jerarquía se construye con tono, espacio y tipografía; el
   movimiento existe para explicar un cambio, no para decorarlo.
4. **Herramientas transparentes.** Las operaciones de sistema pasan por
   binarios Go pequeños y explícitos (`kabuto-wm`, `kabuto`, `kabuto-state`,
   `kabuto-wallpaper`, ...), con escrituras atómicas y sin magia oculta desde
   QML. Los archivos de configuración son legibles y reparables.
5. **Presupuesto de recursos.** Cada ventana, sombra, shader y temporizador
   cuesta. Los visualizadores duermen en silencio, los perfiles de alto
   consumo se marcan, los menús cargan perezosamente y el Modo Gaming apaga
   lo prescindible.
6. **Un taller de apariencia.** El perfil `kabuto` es la base canónica y los
   demás estilos son opciones deliberadas. Con editor, overrides y rices
   `rice-*`, cada perfil puede convertirse en otro sin salir de la shell.
7. **Teclado, ratón y dedo.** Los controles tienen foco visible, navegación
   por teclado, áreas táctiles suficientes en modo handheld y etiquetas
   accesibles. El modo touch no es una versión recortada: reorganiza la
   interfaz para el pulgar.
8. **Procedencia sin dependencia.** La GPL-3.0 y los créditos del fork se
   respetan siempre, pero ninguna decisión nueva se toma por «paridad» con
   Caparazón Shell: primero manda la identidad y la arquitectura de Kabuto.

## Lo que Kabuto no es

- No es un tema de Caparazón Shell ni un ejercicio de imitación.
- No es un compositor ni un reemplazo de Plasma: es la capa de mando de KDE.
- No es una colección de efectos sin presupuesto de rendimiento.
- No es un proyecto de una sola pantalla: barra, dock, menús, fondos,
  visualizador, notificaciones, calendario y configuración hablan el mismo
  idioma.

## Cómo se traduce en el código

- `theme/Theme.qml`, `theme/ThemeStyle.qml` y `theme/StyleProfiles.js` son la
  fuente de verdad visual; `components/StyledSurface.qml` es el pincel común.
- El backend Go de `backend/` es la frontera de sistema; QML no habla D-Bus ni
  KWin directamente.
- Los iconos propios viven en `assets/icons/line/` (lineales-kanji) y
  `assets/icons/pixel/` (pixel 16×16 para ReCore); el mon reutilizable
  `components/KabutoSeal.qml` (kanji 兜 + leyenda «KABUTO») es la marca.
- La documentación operativa está en [`DESIGN.md`](DESIGN.md) y
  [`CONTRIBUTING.md`](CONTRIBUTING.md); este documento fija el rumbo.
