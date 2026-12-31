import QtQuick
import PiDeck

// A setting with a few choices.
Rectangle {
    id: row

    property string label
    property string detail
    property alias options: choices.options
    property alias current: choices.current
    property alias buttonHeight: choices.buttonHeight
    property alias padding: choices.padding
    signal picked(var value)

    implicitHeight: Math.max(64, words.implicitHeight + 16)
    opacity: enabled ? 1 : 0.45
    radius: Theme.buttonRadius
    // A line below instead of a box around it.
    color: "transparent"
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 } height: 1; color: Theme.line }

    Column {
        id: words
        anchors { left: parent.left; leftMargin: 14; right: choices.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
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
    Segmented {
        id: choices
        anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
        padding: 14
        onPicked: value => row.picked(value)
    }
}
