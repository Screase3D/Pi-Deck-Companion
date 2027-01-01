import QtQuick
import PiDeck

// Readings that sensors send around for everybody, without pairing.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    readonly property var hints: [{ key: "Esc", label: qsTr("Back") }]
    readonly property string note: qsTr("BTHome, Xiaomi, RuuviTag and others that send openly")
    readonly property Item entry: board

    // Only what somebody sees is worked out again and again.
    property var things: []
    Binding on things { value: Scout.things; when: page.shown; restoreMode: Binding.RestoreNone }
    readonly property bool wanted: shown && Window.active
    onWantedChanged: Scout.want("sensors", wanted ? ["blue"] : [])

    readonly property var open: page.things.filter(t => (t.readings ?? []).length > 0)
    readonly property int closed: page.things.filter(t => t.locked).length

    // The grid would hand the focus on to the first sensor.
    Item {
        id: board
        anchors.fill: grid
        activeFocusOnTab: true
        readonly property int focusMargin: 0
        readonly property int radius: Theme.radius
        Accessible.role: Accessible.List
        Keys.onDownPressed: event => { event.accepted = !grid.atYEnd; if (!grid.atYEnd) grid.contentY = Math.min(grid.contentHeight - grid.height, grid.contentY + grid.cellHeight); }
        Keys.onUpPressed: event => { event.accepted = !grid.atYBeginning; if (!grid.atYBeginning) grid.contentY = Math.max(0, grid.contentY - grid.cellHeight); }
    }
    GridView {
        id: grid
        objectName: "sensors"
        anchors { fill: parent; topMargin: Theme.top; bottomMargin: note.visible ? 44 : Theme.bottom; leftMargin: Theme.margin; rightMargin: Theme.margin - Theme.gap }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        cellWidth: Math.floor(width / 3)
        cellHeight: 186
        model: KeyedList { rows: page.open }
        delegate: Item {
            id: cell
            required property var row
            // By their place: each look at the list makes new objects of it.
            readonly property var told: row.readings.filter(r => r.kind !== "battery")
            readonly property var first: told[0] ?? row.readings[0]
            readonly property var others: told.slice(1)
            readonly property var power: row.battery ?? row.readings.find(r => r.kind === "battery")?.value ?? null
            width: grid.cellWidth; height: grid.cellHeight
            Panel {
                anchors { fill: parent; rightMargin: Theme.gap; bottomMargin: Theme.gap }
                Glyph { id: sign; x: 18; y: 17; name: "thermometer"; size: 21; tone: Theme.quiet }
                DeckText { anchors { left: sign.right; leftMargin: 9; right: bars.left; rightMargin: 8; verticalCenter: sign.verticalCenter } text: Air.thing(cell.row); color: Theme.quiet; font.weight: Font.Medium }
                SignalBars { id: bars; anchors { right: parent.right; rightMargin: 18; verticalCenter: sign.verticalCenter } dbm: cell.row.signal; tone: Theme.quiet }
                DeckText {
                    id: large
                    anchors { left: parent.left; right: parent.right; margins: 18; top: sign.bottom; topMargin: 10 }
                    text: Air.reading(cell.first)
                    font.family: Theme.display
                    font.weight: Font.ExtraBold
                    font.pixelSize: 36
                    font.letterSpacing: -1
                }
                Column {
                    anchors { left: parent.left; right: parent.right; margins: 18; bottom: parent.bottom; bottomMargin: 14 }
                    spacing: 2
                    DeckText { width: parent.width; text: cell.others.length > 0 ? cell.others.slice(0, 2).map(r => Air.measure(r.kind) + " " + Air.reading(r)).join(" · ") : Air.measure(cell.first.kind); font.weight: Font.DemiBold; font.pixelSize: 15; wrapMode: Text.Wrap; maximumLineCount: 2 }
                    DeckText { width: parent.width; text: [cell.row.label, cell.power !== null ? qsTr("battery %1").arg(Fmt.percent(cell.power)) : ""].filter(t => t !== "").join(" · "); color: Theme.quiet; font.pixelSize: 14 }
                }
            }
        }
    }
    DeckText {
        id: note
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.margin; rightMargin: Theme.margin; bottomMargin: 14 }
        visible: page.closed > 0
        text: qsTr("%n sensor(s) with encrypted readings, only the right app knows the key", "", page.closed)
        color: Theme.quiet
        font.pixelSize: 15
    }
    Panel {
        anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom }
        visible: grid.count === 0
        Column {
            anchors.centerIn: parent
            width: 520
            spacing: 14
            Glyph { anchors.horizontalCenter: parent.horizontalCenter; name: "thermometer"; size: 44; tone: Theme.quiet }
            Heading { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: qsTr("No sensor speaks openly here yet"); font.pixelSize: 22 }
            DeckText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 5; color: Theme.quiet; lineHeight: 1.15; text: qsTr("Many send only once a minute. An ESP32 can do it too: with BTHome its readings appear here without any pairing.") }
        }
    }
    ToolHint { anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom } topic: "blue"; color: Theme.surface }
}
