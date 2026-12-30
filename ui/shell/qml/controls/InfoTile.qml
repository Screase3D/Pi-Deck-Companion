import QtQuick
import PiDeck

// A part of the deck at a glance: what it is, how it is doing, and the way to
// everything else about it.
Rectangle {
    id: tile

    property string icon
    property string label
    // At the right of the label.
    property string aside
    // A large number with its unit, or a word.
    property string value
    property string unit
    property bool word: false
    property string detail
    // 0 to 1 for a row of bars.
    property real share: -1
    property list<real> limits: [0.35, 0.6, 0.85]
    // Something is not as it should be.
    property bool alarming: false
    // Holds what a tile has beyond that.
    default property alias more: room.data
    signal opened

    radius: Theme.radius
    color: Theme.pane
    border { color: alarming ? Theme.accent : "transparent"; width: 2 }
    activeFocusOnTab: true
    scale: press.down ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.description: [value + " " + unit, detail].join(", ")
    Accessible.onPressAction: tile.opened()
    Keys.onPressed: event => {
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !event.isAutoRepeat) {
            event.accepted = true;
            tile.opened();
        }
    }
    Tap {
        id: press
        onHit: {
            tile.forceActiveFocus();
            tile.opened();
        }
    }

    Glyph { id: sign; x: 18; y: 17; name: tile.icon; tone: tile.alarming ? Theme.accent : Theme.quiet; size: 21 }
    DeckText {
        id: name
        anchors { left: sign.right; leftMargin: 9; right: beyond.left; rightMargin: 8; verticalCenter: sign.verticalCenter }
        text: tile.label
        color: tile.alarming ? Theme.text : Theme.quiet
        font.weight: Font.Medium
    }
    DeckText {
        id: beyond
        anchors { right: parent.right; rightMargin: 18; verticalCenter: sign.verticalCenter }
        text: tile.aside
        color: Theme.quiet
        font.pixelSize: 15
    }
    Item {
        id: room
        anchors { fill: parent; leftMargin: 18; rightMargin: 18; topMargin: 48; bottomMargin: 16 }
        // Number, line and bars share what is there.
        Column {
            anchors { left: parent.left; right: parent.right; bottom: meter.visible ? meter.top : parent.bottom; bottomMargin: meter.visible ? tile.height > 180 ? 12 : 8 : 0 }
            spacing: 1
            visible: tile.value !== ""
            Row {
                width: parent.width
                spacing: 6
                DeckText {
                    id: number
                    text: tile.value
                    width: Math.min(implicitWidth, parent.width)
                    font.family: tile.word ? Theme.body : Theme.display
                    font.weight: tile.word ? Font.DemiBold : Font.ExtraBold
                    font.pixelSize: tile.word ? 20 : tile.height > 180 ? 42 : 30
                    font.letterSpacing: tile.word ? 0 : -1
                }
                DeckText {
                    anchors.baseline: number.baseline
                    width: Math.max(0, Math.min(implicitWidth, parent.width - number.width - 6))
                    text: tile.unit
                    color: Theme.quiet
                }
            }
            DeckText { width: parent.width; visible: text !== ""; text: tile.detail; color: Theme.quiet; font.pixelSize: 15 }
        }
        SlashMeter {
            id: meter
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            visible: tile.share >= 0
            height: tile.height > 180 ? 26 : 14
            bars: 14
            limits: tile.limits
            value: Math.max(0, tile.share)
        }
    }
}
