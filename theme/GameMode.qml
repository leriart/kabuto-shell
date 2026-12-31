pragma Singleton
import QtQuick

/*
  Modo Gaming: apaga los efectos de la shell que consumen GPU, CPU y RAM
  mientras se juega, y los restaura al salir. Adaptado de theme/GameMode.qml
  de Caparazón Shell (GPL-3.0, ver FORK.md/CONTRIBUTING.md) para Kabuto/KDE.
  Se activa solo cuando hay una ventana normal en pantalla completa (lo
  alimenta ActiveWindowService desde kabuto-wm) o a mano desde el botón de
  Configs rápidas. Con el modo activo:
  - los visualizadores de audio se detienen (sampler incluido),
  - los shaders de máscara dejan de pintarse y las superficies caen a su
    relleno tonal,
  - las animaciones de la shell duran 0 y los bucles ambientales paran.
  Nada se guarda: al salir de pantalla completa todo vuelve solo.
*/
QtObject {
    id: root

    // Activación manual desde Configs rápidas.
    property bool manual: false
    // Hay una ventana en pantalla completa (lo alimenta ActiveWindowService
    // desde kabuto-wm).
    property bool fullscreen: false

    readonly property bool active: root.manual || root.fullscreen

    function toggleManual() {
        root.manual = !root.manual;
    }
}
