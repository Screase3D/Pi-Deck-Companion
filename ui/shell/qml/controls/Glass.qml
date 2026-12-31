import QtQuick
import PiDeck

// Coloured glass: brighter at the top, with a line of light around it and a
// soft shine behind what stands in the middle.
Rectangle {
    id: glass

    property color tone: Theme.tones[0]
    // What lies below shines through.
    property bool clear: true
    property real shine: 0.3
    property real shineSize: Math.min(width, height) * 1.5

    radius: Theme.radius
    color: tone
    opacity: 1
    gradient: Gradient {
        GradientStop { position: 0; color: glass.mix(1.22, glass.clear ? 0.9 : 1) }
        GradientStop { position: 1; color: glass.mix(0.66, glass.clear ? 0.86 : 1) }
    }
    function mix(factor: real, strength: real): color {
        return Qt.rgba(Math.min(1, tone.r * factor), Math.min(1, tone.g * factor), Math.min(1, tone.b * factor), strength);
    }

    Item {
        anchors.fill: parent
        clip: true
        Image {
            anchors.centerIn: parent
            width: glass.shineSize; height: width
            source: "qrc:/images/glow.png"
            opacity: glass.shine
        }
    }
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: "transparent"
        border { color: Qt.rgba(1, 1, 1, 0.13); width: 1 }
    }
}
