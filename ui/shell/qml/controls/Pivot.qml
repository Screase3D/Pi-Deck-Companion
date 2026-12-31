import QtQuick
import PiDeck

// The title of a page. Its sisters stand next to it in small letters and lead
// there.
Row {
    id: pivot
    property var pages: []
    property string current
    signal opened(string id)

    height: Theme.touch
    spacing: 24

    Repeater {
        model: pivot.pages
        Item {
            id: entry
            required property var modelData
            readonly property bool active: modelData.id === pivot.current
            readonly property int focusMargin: 6
            readonly property int radius: 10
            width: label.implicitWidth
            height: pivot.height
            activeFocusOnTab: pivot.pages.length > 1
            Accessible.role: pivot.pages.length > 1 ? Accessible.PageTab : Accessible.Heading
            Accessible.name: modelData.label
            Accessible.selected: active
            Keys.onReturnPressed: pivot.opened(modelData.id)
            Keys.onEnterPressed: pivot.opened(modelData.id)

            DeckText {
                id: label
                // Everything stands on one line.
                anchors { baseline: parent.top; baselineOffset: 34 }
                text: entry.modelData.label
                color: entry.active ? Theme.text : Theme.quiet
                font.family: entry.active ? Theme.display : Theme.body
                font.weight: entry.active ? Font.ExtraBold : Font.DemiBold
                font.pixelSize: entry.active ? 30 : 17
                font.letterSpacing: entry.active ? -1 : 0
            }
            Rectangle { anchors { left: label.right; leftMargin: 3; top: label.top; topMargin: 2 } width: 8; height: 8; radius: 4; color: Theme.accent; visible: !entry.active && (entry.modelData.mark ?? false) }
            Tap { enabled: !entry.active; around: 10; onHit: pivot.opened(entry.modelData.id) }
        }
    }
}
