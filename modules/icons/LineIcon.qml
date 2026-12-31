import QtQuick
import QtQuick.Effects
import "../../theme"
import "LineIcons.js" as LineIcons
import "PixelIcons.js" as PixelIcons

// Icono propio de Kabuto Shell.
//
// Los SVG de assets/icons/line/ son blancos y sin relleno para que MultiEffect
// los tiña con el token del tema; el nombre puede ser canónico ("wifi") o un
// alias semántico ("network-wifi"). En los perfiles con iconos pixel
// (Theme.iconStyle === "pixel") se usa el set 16×16 (ReCord Apache-2.0 +
// originales Kabuto GPL-3.0) cuando existe equivalente; si no, se mantiene
// el SVG lineal. Si el nombre no está en ninguno de los dos manifiestos,
// available queda en false y el widget puede enseñar su respaldo temático.
Item {
    id: root

    property string name: ""
    property color color: Theme.iconTint
    property int size: 18

    readonly property string iconName: LineIcons.lineName(root.name)
    readonly property string fileName: LineIcons.fileName(root.iconName)
    readonly property string pixelName: PixelIcons.pixelName(root.name)
    readonly property string pixelFileName: PixelIcons.pixelFileName(root.name)
    readonly property bool lineAvailable: root.fileName.length > 0
    readonly property bool pixelAvailable: root.pixelFileName.length > 0
    readonly property bool usePixel: root.pixelAvailable
        && (Theme.iconStyle === "pixel" || !root.lineAvailable)
    readonly property bool available: root.lineAvailable || root.pixelAvailable
    readonly property url source: root.fileName.length > 0
        ? Qt.resolvedUrl("../../assets/icons/line/" + root.fileName)
        : ""
    readonly property url pixelSource: root.pixelFileName.length > 0
        ? Qt.resolvedUrl("../../assets/icons/pixel/" + root.pixelFileName)
        : ""
    readonly property url effectiveSource: root.usePixel ? root.pixelSource : root.source
    // Se rasteriza al tamaño físico (escala de sesión) para no verse borroso
    // con QT_SCALE_FACTOR 1.25/1.5; en pixel se usa la rejilla nativa 16×16.
    readonly property int linePixelSize: Math.max(root.size,
        Math.ceil(root.size * ShellLayout.shellScale))

    // Un color blanco opaco no necesita colorización (los SVG ya son #fff):
    // así se evita crear una capa offscreen y ejecutar MultiEffect por icono.
    // Con alfa 0 no se carga la imagen.
    readonly property bool tintNeeded: !(root.color.a >= 0.999
        && root.color.r >= 0.999 && root.color.g >= 0.999
        && root.color.b >= 0.999)
    readonly property bool effectActive: root.visible && root.opacity > 0
        && root.width > 0 && root.height > 0 && root.color.a > 0
        && root.tintNeeded

    implicitWidth: root.size
    implicitHeight: root.size
    width: root.size
    height: root.size
    visible: root.available

    // Una sola Image activa en lugar de dos ramas (lineal y pixel) con dos
    // MultiEffect por icono: sólo se carga effectiveSource y la capa
    // offscreen se crea cuando el icono es visible, opaco y necesita tinte.
    Image {
        anchors.fill: parent
        visible: root.color.a > 0
        source: root.color.a > 0 ? root.effectiveSource : ""
        // Pixel art 16×16 de ReCord: rejilla nativa, smooth:false y
        // mipmap:false; lineal: smooth:true al tamaño físico.
        // Sin mipmap en ambos: el sourceSize ya es el tamaño pintado, así
        // que no hay reducción que filtrar; mipmap excluiría la textura
        // del atlas global y rompería el batching del scene graph.
        // Los únicos escalados de LineIcon (hover ≤1.08, dock ajustado)
        // amplían o igualan, nunca reducen de forma extrema.
        sourceSize.width: root.usePixel ? 16 : root.linePixelSize
        sourceSize.height: root.usePixel ? 16 : root.linePixelSize
        fillMode: Image.PreserveAspectFit
        smooth: !root.usePixel
        mipmap: false
        layer.enabled: root.effectActive
        layer.smooth: !root.usePixel
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            colorization: 1.0
            colorizationColor: root.color
        }
    }
}
