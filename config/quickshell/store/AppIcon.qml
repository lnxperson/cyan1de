import QtQuick

Item {
    id: root

    property string source: ""
    property string name: ""
    property int size: 38

    width: size
    height: size

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: Qt.rgba(Theme.surfaceAlt.r, Theme.surfaceAlt.g, Theme.surfaceAlt.b, 0.9)
        border.width: 1
        border.color: Theme.border
    }

    Text {
        anchors.centerIn: parent
        text: root.name.length > 0 ? root.name.substring(0, 1).toUpperCase() : "?"
        font.family: Theme.font
        font.pixelSize: Math.round(root.size * 0.38)
        font.weight: Font.Bold
        color: Theme.accent
        visible: icon.status !== Image.Ready
    }

    Image {
        id: icon
        anchors.fill: parent
        anchors.margins: 3
        source: root.source
        sourceSize.width: root.size * 2
        sourceSize.height: root.size * 2
        fillMode: Image.PreserveAspectFit
        smooth: true
        asynchronous: true
        visible: status === Image.Ready
    }
}
