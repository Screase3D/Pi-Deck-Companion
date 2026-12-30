import QtQuick
import PiDeck

// What the keys do, for those who use them, and what goes on in the
// background. Takes no room without either.
Item {
    id: footer

    // List of `key` and `label`.
    property var hints: []
    // Only for those who read the keys.
    property string note
    // What happens right now, for everybody.
    property string going
    readonly property bool typing: Navigator.keyboard && hints.length > 0
    readonly property bool wanted: typing || going !== ""
    height: wanted ? 34 : 0
    visible: height > 0
    clip: height < 34
    Behavior on height { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }

    Row {
        anchors { left: parent.left; leftMargin: Theme.margin; top: parent.top; topMargin: 2 }
        spacing: 20
        visible: footer.typing
        Repeater {
            model: footer.hints.concat([{ key: "M", label: qsTr("Quick menu") }])
            KeyHint {
                required property var modelData
                key: modelData.key
                label: modelData.label
            }
        }
    }
    DeckText {
        anchors { right: parent.right; rightMargin: Theme.margin; top: parent.top; topMargin: 4 }
        text: footer.going || (footer.typing ? footer.note : "")
        color: Theme.quiet
        font.pixelSize: 15
    }
}
