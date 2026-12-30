import QtQuick
import PiDeck

// A setting with its value and a button to change it.
Rectangle {
    id: row

    property string label
    property string detail
    property string value
    property alias action: button.text
    signal requested

    implicitHeight: Math.max(64, words.implicitHeight + 16)
    opacity: enabled ? 1 : 0.45
    radius: Theme.buttonRadius
    // A line below instead of a box around it.
    color: "transparent"
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 } height: 1; color: Theme.line }

    Column {
        id: words
        anchors { left: parent.left; leftMargin: 14; right: shownValue.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
        spacing: 2
        DeckText {
            width: parent.width
            text: row.label
            wrapMode: Text.WordWrap
            maximumLineCount: row.detail ? 1 : 2
            font.pixelSize: 16
            font.weight: Font.Medium
        }
        DeckText {
            width: parent.width
            visible: text !== ""
            text: row.detail
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            color: Theme.quiet
            font.pixelSize: 14
        }
    }
    DeckText {
        id: shownValue
        anchors { right: button.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
        width: Math.min(implicitWidth, 300)
        text: row.value
        font.weight: Font.DemiBold
    }
    DeckButton {
        id: button
        anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
        text: qsTr("Change")
        onClicked: row.requested()
    }
}
