pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Native screenshot request state. The only shortcut opens the region picker;
// the editor service owns the captured image after that.
QtObject {
    id: root

    property var request: null
    property int serial: 0

    function take(): void {
        const monitor = Hyprland.focusedMonitor;
        const screens = Quickshell.screens;
        const screenName = monitor ? monitor.name
            : (screens.length ? screens[0].name : "");
        root.serial += 1;
        root.request = {
            screenName: screenName,
            serial: root.serial
        };
    }

    function clear(): void {
        root.request = null;
    }
}
