import QtQuick
import PiDeck

// A slider as large as a finger wants it. It fills up like the bars of the
// logo, with its icon and its value inside.
Item {
    id: slider

    property string icon
    property string label
    property string text
    property real from: 0
    property real to: 1
    property real step: 0.05
    property real value: 0
    readonly property real position: Math.max(0, Math.min(1, (value - from) / (to - from)))
    signal moved(real value)

    implicitHeight: 48
    opacity: enabled ? 1 : 0.45
    activeFocusOnTab: true
    readonly property int radius: 17
    readonly property int focusMargin: 2
    Accessible.role: Accessible.Slider
    Accessible.name: label
    Accessible.description: text

    function choose(wanted: real): void {
        const next = Math.max(from, Math.min(to, Math.round(wanted / step) * step));
        if (next !== value)
            moved(next);
    }
    Keys.onLeftPressed: choose(value - step)
    Keys.onRightPressed: choose(value + step)

    Rectangle { anchors.fill: parent; radius: slider.radius; color: Theme.raised }
    // The end leans, the corners at the beginning are round.
    Item {
        id: filled
        // Never less than the icon needs.
        readonly property real reach: 58 + (slider.width - 58) * slider.position
        width: slider.position >= 1 ? slider.width : reach
        height: parent.height
        clip: true
        Rectangle { width: slider.position >= 1 ? parent.width : parent.width - 18; height: parent.height; radius: slider.radius; color: Theme.text }
        Rectangle {
            visible: slider.position < 1
            x: 24; width: parent.width - 42; height: parent.height
            color: Theme.text
        }
        Rectangle {
            visible: slider.position < 1
            x: parent.width - 18 - height * 0.36; width: height * 0.36 + 9; height: parent.height
            color: Theme.text
            antialiasing: true
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.36, 0, 0.18 * slider.height, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }
    }
    Glyph { x: 15; anchors.verticalCenter: parent.verticalCenter; name: slider.icon; size: 24; tone: Theme.ground }
    DeckText {
        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
        text: slider.text
        // Stands on the bright part when that reaches it.
        color: slider.position > 0.88 ? Theme.ground : Theme.text
        font.weight: Font.DemiBold
    }
    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: true
        function follow(x: real): void { slider.choose(slider.from + (x - 48) / (width - 58) * (slider.to - slider.from)); }
        onPressed: event => {
            slider.forceActiveFocus();
            follow(event.x);
        }
        onPositionChanged: event => follow(event.x)
    }
}
