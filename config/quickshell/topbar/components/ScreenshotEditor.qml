pragma Singleton
import QtQuick
import Quickshell

// Holds the captured full frame while the editor card is open. The crop rect
// selects what the editor shows and exports; the image itself lives in
// XDG_RUNTIME_DIR and is removed on save, copy, discard, or replacement.
QtObject {
    id: root

    property var request: null
    property int serial: 0

    function open(path: string, width: int, height: int, screenName: string,
                  cropX: int, cropY: int, cropW: int, cropH: int): void {
        root.serial += 1;
        root.request = {
            path: path,
            width: width,
            height: height,
            screenName: screenName,
            cropX: cropX,
            cropY: cropY,
            cropW: cropW,
            cropH: cropH,
            serial: root.serial
        };
    }

    function close(): void {
        const path = root.request ? String(root.request.path || "") : "";
        if (path)
            Quickshell.execDetached(["rm", "-f", path]);
        root.request = null;
    }
}
