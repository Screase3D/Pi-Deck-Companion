import QtQuick
import PiDeck

// The first thing somebody sees: the two slashes of the logo grow over the
// whole screen and pull it open.
Item {
    id: curtain

    property bool drawn: false
    property real grown: 0
    property real gap: 0

    function open(): void {
        drawn = true;
        story.restart();
    }

    visible: drawn
    clip: true

    SequentialAnimation {
        id: story
        PropertyAction { target: curtain; properties: "grown,gap"; value: 0 }
        PauseAnimation { duration: 80 }
        NumberAnimation { target: curtain; property: "grown"; to: 1; duration: 380; easing.type: Easing.OutCubic }
        NumberAnimation { target: curtain; property: "gap"; to: 1; duration: 520; easing.type: Easing.InOutCubic }
        ScriptAction { script: curtain.drawn = false }
    }

    // Leans like the slashes of the logo.
    Item {
        id: leaning
        x: curtain.width / 2
        height: curtain.height
        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.36, 0, 0.18 * leaning.height, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        readonly property real far: curtain.width
        // They overlap a little, or a hair of the picture would shine through.
        Rectangle { x: 2 - width - leaning.far * curtain.gap; width: 1.5 * leaning.far; height: parent.height; color: Theme.ground }
        Rectangle { x: leaning.far * curtain.gap; width: 1.5 * leaning.far; height: parent.height; color: Theme.ground }
        Repeater {
            model: 2
            Rectangle {
                required property int index
                readonly property int side: index === 0 ? -1 : 1
                width: 16
                height: leaning.height * curtain.grown
                y: (leaning.height - height) / 2
                x: side * (18 + leaning.far * curtain.gap) - width / 2
                color: Theme.accent
            }
        }
    }
}
