import QtQuick
import PiDeck

// One line of the card on the start page. A touch leads to where it comes from.
Item {
    id: line

    property string icon
    property string text
    property string value
    property real share: -1
    property bool lively: false
    // Icon of a button at the end, if there is something to do.
    property string deed
    property string deedName
    signal opened
    signal done

    implicitHeight: 40

    Rectangle {
        id: ground
        anchors { fill: parent; leftMargin: -8; rightMargin: button.visible ? button.width + 4 : -8 }
        radius: Theme.buttonRadius
        color: tap.down ? Theme.raised : "transparent"
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: line.text + (line.value ? ", " + line.value : "")
        Accessible.onPressAction: line.opened()
        Keys.onPressed: event => {
            if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !event.isAutoRepeat) {
                event.accepted = true;
                line.opened();
            }
        }
        Tap { id: tap; onHit: line.opened() }
        Glyph { id: sign; x: 8; anchors.verticalCenter: parent.verticalCenter; name: line.icon; size: 20; tone: line.lively ? Theme.accent : Theme.quiet }
        // Something is going on there.
        Rectangle {
            visible: line.lively
            x: sign.x + 15; y: sign.y - 1
            width: 7; height: 7; radius: 3.5
            color: Theme.accent
            SequentialAnimation on opacity {
                running: line.lively && line.visible && Theme.motion
                loops: Animation.Infinite
                NumberAnimation { to: 0.25; duration: 900; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
            }
        }
        DeckText {
            id: name
            // The value makes room first, but not all of it.
            readonly property real room: ground.width - x - 8
            width: Math.min(implicitWidth, number.text ? room - Math.min(number.implicitWidth, room * 0.38) - 10 : room)
            anchors { left: sign.right; leftMargin: 12; verticalCenter: parent.verticalCenter; verticalCenterOffset: line.share >= 0 ? -4 : 0 }
            text: line.text
            font.pixelSize: 15
            font.weight: Font.DemiBold
        }
        DeckText {
            id: number
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter; verticalCenterOffset: line.share >= 0 ? -4 : 0 }
            width: Math.min(implicitWidth, name.room - name.width - 10)
            text: line.value
            color: Theme.quiet
            font.pixelSize: 14
        }
        Rectangle {
            visible: line.share >= 0
            anchors { left: sign.right; leftMargin: 12; right: parent.right; rightMargin: 8; bottom: parent.bottom; bottomMargin: 6 }
            height: 4; radius: 2
            color: Theme.empty
            Rectangle { width: parent.width * Math.max(0, Math.min(1, line.share)); height: parent.height; radius: 2; color: line.share > 0.9 ? Theme.error : Theme.accent }
        }
    }
    DeckButton {
        id: button
        visible: line.deed !== ""
        anchors { right: parent.right; rightMargin: -6; verticalCenter: parent.verticalCenter }
        width: 44; height: 40
        padding: 0
        icon: line.deed
        Accessible.name: line.deedName
        onClicked: line.done()
    }
}
