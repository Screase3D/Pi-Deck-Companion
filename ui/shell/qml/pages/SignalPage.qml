import QtQuick
import PiDeck

// How strong the own Wi-Fi is right here, and at the places somebody has
// walked to.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    signal inputRequested(var question, var callback)
    readonly property var hints: [
        { key: "Enter", label: qsTr("Mark this place") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string note: qsTr("Once a second")
    readonly property Item entry: mark

    function showForScreenshot(name: string): void { keep([{ signal: -48, down: 780, name: qsTr("Desk") }, { signal: -63, down: 390, name: qsTr("Kitchen") }, { signal: -79, down: 58, name: qsTr("Balcony") }]); }
    // Only what somebody sees is worked out again and again.
    property var strengths: []
    Binding on strengths { value: Scout.strengths; when: page.shown; restoreMode: Binding.RestoreNone }
    property var link: ({})
    Binding on link { value: Scout.link; when: page.shown; restoreMode: Binding.RestoreNone }
    readonly property bool wanted: shown && Window.active
    onWantedChanged: Scout.want("signal", wanted ? ["link"] : [])

    readonly property bool here: link.connected ?? false
    readonly property var places: Prefs.walkPlaces.map(line => {
        const parts = line.split(" ");
        return { signal: Number(parts[0]), down: Number(parts[1]), name: parts.slice(2).join(" ") };
    })
    function keep(list: var): void { Prefs.walkPlaces = list.map(p => [p.signal, p.down, p.name].join(" ")); }
    // The last three seconds, a single one jumps.
    readonly property var calm: {
        const last = page.strengths.slice(-3).filter(v => v !== null && v !== undefined);
        return last.length > 0 ? Math.round(last.reduce((a, b) => a + b, 0) / last.length) : null;
    }
    function remember(): void {
        const now = { signal: calm, down: Math.round(link.down ?? 0) };
        inputRequested({ title: qsTr("Where are you?"), text: Air.dbm(now.signal) + ", " + Air.strength(now.signal), action: qsTr("Mark"), placeholder: qsTr("Kitchen") }, name => {
            const text = name.trim().slice(0, 24);
            if (text === "")
                return;
            // The same place again takes the new value.
            keep([Object.assign({ name: text }, now)].concat(places.filter(p => p.name !== text)).slice(0, 24));
        });
    }

    Panel {
        id: left
        anchors { left: parent.left; leftMargin: Theme.margin; top: parent.top; topMargin: Theme.top; bottom: parent.bottom; bottomMargin: Theme.bottom }
        width: 540
        DeckText {
            id: number
            x: Theme.inner; y: 12
            text: page.here ? "−" + Math.abs(page.link.signal) : Fmt.none
            font.family: Theme.display
            font.weight: Font.ExtraBold
            font.pixelSize: 76
            font.letterSpacing: -4
        }
        DeckText { anchors { left: number.right; leftMargin: 10; baseline: number.baseline } text: "dBm"; color: Theme.quiet; font.pixelSize: 20 }
        Column {
            anchors { right: parent.right; rightMargin: Theme.inner; top: parent.top; topMargin: 24 }
            width: 250
            spacing: 4
            DeckText { width: parent.width; horizontalAlignment: Text.AlignRight; text: page.here ? page.link.name : qsTr("Not connected"); font.weight: Font.Bold; font.pixelSize: 19 }
            DeckText { width: parent.width; horizontalAlignment: Text.AlignRight; text: page.here ? Air.place(page.link) : ""; color: Theme.quiet }
        }
        SlashMeter {
            id: meter
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: Theme.inner; rightMargin: Theme.inner; topMargin: 112 }
            height: 34
            bars: 32
            limits: [1, 1, 1]
            colors: [Theme.strength(page.calm), Theme.cool, Theme.cool, Theme.cool]
            value: page.here ? Air.share(page.link.signal) : 0
        }
        HistoryGraph {
            anchors { left: parent.left; right: parent.right; top: meter.bottom; bottom: values.top; leftMargin: Theme.inner; rightMargin: Theme.inner; topMargin: 12; bottomMargin: 6 }
            from: -90
            to: -30
            color: Theme.strength(page.calm)
            label: value => "−" + Math.abs(value)
            values: page.strengths
        }
        Row {
            id: values
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.inner; rightMargin: Theme.inner; bottomMargin: 14 }
            Repeater {
                model: [
                    { label: qsTr("Down"), value: Fmt.unit(page.link.down, 0, "Mbit/s") },
                    { label: qsTr("Up"), value: Fmt.unit(page.link.up, 0, "Mbit/s") },
                    { label: qsTr("Sent again"), value: Fmt.number(page.link.lost, 0) }
                ]
                Column {
                    required property var modelData
                    width: values.width / 3
                    DeckText { width: parent.width; text: parent.modelData.label; color: Theme.quiet; font.pixelSize: 14 }
                    DeckText { width: parent.width; text: parent.modelData.value; font.weight: Font.Bold; font.pixelSize: 18 }
                }
            }
        }
    }
    Panel {
        anchors { left: left.right; leftMargin: Theme.gap; right: parent.right; rightMargin: Theme.margin; top: left.top; bottom: left.bottom }
        Heading { id: title; x: Theme.inner; y: 16; text: qsTr("Walk through your home") }
        DeckText {
            id: about
            anchors { left: parent.left; right: parent.right; top: title.bottom; margins: Theme.inner; topMargin: 4 }
            text: qsTr("Stop in every room and mark it. Then you see where a repeater would help.")
            color: Theme.quiet
            wrapMode: Text.Wrap
            maximumLineCount: 3
            font.pixelSize: 15
        }
        ToolList {
            anchors { left: parent.left; right: parent.right; top: about.bottom; topMargin: 6; bottom: buttons.top; bottomMargin: 6 }
            key: "name"
            rank: "signal"
            slack: 0
            rows: page.places
            emptyText: qsTr("No place marked yet.")
            delegate: ToolRow {
                required property var row
                x: 8
                width: ListView.view.width - 16
                icon: "pin"
                label: row.name
                detail: Air.strength(row.signal) + (row.down ? " · " + Fmt.unit(row.down, 0, "Mbit/s") : "")
                dbm: row.signal
                onPicked: page.confirmRequested(qsTr("Forget %1?").arg(row.name), "", qsTr("Forget"), () => page.keep(page.places.filter(p => p.name !== row.name)))
            }
        }
        Row {
            id: buttons
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
            spacing: Theme.buttonGap
            DeckButton { id: mark; objectName: "markPlace"; width: parent.width - (clear.visible ? clear.width + 8 : 0); primary: true; icon: "pin"; text: qsTr("Mark this place"); enabled: page.here && page.calm !== null; onClicked: page.remember() }
            DeckButton { id: clear; visible: page.places.length > 0; width: 52; padding: 0; icon: "trash"; Accessible.name: qsTr("Forget all places"); onClicked: page.confirmRequested(qsTr("Forget all places?"), "", qsTr("Forget"), () => page.keep([])) }
        }
    }
    signal confirmRequested(string title, string text, string action, var callback)
    ToolHint { anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom } topic: "link"; color: Theme.surface }
}
