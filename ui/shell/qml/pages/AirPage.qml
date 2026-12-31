import QtQuick
import PiDeck

// Every Wi-Fi in reach and what there is to know about it.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    readonly property var hints: [
        { key: "Enter", label: qsTr("Show") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string note: qsTr("What routers call out by themselves")
    readonly property Item entry: null
    function land(): void { bands.focusCurrent(); }

    function showForScreenshot(name: string): void { chosen = page.nets.find(n => n.security === "wep")?.bssid ?? ""; }
    // Only what somebody sees is worked out again and again.
    property var nets: []
    Binding on nets { value: Scout.nets; when: page.shown; restoreMode: Binding.RestoreNone }
    property var own: ({})
    Binding on own { value: Scout.own; when: page.shown; restoreMode: Binding.RestoreNone }
    property var link: ({})
    Binding on link { value: Scout.link; when: page.shown; restoreMode: Binding.RestoreNone }
    readonly property bool wanted: shown && Window.active
    onWantedChanged: Scout.want("air", wanted ? ["air", "link"] : [])

    property string band: "all"
    property string chosen
    readonly property var net: page.nets.find(n => n.bssid === chosen) ?? (page.own.bssid ? page.own : page.nets[0]) ?? null

    Panel {
        id: left
        anchors { left: parent.left; leftMargin: Theme.margin; top: parent.top; topMargin: Theme.top; bottom: parent.bottom; bottomMargin: Theme.bottom }
        width: 452
        Segmented {
            id: bands
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            stretch: true
            buttonHeight: 44
            options: [
                { value: "all", label: qsTr("All") + " · " + page.nets.length },
                { value: "2.4", label: Fmt.number(2.4, 1) + " GHz" },
                { value: "5", label: "5 GHz" }
            ]
            current: page.band
            onPicked: value => page.band = value
        }
        ToolList {
            id: list
            anchors { left: parent.left; right: parent.right; top: bands.bottom; topMargin: 4; bottom: parent.bottom; bottomMargin: 6 }
            key: "bssid"
            rank: "signal"
            first: "mine"
            rows: page.nets.filter(n => page.band === "all" || n.band === page.band)
            emptyText: qsTr("Listening …")
            delegate: ToolRow {
                required property var row
                objectName: "net-" + row.bssid
                x: 8
                width: ListView.view.width - 16
                icon: Air.weak(row.security) ? "warning" : row.name ? "wifi" : "eye-off"
                label: Air.network(row)
                detail: Air.place(row) + " · " + Air.security(row.security)
                dbm: row.signal
                own: row.mine
                chosen: page.net?.bssid === row.bssid
                onPicked: page.chosen = row.bssid
            }
        }
    }
    Panel {
        anchors { left: left.right; leftMargin: Theme.gap; right: parent.right; rightMargin: Theme.margin; top: left.top; bottom: left.bottom }
        visible: !!page.net
        Column {
            id: facts
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.inner }
            spacing: 0
            Heading { width: parent.width; text: Air.network(page.net); font.pixelSize: 22 }
            DeckText {
                width: parent.width
                height: 26
                text: page.net?.mine ? qsTr("The deck is connected to it") : page.net?.same ? qsTr("Belongs to your Wi-Fi") : page.net?.maker || qsTr("Maker unknown")
                color: page.net?.mine ? Theme.accent : Theme.quiet
            }
            Item {
                width: parent.width; height: 96
                DeckText {
                    id: number
                    y: 10
                    text: "−" + Math.abs(page.net?.signal ?? 0)
                    font.family: Theme.display
                    font.weight: Font.ExtraBold
                    font.pixelSize: 44
                    font.letterSpacing: -2
                }
                DeckText { anchors { left: number.left; top: number.bottom; topMargin: -4 } text: "dBm · " + Air.strength(page.net?.signal); color: Theme.quiet; font.pixelSize: 14 }
                LineShape {
                    anchors { left: parent.left; leftMargin: 150; right: parent.right; top: parent.top; topMargin: 14; bottom: parent.bottom; bottomMargin: 12 }
                    textureSize: Qt.size(Math.ceil(width * Theme.scale), Math.ceil(height * Theme.scale))
                    color: Theme.strength(page.net?.signal)
                    fill: 0.2
                    lineWidth: 2.5
                    points: {
                        const past = page.net?.history ?? [];
                        if (width <= 0 || past.length === 0)
                            return [];
                        const all = past.length > 1 ? past : [past[0], past[0]];
                        return all.map((v, i) => Qt.point(i / (all.length - 1) * width, 2 + (height - 4) * (1 - Air.share(v))));
                    }
                }
            }
        }
        Flickable {
            id: more
            anchors { left: parent.left; right: parent.right; top: facts.bottom; bottom: parent.bottom; leftMargin: Theme.inner; rightMargin: Theme.inner; bottomMargin: 12 }
            contentHeight: rows.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: rows
                width: more.width
                ValueRow { width: parent.width; label: qsTr("Security"); value: Air.security(page.net?.security); tone: Air.weak(page.net?.security) ? Theme.errorText : Theme.text }
                ValueRow { width: parent.width; label: qsTr("Frequency"); value: Air.place(page.net) }
                ValueRow { width: parent.width; label: qsTr("Width"); value: (page.net?.width ?? 0) + " MHz" }
                ValueRow { width: parent.width; label: qsTr("Standard"); value: Air.standard(page.net) }
                ValueRow { width: parent.width; visible: page.net?.load !== undefined && page.net?.load !== null; label: qsTr("Busy"); value: Fmt.percent((page.net?.load ?? 0) * 100) + (page.net?.clients ? " · " + qsTr("%n device(s)", "", page.net.clients) : "") }
                ValueRow { width: parent.width; visible: !!page.net?.mine && !!page.link.down; label: qsTr("Rate"); value: Fmt.unit(page.link.down, 0, "Mbit/s") }
                ValueRow { width: parent.width; visible: !!page.net?.maker; label: qsTr("Maker"); value: page.net?.maker ?? "" }
                ValueRow { width: parent.width; label: qsTr("Address"); value: page.net?.bssid ?? "" }
            }
        }
    }
    ToolHint { anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom } topic: "air"; color: Theme.surface }
}
