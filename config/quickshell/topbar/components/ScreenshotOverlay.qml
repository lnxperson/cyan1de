import QtQuick
import Quickshell
import Quickshell.Wayland

// Fullscreen capture surface. It freezes the target output with ScreencopyView,
// then either grabs the whole frame or lets the user drag a region. The frozen
// item is grabbed directly, so no selection chrome ends up in the image.
PanelWindow {
    id: overlay

    required property var screen
    property var request: null

    readonly property bool active: request !== null && request.screenName === overlay.screen.name
    readonly property string mode: active ? String(request.mode || "") : ""
    readonly property bool selecting: mode === "region" || mode === "clipboard"

    property bool busy: false
    property bool dragging: false
    property point dragStart: Qt.point(0, 0)
    property int selX: 0
    property int selY: 0
    property int selW: 0
    property int selH: 0

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string finishScript: home + "/.config/quickshell/screenshot/finish.sh"
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    visible: overlay.active
    color: "transparent"
    focusable: overlay.active

    WlrLayershell.namespace: "quickshell:screenshot"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    // The surface may not be mapped yet when the shortcut fires. Keep asking
    // for a frame until the screencopy source reports content.
    Timer {
        id: captureRetry
        interval: 50
        repeat: true
        running: overlay.active && !frozen.hasContent && !overlay.busy
        onTriggered: frozen.captureFrame()
    }

    function notify(summary: string, body: string, urgency: string): void {
        Quickshell.execDetached(["notify-send", "-u", urgency || "normal",
            "-a", "cyan1de", summary, body]);
    }

    function resetSelection(): void {
        overlay.dragging = false;
        overlay.selX = 0;
        overlay.selY = 0;
        overlay.selW = 0;
        overlay.selH = 0;
    }

    function updateSelection(a: point, b: point): void {
        const left = Math.max(0, Math.min(overlay.width, Math.min(a.x, b.x)));
        const top = Math.max(0, Math.min(overlay.height, Math.min(a.y, b.y)));
        const right = Math.max(0, Math.min(overlay.width, Math.max(a.x, b.x)));
        const bottom = Math.max(0, Math.min(overlay.height, Math.max(a.y, b.y)));
        overlay.selX = Math.round(left);
        overlay.selY = Math.round(top);
        overlay.selW = Math.round(right - left);
        overlay.selH = Math.round(bottom - top);
    }

    function tempPath(): string {
        return overlay.runtimeDir + "/cyan1de-shot-" + Date.now()
            + "-" + Math.floor(Math.random() * 1000000) + ".png";
    }

    function grab(rect: rect): void {
        if (overlay.busy || !frozen.hasContent)
            return;

        const sourceW = frozen.sourceSize.width;
        const sourceH = frozen.sourceSize.height;
        if (sourceW < 1 || sourceH < 1) {
            overlay.notify("Screenshot failed", "The captured frame has no size.", "critical");
            ScreenshotService.clear();
            return;
        }

        overlay.busy = true;
        const currentMode = overlay.mode;
        const monitorName = overlay.screen.name;
        // Crop coordinates follow the screencopy buffer, not the logical size of
        // the panel. Grab at the buffer's native size so the crop stays exact.
        const ratio = sourceW / Math.max(1, overlay.width);
        const x = Math.max(0, Math.min(sourceW - 1, Math.round(rect.x * ratio)));
        const y = Math.max(0, Math.min(sourceH - 1, Math.round(rect.y * ratio)));
        const w = Math.max(1, Math.min(sourceW - x, Math.round(rect.width * ratio)));
        const h = Math.max(1, Math.min(sourceH - y, Math.round(rect.height * ratio)));
        const temp = overlay.tempPath();

        const started = frozen.grabToImage(function (result) {
            if (!result || !result.saveToFile(temp)) {
                overlay.notify("Screenshot failed", "Could not read the captured frame.", "critical");
                overlay.busy = false;
                ScreenshotService.clear();
                return;
            }

            Quickshell.execDetached([
                overlay.finishScript, temp, currentMode,
                String(x), String(y), String(w), String(h), monitorName
            ]);
            overlay.busy = false;
            ScreenshotService.clear();
        }, Qt.size(sourceW, sourceH));

        if (!started) {
            overlay.notify("Screenshot failed", "Could not grab the captured frame.", "critical");
            overlay.busy = false;
            ScreenshotService.clear();
        }
    }

    function syncRequest(): void {
        overlay.busy = false;
        overlay.resetSelection();
        if (!overlay.active) {
            frozen.captureSource = null;
            captureRetry.stop();
            return;
        }

        frozen.captureSource = overlay.screen;
        captureRetry.restart();
        Qt.callLater(function () {
            if (overlay.active)
                frozen.captureFrame();
        });
    }

    onActiveChanged: overlay.syncRequest()
    onRequestChanged: overlay.syncRequest()

    ScreencopyView {
        id: frozen

        anchors.fill: parent
        live: false
        paintCursor: false
        visible: overlay.active

        onHasContentChanged: {
            if (!hasContent || !overlay.active || overlay.busy)
                return;

            if (overlay.mode === "output") {
                overlay.grab(Qt.rect(0, 0, overlay.width, overlay.height));
                return;
            }

            if (overlay.selecting)
                selectionArea.forceActiveFocus();
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.38)
        visible: overlay.selecting && frozen.hasContent
    }

    Rectangle {
        x: overlay.selX
        y: overlay.selY
        width: overlay.selW
        height: overlay.selH
        color: "transparent"
        border.width: 2
        border.color: Theme.accent
        visible: overlay.selecting && frozen.hasContent && overlay.selW > 0 && overlay.selH > 0
    }

    Text {
        visible: overlay.selecting && frozen.hasContent && overlay.selW > 0 && overlay.selH > 0
        x: overlay.selX
        y: Math.max(2, overlay.selY - 21)
        text: overlay.selW + " × " + overlay.selH
        font.family: Theme.mono
        font.pixelSize: Theme.barFontSize
        font.weight: Font.DemiBold
        color: Theme.accentSoft
    }

    MouseArea {
        id: selectionArea

        anchors.fill: parent
        enabled: overlay.selecting && frozen.hasContent && !overlay.busy
        hoverEnabled: true
        cursorShape: Qt.CrossCursor
        focus: enabled
        z: 3

        onPressed: mouse => {
            overlay.dragStart = Qt.point(mouse.x, mouse.y);
            overlay.dragging = true;
            overlay.updateSelection(overlay.dragStart, overlay.dragStart);
        }

        onPositionChanged: mouse => {
            if (overlay.dragging)
                overlay.updateSelection(overlay.dragStart, Qt.point(mouse.x, mouse.y));
        }

        onReleased: mouse => {
            if (!overlay.dragging)
                return;

            overlay.dragging = false;
            overlay.updateSelection(overlay.dragStart, Qt.point(mouse.x, mouse.y));

            if (overlay.selW < 4 || overlay.selH < 4) {
                overlay.notify("Screenshot cancelled", "The selected region was too small.", "normal");
                ScreenshotService.clear();
                return;
            }

            overlay.grab(Qt.rect(overlay.selX, overlay.selY,
                overlay.selW, overlay.selH));
        }

        Keys.onPressed: event => {
            if (event.key !== Qt.Key_Escape)
                return;
            event.accepted = true;
            ScreenshotService.clear();
        }
    }
}
