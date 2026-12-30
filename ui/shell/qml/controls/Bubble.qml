import QtQuick
import PiDeck

// One part of a conversation. The user is on the right, what the assistant says
// stands on the background itself.
Item {
    id: bubble

    property string who
    property string text
    // What the assistant does at the moment.
    property string activity
    readonly property bool own: who === "user"
    readonly property bool bad: who === "error"

    height: box.height

    Rectangle {
        id: box
        x: bubble.own ? parent.width - width : 0
        readonly property int edge: bubble.own || bubble.bad ? 18 : 2
        width: Math.min(Math.max(label.implicitWidth, busy.visible ? busy.implicitWidth : 0) + 2 * edge, parent.width * 0.84)
        height: content.height + (bubble.own || bubble.bad ? 24 : 8)
        radius: Theme.radius
        color: bubble.own ? Theme.accent : "transparent"
        border { color: bubble.bad ? Theme.error : "transparent"; width: 2 }
        Column {
            id: content
            x: box.edge; y: (box.height - height) / 2
            width: parent.width - 2 * box.edge
            spacing: 6
            DeckText {
                id: label
                width: parent.width
                visible: text !== ""
                text: bubble.text
                // The answer has been freed of pictures before, see chat.cpp.
                textFormat: bubble.who === "assistant" ? Text.MarkdownText : Text.PlainText
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                lineHeight: bubble.own && lineCount < 2 ? 1 : 1.25
                color: bubble.own ? Theme.accentText : bubble.bad ? Theme.errorText : Theme.text
                font.pixelSize: bubble.own ? 17 : text.length < 260 ? 20 : 17
                font.weight: bubble.own ? Font.Medium : Font.Normal
                linkColor: Theme.accent
            }
            DeckText {
                id: busy
                visible: text !== ""
                text: bubble.activity
                color: Theme.quiet
                font.pixelSize: 15
                SequentialAnimation on opacity {
                    running: busy.visible && Theme.motion
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.45; duration: 700; easing.type: Easing.InOutQuad }
                    NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutQuad }
                }
            }
        }
    }
}
