import QtQuick
import PiDeck

// A result as a bar, next to the one at the regular clock.
Item {
    id: row

    property string label
    // Missing until it was measured.
    property var value
    property string text
    // The same at the regular clock, if anybody knows.
    property var usual
    property real most: 100
    // Being measured right now.
    property bool busy: false
    readonly property bool known: value !== undefined && value !== null
    readonly property real gain: known && usual ? value / usual - 1 : 0

    height: 30
    Accessible.role: Accessible.StaticText
    Accessible.name: label + ", " + text

    DeckText {
        id: name
        anchors.verticalCenter: parent.verticalCenter
        width: 92
        text: row.label
        color: row.busy ? Theme.accent : Theme.text
        font.pixelSize: 15
        font.weight: row.busy ? Font.DemiBold : Font.Normal
    }
    Rectangle {
        id: track
        anchors { left: name.right; leftMargin: 8; right: number.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
        height: 12
        radius: 6
        color: Theme.empty
        clip: true
        Rectangle {
            width: row.known ? Math.max(8, parent.width * Math.min(1, row.value / row.most)) : 0
            height: parent.height
            radius: 6
            color: Theme.accent
            Behavior on width { enabled: Theme.motion; NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
        }
        // Somebody is working on it.
        Rectangle {
            visible: row.busy
            width: 60; height: parent.height
            radius: 6
            color: Theme.accentLight
            NumberAnimation on x { running: row.busy && Theme.motion; from: -60; to: track.width; duration: 900; loops: Animation.Infinite }
        }
    }
    // Where the regular clock ends.
    Rectangle {
        visible: row.known && !!row.usual
        x: track.x + track.width * Math.min(1, (row.usual ?? 0) / row.most) - 1
        anchors.verticalCenter: parent.verticalCenter
        width: 2; height: 20
        color: Theme.text
    }
    DeckText {
        id: number
        anchors { right: more.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
        width: 92
        horizontalAlignment: Text.AlignRight
        text: row.known ? row.text : Fmt.none
        font.pixelSize: 15
        font.weight: Font.DemiBold
    }
    DeckText {
        id: more
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: 50
        horizontalAlignment: Text.AlignRight
        readonly property int share: Math.round(row.gain * 100)
        text: share > 0 ? "+" + share + " %" : share < 0 ? "−" + -share + " %" : ""
        color: share > 0 ? Theme.accent : Theme.quiet
        font.pixelSize: 15
        font.weight: Font.DemiBold
    }
}
