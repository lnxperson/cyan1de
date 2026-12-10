import QtQuick

Item {
    id: root

    property string label: ""
    property string description: ""
    property var options: []
    property string value: ""
    signal chosen(string value)

    implicitHeight: 76

    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7

        Text {
            text: root.label
            font.family: Theme.font
            font.pixelSize: 12
            color: Theme.text
        }

        Text {
            text: root.description
            font.family: Theme.font
            font.pixelSize: 10
            color: Theme.dim
            width: parent.width
            wrapMode: Text.Wrap
        }

        Row {
            spacing: 6

            Repeater {
                model: root.options

                Rectangle {
                    width: Math.max(56, choiceText.implicitWidth + 20)
                    height: 26
                    radius: 6
                    color: root.value === modelData.value
                        ? Theme.active
                        : (choiceHover.containsMouse ? Theme.hover : "transparent")
                    border.width: 1
                    border.color: root.value === modelData.value
                        ? Theme.accent : Theme.border

                    Text {
                        id: choiceText
                        anchors.centerIn: parent
                        text: modelData.label
                        font.family: Theme.font
                        font.pixelSize: 10
                        color: root.value === modelData.value ? Theme.text : Theme.subtext
                    }

                    MouseArea {
                        id: choiceHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.chosen(modelData.value)
                    }
                }
            }
        }
    }
}
