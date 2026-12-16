import QtQuick
import "."

Item {
    id: c
    property color tone: Theme.paper
    property int bars: 26
    implicitWidth: 80
    implicitHeight: 16
    clip: true

    Row {
        spacing: 2
        Repeater {
            model: c.bars
            Rectangle {
                required property int index
                width: 1 + ((index * 7 + index * index * 3) % 4)
                height: c.height
                color: c.tone
            }
        }
    }
}
