import QtQuick

Text {
    id: root

    property string source: ""

    text: source === "pacman" ? "official"
        : source === "aur" ? "AUR"
        : source === "flatpak" ? "flatpak" : source
    font.family: Theme.mono
    font.pixelSize: 8
    font.weight: Font.DemiBold
    font.letterSpacing: 0.8
    color: source === "pacman" ? Theme.accent
        : source === "aur" ? Theme.mauve
        : Theme.green
}
