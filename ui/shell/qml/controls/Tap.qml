import QtQuick
import PiDeck

// Handlers also see touches that a dialog on top has already taken. This one
// only counts what begins on something the user can reach.
//
// A finger is not a mouse: it rolls a few millimetres while it presses, and it
// stays longer. Without a list below that could be scrolled instead, neither
// ends the touch.
TapHandler {
    id: tap

    // Something happens when it is held, so a long touch is not a short one.
    property bool holds: false
    // How far around the item a touch still counts.
    property real around: 0
    readonly property bool down: pressed && reached
    property bool reached: false
    property bool rolls: false
    signal hit

    longPressThreshold: holds ? 0.7 : 3600
    dragThreshold: rolls ? 16 : 48
    margin: around + (pressed ? 14 : 0)

    // Asked at the beginning, because the dialog may be gone at the end.
    onPressedChanged: {
        if (!pressed)
            return;
        reached = Navigator.reaches(tap.parent);
        rolls = Navigator.scrolls(tap.parent);
        Theme.touched = tap.point.scenePosition;
    }
    onTapped: if (reached) hit()
}
