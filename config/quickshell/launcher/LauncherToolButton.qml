import QtQuick

Item {
    id: root

    property string icon: ""
    signal clicked()

    width: 30
    height: 30

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: hover.containsMouse ? Theme.hover : "transparent"
        border.width: 1
        border.color: hover.containsMouse ? Theme.border : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
    }

    Text {
        anchors.centerIn: parent
        text: root.icon
        font.family: Theme.font
        font.pixelSize: 15
        color: hover.containsMouse ? Theme.text : Theme.subtext
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
