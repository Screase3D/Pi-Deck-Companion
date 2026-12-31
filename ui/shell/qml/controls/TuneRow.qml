import QtQuick
import PiDeck

// One value of the clock with a slider for the way and buttons for the last
// step. The line marks what the Pi does by itself.
Item {
    id: row

    property string label
    // What goes well with it or what it is good for.
    property string note
    property string text
    property real from: 0
    property real to: 100
    property real step: 1
    property real value: 0
    property real usual: 0
    // Not what the deck runs with.
    property bool changed: false
    readonly property Item focusTarget: slider
    signal moved(real value)

    implicitHeight: 66

    function at(v: real): real { return Math.max(0, Math.min(1, (v - from) / (to - from))); }
    function choose(wanted: real): void {
        const next = Math.max(from, Math.min(to, Math.round(wanted / step) * step));
        if (next !== value)
            moved(next);
    }

    DeckText {
        id: name
        text: row.label
        font.weight: Font.DemiBold
    }
    DeckText {
        anchors { left: name.right; leftMargin: 10; right: number.left; rightMargin: 10; baseline: name.baseline }
        text: row.note
        color: Theme.quiet
        font.pixelSize: 14
    }
    DeckText {
        id: number
        anchors { right: parent.right; baseline: name.baseline }
        text: row.text
        color: row.changed ? Theme.accent : Theme.text
        font.family: Theme.display
        font.weight: Font.ExtraBold
        font.pixelSize: 20
    }
    DeckButton {
        id: lessButton
        objectName: "less"
        anchors { left: parent.left; bottom: parent.bottom }
        width: 48; height: 40
        icon: "minus"
        enabled: row.value > row.from
        Accessible.name: qsTr("%1: less").arg(row.label)
        onClicked: row.choose(row.value - row.step)
    }
    DeckButton {
        id: moreButton
        objectName: "more"
        anchors { right: parent.right; bottom: parent.bottom }
        width: 48; height: 40
        icon: "plus"
        enabled: row.value < row.to
        Accessible.name: qsTr("%1: more").arg(row.label)
        onClicked: row.choose(row.value + row.step)
    }
    Item {
        id: slider
        anchors { left: lessButton.right; right: moreButton.left; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 }
        height: 40
        activeFocusOnTab: true
        readonly property int radius: 14
        readonly property int focusMargin: 2
        Accessible.role: Accessible.Slider
        Accessible.name: row.label
        Accessible.description: row.text
        Keys.onLeftPressed: row.choose(row.value - row.step)
        Keys.onRightPressed: row.choose(row.value + row.step)

        Rectangle {
            id: track
            anchors { left: parent.left; right: parent.right; leftMargin: 13; rightMargin: 13; verticalCenter: parent.verticalCenter }
            height: 12
            radius: 6
            color: Theme.empty
            // From what is usual to what is chosen.
            Rectangle {
                readonly property real a: row.at(Math.min(row.usual, row.value))
                x: 0
                width: parent.width * row.at(row.value)
                height: parent.height
                radius: 6
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Theme.accentLight }
                    GradientStop { position: 1; color: Theme.accent }
                }
            }
            Rectangle {
                x: parent.width * row.at(row.usual) - 1
                anchors.verticalCenter: parent.verticalCenter
                width: 3; height: 24; radius: 1.5
                color: Theme.text
                opacity: 0.55
            }
            Rectangle {
                x: parent.width * row.at(row.value) - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: 28; height: 28; radius: 14
                color: "#FAF9F5"
                scale: area.pressed ? 1.2 : 1
                Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
                Rectangle { anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: Theme.accent }
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            preventStealing: true
            function follow(x: real): void { row.choose(row.from + (x - track.x) / track.width * (row.to - row.from)); }
            onPressed: event => {
                slider.forceActiveFocus();
                follow(event.x);
            }
            onPositionChanged: event => follow(event.x)
        }
    }
}
