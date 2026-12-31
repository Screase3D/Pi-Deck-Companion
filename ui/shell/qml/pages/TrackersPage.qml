import QtQuick
import PiDeck

// Tags that tell others where they are, and whether one of them stays close
// to the deck without its owner.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    readonly property var hints: [
        { key: "Enter", label: qsTr("Find it") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string note: qsTr("Nothing about them is kept")
    readonly property Item entry: null
    function land(): void { list.land(); }

    // Only what somebody sees is worked out again and again.
    property var things: []
    Binding on things { value: Scout.things; when: page.shown; restoreMode: Binding.RestoreNone }
    readonly property bool wanted: shown && Window.active
    onWantedChanged: Scout.want("trackers", wanted ? ["blue"] : [])

    readonly property var trackers: page.things.filter(t => t.kind === "tracker" && t.signal !== null && t.signal !== undefined)
    readonly property var alone: trackers.filter(t => t.alone)
    // Long enough to have come along.
    readonly property bool follows: alone.some(t => t.since > 600)

    Panel {
        id: left
        anchors { left: parent.left; leftMargin: Theme.margin; top: parent.top; topMargin: Theme.top; bottom: parent.bottom; bottomMargin: Theme.bottom }
        width: 330
        Column {
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.inner }
            spacing: 12
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 118; height: 118; radius: 59
                color: page.follows ? Theme.error : page.alone.length > 0 ? Theme.accent : Theme.raised
                Behavior on color { ColorAnimation { duration: Theme.slow } }
                Glyph { anchors.centerIn: parent; name: page.trackers.length > 0 ? "tag" : "check"; size: 62; tone: page.alone.length > 0 ? Theme.accentText : Theme.cool }
            }
            Heading {
                objectName: "trackerWord"
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: 2
                font.pixelSize: 22
                text: page.follows ? qsTr("One stays with you") : page.alone.length > 0 ? qsTr("One is without its owner") : page.trackers.length > 0 ? qsTr("Their owners are near") : qsTr("No tracker in reach")
            }
            DeckText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: 7
                color: Theme.quiet
                font.pixelSize: 15
                lineHeight: 1.12
                text: page.alone.length > 0 ? qsTr("If it is not yours and is still there after you have gone somewhere else, look through your bag, your jacket and the car. The finder leads you to it.")
                    : qsTr("Leave this page open on the road. A tag that is away from its owner and stays in reach for a while is worth a look.")
            }
        }
    }
    Panel {
        anchors { left: left.right; leftMargin: Theme.gap; right: parent.right; rightMargin: Theme.margin; top: left.top; bottom: left.bottom }
        ToolList {
            id: list
            anchors { fill: parent; topMargin: 6; bottomMargin: 6 }
            rank: "signal"
            first: "alone"
            rows: page.trackers
            emptyText: qsTr("AirTags, SmartTags, Tiles and trackers of the Google network appear here as soon as one is in reach.")
            delegate: ToolRow {
                required property var row
                objectName: "tracker-" + row.address
                x: 8
                width: ListView.view.width - 16
                implicitHeight: 66
                icon: "tag"
                label: Air.thing(row)
                detail: (row.alone ? qsTr("without its owner") : qsTr("its owner is near")) + " · " + Air.since(row.since)
                dbm: row.signal
                alarming: row.alone
                onPicked: {
                    Scout.sought = row.id;
                    page.openRequested("seek");
                }
            }
        }
    }
    ToolHint { anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom } topic: "blue"; color: Theme.surface }
}
