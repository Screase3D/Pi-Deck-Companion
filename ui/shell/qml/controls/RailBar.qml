import QtQuick
import PiDeck

// The areas, at the left edge of every page. The dot at the end is the
// assistant and shows what it is doing.
Rectangle {
    id: rail

    // List of `id`, `label`, `icon` and `mark`.
    property var areas: []
    property string current
    readonly property bool minding: current === "assistant"
    signal opened(string id)
    signal talkRequested

    width: 68
    radius: 24
    color: Theme.pane
    MouseArea { anchors.fill: parent }

    // One mark that slides from area to area.
    Rectangle {
        readonly property int at: rail.areas.findIndex(a => a.id === rail.current)
        x: 8
        y: signs.y + Math.max(0, at) * (52 + signs.spacing)
        width: 52; height: 52
        radius: 17
        color: Theme.accent
        opacity: at >= 0 ? 1 : 0
        Behavior on y { NumberAnimation { duration: Theme.normal * 1.2; easing.type: Theme.spring } }
        Behavior on opacity { NumberAnimation { duration: Theme.normal } }
        Behavior on color { ColorAnimation { duration: Theme.normal } }
    }
    Column {
        id: signs
        anchors { left: parent.left; top: parent.top; leftMargin: 8; topMargin: 10 }
        spacing: 6
        Repeater {
            model: rail.areas
            Item {
                id: sign
                required property var modelData
                readonly property bool active: modelData.id === rail.current
                readonly property int focusMargin: 1
                readonly property int radius: 17
                objectName: "tab-" + modelData.id
                width: 52; height: 52
                activeFocusOnTab: true
                scale: press.down ? 0.9 : 1
                Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
                Accessible.role: Accessible.PageTab
                Accessible.name: modelData.label
                Accessible.selected: active
                Accessible.onPressAction: rail.opened(modelData.id)
                Keys.onReturnPressed: rail.opened(modelData.id)
                Keys.onEnterPressed: rail.opened(modelData.id)
                Glyph { anchors.centerIn: parent; name: sign.modelData.icon; tone: sign.active ? Theme.accentText : Theme.quiet; size: 26 }
                Rectangle {
                    x: 36; y: 8
                    width: 9; height: 9; radius: 4.5
                    visible: sign.modelData.mark ?? false
                    color: sign.active ? Theme.accentText : Theme.accent
                }
                // From the edge of the screen to the page, without gaps.
                Item {
                    anchors { fill: parent; leftMargin: -22; rightMargin: -20; topMargin: -signs.spacing / 2; bottomMargin: -signs.spacing / 2 }
                    Tap { id: press; onHit: rail.opened(sign.modelData.id) }
                }
            }
        }
    }
    Item {
        id: dot
        // Goes up quickly and comes down slowly, like a voice.
        property real level: Mind.phase === "listening" ? Mind.level : 0
        Behavior on level { NumberAnimation { duration: 120 } }
        property real turn: 0
        readonly property bool lively: Theme.motion && Mind.phase !== "idle"
        readonly property bool deaf: Daemon.assistant.level === "off"
        readonly property int focusMargin: 1
        readonly property int radius: 26
        NumberAnimation on turn { running: dot.lively; from: 0; to: 2 * Math.PI; duration: 1800; loops: Animation.Infinite }
        objectName: "tab-assistant"
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 }
        width: 52; height: 52
        activeFocusOnTab: true
        scale: hold.down ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Theme.spring } }
        Accessible.role: Accessible.PageTab
        Accessible.name: qsTr("AI")
        Accessible.description: qsTr("Hold to talk")
        Accessible.selected: rail.minding
        Accessible.onPressAction: rail.opened("assistant")
        Keys.onReturnPressed: rail.opened("assistant")
        Keys.onEnterPressed: rail.opened("assistant")
        Rectangle {
            anchors.fill: parent
            radius: 26
            color: Theme.raised
            border { color: rail.minding ? Theme.accent : "transparent"; width: 3 }
        }
        Rectangle {
            readonly property real swell: Mind.phase === "listening" ? dot.level : dot.lively ? 0.5 + 0.5 * Math.sin(dot.turn) : 0.35
            anchors.centerIn: parent
            width: 26 + 16 * swell; height: width
            radius: width / 2
            color: Theme.accent
            opacity: 0.3
            visible: !dot.deaf
        }
        Rectangle {
            anchors.centerIn: parent
            width: 22; height: 22; radius: 11
            color: dot.deaf ? Theme.quiet : Mind.phase === "thinking" ? Theme.accentLight : Mind.phase === "speaking" ? Theme.text : Theme.accent
            Behavior on color { ColorAnimation { duration: Theme.normal } }
        }
        Tap {
            id: hold
            around: 8
            onHit: rail.opened("assistant")
            holds: true
            onLongPressed: if (reached && !dot.deaf) rail.talkRequested()
        }
    }
}
