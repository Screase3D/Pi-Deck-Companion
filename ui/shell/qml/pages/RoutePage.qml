import QtQuick
import PiDeck

// Where a slow connection gets stuck.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    readonly property var hints: [
        { key: "Enter", label: qsTr("Measure") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string note: qsTr("Once a second")
    readonly property Item entry: start

    function showForScreenshot(name: string): void { Scout.measure(); }
    // Only what somebody sees is worked out again and again.
    property var way: ({})
    Binding on way { value: Scout.way; when: page.shown; restoreMode: Binding.RestoreNone }
    readonly property bool wanted: shown && Window.active
    onWantedChanged: Scout.want("route", wanted ? ["path", "link"] : [])

    readonly property var near: way.gateway ?? ({})
    readonly property var far: way.outside ?? ({})
    readonly property var verdict: Air.verdict(way.verdict)
    readonly property string phase: Scout.speed.phase ?? ""
    readonly property bool measuring: phase === "down" || phase === "up"
    readonly property bool noWeb: way.web === "none"
    function lost(hop: var): string { return hop.lost > 0.005 ? qsTr("%1 lost").arg(Fmt.percent(hop.lost * 100)) : hop.average ? qsTr("nothing lost") : ""; }

    component Station: Column {
        id: station
        property string icon
        property string label
        property bool bad: false
        width: 104
        spacing: 7
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 68; height: 68; radius: 22
            color: station.bad ? Theme.error : Theme.raised
            Behavior on color { ColorAnimation { duration: Theme.slow } }
            Glyph { anchors.centerIn: parent; name: station.icon; size: 34; tone: station.bad ? Theme.accentText : Theme.text }
        }
        DeckText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: station.label; font.weight: Font.DemiBold; font.pixelSize: 15 }
    }

    Panel {
        id: top
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top }
        height: 226
        Row {
            id: stations
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 20 }
            readonly property real between: (top.width - 60 - 3 * 104) / 2
            Station { icon: "deck"; label: "Pi-Deck" }
            WayLine {
                width: stations.between; height: 68
                value: Air.ms(page.near.average)
                detail: page.lost(page.near)
                alive: page.wanted && !!page.near.average
                broken: page.way.verdict === "near" && !page.near.average
            }
            Station { icon: "router"; label: qsTr("Router"); bad: page.way.verdict === "near" }
            WayLine {
                width: stations.between; height: 68
                value: Air.ms(page.far.average)
                detail: page.lost(page.far)
                alive: page.wanted && !!page.far.average
                broken: page.noWeb && !page.far.average
            }
            Station { icon: "globe"; label: qsTr("Internet"); bad: page.noWeb || page.way.web === "portal" }
        }
        Column {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 22; bottomMargin: 18 }
            spacing: 5
            Heading { objectName: "routeWord"; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: page.verdict.word; font.pixelSize: 24; color: page.verdict.bad ? Theme.errorText : Theme.text }
            DeckText { width: Math.min(parent.width, 720); anchors.horizontalCenter: parent.horizontalCenter; horizontalAlignment: Text.AlignHCenter; text: page.verdict.text; color: Theme.quiet; wrapMode: Text.Wrap; maximumLineCount: 2 }
        }
    }
    Panel {
        id: left
        anchors { left: top.left; top: top.bottom; topMargin: Theme.gap; bottom: parent.bottom; bottomMargin: Theme.bottom }
        width: (top.width - Theme.gap) * 0.52
        DeckText { x: Theme.inner; y: 14; text: qsTr("Answer times"); color: Theme.quiet; font.weight: Font.Medium }
        Row {
            anchors { right: parent.right; rightMargin: Theme.inner; top: parent.top; topMargin: 15 }
            spacing: 14
            Repeater {
                model: [{ label: qsTr("Router"), tone: Theme.cool }, { label: qsTr("Internet"), tone: Theme.accent }]
                Row {
                    required property var modelData
                    spacing: 6
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: parent.modelData.tone }
                    DeckText { text: parent.modelData.label; color: Theme.quiet; font.pixelSize: 14 }
                }
            }
        }
        Item {
            id: graph
            anchors { fill: parent; leftMargin: Theme.inner; rightMargin: Theme.inner; topMargin: 44; bottomMargin: 62 }
            readonly property real most: Math.max(30, ...(page.far.history ?? []).filter(v => v !== null), ...(page.near.history ?? []).filter(v => v !== null))
            function line(list: var): var {
                const some = (list ?? []).map((v, i) => ({ v: v, i: i })).filter(p => p.v !== null && p.v !== undefined);
                return some.length < 2 || width <= 0 ? [] : some.map(p => Qt.point(p.i / (list.length - 1) * width, height - 2 - p.v / most * (height - 5)));
            }
            LineShape { anchors.fill: parent; textureSize: Qt.size(Math.ceil(width * Theme.scale), Math.ceil(height * Theme.scale)); color: Theme.accent; fill: 0.14; lineWidth: 2.5; points: graph.line(page.far.history) }
            LineShape { anchors.fill: parent; textureSize: Qt.size(Math.ceil(width * Theme.scale), Math.ceil(height * Theme.scale)); color: Theme.cool; fill: 0.14; lineWidth: 2.5; points: graph.line(page.near.history) }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.empty }
        }
        Row {
            id: values
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.inner; rightMargin: Theme.inner; bottomMargin: 12 }
            Repeater {
                model: [
                    { label: qsTr("Varies by"), value: Air.ms(page.far.jitter) },
                    { label: qsTr("Finding names"), value: Air.ms(page.way.names) },
                    { label: qsTr("Wi-Fi"), value: Scout.link.connected ? Air.dbm(Scout.link.signal) : Fmt.none }
                ]
                Column {
                    required property var modelData
                    width: values.width / 3
                    DeckText { width: parent.width; text: parent.modelData.label; color: Theme.quiet; font.pixelSize: 14 }
                    DeckText { width: parent.width; text: parent.modelData.value; font.weight: Font.Bold }
                }
            }
        }
    }
    Panel {
        anchors { left: left.right; leftMargin: Theme.gap; right: top.right; top: left.top; bottom: left.bottom }
        Row {
            id: speeds
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.inner; topMargin: 14 }
            Repeater {
                model: [{ phase: "down", icon: "download", label: qsTr("Down"), value: Scout.speed.down }, { phase: "up", icon: "upload", label: qsTr("Up"), value: Scout.speed.up }]
                Column {
                    id: way
                    required property var modelData
                    readonly property bool active: page.phase === modelData.phase
                    width: speeds.width / 2
                    spacing: 2
                    Row {
                        spacing: 7
                        Glyph { name: way.modelData.icon; size: 19; tone: way.active ? Theme.accent : Theme.quiet }
                        DeckText { text: way.modelData.label; color: Theme.quiet; font.weight: Font.Medium }
                    }
                    DeckText {
                        width: parent.width
                        text: way.modelData.value ? Fmt.number(way.modelData.value, way.modelData.value < 10 ? 1 : 0) : Fmt.none
                        color: way.active ? Theme.accent : Theme.text
                        font.family: Theme.display
                        font.weight: Font.ExtraBold
                        font.pixelSize: 46
                        font.letterSpacing: -2
                    }
                    DeckText { text: "Mbit/s"; color: Theme.quiet; font.pixelSize: 14 }
                }
            }
        }
        DeckText {
            anchors { left: parent.left; right: parent.right; bottom: start.top; margins: Theme.inner; bottomMargin: 8 }
            text: page.phase === "failed" ? qsTr("The other side did not answer.") : qsTr("Loads and sends for a quarter of a minute, up to a few hundred megabytes.")
            color: page.phase === "failed" ? Theme.errorText : Theme.quiet
            font.pixelSize: 14
            wrapMode: Text.Wrap
            maximumLineCount: 2
        }
        DeckButton {
            id: start
            objectName: "measureSpeed"
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
            primary: true
            icon: "gauge"
            text: page.measuring ? qsTr("Measuring …") : page.phase === "done" ? qsTr("Measure again") : qsTr("Measure the speed")
            enabled: !page.measuring && !page.noWeb
            onClicked: Scout.measure()
        }
    }
    ToolHint { anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom } topic: "path"; color: Theme.surface }
}
