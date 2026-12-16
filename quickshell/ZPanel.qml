import QtQuick
import QtQuick.Shapes
import "."

Item {
    id: p
    default property alias content: slot.data
    property real radius: 16
    property color fill: Qt.alpha(Theme.ink, 0.95)
    property color line: Theme.line
    property bool scan: true
    property bool ticks: true
    property color tickColor: Theme.accent

    readonly property var lines: {
        const out = [];
        for (let y = 0; y < height - 16; y += 3)
            out.push([Qt.point(0, y), Qt.point(width - 16, y)]);
        return out;
    }

    Rectangle {
        anchors.fill: parent
        radius: p.radius
        color: p.fill
        border.width: 2
        border.color: p.line
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 6
        radius: Math.max(2, p.radius - 5)
        color: "transparent"
        border.width: 1
        border.color: Theme.faint
    }
    Shape {
        visible: p.scan
        anchors.fill: parent
        anchors.margins: 8
        ShapePath {
            strokeColor: Qt.alpha(Theme.paper, 0.035)
            strokeWidth: 1
            fillColor: "transparent"
            PathMultiline {
                paths: p.lines
            }
        }
    }

    Repeater {
        model: p.ticks ? 4 : 0
        Item {
            required property int index
            readonly property bool isRight: index % 2 === 1
            readonly property bool isBottom: index >= 2
            x: isRight ? p.width - 14 : -4
            y: isBottom ? p.height - 14 : -4
            width: 18
            height: 18
            Rectangle {
                width: 18
                height: 2
                y: parent.isBottom ? 16 : 0
                color: p.tickColor
            }
            Rectangle {
                width: 2
                height: 18
                x: parent.isRight ? 16 : 0
                color: p.tickColor
            }
        }
    }

    Item {
        id: slot
        anchors.fill: parent
    }
}
