import QtQuick
import PiDeck

// A picture with round corners that appears as soon as it has been read.
RoundImage {
    textureSize: Qt.size(Math.ceil(width * Theme.scale), Math.ceil(height * Theme.scale))
    opacity: ready ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.normal } }
}
