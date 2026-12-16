import QtQuick
import QtQuick.Shapes
import "."

Item {
    id: s
    property color stripe: Theme.accent
    property color back: "transparent"
    property real bar: 7
    clip: true

    readonly property var polys: {
        const out = [];
        const h = height;
        const step = bar * 2;
        for (let x = -h; x < width; x += step)
            out.push([Qt.point(x, h), Qt.point(x + bar, h), Qt.point(x + bar + h, 0), Qt.point(x + h, 0), Qt.point(x, h)]);
        return out;
    }

    Rectangle {
        anchors.fill: parent
        color: s.back
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: s.stripe
            strokeColor: "transparent"
            strokeWidth: -1
            PathMultiline {
                paths: s.polys
            }
        }
    }
}
