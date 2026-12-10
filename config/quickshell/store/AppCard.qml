import QtQuick

Item {
    id: root

    property var app: null
    property bool installed: false
    property bool selected: false
    signal clicked()

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: root.selected
            ? Theme.active
            : (hover.containsMouse
                ? Theme.surfaceAlt
                : Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.52))
        border.width: 1
        border.color: root.selected ? Theme.accent : Theme.border
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    Column {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 4

        Row {
            spacing: 8

            SourceBadge {
                source: root.app ? root.app.source : ""
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                visible: root.installed
                text: "installed"
                font.family: Theme.mono
                font.pixelSize: 8
                color: Theme.green
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                visible: root.app && root.app.outOfDate === true
                text: "out of date"
                font.family: Theme.mono
                font.pixelSize: 8
                color: Theme.yellow
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                visible: root.app && root.app.installable === false
                text: "source unavailable"
                font.family: Theme.mono
                font.pixelSize: 8
                color: Theme.red
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Text {
            text: root.app ? root.app.name : ""
            width: parent.width
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: Theme.text
        }

        Text {
            text: root.app ? (root.app.description || "") : ""
            width: parent.width
            height: 30
            elide: Text.ElideRight
            maximumLineCount: 2
            wrapMode: Text.WordWrap
            font.family: Theme.font
            font.pixelSize: 10
            lineHeight: 1.25
            color: Theme.subtext
        }

        Item { width: 1; height: 2 }

        Text {
            text: root.app
                ? (root.app.version
                    ? root.app.version + (root.app.repo ? "  ·  " + root.app.repo : "")
                    : (root.app.repo || ""))
                : ""
            width: parent.width
            elide: Text.ElideRight
            font.family: Theme.mono
            font.pixelSize: 9
            color: Theme.dim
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
