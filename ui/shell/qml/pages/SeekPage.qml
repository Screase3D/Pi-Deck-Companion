import QtQuick
import PiDeck

// Warmer or colder: leads to a device with Bluetooth that lies somewhere.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    readonly property var hints: [
        { key: "Enter", label: qsTr("Choose") },
        { key: "Esc", label: qsTr("Back") }
    ]
    readonly property string note: qsTr("Walk slowly, walls and bodies swallow a lot")
    readonly property Item entry: null
    function land(): void {
        const first = list.count > 0 ? list.itemAtIndex(0) : null;
        (thing ? sound : first ? first : nobody).forceActiveFocus();
    }

    function showForScreenshot(name: string): void { Scout.sought = page.things.find(t => t.kind === "tracker")?.id ?? ""; }
    // Only what somebody sees is worked out again and again.
    property var things: []
    Binding on things { value: Scout.things; when: page.shown; restoreMode: Binding.RestoreNone }
    readonly property bool wanted: shown && Window.active
    onWantedChanged: Scout.want("seek", wanted ? ["blue"] : [])
    onShownChanged: if (!shown) Scout.ticking = false
    function stepBack(): bool {
        if (Scout.sought === "")
            return false;
        Scout.sought = "";
        return true;
    }

    property var last: null
    readonly property var found: page.things.find(t => t.id === Scout.sought) ?? null
    onFoundChanged: if (found) last = found
    readonly property var thing: Scout.sought === "" ? null : found ?? last
    readonly property real near: Scout.nearness
    // Compared with a moment ago.
    property real before: 0
    property int trend: 0
    Timer {
        interval: 1800
        repeat: true
        running: page.wanted && !!page.thing
        onTriggered: {
            const step = page.near - page.before;
            page.trend = page.near <= 0 || page.before <= 0 || Math.abs(step) < 0.035 ? 0 : step > 0 ? 1 : -1;
            page.before = page.near;
        }
    }
    readonly property color heat: near > 0.8 ? Theme.error : near > 0.55 ? Theme.accent : near > 0.3 ? Theme.accentLight : Theme.cool

    Panel {
        anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom }
        visible: !page.thing
        Heading { id: title; x: Theme.inner; y: 16; text: qsTr("What are you looking for?") }
        DeckText {
            id: about
            anchors { left: title.left; right: parent.right; rightMargin: Theme.inner; top: title.bottom; topMargin: 4 }
            text: qsTr("It has to be switched on and send, such as headphones, a watch, a sensor or a tracker.")
            color: Theme.quiet
        }
        GridView {
            id: list
            objectName: "seekList"
            anchors { left: parent.left; right: parent.right; top: about.bottom; topMargin: 8; bottom: parent.bottom; bottomMargin: 8; leftMargin: 10; rightMargin: 10 }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false
            currentIndex: -1
            cacheBuffer: 400
            cellWidth: Math.floor(width / 2)
            cellHeight: 62
            model: KeyedList { rank: "signal"; slack: 8; rows: page.things.filter(t => t.signal !== null && t.signal !== undefined) }
            move: Transition { enabled: Theme.motion; NumberAnimation { properties: "x,y"; duration: Theme.slow; easing.type: Easing.OutCubic } }
            displaced: Transition { enabled: Theme.motion; NumberAnimation { properties: "x,y"; duration: Theme.slow; easing.type: Easing.OutCubic } }
            delegate: ToolRow {
                required property var row
                width: list.cellWidth - 6
                icon: Air.sign(row, "bluetooth")
                label: Air.thing(row)
                detail: Air.about(row)
                dbm: row.signal
                onPicked: Scout.sought = row.id
            }
            DeckText { id: nobody; anchors.centerIn: parent; activeFocusOnTab: true; readonly property int focusMargin: 10; readonly property int radius: Theme.buttonRadius; visible: list.count === 0; text: qsTr("Listening …"); color: Theme.quiet }
        }
    }
    Panel {
        anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom }
        visible: !!page.thing
        Item {
            id: circle
            anchors { left: parent.left; leftMargin: 26; verticalCenter: parent.verticalCenter }
            width: Math.min(parent.height - 40, 460); height: width
            Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border { color: Theme.empty; width: 2 } }
            Rectangle {
                id: pulse
                anchors.centerIn: parent
                width: parent.width; height: width; radius: width / 2
                color: "transparent"
                border { color: page.heat; width: 3 }
                visible: beat.running
                ParallelAnimation {
                    id: beat
                    running: page.wanted && page.near > 0 && Theme.motion
                    onStopped: if (page.wanted && page.near > 0 && Theme.motion) start()
                    // Faster the closer it is.
                    readonly property int pace: 1500 - 1150 * page.near
                    NumberAnimation { target: pulse; property: "scale"; from: 0.3 + 0.55 * page.near; to: 1; duration: beat.pace; easing.type: Easing.OutQuad }
                    NumberAnimation { target: pulse; property: "opacity"; from: 0.8; to: 0; duration: beat.pace }
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * (0.3 + 0.55 * page.near); height: width; radius: width / 2
                color: page.heat
                opacity: page.near > 0 ? 1 : 0.25
                Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 500 } }
            }
            DeckText {
                anchors.centerIn: parent
                objectName: "nearness"
                text: page.near > 0 ? Math.round(page.near * 100) : "…"
                color: Theme.accentText
                font.family: Theme.display
                font.weight: Font.ExtraBold
                font.pixelSize: 58
                font.letterSpacing: -2
            }
        }
        Column {
            anchors { left: circle.right; leftMargin: 34; right: parent.right; rightMargin: 26; verticalCenter: parent.verticalCenter }
            spacing: 10
            Row {
                width: parent.width
                spacing: 12
                Glyph { id: what; name: Air.sign(page.thing, "bluetooth"); size: 30; tone: Theme.quiet }
                Heading { width: parent.width - what.width - 12; anchors.verticalCenter: what.verticalCenter; text: Air.thing(page.thing); font.pixelSize: 22 }
            }
            DeckText {
                width: parent.width
                text: page.near <= 0 ? qsTr("Nothing to hear") : page.trend > 0 ? qsTr("Warmer") : page.trend < 0 ? qsTr("Colder") : page.near > 0.8 ? qsTr("Right here") : page.near > 0.62 ? qsTr("Close") : qsTr("Somewhere here")
                font.family: Theme.display
                font.weight: Font.ExtraBold
                font.pixelSize: 34
                font.letterSpacing: -1
                color: page.near > 0 ? page.heat : Theme.quiet
                minimumPixelSize: 22
                fontSizeMode: Text.HorizontalFit
            }
            DeckText {
                width: parent.width
                text: page.near <= 0 ? qsTr("It may be switched off, or too far away. Go into another room.") : qsTr("The closer you are, the larger the circle. Turn around slowly, your body is in the way of the signal too.")
                color: Theme.quiet
                wrapMode: Text.Wrap
                maximumLineCount: 5
                lineHeight: 1.15
            }
            Item { width: 1; height: 6 }
            SwitchRow { id: sound; objectName: "seekSound"; width: parent.width; label: qsTr("Tick like a Geiger counter"); on: Scout.ticking; onToggled: Scout.ticking = !Scout.ticking }
            DeckButton { objectName: "seekOther"; width: parent.width; text: qsTr("Look for something else"); onClicked: Scout.sought = "" }
        }
    }
    ToolHint { anchors { fill: parent; leftMargin: Theme.margin; rightMargin: Theme.margin; topMargin: Theme.top; bottomMargin: Theme.bottom } topic: "blue"; color: Theme.surface }
}
