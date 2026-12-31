import QtQuick
import PiDeck

Rectangle {
    id: button

    // Lies on the background and not on a panel.
    property bool floating: false
    property string text
    // Name of an icon in front of the text.
    property string icon
    property bool primary: false
    property bool danger: false
    // Marks the chosen one of a group.
    property bool selected: false
    property int fontSize: 16
    property int padding: 20
    readonly property bool filled: primary || selected
    signal clicked

    property color tone: filled ? Theme.accentText : danger ? Theme.errorText : Theme.text
    readonly property int iconSpace: icon ? glyph.width + (text ? 9 : 0) : 0
    implicitWidth: label.implicitWidth + iconSpace + 2 * padding
    implicitHeight: Theme.touch
    radius: Theme.buttonRadius
    color: filled ? Theme.accent : floating ? Theme.pane : Theme.raised
    border.color: Theme.error
    border.width: danger && !filled ? 1 : 0
    opacity: enabled ? 1 : 0.45
    activeFocusOnTab: true
    scale: tap.down ? 0.96 : 1

    Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
    Behavior on color { ColorAnimation { duration: Theme.quick } }
    Behavior on opacity { NumberAnimation { duration: Theme.normal } }

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.checked: selected
    Accessible.onPressAction: button.clicked()

    Keys.onPressed: event => {
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
            event.accepted = true;
            if (!event.isAutoRepeat)
                button.clicked();
        }
    }

    Glyph {
        id: glyph
        anchors.verticalCenter: parent.verticalCenter
        x: (parent.width - label.width - button.iconSpace) / 2
        visible: button.icon !== ""
        name: button.icon
        tone: button.tone
        size: button.text ? 20 : 24
    }
    DeckText {
        id: label
        anchors { verticalCenter: parent.verticalCenter; horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: button.iconSpace / 2 }
        width: Math.min(implicitWidth, parent.width - 12 - button.iconSpace)
        horizontalAlignment: Text.AlignHCenter
        text: button.text
        color: button.tone
        font.family: button.primary ? Theme.display : Theme.body
        font.weight: button.primary ? Font.Bold : Font.DemiBold
        font.pixelSize: button.fontSize
    }
    Tap {
        id: tap
        onHit: {
            button.forceActiveFocus();
            button.clicked();
        }
    }
}
