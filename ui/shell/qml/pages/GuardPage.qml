import QtQuick
import PiDeck

// How safe the own Wi-Fi is, and what to do about the rest.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    readonly property var hints: [{ key: "Esc", label: qsTr("Back") }]
    readonly property string note: qsTr("Judged by what the router says about itself")
    readonly property Item entry: list

    // Only what somebody sees is worked out again and again.
    property var remarks: []
    Binding on remarks { value: Scout.remarks; when: page.shown; restoreMode: Binding.RestoreNone }
    readonly property bool wanted: shown && Window.active
    onWantedChanged: Scout.want("guard", wanted ? ["air"] : [])

    readonly property int bad: page.remarks.filter(r => r.level === "bad").length
    readonly property int hinted: page.remarks.filter(r => r.level === "hint").length
    readonly property bool known: page.remarks.length > 0
    readonly property real mark: known ? Math.max(0.1, 1 - bad * 0.45 - hinted * 0.12) : 0

    Panel {
        id: left
        anchors { left: parent.left; leftMargin: Theme.margin; top: parent.top; topMargin: Theme.top; bottom: parent.bottom; bottomMargin: Theme.bottom }
        width: 296
        Column {
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.inner }
            spacing: 12
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 132; height: 132; radius: 66
                color: page.bad > 0 ? Theme.error : page.known ? Theme.accent : Theme.raised
                Behavior on color { ColorAnimation { duration: Theme.slow } }
                Glyph { anchors.centerIn: parent; name: page.bad > 0 ? "warning" : "shield"; size: 72; tone: page.known ? Theme.accentText : Theme.quiet }
            }
            Heading {
                objectName: "guardWord"
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 24
                text: !page.known ? qsTr("Listening …") : page.bad > 0 ? qsTr("Not safe") : page.hinted > 0 ? qsTr("Almost perfect") : qsTr("Safe")
            }
            DeckText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: Scout.own.name ?? qsTr("Not connected")
                font.weight: Font.DemiBold
            }
            SlashMeter { width: parent.width; height: 20; bars: 20; limits: [1, 1, 1]; colors: [page.bad > 0 ? Theme.error : Theme.accent, Theme.accent, Theme.accent, Theme.accent]; value: page.mark }
            DeckText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: Air.security(Scout.own.security) + (Scout.own.maker ? " · " + Scout.own.maker : "")
                color: Theme.quiet
                font.pixelSize: 15
            }
        }
    }
    Flickable {
        id: list
        anchors { left: left.right; leftMargin: Theme.gap; right: parent.right; rightMargin: Theme.margin; top: left.top; bottom: left.bottom }
        contentHeight: cards.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        readonly property int focusMargin: 0
        readonly property int radius: Theme.radius
        Accessible.role: Accessible.List
        Keys.onDownPressed: event => { event.accepted = !atYEnd; if (!atYEnd) contentY = Math.min(contentHeight - height, contentY + 90); }
        Keys.onUpPressed: event => { event.accepted = !atYBeginning; if (!atYBeginning) contentY = Math.max(0, contentY - 90); }
        Column {
            id: cards
            width: list.width
            spacing: 10
            Repeater {
                model: page.remarks
                Panel {
                    id: card
                    required property var modelData
                    readonly property var words: Air.remark(modelData)
                    width: cards.width
                    height: content.height + 28
                    Rectangle {
                        id: sign
                        x: 16; y: 16
                        width: 36; height: 36; radius: 12
                        color: card.modelData.level === "bad" ? Theme.error : card.modelData.level === "hint" ? Theme.accent : Theme.raised
                        Glyph { anchors.centerIn: parent; name: card.modelData.level === "good" ? "check" : card.modelData.level === "hint" ? "info" : "warning"; size: 20; tone: card.modelData.level === "good" ? Theme.cool : Theme.accentText }
                    }
                    Column {
                        id: content
                        anchors { left: sign.right; leftMargin: 14; right: parent.right; rightMargin: 16; top: parent.top; topMargin: 14 }
                        spacing: 3
                        DeckText { width: parent.width; text: card.words.title; font.weight: Font.Bold; font.pixelSize: 17 }
                        DeckText { width: parent.width; text: card.words.text; color: Theme.quiet; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 15; lineHeight: 1.12 }
                    }
                }
            }
        }
    }
    DeckText {
        anchors.centerIn: list
        visible: !page.known
        width: list.width - 60
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        maximumLineCount: 3
        text: Scout.nets.length > 0 ? qsTr("The deck is connected to no Wi-Fi, so there is nothing to check.") : qsTr("Listening …")
        color: Theme.quiet
    }
    ToolHint { anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom } topic: "air"; color: Theme.surface }
}
