import QtQuick
import PiDeck

// Instruments for what is going on around the deck, with nothing but its own
// Wi-Fi and Bluetooth. Each tile leads to a page of its own.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    signal growRequested(string id, var tile)
    readonly property var hints: [
        { key: "Enter", label: qsTr("Open") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string note: Session.simulated ? qsTr("Simulated readings") : qsTr("It only listens, and only while this page is open")
    readonly property Item entry: air

    readonly property bool wanted: shown && Window.active
    onWantedChanged: Scout.want("tools", wanted ? ["air", "link", "blue", "path"] : [])

    readonly property var trackers: Scout.things.filter(t => t.kind === "tracker" && t.signal !== null)
    readonly property var sensors: Scout.things.filter(t => (t.readings ?? []).length > 0)
    readonly property int worries: Scout.remarks.filter(r => r.level !== "good").length
    readonly property bool danger: Scout.remarks.some(r => r.level === "bad")
    readonly property string band: Scout.own.band ?? "5"
    readonly property var best: Scout.channels.find(c => c.band === band && c.best) ?? null
    readonly property var verdict: Air.verdict(Scout.way.verdict)

    Flickable {
        id: scroll
        anchors { fill: parent; topMargin: Theme.top - 6 }
        contentHeight: grid.height + 6 + Theme.bottom
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Item {
            id: grid
            readonly property int gap: Theme.gap
            readonly property real one: (width - 3 * gap) / 4
            readonly property real two: 2 * one + gap
            readonly property int high: 224
            readonly property int low: 124
            function column(n: int): real { return n * (one + gap); }
            function line(n: int): real { return n === 0 ? 0 : high + gap + (n - 1) * (low + gap); }
            x: Theme.margin; y: 6
            width: scroll.width - 2 * Theme.margin
            height: line(3) - gap

            InfoTile {
                id: air
                objectName: "tile-air"
                width: grid.two; height: grid.high
                icon: "wifi"
                label: qsTr("Wi-Fi scanner")
                aside: Scout.nets.length > 0 ? qsTr("%n network(s)", "", Scout.nets.length) : ""
                onOpened: page.growRequested("air", this)
                Spectrum {
                    id: lower
                    anchors { left: parent.left; top: parent.top; bottom: foot.top; bottomMargin: 7 }
                    width: parent.width * 0.4
                    band: "2.4"
                    detailed: false
                    nets: Scout.nets
                }
                Spectrum {
                    anchors { left: lower.right; leftMargin: 18; right: parent.right; top: parent.top; bottom: lower.bottom }
                    band: "5"
                    detailed: false
                    nets: Scout.nets
                }
                DeckText {
                    anchors.centerIn: parent
                    visible: Scout.nets.length === 0
                    text: Air.fault("air", Scout.faults) || qsTr("Listening …")
                    color: Theme.quiet
                }
                Item {
                    id: foot
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: -3 }
                    height: 18
                    DeckText { x: 0; text: Fmt.number(2.4, 1) + " GHz"; color: Theme.quiet; font.pixelSize: 14 }
                    DeckText { x: lower.width + 18; text: "5 GHz"; color: Theme.quiet; font.pixelSize: 14 }
                }
            }
            InfoTile {
                objectName: "tile-blue"
                x: grid.column(2)
                width: grid.two; height: grid.high
                icon: "bluetooth"
                label: qsTr("Bluetooth scanner")
                onOpened: page.growRequested("blue", this)
                value: Air.fault("blue", Scout.faults) ? "" : String(Scout.things.filter(t => t.signal !== null).length)
                detail: qsTr("devices in reach")
                Radar {
                    anchors { right: parent.right; rightMargin: 4; top: parent.top; topMargin: -26; bottom: parent.bottom; bottomMargin: -4 }
                    width: height
                    small: true
                    things: Scout.things
                    scanning: page.wanted && Air.fault("blue", Scout.faults) === ""
                }
                DeckText {
                    anchors { left: parent.left; bottom: parent.bottom }
                    width: parent.width / 2
                    visible: text !== ""
                    text: Air.fault("blue", Scout.faults)
                    color: Theme.quiet
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                }
            }

            InfoTile {
                objectName: "tile-signal"
                y: grid.line(1)
                width: grid.one; height: grid.low
                icon: "pulse"
                label: qsTr("Signal")
                value: Scout.link.connected ? "−" + Math.abs(Scout.link.signal) : Fmt.none
                unit: "dBm"
                aside: Scout.link.connected ? Air.strength(Scout.link.signal) : ""
                share: Scout.link.connected ? Air.share(Scout.link.signal) : 0
                limits: [1, 1, 1]
                onOpened: page.growRequested("signal", this)
            }
            InfoTile {
                objectName: "tile-channels"
                x: grid.column(1); y: grid.line(1)
                width: grid.one; height: grid.low
                icon: "bars"
                label: qsTr("Channels")
                value: Scout.own.channel ?? Fmt.none
                unit: Scout.own.band ? (Scout.own.band === "5" ? "5" : Fmt.number(2.4, 1)) + " GHz" : ""
                detail: !page.best ? "" : page.best.mine ? qsTr("nothing is quieter") : qsTr("%1 is quieter").arg(page.best.channel)
                onOpened: page.growRequested("channels", this)
            }
            InfoTile {
                objectName: "tile-guard"
                x: grid.column(2); y: grid.line(1)
                width: grid.one; height: grid.low
                icon: "shield"
                label: qsTr("Wi-Fi check")
                word: true
                alarming: page.danger
                value: Scout.remarks.length === 0 ? Fmt.none : page.danger ? qsTr("Not safe") : page.worries > 0 ? qsTr("Almost perfect") : qsTr("Safe")
                detail: Scout.remarks.length === 0 ? "" : page.worries > 0 ? qsTr("%n hint(s)", "", page.worries) : qsTr("nothing to improve")
                onOpened: page.growRequested("guard", this)
            }
            InfoTile {
                objectName: "tile-route"
                x: grid.column(3); y: grid.line(1)
                width: grid.one; height: grid.low
                icon: "route"
                label: qsTr("Connection")
                word: true
                alarming: page.verdict.bad
                value: page.verdict.word
                detail: Scout.way.outside?.average ? Air.ms(Scout.way.outside.average) + " " + qsTr("to the internet") : ""
                onOpened: page.growRequested("route", this)
            }

            InfoTile {
                objectName: "tile-lan"
                y: grid.line(2)
                width: grid.one; height: grid.low
                icon: "router"
                label: qsTr("Home network")
                word: true
                value: Scout.devices.length > 0 ? qsTr("%n device(s)", "", Scout.devices.filter(d => !d.last).length) : qsTr("Who is there?")
                detail: Scout.devices.some(d => d.fresh) ? qsTr("%1 new").arg(Scout.devices.filter(d => d.fresh).length) : qsTr("names and services")
                onOpened: page.growRequested("lan", this)
            }
            InfoTile {
                objectName: "tile-seek"
                x: grid.column(1); y: grid.line(2)
                width: grid.one; height: grid.low
                icon: "search"
                label: qsTr("Finder")
                word: true
                value: qsTr("Lost something?")
                detail: qsTr("warmer or colder")
                onOpened: page.growRequested("seek", this)
            }
            InfoTile {
                objectName: "tile-trackers"
                x: grid.column(2); y: grid.line(2)
                width: grid.one; height: grid.low
                icon: "tag"
                label: qsTr("Trackers")
                value: Air.fault("blue", Scout.faults) ? Fmt.none : page.trackers.length
                unit: qsTr("in reach")
                detail: page.trackers.some(t => t.alone) ? qsTr("one without its owner") : qsTr("AirTag, Tile and others")
                onOpened: page.growRequested("trackers", this)
            }
            InfoTile {
                objectName: "tile-sensors"
                x: grid.column(3); y: grid.line(2)
                width: grid.one; height: grid.low
                icon: "thermometer"
                label: qsTr("Sensors")
                value: Air.fault("blue", Scout.faults) ? Fmt.none : page.sensors.length
                unit: qsTr("in reach")
                detail: page.sensors.length > 0 ? page.sensors[0].readings.filter(r => r.kind !== "battery").map(r => Air.reading(r)).slice(0, 2).join(" · ") : qsTr("read along")
                onOpened: page.growRequested("sensors", this)
            }
        }
    }
}
