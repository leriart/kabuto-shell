import QtQuick
import "../theme"

/*
  Mon de Kabuto: sello circular con el kanji 兜 y leyenda «KABUTO». Es la
  marca visual reutilizable del shell (pantalla de sesión, despedida y
  cualquier composición de identidad); todo su color sale de los tokens del
  tema activo para conservar contraste en perfiles claros y oscuros.
  El disco interior es el acento del perfil, sin barras cardinales
  alrededor: la leyenda escala con el sello para no desaparecer en tamaños
  pequeños ni invadir el kanji en los grandes.
*/
Item {
    id: root

    property real sealSize: 156
    property string glyph: "兜"
    property string legend: "KABUTO"
    property bool caption: true
    // Sin las cuatro barras cardinales del aro exterior: el mon se lee limpio
    // y grande a cualquier tamaño. La propiedad se conserva por compatibilidad
    // de API pero ya no pinta nada.
    property bool outerRing: false
    // Margen del disco dentro del Item. Por defecto conserva el halo historico
    // (0,07) para no tocar el sello de la barra; la pantalla de apagado pide
    // 0 para que el circulo llene todo su tamano nominal y se lea grande.
    property real discInsetRatio: 0.07

    // Tinta legible sobre el disco de acento, resuelta del perfil activo.
    readonly property color sealInk: Theme.surfaceItemColor("primary")

    width: root.sealSize
    height: root.sealSize

    // Sin aro exterior (antes: cuatro barras cardinales de 1 px). El mon es
    // un solo disco limpio; la propiedad outerRing queda como no-op.

    Rectangle {
        anchors.fill: parent
        anchors.margins: Math.round(root.sealSize * root.discInsetRatio)
        radius: width / 2
        color: Theme.m3Primary
    }

    Text {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.caption
            ? -Math.round(root.sealSize * 0.04) : 0
        text: root.glyph
        color: root.sealInk
        font.family: Theme.fontJP
        font.pixelSize: Math.round(root.sealSize
            * (root.caption ? 0.42 : 0.46))
        font.weight: Font.DemiBold
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(root.sealSize * 0.13)
        visible: root.caption
        text: root.legend
        color: root.sealInk
        font.family: Theme.fontUI
        font.pixelSize: Math.max(7, Math.round(root.sealSize * 0.058))
        font.weight: Font.DemiBold
        font.letterSpacing: 2
    }
}
