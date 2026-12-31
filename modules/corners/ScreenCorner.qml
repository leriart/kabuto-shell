import QtQuick
import QtQuick.Shapes
import "../../theme"

/*
  Cuña inversa de una esquina de pantalla redondeada (idea de Ambxst,
  reimplementada con QtQuick.Shapes y tokens de Kabuto). Pinta el trozo de
  monitor que queda fuera del arco de la esquina; el color sale del tema,
  nunca de un literal.

  Se dibuja con Shape (GPU, sin Canvas ni repintados manuales) para que el
  borde del arco quede nítido también con escalado fraccional. Cada cuña
  vive en un cuadrado de lado `size` anclado a su esquina física: el arco
  tiene radio `size` y centro en la esquina opuesta del cuadrado.
*/
Item {
    id: root

    // "topLeft", "topRight", "bottomLeft", "bottomRight"
    property string corner: "topLeft"
    property color color: Theme.screenCornerColor

    implicitWidth: root.size
    implicitHeight: root.size
    width: root.size
    height: root.size

    property int size: 20

    readonly property string wedgePath: root.buildWedgePath(
        root.corner, Math.max(0, root.size))

    // Path SVG de la cuña inversa en coordenadas locales [0, size]². En SVG
    // las Y crecen hacia abajo: sweep=0 gira antihorario visual y sweep=1
    // horario.
    function buildWedgePath(side, r) {
        const n = Number(r) || 0;
        if (n <= 0)
            return "";
        const value = String(side || "topLeft");
        if (value === "topRight") {
            // Esquina (r, 0), arco del borde superior al derecho.
            return "M " + n + " 0 L 0 0 A " + n + " " + n + " 0 0 1 "
                + n + " " + n + " Z";
        }
        if (value === "bottomLeft") {
            // Esquina (0, r), arco del borde izquierdo al inferior.
            return "M 0 " + n + " L 0 0 A " + n + " " + n + " 0 0 0 "
                + n + " " + n + " Z";
        }
        if (value === "bottomRight") {
            // Esquina (r, r), arco del borde derecho al inferior.
            return "M " + n + " " + n + " L " + n + " 0 A " + n + " "
                + n + " 0 0 1 0 " + n + " Z";
        }
        // topLeft: esquina (0, 0), arco del borde superior al izquierdo.
        return "M 0 0 L " + n + " 0 A " + n + " " + n + " 0 0 0 0 " + n + " Z";
    }

    Shape {
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: root.color
            strokeColor: "transparent"
            strokeWidth: 0
            joinStyle: ShapePath.MiterJoin
            capStyle: ShapePath.FlatCap

            PathSvg {
                path: root.wedgePath
            }
        }
    }
}
