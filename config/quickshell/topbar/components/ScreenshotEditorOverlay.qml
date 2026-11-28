import QtQuick
import Quickshell
import Quickshell.Wayland

// Modal card shown after a region capture. It displays the selected part of
// the frozen frame directly, so no separate crop pass is needed before the
// card appears. The bottom half holds the editing tools and final actions.
PanelWindow {
    id: window

    required property var screen
    property var request: null

    readonly property bool active: request !== null && request.screenName === window.screen.name
    readonly property string imagePath: active ? String(request.path || "") : ""
    readonly property int fullWidth: active ? Math.max(1, Number(request.width) || 1) : 1
    readonly property int fullHeight: active ? Math.max(1, Number(request.height) || 1) : 1
    readonly property int cropX: active ? Math.max(0, Number(request.cropX) || 0) : 0
    readonly property int cropY: active ? Math.max(0, Number(request.cropY) || 0) : 0
    readonly property int imageWidth: active ? Math.max(1, Number(request.cropW) || 1) : 1
    readonly property int imageHeight: active ? Math.max(1, Number(request.cropH) || 1) : 1

    property string tool: "brush"
    property string selectedColor: "#e5484d"
    property int thickness: 5
    property var strokes: []
    property var currentStroke: null
    property bool busy: false

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string finishScript: home + "/.config/quickshell/screenshot/finish.sh"
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    readonly property real previewScale: Math.min(
        Math.max(1, window.width - 64) / imageWidth,
        Math.max(1, window.height - 260) / imageHeight,
        2
    )
    readonly property int previewW: Math.max(32, Math.round(imageWidth * previewScale))
    readonly property int previewH: Math.max(32, Math.round(imageHeight * previewScale))
    readonly property int cardW: Math.min(window.width - 24, Math.max(580, previewW + 32))
    readonly property int cardH: Math.min(window.height - 24, previewH + 112)

    visible: window.active
    color: "transparent"
    focusable: window.active

    WlrLayershell.namespace: "quickshell:screenshot-editor"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: window.active
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    function notify(summary: string, body: string, urgency: string): void {
        Quickshell.execDetached(["notify-send", "-u", urgency || "normal",
            "-a", "cyan1de", summary, body]);
    }

    function tempPath(): string {
        return window.runtimeDir + "/cyan1de-edit-" + Date.now()
            + "-" + Math.floor(Math.random() * 1000000) + ".png";
    }

    function paintAnnotations(ctx: var): void {
        ctx.clearRect(0, 0, ctx.canvas.width, ctx.canvas.height);
        ctx.lineCap = "round";
        ctx.lineJoin = "round";

        for (let i = 0; i < window.strokes.length; i++) {
            const stroke = window.strokes[i];
            const points = stroke.points;
            if (!points || points.length === 0)
                continue;

            ctx.save();
            if (stroke.tool === "eraser") {
                ctx.globalCompositeOperation = "destination-out";
                ctx.strokeStyle = "#000000";
                ctx.lineWidth = stroke.width * 2.5;
            } else {
                ctx.globalCompositeOperation = "source-over";
                ctx.strokeStyle = stroke.color;
                ctx.globalAlpha = stroke.tool === "marker" ? 0.35 : 1;
                ctx.lineWidth = stroke.tool === "marker" ? stroke.width * 3 : stroke.width;
            }

            ctx.beginPath();
            ctx.moveTo(points[0].x, points[0].y);
            for (let j = 1; j < points.length; j++)
                ctx.lineTo(points[j].x, points[j].y);
            if (points.length === 1)
                ctx.lineTo(points[0].x + 0.01, points[0].y + 0.01);
            ctx.stroke();
            ctx.restore();
        }
    }

    function startStroke(point: point): void {
        const stroke = {
            tool: window.tool,
            color: window.selectedColor,
            width: window.thickness,
            points: [Qt.point(point.x, point.y)]
        };
        window.strokes.push(stroke);
        window.currentStroke = stroke;
        annotation.requestPaint();
    }

    function extendStroke(point: point): void {
        if (!window.currentStroke)
            return;
        window.currentStroke.points.push(Qt.point(point.x, point.y));
        annotation.requestPaint();
    }

    function endStroke(): void {
        window.currentStroke = null;
    }

    function exportImage(mode: string): void {
        if (window.busy || baseImage.status !== Image.Ready)
            return;

        window.busy = true;
        const target = window.tempPath();
        const original = window.imagePath;
        const width = window.imageWidth;
        const height = window.imageHeight;

        const started = editorFrame.grabToImage(function (result) {
            if (!result || !result.saveToFile(target)) {
                window.notify("Screenshot failed", "Could not export the edited image.", "critical");
                window.busy = false;
                return;
            }

            Quickshell.execDetached([window.finishScript, target, mode]);
            Quickshell.execDetached(["rm", "-f", original]);
            window.busy = false;
            ScreenshotEditor.close();
        }, Qt.size(width, height));

        if (!started) {
            window.notify("Screenshot failed", "Could not render the edited image.", "critical");
            window.busy = false;
        }
    }

    function discard(): void {
        if (window.busy)
            return;
        Quickshell.execDetached(["rm", "-f", window.imagePath]);
        ScreenshotEditor.close();
    }

    function resetEditor(): void {
        window.strokes = [];
        window.currentStroke = null;
        window.tool = "brush";
        window.selectedColor = "#e5484d";
        window.thickness = 5;
        window.busy = false;
        if (annotation)
            annotation.requestPaint();
    }

    onRequestChanged: window.resetEditor()
    onActiveChanged: {
        if (window.active)
            card.forceActiveFocus();
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.58)
        visible: window.active
        z: 0
    }

    Rectangle {
        id: card

        x: Math.round((window.width - window.cardW) / 2)
        y: Math.round((window.height - window.cardH) / 2)
        width: window.cardW
        height: window.cardH
        radius: 14
        color: Theme.surface
        border.width: 1
        border.color: Theme.pillBorder
        visible: window.active
        focus: window.active
        z: 1

        Keys.onPressed: event => {
            if (event.key !== Qt.Key_Escape)
                return;
            event.accepted = true;
            window.discard();
        }

        Item {
            id: editorFrame

            width: window.previewW
            height: window.previewH
            anchors.horizontalCenter: parent.horizontalCenter
            y: 14
            clip: true

            Rectangle {
                anchors.fill: parent
                color: "#000000"
            }

            Image {
                id: baseImage

                anchors.fill: parent
                source: window.active && window.imagePath ? "file://" + window.imagePath : ""
                sourceSize: Qt.size(window.fullWidth, window.fullHeight)
                sourceClipRect: Qt.rect(window.cropX, window.cropY,
                    window.imageWidth, window.imageHeight)
                fillMode: Image.Stretch
                smooth: true
            }

            Canvas {
                id: annotation

                anchors.fill: parent
                contextType: "2d"
                onPaint: window.paintAnnotations(annotation.getContext("2d"))
            }

            MouseArea {
                id: drawArea

                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                preventStealing: true

                onPressed: mouse => window.startStroke(Qt.point(mouse.x, mouse.y))
                onPositionChanged: mouse => {
                    if (pressed)
                        window.extendStroke(Qt.point(mouse.x, mouse.y));
                }
                onReleased: window.endStroke()
                onCanceled: window.endStroke()
            }
        }

        Row {
            id: toolRow

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: editorFrame.bottom
            anchors.topMargin: 10
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10
            clip: true

            Repeater {
                model: ["Brush", "Eraser", "Marker"]

                Rectangle {
                    width: 64
                    height: 30
                    radius: 8
                    color: window.tool === modelData.toLowerCase()
                        ? Theme.accent
                        : Theme.pillFill
                    border.width: 1
                    border.color: Theme.pillBorder

                    Text {
                        anchors.centerIn: parent
                        text: modelData
                        color: window.tool === modelData.toLowerCase()
                            ? Theme.bg
                            : Theme.text
                        font.family: Theme.font
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: window.tool = modelData.toLowerCase()
                    }
                }
            }

            Rectangle {
                width: 1
                height: 26
                color: Theme.pillBorder
            }

            Repeater {
                model: ["#e5484d", "#f5c518", "#30a46c", "#3b82f6", "#ffffff", "#111111"]

                Rectangle {
                    width: 18
                    height: 18
                    radius: 9
                    color: modelData
                    border.width: window.selectedColor === modelData ? 2 : 1
                    border.color: window.selectedColor === modelData
                        ? Theme.accentSoft
                        : Theme.pillBorder

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            window.selectedColor = modelData;
                            if (window.tool === "eraser")
                                window.tool = "brush";
                        }
                    }
                }
            }

            Rectangle {
                width: 1
                height: 26
                color: Theme.pillBorder
            }

            Repeater {
                model: [3, 5, 10, 18]

                Rectangle {
                    width: 24
                    height: 24
                    radius: 12
                    color: window.thickness === modelData
                        ? Theme.active
                        : Theme.pillFill
                    border.width: 1
                    border.color: Theme.pillBorder

                    Rectangle {
                        width: Math.min(14, modelData + 2)
                        height: width
                        radius: width / 2
                        color: window.tool === "eraser"
                            ? Theme.subtext
                            : window.selectedColor
                        anchors.centerIn: parent
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: window.thickness = modelData
                    }
                }
            }
        }

        Row {
            id: actionRow

            anchors.right: parent.right
            anchors.top: toolRow.bottom
            anchors.topMargin: 10
            anchors.rightMargin: 14
            spacing: 8

            Rectangle {
                width: 76
                height: 32
                radius: 8
                color: Theme.pillFill
                border.width: 1
                border.color: Theme.pillBorder
                opacity: window.busy ? 0.5 : 1

                Text {
                    anchors.centerIn: parent
                    text: "Save"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !window.busy && baseImage.status === Image.Ready
                    onClicked: window.exportImage("save")
                }
            }

            Rectangle {
                width: 76
                height: 32
                radius: 8
                color: Theme.pillFill
                border.width: 1
                border.color: Theme.pillBorder
                opacity: window.busy ? 0.5 : 1

                Text {
                    anchors.centerIn: parent
                    text: "Copy"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !window.busy && baseImage.status === Image.Ready
                    onClicked: window.exportImage("copy")
                }
            }

            Rectangle {
                width: 82
                height: 32
                radius: 8
                color: "transparent"
                border.width: 1
                border.color: Theme.red
                opacity: window.busy ? 0.5 : 1

                Text {
                    anchors.centerIn: parent
                    text: "Discard"
                    color: Theme.red
                    font.family: Theme.font
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !window.busy
                    onClicked: window.discard()
                }
            }
        }
    }
}
