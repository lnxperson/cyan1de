import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Quickshell.Wayland
import "shared"

Rectangle {
    id: root

    property int padding: 16
    default property alias content: column.data

    // PopupWindow visibility is a hard cut, so the surface owns a short
    // reveal animation and delays the actual window hide until it finishes.
    property var window: null
    // Action popups live inside one persistent PopupWindow. The host controls
    // that window's visibility so one surface's hide timer cannot close another.
    property var controller: null
    property var owner: null
    property bool manageWindow: true
    property real reveal: 0
    property bool closing: false
    // The frame appears first; content is revealed once the opening animation
    // is nearly finished.
    readonly property bool contentRevealed: root.reveal > 0.8

    // A switch snaps the frame instead of replaying the opening scale/fade on
    // the incoming panel. Fresh opens keep the normal reveal animation.
    property bool instantReveal: false
    property int hideDelay: Theme.motionFast + 20

    // Keyboard navigation lives here so every popup gets the same Tab/arrow
    // behaviour without each popup owning its own key handling.
    property bool keyboardNavigation: true
    property bool keyboardPassthrough: false
    property int keyboardIndex: -1
    // Focus rings are a keyboard-navigation affordance. Opening a popup preps
    // the first target for Enter, but must not paint an outline until the user
    // actually navigates with Tab/Backtab or the arrow keys.
    property bool showFocusOutline: false
    focus: true
    activeFocusOnTab: false

    readonly property string attachEdge: root.window && root.window.bar
        ? root.window.bar.edge : ""
    // Unified layouts attach their popups to the bar. The window is widened by
    // the fillet radius on the shared edge so the concave corners can flare
    // out to meet the bar without shrinking the content, and the popup is
    // wrapped in the same panel-coloured rim the wrap frame uses.
    readonly property bool attached: Theme.unifiedSectionPills
        && root.window !== null && root.window.bar !== undefined
        && root.window.bar !== null
    readonly property int filletRadius: root.attached
        ? Math.max(0, Theme.panelRadius) : 0
    readonly property bool attachHorizontal: root.attachEdge === "top"
        || root.attachEdge === "bottom"
    readonly property int wrapWidth: 2
    readonly property int contentPadX: root.padding
        + (root.attached && root.attachHorizontal ? root.filletRadius : 0)
    readonly property int contentPadY: root.padding
        + (root.attached && !root.attachHorizontal ? root.filletRadius : 0)

    // Screen capture behind the popup. A popup window is small, so the
    // capture item is made screen-sized and moved by its global position:
    // GlassSurface then reads a crop of it. The surface is kept invisible
    // until the first frame arrives, so the capture never contains the popup
    // itself; the live capture is then stopped and the clean frame is frozen
    // under the glass.
    readonly property var popupScreen: root.window
        ? root.window.screen : (root.window && root.window.bar
            ? root.window.bar.screen : null)
    readonly property real popupScreenX: {
        const w = root.window;
        if (!w)
            return 0;
        const bar = w.bar || (w.ownerWindow || null);
        const origin = bar && bar.screenOriginX !== undefined
            ? bar.screenOriginX : 0;
        return origin + (w.relativeX !== undefined ? w.relativeX : 0);
    }
    readonly property real popupScreenY: {
        const w = root.window;
        if (!w)
            return 0;
        const bar = w.bar || (w.ownerWindow || null);
        const origin = bar && bar.screenOriginY !== undefined
            ? bar.screenOriginY : 0;
        return origin + (w.relativeY !== undefined ? w.relativeY : 0);
    }
    readonly property int glassX: root.attached
        ? root.filletRadius + root.wrapWidth : 0
    readonly property int glassY: root.attached ? root.wrapWidth : 0
    readonly property int glassWidth: Math.max(0, root.width - glassX * 2)
    readonly property int glassHeight: Math.max(0, root.height - glassY * 2)
    readonly property int glassRadius: root.attached
        ? Math.max(0, Theme.panelRadius - root.wrapWidth) : Theme.panelRadius

    readonly property int enterX: root.attachEdge === "left"
        ? -Theme.motionEnterOffset
        : (root.attachEdge === "right" ? Theme.motionEnterOffset : 0)
    readonly property int enterY: root.attachEdge === "top"
        ? -Theme.motionEnterOffset
        : (root.attachEdge === "bottom" ? Theme.motionEnterOffset : 0)

    radius: root.attached ? 0 : Theme.panelRadius
    color: root.attached ? "transparent" : Theme.popupFill(Theme.surface)
    border.width: (root.attached || Theme.glassEnabled) ? 0 : 1
    border.color: Theme.border

    opacity: root.reveal
    scale: Theme.motionEnterScale + (1 - Theme.motionEnterScale) * root.reveal
    transform: Translate {
        x: root.enterX * (1 - root.reveal)
        y: root.enterY * (1 - root.reveal)
    }

    Behavior on reveal {
        enabled: !root.instantReveal
        NumberAnimation {
            duration: root.closing ? Theme.motionFast : Theme.motionBase
            easing.type: Easing.OutCubic
        }
    }

    function focusedItem() {
        const list = root.sortedCandidates();
        if (root.keyboardIndex >= 0 && root.keyboardIndex < list.length)
            return list[root.keyboardIndex];
        const active = Window.window ? Window.window.activeFocusItem : null;
        return active && list.indexOf(active) >= 0 ? active : null;
    }

    function isTextEntry(item) {
        if (!item)
            return false;
        try {
            return typeof item.cursorPosition === "number"
                || typeof item.echoMode === "number";
        } catch (e) {
            return false;
        }
    }

    function isActuallyVisible(item) {
        let cur = item;
        while (cur && cur !== root) {
            if (!cur.visible || cur.enabled === false || cur.opacity <= 0.001)
                return false;
            cur = cur.parent;
        }
        return true;
    }

    function collectFocusable(item, out) {
        const children = item.children || [];
        for (let i = 0; i < children.length; i++) {
            const child = children[i];
            if (child.activeFocusOnTab === true
                && child.enabled !== false
                && root.isActuallyVisible(child))
                out.push(child);
            root.collectFocusable(child, out);
        }
    }

    function focusCandidates() {
        const out = [];
        root.collectFocusable(root, out);
        return out;
    }

    function rectOf(item) {
        const p = item.mapToItem(root, 0, 0);
        return {
            x: p.x, y: p.y,
            w: item.width, h: item.height,
            cx: p.x + item.width / 2,
            cy: p.y + item.height / 2
        };
    }

    function readingOrder(a, b) {
        const ra = root.rectOf(a);
        const rb = root.rectOf(b);
        if (Math.abs(ra.y - rb.y) > 8)
            return ra.y - rb.y;
        return ra.x - rb.x;
    }

    function sortedCandidates() {
        return root.focusCandidates().sort(root.readingOrder);
    }

    function applyKeyboardFocus() {
        const list = root.sortedCandidates();
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (typeof item.keyboardFocused !== "undefined")
                item.keyboardFocused = root.showFocusOutline
                    && i === root.keyboardIndex
                    && !root.isTextEntry(item);
        }
    }

    function clearKeyboardFocus() {
        root.keyboardIndex = -1;
        root.showFocusOutline = false;
        root.applyKeyboardFocus();
    }

    function focusItem(item) {
        if (!item)
            return false;
        const list = root.sortedCandidates();
        const index = list.indexOf(item);
        if (index < 0)
            return false;
        root.keyboardIndex = index;
        if (root.isTextEntry(item))
            item.forceActiveFocus(Qt.TabFocusReason);
        root.applyKeyboardFocus();
        return true;
    }

    function focusFirst() {
        const list = root.sortedCandidates();
        if (list.length)
            root.focusItem(list[0]);
        else
            root.clearKeyboardFocus();
    }

    function moveFocus(delta) {
        const list = root.sortedCandidates();
        if (!list.length)
            return;
        let index = root.keyboardIndex;
        if (index < 0 || index >= list.length)
            index = delta > 0 ? -1 : 0;
        index = (index + delta + list.length) % list.length;
        root.focusItem(list[index]);
    }

    function moveFocusDirection(key) {
        const list = root.sortedCandidates();
        if (!list.length)
            return;

        const current = root.focusedItem();
        if (!current) {
            root.focusItem(key === Qt.Key_Left || key === Qt.Key_Up
                ? list[list.length - 1] : list[0]);
            return;
        }

        const origin = root.rectOf(current);
        let best = null;
        let bestScore = Infinity;

        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (item === current)
                continue;
            const r = root.rectOf(item);
            let primary = 0;
            let cross = 0;

            if (key === Qt.Key_Right) {
                primary = r.cx - origin.cx;
                cross = Math.abs(r.cy - origin.cy);
            } else if (key === Qt.Key_Left) {
                primary = origin.cx - r.cx;
                cross = Math.abs(r.cy - origin.cy);
            } else if (key === Qt.Key_Down) {
                primary = r.cy - origin.cy;
                cross = Math.abs(r.cx - origin.cx);
            } else {
                primary = origin.cy - r.cy;
                cross = Math.abs(r.cx - origin.cx);
            }
            if (primary <= 1)
                continue;

            const score = primary + cross * 2;
            if (score < bestScore) {
                bestScore = score;
                best = item;
            }
        }

        if (!best)
            best = (key === Qt.Key_Left || key === Qt.Key_Up)
                ? list[list.length - 1] : list[0];
        root.focusItem(best);
    }

    function activateFocused() {
        const item = root.focusedItem();
        if (!item)
            return;
        if (typeof item.keyboardActivate === "function")
            item.keyboardActivate();
        else if (typeof item.clicked === "function")
            item.clicked();
    }

    function closeOwner() {
        if (root.owner && typeof root.owner.close === "function")
            root.owner.close();
    }

    function handleKey(event) {
        if (!root.keyboardNavigation || root.keyboardPassthrough
            || event.accepted)
            return;

        // Text fields keep their own cursor keys and Escape behaviour.
        if (root.isTextEntry(root.focusedItem()))
            return;

        if (event.key === Qt.Key_Escape) {
            root.closeOwner();
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
            || event.key === Qt.Key_Space) {
            root.activateFocused();
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            root.showFocusOutline = true;
            root.moveFocus(event.key === Qt.Key_Backtab
                || (event.modifiers & Qt.ShiftModifier) ? -1 : 1);
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Left || event.key === Qt.Key_Right
            || event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
            root.showFocusOutline = true;
            root.moveFocusDirection(event.key);
            event.accepted = true;
        }
    }

    Keys.onPressed: function (event) {
        root.handleKey(event);
    }

    // Wait for the frame to finish opening before rebuilding keyboard focus.
    Timer {
        id: openFocusTimer
        interval: Theme.motionBase + 20
        onTriggered: root.focusFirst()
    }

    Timer {
        id: hideTimer
        interval: root.hideDelay
        onTriggered: {
            if (root.controller)
                root.controller.surfaceHidden(root);
            else {
                if (root.owner)
                    root.owner.visible = false;
                if (root.manageWindow && root.window)
                    root.window.visible = false;
            }
            root.closing = false;
            root.instantReveal = false;
            root.showFocusOutline = false;
            root.z = 1;
            // The window is gone, so the frozen frame is no longer needed.
            root.glassCaptured = false;
            glassCapture.release();
        }
    }

    function ensureVisible() {
        if (root.controller)
            root.controller.ensureVisible();
        else if (root.manageWindow && root.window)
            root.window.visible = true;
    }

    function open() {
        hideTimer.stop();
        root.closing = false;
        root.instantReveal = false;
        root.showFocusOutline = false;
        root.z = 1;
        root.hideDelay = Theme.motionFast + 20;
        root.ensureVisible();
        if (Theme.glassEnabled && !root.glassCaptured)
            root.beginGlass();
        else
            root.reveal = 1;
        openFocusTimer.restart();
    }

    function close() {
        if (!root.window || !root.window.visible || root.closing)
            return;
        openFocusTimer.stop();
        glassSettleTimer.stop();
        glassCapture.end();
        root.glassCaptured = false;
        root.closing = true;
        root.hideDelay = Theme.motionFast + 20;
        root.reveal = 0;
        root.clearKeyboardFocus();
        hideTimer.start();
    }

    // Used when the PopupWindow is hidden outside of close(), for example by
    // the compositor dismissing it. Keeps the next open animated.
    function reset() {
        hideTimer.stop();
        openFocusTimer.stop();
        glassSettleTimer.stop();
        glassCapture.release();
        root.glassCaptured = false;
        root.closing = false;
        root.instantReveal = false;
        root.showFocusOutline = false;
        root.z = 1;
        root.reveal = 0;
        root.clearKeyboardFocus();
    }

    AttachedPopupShape {
        anchors.fill: parent
        z: -2
        visible: root.attached
        edge: root.attachEdge
        filletRadius: root.filletRadius
        // Follow the same corner radius as the panel and every other surface.
        cornerRadius: Theme.panelRadius
        fillColor: Theme.popupFill(Theme.surface)
        // Thin rim in the panel colour, wrapping the popup like the frame
        // wraps the screen in unified wrap mode.
        wrapColor: Theme.pillFill
        wrapWidth: root.wrapWidth
    }

    // Soft drop shadow, drawn inside the transparent popup surface. Attached
    // popups sit flush against the bar, so a drop shadow would draw a dark
    // seam where the two surfaces meet.
    Rectangle {
        anchors.fill: parent
        anchors.margins: -1
        z: -1
        visible: !root.attached
        radius: parent.radius + 1
        color: "#55000000"
    }

    // Fresh snapshot of the screen behind the popup. ScreenCapture recreates
    // it on every open so the glass can never show an old wallpaper or an old
    // workspace, and points of the capture are screen coordinates, matching
    // GlassSurface.sourceRect.
    ScreenCapture {
        id: glassCapture
        screen: root.popupScreen
        originX: root.popupScreenX
        originY: root.popupScreenY
        onCaptured: root.primeGlass()
    }

    property bool glassCaptured: false

    // Enabling glass while a popup is already visible needs one presented
    // frame with the popup cleared before capturing, otherwise the frame would
    // contain the popup itself and the shader would feed on its own output.
    Timer {
        id: glassSettleTimer
        interval: 100
        onTriggered: root.startGlassCapture()
    }

    // If liquid glass is enabled from Settings while this surface is already
    // open, recapture before showing the shader so it cannot contain itself.
    Connections {
        target: Theme
        function onGlassEnabledChanged() {
            if (Theme.glassEnabled && root.visible && !root.closing)
                root.beginGlass();
            else if (!Theme.glassEnabled) {
                glassSettleTimer.stop();
                glassCapture.release();
                root.glassCaptured = false;
                if (!root.closing)
                    root.reveal = 1;
            }
        }
    }

    function beginGlass() {
        if (!Theme.glassEnabled) {
            root.reveal = 1;
            return;
        }
        // Keep the whole surface transparent until the capture is ready: a
        // mapped-but-empty popup leaves no pixels in the compositor output.
        const wasVisible = root.reveal > 0.01;
        root.reveal = 0;
        glassSettleTimer.stop();
        glassCapture.end();
        root.glassCaptured = false;
        // A fresh open can capture immediately; the window is still
        // hidden. Only a surface that was already visible needs one
        // presented frame with the old content cleared first, or the
        // capture would contain the surface itself.
        // 50 ms lets the compositor map the transparent surface; an
        // already-visible surface needs a little longer to clear.
        glassSettleTimer.interval = wasVisible ? 100 : 50;
        glassSettleTimer.restart();
    }

    function startGlassCapture() {
        glassSettleTimer.stop();
        glassCapture.begin();
    }

    function primeGlass() {
        glassSettleTimer.stop();
        if (root.closing)
            return;
        root.glassCaptured = true;
        root.reveal = 1;
    }

    Rectangle {
        x: root.glassX
        y: root.glassY
        width: root.glassWidth
        height: root.glassHeight
        radius: root.glassRadius
        visible: Theme.glassEnabled && !glassCapture.hasContent
        color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
        z: -1
    }

    GlassSurface {
        x: root.glassX
        y: root.glassY
        width: root.glassWidth
        height: root.glassHeight
        radius: root.glassRadius
        active: Theme.glassEnabled && glassCapture.hasContent
        backdrop: glassCapture.view
        sourceRect: Qt.rect(root.popupScreenX + x, root.popupScreenY + y,
            width, height)
        margin: 48
        pad: 10
        blur: Theme.glassBlur
        tint: Theme.glassTint
        strength: Theme.glassStrength
        shadow: root.attached ? 0 : 1
        dark: !Theme.lightMode
        fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
        z: -1
    }

    Flickable {
        id: flick
        visible: root.contentRevealed
        anchors {
            fill: parent
            leftMargin: root.contentPadX
            rightMargin: root.contentPadX
            topMargin: root.contentPadY
            bottomMargin: root.contentPadY
        }
        clip: true
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: column.width
        contentHeight: Math.max(flick.height, column.implicitHeight)

        ColumnLayout {
            id: column
            width: flick.width
            height: Math.max(flick.height, implicitHeight)
            spacing: 12
        }
    }

    PopupDimOverlay {
        anchors.fill: parent
        radius: parent.radius
        reveal: root.reveal
        active: root.reveal > 0 && (!root.window || root.window.visible)
        attached: root.attached
        attachEdge: root.attachEdge
        filletRadius: root.filletRadius
        cornerRadius: Theme.panelRadius
        wrapWidth: root.wrapWidth
    }
}
