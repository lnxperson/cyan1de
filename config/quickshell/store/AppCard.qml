import QtQuick

Item {
    id: root

    property var app: null
    property bool installed: false
    property string iconSource: ""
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

    Item {
        anchors.fill: parent
        anchors.margins: 12

        AppIcon {
            id: appIcon
            width: 38
            height: 38
            anchors.left: parent.left
            anchors.top: parent.top
            source: root.iconSource
            name: root.app ? root.app.name : ""
        }

        Column {
            anchors.left: appIcon.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 3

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
                height: 28
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.WordWrap
                font.family: Theme.font
                font.pixelSize: 9
                lineHeight: 1.25
                color: Theme.subtext
            }

            Text {
                text: root.app
                    ? (root.app.version
                        ? root.app.version + (root.app.repo ? "  ·  " + root.app.repo : "")
                        : (root.app.repo || ""))
                    : ""
                width: parent.width
                elide: Text.ElideRight
                font.family: Theme.mono
                font.pixelSize: 8
                color: Theme.dim
            }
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
