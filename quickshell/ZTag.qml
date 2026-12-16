import QtQuick
import "."

Item {
    id: t
    property string text: ""
    property bool solid: false
    property color tone: Theme.paper
    property int size: 11
    implicitWidth: label.implicitWidth + 16
    implicitHeight: label.implicitHeight + 6

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: t.solid ? t.tone : "transparent"
        border.width: 1
        border.color: t.tone
    }
    Text {
        id: label
        anchors.centerIn: parent
        text: t.text
        color: t.solid ? Theme.ink : t.tone
        font.family: Theme.font
        font.pixelSize: t.size
        font.bold: true
        font.letterSpacing: 1
    }
}
