import QtQuick
import PiDeck

// A result of the benchmark: the number, and as a bar next to the one at the
// regular clock.
Item {
    id: tile

    property string label
    // Missing until it was measured.
    property var value
    property string text
    property string unit
    // The same at the regular clock, if anybody knows.
    property var usual
    property real most: 100
    // Being measured right now.
    property bool busy: false
    readonly property bool known: value !== undefined && value !== null
    readonly property int share: known && usual ? Math.round((value / usual - 1) * 100) : 0

    implicitHeight: 62
    Accessible.role: Accessible.StaticText
    Accessible.name: label + ", " + (known ? text + " " + unit : Fmt.none)

    DeckText {
        id: name
        text: tile.label
        color: tile.busy ? Theme.accent : Theme.quiet
        font.pixelSize: 14
        font.weight: tile.busy ? Font.DemiBold : Font.Normal
    }
    DeckText {
        anchors { right: parent.right; baseline: name.baseline }
        visible: tile.share !== 0
        text: tile.share > 0 ? "+" + tile.share + " %" : "−" + -tile.share + " %"
        color: tile.share > 0 ? Theme.accent : Theme.quiet
        font.pixelSize: 14
        font.weight: Font.DemiBold
    }
    DeckText {
        id: number
        y: 19
        text: tile.known ? tile.text : Fmt.none
        font.family: Theme.display
        font.weight: Font.ExtraBold
        font.pixelSize: 20
    }
    DeckText {
        anchors { left: number.right; leftMargin: 5; right: parent.right; baseline: number.baseline }
        visible: tile.known
        text: tile.unit
        color: Theme.quiet
        font.pixelSize: 14
    }
    Rectangle {
        id: track
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 8
        radius: 4
        color: Theme.empty
        clip: true
        Rectangle {
            width: tile.known ? Math.max(8, parent.width * Math.min(1, tile.value / tile.most)) : 0
            height: parent.height
            radius: 4
            color: Theme.accent
            Behavior on width { enabled: Theme.motion; NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
        }
        // Somebody is working on it.
        Rectangle {
            visible: tile.busy
            width: 40; height: parent.height
            radius: 4
            color: Theme.accentLight
            NumberAnimation on x { running: tile.busy && Theme.motion; from: -40; to: track.width; duration: 900; loops: Animation.Infinite }
        }
    }
    // Where the regular clock ends.
    Rectangle {
        visible: tile.known && !!tile.usual
        x: track.width * Math.min(1, (tile.usual ?? 0) / tile.most) - 1
        anchors.verticalCenter: track.verticalCenter
        width: 2; height: 14
        color: Theme.text
    }
}
