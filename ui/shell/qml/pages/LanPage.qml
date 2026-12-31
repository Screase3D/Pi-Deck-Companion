import QtQuick
import PiDeck

// Who is in the own network.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    signal inputRequested(var question, var callback)
    readonly property var hints: [
        { key: "Enter", label: qsTr("Show") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string note: Scout.network ? qsTr("Your network %1").arg(Scout.network) : ""
    readonly property string going: busy ? qsTr("Asking around") + " · " + Fmt.percent(Scout.progress * 100) : ""
    readonly property Item entry: again

    function showForScreenshot(name: string): void {
        chosen = page.devices.find(d => d.gateway)?.mac ?? "";
        if (device)
            Scout.askPorts(device.ip);
    }
    // Only what somebody sees is worked out again and again.
    property var devices: []
    Binding on devices { value: Scout.devices; when: page.shown; restoreMode: Binding.RestoreNone }
    readonly property bool wanted: shown && Window.active
    onWantedChanged: Scout.want("lan", wanted ? ["lan"] : [])

    readonly property bool busy: Scout.progress >= 0
    property string chosen
    readonly property var here: page.devices.filter(d => !d.last)
    // Those with something to say come first, then as they are numbered.
    readonly property var rows: page.devices.map(d => Object.assign({ place: (d.contested ? 4000 : 0) + (d.fresh ? 2000 : 0) - (d.last ? 1000 : 0) - Number(d.ip.split(".").pop()) }, d))
    readonly property var device: page.devices.find(d => (d.mac || d.ip) === chosen) ?? page.devices.find(d => d.contested) ?? page.devices.find(d => d.fresh) ?? page.devices.find(d => d.gateway) ?? null
    property var ports: ({})
    function readPorts(): void { ports = device ? Scout.ports(device.ip) : ({}); }
    onDeviceChanged: readPorts()
    Connections {
        target: Scout
        function onPortsChanged(ip: string): void { if (ip === page.device?.ip) page.readPorts(); }
    }
    function title(d: var): string { return !d ? "" : d.name || d.model || d.maker || Air.kind(d) || d.ip; }
    function about(d: var): string { return [d.ip, d.own ? qsTr("this deck") : d.gateway ? qsTr("leads to the internet") : title(d) !== d.maker ? d.maker : ""].filter(t => t !== "").join(" · "); }

    Panel {
        id: left
        anchors { left: parent.left; leftMargin: Theme.margin; top: parent.top; topMargin: Theme.top; bottom: parent.bottom; bottomMargin: Theme.bottom }
        width: 460
        Heading { id: head; anchors { left: parent.left; leftMargin: Theme.inner; verticalCenter: again.verticalCenter } text: page.here.length > 0 ? qsTr("%n device(s)", "", page.here.length) : qsTr("Asking around …") }
        DeckButton { id: again; objectName: "lanAgain"; anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 12 } height: 44; padding: 16; icon: "refresh"; text: qsTr("Again"); enabled: !page.busy; onClicked: Scout.search() }
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: again.bottom; topMargin: 8; leftMargin: Theme.inner; rightMargin: Theme.inner }
            height: 3; radius: 1.5
            color: Theme.empty
            opacity: page.busy ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.slow } }
            Rectangle { height: 3; radius: 1.5; color: Theme.accent; width: parent.width * Math.max(0, Scout.progress); Behavior on width { NumberAnimation { duration: 400 } } }
        }
        ToolList {
            objectName: "lanList"
            anchors { left: parent.left; right: parent.right; top: again.bottom; topMargin: 14; bottom: parent.bottom; bottomMargin: 6 }
            key: "ip"
            rank: "place"
            slack: 0
            rows: page.rows
            delegate: ToolRow {
                required property var row
                objectName: "device-" + row.ip
                x: 8
                width: ListView.view.width - 16
                faded: !!row.last
                icon: Air.sign(row, "computer")
                label: page.title(row)
                detail: page.about(row)
                value: row.contested ? qsTr("Conflict") : row.fresh ? qsTr("New") : row.last ? qsTr("away") : ""
                alarming: row.contested || row.fresh
                own: row.own
                chosen: page.device === row || page.device?.ip === row.ip
                onPicked: page.chosen = row.mac || row.ip
            }
        }
    }
    Panel {
        anchors { left: left.right; leftMargin: Theme.gap; right: parent.right; rightMargin: Theme.margin; top: left.top; bottom: left.bottom }
        visible: !!page.device
        Column {
            id: words
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.inner }
            Item {
                width: parent.width; height: 34
                Heading { anchors { left: parent.left; right: rename.left; rightMargin: 8; verticalCenter: parent.verticalCenter } objectName: "deviceName"; text: page.title(page.device); font.pixelSize: 21 }
                DeckButton {
                    id: rename
                    objectName: "renameDevice"
                    anchors { right: parent.right; rightMargin: -6; verticalCenter: parent.verticalCenter }
                    visible: !!page.device?.mac
                    width: 44; height: 44; padding: 0
                    icon: "edit"
                    Accessible.name: qsTr("Give it a name")
                    onClicked: {
                        const mac = page.device.mac;
                        page.inputRequested({ title: qsTr("What is it?"), text: page.about(page.device), action: qsTr("Save"), value: page.device.name, placeholder: qsTr("Printer in the hall") }, name => Scout.name(mac, name.trim()));
                    }
                }
            }
            DeckText {
                width: parent.width
                visible: text !== ""
                topPadding: 4; bottomPadding: 6
                text: page.device?.contested ? qsTr("Two devices claim this address. One of them loses its connection again and again. Give one a fixed address in the router.")
                    : page.device?.fresh ? qsTr("Not seen here before. Give it a name if you know it.") : page.device?.last ? qsTr("Last seen %1").arg(new Date(page.device.last * 1000).toLocaleString(Qt.locale(), Locale.ShortFormat)) : ""
                color: page.device?.contested ? Theme.errorText : Theme.quiet
                wrapMode: Text.Wrap
                maximumLineCount: 4
                font.pixelSize: 15
            }
            ValueRow { width: parent.width; label: qsTr("Address"); value: page.device?.ip ?? "" }
            ValueRow { width: parent.width; visible: value !== ""; label: qsTr("Hardware"); value: page.device?.mac ?? "" }
            ValueRow { width: parent.width; visible: value !== "" && value !== page.title(page.device); label: qsTr("Maker"); value: page.device?.maker || (page.device?.random ? qsTr("hidden on purpose") : "") }
            ValueRow { width: parent.width; visible: value !== "" && value !== page.title(page.device); label: qsTr("Model"); value: page.device?.model ?? "" }
            ValueRow { width: parent.width; visible: value !== ""; label: qsTr("Calls out"); value: (page.device?.offers ?? []).join(", ") }
        }
        Flickable {
            id: more
            anchors { left: parent.left; right: parent.right; top: words.bottom; topMargin: 8; bottom: ask.top; bottomMargin: 8; leftMargin: Theme.inner; rightMargin: Theme.inner }
            contentHeight: answers.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: answers
                width: more.width
                spacing: 6
                Repeater {
                    model: page.ports.open ?? []
                    DeckButton {
                        id: port
                        required property var modelData
                        readonly property bool leads: !!modelData.web || modelData.port === 22
                        objectName: "port-" + modelData.port
                        width: answers.width
                        height: 44
                        enabled: leads
                        opacity: 1
                        icon: modelData.web ? "globe" : modelData.port === 22 ? "terminal" : "link"
                        text: (modelData.name || qsTr("Port")) + " · " + modelData.port
                        onClicked: {
                            const ip = page.device.ip;
                            if (modelData.web)
                                Programs.open(modelData.web + "://" + ip + ":" + modelData.port);
                            else
                                page.inputRequested({ title: qsTr("Who are you there?"), text: qsTr("The terminal opens and asks for the password."), action: qsTr("Connect"), placeholder: qsTr("User name"), value: "root", check: name => /^[A-Za-z0-9._][A-Za-z0-9._-]*$/.test(name) ? "" : qsTr("A name has no spaces or signs.") },
                                    name => Programs.inTerminal(Places.home, ["ssh", name + "@" + ip], true));
                        }
                    }
                }
                DeckText { width: parent.width; visible: page.ports.done === true && (page.ports.open ?? []).length === 0; text: qsTr("None of the usual services answers."); color: Theme.quiet; wrapMode: Text.Wrap; maximumLineCount: 2 }
            }
        }
        DeckButton {
            id: ask
            objectName: "askPorts"
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
            visible: !page.device?.last
            enabled: page.ports.done !== false
            icon: "search"
            text: page.ports.done === false ? qsTr("Knocking …") : page.ports.done ? qsTr("Ask again") : qsTr("Which services does it have?")
            onClicked: Scout.askPorts(page.device.ip)
        }
    }
    ToolHint { anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom } topic: "lan"; color: Theme.surface }
}
