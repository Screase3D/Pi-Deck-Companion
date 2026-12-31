import QtQuick
import PiDeck

Rectangle {
    id: row

    // Lies on the background and not on a panel.
    property bool floating: false
    // One of a list, with a line below instead of a box around it.
    property bool plain: false
    property string label
    // Smaller second line.
    property string detail
    property color detailTone: Theme.quiet
    property bool underline: plain
    property bool on: false
    signal toggled

    implicitHeight: Math.max(plain ? 64 : detail ? 62 : Theme.touch, words.implicitHeight + 16)
    Rectangle { visible: row.underline; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 } height: 1; color: Theme.line }
    radius: Theme.buttonRadius
    color: row.plain ? "transparent" : row.floating ? Theme.pane : Theme.raised
    opacity: enabled ? 1 : 0.45
    scale: tap.down ? 0.985 : 1
    Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
    activeFocusOnTab: true

    Accessible.role: Accessible.CheckBox
    Accessible.name: label
    Accessible.checked: on
    Accessible.onToggleAction: row.toggled()

    Keys.onPressed: event => {
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !event.isAutoRepeat) {
            event.accepted = true;
            row.toggled();
        }
    }
    Column {
        id: words
        anchors { left: parent.left; leftMargin: 14; right: state.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 2
        DeckText {
            width: parent.width
            text: row.label
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            font.pixelSize: 16
            font.weight: Font.Medium
        }
        DeckText {
            width: parent.width
            visible: text !== ""
            text: row.detail
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            color: row.detailTone
            font.pixelSize: 14
        }
    }
    DeckText {
        id: state
        anchors { right: toggle.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
        text: row.on ? qsTr("On") : qsTr("Off")
        color: row.on ? Theme.accent : Theme.quiet
        font.pixelSize: 16
        font.weight: Font.DemiBold
    }
    Item {
        id: toggle
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: 40
        height: 22
        Rectangle {
            anchors.fill: parent
            radius: 11
            color: row.on ? Theme.accent : Theme.empty
            Behavior on color { ColorAnimation { duration: Theme.normal } }
        }
        Rectangle {
            x: row.on ? parent.width - width - 3 : 3
            anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 16; radius: 8
            color: row.on ? Theme.accentText : Theme.quiet
            Behavior on x { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutBack } }
        }
    }
    Tap {
        id: tap
        onHit: {
            row.forceActiveFocus();
            row.toggled();
        }
    }
}
