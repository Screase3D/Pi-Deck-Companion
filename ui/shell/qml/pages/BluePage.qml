import QtQuick
import PiDeck

// Everything with Bluetooth in reach, on a radar and in a list.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    signal offerRequested(string title, string text, string action, var callback)
    readonly property var hints: [
        { key: "Enter", label: qsTr("Show") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string note: qsTr("Sound over Bluetooth may stutter while it listens")
    readonly property Item entry: null
    function land(): void { filters.focusCurrent(); }

    function showForScreenshot(name: string): void {
        const one = page.things.find(t => name === "tools-inside" ? t.kind === "" || t.kind === "home" : t.kind === "sensor");
        show(one?.id ?? "");
        if (name === "tools-inside")
            Scout.look(chosen);
    }
    // Only what somebody sees is worked out again and again.
    property var things: []
    Binding on things { value: Scout.things; when: page.shown; restoreMode: Binding.RestoreNone }
    readonly property bool wanted: shown && Window.active
    onWantedChanged: Scout.want("blue", wanted ? ["blue"] : [])
    // Back from a device to the radar.
    function stepBack(): bool {
        if (chosen === "")
            return false;
        show("");
        return true;
    }
    function show(id: string): void {
        Scout.closeLook();
        chosen = id;
    }

    property string filter: "all"
    property string chosen
    property var last: null
    readonly property var found: page.things.find(t => t.id === chosen) ?? null
    onFoundChanged: if (found) last = found
    // Whoever has just gone stays readable.
    readonly property var thing: chosen === "" ? null : found ?? last
    readonly property var inside: Scout.inside.id === chosen && chosen !== "" ? Scout.inside : null
    readonly property var here: page.things.filter(t => (t.signal !== null && t.signal !== undefined) || t.connected)
    function named(t: var): bool { return t.name !== "" || t.paired; }

    Panel {
        id: left
        anchors { left: parent.left; leftMargin: Theme.margin; top: parent.top; topMargin: Theme.top; bottom: parent.bottom; bottomMargin: Theme.bottom }
        width: 430
        Radar {
            objectName: "radar"
            anchors { fill: parent; margins: 16 }
            visible: !page.thing
            things: page.here
            scanning: page.wanted && Air.fault("blue", Scout.faults) === ""
            onPicked: id => page.show(id)
        }
        Item {
            anchors.fill: parent
            visible: !!page.thing
            Rectangle {
                id: sign
                x: Theme.inner; y: Theme.inner
                width: 56; height: 56; radius: 18
                color: Theme.accent
                Glyph { anchors.centerIn: parent; name: Air.sign(page.thing, "bluetooth"); size: 32; tone: Theme.accentText }
            }
            Column {
                anchors { left: sign.right; leftMargin: 14; right: shut.left; rightMargin: 8; verticalCenter: sign.verticalCenter }
                spacing: 2
                Heading { objectName: "thingName"; width: parent.width; text: Air.thing(page.thing); font.pixelSize: 21 }
                DeckText { width: parent.width; text: page.found ? Air.distance(page.thing?.signal) + " · " + Air.since(page.thing?.since ?? 0) : qsTr("gone"); color: Theme.quiet }
            }
            DeckButton { id: shut; objectName: "toRadar"; anchors { right: parent.right; rightMargin: 12; verticalCenter: sign.verticalCenter } width: 48; padding: 0; icon: "radar"; Accessible.name: qsTr("Back to the radar"); onClicked: page.show("") }
            LineShape {
                id: curve
                anchors { left: parent.left; right: parent.right; top: sign.bottom; margins: Theme.inner; topMargin: 12 }
                height: page.inside ? 0 : 70
                visible: !page.inside
                textureSize: Qt.size(Math.ceil(width * Theme.scale), Math.max(1, Math.ceil(height * Theme.scale)))
                color: Theme.strength(page.thing?.signal)
                fill: 0.2
                lineWidth: 2.5
                points: {
                    const past = page.thing?.history ?? [];
                    if (width <= 0 || height <= 0 || past.length < 2)
                        return [];
                    return past.map((v, i) => Qt.point(i / (past.length - 1) * width, 2 + (height - 4) * (1 - Air.share(v))));
                }
            }
            Flickable {
                id: more
                anchors { left: parent.left; right: parent.right; top: curve.bottom; topMargin: 6; bottom: buttons.top; bottomMargin: 8; leftMargin: Theme.inner; rightMargin: Theme.inner }
                contentHeight: facts.visible ? facts.height : services.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: facts
                    width: more.width
                    visible: !page.inside
                    ValueRow { width: parent.width; label: qsTr("Signal"); value: Air.dbm(page.thing?.signal) }
                    ValueRow { width: parent.width; visible: value !== ""; label: qsTr("Kind"); value: [page.thing?.label ?? "", Air.kind(page.thing)].filter(t => t !== "").join(" · ") }
                    ValueRow { width: parent.width; visible: value !== ""; label: qsTr("Maker"); value: page.thing?.maker ?? "" }
                    ValueRow { width: parent.width; visible: page.thing?.battery !== undefined && page.thing?.battery !== null; label: qsTr("Battery"); value: Fmt.percent(page.thing?.battery) }
                    Repeater {
                        model: page.thing?.readings ?? []
                        ValueRow { required property var modelData; width: facts.width; label: Air.measure(modelData.kind); value: Air.reading(modelData) }
                    }
                    ValueRow { width: parent.width; visible: page.thing?.locked ?? false; label: qsTr("Readings"); value: qsTr("encrypted") }
                    ValueRow { width: parent.width; label: qsTr("Address"); value: page.thing?.random ? qsTr("changes again and again") : page.thing?.address ?? "" }
                    ValueRow { width: parent.width; visible: page.thing?.paired ?? false; label: qsTr("The deck knows it"); value: page.thing?.connected ? qsTr("connected") : qsTr("paired") }
                    ValueRow { width: parent.width; visible: (page.thing?.offers ?? []).length > 0; label: qsTr("Offers"); value: (page.thing?.offers ?? []).map(o => Air.part(o)).join(", ") }
                }
                Column {
                    id: services
                    width: more.width
                    visible: !!page.inside
                    spacing: 10
                    DeckText {
                        width: parent.width
                        visible: text !== ""
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        color: Theme.quiet
                        text: page.inside?.phase === "connecting" ? qsTr("Connecting …") : page.inside?.phase === "reading" ? qsTr("Reading …")
                            : page.inside?.phase === "failed" ? qsTr("It did not let the deck in. Many devices only talk to whoever they are paired with.") : ""
                    }
                    Repeater {
                        model: page.inside?.services ?? []
                        Column {
                            id: service
                            required property var modelData
                            width: services.width
                            DeckText { width: parent.width; text: Air.part(service.modelData.name) || qsTr("Own service of the maker"); color: Theme.accentLight; font.weight: Font.Bold; font.pixelSize: 15 }
                            Repeater {
                                model: service.modelData.parts
                                ValueRow {
                                    required property var modelData
                                    width: service.width
                                    implicitHeight: 28
                                    label: Air.part(modelData.name) || modelData.uuid.slice(0, 8)
                                    value: modelData.value || (modelData.locked ? qsTr("locked") : modelData.can.join(", "))
                                    tone: modelData.value ? Theme.text : Theme.quiet
                                }
                            }
                        }
                    }
                }
            }
            Row {
                id: buttons
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
                spacing: Theme.buttonGap
                DeckButton {
                    objectName: "seekThing"
                    width: (parent.width - parent.spacing) / 2
                    icon: "search"
                    text: qsTr("Find it")
                    onClicked: {
                        Scout.sought = page.chosen;
                        page.openRequested("seek");
                    }
                }
                DeckButton {
                    objectName: "lookInside"
                    width: (parent.width - parent.spacing) / 2
                    icon: page.inside ? "back" : "eye"
                    text: page.inside ? qsTr("Overview") : qsTr("Look inside")
                    enabled: !!page.inside || !!page.found
                    onClicked: page.inside ? Scout.closeLook() : page.offerRequested(qsTr("Connect to %1?").arg(Air.thing(page.thing)),
                        qsTr("The deck connects for a moment and reads what the device says about itself. It changes nothing. Only do that with devices of your own."), qsTr("Look inside"), () => Scout.look(page.chosen))
                }
            }
        }
    }
    Panel {
        anchors { left: left.right; leftMargin: Theme.gap; right: parent.right; rightMargin: Theme.margin; top: left.top; bottom: left.bottom }
        Segmented {
            id: filters
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            stretch: true
            buttonHeight: 44
            options: [{ value: "all", label: qsTr("All") + " · " + page.here.length }, { value: "named", label: qsTr("With a name") + " · " + page.here.filter(page.named).length }]
            current: page.filter
            onPicked: value => page.filter = value
        }
        ToolList {
            anchors { left: parent.left; right: parent.right; top: filters.bottom; topMargin: 4; bottom: parent.bottom; bottomMargin: 6 }
            rank: "signal"
            rows: page.filter === "named" ? page.here.filter(page.named) : page.here
            emptyText: qsTr("Listening …")
            delegate: ToolRow {
                required property var row
                objectName: "thing-" + row.address
                x: 8
                width: ListView.view.width - 16
                icon: Air.sign(row, "bluetooth")
                label: Air.thing(row)
                detail: Air.about(row)
                dbm: row.signal
                own: row.connected
                chosen: page.chosen === row.id
                onPicked: page.show(row.id)
            }
        }
    }
    ToolHint { anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom } topic: "blue"; color: Theme.surface }
}
