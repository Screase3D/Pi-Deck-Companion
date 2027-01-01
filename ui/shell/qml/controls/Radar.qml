import QtQuick
import PiDeck

// Everything in reach around the deck. How far away something is comes from
// its signal, in which direction it lies nobody knows.
Item {
    id: radar

    property var things: []
    property string chosen
    property bool scanning: false
    // Only dots, for a tile.
    property bool small: false
    signal picked(string id)

    readonly property real reach: Math.min(width, height) / 2
    readonly property real dot: small ? 9 : 34
    // Each keeps the direction it got at first.
    property var places: ({})
    function angle(id: string): real {
        if (places[id] === undefined)
            places[id] = Object.keys(places).length;
        return places[id] * 2.39996 + 0.6;
    }
    function far(signal: real): real { return 0.2 + 0.72 * (1 - Math.min(1, Math.max(0, (signal + 95) / 55))); }

    Repeater {
        model: 3
        Rectangle {
            required property int index
            anchors.centerIn: parent
            width: 2 * radar.reach * (index + 1) / 3; height: width; radius: width / 2
            color: index === 0 ? Theme.raised : "transparent"
            border { color: Theme.empty; width: 1.5 }
        }
    }
    Rectangle {
        id: pulse
        anchors.centerIn: parent
        width: 2 * radar.reach; height: width; radius: width / 2
        color: "transparent"
        border { color: Theme.accent; width: 2 }
        visible: sweep.running
        ParallelAnimation {
            id: sweep
            running: radar.scanning && radar.visible && Theme.motion
            loops: Animation.Infinite
            NumberAnimation { target: pulse; property: "scale"; from: 0.06; to: 1; duration: 2600; easing.type: Easing.OutQuad }
            NumberAnimation { target: pulse; property: "opacity"; from: 0.7; to: 0; duration: 2600; easing.type: Easing.InQuad }
        }
    }
    Rectangle {
        anchors.centerIn: parent
        width: radar.small ? 12 : 16; height: width; radius: width / 2
        color: Theme.accent
    }
    KeyedList { id: heard; rows: radar.things.filter(t => t.signal !== null && t.signal !== undefined) }
    Repeater {
        model: heard
        Rectangle {
            id: blip
            required property var row
            readonly property bool active: row.id === radar.chosen
            readonly property real turn: radar.angle(row.id)
            property real distance: radar.far(row.signal) * (radar.reach - radar.dot / 2)
            Behavior on distance { NumberAnimation { duration: 3 * Theme.slow; easing.type: Easing.OutCubic } }
            objectName: "blip"
            x: radar.width / 2 + Math.cos(turn) * distance - width / 2
            y: radar.height / 2 + Math.sin(turn) * distance - height / 2
            z: active ? 2 : 1
            width: radar.dot; height: width; radius: width / 2
            color: active ? Theme.accent : radar.small ? (row.kind === "tracker" ? Theme.accent : Theme.cool) : Theme.solid
            border { color: active ? Theme.accent : row.kind === "tracker" ? Theme.accent : Theme.cool; width: radar.small ? 0 : 2 }
            scale: touch.down ? 0.9 : active ? 1.2 : 1
            Behavior on scale { NumberAnimation { duration: Theme.normal; easing.type: Theme.spring } }
            Accessible.ignored: true
            Glyph { anchors.centerIn: parent; visible: !radar.small; name: Air.sign(blip.row, "bluetooth"); size: 18; tone: blip.active ? Theme.accentText : Theme.text }
            Tap { id: touch; enabled: !radar.small; around: 4; onHit: radar.picked(blip.row.id) }
        }
    }
}
