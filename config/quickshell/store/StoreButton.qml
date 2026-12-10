import QtQuick

Item {
    id: root

    property string label: ""
    property bool primary: true
    property bool enabled: true
    signal clicked()

    implicitHeight: 36
    implicitWidth: 112

    Rectangle {
        anchors.fill: parent
        radius: 7
        color: !root.enabled
            ? Qt.rgba(Theme.surfaceAlt.r, Theme.surfaceAlt.g, Theme.surfaceAlt.b, 0.5)
            : (root.primary
                ? (hover.containsMouse ? Theme.accentAlt : Theme.accent)
                : (hover.containsMouse ? Theme.hover : "transparent"))
        border.width: root.primary ? 0 : 1
        border.color: Theme.border
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    Text {
        anchors.centerIn: parent
        text: root.label
        font.family: Theme.font
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: !root.enabled
            ? Theme.dim
            : (root.primary ? Theme.accentInk : Theme.text)
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
