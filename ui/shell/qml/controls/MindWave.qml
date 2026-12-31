import QtQuick
import PiDeck

// Slanted bars that follow the voice, breathe while it speaks and wander while
// it thinks. At rest nothing moves, so nothing is drawn.
Row {
    id: wave

    // As in Mind.phase, and `answering`.
    property string phase: "idle"
    property color tone: Theme.accent
    // How far the model is on its way into the memory.
    property real share: 0
    property int bars: 34
    readonly property bool lively: visible && Theme.motion && phase !== "idle"
    readonly property bool hearing: phase === "listening"
    property real turn: 0
    NumberAnimation on turn { running: wave.lively && !wave.hearing; from: 0; to: 2 * Math.PI; duration: wave.phase === "speaking" ? 1700 : 2400; loops: Animation.Infinite }
    // The last levels, the newest one in the middle.
    property var levels: []
    Timer {
        interval: 70
        repeat: true
        running: wave.hearing && wave.visible
        onTriggered: wave.levels = [Mind.level].concat(wave.levels).slice(0, wave.bars)
        onRunningChanged: wave.levels = []
    }
    function reach(index: int): real {
        const middle = Math.abs(index - (bars - 1) / 2);
        switch (phase) {
        case "listening": return 0.12 + 0.88 * Math.min(1, (levels[Math.floor(middle)] ?? 0) * 1.25);
        case "speaking": return 0.16 + 0.6 * Math.abs(Math.sin(turn + index * 0.55) * Math.cos(index * 0.21));
        case "loading": return 0.34;
        case "idle": return 0.12;
        }
        return 0.2;
    }
    function lit(index: int): bool {
        if (phase === "loading")
            return index < share * bars;
        if (["thinking", "answering", "understanding", "opening", "mending"].includes(phase)) {
            const at = (0.5 - 0.5 * Math.cos(turn)) * (bars - 7);
            return index >= at && index < at + 7;
        }
        return phase !== "idle";
    }

    spacing: 5
    Accessible.ignored: true
    Repeater {
        model: wave.bars
        Item {
            id: slot
            required property int index
            width: (wave.width - (wave.bars - 1) * wave.spacing) / wave.bars
            height: wave.height
            Rectangle {
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                height: Math.max(5, wave.height * wave.reach(slot.index))
                radius: 2
                color: wave.lit(slot.index) ? wave.tone : Theme.empty
                antialiasing: true
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.36, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }
        }
    }
}
