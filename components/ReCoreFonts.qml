import QtQuick

/*
  Fuentes Pixel Operator (CC0 1.0, assets/fonts/LICENSE-PixelOperator.txt)
  para los perfiles ReCore y ReCore Paper. Se registran una sola vez en la
  base de fuentes de la aplicación mediante FontLoader, sin depender de que
  estén instaladas en el sistema y sin timers ni estado. Rutas resueltas
  desde components/ hacia ../assets/fonts/.
*/
Item {
    id: root

    visible: false
    width: 0
    height: 0

    // Familia "Pixel Operator" (UI y serif de los perfiles ReCore).
    FontLoader {
        id: pixelOperatorRegular
        source: Qt.resolvedUrl("../assets/fonts/PixelOperator.ttf")
    }

    FontLoader {
        id: pixelOperatorBold
        source: Qt.resolvedUrl("../assets/fonts/PixelOperator-Bold.ttf")
    }

    // Familia "Pixel Operator Mono" (texto monoespaciado del terminal).
    FontLoader {
        id: pixelOperatorMonoRegular
        source: Qt.resolvedUrl("../assets/fonts/PixelOperatorMono.ttf")
    }

    FontLoader {
        id: pixelOperatorMonoBold
        source: Qt.resolvedUrl("../assets/fonts/PixelOperatorMono-Bold.ttf")
    }
}
