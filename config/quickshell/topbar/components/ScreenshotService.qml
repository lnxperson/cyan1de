pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Native screenshot state. Keybindings call this over IPC; the overlay has no
// external screenshot utility to wait on.
QtObject {
    id: root

    property var request: null
    property int serial: 0

    function start(mode: string): void {
        const monitor = Hyprland.focusedMonitor;
        const screens = Quickshell.screens;
        const screenName = monitor ? monitor.name
            : (screens.length ? screens[0].name : "");
        root.serial += 1;
        root.request = {
            mode: mode,
            screenName: screenName,
            serial: root.serial
        };
    }

    function clipboard(): void { root.start("clipboard"); }
    function output(): void { root.start("output"); }
    function region(): void { root.start("region"); }

    function clear(): void {
        root.request = null;
    }
}
