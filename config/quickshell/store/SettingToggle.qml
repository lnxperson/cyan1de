import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property string label: ""
    property string description: ""
    property bool checked: false
    signal toggled(bool value)

    implicitHeight: 58

    RowLayout {
        anchors.fill: parent
        spacing: 16

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.label
                font.family: Theme.font
                font.pixelSize: 12
                color: Theme.text
            }

            Text {
                Layout.fillWidth: true
                text: root.description
                font.family: Theme.font
                font.pixelSize: 10
                color: Theme.dim
                wrapMode: Text.Wrap
            }
        }

        Item {
            Layout.preferredWidth: 38
            Layout.preferredHeight: 20
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.fill: parent
                radius: 10
                color: root.checked ? Theme.accent : Theme.surfaceAlt
                border.width: 1
                border.color: root.checked ? Theme.accent : Theme.border
                Behavior on color { ColorAnimation { duration: 140 } }
            }

            Rectangle {
                width: 14
                height: 14
                radius: 7
                y: 3
                x: root.checked ? 21 : 3
                color: root.checked ? Theme.accentInk : Theme.dim
                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggled(!root.checked)
            }
        }
    }
}
