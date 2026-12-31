import QtQuick
import PiDeck

// A tile of the same glass as every other pane, with a line of light around
// it. It has no colour of its own: that comes from what stands on it.
Rectangle {
    id: glass

    // Lies on a pane and not on the background.
    property bool inner: false
    // Lies on something that is always dark.
    property bool dark: false
    readonly property bool bright: Theme.bright && !dark

    radius: Theme.radius
    color: inner ? (dark ? Theme.night.raised : Theme.raised) : dark ? Theme.night.pane : Theme.pane

    // Light falls on it from above.
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(1, 1, 1, glass.bright ? 0.35 : 0.09) }
            GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, glass.bright ? 0.05 : 0.02) }
            GradientStop { position: 1; color: "transparent" }
        }
        border { color: glass.bright ? Qt.rgba(0.12, 0.11, 0.09, 0.1) : Qt.rgba(1, 1, 1, 0.12); width: 1 }
    }
}
