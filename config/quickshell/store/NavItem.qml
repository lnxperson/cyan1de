import QtQuick

Item {
    id: root

    property string icon: ""
    property string label: ""
    property bool active: false
    signal clicked()

    implicitHeight: 42

    Rectangle {
        anchors.fill: parent
        radius: Theme.controlRadius
        color: root.active
            ? Theme.active
            : (hover.containsMouse ? Theme.hover : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    }

    Rectangle {
        visible: root.active
        width: 3
        height: 18
        radius: 2
        color: Theme.accent
        anchors.left: parent.left
        anchors.leftMargin: 1
        anchors.verticalCenter: parent.verticalCenter
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 11

        Text {
            text: root.icon
            font.family: Theme.font
            font.pixelSize: 15
            color: root.active ? Theme.accent : Theme.subtext
        }

        Text {
            text: root.label
            font.family: Theme.font
            font.pixelSize: 12
            font.weight: root.active ? Font.DemiBold : Font.Normal
            color: root.active ? Theme.text : Theme.subtext
        }
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
