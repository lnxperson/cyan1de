import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "shared"

// cyan1de Store — pacman, AUR and Flatpak in one glass panel.
ShellRoot {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string python: "python3"
    readonly property string backendPath: decodeURIComponent(
        Qt.resolvedUrl("backend/store.py").toString().replace("file://", ""))
    readonly property string askpassPath: decodeURIComponent(
        Qt.resolvedUrl("askpass.sh").toString().replace("file://", ""))
    readonly property string askpassFile: "/tmp/cyan1de-store-askpass"

    readonly property int baseWidth: 1220
    readonly property int baseHeight: 780
    readonly property int sideWidth: 214

    property bool shown: false
    property bool closing: false
    property real reveal: 0
    property int page: 0
    property int previousPage: 0
    property bool swappingPages: false
    property bool navHighlightAnimate: false
    property rect navHighlightRect: Qt.rect(0, 0, 0, 0)
    property bool authViaAskpass: false
    property string query: ""
    property string inputText: ""
    property string filter: "all"
    property var apps: []
    property var installed: []
    property var selected: null
    property var storeSettings: ({ sources: { pacman: true, aur: true, flatpak: true },
        aurHelper: "auto", flatpakScope: "user", flatpakRemote: "flathub" })
    property var tools: ({})
    property bool loading: false
    property bool searching: false
    property string status: ""
    property bool statusError: false
    property string logText: ""
    property bool actionRunning: false
    property string actionKind: ""
    property string actionId: ""
    property string removeConfirm: ""
    property string searchSent: ""
    property string pendingSelect: ""
    property string actionSource: ""
    property bool authOpen: false
    property string authPassword: ""
    property string authPrompt: ""
    property var authCommand: []
    property string authKind: ""
    property string authTarget: ""
    property string authSource: ""

    readonly property var navItems: [
        { icon: "󰀻", label: "Browse", page: 0 },
        { icon: "󰄬", label: "Installed", page: 1 },
        { icon: "󰒓", label: "Settings", page: 2 }
    ]

    readonly property var filterItems: {
        const sources = root.storeSettings.sources || ({});
        const items = [{ id: "all", label: "All" }];
        if (sources.pacman !== false) items.push({ id: "pacman", label: "Official" });
        if (sources.aur !== false) items.push({ id: "aur", label: "AUR" });
        if (sources.flatpak !== false) items.push({ id: "flatpak", label: "Flatpak" });
        return items;
    }

    readonly property var visibleApps: {
        const list = root.apps || [];
        if (root.filter === "all") return list;
        return list.filter(function (app) { return app.source === root.filter; });
    }

    readonly property var visibleInstalled: {
        const list = root.installed || [];
        const term = root.query.trim().toLowerCase();
        if (!term) return list;
        return list.filter(function (app) {
            return (app.name || "").toLowerCase().indexOf(term) >= 0
                || (app.id || "").toLowerCase().indexOf(term) >= 0;
        });
    }

    readonly property bool canAur: (root.tools.aurMode || root.tools.aurHelper || "").length > 0
    readonly property bool canFlatpak: (root.tools.flatpak || "").length > 0

    Behavior on reveal {
        NumberAnimation {
            duration: root.closing ? Theme.motionFast : Theme.motionBase
            easing.type: Easing.OutCubic
        }
    }

    function syncNavHighlight() {
        const item = navRepeater.itemAt(root.page);
        if (!item) {
            root.navHighlightRect = Qt.rect(0, 0, 0, 0);
            return;
        }
        const pos = item.mapToItem(navColumn, 0, 0);
        root.navHighlightRect = Qt.rect(0, pos.y, navColumn.width, item.height);
        if (!root.navHighlightAnimate) {
            Qt.callLater(function () { root.navHighlightAnimate = true; });
        }
    }

    Component.onCompleted: Qt.callLater(root.syncNavHighlight)

    // ---------------------------------------------------------------------
    // Data
    // ---------------------------------------------------------------------
    function parse(text, fallback) {
        try {
            const value = JSON.parse(String(text));
            return value === null || value === undefined ? fallback : value;
        } catch (e) {
            return fallback;
        }
    }

    function open() {
        if (root.shown && !root.closing)
            return;
        hideTimer.stop();
        Theme.reload();
        root.page = 0;
        root.query = "";
        root.inputText = "";
        root.filter = "all";
        root.selected = null;
        root.logText = "";
        root.status = "";
        root.statusError = false;
        root.removeConfirm = "";
        root.actionRunning = false;
        root.closing = false;
        root.shown = true;
        root.reveal = 1;
        if (searchField)
            searchField.text = "";
        root.loadDetect();
        root.loadPopular();
        root.loadInstalled();
        Qt.callLater(function () {
            if (searchField) searchField.forceActiveFocus();
        });
    }

    function close() {
        if (!root.shown)
            return;
        root.closing = true;
        root.reveal = 0;
        root.selected = null;
        hideTimer.restart();
    }

    function toggle() {
        if (root.shown && !root.closing)
            root.close();
        else
            root.open();
    }

    function switchPage(index) {
        if (index < 0 || index >= root.navItems.length)
            return;
        const samePage = index === root.page;
        if (!samePage) {
            root.previousPage = root.page;
            root.page = index;
            root.swappingPages = true;
            pageSwapTimer.restart();
            Qt.callLater(root.syncNavHighlight);
        }
        root.selected = null;
        root.logText = "";
        root.status = "";
        root.removeConfirm = "";
        if (samePage && root.apps.length > 0) {
            if (searchField) {
                searchField.text = root.query;
                root.inputText = root.query;
                if (index !== 2)
                    searchField.forceActiveFocus();
            }
            return;
        }
        if (index === 1 && (root.installed || []).length === 0)
            root.loadInstalled();
        if (index === 0 && !root.loading) {
            if (root.query.trim().length > 0) root.runSearch();
            else root.loadPopular();
        }
        if (searchField) {
            searchField.text = root.query;
            root.inputText = root.query;
            if (index !== 2)
                searchField.forceActiveFocus();
        }
    }

    function focusSearch() {
        if (searchField) searchField.forceActiveFocus();
    }

    function loadDetect() {
        detectProc.running = false;
        detectProc.running = true;
    }

    function onDetect(text) {
        if (!String(text).trim()) return;
        const data = root.parse(text, null);
        if (!data || data.error) {
            root.status = data && data.error ? data.error : "Could not read the store tools";
            root.statusError = true;
            return;
        }
        if (data.settings) root.storeSettings = data.settings;
        if (data.tools) root.tools = data.tools;
    }

    function loadPopular() {
        root.loading = true;
        root.searching = false;
        root.apps = [];
        popularProc.running = false;
        popularProc.running = true;
    }

    function onPopular(text) {
        if (!String(text).trim()) return;
        const data = root.parse(text, null);
        root.loading = false;
        if (!data || data.error) {
            root.apps = [];
            root.status = data && data.error ? data.error : "Could not load packages";
            root.statusError = true;
            return;
        }
        root.apps = data.apps || [];
        if ((data.errors || []).length > 0) {
            root.status = data.errors[0];
            root.statusError = false;
        }
        root.tryPendingSelect();
    }

    function runSearch() {
        if (root.page !== 0)
            return;
        const term = root.query.trim();
        if (term.length === 0) {
            root.filter = "all";
            root.loadPopular();
            return;
        }
        root.loading = true;
        root.searching = true;
        root.apps = [];
        root.searchSent = term;
        searchProc.running = false;
        searchProc.command = [root.python, root.backendPath, "search", term];
        searchProc.running = true;
    }

    function onSearch(text) {
        if (!String(text).trim()) return;
        if (root.searchSent !== root.query.trim())
            return;
        const data = root.parse(text, null);
        root.loading = false;
        root.searching = false;
        if (!data || data.error) {
            root.apps = [];
            root.status = data && data.error ? data.error : "Search failed";
            root.statusError = true;
            return;
        }
        root.apps = data.apps || [];
        root.status = (data.errors || []).length > 0 ? data.errors[0] : "";
        root.statusError = false;
        root.tryPendingSelect();
    }

    function tryPendingSelect() {
        if (!root.pendingSelect) return;
        for (var i = 0; i < root.apps.length; i++) {
            const app = root.apps[i];
            if ((app.source + "/" + app.id) === root.pendingSelect) {
                root.selectApp(app);
                root.pendingSelect = "";
                return;
            }
        }
    }

    function loadInstalled() {
        installedProc.running = false;
        installedProc.running = true;
    }

    function onInstalled(text) {
        if (!String(text).trim()) return;
        const data = root.parse(text, null);
        if (data && !data.error) root.installed = data.apps || [];
    }

    function applySearch() {
        const term = root.inputText.trim();
        root.query = term;
        if (root.page === 0) {
            if (term.length === 0) root.loadPopular();
            else root.runSearch();
        }
    }

    function iconSource(app) {
        if (!app || !app.icon) return "";
        if (app.icon.indexOf("http") === 0 || app.icon.indexOf("/") === 0)
            return app.icon;
        return Quickshell.iconPath(app.icon, "application-x-executable");
    }

    function isInstalled(app) {
        if (!app) return false;
        const list = root.installed || [];
        for (var i = 0; i < list.length; i++) {
            if (list[i].source === app.source && list[i].id === app.id)
                return true;
        }
        return false;
    }

    function selectApp(app) {
        root.selected = app;
        root.logText = "";
        root.status = "";
        root.removeConfirm = "";
    }

    function needsPassword(app) {
        if (!app) return false;
        if (app.source === "pacman" || app.source === "aur") return true;
        return app.source === "flatpak" && root.storeSettings.flatpakScope === "system";
    }

    function sudoCommand(kind, app) {
        const scope = root.storeSettings.flatpakScope || "user";
        const remote = root.storeSettings.flatpakRemote || "flathub";
        if (app.source === "pacman") {
            if (kind === "remove")
                return ["sudo", "-S", "-p", "", "pacman", "-Rns", "--noconfirm", app.id];
            return ["sudo", "-S", "-p", "", "pacman", "-S", "--needed", "--noconfirm", app.id];
        }
        if (app.source === "flatpak") {
            if (kind === "remove")
                return ["sudo", "-S", "-p", "", "flatpak", "uninstall", "--system", "-y", app.id];
            return ["sudo", "-S", "-p", "", "flatpak", "install", "--system",
                "--noninteractive", "-y", remote, app.id];
        }
        if (app.source === "aur")
            return [];
        return [];
    }

    function openAuth(kind, app) {
        root.authKind = kind;
        root.authTarget = app.id;
        root.authSource = app.source;
        root.authPrompt = kind === "refresh"
            ? "Refresh package databases"
            : (kind === "remove" ? "Remove " : "Install ") + app.name;
        root.authCommand = root.sudoCommand(kind, app);
        root.authViaAskpass = app.source === "aur";
        root.authPassword = "";
        if (authField) authField.text = "";
        root.authOpen = true;
        Qt.callLater(function () { if (authField) authField.forceActiveFocus(); });
    }

    function cancelAuth() {
        root.authOpen = false;
        root.authPassword = "";
        root.authViaAskpass = false;
        root.actionRunning = false;
        if (authField) authField.text = "";
    }

    function submitAuth() {
        if (!root.authOpen || root.authPassword.length === 0)
            return;
        root.authOpen = false;
        root.actionRunning = true;
        root.actionKind = root.authKind;
        root.actionId = root.authTarget;
        root.actionSource = root.authSource;
        root.logText = "";
        root.status = "Authenticating…";
        root.statusError = false;
        if (root.authViaAskpass) {
            askpassWriteProc.running = false;
            askpassWriteProc.command = [
                "bash", "-c",
                "umask 077; mkdir -p \"$(dirname \"$1\")\"; IFS= read -r pw; printf '%s\\n' \"$pw\" > \"$1\"",
                "store-askpass", root.askpassFile
            ];
            askpassWriteProc.running = true;
            return;
        }
        sudoProc.running = false;
        sudoProc.command = root.authCommand;
        sudoProc.stdinEnabled = true;
        sudoProc.running = true;
    }

    function startAurAction() {
        root.actionRunning = true;
        root.status = "Working…";
        actionProc.running = false;
        actionProc.environment = {
            SUDO_ASKPASS: root.askpassPath,
            SUDO_ASKPASS_REQUIRE: "force"
        };
        actionProc.command = [root.python, root.backendPath,
            root.actionKind, root.actionSource, root.actionId];
        actionProc.running = true;
    }

    function startAction(kind, app) {
        if (root.actionRunning || !app)
            return;
        root.selected = app;
        root.actionKind = kind;
        root.actionId = app.id;
        root.actionSource = app.source;
        root.logText = "";
        root.status = "";
        root.statusError = false;
        if (root.needsPassword(app)) {
            root.openAuth(kind, app);
            return;
        }
        root.actionRunning = true;
        actionProc.running = false;
        actionProc.environment = {};
        actionProc.command = [root.python, root.backendPath, kind, app.source, app.id];
        actionProc.running = true;
    }

    function startRefresh(source) {
        if (root.actionRunning)
            return;
        root.actionKind = "refresh";
        root.actionId = source;
        root.actionSource = source;
        root.logText = "";
        root.status = "";
        root.statusError = false;
        if (source === "pacman") {
            root.openAuth("refresh", { source: "pacman", id: "pacman", name: "pacman databases" });
            return;
        }
        root.actionRunning = true;
        actionProc.running = false;
        actionProc.environment = {};
        actionProc.command = [root.python, root.backendPath, "refresh", source];
        actionProc.running = true;
    }

    function addFlathub() {
        if (root.actionRunning) return;
        root.status = "Adding the Flathub remote…";
        root.statusError = false;
        utilityProc.running = false;
        utilityProc.command = [root.python, root.backendPath, "add-flathub"];
        utilityProc.running = true;
    }

    function onUtilityFinished(text) {
        const data = root.parse(text, null);
        if (data && data.ok) {
            root.status = "Flathub is ready";
            root.statusError = false;
            root.loadDetect();
        } else {
            root.status = "Could not add Flathub";
            root.statusError = true;
        }
    }

    function addLog(line) {
        const text = String(line || "");
        if (!text.length) return;
        const lines = root.logText.length > 0 ? root.logText.split("\n") : [];
        lines.push(text);
        while (lines.length > 90) lines.shift();
        root.logText = lines.join("\n");
    }

    function onActionLine(line) {
        const value = root.parse(line, null);
        if (!value) {
            root.addLog(line);
            return;
        }
        if (value.type === "log") {
            root.addLog(value.text || "");
        } else if (value.type === "done") {
            root.finishAction(value.ok === true);
        }
    }

    function finishAction(ok) {
        if (!root.actionRunning)
            return;
        root.actionRunning = false;
        if (root.actionSource === "aur")
            askpassCleanupProc.running = true;
        root.authViaAskpass = false;
        const kind = root.actionKind;
        const target = root.actionId;
        let message = "";
        let failed = !ok;
        if (kind === "refresh") {
            message = ok ? "Package databases refreshed" : "Refresh failed";
        } else if (kind === "install") {
            message = ok ? "Installed " + target : "Install failed; see the log";
            if (ok && root.selected && root.selected.id === target) {
                root.selected = Object.assign({}, root.selected, { installed: true });
            }
        } else if (kind === "remove") {
            message = ok ? "Removed " + target : "Remove failed; see the log";
            if (ok && root.selected && root.selected.id === target) {
                root.selected = Object.assign({}, root.selected, { installed: false });
            }
        }
        root.status = message;
        root.statusError = failed;
        if (ok) {
            root.loadInstalled();
            if (root.page === 0) {
                if (root.query.trim().length === 0) root.loadPopular();
                else root.runSearch();
            }
        }
    }

    function requestRemove(app) {
        if (root.actionRunning || !app) return;
        const key = app.source + "/" + app.id;
        if (root.removeConfirm === key) {
            root.removeConfirm = "";
            root.startAction("remove", app);
        } else {
            root.removeConfirm = key;
            confirmTimer.restart();
        }
    }

    function saveSettings() {
        saveProc.running = false;
        saveProc.command = [root.python, root.backendPath, "save-settings",
            JSON.stringify(root.storeSettings)];
        saveProc.running = true;
    }

    function cloneSettings() {
        return JSON.parse(JSON.stringify(root.storeSettings));
    }

    function setSource(key, value) {
        const next = root.cloneSettings();
        if (!next.sources) next.sources = {};
        next.sources[key] = value;
        root.storeSettings = next;
        if (!value && root.filter === key) root.filter = "all";
        root.saveSettings();
        if (root.page === 0) {
            if (root.query.trim().length === 0) root.loadPopular();
            else root.runSearch();
        }
    }

    function setAurHelper(value) {
        const next = root.cloneSettings();
        next.aurHelper = value;
        root.storeSettings = next;
        root.saveSettings();
    }

    function setFlatpakScope(value) {
        const next = root.cloneSettings();
        next.flatpakScope = value;
        root.storeSettings = next;
        root.saveSettings();
    }

    // ---------------------------------------------------------------------
    // Window
    // ---------------------------------------------------------------------
    Timer {
        id: hideTimer
        interval: Theme.motionFast + 20
        onTriggered: {
            root.shown = false;
            root.closing = false;
        }
    }

    Timer {
        id: confirmTimer
        interval: 3500
        onTriggered: root.removeConfirm = ""
    }

    Timer {
        id: pageSwapTimer
        interval: Theme.motionBase + 40
        onTriggered: root.swappingPages = false
    }

    Process {
        id: detectProc
        command: [root.python, root.backendPath, "detect"]
        stdout: StdioCollector { onStreamFinished: root.onDetect(text) }
    }

    Process {
        id: popularProc
        command: [root.python, root.backendPath, "popular"]
        stdout: StdioCollector { onStreamFinished: root.onPopular(text) }
    }

    Process {
        id: searchProc
        command: []
        stdout: StdioCollector { onStreamFinished: root.onSearch(text) }
    }

    Process {
        id: installedProc
        command: [root.python, root.backendPath, "installed"]
        stdout: StdioCollector { onStreamFinished: root.onInstalled(text) }
    }

    Process {
        id: askpassWriteProc
        command: []
        stdinEnabled: true
        onStarted: {
            askpassWriteProc.write(root.authPassword + "\n");
            root.authPassword = "";
        }
        onExited: function (code) {
            if (code !== 0) {
                root.addLog("Could not prepare authentication.");
                root.finishAction(false);
                return;
            }
            root.startAurAction();
        }
    }

    Process {
        id: askpassCleanupProc
        command: ["rm", "-f", root.askpassFile]
    }

    Process {
        id: actionProc
        command: []
        environment: ({})
        stdout: SplitParser { onRead: function (line) { root.onActionLine(line) } }
        stderr: SplitParser { onRead: function (line) { root.onActionLine(line) } }
        onExited: function (code) { root.finishAction(code === 0) }
    }

    Process {
        id: sudoProc
        command: []
        stdinEnabled: true
        stdout: SplitParser { onRead: function (line) { root.addLog(line) } }
        stderr: SplitParser { onRead: function (line) { root.addLog(line) } }
        onStarted: {
            sudoProc.write(root.authPassword + "\n");
            root.authPassword = "";
        }
        onExited: function (code) { root.finishAction(code === 0) }
    }

    Process {
        id: saveProc
        command: []
        stdout: StdioCollector { onStreamFinished: {} }
    }

    Process {
        id: utilityProc
        command: []
        stdout: StdioCollector { onStreamFinished: root.onUtilityFinished(text) }
    }

    PanelWindow {
        id: window

        visible: root.shown
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusiveZone: 0
        color: "transparent"
        focusable: true

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-store-surface"
        WlrLayershell.keyboardFocus: root.shown
            ? WlrKeyboardFocus.Exclusive
            : WlrKeyboardFocus.None

        DesktopBackdrop {
            id: glassCapture
            screen: window.screen
            wallpaperSource: Theme.resolvedWallpaper.length > 0
                ? "file://" + Theme.resolvedWallpaper : ""
            wallpaperMode: Theme.wallpaperMode
            backgroundColor: Theme.bg
            active: root.shown
            opacity: 0.001
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        Rectangle {
            id: card

            readonly property real fitScale: Math.max(0.1, Math.min(1,
                (window.width - 80) / root.baseWidth,
                (window.height - 60) / root.baseHeight))

            width: root.baseWidth
            height: root.baseHeight
            anchors.centerIn: parent
            radius: Theme.panelRadius
            color: Theme.glassEnabled ? "transparent" : Theme.surface
            border.width: Theme.glassEnabled ? 0 : 1
            border.color: Theme.border
            opacity: root.reveal
            scale: fitScale * (Theme.motionEnterScale
                + (1 - Theme.motionEnterScale) * root.reveal)
            transform: Translate {
                y: -(1 - root.reveal) * Theme.motionEnterOffset * card.fitScale
            }

            Loader {
                anchors.fill: parent
                active: Theme.glassEnabled && root.shown
                sourceComponent: Component {
                    GlassSurface {
                        anchors.fill: parent
                        radius: card.radius
                        active: Theme.glassEnabled
                        backdrop: glassCapture
                        hideBackdrop: false
                        sourceRect: {
                            const p = card.mapToItem(window.contentItem, 0, 0);
                            const s = card.scale;
                            return Qt.rect(p.x, p.y, card.width * s, card.height * s);
                        }
                        margin: 48
                        pad: 10
                        blur: Theme.glassBlur * 1.4
                        tint: Math.min(0.55, Theme.glassTint + 0.18)
                        tintColor: Theme.surface
                        lighten: Theme.lightMode ? 0 : 0.02
                        grain: 0
                        lift: Theme.glassLift * 0.8
                        strength: Theme.glassStrength
                        dark: !Theme.lightMode
                        fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.92)
                        z: -1
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: Math.max(0, card.radius - 1)
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b,
                    Theme.lightMode ? 0.62 : 0.74)
                z: -0.5
            }

            MouseArea { anchors.fill: parent }

            Shortcut {
                sequence: "Ctrl+F"
                enabled: root.shown
                onActivated: root.focusSearch()
            }

            Shortcut {
                sequence: "Escape"
                enabled: root.shown
                onActivated: {
                    if (root.authOpen) root.cancelAuth();
                    else if (root.selected) root.selected = null;
                    else root.close();
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 0

                // ---------------------------------------------------------
                // Sidebar
                // ---------------------------------------------------------
                Item {
                    Layout.preferredWidth: root.sideWidth
                    Layout.fillHeight: true

                    Rectangle {
                        id: navHighlight
                        y: navColumn.y + root.navHighlightRect.y
                        width: navColumn.width
                        height: root.navHighlightRect.height
                        radius: Theme.controlRadius
                        color: Theme.active
                        visible: root.navHighlightRect.height > 0
                        z: -1

                        Behavior on y {
                            enabled: root.navHighlightAnimate
                            NumberAnimation {
                                duration: Theme.motionBase
                                easing.type: Easing.OutCubic
                            }
                        }

                        Behavior on height {
                            enabled: root.navHighlightAnimate
                            NumberAnimation {
                                duration: Theme.motionBase
                                easing.type: Easing.OutCubic
                            }
                        }

                        Rectangle {
                            width: 3
                            height: 18
                            radius: 2
                            color: Theme.accent
                            anchors.left: parent.left
                            anchors.leftMargin: 1
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Column {
                        id: navColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 4
                        spacing: 4

                        Row {
                            width: parent.width
                            spacing: 10
                            x: 5
                            bottomPadding: 18

                            Rectangle {
                                width: 30
                                height: 30
                                radius: 8
                                color: Theme.accent
                                Text {
                                    anchors.centerIn: parent
                                    text: "󰏗"
                                    font.family: Theme.font
                                    font.pixelSize: 15
                                    color: Theme.accentInk
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                Text {
                                    text: "cyan1de"
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    color: Theme.text
                                }
                                Text {
                                    text: "store"
                                    font.family: Theme.mono
                                    font.pixelSize: 9
                                    color: Theme.dim
                                }
                            }
                        }

                        Repeater {
                            id: navRepeater
                            model: root.navItems
                            delegate: NavItem {
                                width: navColumn.width
                                icon: modelData.icon
                                label: modelData.label
                                active: root.page === modelData.page
                                onClicked: root.switchPage(modelData.page)
                            }
                        }
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        spacing: 6

                        Rectangle {
                            width: parent.width
                            height: 1
                            color: Theme.border
                        }

                        Text {
                            text: "pacman · AUR · flatpak"
                            font.family: Theme.mono
                            font.pixelSize: 9
                            color: Theme.dim
                            x: 6
                        }

                        Text {
                            text: root.canAur
                                ? "AUR via " + (root.tools.aurHelper || root.tools.aurMode)
                                : "AUR unavailable"
                            font.family: Theme.mono
                            font.pixelSize: 9
                            color: root.canAur ? Theme.subtext : Theme.yellow
                            x: 6
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    color: Theme.border
                }

                // ---------------------------------------------------------
                // Main
                // ---------------------------------------------------------
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 10

                        Rectangle {
                            visible: root.page !== 2
                            Layout.fillWidth: true
                            height: 40
                            radius: 8
                            color: Qt.rgba(Theme.surfaceAlt.r, Theme.surfaceAlt.g, Theme.surfaceAlt.b, 0.78)
                            border.width: 1
                            border.color: Theme.border

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 11
                                anchors.rightMargin: 8
                                spacing: 8

                                Text {
                                    text: "󰍉"
                                    font.family: Theme.font
                                    font.pixelSize: 14
                                    color: Theme.dim
                                }

                                TextField {
                                    id: searchField
                                    Layout.fillWidth: true
                                    placeholderText: root.page === 1
                                        ? "Filter installed packages"
                                        : "Search official repositories, AUR and Flathub"
                                    placeholderTextColor: Theme.dim
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 12
                                    selectByMouse: true
                                    background: null
                                    padding: 0
                                    onTextChanged: {
                                        root.inputText = text;
                                    }
                                    onAccepted: {
                                        root.applySearch();
                                    }
                                }

                                Text {
                                    visible: root.query.length > 0
                                    text: "󰅖"
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    color: Theme.dim
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            searchField.text = "";
                                            root.inputText = "";
                                            root.query = "";
                                            root.applySearch();
                                            searchField.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }

                        Row {
                            visible: root.page === 0
                            spacing: 5
                            height: 24

                            Repeater {
                                model: root.filterItems
                                delegate: Rectangle {
                                    width: chipText.implicitWidth + 18
                                    height: 24
                                    radius: 6
                                    color: root.filter === modelData.id
                                        ? Theme.active
                                        : (chipHover.containsMouse ? Theme.hover : "transparent")
                                    border.width: 1
                                    border.color: root.filter === modelData.id
                                        ? Theme.accent : Theme.border

                                    Text {
                                        id: chipText
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        font.family: Theme.font
                                        font.pixelSize: 9
                                        color: root.filter === modelData.id
                                            ? Theme.text : Theme.subtext
                                    }

                                    MouseArea {
                                        id: chipHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.filter = modelData.id
                                    }
                                }
                            }

                            Item { width: 1; height: 1 }

                            Text {
                                text: root.page === 0 && root.query.length > 0
                                    ? root.visibleApps.length + " results" : ""
                                font.family: Theme.mono
                                font.pixelSize: 9
                                color: Theme.dim
                                anchors.verticalCenter: parent.verticalCenter
                                x: 8
                            }
                        }

                        Text {
                            visible: root.status.length > 0
                            Layout.fillWidth: true
                            text: root.status
                            elide: Text.ElideRight
                            font.family: Theme.mono
                            font.pixelSize: 9
                            color: root.statusError ? Theme.red : Theme.subtext
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            // -------------------------------------------------
                            // Browse
                            // -------------------------------------------------
                            RowLayout {
                                anchors.fill: parent
                                visible: root.page === 0
                                    || (root.swappingPages && root.previousPage === 0)
                                enabled: root.page === 0
                                opacity: root.page === 0 ? 1 : 0
                                x: root.page === 0 ? 0 : 10
                                z: root.page === 0 ? 1 : 0
                                spacing: 14

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.motionFast
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on x {
                                    NumberAnimation {
                                        duration: Theme.motionFast
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    GridView {
                                        id: grid
                                        anchors.fill: parent
                                        clip: true
                                        cellWidth: Math.max(220,
                                            Math.floor(width / (root.selected ? 2 : 3)))
                                        cellHeight: 162
                                        model: root.visibleApps
                                        delegate: AppCard {
                                            width: grid.cellWidth - 12
                                            height: grid.cellHeight - 12
                                            app: modelData
                                            installed: root.isInstalled(modelData)
                                            iconSource: root.iconSource(modelData)
                                            selected: root.selected !== null
                                                && root.selected.source === modelData.source
                                                && root.selected.id === modelData.id
                                            onClicked: root.selectApp(modelData)
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: root.loading
                                        text: "loading…"
                                        font.family: Theme.mono
                                        font.pixelSize: 11
                                        color: Theme.dim
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !root.loading && root.visibleApps.length === 0
                                        text: root.query.length > 0
                                            ? "Nothing matched \"" + root.query + "\""
                                            : "No packages available"
                                        font.family: Theme.font
                                        font.pixelSize: 11
                                        color: Theme.dim
                                    }
                                }

                                Rectangle {
                                    visible: root.selected !== null
                                    Layout.preferredWidth: 350
                                    Layout.fillHeight: true
                                    radius: 10
                                    color: Qt.rgba(Theme.surfaceAlt.r, Theme.surfaceAlt.g, Theme.surfaceAlt.b, 0.86)
                                    border.width: 1
                                    border.color: Theme.border

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 16
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            AppIcon {
                                                width: 42
                                                height: 42
                                                source: root.iconSource(root.selected)
                                                name: root.selected ? root.selected.name : ""
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: root.selected ? root.selected.name : ""
                                                elide: Text.ElideRight
                                                font.family: Theme.font
                                                font.pixelSize: 16
                                                font.weight: Font.Bold
                                                color: Theme.text
                                            }

                                            Text {
                                                text: "󰅖"
                                                font.family: Theme.font
                                                font.pixelSize: 14
                                                color: Theme.dim
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.selected = null
                                                }
                                            }
                                        }

                                        Row {
                                            spacing: 8
                                            SourceBadge {
                                                source: root.selected ? root.selected.source : ""
                                            }
                                            Text {
                                                visible: root.isInstalled(root.selected)
                                                text: "installed"
                                                font.family: Theme.mono
                                                font.pixelSize: 8
                                                color: Theme.green
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: root.selected ? (root.selected.description || "No description") : ""
                                            wrapMode: Text.WordWrap
                                            font.family: Theme.font
                                            font.pixelSize: 10
                                            lineHeight: 1.5
                                            color: Theme.subtext
                                            maximumLineCount: 5
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: root.selected
                                                ? (root.selected.version || "—")
                                                    + (root.selected.repo ? "  ·  " + root.selected.repo : "")
                                                : ""
                                            font.family: Theme.mono
                                            font.pixelSize: 9
                                            color: Theme.dim
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            visible: root.selected && root.selected.source === "aur"
                                            Layout.fillWidth: true
                                            text: root.selected
                                                ? (root.selected.votes || 0) + " votes  ·  popularity "
                                                    + (root.selected.popularity || 0).toFixed(2)
                                                : ""
                                            font.family: Theme.mono
                                            font.pixelSize: 9
                                            color: Theme.dim
                                        }

                                        Item { Layout.fillHeight: true }

                                        Text {
                                            visible: root.logText.length > 0 || root.actionRunning
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 100
                                            text: root.logText.length > 0 ? root.logText
                                                : "Starting…"
                                            clip: true
                                            wrapMode: Text.WrapAnywhere
                                            verticalAlignment: Text.AlignBottom
                                            font.family: Theme.mono
                                            font.pixelSize: 8
                                            color: Theme.dim
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            StoreButton {
                                                Layout.fillWidth: true
                                                label: root.selected && root.selected.installed
                                                    ? "Installed"
                                                    : (root.selected && root.selected.installable === false
                                                        ? "Unavailable"
                                                        : (root.actionRunning ? "Working…" : "Install"))
                                                enabled: root.selected !== null
                                                    && !root.selected.installed
                                                    && root.selected.installable !== false
                                                    && !root.actionRunning
                                                onClicked: root.startAction("install", root.selected)
                                            }

                                            StoreButton {
                                                visible: root.selected !== null && root.isInstalled(root.selected)
                                                Layout.preferredWidth: 92
                                                primary: false
                                                label: root.selected && root.selected.protected
                                                    ? "Required"
                                                    : (root.selected
                                                        && root.removeConfirm === root.selected.source + "/" + root.selected.id
                                                        ? "Confirm" : "Remove")
                                                enabled: !root.actionRunning
                                                    && root.selected !== null
                                                    && root.selected.protected !== true
                                                onClicked: root.requestRemove(root.selected)
                                            }
                                        }
                                    }
                                }
                            }

                            // -------------------------------------------------
                            // Installed
                            // -------------------------------------------------
                            ListView {
                                id: installedList
                                anchors.fill: parent
                                visible: root.page === 1
                                    || (root.swappingPages && root.previousPage === 1)
                                enabled: root.page === 1
                                opacity: root.page === 1 ? 1 : 0
                                x: root.page === 1 ? 0 : 10
                                z: root.page === 1 ? 1 : 0
                                clip: true
                                spacing: 6
                                model: root.visibleInstalled

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.motionFast
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on x {
                                    NumberAnimation {
                                        duration: Theme.motionFast
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                delegate: Rectangle {
                                    width: installedList.width
                                    height: 54
                                    radius: 8
                                    color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.72)
                                    border.width: 1
                                    border.color: Theme.border

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 8
                                        spacing: 10

                                        AppIcon {
                                            width: 30
                                            height: 30
                                            source: root.iconSource(modelData)
                                            name: modelData.name
                                        }

                                        SourceBadge {
                                            source: modelData.source
                                            Layout.alignment: Qt.AlignVCenter
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            elide: Text.ElideRight
                                            font.family: Theme.font
                                            font.pixelSize: 12
                                            color: Theme.text
                                        }

                                        Text {
                                            text: modelData.version || ""
                                            font.family: Theme.mono
                                            font.pixelSize: 9
                                            color: Theme.dim
                                        }

                                        StoreButton {
                                            Layout.preferredWidth: 88
                                            label: modelData.protected
                                                ? "Required"
                                                : (root.removeConfirm === modelData.source + "/" + modelData.id
                                                    ? "Confirm" : "Remove")
                                            primary: false
                                            enabled: !root.actionRunning && !modelData.protected
                                            onClicked: root.requestRemove(modelData)
                                        }
                                    }
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: root.page === 1 && root.visibleInstalled.length === 0
                                text: root.query.length > 0
                                    ? "No installed package matches"
                                    : "Nothing installed"
                                font.family: Theme.font
                                font.pixelSize: 11
                                color: Theme.dim
                            }

                            // -------------------------------------------------
                            // Settings
                            // -------------------------------------------------
                            Flickable {
                                anchors.fill: parent
                                visible: root.page === 2
                                    || (root.swappingPages && root.previousPage === 2)
                                enabled: root.page === 2
                                opacity: root.page === 2 ? 1 : 0
                                x: root.page === 2 ? 0 : 10
                                z: root.page === 2 ? 1 : 0
                                clip: true
                                contentWidth: width
                                contentHeight: settingsColumn.height + 24

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.motionFast
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on x {
                                    NumberAnimation {
                                        duration: Theme.motionFast
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                ColumnLayout {
                                    id: settingsColumn
                                    width: parent.width
                                    spacing: 14

                                    Text {
                                        text: "Store settings"
                                        font.family: Theme.font
                                        font.pixelSize: 16
                                        font.weight: Font.Bold
                                        color: Theme.text
                                    }

                                    Text {
                                        text: "Sources"
                                        font.family: Theme.mono
                                        font.pixelSize: 9
                                        color: Theme.accent
                                    }

                                    SettingToggle {
                                        Layout.fillWidth: true
                                        label: "Official repositories"
                                        description: "Search and install packages with pacman."
                                        checked: root.storeSettings.sources.pacman !== false
                                        onToggled: function (value) { root.setSource("pacman", value); }
                                    }

                                    SettingToggle {
                                        Layout.fillWidth: true
                                        label: "AUR"
                                        description: "Search the Arch User Repository. Installs run here with yay, paru or makepkg."
                                        checked: root.storeSettings.sources.aur !== false
                                        onToggled: function (value) { root.setSource("aur", value); }
                                    }

                                    SettingToggle {
                                        Layout.fillWidth: true
                                        label: "Flatpak"
                                        description: "Search Flathub and install per-user Flatpak apps."
                                        checked: root.storeSettings.sources.flatpak !== false
                                        onToggled: function (value) { root.setSource("flatpak", value); }
                                    }

                                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border }

                                    Text {
                                        text: "Install behaviour"
                                        font.family: Theme.mono
                                        font.pixelSize: 9
                                        color: Theme.accent
                                    }

                                    SettingChoice {
                                        Layout.fillWidth: true
                                        label: "AUR helper"
                                        description: root.canAur
                                            ? (root.tools.aurHelper
                                                ? "Detected: " + root.tools.aurHelper
                                                : "No helper; using git + makepkg inside the store.")
                                            : "Install yay, paru or base-devel + git to use AUR."
                                        options: [
                                            { value: "auto", label: "Auto" },
                                            { value: "yay", label: "yay" },
                                            { value: "paru", label: "paru" }
                                        ]
                                        value: root.storeSettings.aurHelper || "auto"
                                        onChosen: function (value) { root.setAurHelper(value); }
                                    }

                                    SettingChoice {
                                        Layout.fillWidth: true
                                        label: "Flatpak scope"
                                        description: "User installs do not need a password. System installs ask inside the store."
                                        options: [
                                            { value: "user", label: "User" },
                                            { value: "system", label: "System" }
                                        ]
                                        value: root.storeSettings.flatpakScope || "user"
                                        onChosen: function (value) { root.setFlatpakScope(value); }
                                    }

                                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border }

                                    Text {
                                        text: "Maintenance"
                                        font.family: Theme.mono
                                        font.pixelSize: 9
                                        color: Theme.accent
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        StoreButton {
                                            label: "Refresh pacman"
                                            primary: false
                                            enabled: !root.actionRunning
                                            onClicked: root.startRefresh("pacman")
                                        }

                                        StoreButton {
                                            label: "Refresh Flatpak"
                                            primary: false
                                            enabled: !root.actionRunning && root.canFlatpak
                                            onClicked: root.startRefresh("flatpak")
                                        }

                                        StoreButton {
                                            label: "Add Flathub"
                                            primary: false
                                            enabled: !root.actionRunning && root.canFlatpak
                                            onClicked: root.addFlathub()
                                        }
                                    }

                                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border }

                                    Text {
                                        text: "Tools"
                                        font.family: Theme.mono
                                        font.pixelSize: 9
                                        color: Theme.accent
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "pacman  " + (root.tools.pacman ? "ready" : "missing") + "\n"
                                            + "AUR     " + (root.canAur ? root.tools.aurHelper : "not installed") + "\n"
                                            + "Flatpak " + (root.canFlatpak ? root.tools.flatpak : "not installed")
                                        font.family: Theme.mono
                                        font.pixelSize: 10
                                        lineHeight: 1.6
                                        color: Theme.subtext
                                    }

                                    Text {
                                        visible: root.status.length > 0
                                        Layout.fillWidth: true
                                        text: root.status
                                        wrapMode: Text.WordWrap
                                        font.family: Theme.mono
                                        font.pixelSize: 9
                                        color: root.statusError ? Theme.red : Theme.subtext
                                    }

                                    Item { Layout.fillHeight: true }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: card.radius
                color: Qt.rgba(0, 0, 0, 0.55)
                visible: root.authOpen
                z: 100

                MouseArea { anchors.fill: parent }

                Rectangle {
                    width: 380
                    height: 270
                    anchors.centerIn: parent
                    radius: 10
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 10

                        Text {
                            text: "Authentication required"
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: Font.Bold
                            color: Theme.text
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.authPrompt
                            wrapMode: Text.WordWrap
                            font.family: Theme.font
                            font.pixelSize: 10
                            color: Theme.subtext
                        }

                        TextField {
                            id: authField
                            Layout.fillWidth: true
                            height: 36
                            placeholderText: "Password"
                            placeholderTextColor: Theme.dim
                            echoMode: TextInput.Password
                            color: Theme.text
                            font.family: Theme.mono
                            font.pixelSize: 12
                            selectByMouse: true
                            background: Rectangle {
                                radius: 6
                                color: Theme.surfaceAlt
                                border.width: 1
                                border.color: Theme.border
                            }
                            onTextChanged: root.authPassword = text
                            onAccepted: root.submitAuth()
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Your password is used only for this action."
                            wrapMode: Text.WordWrap
                            font.family: Theme.mono
                            font.pixelSize: 8
                            color: Theme.dim
                        }

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Item { Layout.fillWidth: true }

                            StoreButton {
                                label: "Cancel"
                                primary: false
                                Layout.preferredWidth: 84
                                onClicked: root.cancelAuth()
                            }

                            StoreButton {
                                label: "Authenticate"
                                Layout.preferredWidth: 110
                                enabled: root.authPassword.length > 0
                                onClicked: root.submitAuth()
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "store"
        function open(): void { root.open() }
        function close(): void { root.close() }
        function toggle(): void { root.toggle() }
        function page(index: int): void { root.open(); root.switchPage(index); }
        function install(): void {
            if (root.selected) root.startAction("install", root.selected);
        }
        function select(source: string, id: string): void {
            root.open();
            root.switchPage(0);
            root.pendingSelect = source + "/" + id;
            root.tryPendingSelect();
        }
        function search(term: string): void {
            root.open();
            root.switchPage(0);
            if (searchField) searchField.text = term;
            root.inputText = term;
            root.query = term;
            root.applySearch();
        }
    }
}
