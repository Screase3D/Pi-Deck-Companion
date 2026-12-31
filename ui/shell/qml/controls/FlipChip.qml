import QtQuick
import PiDeck

// Something that is on or off, as a button that stays down.
Rectangle {
    id: chip

    property string label
    property string note
    property bool on: false
    signal toggled

    implicitHeight: 52
    radius: Theme.buttonRadius
    color: on ? Theme.accent : Theme.raised
    opacity: enabled ? 1 : 0.45
    activeFocusOnTab: true
    scale: tap.down ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
    Behavior on color { ColorAnimation { duration: Theme.quick } }
    Accessible.role: Accessible.CheckBox
    Accessible.name: label
    Accessible.checked: on
    Accessible.onPressAction: chip.toggled()
    Keys.onReturnPressed: chip.toggled()
    Keys.onEnterPressed: chip.toggled()
    Keys.onSpacePressed: chip.toggled()

    Column {
        anchors { left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 10; verticalCenter: parent.verticalCenter }
        DeckText { width: parent.width; text: chip.label; color: chip.on ? Theme.accentText : Theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
        DeckText { width: parent.width; text: chip.note; color: chip.on ? Theme.accentText : Theme.quiet; font.pixelSize: 14 }
    }
    Tap {
        id: tap
        onHit: {
            chip.forceActiveFocus();
            chip.toggled();
        }
    }
}
