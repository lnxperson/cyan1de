pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live theme singleton. Reads ~/.config/quickshell/settings.json and updates
// every bound property when the settings app writes a new version.
QtObject {
    id: root

    property var data: ({})
    property var barData: data.bar || ({})
    property var pillData: barData.pills || ({})
    property var elementData: barData.elements || ({})

    readonly property var elementLayout: {
        const fallback = {
            left: ["appMenu", "workspaces"],
            center: ["clock"],
            right: ["tray", "bluetooth", "network", "volume",
                    "brightness", "battery", "power"]
        };
        const saved = barData.elementLayout;
        if (!saved || typeof saved !== "object")
            return fallback;
        const keys = ["appMenu", "workspaces", "clock", "tray", "bluetooth",
                      "network", "volume", "brightness", "battery", "power"];
        const sectionOf = {
            appMenu: "left", workspaces: "left", clock: "center",
            tray: "right", bluetooth: "right", network: "right",
            volume: "right", brightness: "right", battery: "right", power: "right"
        };
        const seen = {};
        const out = { left: [], center: [], right: [] };
        const sections = ["left", "center", "right"];
        for (let s = 0; s < sections.length; s++) {
            const section = sections[s];
            const list = Array.isArray(saved[section]) ? saved[section] : fallback[section];
            for (let i = 0; i < list.length; i++) {
                const key = list[i];
                if (keys.indexOf(key) < 0 || seen[key])
                    continue;
                out[section].push(key);
                seen[key] = true;
            }
        }
        for (let i = 0; i < keys.length; i++) {
            const key = keys[i];
            if (!seen[key])
                out[sectionOf[key]].push(key);
        }

        // Live status symbols always sit directly before Bluetooth. The slot
        // is transient, so it is injected here instead of being a saved
        // setting; the trailing rule is drawn by StatusIndicators.
        let statusSection = "right";
        for (let s = 0; s < sections.length; s++) {
            if (out[sections[s]].indexOf("bluetooth") >= 0) {
                statusSection = sections[s];
                break;
            }
        }
        const statusList = out[statusSection];
        const bluetoothIndex = statusList.indexOf("bluetooth");
        statusList.splice(bluetoothIndex >= 0 ? bluetoothIndex : 0,
            0, "status");
        return out;
    }
    property var hyprData: data.hypr || ({})
    property var notifyData: data.notifications || ({})
    property var effectsData: data.effects || ({})

    // Optional Quickshell-rendered liquid glass. The shader lives in
    // shared/GlassSurface.qml; the compositor's own window blur is not
    // involved, so these panes work with Hyprland blur disabled.
    readonly property bool glassEnabled: effectsData.glass === true
    readonly property real glassStrength: {
        const n = Number(effectsData.glassStrength);
        return isFinite(n) ? Math.max(25, Math.min(200, n)) / 100 : 1.0;
    }
    readonly property int glassBlur: {
        const n = Number(effectsData.glassBlur);
        return isFinite(n) ? Math.max(2, Math.min(48, Math.round(n))) : 14;
    }
    readonly property real glassTint: {
        const n = Number(effectsData.glassTint);
        return isFinite(n) ? Math.max(0, Math.min(80, n)) / 100 : 0.28;
    }
    // Live window backdrops are darker than the wallpaper. Panes over them
    // lift their finished colour to this luminance floor so the glass stays
    // readable instead of going black. Bright backdrops never hit the floor.
    readonly property real glassLift: 0.19

    // Quickshell surfaces use their saved opaque colours. When liquid glass
    // is on the pane itself is drawn by GlassSurface, so the plain colour
    // behind it becomes transparent.
    function panelFill(color, panel, alpha) {
        return glassEnabled ? "transparent" : color;
    }

    function popupFill(color) {
        return glassEnabled ? "transparent" : color;
    }
    property string lastText: ""

    // Typography
    readonly property string font: "JetBrainsMono Nerd Font"
    readonly property string mono: "JetBrainsMono Nerd Font Mono"

    function mixColor(a, b, amount) {
        const t = Math.min(1, Math.max(0, amount));
        return Qt.rgba(
            a.r * (1 - t) + b.r * t,
            a.g * (1 - t) + b.g * t,
            a.b * (1 - t) + b.b * t,
            1
        );
    }

    readonly property bool lightMode: data.themeMode === "light"

    readonly property color darkBg: "#0a0c11"
    readonly property color darkSubtext: "#8b96ab"
    readonly property color darkDim: "#5f6a80"
    readonly property color accentInk: "#0b3b5a"
    readonly property color baseSurface: barData.surface || "#11141b"
    readonly property color baseSurfaceAlt: barData.pill || "#171b24"
    readonly property color basePill: barData.pill || "#121722"
    readonly property color baseBorder: barData.pillBorder || "#232a37"
    readonly property color basePillBorder: barData.pillBorder || "#2b3547"
    readonly property color baseAccent: barData.accent || "#7cc7f5"
    readonly property color baseText: barData.text || "#cdd6e6"

    // Palette shared by every Quickshell panel. Dark mode uses the saved
    // colours as-is; light mode derives soft paper tones from them so the
    // existing colour controls still affect both modes.
    readonly property color white: "#ffffff"
    readonly property color lightBg: mixColor(darkBg, white, 0.94)
    readonly property color lightSurface: baseSurface
    readonly property color lightSurfaceAlt: basePill
    readonly property color lightBorder: mixColor(baseBorder, white, 0.62)
    readonly property color lightText: "#1c2430"
    readonly property color lightSubtext: "#4b5563"
    readonly property color lightDim: "#6b7280"
    readonly property color lightAccent: mixColor(baseAccent, accentInk, 0.42)

    readonly property color bg: lightMode ? lightBg : darkBg
    readonly property color surface: lightMode ? lightSurface : baseSurface
    readonly property color surfaceAlt: lightMode ? lightSurfaceAlt : baseSurfaceAlt
    readonly property color border: lightMode ? lightBorder : baseBorder
    readonly property color text: lightMode ? lightText : baseText
    readonly property color subtext: lightMode ? lightSubtext : darkSubtext
    readonly property color dim: lightMode ? lightDim : darkDim
    readonly property color accent: lightMode ? lightAccent : baseAccent
    readonly property color accentSoft: mixColor(accent, white, 0.45)
    readonly property color accentAlt: mixColor(accent, white, 0.20)
    readonly property color hover: Qt.lighter(surfaceAlt, 1.14)
    readonly property color active: mixColor(surfaceAlt, accent, 0.18)
    readonly property color green: "#9bd48b"
    readonly property color yellow: "#e6c384"
    readonly property color red: "#e78a8a"
    readonly property color mauve: "#c6a0e8"

    // Panel geometry. panelHeight is the actual thickness of every layout;
    // older configs may still contain pillHeight, which meant the same thing.
    readonly property int panelHeight: {
        if (barData.panelHeight !== undefined)
            return Math.max(30, Math.min(56, barData.panelHeight));
        if (barData.pillHeight !== undefined)
            return Math.max(30, Math.min(56, barData.pillHeight));
        return 34;
    }
    readonly property int pillRadius: barData.pillRadius !== undefined ? barData.pillRadius : 12
    readonly property int sideMargin: barData.sideMargin !== undefined ? barData.sideMargin : 10
    readonly property int iconSize: barData.iconSize !== undefined ? barData.iconSize : 15
    readonly property int barFontSize: barData.fontSize !== undefined ? barData.fontSize : 12
    readonly property real pillOpacity: barData.pillOpacity !== undefined ? barData.pillOpacity : 1.0
    readonly property color pill: lightMode ? lightSurfaceAlt : basePill
    readonly property color pillFill: Qt.rgba(pill.r, pill.g, pill.b, pillOpacity)
    readonly property color pillBorder: lightMode ? lightBorder : basePillBorder

    // Panel placement: layout mode, screen edge and display filter.
    readonly property string barLayout: {
        const v = barData.layout;
        const known = ["pills", "unified", "unifiedCorners",
            "unifiedWrap", "island"];
        if (v === "unifiedRamp")
            return "unifiedWrap";
        if (v === "unified" && barData.unifiedCorners === true)
            return "unifiedCorners";
        if (known.indexOf(v) >= 0)
            return v;
        return "pills";
    }
    readonly property string barEdge: {
        const v = barData.edge;
        return (v === "bottom" || v === "left" || v === "right") ? v : "top";
    }
    readonly property bool barVertical: barEdge === "left" || barEdge === "right"
    readonly property string barDisplay: barData.display || "all"

    // Outer gaps now set both the window gap and the bar's breathing room.
    // Detached layouts reserve one gap around the bar; attached layouts sit
    // flush and leave all spacing to the compositor's outer gap.
    readonly property int outerGap: hyprData.gapsOut !== undefined
        ? Math.max(0, Math.min(20, hyprData.gapsOut)) : 5
    // Hyprland's window corner rounding, reused by the wrap frame so its
    // inner corners match the windows sitting inside it.
    readonly property int windowRounding: hyprData.rounding !== undefined
        ? Math.max(0, Math.min(20, hyprData.rounding)) : 5
    readonly property int barOuterInset: (barLayout === "pills"
        || barLayout === "unified") ? outerGap : 0
    readonly property int barHeight: panelHeight + barOuterInset
    readonly property bool barUnifiedCorners: barLayout === "unifiedCorners"
        || barLayout === "unifiedWrap"

    // Unified layouts wrap each section in a pill derived from the panel fill,
    // just slightly lighter, so it reads as a subtle layer above the panel.
    readonly property bool unifiedSectionPills: barLayout === "unified"
        || barLayout === "unifiedCorners" || barLayout === "unifiedWrap"
    readonly property color unifiedSectionPillFill: glassEnabled
        ? Qt.rgba(pill.r, pill.g, pill.b, 0.22)
        : Qt.lighter(pillFill, 1.35)
    readonly property color workspaceMarkerFill: Qt.darker(
        unifiedSectionPills ? unifiedSectionPillFill : pillFill, 1.12)
    // Replay status sits above the section pill, so it gets a slightly brighter
    // shade of that same fill instead of a neutral gray.
    readonly property color statusChipFill: Qt.lighter(
        unifiedSectionPills ? unifiedSectionPillFill : pillFill, 1.12)

    // Section content keeps the regular palette; popups are unaffected. These
    // aliases exist so bar-only components can stay decoupled from the layout.
    readonly property color barInk: text
    readonly property color barMutedInk: subtext
    readonly property color barDimInk: dim
    readonly property color barHover: hover
    readonly property color barActive: active
    readonly property color barBorder: border
    readonly property color barSurfaceAlt: surfaceAlt

    // Individually removable panel elements. Missing keys default to visible.
    readonly property bool showAppMenu: elementData.appMenu !== false
    readonly property bool showWorkspaces: elementData.workspaces !== false
    readonly property bool showClock: elementData.clock !== false
    readonly property bool showTray: elementData.tray !== false
    readonly property bool showBluetooth: elementData.bluetooth !== false
    readonly property bool showNetwork: elementData.network !== false
    readonly property bool showVolume: elementData.volume !== false
    readonly property bool showBrightness: elementData.brightness !== false
    readonly property bool showBattery: elementData.battery !== false
    readonly property bool showPower: elementData.power !== false

    readonly property bool calendarMedia: barData.calendarMedia !== undefined ? barData.calendarMedia : true
    readonly property string calendarMediaPosition: {
        const v = barData.calendarMediaPosition;
        return (v === "top" || v === "bottom") ? v : "bottom";
    }
    readonly property string calendarNotificationsSide: {
        const v = barData.calendarNotificationsSide;
        return (v === "left" || v === "right") ? v : "right";
    }
    readonly property int calendarWidth: {
        const n = Number(barData.calendarWidth);
        return isFinite(n) ? Math.max(380, Math.min(1100, n)) : 680;
    }
    readonly property bool calendarNotifications: notifyData.calendarNotifications !== undefined ? notifyData.calendarNotifications : true
    readonly property bool lowBatteryEnabled: notifyData.lowBatteryEnabled !== undefined ? notifyData.lowBatteryEnabled : true
    readonly property int lowBatteryThreshold: notifyData.lowBatteryThreshold !== undefined ? notifyData.lowBatteryThreshold : 20

    // Pill positions, stored as fractions of the available bar width.
    readonly property real pillLeft: pillData.left !== undefined ? pillData.left : 0
    readonly property real pillCenter: pillData.center !== undefined ? pillData.center : 0.5
    readonly property real pillRight: pillData.right !== undefined ? pillData.right : 1

    // Shared corner radius for all Quickshell panels.
    readonly property int panelRadius: pillRadius

    // Buttons and small controls scale with the panel radius while keeping
    // their proportions (12px panel radius -> 8px controls, like the default).
    readonly property int controlRadius: Math.round(panelRadius * 2 / 3)

    function controlRadiusFor(width, height) {
        return Math.min(controlRadius, Math.min(width, height) / 2);
    }

    // Shared motion language: short, deliberate transitions with one easing
    // family across every Quickshell surface.
    readonly property int motionFast: 90
    readonly property int motionBase: 150
    readonly property int motionSlow: 220
    readonly property real motionEnterScale: 0.965
    readonly property int motionEnterOffset: 10

    // Wallpaper
    readonly property string wallpaper: data.wallpaper || ""
    readonly property string wallpaperMode: data.wallpaperMode || "crop"
    // settings.json may store "~" for portability; QML needs a real path.
    readonly property string resolvedWallpaper: wallpaper.startsWith("~/")
        ? (Quickshell.env("HOME") || "") + wallpaper.substring(1)
        : wallpaper

    function reload() {
        try {
            reader.reload();
            const text = reader.text();
            if (!text || text === lastText)
                return;
            lastText = text;
            data = JSON.parse(text);
        } catch (e) {
            // Keep the previous theme if the file is mid-write or invalid.
        }
    }

    property FileView reader: FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/settings.json"
        preload: true
        blockLoading: true
        printErrors: false
        onLoadedChanged: if (loaded) root.reload()
    }

    // sysfs-free, cheap: one tiny JSON read a few times per second.
    property Timer poll: Timer {
        interval: 150
        repeat: true
        running: true
        onTriggered: root.reload()
    }
}
