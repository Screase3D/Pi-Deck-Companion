import QtQuick
import PiDeck

// One level of the clock: what it is called, how fast it is and whether the
// deck runs with it.
Rectangle {
    id: card

    property string title
    property string value
    property string unit: "GHz"
    property string note
    // 0 to 1, how much of the card is filled.
    property real level: 0.4
    property bool running: false
    property bool chosen: false
    property string badge
    signal picked

    radius: Theme.buttonRadius
    color: area.pressed ? Theme.raised : Theme.surface
    border.width: chosen ? 2 : 1
    border.color: chosen ? Theme.accent : Theme.line
    clip: true
    activeFocusOnTab: true
    Accessible.role: Accessible.RadioButton
    Accessible.name: title + ", " + value + " " + unit
    Accessible.checked: chosen
    Accessible.onPressAction: picked()
    Keys.onPressed: event => {
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !event.isAutoRepeat) {
            event.accepted = true;
            picked();
        }
    }

    // Rises like water, the running one in full colour.
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 2 }
        height: (parent.height - 4) * card.level
        radius: card.radius - 2
        color: Theme.accent
        opacity: card.running ? 0.34 : card.chosen ? 0.22 : 0.1
        Behavior on height { enabled: Theme.motion; NumberAnimation { duration: Theme.slow; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.normal } }
    }
    DeckText {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12; topMargin: 11 }
        text: card.title
        font.pixelSize: 14
        font.weight: Font.DemiBold
    }
    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12; bottomMargin: 10 }
        spacing: 0
        Row {
            spacing: 5
            DeckText {
                id: number
                text: card.value
                font.family: Theme.display
                font.weight: Font.ExtraBold
                font.pixelSize: 32
                font.letterSpacing: -1
            }
            DeckText {
                anchors.baseline: number.baseline
                visible: card.unit !== ""
                text: card.unit
                color: Theme.quiet
                font.pixelSize: 13
            }
        }
        DeckText { width: parent.width; text: card.note; color: Theme.quiet; font.pixelSize: 13 }
    }
    Rectangle {
        anchors { left: parent.left; leftMargin: 10; top: parent.top; topMargin: 34 }
        visible: card.badge !== ""
        width: Math.min(words.implicitWidth + 14, card.width - 20)
        height: 21
        radius: 10
        color: card.running ? Theme.accent : Theme.raised
        DeckText {
            id: words
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 10)
            text: card.badge
            color: card.running ? Theme.accentText : Theme.quiet
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
    }
    Tap {
        id: area
        onHit: {
            card.forceActiveFocus();
            card.picked();
        }
    }
}
