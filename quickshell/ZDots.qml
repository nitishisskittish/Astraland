import QtQuick
import "."

Item {
    id: d
    property color tone: Theme.accent
    property int cols: 12
    property int rows: 4
    property real cell: 8
    implicitWidth: cols * cell
    implicitHeight: rows * cell

    Repeater {
        model: d.cols * d.rows
        Rectangle {
            required property int index
            readonly property int cx: index % d.cols
            readonly property int cy: Math.floor(index / d.cols)
            readonly property real t: 1 - cx / Math.max(1, d.cols - 1) * 0.9
            width: d.cell * 0.8 * t
            height: width
            radius: width / 2
            x: cx * d.cell + (d.cell - width) / 2 + (cy % 2) * d.cell / 2 - d.cell / 4
            y: cy * d.cell + (d.cell - height) / 2
            color: d.tone
        }
    }
}
