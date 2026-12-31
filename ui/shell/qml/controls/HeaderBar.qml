import QtQuick
import PiDeck

// The title of the page and what is always worth a look. On the start page
// the time takes the place of the title.
Item {
    id: header

    property var pages: []
    property string current
    property bool home: false
    // There is an overview this page belongs to.
    property bool back: false
    // Colours of the picture below, nothing without one.
    property var picture: null
    readonly property var ink: picture ? picture : Theme.now
    signal opened(string id)
    signal backRequested
    signal updateRequested
    signal menuRequested
    signal todayRequested
    signal searchRequested

    height: Theme.touch
    property date now: new Date()
    readonly property bool counts: Timers.list.length > 0
    property int rest: 0
    onCountsChanged: if (counts) rest = Math.max(0, Math.ceil((Timers.list[0].ends - Date.now()) / 1000))
    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            const next = new Date();
            // Everything that shows it is only drawn again when it changes.
            if (Qt.formatTime(next, "hh:mm") !== Qt.formatTime(header.now, "hh:mm") || time.text === "")
                header.now = next;
            if (header.counts)
                header.rest = Math.max(0, Math.ceil((Timers.list[0].ends - next.getTime()) / 1000));
        }
    }

    component RoundButton: Rectangle {
        id: button
        property string icon
        property string name
        property bool strong: false
        signal clicked
        width: 48; height: 48
        radius: 24
        color: strong ? Theme.accent : Theme.pane
        activeFocusOnTab: true
        readonly property int focusMargin: 2
        scale: press.down ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
        Accessible.role: Accessible.Button
        Accessible.name: name
        Accessible.onPressAction: button.clicked()
        Keys.onReturnPressed: button.clicked()
        Keys.onEnterPressed: button.clicked()
        Glyph { anchors.centerIn: parent; name: button.icon; tone: button.strong ? Theme.accentText : Theme.text; size: 22 }
        Tap { id: press; around: 5; onHit: button.clicked() }
    }

    Row {
        id: title
        spacing: 16
        visible: !header.home
        RoundButton {
            objectName: "backButton"
            visible: header.back
            radius: 18
            icon: "back"
            name: qsTr("Back")
            onClicked: header.backRequested()
        }
        Pivot {
            id: pivot
            objectName: "pivot"
            pages: header.pages
            current: header.current
            onOpened: id => header.opened(id)
        }
    }
    Row {
        id: clock
        visible: header.home
        spacing: 14
        activeFocusOnTab: header.home
        readonly property int focusMargin: 8
        readonly property int radius: 14
        Accessible.role: Accessible.Button
        Accessible.name: hour.text + ", " + date.text
        Accessible.description: qsTr("Day, weather and timers")
        Keys.onReturnPressed: header.todayRequested()
        Keys.onEnterPressed: header.todayRequested()
        DeckText {
            id: hour
            height: header.height
            verticalAlignment: Text.AlignVCenter
            text: Qt.formatTime(header.now, "hh:mm")
            color: header.ink.text
            font.family: Theme.display
            font.weight: Font.ExtraBold
            font.pixelSize: 36
            font.letterSpacing: -1
        }
        DeckText {
            id: date
            anchors.baseline: hour.baseline
            text: header.now.toLocaleDateString(Qt.locale(), Qt.locale().name.startsWith("de") ? "dddd, d. MMMM" : "dddd, d MMMM")
            color: header.ink.text
            font.pixelSize: 17
        }
        Tap { around: 8; onHit: header.todayRequested() }
    }
    readonly property real aside: ends.width
    Row {
        id: ends
        anchors.right: parent.right
        spacing: 10
        RoundButton {
            strong: true
            icon: "download"
            visible: !!Daemon.update.offered && Daemon.update.phase === "idle" && !header.crowded
            name: qsTr("Update %1").arg(Daemon.update.offered?.version ?? "")
            onClicked: header.updateRequested()
        }
        RoundButton {
            objectName: "searchButton"
            icon: "search"
            name: qsTr("Search")
            onClicked: header.searchRequested()
        }
        Rectangle {
            id: pill
            height: 48
            width: state.width + (watch.visible ? watch.width : 0)
            radius: 24
            color: Theme.pane
            // Leads to the quick menu.
            Item {
                id: state
                objectName: "stateButton"
                readonly property int focusMargin: 2
                readonly property int radius: 24
                width: values.width + 18 + (watch.visible ? 9 : 18)
                height: 48
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: qsTr("Quick menu")
                Accessible.onPressAction: header.menuRequested()
                Keys.onReturnPressed: header.menuRequested()
                Keys.onEnterPressed: header.menuRequested()
                Row {
                    id: values
                    x: 18
                    height: 48
                    spacing: 13
                    SignalIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        // Everything goes through a tunnel.
                        Glyph { x: 11; y: 9; visible: Tunnels.on; name: "lock"; tone: Theme.accent; size: 13 }
                    }
                    DeckText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            const now = Daemon.snapshot;
                            if (!Daemon.connected)
                                return qsTr("No service");
                            switch (Prefs.headline) {
                            case "power": return Fmt.watts(now.power?.total_w);
                            case "clock": return Fmt.clock(now.cpu?.mhz);
                            case "fan": return Fmt.percent(now.fan?.percent);
                            }
                            return Fmt.temperature(now.temp_c);
                        }
                        color: Daemon.connected ? Theme.text : Theme.errorText
                        font.weight: Font.DemiBold
                    }
                    // Messages nobody has seen yet.
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Desk.unread > 0
                        spacing: 5
                        Glyph { anchors.verticalCenter: parent.verticalCenter; name: "bell"; tone: Theme.accent; size: 20 }
                        DeckText { anchors.verticalCenter: parent.verticalCenter; text: Desk.unread; font.weight: Font.DemiBold }
                    }
                }
                // Up to the edge of the screen, but not into the clock next to it.
                Item {
                    anchors { fill: parent; topMargin: -20; bottomMargin: -8 }
                    Tap { onHit: header.menuRequested() }
                }
            }
            // Leads to the day, the weather and the timers.
            Item {
                id: watch
                objectName: "clockButton"
                readonly property int focusMargin: 2
                readonly property int radius: 24
                anchors.left: state.right
                visible: !header.home || header.counts || Timers.alarm.on
                width: hands.width + 27
                height: 48
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: time.text
                Accessible.description: qsTr("Day, weather and timers")
                Keys.onReturnPressed: header.todayRequested()
                Keys.onEnterPressed: header.todayRequested()
                Row {
                    id: hands
                    x: 9
                    height: 48
                    spacing: 7
                    Glyph {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: header.counts || Timers.alarm.on
                        name: header.counts ? "timer" : "alarm"
                        tone: Theme.accent
                        size: 19
                    }
                    DeckText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: header.counts
                        text: Fmt.countdown(header.rest)
                        color: Theme.accent
                        font.weight: Font.DemiBold
                    }
                    DeckText {
                        id: time
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !header.home
                        leftPadding: header.counts ? 6 : 0
                        text: Qt.formatTime(header.now, "hh:mm")
                        font.weight: Font.DemiBold
                    }
                }
                Item {
                    anchors { fill: parent; topMargin: -20; bottomMargin: -8; rightMargin: -24 }
                    Tap { onHit: header.todayRequested() }
                }
            }
        }
    }
    // Many sisters need the room.
    readonly property bool crowded: !home && title.width > 560
}
