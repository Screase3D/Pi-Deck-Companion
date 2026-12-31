import QtQuick
import PiDeck

// Shows that somebody listens, thinks or speaks. Three circles that breathe,
// follow the voice or chase each other.
Item {
    id: orb

    // As in Mind.phase.
    property string phase: "idle"
    property real level: 0
    readonly property bool lively: visible && Theme.motion && phase !== "idle"
    // Goes up quickly and comes down slowly, like a voice.
    property real shown: 0
    Behavior on shown { NumberAnimation { duration: orb.level > orb.shown ? 60 : 260; easing.type: Easing.OutCubic } }
    onLevelChanged: shown = level
    property real turn: 0
    NumberAnimation on turn { running: orb.lively; from: 0; to: 2 * Math.PI; duration: orb.phase === "speaking" ? 1500 : 2200; loops: Animation.Infinite }

    implicitWidth: 120
    implicitHeight: 120
    Accessible.role: Accessible.Graphic

    Repeater {
        model: 3
        Rectangle {
            required property int index
            readonly property real beat: 0.5 + 0.5 * Math.sin(orb.turn + index * 2.1)
            readonly property real reach: orb.phase === "listening" ? 0.52 + orb.shown * (0.46 - index * 0.1)
                : orb.phase === "speaking" ? 0.56 + 0.32 * beat * (1 - index * 0.2)
                : orb.phase === "idle" ? 0.5 : 0.52 + 0.12 * beat
            readonly property real aside: ["opening", "mending", "thinking", "understanding", "loading"].includes(orb.phase) ? orb.width * 0.1 : 0
            width: orb.width * reach
            height: width
            radius: width / 2
            x: (orb.width - width) / 2 + aside * Math.cos(orb.turn + index * 2.1)
            y: (orb.height - height) / 2 + aside * Math.sin(orb.turn + index * 2.1)
            color: index === 1 ? Theme.accentLight : index === 2 ? Theme.cool : Theme.accent
            opacity: orb.phase === "idle" ? 0.25 : 0.34
        }
    }
    Rectangle {
        anchors.centerIn: parent
        width: orb.width * 0.46; height: width
        radius: width / 2
        color: Theme.accent
        Glyph { anchors.centerIn: parent; name: orb.phase === "speaking" ? "sound" : "microphone"; size: orb.width * 0.2; tone: Theme.accentText }
    }
}
