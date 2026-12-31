import QtQuick
import PiDeck

// Something that was found: what it is, a line about it and how well it can
// be heard.
Rectangle {
    id: row

    property string icon
    property string label
    property string detail
    // In dBm. Undefined for a row without a signal.
    property var dbm
    readonly property bool heard: dbm !== undefined && dbm !== null
    // At the right, in place of the signal.
    property string value
    property bool chosen: false
    // The one that belongs to the deck.
    property bool own: false
    // Not there at the moment.
    property bool faded: false
    // It needs a closer look.
    property bool alarming: false
    signal picked

    // Not a transition of the list: the next change would stop it halfway.
    property real arrival: 0
    opacity: arrival
    NumberAnimation on arrival { to: 1; duration: Theme.slow; easing.type: Easing.OutCubic }

    implicitHeight: 58
    radius: Theme.buttonRadius
    color: chosen ? Theme.raised : "transparent"
    border { color: chosen ? Theme.accent : "transparent"; width: 2 }
    activeFocusOnTab: true
    scale: press.down ? 0.98 : 1
    Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.description: [detail, heard ? Air.dbm(dbm) : value].join(", ")
    Accessible.onPressAction: row.picked()
    Keys.onPressed: event => {
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !event.isAutoRepeat) {
            event.accepted = true;
            row.picked();
        }
    }
    Tap {
        id: press
        onHit: {
            row.forceActiveFocus();
            row.picked();
        }
    }

    Rectangle {
        id: sign
        anchors { left: parent.left; leftMargin: 11; verticalCenter: parent.verticalCenter }
        width: 38; height: 38; radius: 13
        opacity: row.faded ? 0.5 : 1
        color: row.alarming || row.own ? Theme.accent : Theme.raised
        Glyph { anchors.centerIn: parent; name: row.icon; size: 21; tone: row.alarming || row.own ? Theme.accentText : Theme.text }
    }
    Column {
        anchors { left: sign.right; leftMargin: 12; right: tail.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
        opacity: row.faded ? 0.6 : 1
        spacing: 1
        DeckText { width: parent.width; text: row.label; font.weight: Font.DemiBold }
        DeckText { width: parent.width; visible: text !== ""; text: row.detail; color: Theme.quiet; font.pixelSize: 14 }
    }
    Row {
        id: tail
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        spacing: 11
        DeckText {
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            text: row.value || (row.heard ? "−" + Math.abs(row.dbm) : "")
            color: row.heard ? Theme.text : Theme.quiet
            font.family: row.heard ? Theme.display : Theme.body
            font.pixelSize: row.heard ? 16 : 14
            font.weight: row.heard ? Font.Bold : Font.Medium
        }
        SignalBars { visible: row.heard; dbm: row.dbm; tone: Theme.strength(row.dbm) }
    }
}
