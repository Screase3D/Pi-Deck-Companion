import QtQuick
import PiDeck

Rectangle {
    // Lies on top of a page, so nothing of it may shine through.
    property bool box: false
    // Lies within another panel.
    property bool inner: false

    color: inner ? Theme.raised : box ? Theme.surface : Theme.pane
    radius: Theme.radius
}
